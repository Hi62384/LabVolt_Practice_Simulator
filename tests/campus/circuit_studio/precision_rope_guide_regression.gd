extends SceneTree
const M=preload("res://scripts/campus/facilities/circuit_studio/precision_mechanics.gd")
const R=preload("res://scripts/campus/facilities/circuit_studio/precision_rope_route.gd")
const P=preload("res://scripts/campus/facilities/circuit_studio/precision_model.gd")
const Runtime=preload("res://scripts/campus/facilities/circuit_studio/precision_runtime.gd")
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	assert(R.tension(.8,1.0,0.0,2.0,.004)==0.0)
	assert(R.tension(1.0,1.0,-1.0,2.0,.004)==0.0)
	assert(R.tension(1.0,1.0,1.0,2.0,.004)>0.0)
	assert(R.tension(1.0,1.0,0.0,2.0,.004)==0.0)
	var wheel:=M.component("pulley",Vector3.ZERO)
	var g:=R.guide(wheel)
	var start:=Vector3(-.15,0,0);var end:=Vector3(.15,0,0)
	assert(R.contacts(start,end,[g],[wheel.id]).size()==1)
	assert(R.contacts(start+Vector3.UP,end+Vector3.UP,[g],[wheel.id]).is_empty())
	assert(R.contacts(start,end,[g],[]).size()==1)
	var points:=R.slack_points([start,end],.4)
	var length:=0.0
	for i in range(points.size()-1):length+=Vector3(points[i]).distance_to(points[i+1])
	assert(absf(length-.4)<.001)
	var rail:=M.component("linear_rail",Vector3(0,.2,0))
	var carriage:=M.component("linear_carriage",Vector3(.01,.2,0))
	carriage=M.snap_to(carriage,rail)
	assert(M.part_error(rail).is_empty() and M.part_error(carriage).is_empty())
	assert(not M.guide_pair(rail,carriage).is_empty())
	assert(M.allowed_overlap(rail,carriage))
	assert(M.guide_links([rail,carriage]).size()==1)
	assert(R.traction_limit(20.0,0.0,PI)==0.0)
	assert(R.traction_limit(20.0,.3,PI)>0.0 and R.traction_limit(20.0,.3,PI)<40.0)
	var skew:=g.duplicate();skew.center=Vector3(.10,.006,.0);skew.axis=Vector3(.08,1.0,0).normalized()
	assert(not R.solve(Vector3(-.15,0,.12),Vector3(.25,0,.12),[g,skew]).is_empty())
	var tail:=R.broken_tail(Vector3(0,.04,0),.12,0.0,1.0)
	var tail_length:=0.0
	for i in range(tail.size()-1):
		assert(tail[i+1].y>=0.0)
		tail_length+=tail[i].distance_to(tail[i+1])
	assert(absf(tail_length-.12)<.0001)
	_loaded_guides()
	_open_ended_guide()
	_loaded_rope()
	print("PRECISION_ROPE_GUIDE PASS")
	quit(0)

func _loaded_guides() -> void:
	var runtime:=Runtime.new()
	var rail:=M.component("linear_rail",Vector3(0,.4,0))
	var slide:=M.snap_to(M.component("linear_carriage",Vector3(0,.4,0)),rail)
	slide.parameters.guide_friction=0.0;slide.parameters.guide_damping=0.0;slide.parameters.guide_load=100000.0
	var design:=P.empty("Free rail and carriage");design.parts=[rail,slide];design.joints=[];design.simulation={"fixed":false,"gravity":0.0}
	design=P.with_contacts(design)
	assert(runtime.configure(design).is_empty())
	assert(runtime._environment.passive_guides.size()==1)
	var first: Dictionary=runtime._bodies[runtime._body_for[rail.id]]
	var second: Dictionary=runtime._bodies[runtime._body_for[slide.id]]
	assert(first!=second)
	second.velocity=Vector3(.1,.05,0)
	var momentum: Vector3=second.velocity*float(second.mass)
	runtime.advance(.002)
	assert(first.velocity.x>0.0,"A free rail must receive the carriage reaction")
	assert((Vector3(first.velocity)*float(first.mass)+Vector3(second.velocity)*float(second.mass)-momentum).length()<.00001)
	assert(absf(float(second.velocity.x)-float(first.velocity.x))<.0001)
	assert(float(runtime.snapshot().measurements[slide.id].guide_force)>0.0)
	for i in 10:runtime.advance(.002)
	assert(float(second.velocity.y)>.01,"Axial movement remains free")
	runtime.close()
	design.simulation.fixed=true;design.parts[1].parameters.guide_load=.01
	assert(runtime.configure(design).is_empty())
	var moving: Dictionary=runtime._bodies[runtime._body_for[slide.id]]
	moving.velocity=Vector3(.1,0,0)
	runtime.advance(.002)
	assert(runtime.snapshot().measurements[slide.id].guide_failed,"Guide load rating must affect the constraint")
	runtime.close()

func _open_ended_guide() -> void:
	var runtime:=Runtime.new()
	var rail:=M.component("linear_rail",Vector3(0,.5,0))
	var slide:=M.snap_to(M.component("linear_carriage",Vector3(0,.5,0)),rail)
	slide.parameters.guide_friction=0.0;slide.parameters.guide_damping=0.0;slide.parameters.guide_load=100000.0
	var design:=P.empty("Open-ended rail");design.parts=[rail,slide];design.joints=[];design.simulation={"fixed":true,"gravity":0.0}
	design=P.with_contacts(design)
	assert(runtime.configure(design).is_empty())
	var body: Dictionary=runtime._bodies[runtime._body_for[slide.id]]
	var reach: float=runtime._environment.passive_guides[0].reach
	body.velocity=Vector3(0,.5,0)
	for i in ceili((reach+.05)/.001):runtime.advance(.002)
	assert(bool(runtime._environment.passive_guides[0].get("detached",false)),"Carriage can leave an open rail")
	assert(float(body.velocity.y)>.4,"Open rail must not stop axial velocity")
	runtime.close()

func _loaded_rope() -> void:
	var runtime:=Runtime.new()
	var pulley:=M.component("pulley",Vector3(0,.4,0))
	var a:=M.component("attachment_hook",Vector3(-.14,.4,.1))
	var b:=M.component("attachment_hook",Vector3(.14,.4,.1))
	var left:=P.block("softwood",Vector3(-.14,.4,.127),Vector3(.04,.04,.04))
	var right:=P.block("softwood",Vector3(.14,.4,.127),Vector3(.04,.04,.04))
	a.parameters.break_force=100000.0
	var design:=P.empty("Loaded rope around pulley")
	design.parts=[pulley,left,right,a,b]
	design.joints=[{"a":left.id,"b":a.id,"kind":"fixed"},{"a":right.id,"b":b.id,"kind":"fixed"},{"a":a.id,"b":b.id,"kind":"rope"},{"a":a.id,"b":pulley.id,"kind":"rope_guide"}]
	design.simulation={"fixed":true,"gravity":0.0}
	design=P.with_contacts(design)
	var problem:=runtime.configure(design)
	assert(problem.is_empty(),problem)
	for i in 5:runtime.advance(.002)
	assert(absf(runtime.mechanical.angular_velocity(pulley.id))<.00001,"No spontaneous rope motor")
	var body: Dictionary=runtime._bodies[runtime._body_for[b.id]]
	body.velocity=Vector3(.10,0,.04)
	# Pull on the positive tangent and rotate the otherwise unpowered pulley.
	runtime.advance(.002)
	var reading: Dictionary=runtime.snapshot().measurements[pulley.id]
	assert(float(reading.get("rope_torque",0.0))>0.0,"Rope must transfer torque to the wheel")
	assert(absf(runtime.mechanical.angular_velocity(pulley.id))>0.0)
	assert(float(reading.rope_tension_low)>=0.0 and float(reading.rope_friction_loss)>=0.0)
	runtime.close()
	design.parts[3].parameters.break_force=.01
	assert(runtime.configure(design).is_empty())
	runtime._bodies[runtime._body_for[b.id]].velocity=Vector3(.1,0,.04)
	runtime.advance(.002)
	assert(runtime.snapshot().measurements[a.id].link_broken,"Breaking rating releases the rope")
	runtime.close()
