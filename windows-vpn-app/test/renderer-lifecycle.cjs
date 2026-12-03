'use strict';
const {chromium}=require('playwright'),assert=require('node:assert/strict'),path=require('node:path');
(async()=>{const browser=await chromium.launch({headless:true,args:['--no-sandbox']});try{
 const page=await browser.newPage({viewport:{width:1080,height:760}});const errors=[];page.on('pageerror',e=>errors.push(e.message));
 await page.addInitScript(()=>{
  const state={platform:'win32',hostname:'Test PC',version:'3.0.2',prefs:{theme:'dark'},update:{},vpn:{signedIn:true,ready:true,tools:true,supported:true,user:{email:'first@example.test',displayName:'First Person'},device:{name:'Test PC',address:'10.88.0.9'},server:'10.88.0.1',devices:1,limit:5}};
  window.fixture={state,callbacks:{},pending:{},actions:[]};
  window.secureNetwork={state:async()=>state,subscribe:fn=>window.fixture.callbacks.receive=fn,onGo:fn=>window.fixture.callbacks.go=fn,onDialog:fn=>window.fixture.callbacks.dialog=fn,action:async(name)=>{window.fixture.actions.push(name);if(name==='connect')throw Error('Connection interrupted. Try again.');if(name==='avatar'||name==='profile')return new Promise(resolve=>window.fixture.pending[name]=resolve);return{result:true};}};
 });
 await page.goto('file://'+path.resolve(__dirname,'../ui/index.html'));await page.locator('#toggle').waitFor();
 await page.locator('#toggle').click();await page.locator('#pin-input').fill('123456');await page.getByText('Connection interrupted. Try again.').waitFor();
 assert.equal(await page.locator('#pin-input').inputValue(),'');assert.equal(await page.locator('#pin-input').isDisabled(),false);assert.equal(await page.locator('#pin-cancel').isDisabled(),false);
 await page.locator('#pin-cancel').click();await page.locator('[data-page=profile]').click();await page.waitForFunction(()=>!!window.fixture.pending.profile);
 await page.evaluate(()=>{const f=window.fixture;f.state.avatarTag='first';f.callbacks.receive(structuredClone(f.state));});await page.waitForFunction(()=>!!window.fixture.pending.avatar);
 await page.evaluate(()=>{const f=window.fixture;f.state.vpn.signedIn=false;f.state.vpn.user=null;f.state.avatarTag=null;f.callbacks.receive(structuredClone(f.state));f.pending.profile({result:{user:{email:'first@example.test',displayName:'First Person'},devices:[],sessions:[],activity:[]}});f.pending.avatar({result:'data:image/png;base64,OLD'});});
 await page.waitForTimeout(150);assert.equal(await page.locator('#view-welcome').isVisible(),true);
 assert.ok(!(await page.locator('body').innerText()).includes('first@example.test'));assert.ok(!(await page.content()).includes('data:image/png;base64,OLD'));
 assert.deepEqual(errors,[]);console.log('Renderer lifecycle passed: rejected PIN IPC recovers; stale profile/avatar discarded on signout.');
 }finally{await browser.close();}})().catch(e=>{console.error(e);process.exitCode=1;});
