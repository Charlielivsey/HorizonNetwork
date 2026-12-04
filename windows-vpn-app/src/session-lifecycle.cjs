'use strict';
// SAT-specific lifecycle protections. Do not replace the Browser's independently changing controller.
const base=require('./vpn.cjs');
class VPN extends base.VPN{
 constructor(options){super(options);this.operation=0;this.statusFlight=null;this.refreshFlight=null;}
 snapshot(){return{...super.snapshot(),connectionStage:this.connectionStage||null};}
 step(value){this.connectionStage=value;this.note();}
 async call(route,options){const token=this.token,generation=this.generation;try{const value=await super.call(route,options);if(token!==this.token||generation!==this.generation)throw Object.assign(Error('That request belongs to an earlier sign-in.'),{stale:true});return value;}catch(error){if(token!==this.token||generation!==this.generation)throw Object.assign(Error('That request belongs to an earlier sign-in.'),{stale:true});throw error;}}
 async refresh(){
  if(!this.token)return;const token=this.token,generation=this.generation;
  if(this.refreshFlight?.token===token)return this.refreshFlight.promise;
  const valid=()=>token===this.token&&generation===this.generation;
  const flight={token};flight.promise=(async()=>{try{
   const me=await this.call('api/me');if(!valid())return;
   this.user=me.user;this.devices=me.devices||[];this.limit=me.limit||5;
   if(this.deviceId&&!this.devices.some(d=>d.id===this.deviceId)){
    await this.controller.down();if(!valid())return;
    this.removed=true;this.error='This computer was removed from the VPN website. Set it up again before connecting.';
    this.deviceId=null;this.ready=false;this.connected=false;this.saveState();
   }this.note();
  }catch(e){if(!valid()||e.stale)return;if(e.status===401||e.status===403){
   await this.controller.down().catch(()=>{});if(!valid())return;
   this.operation++;this.connected=false;this.forgetToken();this.error=e.status===403?'Your HN account is disabled or no longer permitted to use the VPN. Contact an administrator.':'Your HN VPN sign-in ended. Sign in again.';this.note();
  }}})().finally(()=>{if(this.refreshFlight===flight)this.refreshFlight=null;});this.refreshFlight=flight;return flight.promise;
 }
 async task(name,fn){if(this.busy)return super.task(name,fn);this.operation++;try{return await super.task(name,fn);}finally{this.connectionStage=null;if(!this.busy)this.poll().catch(()=>{});}}
 async poll(){
  if(this.busy)return;const operation=this.operation,token=this.token,generation=this.generation;
  if(this.statusFlight?.operation===operation&&this.statusFlight?.token===token)return this.statusFlight.promise;
  const valid=()=>operation===this.operation&&token===this.token&&generation===this.generation&&!this.busy;
  const flight={operation,token};flight.promise=(async()=>{
   const tools=this.controller.tools(),ready=await this.controller.ready().catch(()=>false);if(!valid())return;
   const connected=ready&&await this.controller.status();if(!valid())return;
   this.tools=tools;this.ready=ready&&!this.removed;this.connected=connected;
   if(!connected){this.reachable=null;this.publicIp=null;this.viaVpn=null;this.lastHandshake=null;this.note();return;}
   this.note();const reachable=await this.reach().catch(()=>false);if(!valid()||!this.connected)return;this.reachable=reachable;
   const[ip]=await Promise.all([this.call('api/ip',{timeout:8000}).catch(()=>null),token?this.refresh():null]);if(!valid()||!this.connected)return;
   const handshake=this.devices.find(d=>d.id===this.deviceId)?.lastHandshake||await this.controller.handshake?.().catch(()=>null)||null;if(!valid()||!this.connected)return;
   this.publicIp=ip?.ip||null;this.viaVpn=typeof ip?.viaVpn==='boolean'?ip.viaVpn:null;this.lastHandshake=handshake;this.note();
  })().finally(()=>{if(this.statusFlight===flight)this.statusFlight=null;});this.statusFlight=flight;return flight.promise;
 }
 connect(){return this.task('connecting',async()=>{if(!this.ready)throw Error('Set up the HN VPN on this computer first.');this.step('starting');await this.controller.up();this.step('checking');let on=false;for(let i=0;i<20;i++){on=await this.controller.status().catch(()=>false);if(on)break;await new Promise(r=>setTimeout(r,250));}if(!on)throw Error('The VPN did not connect. Try again.');this.connected=true;this.reachable=null;this.publicIp=null;this.viaVpn=null;});}
 disconnect(){return this.task('disconnecting',async()=>{this.step('stopping');await this.controller.down();this.step('checking');const on=await this.controller.status();this.connected=on;if(on)throw Error('The VPN is still connected. Try disconnecting again.');this.reachable=null;this.publicIp=null;this.viaVpn=null;this.lastHandshake=null;});}
 async signOut(){this.operation++;this.cancel();const remote=this.token?this.call('api/sign-out',{method:'POST',body:{}}).catch(()=>{}):null;this.forgetToken();this.error='';this.reachable=null;this.publicIp=null;this.viaVpn=null;this.lastHandshake=null;this.note();await remote;}
}
module.exports={...base,VPN};
