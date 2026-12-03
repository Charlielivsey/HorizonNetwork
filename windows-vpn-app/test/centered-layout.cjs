'use strict';
const {chromium}=require('playwright'),assert=require('node:assert/strict'),path=require('node:path');
(async()=>{const browser=await chromium.launch({headless:true,args:['--no-sandbox']});try{
 const page=await browser.newPage({viewport:{width:900,height:640}}),errors=[];page.on('pageerror',e=>errors.push(e.message));
 await page.addInitScript(()=>{
  const state={platform:'win32',hostname:'Test PC',version:'3.0.2',prefs:{theme:'dark'},update:{},ssh:{username:'root',host:'10.88.0.1'},vpn:{signedIn:true,connected:false,ready:true,tools:true,supported:true,user:{email:'charlie@example.test',displayName:'Charlie'},device:{name:'Test PC',address:'10.88.0.9'},server:'10.88.0.1',devices:1,limit:5}};
  window.fixture={state};window.secureNetwork={state:async()=>state,subscribe:fn=>window.fixture.receive=fn,onGo:()=>{},onDialog:()=>{},action:async(name)=>name==='profile'?{result:{user:state.vpn.user,devices:[],sessions:[],activity:[]}}:{result:true}};
 });
 await page.goto('file://'+path.resolve(__dirname,'../ui/index.html'));await page.locator('#toggle').waitFor();await page.waitForTimeout(500);
 const geometry=await page.evaluate(()=>{const main=document.querySelector('.main'),nav=document.querySelector('.titlebar .side'),power=document.getElementById('power'),m=main.getBoundingClientRect(),p=power.getBoundingClientRect();return{overflow:main.scrollHeight-main.clientHeight,center:p.x+p.width/2-(m.x+m.width/2),nav:nav.getBoundingClientRect().toJSON(),buttons:[...nav.querySelectorAll('button.nav')].map(n=>n.getBoundingClientRect().toJSON())};});
 assert.ok(geometry.overflow<=2,JSON.stringify(geometry));assert.ok(Math.abs(geometry.center)<3,JSON.stringify(geometry));for(const b of geometry.buttons)assert.ok(b.x>=220&&b.right<=760,JSON.stringify(geometry));
 assert.equal(await page.locator('#connection-secondary').isVisible(),true);await page.locator('#connection-secondary').click();await page.getByText('SSH command copied.').waitFor();assert.equal(await page.locator('#settings-connection-details').isVisible(),false);await page.screenshot({path:'/tmp/hn-sat-centered-connection.png'});
 await page.locator('[data-page=settings]').click();await page.locator('#settings-connection-details').waitFor();await page.screenshot({path:'/tmp/hn-sat-centered-settings.png'});
 await page.locator('[data-page=connection]').click();await page.locator('#toggle').click();await page.locator('#pin').waitFor();await page.screenshot({path:'/tmp/hn-sat-centered-pin.png'});await page.locator('#pin-cancel').click();
 await page.locator('[data-page=profile]').click();await page.waitForTimeout(400);await page.screenshot({path:'/tmp/hn-sat-centered-profile.png'});assert.deepEqual(errors,[]);console.log('Centered layout and settings diagnostics pass at 900×640.');
 }finally{await browser.close();}})().catch(e=>{console.error(e);process.exitCode=1;});
