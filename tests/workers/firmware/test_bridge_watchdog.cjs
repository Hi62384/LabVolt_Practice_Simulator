'use strict';
const assert=require('node:assert/strict');
const {spawn}=require('node:child_process');
const {createInterface}=require('node:readline');
const {once}=require('node:events');
const fs=require('node:fs');
const path=require('node:path');
const bridge=path.resolve(__dirname,'../../../scripts/firmware_backends/bridge.cjs');
const preload=path.join(__dirname,'watchdog_worker_delay.cjs');
const image=fs.readFileSync(path.resolve(__dirname,'../../../assets/workers/firmware/uno-toggle.hex'),'utf8');
let checks=0;
function check(value,label){assert.ok(value,label);checks++;console.log('PASS '+label);}
class Pipe {
  constructor(delay){
    this.child=spawn(process.execPath,['--require',preload,bridge],{
      env:{...process.env,LABVOLT_TEST_SLOW_WORKER:delay},stdio:['pipe','pipe','pipe']
    });
    this.lines=createInterface({input:this.child.stdout});
    this.pending=null;this.unexpected=[];this.stderr='';
    this.child.stderr.on('data',data=>{this.stderr+=data.toString();});
    this.closed=new Promise(resolve=>this.child.once('close',(code,signal)=>resolve({code,signal})));
    this.child.on('error',error=>this.reject(error));
    this.lines.on('line',line=>{
      let reply;
      try{reply=JSON.parse(line);}catch(error){this.reject(error);return;}
      if(!this.pending){this.unexpected.push(reply);return;}
      const pending=this.pending;this.pending=null;clearTimeout(pending.timer);pending.resolve(reply);
    });
    this.child.on('close',(code,signal)=>this.reject(Error('Child exited before response: '+code+'/'+signal+' '+this.stderr)));
  }
  reject(error){if(!this.pending)return;const pending=this.pending;this.pending=null;clearTimeout(pending.timer);pending.reject(error);}
  request(req,ms=20000){
    assert.equal(this.pending,null);
    return new Promise((resolve,reject)=>{
      const timer=setTimeout(()=>this.reject(Error('Test request timed out: '+req.op)),ms);
      this.pending={resolve,reject,timer};
      this.child.stdin.write(JSON.stringify(req)+'\n',error=>{if(error)this.reject(error);});
    });
  }
  async finish(terminal=false){
    if(!terminal&&this.child.exitCode===null)this.child.stdin.end(JSON.stringify({op:'close'})+'\n');
    let timer;
    try{return await Promise.race([this.closed,new Promise((_,reject)=>{timer=setTimeout(()=>reject(Error('Bridge did not exit')),5000);})]);}
    finally{clearTimeout(timer);if(this.child.exitCode===null)this.child.kill();this.lines.close();}
  }
}
async function ok(pipe,req){const result=await pipe.request(req);assert.equal(result.ok,true,JSON.stringify(result));return result.state;}
async function setup(pipe){
  await ok(pipe,{op:'group_begin'});
  await ok(pipe,{op:'load',board:'uno',image,device_id:'cpu',board_epoch:7});
  await ok(pipe,{op:'group_input',id:'cpu',epoch:7,input:{vcc:5,pins:{D0:5}}});
}
(async()=>{
  const slow=new Pipe('startup');
  try{
    const start=Date.now();
    await setup(slow);
    check(Date.now()-start>=2400,'real worker startup exceeds the old two-second watchdog and still loads');
    let high=false,low=false,elapsed=0;
    for(let seq=1;seq<=12;seq++){
      const s=await ok(slow,{op:'group_tick',dt:.0005,tick_sequence:seq});
      check(s.tick_sequence===seq&&s.elapsed>=0&&s.elapsed<=.0005,'chronological reply '+seq);
      elapsed+=s.elapsed;
      const pin=s.devices.cpu.outputs.D13;
      if(pin===1)high=true;
      if(high&&pin===0){low=true;break;}
      await ok(slow,{op:'group_input',id:'cpu',epoch:7,input:{vcc:5,pins:{D0:5}}});
    }
    check(high&&low&&elapsed>0,'same genuine AVR fixture produces both D13 edges through the pipe');
    const closed=await slow.finish();
    check(closed.code===0&&slow.unexpected.length===0,'normal close flushes only matched responses');
  }finally{if(slow.child.exitCode===null)slow.child.kill();}
  const stalled=new Pipe('tick');
  try{
    await setup(stalled);
    const start=Date.now();
    const result=await stalled.request({op:'group_tick',dt:.0005,tick_sequence:1},9000);
    check(result.ok===false&&/wall time limit during group_tick/.test(result.error),'stalled execution still has a finite watchdog and identifies the operation');
    check(Date.now()-start<8500,'stalled command cannot wait indefinitely');
    const closed=await stalled.finish(true);
    check(closed.code!==0&&stalled.unexpected.length===0,'terminal timeout flushes exactly one error and stops the owned worker');
  }finally{if(stalled.child.exitCode===null)stalled.child.kill();}
  console.log('BRIDGE_WATCHDOG PASS '+checks);
})().catch(error=>{console.error(error);process.exitCode=1;});
