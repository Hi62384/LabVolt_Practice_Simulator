extends SceneTree
const M=preload("res://scripts/campus/facilities/circuit_studio/precision_mechanics.gd")
const Art=preload("res://scripts/campus/facilities/circuit_studio/precision_mechanical_geometry.gd")
const P=preload("res://scripts/campus/facilities/circuit_studio/precision_model.gd")
const S=preload("res://scripts/campus/facilities/circuit_studio/precision_subparts.gd")
const Transform=preload("res://scripts/campus/facilities/circuit_studio/precision_transform.gd")
var checks:=0
var errors: Array=[]
var sequence:=0

func _check(condition: bool,message: String) -> void:
	checks+=1
	if not condition:errors.append(message);push_error(message)

func _part(kind: String,at: Vector3=Vector3(0,0.2,0),parameters: Dictionary={}) -> Dictionary:
	sequence+=1
	var part:=M.component(kind,at,"part:"+"%024x"%sequence)
	part.parameters.merge(parameters,true)
	return M.normalize(part)

func _design(parts: Array,joints: Array=[]) -> Dictionary:
	return {"parts":parts,"joints":joints}

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	_compliant_gear_fixture()
	var hook_a:=_part("attachment_hook",Vector3(0,.207,0))
	var hook_b:=_part("attachment_hook",Vector3(.3,.207,0))
	var mount_a:=P.block("steel",Vector3(0,.1,0),Vector3(.1,.2,.1))
	var mount_b:=P.block("steel",Vector3(.3,.1,0),Vector3(.1,.2,.1))
	var rope_joints: Array=[{"a":mount_a.id,"b":hook_a.id,"kind":"fixed"},{"a":mount_b.id,"b":hook_b.id,"kind":"fixed"},{"a":hook_a.id,"b":hook_b.id,"kind":"rope"}]
	_check(M.joint_error(_design([hook_a,hook_b,mount_a,mount_b],rope_joints)).is_empty(),"Mounted hooks accept tension-only rope")
	_check(not M.joint_error(_design([hook_a,hook_b], [{"a":hook_a.id,"b":hook_b.id,"kind":"rope"}])).is_empty(),"Unattached rope endpoints rejected")
	var E=preload("res://scripts/campus/facilities/circuit_studio/precision_electrical.gd")
	var conductor:=P.block("copper",Vector3(0,.1,0),Vector3(.3,.2,.1))
	var contact_a:=_part("attachment_hook",Vector3(-.1,.207,0))
	var contact_b:=_part("attachment_hook",Vector3(.1,.207,0))
	var terminals: Array=[E.new_wire({"part":contact_a.id,"pin":"p0"},{"part":conductor.id,"pin":"p0"}),E.new_wire({"part":contact_b.id,"pin":"p0"},{"part":conductor.id,"pin":"p1"})]
	var hook_design: Dictionary={"parts":[conductor,contact_a,contact_b],"wires":terminals,"joints":[{"a":conductor.id,"b":contact_a.id,"kind":"fixed"},{"a":conductor.id,"b":contact_b.id,"kind":"fixed"}]}
	_check(E.hook_resistors(hook_design).size()==1,"Two arbitrary surface hooks create a conductive material link")
	var copper_resistance: float=E.hook_resistors(hook_design)[0].value
	conductor.material="rubber"
	var insulating:=E.hook_resistors(hook_design)
	_check(insulating.is_empty() or float(insulating[0].value)>copper_resistance*1000.0,"Insulator cannot conduct like copper")
	_check(E.visible_terminals(conductor,{"wires":[]}).is_empty(),"Unwired blocks no longer expose Bulk pins")
	_check(E.terminals(contact_a).size()==1,"Hook exposes one electrical contact")
	var pulley_a:=_part("pulley",Vector3(0,.2,0),{"radius":.02})
	var pulley_b:=_part("pulley",Vector3(.2,.2,0),{"radius":.04})
	var belt: Dictionary={"a":pulley_a.id,"b":pulley_b.id,"kind":"belt"}
	var drive:=M.new()
	_check(drive.configure(_design([pulley_a,pulley_b],[belt])).is_empty(),"Open belt configures across separated pulleys")
	drive.apply_input(pulley_a.id,{"torque":.01})
	for step in 100:drive.advance(.001,{})
	_check(absf(drive.angular_velocity(pulley_a.id))>.001 and absf(drive.angular_velocity(pulley_b.id)*2.0-drive.angular_velocity(pulley_a.id))<.0001,"Belt transmits same-direction speed and 2:1 ratio")
	drive.release_native()
	var weak_belt_a:=pulley_a.duplicate(true);var weak_belt_b:=pulley_b.duplicate(true)
	weak_belt_a.parameters.drive_force_limit=.1;weak_belt_b.parameters.drive_force_limit=.1
	weak_belt_b.parameters.load_torque=.1
	_check(drive.configure(_design([weak_belt_a,weak_belt_b],[belt])).is_empty(),"Limited traction belt configures")
	drive.apply_input(pulley_a.id,{"torque":.05})
	for step in 100:drive.advance(.001,{})
	var slipping: Dictionary=drive.snapshot().parts[pulley_a.id]
	_check(slipping.flex_drive_status=="slipping" and absf(drive.angular_velocity(pulley_a.id))>absf(drive.angular_velocity(pulley_b.id))*2.0+.001,"Overload releases rigid belt constraint and allows slip")
	_check(float(slipping.slip_loss_power)>=0.0 and float(slipping.flex_drive_force)<=.100001,"Slipping traction is bounded and dissipative")
	drive.update_spatial_parts(drive.posed_parts())
	_check(drive.snapshot().parts[pulley_a.id].flex_drive_status=="slipping","Spatial recompile does not silently reengage slipping belt")
	# Rotating the pulley about its own axis cannot alter the belt graph.
	var rebuild_count: int=drive.spatial_rebuilds
	var spin_pose: Array=drive.posed_parts()
	spin_pose[0].rotation=[0.0,127.0,0.0]
	drive.update_spatial_parts(spin_pose)
	_check(drive.spatial_rebuilds==rebuild_count,"Axial rotation skips redundant mechanical broadphase")
	spin_pose[1].position=[10.0,.2,0.0]
	drive.update_spatial_parts(spin_pose)
	_check(drive.spatial_rebuilds==rebuild_count+1,"Moving a shaft center invalidates spatial graph cache")
	_check(drive.snapshot().parts[pulley_a.id].flex_drive_status=="slipping","Spatial changes preserve overload state")
	drive.release_native()
	var sprocket_a:=_part("sprocket",Vector3(0,.2,0),{"teeth":20,"radius":.03})
	var sprocket_b:=_part("sprocket",Vector3(.25,.2,0),{"teeth":40,"radius":.03*sin(PI/20.0)/sin(PI/40.0)})
	_check(absf(float(M.flexible_drive(sprocket_a,sprocket_b,"chain").get("ratio",0.0))-.5)<.00001,"Compatible chain pitch enforces tooth ratio")
	var weak_chain_a:=sprocket_a.duplicate(true);var weak_chain_b:=sprocket_b.duplicate(true)
	weak_chain_a.parameters.drive_force_limit=.1;weak_chain_b.parameters.drive_force_limit=.1;weak_chain_b.parameters.load_torque=.1
	var chain: Dictionary={"a":weak_chain_a.id,"b":weak_chain_b.id,"kind":"chain"}
	_check(drive.configure(_design([weak_chain_a,weak_chain_b],[chain])).is_empty(),"Breakable chain configures")
	drive.apply_input(weak_chain_a.id,{"torque":.05})
	for step in 100:drive.advance(.001,{})
	_check(drive.snapshot().parts[weak_chain_a.id].flex_drive_status=="broken","Chain breaks rather than permitting belt-style slip")
	drive.update_spatial_parts(drive.posed_parts())
	_check(drive.snapshot().parts[weak_chain_a.id].flex_drive_status=="broken" and not drive.edges.any(func(edge):return edge.kind=="chain"),"Broken chain stays disengaged after spatial recompile")
	drive.release_native()
	sprocket_b.parameters.radius=.04
	_check(M.flexible_drive(sprocket_a,sprocket_b,"chain").is_empty(),"Incompatible chain pitch rejected")
	var materials=preload("res://scripts/campus/facilities/circuit_studio/precision_materials.gd")
	for id in materials.DATA:
		_check(not materials.engineering_reference(id).is_empty(),"Material reference "+str(id))
		_check(materials.surface(id)==materials.surface(id),"Reusable surface "+str(id))
	for entry in M.catalogue():
		var part:=_part(entry.id)
		_check(M.part_error(part).is_empty(),"Valid default "+str(entry.id))
		var art:=Art.build(part)
		_check(art.get_child_count()>0,"Renderable "+str(entry.id))
		art.free()
		var mesh:=Art.mesh(part)
		_check(mesh.get_surface_count()>0,"Generated mesh "+str(entry.id))
	for kind in S.KINDS:
		var complex:=S.enable(_part(kind))
		_check(M.part_error(complex).is_empty(),"Valid independent physical subparts "+kind)
		_check(S.mass(complex)>0.0 and S.price(complex)>0,"Physical subpart mass and cost "+kind)
		var rendered:=Art.build(complex)
		_check(rendered.find_children("*","MeshInstance3D",true,false).size()==S.specs(complex).size(),"Physical render geometry follows descriptors "+kind)
		rendered.free()
	var resize_a:=_part("spur_gear",Vector3(0,.2,0),{"teeth":20})
	var resize_b:=_part("spur_gear",Vector3(.06,.2,0),{"teeth":40})
	var resize_design:=P.empty("Mesh resize regression")
	resize_design.parts=[resize_a,resize_b];resize_design=P.with_contacts(resize_design)
	var bigger:=resize_design.duplicate(true)
	bigger.parts[1].parameters.teeth=60;bigger.parts[1]=M.normalize(bigger.parts[1])
	bigger=Transform.reflow_mesh(resize_design,bigger,resize_b.id)
	_check(not M.engagement(bigger.parts[0],bigger.parts[1]).is_empty() and absf(P.center(bigger.parts[1]).x-.08)<.00001,"Tooth count resize preserves engagement and correct centre distance")
	var incompatible:=bigger.duplicate(true)
	incompatible.parts[1].parameters.module=.0025;incompatible.parts[1]=M.normalize(incompatible.parts[1])
	incompatible=Transform.reflow_mesh(bigger,incompatible,resize_b.id)
	_check(M.engagement(incompatible.parts[0],incompatible.parts[1]).is_empty() and not P.intersects(incompatible.parts[0],incompatible.parts[1]),"Incompatible module detaches without tooth penetration")
	var third_gear:=_part("spur_gear",Vector3(.12,.2,0),{"teeth":20})
	var train:=resize_design.duplicate(true)
	train.parts.append(third_gear);train=P.with_contacts(train)
	var train_resize:=train.duplicate(true)
	train_resize.parts[1].parameters.teeth=60;train_resize.parts[1]=M.normalize(train_resize.parts[1])
	train_resize=Transform.reflow_mesh(train,train_resize,resize_b.id)
	_check(not M.engagement(train_resize.parts[0],train_resize.parts[1]).is_empty() and not M.engagement(train_resize.parts[1],train_resize.parts[2]).is_empty(),"Middle gear resize maintains both compatible neighbours")
	var diameter_edit:=train.duplicate(true)
	diameter_edit.parts[1]=M.resized(train.parts[1],Vector3(.124,.012,.124))
	diameter_edit=Transform.reflow_mesh(train,diameter_edit,resize_b.id,true)
	_check(int(diameter_edit.parts[1].parameters.teeth)==60 and is_equal_approx(float(diameter_edit.parts[1].parameters.module),.002),"Meshed diameter resize quantizes to whole teeth at existing module")
	_check(not M.engagement(diameter_edit.parts[0],diameter_edit.parts[1]).is_empty() and not M.engagement(diameter_edit.parts[1],diameter_edit.parts[2]).is_empty(),"Diameter resize reflows the entire compatible gear train")
	var gear_support_shaft:=_part("shaft",Vector3(.06,.16,0),{"radius":.005,"length":.1})
	var gear_support_bearing:=_part("bearing",Vector3(.06,.12,0))
	var mounted_train:=train.duplicate(true)
	mounted_train.parts.append_array([gear_support_shaft,gear_support_bearing])
	mounted_train=P.grouped(P.with_contacts(mounted_train),[resize_b.id,gear_support_shaft.id,gear_support_bearing.id],"assembly","Rotational support")
	var mounted_resize:=mounted_train.duplicate(true)
	mounted_resize.parts[1]=P.face_resize(mounted_train.parts[1],0,true,.04)
	mounted_resize=Transform.reflow_mesh(mounted_train,mounted_resize,resize_b.id,true)
	_check(not M.shaft_connection(mounted_resize.parts[1],mounted_resize.parts[3]).is_empty(),"Generated shaft follows gear after radial face resize")
	_check(not M.shaft_connection(mounted_resize.parts[3],mounted_resize.parts[4]).is_empty(),"Generated bearing stays aligned with resized gear shaft")
	_check(absf(P.center(mounted_resize.parts[4]).y-P.center(gear_support_bearing).y)<1e-6,"Bearing stays at its mounting height")
	var hook_move:=hook_design.duplicate(true)
	hook_move.parts[1].position=[-.04,.207,0]
	hook_move=P.move_routes(hook_design,hook_move)
	_check(absf(P.center(hook_move.parts[1]).x+.04)<.00001 and absf(P.center(hook_move.parts[1]).y-.207)<.00001,"Hook slides on its parent face without disconnecting")
	hook_move.parts[1].position=[-.17,.1,0]
	hook_move=P.move_routes(hook_design,hook_move)
	_check(absf(P.center(hook_move.parts[1]).x+.157)<.00001 and P.orientation(hook_move.parts[1]).y.dot(Vector3.LEFT)>.999,"Hook can move onto another face and reorient")
	var copied_hooks:=P.copied(P.with_contacts(hook_design),[conductor.id],Vector3(0,.4,0))
	_check(copied_hooks.parts.size()==3 and copied_hooks.joints.size()==2,"Copying a parent retains its mounted hooks")
	var deleted_hooks:=P.remove_parts(P.with_contacts(hook_design),[conductor.id])
	_check(deleted_hooks.parts.is_empty() and deleted_hooks.wires.is_empty() and deleted_hooks.joints.is_empty(),"Deleting a parent removes orphan hook wires and mounts")
	var first:=_part("spur_gear",Vector3(0,.2,0))
	var stacked:=_part("spur_gear",Vector3(0,.212,0),{"teeth":32})
	var stack_edge:=M.shaft_connection(first,stacked)
	_check(not stack_edge.is_empty() and is_equal_approx(float(stack_edge.get("ratio",0.0)),1.0),"Coaxial face-bonded gears share a rotor")
	var separate:=stacked.duplicate(true);separate.position[0]=.01
	_check(M.coaxial_connection(first,separate).is_empty(),"Offset discs are not falsely coaxial")
	var changed_gear:=M.resize_gear_preserve_module(first,.064)
	_check(not changed_gear.is_empty() and changed_gear.parameters.teeth==32 and is_equal_approx(float(changed_gear.parameters.module),float(first.parameters.module)),"Resize gear without changing tooth spacing")
	var mount_target:=_part("dc_motor")
	var fitted:=M.fit_bore_to_shaft(_part("spur_gear"),mount_target)
	_check(not fitted.is_empty() and not M.shaft_connection(mount_target,fitted).is_empty(),"Automatic bore fitting uses exposed motor shaft")
	var configurable:=S.enable(_part("dc_motor"))
	var baseline_mass:=M.mass(configurable)
	var baseline_inertia:=M.inertia(configurable)
	configurable.submaterials["shaft"]="aluminum"
	_check(M.mass(configurable)<baseline_mass and M.inertia(configurable)<baseline_inertia,"Lighter shaft changes actual mass and rotor inertia")
	configurable.submaterials["windings"]="aluminum"
	var expected_resistance:=4.0*5.8e7/3.5e7
	_check(is_equal_approx(S.resistance(configurable,4.0),expected_resistance),"Winding resistance from material conductivity")
	var configured_solver:=M.new()
	var configuration_error:=configured_solver.configure({"parts":[configurable],"joints":[]})
	_check(configuration_error.is_empty(),"Configured motor accepted by real mechanics: "+configuration_error)
	var configured_feedback: Dictionary=configured_solver.electrical_feedback() if configuration_error.is_empty() else {}
	_check(configured_feedback.has(configurable.id) and is_equal_approx(float(configured_feedback[configurable.id].resistance),expected_resistance),"Electrical solver receives effective resistance")
	configurable.submaterials["windings"]="softwood"
	_check(not M.part_error(configurable).is_empty(),"Reject insulating winding material")
	var bad:=_part("spur_gear")
	bad.parameters.module=NAN
	_check(not M.part_error(bad).is_empty(),"Reject nonfinite module")
	bad=_part("spur_gear")
	bad.parameters.surprise=2
	_check(not M.part_error(bad).is_empty(),"Reject unknown parameters")
	bad=_part("spur_gear")
	bad.dimensions[0]*=2
	_check(not M.part_error(bad).is_empty(),"Reject contradictory gear geometry")
	bad=_part("shaft",Vector3(0,0.2,0),{"bore":0.006})
	_check(not M.part_error(bad).is_empty(),"Reject bore outside shaft")
	var low_tooth:=_part("spur_gear",Vector3(0,0.2,0),{"teeth":3,"bore":0.0001})
	_check(M.part_error(low_tooth).is_empty(),"Geometrically valid three-tooth gear")
	_check(Art.mesh(low_tooth).get_surface_count()>0,"Low tooth geometry renders")
	var motor:=_part("dc_motor")
	var mounted:=M.snap_to(_part("spur_gear",Vector3(0.004,0.24,0)),motor)
	_check(not M.shaft_connection(motor,mounted).is_empty(),"Motor bore snaps to exposed shaft, not housing")
	_check(float(mounted.position[1])>float(motor.position[1]),"Mounted gear is above motor centre")
	var oversized:=mounted.duplicate(true)
	oversized.parameters.bore=0.001
	_check(M.shaft_connection(motor,oversized).is_empty(),"Reject bore smaller than motor shaft")
	var resized:=M.resized(motor,Vector3(0.06,0.12,0.06))
	_check(is_equal_approx(float(resized.parameters.kt),float(motor.parameters.kt)) and is_equal_approx(float(resized.parameters.resistance),float(motor.parameters.resistance)),"Geometry scaling preserves electrical ratings")
	_check(M.part_error(resized).is_empty(),"Resized motor geometry remains coherent")
	var pinion:=_part("spur_gear",Vector3(0,0.2,0),{"teeth":12})
	var driven:=_part("spur_gear",Vector3(0.036,0.2,0),{"teeth":24})
	var edge:=M.engagement(pinion,driven)
	_check(not edge.is_empty() and is_equal_approx(float(edge.ratio),-0.5),"12 to 24 external ratio and direction")
	_check(M.allowed_overlap(pinion,driven),"Valid tooth engagement is intentional overlap")
	var shifted:=driven.duplicate(true)
	shifted.position[0]+=0.003
	_check(M.engagement(pinion,shifted).is_empty(),"Moving a gear disengages it")
	shifted=driven.duplicate(true)
	shifted.parameters.module=0.003
	shifted=M.normalize(shifted)
	_check(M.engagement(pinion,shifted).is_empty(),"Reject incompatible module")
	shifted=driven.duplicate(true)
	shifted.position[1]+=0.1
	_check(M.engagement(pinion,shifted).is_empty(),"Reject axial separation")
	var small_mesh: Mesh=Art.mesh(pinion)
	var large_mesh: Mesh=Art.mesh(driven)
	_check(small_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size()<large_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size(),"Actual generated tooth count changes with parameter")
	var helical_a:=_part("helical_gear")
	var helical_b:=_part("helical_gear",Vector3(0.048,0.2,0))
	_check(M.engagement(helical_a,helical_b).is_empty(),"Parallel helical gears reject equal hands")
	helical_b.parameters.handedness=-1
	_check(not M.engagement(helical_a,helical_b).is_empty(),"Opposite handed helical gears engage")
	helical_b.parameters.helix_angle=30.0
	_check(M.engagement(helical_a,helical_b).is_empty(),"Reject mismatched helix angles")
	var face:=_part("face_gear",Vector3(0,.2,0),{"teeth":48})
	var face_pinion:=_part("spur_gear",Vector3(.05,.23,0),{"teeth":12})
	face_pinion=M.snap_to(face_pinion,face)
	_check(not M.engagement(face,face_pinion).is_empty(),"Perpendicular face gear and spur pinion engage")
	_check(Art.mesh(face).get_surface_count()>0,"Face gear has generated axial teeth")
	var ring:=_part("internal_gear",Vector3(0,0.2,0),{"teeth":48})
	var inner:=_part("spur_gear",Vector3(0.036,0.2,0),{"teeth":12})
	edge=M.engagement(ring,inner)
	_check(not edge.is_empty() and is_equal_approx(float(edge.ratio),4.0),"Internal ring drives same direction at tooth ratio")
	var bevel_a:=_part("bevel_gear")
	var bevel_b:=_part("bevel_gear",Vector3(-0.024,0.224,0))
	bevel_b.rotation=[0,0,-90]
	edge=M.engagement(bevel_a,bevel_b)
	_check(not edge.is_empty() and is_equal_approx(float(edge.ratio),-1.0),"Perpendicular bevel cones share apex")
	bevel_b.position[1]+=0.01
	_check(M.engagement(bevel_a,bevel_b).is_empty(),"Reject separated bevel apex")
	var worm:=_part("worm")
	var wheel:=_part("worm_wheel",Vector3(0,0.2,0.05))
	wheel.rotation=[0,0,90]
	edge=M.engagement(worm,wheel)
	_check(not edge.is_empty() and is_equal_approx(absf(float(edge.ratio)),0.05),"Two-start worm to forty-tooth wheel reduction")
	var rack:=_part("rack")
	_check(M.engagement(rack,_part("rack")).is_empty(),"rack versus rack terminates without recursive engagement")
	var rack_mesh:=Art.mesh(rack)
	for n in 40:
		var other:=rack.duplicate(true);other.parameters.mass=.1+float(n)*.01
		_check(Art.mesh(other)==rack_mesh,"Rack geometry cache ignores nongeometry properties")
	# Every supported non-parallel mesh retains its original shaft axes.
	for spec in [[ring,inner,60],[face,face_pinion,60],[worm,wheel,0],[bevel_a,_part("bevel_gear",Vector3(-.024,.224,0)),30]]:
		var a: Dictionary=spec[0];var b: Dictionary=spec[1]
		if a.type=="bevel_gear":b.rotation=[0,0,-90]
		var initial:=P.with_contacts(_design([a,b]))
		var changed:=initial.duplicate(true)
		if a.type=="worm":changed.parts[0].parameters.pitch_diameter=.024
		else:changed.parts[0].parameters.teeth=spec[2]
		changed.parts[0]=M.normalize(changed.parts[0])
		changed=Transform.reflow_mesh(initial,changed,a.id)
		_check(changed.parts[0].parameters!=a.parameters and not M.engagement(changed.parts[0],changed.parts[1]).is_empty(),"Resize preserves "+str(a.type)+" engagement")
		_check(M.axis(changed.parts[0]).dot(M.axis(a))>.99999 and M.axis(changed.parts[1]).dot(M.axis(b))>.99999,"Reflow preserves original shaft directions "+str(a.type))
	var rack_many: Array=[]
	for n in 40:rack_many.append(_part("rack",Vector3(float(n)*.04,.2,0)))
	var rack_started:=Time.get_ticks_msec()
	var rack_connections:=M.connections(rack_many)
	_check(rack_connections.edges.is_empty() and Time.get_ticks_msec()-rack_started<3000,"Forty nearby racks never recursively mesh")
	var rack_pinion:=_part("spur_gear",Vector3(0,0.216,0),{"teeth":12})
	rack_pinion.rotation=[90,0,0]
	edge=M.engagement(rack_pinion,rack)
	_check(not edge.is_empty() and is_equal_approx(float(edge.ratio),-0.012),"Pinion angular speed becomes rack linear velocity")
	for pair in [[_part("bevel_gear"),bevel_a],[_part("worm"),wheel],[_part("worm_wheel"),worm],[_part("spur_gear"),rack],[_part("rack"),pinion]]:
		var snapped:=M.snap_to(pair[0],pair[1])
		_check(not M.engagement(snapped,pair[1]).is_empty(),"Functional snapping "+str(pair[0].type))
	var rack_train:=P.with_contacts(_design([rack,rack_pinion]))
	var rack_resize:=rack_train.duplicate(true)
	rack_resize.parts[1].parameters.teeth=18;rack_resize.parts[1]=M.normalize(rack_resize.parts[1])
	rack_resize=Transform.reflow_mesh(rack_train,rack_resize,rack_pinion.id)
	_check(not M.engagement(rack_resize.parts[0],rack_resize.parts[1]).is_empty(),"Pinion resize preserves rack engagement")
	var spin_train:=P.with_contacts(_design([pinion,driven]))
	var spin_end:=spin_train.duplicate(true)
	spin_end.parts[0].rotation=[0,360,0]
	_check(Transform._safe_axial_spin(spin_train,spin_end,[pinion.id]),"Axial tooth spin uses conservative envelope fast path")
	var shaft:=_part("shaft",Vector3(0,0.2,0),{"radius":0.004})
	var gear_on_shaft:=_part("spur_gear")
	_check(not M.shaft_connection(shaft,gear_on_shaft).is_empty(),"Aligned shaft fits gear bore")
	_check(M.allowed_overlap(shaft,gear_on_shaft),"Shaft inside bore is valid intentional overlap")
	shaft.parameters.radius=0.007
	shaft=M.normalize(shaft)
	_check(M.shaft_connection(shaft,gear_on_shaft).is_empty(),"Oversized shaft cannot enter bore")
	var runtime:=M.new()
	var bad_bearing:=_part("bearing",Vector3(0,.1,0))
	var offset_gear:=_part("spur_gear",Vector3(.008,.116,0))
	var bad_mount:=P.with_contacts(_design([bad_bearing,offset_gear]))
	_check(not bad_mount.attachments.is_empty(),"Off-center bearing fixture has a face contact")
	_check(runtime.configure(bad_mount).is_empty(),"Invalid rotating mount stays diagnosable")
	runtime.apply_input(offset_gear.id,{"torque":.02})
	runtime.advance(.01,{})
	_check(absf(float(runtime.snapshot().parts[offset_gear.id].omega))<1e-8,"A gear resting off-center on a bearing cannot freely rotate")
	var rotated_pinion:=pinion.duplicate(true)
	var rotated_driven:=driven.duplicate(true)
	var transform:=Basis.from_euler(Vector3(.41,.71,.29))
	for part in [rotated_pinion,rotated_driven]:
		part.position=P.encode(transform*P.center(part)+Vector3(0,.5,0))
		part.rotation=P.encode(transform.get_euler()*180.0/PI)
	_check(not M.engagement(rotated_pinion,rotated_driven).is_empty(),"Gear meshing is invariant under arbitrary shared world rotation")
	var payload_block:=P.block("softwood",Vector3(0,0.245,0),Vector3(0.01,0.01,0.01))
	var automatic:=P.with_contacts(_design([motor,payload_block]))
	_check(M.inferred_attachments(automatic).size()==1,"Blueprint shaft-face contact creates moving attachment")
	_check(runtime.configure(automatic).is_empty(),"Configure automatic motor payload")
	for i in 50:runtime.advance(0.001,{motor.id:{"current":1.0,"voltage":6.0}})
	_check(not runtime.poses()[payload_block.id].basis.is_equal_approx(Basis.IDENTITY),"Payload rotates with powered motor without manual rotor joint")
	var casing_block:=P.block("softwood",Vector3(0.025,0.19,0),Vector3(0.01,0.01,0.01))
	_check(M.inferred_attachments(P.with_contacts(_design([motor,casing_block]))).is_empty(),"Casing contact does not rotate")
	var linear:=_part("solenoid")
	var rod_payload:=P.block("softwood",Vector3(0,0.225,0),Vector3(0.01,0.01,0.01))
	var linear_design:=P.with_contacts(_design([linear,rod_payload]))
	_check(M.inferred_attachments(linear_design).size()==1,"Rod face contact creates linear attachment")
	_check(runtime.configure(linear_design).is_empty(),"Configure linear payload")
	for i in 50:runtime.advance(0.001,{linear.id:{"current":1.0,"voltage":6.0}})
	_check(runtime.poses()[rod_payload.id].origin.y>0.225,"Solenoid moves attached payload")
	_check(runtime.configure(_design([pinion,driven])).is_empty(),"Configure actual gear graph")
	_check(runtime.apply_input(pinion.id,{"torque":0.001}),"Manual passive rotor input")
	for i in 100:runtime.advance(0.001,{})
	var snapshot:=runtime.snapshot()
	_check(float(snapshot.parts[pinion.id].omega)>0.0,"Passive gear responds to torque")
	_check(is_equal_approx(float(snapshot.parts[driven.id].omega),-float(snapshot.parts[pinion.id].omega)*0.5),"Constraint graph enforces speed ratio")
	_check(absf(float(snapshot.parts[driven.id].available_torque))>absf(float(snapshot.parts[pinion.id].available_torque))*1.8,"Reduction increases supported output torque")
	# Deliberately give the motor an ID that sorts after every gear. The
	# input shaft must still be the efficiency reference of the train.
	var power_motor:=_part("dc_motor",Vector3(0,.2,0))
	power_motor.id="part:"+"f".repeat(24)
	var input_gear:=M.snap_to(_part("spur_gear",Vector3(0,.24,0),{"teeth":12,"efficiency":.8}),power_motor)
	var middle_gear:=_part("spur_gear",P.center(input_gear)+Vector3(.036,0,0),{"teeth":24,"efficiency":.8})
	var output_gear:=_part("spur_gear",P.center(input_gear)+Vector3(.108,0,0),{"teeth":48,"efficiency":.8})
	var power_train:=_design([input_gear,middle_gear,output_gear,power_motor])
	_check(runtime.configure(power_train).is_empty(),"Three-gear motor train configures")
	for step in 50:runtime.advance(.001,{power_motor.id:{"current":1.0,"voltage":5.0}})
	var power_state: Dictionary=runtime.snapshot().parts
	var input_speed:=float(power_state[power_motor.id].omega)
	var output_speed:=float(power_state[output_gear.id].omega)
	var expected_torque:=float(power_motor.parameters.kt)*4.0*.8*.8
	_check(input_speed>.01 and absf(output_speed-input_speed*.25)<1e-6,"Three gears preserve final 4:1 reduction")
	_check(absf(absf(float(power_state[output_gear.id].available_torque))-expected_torque)<1e-7,"Final available torque includes both mesh losses independent of UUID")
	_check(absf(float(power_state[output_gear.id].available_torque)*output_speed)<=absf(float(power_state[power_motor.id].torque)*input_speed)+1e-8,"Available output power cannot exceed motor shaft power")
	_check(float(power_state[output_gear.id].transmitted_torque)>0.0 and float(power_state[output_gear.id].mechanical_input_power)>0.0,"Accelerating output has modeled transmitted torque and power")
	_check(float(power_state[output_gear.id].mesh_loss_power)>=0.0 and absf(float(power_state[output_gear.id].path_efficiency)-.64)<1e-8,"Power report exposes cumulative mesh efficiency and local losses")
	var stalled_train:=power_train.duplicate(true)
	stalled_train.parts[2].parameters.load_torque=10.0
	_check(runtime.configure(stalled_train).is_empty(),"Overloaded train configures")
	for step in 20:runtime.advance(.001,{power_motor.id:{"current":1.0,"voltage":5.0}})
	var stalled_state: Dictionary=runtime.snapshot().parts
	_check(stalled_state[output_gear.id].stalled and absf(float(stalled_state[output_gear.id].omega))<1e-6,"Overloaded transmission reports stall")
	_check(absf(float(stalled_state[output_gear.id].mechanical_input_power))<1e-9 and float(stalled_state[output_gear.id].transmitted_torque)>0.0,"Stalled shaft transmits static torque but no mechanical power")
	# Offset gears bonded to a parent face must be real torque outputs, not
	# independent stationary rotors whose rendering merely follows the parent.
	var stack_parent:=_part("spur_gear",Vector3(0,.2,0),{"teeth":32})
	var stack_child:=_part("spur_gear",Vector3(.009,.212,0),{"teeth":12})
	var stack_design:=P.with_contacts(_design([stack_parent,stack_child]))
	_check(not M.inferred_attachments(stack_design).is_empty(),"Offset stacked gears form an inferred rotating attachment")
	_check(runtime.configure(stack_design).is_empty(),"Configure offset stacked transmission")
	runtime.apply_input(stack_child.id,{"torque":.01})
	for step in 40:runtime.advance(.001,{})
	_check(absf(runtime.angular_velocity(stack_parent.id))>.01 and is_equal_approx(runtime.angular_velocity(stack_parent.id),runtime.angular_velocity(stack_child.id)),"Torque applied to offset gear drives its parent with equal angular speed")
	_check(absf(runtime.poses()[stack_child.id].origin.z)>.000001,"Offset stacked gear centre orbits with parent")
	runtime.update_spatial_parts(runtime.posed_parts())
	_check(runtime._same_shaft(stack_parent.id,stack_child.id),"Rigid transmission survives spatial recompilation")
	runtime.configure(_design([pinion,driven]))
	runtime.apply_input(pinion.id,{"torque":.001})
	runtime.advance(.001,{})
	var saved_time:=runtime.time
	runtime.paused=true
	runtime.advance(0.02,{})
	_check(runtime.time==saved_time,"Pause does not advance simulation")
	runtime.paused=false
	runtime.advance(0.001,{})
	_check(runtime.time>saved_time,"Resume advances simulation")
	runtime.reset()
	_check(runtime.time==0.0 and runtime.states[pinion.id].omega==0.0,"Reset restores mechanism state")
	_check(pinion.position==[0.0,0.2,0.0] or is_equal_approx(float(pinion.position[1]),0.2),"Simulation never mutates blueprint")
	var third:=_part("spur_gear",Vector3(0.012,0.2,sqrt(3.0)*0.012),{"teeth":12})
	var second:=_part("spur_gear",Vector3(0.024,0.2,0),{"teeth":12})
	runtime.configure(_design([pinion,second,third]))
	runtime.apply_input(pinion.id,{"torque":0.1})
	runtime.advance(0.01,{})
	_check(runtime.states[pinion.id].locked and runtime.states[pinion.id].omega==0.0,"Odd external gear loop is detected and locked")
	var powered:=_part("dc_motor")
	runtime.configure(_design([powered]))
	for i in 100:runtime.advance(0.001,{powered.id:{"current":1.0,"voltage":6.0}})
	var unloaded:=float(runtime.states[powered.id].omega)
	_check(unloaded>0.0,"Motor torque comes from measured electrical current")
	_check(is_equal_approx(float(runtime.electrical_feedback()[powered.id].back_emf),unloaded*float(powered.parameters.kt)),"Motor provides reciprocal back EMF")
	var loaded:=powered.duplicate(true)
	loaded.parameters.load_torque=0.015
	runtime.configure(_design([loaded]))
	for i in 100:runtime.advance(0.001,{loaded.id:{"current":1.0,"voltage":6.0}})
	_check(float(runtime.states[loaded.id].omega)<unloaded*0.4,"Mechanical load lowers motor acceleration")
	runtime.configure(_design([powered]))
	for i in 50:runtime.advance(0.001,{powered.id:{"current":-1.0,"voltage":-6.0}})
	_check(float(runtime.states[powered.id].omega)<0.0,"Reversing current reverses motor")
	var drive_a:=_part("dc_motor",Vector3(0,0.2,0))
	var drive_b:=_part("dc_motor",Vector3(0,0.3,0))
	drive_b.rotation=[180,0,0]
	var shared_shaft:=_part("shaft",Vector3(0,0.25,0),{"length":0.06,"radius":0.004})
	runtime.configure(_design([drive_a,drive_b,shared_shaft]))
	for i in 20:runtime.advance(0.001,{drive_a.id:{"current":1.0},drive_b.id:{"current":1.0}})
	_check(absf(float(runtime.states[shared_shaft.id].omega))<0.0001,"Opposing multiple motors sum torque without overwrite")
	runtime.configure(_design([worm,wheel]))
	runtime.apply_input(wheel.id,{"torque":0.1})
	runtime.advance(0.01,{})
	_check(runtime.states[worm.id].omega==0.0,"Self-locking worm resists wheel-side drive")
	runtime.apply_input(worm.id,{"torque":0.1})
	for i in 10:runtime.advance(0.001,{})
	_check(absf(float(runtime.states[worm.id].omega))>0.0,"Worm-side torque drives reduction")
	runtime.configure(_design([rack_pinion,rack]))
	runtime.apply_input(rack_pinion.id,{"torque":0.01})
	for i in 10:runtime.advance(0.001,{})
	_check(float(runtime.states[rack.id].displacement)<0.0,"Rack translates under pinion torque")
	var servo:=_part("servo")
	runtime.configure(_design([servo]))
	for i in 100:runtime.advance(0.001,{servo.id:{"voltage":5.0,"target_angle":150.0,"signal_valid":true}})
	_check(float(runtime.states[servo.id].angle)>deg_to_rad(90.0) and float(runtime.states[servo.id].angle)<deg_to_rad(150.0),"Powered servo follows electrical target with bounded speed")
	_check(absf(float(runtime.states[servo.id].omega))<=deg_to_rad(float(servo.parameters.speed))+0.0001,"Servo controller remains stable below its speed limit")
	for i in 100:runtime.advance(0.002,{servo.id:{"voltage":5.0,"target_angle":150.0,"signal_valid":true}})
	_check(float(runtime.states[servo.id].angle)<=deg_to_rad(150.0)+0.0001 and float(runtime.states[servo.id].omega)>=0.0,"Stiff servo converges without oscillation at500Hz")
	var hinge:=_part("hinge",Vector3(0,0.2,0),{"limited":true,"min_angle":-10.0,"max_angle":10.0})
	runtime.configure(_design([hinge]))
	runtime.apply_input(hinge.id,{"torque":1.0})
	for i in 100:runtime.advance(0.001,{})
	_check(float(runtime.states[hinge.id].angle)<=deg_to_rad(10.0)+0.0001 and runtime.states[hinge.id].locked,"Hinge hard limits stop its transmission")
	var payload:={"id":"part:ffffffffffffffffffffff01","type":"structural_block","name":"Arm","material":"aluminum","position":[0.018,0.2,0.0],"rotation":[0.0,0.0,0.0],"dimensions":[0.02,0.01,0.01]}
	var payload_tip:={"id":"part:ffffffffffffffffffffff02","type":"structural_block","name":"Arm tip","material":"aluminum","position":[0.038,0.2,0.0],"rotation":[0.0,0.0,0.0],"dimensions":[0.02,0.01,0.01]}
	var free_hinge:=_part("hinge")
	var rotor_joint:={"a":free_hinge.id,"b":payload.id,"kind":"rotor"}
	var payload_design:=_design([free_hinge,payload,payload_tip],[rotor_joint])
	payload_design.attachments=[{"a":free_hinge.id,"b":payload.id},{"a":payload.id,"b":payload_tip.id}]
	_check(runtime.configure(payload_design).is_empty(),"Configure rotor-mounted structural assembly")
	runtime.apply_input(free_hinge.id,{"torque":0.01})
	for i in 20:runtime.advance(0.001,{})
	var payload_poses:=runtime.poses()
	_check(absf(payload_poses[payload_tip.id].origin.z)>0.00001,"All rigidly attached payload members follow the hinge")
	_check(is_equal_approx(payload_poses[payload_tip.id].origin.distance_to(payload_poses[payload.id].origin),0.02),"Rotating payload retains constituent distances")
	payload_design.joints.append({"a":free_hinge.id,"b":payload.id,"kind":"fixed"})
	runtime.configure(payload_design)
	runtime.apply_input(free_hinge.id,{"torque":0.01})
	runtime.advance(0.01,{})
	_check(runtime.states[free_hinge.id].locked and runtime.states[free_hinge.id].omega==0.0,"Rigid attachment across a rotating joint locks it explicitly")
	var coil:=_part("coil",Vector3(0,0.2,0),{"initial_angle":90.0})
	var magnet:=_part("magnet",Vector3(0.04,0.2,0))
	var magnetic_joint:={"a":coil.id,"b":magnet.id,"kind":"magnetic"}
	runtime.configure(_design([coil,magnet],[magnetic_joint]))
	for i in 20:runtime.advance(0.001,{coil.id:{"voltage":10.0,"current":1.0}})
	_check(absf(float(runtime.states[coil.id].torque))>0.0 and absf(float(runtime.states[coil.id].omega))>0.0,"Explicit coil and magnet relationship generates physical torque")
	_check(absf(float(runtime.electrical_feedback()[coil.id].back_emf))>0.0,"Rotating winding generates motional EMF")
	runtime.configure(_design([coil,magnet]))
	runtime.advance(0.01,{coil.id:{"current":1.0}})
	_check(runtime.states[coil.id].torque==0.0,"Nearby blocks do not create an implicit magic motor")
	var core:=_part("magnetic_core",Vector3(0,0.235,0))
	var core_joint:={"a":coil.id,"b":core.id,"kind":"magnetic"}
	_check(runtime.configure(_design([coil,core],[core_joint])).is_empty(),"Configure a player-assembled electromagnet and guided core")
	for i in 100:runtime.advance(0.001,{coil.id:{"current":1.0,"voltage":10.0}})
	_check(float(runtime.states[core.id].force)>0.0 and float(runtime.states[core.id].displacement)>0.0,"Coil current attracts its explicit magnetic core")
	_check(runtime.poses()[core.id].origin.y<float(core.position[1]),"Magnetic core motion updates rendered pose")
	var solenoid:=_part("solenoid")
	runtime.configure(_design([solenoid]))
	for i in 100:runtime.advance(0.001,{solenoid.id:{"current":1.0,"voltage":10.0}})
	_check(float(runtime.states[solenoid.id].force)>0.0 and float(runtime.states[solenoid.id].displacement)>0.0,"Solenoid current produces plunger force and travel")
	var extended:=float(runtime.states[solenoid.id].displacement)
	for i in 500:runtime.advance(0.001,{solenoid.id:{"current":0.0,"voltage":0.0}})
	_check(float(runtime.states[solenoid.id].displacement)<extended,"Return spring releases unpowered solenoid")
	var commutator:=_part("commutator")
	var cam:={"a":coil.id,"b":commutator.id,"kind":"commutator"}
	runtime.configure(_design([coil,commutator],[cam]))
	runtime.states[coil.id].angle=PI*0.5
	var forward: Dictionary=runtime.electrical_feedback()[commutator.id]
	runtime.states[coil.id].angle=PI*1.5
	var reverse: Dictionary=runtime.electrical_feedback()[commutator.id]
	_check(forward.closed and reverse.closed and forward.polarity==-reverse.polarity,"Split-ring commutator swaps winding polarity")
	var malicious:={"a":coil.id,"b":coil.id,"kind":"shaft"}
	_check(not M.joint_error(_design([coil],[malicious])).is_empty(),"Reject self-referential joint")
	_check(not runtime.apply_input(coil.id,{"torque":INF}),"Reject nonfinite physical input")
	_check(not runtime.apply_input(coil.id,{"torque":11.0}),"Bound physical input torque")
	var start:=Time.get_ticks_usec()
	var benchmark_parts: Array=[]
	for i in 128:benchmark_parts.append(_part("dc_motor",Vector3(float(i)*0.05,0.2,0)))
	var benchmark:=M.new()
	benchmark.configure(_design(benchmark_parts))
	var configure_ms:=float(Time.get_ticks_usec()-start)/1000.0
	var input:={}
	for part in benchmark_parts:input[part.id]={"current":0.1,"voltage":5.0}
	start=Time.get_ticks_usec()
	for i in 200:benchmark.advance(0.0005,input)
	var per_step_ms:=float(Time.get_ticks_usec()-start)/200000.0
	print("MECHANICAL_BENCHMARK parts=128 configure_ms=",configure_ms," step_ms=",per_step_ms," kernel=",benchmark._kernel!=null)
	_check(per_step_ms<20.0,"Bounded 128-motor caller path (loose CI guard)")
	start=Time.get_ticks_usec()
	for i in 200:
		benchmark.advance(0.002,input)
		benchmark.electrical_feedback()
		if i%8==0:benchmark.snapshot();benchmark.poses()
	var caller_ms:=float(Time.get_ticks_usec()-start)/200000.0
	print("MECHANICAL_CALLER_BENCHMARK parts=128 step_feedback_snapshot_ms=",caller_ms)
	if benchmark._kernel!=null:
		var reference:=M.new()
		reference.configure(_design(benchmark_parts))
		reference._kernel=null
		reference._kernel_ready=false
		var optimized:=M.new()
		optimized.configure(_design(benchmark_parts))
		for i in 100:
			reference.advance(0.002,input)
			optimized.advance(0.002,input)
		var equivalent:=true
		for id in reference.states:
			for key in ["angle","omega","current","emf","torque"]:
				var expected:=float(reference.states[id][key])
				if absf(float(optimized.states[id][key])-expected)>maxf(0.0001,absf(expected)*0.0001):
					equivalent=false
					print("KERNEL_MISMATCH ",id," ",reference.parts[id].type," ",key," expected=",expected," actual=",optimized.states[id][key])
		_check(equivalent,"C# full numerical kernel agrees with GDScript reference over 128 motors")
		var dynamic_parts: Array=[pinion.duplicate(true),driven.duplicate(true),rack.duplicate(true),rack_pinion.duplicate(true),servo.duplicate(true),worm.duplicate(true),wheel.duplicate(true)]
		for index in [2,3]:dynamic_parts[index].position[0]+=1.0
		dynamic_parts[4].position[0]+=2.0
		for index in [5,6]:dynamic_parts[index].position[0]+=3.0
		var dynamic_design:=_design(dynamic_parts)
		reference.configure(dynamic_design);reference._kernel=null;reference._kernel_ready=false
		optimized.configure(dynamic_design)
		for engine in [reference,optimized]:
			engine.apply_input(pinion.id,{"torque":0.002})
			engine.apply_input(worm.id,{"torque":0.02})
		var dynamic_input:={servo.id:{"voltage":5.0,"target_angle":120.0}}
		for i in 100:
			reference.advance(0.001,dynamic_input)
			optimized.advance(0.001,dynamic_input)
		equivalent=true
		for id in reference.states:
			for key in ["angle","omega","displacement","velocity"]:
				var expected:=float(reference.states[id][key])
				if absf(float(optimized.states[id][key])-expected)>maxf(0.0001,absf(expected)*0.0001):
					equivalent=false
					print("KERNEL_MISMATCH ",id," ",reference.parts[id].type," ",key," expected=",expected," actual=",optimized.states[id][key])
		_check(equivalent,"C# kernel preserves gear/rack/worm/servo graph behavior")
	if errors.is_empty():print("PRECISION_MECHANICS_PASS ",checks)
	else:print("PRECISION_MECHANICS_FAIL ",checks," failures=",errors.size())
	quit(0 if errors.is_empty() else 1)

func _compliant_gear_fixture() -> void:
	_check(M.compliant_contact_force(.00001,0.0,.00007,1000000.0,100.0,10.0,.001)==0.0,"Gear backlash has a genuinely unloaded region")
	var force:=M.compliant_contact_force(.0002,.03,.00007,1000000.0,100.0,10.0,.001)
	_check(force<0.0 and is_finite(force),"Implicit flank contact opposes the penetrating motion")
	_check(M.compliant_contact_force(-.0002,-.03,.00007,1000000.0,100.0,10.0,.001)>0.0,"Reverse gear flank transmits opposite contact effort")
	var a:=_part("spur_gear",Vector3(0,.3,0),{"teeth":12})
	var b:=_part("spur_gear",Vector3(.036,.3,0),{"teeth":24})
	var design:=_design([a,b])
	design.simulation={"gear_physics":true}
	var runtime:=M.new()
	var issue:=runtime.configure(design)
	_check(issue.is_empty(),"Compliant gear pair configures: "+issue)
	if not issue.is_empty():return
	_check(runtime.groups.size()==2 and runtime._gear_links.size()==1,"Compliant mesh retains independent inertias instead of ideal locking")
	runtime.apply_input(a.id,{"torque":.02})
	for i in 150:runtime.advance(.001,{})
	var readings: Dictionary=runtime.snapshot().parts
	_check(runtime.angular_velocity(a.id)>0.0 and runtime.angular_velocity(b.id)<0.0,"Compliant gear contact drives a real independent rotor")
	_check(float(readings[b.id].tooth_force)>0.0 and float(readings[b.id].tooth_stress)>0.0,"Loaded tooth force and stress are measured")
	_check(absf(runtime.angular_velocity(b.id)+.5*runtime.angular_velocity(a.id))<maxf(.5,absf(runtime.angular_velocity(a.id))*.03),"Loaded speed converges to the tooth ratio")
	runtime.release_native()
	var weak:=a.duplicate(true);weak.material="foam"
	design.parts=[weak,b]
	issue=runtime.configure(design)
	_check(issue.is_empty(),"Weak material gear configures")
	if not issue.is_empty():return
	runtime.apply_input(weak.id,{"torque":2.0})
	for i in 150:runtime.advance(.001,{})
	_check(str(runtime.snapshot().parts[weak.id].gear_status)=="stripped","Tooth overload removes transmission rather than granting infinite strength")
	runtime.release_native()
