'use strict';
// HN Secure Access Terminal for Windows, end to end in the real app: sign in through the loopback callback, set
// up this PC, connect and disconnect, SSH, profile, settings, an update, and sign out. The VPN service,
// downloads site and OS storage are test stand-ins; the WireGuard connection lives in memory.
//   xvfb-run -a node test/desktop.cjs      (screenshots: windows-vpn-app/screenshots/)
// test/linux-desktop.cjs runs the same test as the Linux app (HN_TEST_PLATFORM=linux): "computer" wording, SSH through the
// real OpenSSH client in the desktop's terminal (here, pipes), and AppImage updates. Its screenshots start with linux-.
const{Server,utils}=require('ssh2');
const{_electron:electron}=require('playwright'),assert=require('node:assert/strict'),path=require('node:path'),fs=require('node:fs'),os=require('node:os'),crypto=require('node:crypto');
const pkg=require('../package.json'),shots=path.join(__dirname,'..','screenshots'),PLATFORM=process.env.HN_TEST_PLATFORM==='linux'?'linux':'win32',LINUX=PLATFORM==='linux';
const RELEASE=LINUX?{key:'secure-network-linux',file:'HN-Secure-Network-'+pkg.version+'-linux-x86_64.AppImage'}:{key:'secure-network-windows',file:'HN-Secure-Network-'+pkg.version+'-windows-x64.exe'};
(async()=>{
 const dir=fs.mkdtempSync(path.join(os.tmpdir(),'hn-secure-network-')),profileDir=path.join(dir,'profile'),fixture=path.join(dir,'fixture'),key=crypto.randomBytes(32).toString('hex'),token='c'.repeat(64);
 const installer=Buffer.from('HN Secure Access Terminal test installer '.repeat(64)),sha=crypto.createHash('sha256').update(installer).digest('hex');
 fs.mkdirSync(fixture);fs.mkdirSync(shots,{recursive:true});fs.mkdirSync(profileDir,{recursive:true});fs.writeFileSync(path.join(profileDir,'device-status.txt'),'authorised');
 fs.writeFileSync(path.join(fixture,'package.json'),JSON.stringify({name:'hn-secure-network-fixture',version:pkg.version,main:'main.cjs'}));
 fs.writeFileSync(path.join(fixture,'main.cjs'),`const crypto=require('node:crypto'),key=Buffer.from('${key}','hex'),electron=require('electron');
Object.assign(electron.safeStorage,{isEncryptionAvailable:()=>true,getSelectedStorageBackend:()=>'test',encryptString:v=>{const iv=crypto.randomBytes(16),c=crypto.createCipheriv('aes-256-cbc',key,iv);return Buffer.concat([iv,c.update(v),c.final()]);},decryptString:b=>{const c=crypto.createDecipheriv('aes-256-cbc',key,b.subarray(0,16));return Buffer.concat([c.update(b.subarray(16)),c.final()]).toString();}});
// Every question is asked in the window in the HN design: a plain Windows box would fail the test.
const native=global.__nativeDialogs=[];for(const name of['showMessageBox','showMessageBoxSync','showErrorBox'])electron.dialog[name]=(...a)=>{native.push(name);return name==='showMessageBox'?Promise.resolve({response:0}):0;};
const user={displayName:'Charlie Livsey',email:'charlie.livsey@hngroup.org.uk',admin:true,avatar:'a1'},devices=[{id:'f'.repeat(24),name:'iPhone',address:'10.88.0.3',lastHandshake:null,connected:false}],log=global.__fixtureLog=[];
const installer=Buffer.from(${JSON.stringify(installer.toString())});
global.fetch=async(url,options={})=>{const u=new URL(url),method=options.method||'GET',body=options.body?JSON.parse(options.body):{},headers=options.headers||{};log.push({url:u.pathname,method,client:headers['X-HN-VPN-Client']||headers['x-hn-vpn-client']||null,auth:headers.Authorization||null});
 if(u.origin==='https://vpn.hngroup.org.uk'){
  if(u.pathname==='/api/app/exchange')return /^[a-f0-9]{64}$/.test(body.code)?Response.json({token:'${token}',user}):Response.json({error:'bad'},{status:400});
  if(headers.Authorization!=='Bearer ${token}')return Response.json({error:'Sign in'},{status:401});
  if(u.pathname==='/api/me')return Response.json({user,devices,limit:5});
  if(u.pathname==='/api/app/verify-pin')return body.pin==='246810'?Response.json({ok:true}):Response.json({error:'That PIN isn’t right. 4 tries left.'},{status:400});
  if(u.pathname==='/api/ip')return Response.json({ip:'217.154.34.205',viaVpn:true});
  if(u.pathname==='/api/devices'&&method==='POST'){const d={id:'e'.repeat(24),name:body.name,address:'10.88.0.9',lastHandshake:new Date().toISOString(),connected:true};devices.unshift(d);return Response.json({device:d,connection:{config:'[Interface]\\nPrivateKey = <this device’s private key>\\nAddress = 10.88.0.9/32\\n[Peer]\\nAllowedIPs = 0.0.0.0/0, ::/0\\n',configVersion:3}},{status:201});}
  if(/^\\/api\\/devices\\/[a-f0-9]{24}$/.test(u.pathname)&&method==='DELETE'){const i=devices.findIndex(d=>u.pathname.endsWith(d.id));if(i>=0)devices.splice(i,1);return Response.json({ok:true});}
  if(u.pathname==='/api/profile')return Response.json({user,devices,limit:5,sessions:[{id:'1'.repeat(16),kind:'app',client:'HN Secure Access Terminal',appVersion:'${pkg.version}',createdAt:'2026-10-22T09:12:00Z',lastUsedAt:'2026-10-22T16:40:00Z',current:true},{id:'2'.repeat(16),kind:'web',client:'Website',createdAt:'2026-10-21T14:02:00Z',lastUsedAt:'2026-10-21T14:30:00Z',current:false}],activity:[{at:'2026-10-22T09:12:00Z',action:'Signed in',detail:'HN Secure Access Terminal'},{at:'2026-10-22T09:13:00Z',action:'Added a device',detail:'LAPTOP (Windows)'}]});
  if(u.pathname.startsWith('/api/sessions/')&&method==='DELETE')return Response.json({ok:true});
  if(u.pathname==='/api/avatar')return new Response(Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==','base64'),{headers:{'Content-Type':'image/png'}});
  if(u.pathname==='/api/sign-out')return Response.json({ok:true});
  return Response.json({error:'Not found'},{status:404});}
 if(u.origin==='https://downloads.hngroup.org.uk'){
  if(u.pathname==='/api/releases')return Response.json({release:null,apps:{'${RELEASE.key}':{version:'${pkg.version}',build:999,publishedAt:'2026-10-22T10:00:00Z',asset:{name:'${RELEASE.file}',size:installer.length,sha256:'${sha}',url:'/download/${RELEASE.key}'}}}});
  if(u.pathname==='/download/${RELEASE.key}')return new Response(installer);}
 return new Response('',{status:404});};
// Slow only this in-memory controller so transitional views can be inspected.
const {FakeController}=require(${JSON.stringify(path.resolve(__dirname,'../src/vpn.cjs'))});
for(const method of ['up','down']){const original=FakeController.prototype[method];FakeController.prototype[method]=async function(){await new Promise(r=>setTimeout(r,1200));return original.call(this);};}
require(${JSON.stringify(path.resolve(__dirname,'../src/main.cjs'))});`);
 let app,sshServer;
 try{
  // A real SSH server on this computer stands in for the HN Group server.
  const sshAuth=[];sshServer=new Server({hostKeys:[utils.generateKeyPairSync('ed25519').private]},client=>{
   client.on('authentication',ctx=>{sshAuth.push(ctx.method);if(ctx.method==='password'&&ctx.username==='charlie'&&ctx.password==='server-pass-582')ctx.accept();else ctx.reject(['password']);});
   client.on('ready',()=>client.on('session',accept=>{const session=accept();session.on('pty',a=>a?.());session.on('window-change',a=>a?.());session.on('env',a=>a?.());session.on('shell',acceptShell=>{const stream=acceptShell();stream.write('Welcome to the HN Group server\r\n$ ');stream.on('data',d=>stream.write(d));});}));
   client.on('error',()=>{});});
  await new Promise(r=>sshServer.listen(0,'127.0.0.1',r));
  app=await electron.launch({timeout:120000,executablePath:require('electron'),args:[...((process.getuid?.()===0||process.env.CI)?['--no-sandbox']:[]),fixture],env:{...process.env,HN_SECURE_NETWORK_TEST:'1',HN_SECURE_NETWORK_FAKE_VPN:'1',HN_SECURE_NETWORK_PROFILE:profileDir,HN_SECURE_NETWORK_SSH_PORT:String(sshServer.address().port),HN_SECURE_NETWORK_PLATFORM:PLATFORM}});
  let page;for(let i=0;i<200;i++){page=app.windows().find(w=>/\/ui\/index\.html$/.test(w.url()));if(page)break;await new Promise(r=>setTimeout(r,100));}assert.ok(page,'approved desktop opens its main window');page.setDefaultTimeout(20000);
  const step=name=>console.log('· '+name);
  const test=(fn,arg)=>app.evaluate(fn,arg);
  const shot=async name=>{await page.evaluate(()=>{document.getElementById('toast').hidden=true;});for(const scheme of ['light','dark']){await page.emulateMedia({colorScheme:scheme});await page.waitForTimeout(450);await page.screenshot({path:path.join(shots,(LINUX?'linux-':'')+name+'-'+scheme+'.png')});}await page.emulateMedia({colorScheme:'light'});};
  const typePin=async pin=>{await page.locator('#pin').waitFor();await page.waitForFunction(()=>document.activeElement?.id==='pin-input');await page.keyboard.type(pin,{delay:40});};
  const terminal=n=>test((_e,n)=>{const t=global.__secureNetworkTest.log.filter(x=>x.terminal)[n]?.terminal;return t?t.output:null;},n);
  // Welcome: sign in with HN Group Auth through the loopback callback, like the default browser does.
  await page.locator('#sign-in').waitFor();await page.waitForTimeout(700);await shot('welcome');
  await page.locator('#sign-in').click();
  const signIn=await test(()=>global.__secureNetworkTest.log.find(x=>x.signIn)?.signIn);
  const start=new URL(signIn);assert.equal(start.origin+start.pathname,'https://vpn.hngroup.org.uk/auth/login');assert.match(start.searchParams.get('app'),/^[a-f0-9]{64}$/);
  await page.getByText('Finish signing in in your browser').waitFor();await page.waitForTimeout(400);await shot('signing-in');
  const done=await fetch('http://127.0.0.1:'+start.searchParams.get('loopback')+'/vpn-callback?code='+'d'.repeat(64));
  assert.equal(done.status,200);assert.match(await done.text(),/HN VPN is ready in HN Secure Access Terminal/);
  step('set up');
  // Set up this PC: a key made here, registered, configuration installed.
  await page.locator('#set-up').waitFor({state:'visible'});
  // Each platform's own words: "computer" and NetworkManager on Linux, "PC" and WireGuard for Windows on Windows.
  await page.getByText(LINUX?'Let’s get this computer ready':'Let’s get this PC ready').waitFor();await page.getByText(LINUX?'WireGuard in NetworkManager':'Install WireGuard for Windows').waitFor();
  await page.waitForTimeout(500);await shot('setup');
  await page.locator('#set-up').click();
  await page.locator('#power').waitFor({state:'visible'});
  const fetched=await test(()=>global.__fixtureLog);
  assert.ok(fetched.filter(x=>x.url.startsWith('/api/')&&x.url!=='/api/app/exchange').every(x=>x.client==='secure-network'),'sign-ins are labelled HN Secure Access Terminal');
  const installed=await test(()=>global.__secureNetworkTest.vpn().controller.installed);
  assert.match(installed,/PrivateKey = [A-Za-z0-9+/]{43}=/);assert.ok(!installed.includes('<this device'),'the private key made here is in the configuration');
  await page.waitForTimeout(500);await shot('disconnected');
  assert.equal(await page.locator('#workspace-menu').count(),0,'no second menu or header');
  assert.equal(await page.locator('#connection-secondary').isVisible(),false,'no Quick connect');
  for(const item of await page.locator('.nav').all()){assert.ok(await item.evaluate(e=>{const r=e.getBoundingClientRect(),bar=e.closest('.titlebar').getBoundingClientRect();return r.top>=bar.top&&r.bottom<=bar.bottom&&r.right<=innerWidth-140;}),'navigation fits native titlebar');}
  step('spring and compact layout');
  const orb=page.locator('#power'),bounds=await orb.boundingBox();
  await page.mouse.move(bounds.x+bounds.width/2,bounds.y+bounds.height/2);await page.mouse.down();await page.mouse.move(bounds.x+bounds.width/2+90,bounds.y+bounds.height/2+40,{steps:8});
  await page.waitForTimeout(100);assert.notEqual(await orb.evaluate(e=>getComputedStyle(e).translate),'none','drag drives spring');await page.mouse.up();
  assert.equal(await page.locator('#pin').isVisible(),false,'dragging never connects');
  await page.waitForTimeout(1800);assert.ok(await orb.evaluate(e=>Math.abs(parseFloat(getComputedStyle(e).translate)||0)<1),'spring settles');
  await page.emulateMedia({reducedMotion:'reduce'});assert.equal(await orb.locator('.halo').evaluate(e=>getComputedStyle(e).animationName),'none');await page.emulateMedia({reducedMotion:'no-preference'});
  await app.evaluate(({BrowserWindow})=>BrowserWindow.getAllWindows().find(w=>w.getTitle()==='HN Secure Access Terminal').setSize(900,640));
  await page.waitForTimeout(400);for(const item of await page.locator('.nav').all()){assert.ok(await item.evaluate(e=>{const r=e.getBoundingClientRect();return r.top>=0&&r.bottom<=48&&r.right<=innerWidth-140;}),'top navigation fits 900px window');}assert.ok(await page.locator('#toggle').evaluate(e=>{const b=e.getBoundingClientRect();return b.left>=0&&b.right<=innerWidth&&b.top>=0&&b.bottom<=innerHeight;}),'connect fits minimum window');
  assert.ok(await page.locator('#main').evaluate(e=>e.scrollHeight<=e.clientHeight+1),'connection screen fits minimum window without scrolling');
  await shot('disconnected-small');
  await app.evaluate(({BrowserWindow})=>BrowserWindow.getAllWindows().find(w=>w.getTitle()==='HN Secure Access Terminal').setSize(1080,760));
  step('pin');
  // Connecting always asks for the PIN: a wrong one shakes and is refused by the server, the right one connects.
  await page.locator('#power').click();await typePin('111111');
  await page.locator('#pin-message',{hasText:'4 tries left'}).waitFor();assert.equal(await page.locator('#pin-input').inputValue(),'','a wrong PIN is cleared');
  assert.equal(await test(()=>global.__secureNetworkTest.vpn().connected),false,'a wrong PIN never connects');
  await page.waitForTimeout(500);await shot('pin');
  await page.keyboard.press('Escape');await page.locator('#layer').waitFor({state:'hidden'});
  assert.equal(await test(()=>global.__secureNetworkTest.vpn().connected),false);
  await page.locator('#toggle').click();await typePin('246810');
  await page.locator('#hero.transitioning').waitFor();assert.equal(await page.locator('#toggle').isDisabled(),true,'transition cannot be submitted twice');await page.screenshot({path:path.join(shots,(LINUX?'linux-':'')+'connecting.png')});
  await page.locator('#hero-title',{hasText:'Connected'}).waitFor();await page.locator('#layer').waitFor({state:'hidden'});
  assert.equal((await test(()=>global.__fixtureLog)).filter(x=>x.url==='/api/app/verify-pin').length,2,'every attempt is checked by the server');
  await page.locator('[data-page=settings]').click();await page.locator('#tile-ip',{hasText:'217.154.34.205'}).waitFor();await page.getByText('Reachable for SSH').waitFor();await page.locator('[data-page=connection]').click();await page.waitForTimeout(600);await shot('connected');
  const state=await page.evaluate(()=>window.secureNetwork.state());
  assert.ok(!JSON.stringify(state).includes(token),'the VPN token never reaches the window');
  assert.deepEqual(Object.keys(await page.evaluate(()=>window.secureNetwork)).sort(),['action','onDialog','onGo','state','subscribe']);
  await page.locator('#connection-secondary',{hasText:'Copy SSH'}).click();
  assert.equal(await app.evaluate(({clipboard})=>clipboard.readText()),'ssh root@10.88.0.1');
  await page.evaluate(()=>drawTraffic({down:[100,300,140,2400,800,600],up:[20,40,30,700,60,40]}));
  assert.ok((await page.locator('#graph-down').getAttribute('d')).startsWith('M'),'graph draws supplied fixture readings');await page.screenshot({path:path.join(shots,(LINUX?'linux-':'')+'traffic.png')});
  step('ssh');
  // SSH opens in its own terminal window (here, with pipes), to a real local SSH server: the password is typed
  // in the app and handed over once, keys are never offered, and the server's identity is confirmed in the app.
  await page.locator('[data-page=ssh]').click();assert.equal(await page.locator('#ssh-user').inputValue(),'root','root by default');
  await page.locator('#ssh-user').fill('charlie');await page.locator('#ssh-password').fill('server-pass-582');await page.waitForTimeout(400);await shot('ssh');
  await page.locator('#ssh-password').press('Enter');
  assert.equal(await page.locator('#ssh-password').inputValue(),'','the password field is cleared straight away');
  await page.locator('#dialog',{hasText:'Check the HN Group server'}).waitFor();await page.locator('#dialog-detail',{hasText:'SHA256:'}).waitFor();await page.waitForTimeout(500);await shot('ssh-trust');
  assert.equal(await page.evaluate(()=>document.activeElement?.dataset.choice),'cancel','the safe choice has focus');
  await page.locator('#dialog [data-choice=trust]').click();
  await page.waitForFunction(()=>window.secureNetwork.state().then(s=>s.ssh.last?.status==='open'));
  for(let i=0;i<100&&!String(await terminal(0)).includes('Welcome to the HN Group server');i++)await page.waitForTimeout(100);
  assert.match(await terminal(0),/Welcome to the HN Group server/);
  await test(()=>global.__secureNetworkTest.log.filter(x=>x.terminal)[0].terminal.child.stdin.write('uptime\n'));
  for(let i=0;i<50&&!String(await terminal(0)).includes('uptime');i++)await page.waitForTimeout(100);assert.match(await terminal(0),/uptime/);
  await page.locator('#ssh-status',{hasText:'Signed in'}).waitFor();await page.waitForTimeout(300);await shot('ssh-open');
  assert.ok(sshAuth.length&&sshAuth.every(m=>m!=='publickey'),'no SSH key is ever offered: '+sshAuth.join(','));assert.ok(sshAuth.includes('password'));
  const afterSSH=await page.evaluate(()=>window.secureNetwork.state());assert.ok(!JSON.stringify(afterSSH).includes('server-pass-582'),'the password never reaches the window state');
  const saved=fs.readFileSync(path.join(profileDir,'ssh.json'),'utf8');assert.ok(!saved.includes('server-pass-582'));assert.equal(JSON.parse(saved).username,'charlie');assert.match(JSON.parse(saved).fingerprint,/^SHA256:/);
  step('wrong password');
  // A wrong password is refused in the SSH window and reported in the app; the identity isn't asked again.
  await page.locator('#ssh-password').fill('not-the-password');await page.locator('#ssh-open').click();
  await page.locator('#ssh-status.error',{hasText:LINUX?'didn’t accept the sign-in':'didn’t accept that username and password'}).waitFor();
  assert.equal(await page.locator('#dialog').isVisible(),false);
  step('profile');
  // Profile.
  await page.locator('[data-page=profile]').click();await page.getByText('Where you’re signed in').waitFor();await page.getByText('VPN administrator').waitFor();
  await page.waitForFunction(()=>getComputedStyle(document.querySelector('.profile-top .avatar')).backgroundImage.includes('data:image/png'));await page.waitForTimeout(500);await shot('profile');
  await page.locator('.item button',{hasText:'Sign out'}).click();await page.locator('#dialog',{hasText:'Sign out of that device?'}).waitFor();await page.locator('#dialog [data-choice=ok]').click();await page.getByText('Signed out of that device.').waitFor();
  step('settings');
  // Settings: preferences and an update, verified before it installs.
  await page.locator('[data-page=settings]').click();await page.locator('[data-pref=connectOnLaunch]').click();
  await page.waitForFunction(()=>window.secureNetwork.state().then(s=>s.prefs.connectOnLaunch===true));
  await page.locator('#version',{hasText:LINUX?'for Linux':'for Windows'}).waitFor();await page.getByText(LINUX?'Open when I sign in':'Open when I sign in to Windows',{exact:true}).waitFor();
  await page.locator('#update-button').click();await page.locator('#update-button',{hasText:'Download update'}).waitFor();await page.waitForTimeout(300);await shot('settings');
  await page.locator('#update-button').click();await page.locator('#update-button',{hasText:'Install and restart'}).waitFor();await page.locator('#update-button').click();
  await page.waitForFunction(()=>new Promise(r=>setTimeout(()=>r(true),300)));
  assert.ok((await test(()=>global.__secureNetworkTest.log.some(x=>x.install))),'the verified installer would run');
  assert.ok((await test(()=>global.__secureNetworkTest.log.find(x=>x.install).install)).endsWith(RELEASE.file),'this platform’s own release');
  step('ssh while disconnected');
  // Disconnect, then SSH while disconnected asks for the PIN first and connects.
  await page.locator('[data-page=connection]').click();await page.locator('#toggle',{hasText:'Disconnect'}).click();await page.locator('#hero.transitioning').waitFor();await page.screenshot({path:path.join(shots,(LINUX?'linux-':'')+'disconnecting.png')});await page.locator('#hero-title',{hasText:'Disconnected'}).waitFor();
  await page.locator('[data-page=ssh]').click();await page.locator('#ssh-password').fill('server-pass-582');await page.locator('#ssh-open').click();
  await page.locator('#pin-title',{hasText:'connect and open SSH'}).waitFor();await typePin('246810');
  await page.waitForFunction(()=>window.secureNetwork.state().then(s=>s.vpn.connected&&s.ssh.opened===3));
  for(let i=0;i<100&&!String(await terminal(2)).includes('Welcome to the HN Group server');i++)await page.waitForTimeout(100);assert.match(await terminal(2),/Welcome to the HN Group server/);
  step('tray');
  // The tray's Connect opens the window on the PIN.
  await page.locator('[data-page=connection]').click();await page.locator('#toggle',{hasText:'Disconnect'}).click();await page.locator('#hero-title',{hasText:'Disconnected'}).waitFor();
  await test(({BrowserWindow})=>BrowserWindow.getAllWindows()[0].webContents.send('sn:go',{page:'connection',connect:true}));await page.locator('#pin').waitFor();await page.locator('#pin-cancel').click();await page.locator('#layer').waitFor({state:'hidden'});
  step('sign out');
  // Sign out (asked in the window first) removes this PC from the VPN.
  await page.locator('[data-page=settings]').click();await page.locator('#sign-out').click();await page.locator('#dialog',{hasText:'Sign out of HN Secure Access Terminal?'}).waitFor();await page.waitForTimeout(450);await shot('sign-out');
  await page.locator('#dialog [data-choice=ok]').click();await page.locator('#sign-in').waitFor({state:'visible'});
  assert.equal(await test(()=>global.__secureNetworkTest.vpn().controller.installed),null,'signing out removes the VPN configuration');
  assert.ok(!fs.existsSync(path.join(profileDir,'vpn.enc')),'and the saved sign-in');
  assert.deepEqual(await test(()=>global.__nativeDialogs),[],'no plain Windows boxes');
  await test(()=>{for(const x of global.__secureNetworkTest.log)if(x.terminal)x.terminal.child.kill();});
  console.log((LINUX?'Linux':'Windows')+' Secure Access Terminal desktop passed: sign-in, setup, PIN before every connection, SSH in its own window, profile, settings, verified update and sign-out. Screenshots in windows-vpn-app/screenshots.');
 }finally{await app?.evaluate(({app})=>{for(const x of global.__secureNetworkTest?.log||[])if(x.terminal)x.terminal.child.kill();setTimeout(()=>app.exit(0),50);}).catch(()=>{});await app?.close().catch(()=>{});sshServer?.close();fs.rmSync(dir,{recursive:true,force:true});}
})().catch(e=>{console.error(e);process.exitCode=1;});
