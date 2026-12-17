'use strict';
// SAT SSH destinations are fixed private-network servers, never renderer-supplied addresses.
const SERVERS=Object.freeze([{id:'hn-vps',name:'Fasthosts',host:'10.88.0.1'},{id:'home',name:'Home · Primary',host:'10.231.74.2'}].map(Object.freeze));
const findServer=id=>SERVERS.find(s=>s.id===id)||null;
const net=require('node:net');
function reachable(host,port=22){return new Promise(resolve=>{const socket=net.connect({host,port}),done=ok=>{socket.destroy();resolve(ok);};socket.setTimeout(3500);socket.once('connect',()=>done(true));socket.once('timeout',()=>done(false));socket.once('error',()=>done(false));});}
module.exports={SERVERS,findServer,reachable};
