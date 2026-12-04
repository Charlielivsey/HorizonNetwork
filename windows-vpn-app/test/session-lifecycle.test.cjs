'use strict';
const {test}=require('node:test'),assert=require('node:assert/strict');
const {VPN,FakeController}=require('../src/session-lifecycle.cjs');
const deferred=()=>{let resolve;const promise=new Promise(r=>resolve=r);return{promise,resolve};};
function fixture(fetcher=async()=>Response.json({user:{email:'one@example.test'},devices:[]})){
 const controller=new FakeController();controller.installed='fixture';
 const vpn=new VPN({vault:{clear(){},save(){}},controller,stateFile:'/nonexistent/sat-test-state',fetcher,reach:async()=>true});vpn.ready=true;vpn.token='one';return{vpn,controller};
}
test('late diagnostic response cannot restore disconnected connection',async()=>{
 const reach=deferred(),{vpn,controller}=fixture();controller.on=true;vpn.reach=()=>reach.promise;
 const polling=vpn.poll();await new Promise(r=>setImmediate(r));assert.equal(vpn.connected,true);
 await vpn.disconnect();reach.resolve(true);await polling;assert.equal(vpn.connected,false);assert.equal(vpn.reachable,null);
});
test('late rejected request cannot clear replacement account',async()=>{
 const response=deferred(),{vpn}=fixture(()=>response.promise);const refreshing=vpn.refresh();
 vpn.token='two';vpn.user={email:'two@example.test'};response.resolve(Response.json({error:'expired'},{status:401}));
 await refreshing;assert.equal(vpn.token,'two');assert.equal(vpn.user.email,'two@example.test');
});
test('refresh requests coalesce for the same account',async()=>{
 const response=deferred();let calls=0;const{vpn}=fixture(()=>{calls++;return response.promise;});
 const first=vpn.refresh(),second=vpn.refresh();response.resolve(Response.json({user:{email:'one@example.test'},devices:[]}));
 await Promise.all([first,second]);assert.equal(calls,1);
});
test('signout response cannot erase a subsequent login',async()=>{
 const response=deferred(),{vpn}=fixture(()=>response.promise);const signingOut=vpn.signOut();assert.equal(vpn.token,null);
 vpn.token='two';response.resolve(Response.json({ok:true}));await signingOut;assert.equal(vpn.token,'two');
});
test('failed disconnect preserves connected state and reports failure',async()=>{
 const{vpn,controller}=fixture();controller.on=true;vpn.connected=true;controller.down=async()=>{};
 await assert.rejects(vpn.disconnect(),/still connected/);assert.equal(vpn.connected,true);assert.match(vpn.error,/still connected/);
});
test('disconnect presentation stages follow controller completion rather than an elapsed timer',async()=>{const {vpn,controller}=fixture();controller.on=true;vpn.connected=true;const stop=deferred(),status=deferred();controller.down=()=>stop.promise;controller.status=()=>status.promise;const task=vpn.disconnect();assert.equal(vpn.snapshot().connectionStage,'stopping');stop.resolve();await new Promise(r=>setImmediate(r));assert.equal(vpn.snapshot().connectionStage,'checking');assert.equal(vpn.snapshot().busy,'disconnecting');status.resolve(false);await task;assert.equal(vpn.snapshot().busy,null);assert.equal(vpn.snapshot().connectionStage,null);assert.equal(vpn.connected,false);});
