'use strict';
const{test}=require('node:test'),assert=require('node:assert/strict');
const{TrafficMonitor,parse}=require('../src/traffic.cjs');
test('rates use elapsed time, reset across sessions and counter resets, and retain at most 60 readings',async()=>{
 let counters=[100,200],time=0;const t=new TrafficMonitor({read:async()=>counters,now:()=>time});
 await t.sample('first');assert.deepEqual(t.snapshot(),{down:[],up:[]});
 time=2000;counters=[4196,1224];await t.sample('first');assert.deepEqual(t.snapshot(),{down:[2048],up:[512]});
 time=4000;counters=[2,3];await t.sample('first');assert.deepEqual(t.snapshot(),{down:[],up:[]});
 for(let i=0;i<100;i++){time+=2000;counters=counters.map(x=>x+2000);await t.sample('first');}assert.equal(t.snapshot().down.length,60);
 await t.sample(null);assert.deepEqual(t.snapshot(),{down:[],up:[]});await t.sample('second');assert.deepEqual(t.snapshot(),{down:[],up:[]});
});
test('unavailable counters clear readings and a disconnected or superseded request cannot publish',async()=>{
 let resolve;const t=new TrafficMonitor({read:()=>new Promise(r=>resolve=r)});
 const pending=t.sample('first');await t.sample(null);resolve([100,200]);await pending;assert.deepEqual(t.snapshot(),{down:[],up:[]});
 t.read=async()=>{throw Error('unavailable');};await t.sample('second');assert.deepEqual(t.snapshot(),{down:[],up:[]});
});
test('counter parser rejects keys, partial output and invalid numbers',()=>{
 for(const text of ['', '1', '1 2 3', '-1 2', 'NaN 3','Infinity 4','secretkey 2'])assert.throws(()=>parse(text));
 assert.deepEqual(parse('1024 2048\n'),[1024,2048]);
});
