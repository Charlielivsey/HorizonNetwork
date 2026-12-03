#!/usr/bin/env python3
"""One-time publication of the independently verified SAT Windows installer."""
import datetime,hashlib,json,os,shutil,stat
from pathlib import Path
stage=Path('/tmp/hn-sat-polish-release');record=json.loads((stage/'secure-network-windows.json').read_text());checks=json.loads((stage/'windows-package-checks.json').read_text())
assert (record['version'],record['build'])==('3.0.2',15)
asset=stage/record['asset']['name'];digest=hashlib.sha256(asset.read_bytes()).hexdigest()
assert digest==checks['sha256']==record['asset']['sha256'] and asset.stat().st_size==record['asset']['size']
paths=[Path('/root/HorizonNetwork/downloads-site/secure-network-windows.json'),Path('/opt/hn-downloads/secure-network-windows.json')]
for p in paths:
 assert p.is_file() and not p.is_symlink()
 old=json.loads(p.read_text());assert (old['version'],old['build'])==('3.0.1',13)
backup=Path('/var/backups')/('hn-sat-windows-polish-'+datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ'));backup.mkdir(mode=0o700)
data=(json.dumps(record,indent=1)+'\n').encode();report={'backup':str(backup),'record':record,'files':[]}
for i,p in enumerate(paths):
 b=backup/str(i);shutil.copy2(p,b);report['files'].append({'path':str(p),'before':hashlib.sha256(p.read_bytes()).hexdigest(),'after':hashlib.sha256(data).hexdigest()})
(backup/'plan.json').write_text(json.dumps(report,indent=2)+'\n')
for p in paths:
 st=p.stat();tmp=p.with_name(p.name+'.sat-polish-tmp')
 with tmp.open('xb') as f:f.write(data);f.flush();os.fsync(f.fileno())
 os.chmod(tmp,stat.S_IMODE(st.st_mode));os.chown(tmp,st.st_uid,st.st_gid);os.replace(tmp,p)
for p in paths:assert p.read_bytes()==data
(backup/'verified.json').write_text(json.dumps(report,indent=2)+'\n');(stage/'windows-publication-report.json').write_text(json.dumps(report,indent=2)+'\n')
print(json.dumps({'backup':str(backup),'files':len(paths),'version':record['version'],'build':record['build']}))
