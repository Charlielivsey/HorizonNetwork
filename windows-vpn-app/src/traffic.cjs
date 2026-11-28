'use strict';
const fs=require('node:fs/promises'),{execFile}=require('node:child_process');
const run=(file,args)=>new Promise((resolve,reject)=>execFile(file,args,{timeout:3500,maxBuffer:4096,windowsHide:true},(error,out)=>error?reject(error):resolve(out.trim())));
function parse(text){const values=text.trim().split(/\s+/).map(Number);if(values.length!==2||!values.every(v=>Number.isSafeInteger(v)&&v>=0))throw Error('Invalid counters');return values;}
// Read-only, fixed interface queries: never dump keys or peer identities.
async function readCounters(platform){
 if(platform==='win32')return parse(await run('powershell.exe',['-NoProfile','-NonInteractive','-Command',"$s=Get-NetAdapterStatistics -Name 'hn-vpn' -ErrorAction Stop; Write-Output ([string]$s.ReceivedBytes+' '+[string]$s.SentBytes)"]));
 if(platform==='darwin')return parse(await run('/usr/bin/sudo',['-n','/usr/local/libexec/hn-vpn/hn-vpn-ctl','transfer']));
 if(platform==='linux'){
  const name=await run('nmcli',['-g','GENERAL.DEVICES','connection','show','hn-vpn']);
  if(!/^[a-zA-Z0-9_-]{1,15}$/.test(name))throw Error('VPN interface unavailable');
  return parse((await Promise.all(['rx_bytes','tx_bytes'].map(file=>fs.readFile('/sys/class/net/'+name+'/statistics/'+file,'utf8')))).join(' '));
 }throw Error('Traffic unavailable');
}
class TrafficMonitor{
 constructor({read=()=>readCounters(process.platform),now=()=>performance.now(),changed=()=>{}}={}){Object.assign(this,{read,now,changed,down:[],up:[],previous:null,session:null,pending:false});}
 snapshot(){return{down:[...this.down],up:[...this.up]};}
 reset(session=null){this.session=session;this.previous=null;this.down=[];this.up=[];}
 async sample(session){
  if(!session){if(this.session!==null){this.reset();this.changed();}return;}
  if(this.session!==session)this.reset(session);if(this.pending)return;this.pending=true;
  try{
   const counters=await this.read();if(this.session!==session)return;
   const [rx,tx]=parse(counters.join(' ')),time=this.now(),old=this.previous;this.previous={rx,tx,time};if(!old)return;
   const seconds=(time-old.time)/1000;
   if(seconds<=0||rx<old.rx||tx<old.tx){this.down=[];this.up=[];this.changed();return;}
   this.down=[...this.down,(rx-old.rx)/seconds].slice(-60);this.up=[...this.up,(tx-old.tx)/seconds].slice(-60);this.changed();
  }catch{if(this.session===session){this.previous=null;this.down=[];this.up=[];this.changed();}}finally{this.pending=false;}
 }
}
module.exports={TrafficMonitor,readCounters,parse};
