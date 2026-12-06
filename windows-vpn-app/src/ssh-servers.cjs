'use strict';
// SAT SSH destinations are fixed private-network servers, never renderer-supplied addresses.
const SERVERS=Object.freeze([{id:'hn-vps',name:'HN VPS',host:'10.88.0.1'},{id:'hn-temp-02',name:'hn-temp-02',host:'10.89.0.2'}].map(Object.freeze));
const findServer=id=>SERVERS.find(s=>s.id===id)||null;
const net=require('node:net');
function reachable(host,port=22){return new Promise(resolve=>{const socket=net.connect({host,port}),done=ok=>{socket.destroy();resolve(ok);};socket.setTimeout(3500);socket.once('connect',()=>done(true));socket.once('timeout',()=>done(false));socket.once('error',()=>done(false));});}
module.exports={SERVERS,findServer,reachable};
