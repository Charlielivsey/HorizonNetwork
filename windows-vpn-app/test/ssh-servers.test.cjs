'use strict';
const{test}=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),os=require('node:os'),path=require('node:path'),net=require('node:net');
const{Terminals}=require('../src/terminal.cjs'),{SERVERS,findServer}=require('../src/ssh-servers.cjs');
const pin='SHA256:'+'A'.repeat(43),secondaryPin='SHA256:'+'B'.repeat(43);
function fixture(){const dir=fs.mkdtempSync(path.join(os.tmpdir(),'hn-ssh-targets-'));return{dir,file:path.join(dir,'ssh.json'),clean(){fs.rmSync(dir,{recursive:true,force:true});}};}
test('registered SSH destinations migrate the primary identity and keep independent pins across restarts',()=>{
 const f=fixture();try{
 fs.writeFileSync(f.file,JSON.stringify({username:'charlie',fingerprint:pin}));
 const make=()=>new Terminals({file:f.file,launch:()=>{},verify:async()=>false});let t=make();
 assert.deepEqual(SERVERS.map(s=>s.host),['10.88.0.1','10.89.0.2']);assert.equal(findServer('public.example'),null);assert.throws(()=>t.select('public.example'),/registered/);
 assert.equal(t.fingerprint,pin);t.select('hn-temp-02');assert.equal(t.host,'10.89.0.2');assert.equal(t.fingerprint,null);
 t.fingerprint=secondaryPin;t.save();t=make();assert.equal(t.serverId,'hn-temp-02');assert.equal(t.fingerprint,secondaryPin);
 t.select('hn-vps');assert.equal(t.fingerprint,pin);t=make();assert.equal(t.fingerprint,pin);t.select('hn-temp-02');assert.equal(t.fingerprint,secondaryPin);
 assert.equal(fs.statSync(f.file).mode&0o777,0o600);
 }finally{f.clean();}
});
test('a pending one-use password handoff stays bound to its original server when selection changes',async()=>{
 const f=fixture();let socket;try{
 let args;const t=new Terminals({file:f.file,launch:a=>{args=a;},verify:async({host})=>host==='10.88.0.1',timeout:3000});
 const opening=t.open({username:'root',password:'synthetic-secret'});
 for(let i=0;!args&&i<100;i++)await new Promise(r=>setTimeout(r,5));assert.ok(args);t.select('hn-temp-02');
 socket=net.connect({host:'127.0.0.1',port:Number(args[0])});socket.setEncoding('utf8');let buffer='';const lines=[];
 socket.on('data',chunk=>{buffer+=chunk;let n;while((n=buffer.indexOf('\n'))>=0){lines.push(JSON.parse(buffer.slice(0,n)));buffer=buffer.slice(n+1);}});
 await new Promise(r=>socket.once('connect',r));socket.write(JSON.stringify({ticket:args[1]})+'\n');await opening;
 for(let i=0;!lines.length&&i<100;i++)await new Promise(r=>setTimeout(r,5));
 assert.equal(lines[0].host,'10.88.0.1');assert.equal(lines[0].password,'synthetic-secret');
 socket.write(JSON.stringify({verify:pin})+'\n');
 for(let i=0;lines.length<2&&i<100;i++)await new Promise(r=>setTimeout(r,5));assert.equal(lines[1].trusted,true);
 assert.equal(t.fingerprint,null);assert.equal(t.last,null);t.select('hn-vps');assert.equal(t.fingerprint,pin);
 assert.ok(!fs.readFileSync(f.file,'utf8').includes('synthetic-secret'));
 }finally{socket?.destroy();f.clean();}
});
