#!/usr/bin/env python3
"""Publish exactly the two verified native SAT releases and the legacy Mac updater package."""
import datetime, hashlib, json, os, plistlib, shutil, stat, struct, zipfile
from pathlib import Path
ROOT=Path('/root/HorizonNetwork')
STAGE=Path('/tmp/hn-sat-polish-release')

def digest(data): return hashlib.sha256(data).hexdigest()
def validated(kind,version):
    name='secure-network'+('-windows' if kind=='windows' else '')
    record=json.loads((STAGE/(name+'.json')).read_text())
    assert record['version']==version and isinstance(record['build'],int) and record['build']>0
    expected_tag=name+'-v'+version+'-'+str(record['build'])
    assert record['tag']==expected_tag
    filename='HN-Secure-Network-'+version+('-windows-x64.exe' if kind=='windows' else '-macOS.zip')
    assert record['asset']['name']==filename
    data=(STAGE/filename).read_bytes()
    assert len(data)==record['asset']['size'] and digest(data)==record['asset']['sha256']
    if kind=='windows':
        assert data[:2]==b'MZ'; offset=int.from_bytes(data[60:64],'little'); assert data[offset:offset+4]==b'PE\0\0'
    else:
        with zipfile.ZipFile(STAGE/filename) as archive:
            base='HN Secure Access Terminal.app/Contents/'
            info=plistlib.loads(archive.read(base+'Info.plist'))
            assert info['CFBundleIdentifier']=='uk.org.hngroup.vpn'
            assert info['CFBundleShortVersionString']==version and int(info['CFBundleVersion'])==record['build']
            binary=archive.read(base+'MacOS/HN Secure Network')
            assert binary[:4]==bytes.fromhex('cafebabe')
            count=struct.unpack_from('>I',binary,4)[0]
            arches={struct.unpack_from('>I',binary,8+i*20)[0] for i in range(count)}
            assert arches=={0x01000007,0x0100000c},'Mac app must include Intel and Apple Silicon'
            for resource in ['hn-vpn-ctl','wordmark.png','wordmark-white.png','PlusJakartaSans.ttf','AppIcon.png']:
                assert archive.read(base+'Resources/'+resource)==(ROOT/'mac-vpn-app/Resources'/resource).read_bytes(),resource
    return record,data

def atomic_replace(path,data):
    previous=path.stat(); temporary=path.with_name(path.name+'.sat-release-tmp')
    with temporary.open('xb') as stream:
        stream.write(data); stream.flush(); os.fsync(stream.fileno())
    os.chmod(temporary,stat.S_IMODE(previous.st_mode));os.chown(temporary,previous.st_uid,previous.st_gid)
    os.replace(temporary,path)

mac,mac_data=validated('mac','4.0.2'); windows,windows_data=validated('windows','3.0.2')
assert mac['build']==57 and windows['build']==15
# One-time guard: retain and inspect any intervening release instead of overwriting it.
for parent in [ROOT/'downloads-site',Path('/opt/hn-downloads')]:
    old_mac=json.loads((parent/'secure-network.json').read_text())
    old_windows=json.loads((parent/'secure-network-windows.json').read_text())
    assert (old_mac['version'],old_mac['build'])==('4.0.1',52)
    assert (old_windows['version'],old_windows['build'])==('3.0.2',15)
for path in [ROOT/'vpn-site/mac-app/HN-Group-VPN-macOS.zip',Path('/var/lib/hn-vpn/HN-Group-VPN-macOS.zip')]:
    assert digest(path.read_bytes())=='fa860456e1f63fcfc6c9119229d5bf75751da557400a8ffa571efc5b0e2f9f88'
assert (STAGE/'windows-package-checks.json').is_file()
assert (STAGE/'native-checks.json').is_file()
plans=[]
for record in [mac]:
    filename='secure-network'+('-windows' if '-windows-' in record['tag'] else '')+'.json'
    data=(json.dumps(record,indent=1)+'\n').encode()
    for parent in [ROOT/'downloads-site',Path('/opt/hn-downloads')]: plans.append((parent/filename,data))
plans.extend([(ROOT/'vpn-site/mac-app/HN-Group-VPN-macOS.zip',mac_data),(Path('/var/lib/hn-vpn/HN-Group-VPN-macOS.zip'),mac_data)])
assert len(plans)==4 and len({str(p) for p,_ in plans})==4
for path,_ in plans: assert path.is_file() and not path.is_symlink(),str(path)
backup=Path('/var/backups')/('hn-sat-polish-release-'+datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ'))
backup.mkdir(mode=0o700)
report={'backup':str(backup),'mac':mac,'windows':windows,'files':[]}
for index,(path,data) in enumerate(plans):
    destination=backup/str(index);shutil.copy2(path,destination)
    report['files'].append({'path':str(path),'backup':str(destination),'before':digest(path.read_bytes()),'after':digest(data)})
shutil.copy2(STAGE/'live-feed-before.json',backup/'live-feed-before.json')
(backup/'plan.json').write_text(json.dumps(report,indent=2)+'\n')
for path,data in plans: atomic_replace(path,data)
for path,data in plans: assert path.read_bytes()==data
(backup/'verified.json').write_text(json.dumps(report,indent=2)+'\n')
(STAGE/'publication-report.json').write_text(json.dumps(report,indent=2)+'\n')
print(json.dumps({'backup':str(backup),'files':len(plans),'mac':mac['version']+'-'+str(mac['build']),'windows':windows['version']+'-'+str(windows['build'])}))
