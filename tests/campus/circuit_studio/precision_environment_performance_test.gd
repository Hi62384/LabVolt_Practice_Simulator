extends SceneTree
## Numerical equivalence and full public caller timing, including marshaling,
## contact broad phase and immutable render snapshots rather than kernel only.
const P=preload("res://scripts/campus/facilities/circuit_studio/precision_model.gd")
const R=preload("res://scripts/campus/facilities/circuit_studio/precision_runtime.gd")
const Materials=preload("res://scripts/campus/facilities/circuit_studio/precision_materials.gd")
var checks:=0
var failures: Array=[]

func check(value: bool,label: String) -> void:
	checks+=1
	if not value:failures.append(label);push_error(label)

func _init() -> void:call_deferred("run")

func blocks(count: int,spacing: float=.04) -> Dictionary:
	var design:=P.empty("Batched rigid-body fixture")
	design.parts=[];design.simulation={"fixed":false,"gravity":9.81}
	for i in count:
		var block:=P.block(["abs","ptfe","rubber","softwood"][i%4],Vector3(float(i%32)*spacing,.12,float(i/32)*spacing),Vector3(.02,.02,.02))
		block.rotation=[0,i%5*11,0]
		design.parts.append(block)
	return P.with_contacts(design)

func compare(a: RefCounted,b: RefCounted,label: String) -> void:
	var offset_error:=0.0
	var velocity_error:=0.0
	var yaw_error:=0.0
	var bounds_error:=0.0
	var sleep_agrees:=true
	for i in a._bodies.size():
		var first: Dictionary=a._bodies[i]
		var second: Dictionary=b._bodies[i]
		offset_error=maxf(offset_error,first.offset.distance_to(second.offset))
		velocity_error=maxf(velocity_error,first.velocity.distance_to(second.velocity))
		yaw_error=maxf(yaw_error,absf(float(first.yaw)-float(second.yaw)))
		yaw_error=maxf(yaw_error,absf(float(first.yaw_velocity)-float(second.yaw_velocity)))
		bounds_error=maxf(bounds_error,first.bounds.position.distance_to(second.bounds.position))
		bounds_error=maxf(bounds_error,first.bounds.size.distance_to(second.bounds.size))
		sleep_agrees=sleep_agrees and first.sleeping==second.sleeping
	check(offset_error<.000002,label+" translational positions agree")
	check(velocity_error<.000002,label+" velocities and material friction agree")
	check(yaw_error<.000002,label+" yaw and rotational friction agree")
	check(bounds_error<.000002,label+" contact bounds agree")
	check(sleep_agrees,label+" sleep state agrees")

func benchmark(design: Dictionary,reference: bool) -> Dictionary:
	var runtime:=R.new()
	check(runtime.configure(design).is_empty(),"Configure full 1024-body caller benchmark")
	if reference:runtime._environment._fast_kernel=null
	var started:=Time.get_ticks_usec()
	for _i in 30:runtime.advance(1.0/60.0);runtime.snapshot()
	var falling_ms:=float(Time.get_ticks_usec()-started)/30000.0
	started=Time.get_ticks_usec()
	for _i in 60:runtime.advance(1.0/60.0);runtime.snapshot()
	var settled_ms:=float(Time.get_ticks_usec()-started)/60000.0
	var snapshot: Dictionary=runtime.snapshot()
	check(snapshot.parts.size()==1024 and snapshot.ok,"Maximum body count remains finite and produces every visible part")
	check(runtime._bodies.all(func(body):return body.sleeping and body.velocity==Vector3.ZERO),"All maximum-count bodies rest without residual sink or speed")
	runtime.close()
	return {"falling_ms":falling_ms,"settled_ms":settled_ms}

func run() -> void:
	_budget_fixture()
	var design:=blocks(16,.2)
	var native:=R.new()
	var reference:=R.new()
	check(native.configure(design).is_empty() and reference.configure(design).is_empty(),"Configure matching native and reference scenes")
	var has_native: bool=native._environment._fast_kernel!=null
	check(not ClassDB.class_exists("CSharpScript") or has_native,"Mono uses the batched environment kernel")
	reference._environment._fast_kernel=null
	for i in 16:
		for runtime in [native,reference]:
			var body: Dictionary=runtime._bodies[i]
			body.velocity=Vector3(.05*cos(float(i)),.02,.03*sin(float(i)))
			body.yaw_velocity=.5*float(i%3-1)
			runtime._environment._sync_simple_body(body)
	for _i in 12:native.advance(.01);reference.advance(.01)
	compare(native,reference,"Airborne native/reference")
	for _i in 28:native.advance(.01);reference.advance(.01)
	compare(native,reference,"Floor contact native/reference")
	# Rubber released 110 mm above the floor can still be in its second
	# rebound at 400 ms. Keep the original comparison at that time, then
	# require all materials to settle within a bounded one-second window.
	for _i in 60:native.advance(.01);reference.advance(.01)
	compare(native,reference,"Settled contact native/reference")
	check(native._bodies.all(func(body):return body.sleeping and body.velocity==Vector3.ZERO),"Contact and friction put every material to sleep after physical rebound")
	native.configure_environment(-.05);reference.configure_environment(-.05)
	for _i in 4:native.advance(.01);reference.advance(.01)
	compare(native,reference,"Lower floor wakes resting bodies")
	check(native._bodies.all(func(body):return body.velocity.y<0.0 and not body.sleeping),"Sleeping bodies resume gravity after support moves down")
	# The old cached snapshot must also be invalidated by floor projection.
	native.snapshot();reference.snapshot()
	native.configure_environment(.03);reference.configure_environment(.03)
	check(native._bodies.all(func(body):return absf(body.bounds.position.y-.03)<.000001 and body.velocity.y==0.0),"Floor projection corrects support immediately without a rebound")
	check(absf(float(native.snapshot().parts[0].position[1])-.04)<.000001,"Changing the floor invalidates the cached render snapshot")
	native.advance(.01);reference.advance(.01)
	compare(native,reference,"Raised floor native/reference")
	check(native._bodies.all(func(body):return absf(body.bounds.position.y-.03)<.000001),"Changed floor clamps every resting body to actual support height")
	# Runtime snapshots must remain isolated even when they reuse cached poses.
	var snapshot: Dictionary=native.snapshot()
	snapshot.parts[0].position[0]=999.0
	check(float(native.snapshot().parts[0].position[0])!=999.0,"Cached public snapshots cannot mutate simulation state")
	# Independent material rebound regression: do not pass the sleep checks
	# by removing or suppressing the actual physical rebound.
	var impact:=P.empty("Material rebound")
	impact.parts=[P.block("rubber",Vector3(0,.01,0),Vector3.ONE*.02),P.block("ptfe",Vector3(.2,.01,0),Vector3.ONE*.02)]
	impact.simulation={"fixed":false,"gravity":9.81};impact=P.with_contacts(impact)
	for runtime in [native,reference]:
		runtime.configure_environment(0.0)
		check(runtime.configure(impact).is_empty(),"Configure a material-specific floor impact")
		if runtime==reference:runtime._environment._fast_kernel=null
		for body in runtime._bodies:
			body.velocity=Vector3(0,-1,0)
			runtime._environment._sync_simple_body(body)
		runtime.advance(.008)
		for i in 2:
			var expected: float=(1.0+9.81*.008)*Materials.restitution(str(impact.parts[i].material))
			check(absf(float(runtime._bodies[i].velocity.y)-expected)<.000002 and not runtime._bodies[i].sleeping,"Material restitution produces the expected upward speed")
	compare(native,reference,"Material rebound native/reference")
	check(float(native._bodies[0].velocity.y)>float(native._bodies[1].velocity.y)*5.0,"Rubber rebounds more strongly than PTFE")
	for _i in 100:native.advance(.01);reference.advance(.01)
	compare(native,reference,"Rebound settles native/reference")
	check(native._bodies.all(func(body):return body.sleeping and body.velocity==Vector3.ZERO),"Rebounding bodies settle without perpetual jitter")
	# Exercise the native broad-phase candidate path, including a fixed body
	# and genuine momentum transfer rather than only separated falling parts.
	for fixed in [false,true]:
		var colliding:=P.empty("Contact pair equivalence")
		colliding.parts=[P.block("abs",Vector3(-.05,.02,0),Vector3.ONE*.02),P.block("abs",Vector3(.05,.02,0),Vector3.ONE*.02)]
		colliding.simulation={"fixed":fixed,"gravity":0.0};colliding=P.with_contacts(colliding)
		check(native.configure(colliding).is_empty() and reference.configure(colliding).is_empty(),"Configure native/reference physical contact pair")
		reference._environment._fast_kernel=null
		for runtime in [native,reference]:
			runtime.configure_environment(0.0)
			for i in 2:
				if runtime._bodies[i].fixed:continue
				runtime._bodies[i].velocity=Vector3(.5 if i==0 else -.5,0,0)
				runtime._environment._sync_simple_body(runtime._bodies[i])
		for _i in 25:native.advance(.01);reference.advance(.01)
		compare(native,reference,"Physical contact native/reference fixed="+str(fixed))
		var collision_state: Dictionary=native.snapshot()
		check(P.center(collision_state.parts[0]).distance_to(P.center(collision_state.parts[1]))>=.01999,"Contact prevents constituent boxes from interpenetrating")
		if fixed:
			check(float(native._bodies[1].velocity.x)>=-1e-6,"Fixed-body contact removes approaching velocity")
		else:
			var first: Vector3=native._bodies[0].velocity
			var second: Vector3=native._bodies[1].velocity
			check(first.x<0.0 and second.x>0.0 and (first+second).length()<.000002,"Material rebound preserves momentum and reverses approaching motion")
	var fast:=P.empty("Thin workshop wall")
	fast.parts=[P.block("abs",Vector3(-.1,.04,0),Vector3.ONE*.02)]
	fast.simulation={"fixed":false,"gravity":0.0};fast=P.with_contacts(fast)
	check(native.configure(fast).is_empty(),"Configure fast translated body")
	var wall:=AABB(Vector3(-.002,0,-.1),Vector3(.004,.2,.2))
	native.configure_environment(0.0,func(bounds: AABB):return not bounds.intersects(wall))
	native._bodies[0].velocity=Vector3(30.0,0,0)
	native._environment._sync_simple_body(native._bodies[0])
	native.advance(.01)
	check(float(native.snapshot().parts[0].position[0])<-.012,"Swept body contact catches a thin wall even when the final pose would be clear beyond it")
	check(native._bodies[0].velocity==Vector3.ZERO,"Swept workshop contact removes crossing momentum")
	native.close();reference.close()
	var full:=blocks(1024)
	var native_timing:=benchmark(full,false)
	var reference_timing:=benchmark(full,true)
	print("PRECISION_ENVIRONMENT_CALLER_TIMING native=",native_timing," reference=",reference_timing," bodies=1024 includes=advance+snapshot")
	if failures.is_empty():print("PRECISION_ENVIRONMENT_PERFORMANCE_PASS ",checks)
	else:print("PRECISION_ENVIRONMENT_PERFORMANCE_FAIL ",checks," ",failures)
	quit(0 if failures.is_empty() else 1)

func _budget_fixture() -> void:
	var runtime: RefCounted=R.new()
	var design:=blocks(16)
	check(runtime.configure(design).is_empty(),"Configure workload budget regression")
	var previous:=float(runtime.time)
	runtime.advance(.025,1)
	check(float(runtime.time)>previous and float(runtime.time)<.025,"Tiny CPU budget retains unfinished physical time")
	var remaining: float=runtime._clock
	check(absf(remaining+float(runtime.time)-.025)<1e-8,"Deferred time is conserved")
	check(runtime.last_budget_usec==1 and runtime.last_work_usec>=0,"Interactive workload metrics are populated")
	var guard:=0
	while float(runtime._clock)>.0005 and guard<10:
		runtime.advance(.0005)
		guard+=1
	check(float(runtime.time)>previous and float(runtime._clock)<.001,"Unbudgeted verification drains queued time")
	runtime.close()
