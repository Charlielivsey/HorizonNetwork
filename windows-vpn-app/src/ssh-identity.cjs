'use strict';
const fs=require('node:fs'),path=require('node:path');const{SERVERS,findServer}=require('./ssh-servers.cjs');
const PRIMARY='10.88.0.1',FINGERPRINT=/^SHA256:[A-Za-z0-9+/]{43}$/,USERNAME=/^[a-z_][a-z0-9_.-]{0,31}$/i;
function initialise(manager){
 manager.username='root';manager.identities={};manager.serverId=SERVERS.find(s=>s.host===manager.host)?.id||'hn-vps';
 try{const saved=JSON.parse(fs.readFileSync(manager.file,'utf8'));if(USERNAME.test(saved.username||''))manager.username=saved.username;
  if(saved.identities&&typeof saved.identities==='object')for(const[key,value]of Object.entries(saved.identities))if(FINGERPRINT.test(value))manager.identities[key]=value;
  // Legacy fingerprints belong only to the original destination (or an explicitly injected test endpoint).
  if(FINGERPRINT.test(saved.fingerprint||''))manager.identities[manager.host+':'+manager.port]=saved.fingerprint;
  const server=findServer(saved.serverId);if(server&&manager.host===PRIMARY){manager.serverId=server.id;manager.host=server.host;}
 }catch{}
 Object.defineProperty(manager,'fingerprint',{get(){return this.identities[this.host+':'+this.port]||null;},set(value){if(value==null)delete this.identities[this.host+':'+this.port];else this.identities[this.host+':'+this.port]=value;}});
}
function save(manager){
 const primaryKey=PRIMARY+':22',keys=Object.keys(manager.identities),custom=!SERVERS.some(s=>s.host===manager.host);
 const legacy=(manager.host===PRIMARY&&keys.every(k=>k===primaryKey))||custom;
 const state=legacy?{username:manager.username,fingerprint:manager.fingerprint}:{username:manager.username,serverId:manager.serverId,identities:manager.identities};
 fs.mkdirSync(path.dirname(manager.file),{recursive:true});fs.writeFileSync(manager.file+'.tmp',JSON.stringify(state),{mode:0o600});fs.renameSync(manager.file+'.tmp',manager.file);
}
function select(manager,id){const server=findServer(id);if(!server)throw Error('Choose a registered HN server.');manager.host=server.host;manager.port=22;manager.serverId=server.id;manager.last=null;save(manager);manager.emit('changed',manager.snapshot());}
function remember(manager,host,port,fingerprint){if(!FINGERPRINT.test(fingerprint))throw Error('Invalid server identity.');manager.identities[host+':'+port]=fingerprint;save(manager);}
module.exports={initialise,save,select,remember};
