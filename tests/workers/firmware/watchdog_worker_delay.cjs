'use strict';
// Test-only Node preload. The production worker inherits execArgv; no game or
// guest configuration field can enable this delay. Reproduce slow cold imports
// and a stalled command without modifying the emulator or its instruction limits.
const {isMainThread,parentPort}=require('node:worker_threads');
const wait=ms=>Atomics.wait(new Int32Array(new SharedArrayBuffer(4)),0,0,ms);
if(!isMainThread){
  if(process.env.LABVOLT_TEST_SLOW_WORKER==='startup')wait(2500);
  if(process.env.LABVOLT_TEST_SLOW_WORKER==='tick'){
    // The preload is executed before bridge.cjs registers its own handler.
    // MessagePort listeners run in registration order.
    parentPort.on('message',req=>{if(req.op==='group_tick')wait(7000);});
  }
}
