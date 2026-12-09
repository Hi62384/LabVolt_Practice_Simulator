'use strict';
// Bounded host emulator or conservative group per owned process. Guest has no JS, filesystem or socket syscall API.
const {Worker,isMainThread,parentPort,workerData}=require('node:worker_threads');
// Keep these synchronized with the Godot transport (which also allows pipe latency).
const STARTUP_MS=12000, LOAD_MS=10000, COMMAND_MS=5000;
if(!isMainThread){
  const {Machine}=require('./machine.cjs');const {NativeGroup}=require('../electronics_buses/native_group.cjs');let machine,upload=null,group=null,groupTickSequence=0;
  // Direct Worker callers use the original request/reply API. Only the pipe
  // supervisor opts into this internal readiness handshake.
  if(workerData?.bridgeStartupHandshake===true)parentPort.postMessage({bridge_ready:true});
  parentPort.on('message',req=>{try{let state;
    if(req.op==='group_begin'){group=new NativeGroup();groupTickSequence=0;state={status:'Native group configured'};}
    else if(req.op==='group_input'){if(!group)throw Error('Configure group first');group.input(req.id,req.epoch,req.input);state={status:'Group input accepted'};}
    else if(req.op==='group_tick'){if(!group)throw Error('Configure group first');if(req.tick_sequence!==undefined&&(!Number.isSafeInteger(req.tick_sequence)||req.tick_sequence!==groupTickSequence+1))throw Error('Native group request sequence mismatch');state=group.tick(req.dt);if(req.tick_sequence!==undefined){groupTickSequence=req.tick_sequence;state.tick_sequence=groupTickSequence;}}
    else if(req.op==='image_begin'){if(!req.spec||!['uno','nano','pico'].includes(req.spec.board))throw Error('Invalid image target');upload={...req.spec,image:''};state={status:'Receiving image'};}
    else if(req.op==='image_chunk'){if(!upload||typeof req.data!=='string'||req.data.length>2048||upload.image.length+req.data.length>2800000)throw Error('Image upload limit');upload.image+=req.data;state={status:'Receiving image'};}
    else if(req.op==='image_commit'){if(!upload)throw Error('No pending image');if(upload.device_id!==undefined){if(!group)throw Error('Configure group first');group.add(upload.device_id,upload.board_epoch,upload);state={status:'Group machine loaded'};}else{machine=new Machine(upload);state=machine.snapshot();}upload=null;}
    else if(req.op==='load'){if(req.device_id!==undefined){if(!group)throw Error('Configure group first');group.add(req.device_id,req.board_epoch,req);state={status:'Group machine loaded'};}else{machine=new Machine(req);state=machine.snapshot();}}
    else if(req.op==='tick'&&machine)state=machine.tick(req);
    else if(req.op==='reset'&&machine){machine.reset();state=machine.snapshot();}
    else throw Error('Load firmware before tick/reset');
    parentPort.postMessage({ok:true,state});
  }catch(e){parentPort.postMessage({ok:false,error:String(e.message).slice(0,512)});}});
}else{
  const worker=new Worker(__filename,{workerData:{bridgeStartupHandshake:true},resourceLimits:{maxOldGenerationSizeMb:64,maxYoungGenerationSizeMb:16,stackSizeMb:4}});
  let ready=false,pending=null,sent=false,stopping=false,buffer='',timer;
  const reply=value=>process.stdout.write(JSON.stringify(value)+'\n');
  const operation=()=>pending?.op||'startup';
  const stop=(error=null)=>{
    if(stopping)return;
    stopping=true;clearTimeout(timer);pending=null;sent=false;
    if(error){process.exitCode=1;reply({ok:false,error});}
    process.stdin.pause();
    worker.terminate().catch(()=>{process.exitCode=1;});
  };
  const arm=(ms,error)=>{clearTimeout(timer);timer=setTimeout(()=>stop(error),ms);};
  const dispatch=()=>{
    if(!ready||!pending||sent||stopping)return;
    sent=true;
    const op=operation();
    // Guest instructions and events still have their existing hard budgets.
    // Allow cold JIT and OS scheduling without charging worker bootstrap
    // against the guest execution window. No unbounded request/retry.
    const budget=['load','image_commit'].includes(op)?LOAD_MS:COMMAND_MS;
    arm(budget,'Emulator wall time limit during '+op);
    try{worker.postMessage(pending);}
    catch(e){stop('Emulator request '+op+': '+String(e.message).slice(0,384));}
  };
  arm(STARTUP_MS,'Emulator startup time limit');
  worker.on('message',res=>{
    if(stopping)return; // a late success must not follow a terminal failure
    if(res?.bridge_ready===true){
      if(ready||sent){stop('Unexpected emulator startup acknowledgement');return;}
      ready=true;clearTimeout(timer);dispatch();return;
    }
    if(!ready||!pending||!sent){stop('Unexpected emulator reply');return;}
    clearTimeout(timer);pending=null;sent=false;reply(res);
  });
  worker.on('error',e=>stop('Emulator worker during '+operation()+': '+String(e.message).slice(0,384)));
  worker.on('exit',code=>{
    if(!stopping){stopping=true;clearTimeout(timer);process.exitCode=1;reply({ok:false,error:'Emulator worker exited during '+operation()+' (code '+code+')'});process.stdin.pause();}
    // No process.exit(): stdout must flush the terminal JSON frame before
    // Node exits, especially when Godot uses a Windows nonblocking pipe.
  });
  process.stdin.setEncoding('utf8');
  process.stdin.on('data',data=>{
    if(stopping)return;
    buffer+=data;if(buffer.length>3000000){stop('Protocol size limit');return;}
    let end;
    while(!stopping&&(end=buffer.indexOf('\n'))>=0){
      const line=buffer.slice(0,end);buffer=buffer.slice(end+1);
      try{
        const req=JSON.parse(line);
        if(!req||typeof req!=='object'||Array.isArray(req)||typeof req.op!=='string')throw Error('Invalid emulator request');
        if(req.op==='close'){stop();return;}
        if(pending){stop('One emulator request at a time');return;}
        pending=req;dispatch();
      }catch(e){reply({ok:false,error:String(e.message).slice(0,512)});}
    }
  });
  process.stdin.on('end',()=>stop());
  process.stdin.on('error',()=>stop('Emulator input pipe failed'));
}
