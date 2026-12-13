extends SceneTree
const P=preload("res://scripts/campus/facilities/circuit_studio/precision_model.gd")
const M=preload("res://scripts/campus/facilities/circuit_studio/precision_materials.gd")
const T=preload("res://scripts/campus/facilities/circuit_studio/precision_transform.gd")
var failures: Array[String]=[]
var checks:=0

func check(condition: bool,label: String) -> void:
	checks+=1
	if not condition:failures.append(label);printerr("FAIL: "+label)

func _initialize() -> void:
	var dense: Array=[]
	for i in 36:
		dense.append(P.block("steel",Vector3(float(i%6)*.04,.1,float(i/6)*.04),Vector3(.06,.1,.06)))
	var changed: Array=[dense[4].id,dense[14].id]
	var expected: Array=[]
	for pair in P.nearby_pairs(dense):
		if dense[pair[0]].id in changed or dense[pair[1]].id in changed:expected.append(Vector2i(mini(pair[0],pair[1]),maxi(pair[0],pair[1])))
	var actual: Array=[]
	for pair in P.nearby_pairs(dense,changed):actual.append(Vector2i(mini(pair[0],pair[1]),maxi(pair[0],pair[1])))
	expected.sort();actual.sort()
	check(expected==actual,"Incremental collision broadphase preserves all affected pairs")
	var design:=P.empty()
	check(P.validate(design)=="","valid new design")
	check(M.DATA.size()>=38,"expanded materials")
	var base: Dictionary=design.parts[0]
	var tiny:=P.block("copper",Vector3(.025,.3005,-.015),Vector3(.001,.001,.001))
	design.parts.append(tiny)
	design=P.with_contacts(design)
	check(P.validate(design)=="","millimetre part flush on base")
	check(design.attachments.size()==1 and P.unanchored(design).is_empty(),"stable face attachment")
	var gap:=tiny.duplicate(true)
	gap.position=[.025,.301,-.015]
	check(P.relation(base,gap)==-1,"gap is not an attachment")
	var overlap:=tiny.duplicate(true)
	overlap.position=[0,.3,0]
	check(P.relation(base,overlap)==1,"positive-volume overlap")
	var stale:=design.duplicate(true)
	stale.attachments=[]
	check(P.validate(stale)!="","reject forged attachment graph")
	var detached:=P.with_contacts({"parts":[base,gap]})
	check(P.unanchored(detached)==[gap.id],"disconnected warning uses ID")
	var corner:=P.block("softwood",Vector3(.3,.15,.3))
	check(P.face_contact(base,corner).is_empty(),"corner contact is not a rigid face")
	var edge:=P.block("softwood",Vector3(.3,.45,0))
	check(P.face_contact(base,edge).is_empty(),"edge contact is not a rigid face")
	var rotated:=P.block("aluminum",Vector3(0,.5,0),Vector3(.2,.2,.2))
	rotated.rotation=[0.0,35.0,0.0]
	var normal:=P.orientation(rotated).x
	var face:=P.center(rotated)+normal*.1
	var placed:=P.placement(face+normal*1.0,-normal,P.block("steel",Vector3.ZERO,Vector3(.02,.02,.02)),[rotated],1.0)
	check(not placed.is_empty(),"oriented ray hits exposed face")
	check(P.relation(rotated,placed)==0,"surface contact overrides metre snap")
	check(not P.face_contact(rotated,placed).is_empty(),"rotated surface attachment")
	var motor:=preload("res://scripts/campus/facilities/circuit_studio/precision_mechanics.gd").component("dc_motor",Vector3(0,.1,0))
	var shaft_side:=P.block("steel",Vector3(.015,.131,0),Vector3(.006,.01,.006))
	check(P.relation(motor,shaft_side)==-1,"Empty space beside exposed motor shaft does not obstruct")
	var mechanical=preload("res://scripts/campus/facilities/circuit_studio/precision_mechanics.gd")
	var bearing:=mechanical.component("bearing",Vector3(0,.2,0))
	var probe:=P.block("steel",Vector3(0,.2,0),Vector3(.004,.01,.004))
	check(P.relation(bearing,probe)==-1,"Bearing bore is real empty space")
	check(P.ray_hit(Vector3(0,.3,0),Vector3.DOWN,[bearing]).is_empty(),"Pointer ray passes through the bearing bore")
	check(not P.ray_hit(Vector3(.012,.3,0),Vector3.DOWN,[bearing]).is_empty(),"Bearing race still blocks pointer ray")
	probe.position=P.encode(Vector3(0,.23,0))
	var through:=T.translation_limit([bearing,probe],[probe.id],Vector3(0,-.06,0))
	check(float(through.fraction)>.9999,"Drag a small solid through the real empty bore")
	var rack:=mechanical.component("rack",Vector3(0,.3,0))
	var pitch:=PI*float(rack.parameters.module)
	var gap_x: float=-P.dimensions(rack).x*.5+pitch*12.0
	var tooth_probe:=P.block("steel",Vector3(gap_x,.305,0),Vector3(.0006,.001,.003))
	check(P.relation(rack,tooth_probe)==-1,"Empty tooth gap does not falsely obstruct")
	tooth_probe.position=P.encode(Vector3(gap_x+pitch*.5,.305,0))
	check(P.relation(rack,tooth_probe)==1,"Actual rack tooth blocks a solid probe")
	rack.parameters.teeth=256;rack=mechanical.normalize(rack)
	var clock_start:=Time.get_ticks_msec()
	var detail:=P.collision_shapes(rack)
	check(detail.size()==257,"Maximum rack has one backing and one convex piece per tooth")
	for i in 30:P.ray_hit(Vector3(0,.5,0),Vector3.DOWN,[rack])
	check(Time.get_ticks_msec()-clock_start<2500,"Maximum rack collision and thirty pointer queries are bounded")
	var electronic=preload("res://scripts/campus/facilities/circuit_studio/precision_electrical.gd")
	var resistor:=electronic.make_part("r1000",Vector3(0,.2,0))
	var corner_probe:=P.block("steel",Vector3(.017,.204,.005),Vector3(.002,.002,.002))
	check(P.relation(resistor,corner_probe)==-1,"Resistor empty package corner is available for placement")
	corner_probe.position=P.encode(Vector3(0,.198,0))
	check(P.relation(resistor,corner_probe)==1,"Actual resistor cylinder obstructs a solid probe")
	var coil_body:=mechanical.component("solenoid",Vector3(0,.2,0))
	var bore_probe:=P.block("steel",Vector3(.009,.218,.009),Vector3(.002,.002,.002))
	check(P.relation(coil_body,bore_probe)==-1,"Empty region beside exposed solenoid plunger is not a full cylinder")
	var initial_shapes:=P.collision_shapes(coil_body)
	coil_body.actuator_displacement=.012
	var extended_shapes:=P.collision_shapes(coil_body)
	check(float(extended_shapes[-1].center.y)-float(initial_shapes[-1].center.y)>.0119,"Solenoid collision follows actual plunger extension")
	var worm:=mechanical.component("worm",Vector3(0,.25,0))
	check(P.collision_shapes(worm).size()>64,"Worm has helical collision pieces and an open bore")
	check(P.ray_hit(Vector3(0,.4,0),Vector3.DOWN,[worm]).is_empty(),"Worm centre is actually hollow")
	var support:=P.block("steel",Vector3(0,.05,0),Vector3(1,.1,1))
	var tangential:=P.placement(Vector3(.123,2,.456),Vector3.DOWN,tiny,[support],.01)
	check(absf(P.center(tangential).x-.12)<1e-6 and absf(P.center(tangential).z-.46)<1e-6 and P.relation(support,tangential)==0,"tangential grid preserves exact surface contact")
	var low_face:=P.block("steel",Vector3(0,.05,0),Vector3(.2,.1,.2))
	var side:=P.placement(Vector3(.5,.005,0),Vector3.LEFT,P.block("steel",Vector3.ZERO,Vector3(.08,.08,.08)),[low_face],0.0,[],true,true)
	check(P.world_bounds(side).position.y>=-P.EPS and P.relation(side,low_face)==0,"placement slides upward on selected side without floor intersection")
	var centered:=P.placement(Vector3(.123,2,.456),Vector3.DOWN,tiny,[support],.01,[],true,true,true)
	check(absf(P.center(centered).x)<1e-6 and absf(P.center(centered).z)<1e-6 and P.relation(support,centered)==0,"surface center snap ignores tangent grid")
	var duplicate_left:=P.block("steel",Vector3(0,.05,0),Vector3(.1,.1,.1))
	var duplicate_right:=P.block("steel",Vector3(.1,.05,0),Vector3(.1,.1,.1))
	var duplicate_obstacle:=P.block("steel",Vector3(.05,.05,0),Vector3(.1,.1,.1))
	var correction:=P.constrained_group_offset([duplicate_left,duplicate_right],[duplicate_obstacle],Vector3.UP)
	check(correction.length()>.001 and absf(correction.y)<1e-7,"Obstructed duplicate assembly finds a nearby tangent offset")
	for member in [duplicate_left,duplicate_right]:member.position=P.encode(P.center(member)+correction)
	check(P.relation(duplicate_left,duplicate_obstacle)!=1 and P.relation(duplicate_right,duplicate_obstacle)!=1 and is_equal_approx(P.center(duplicate_left).distance_to(P.center(duplicate_right)),.1),"Duplicate clears obstruction while preserving every member offset")
	var moving:=P.block("steel",Vector3(-1,.05,0),Vector3(.1,.1,.1))
	var barrier:=P.block("steel",Vector3(0,.05,0),Vector3(.002,.1,.2))
	var limit:=T.translation_limit([moving,barrier],[moving.id],Vector3(2,0,0))
	check(absf(float(limit.fraction)-.4745)<.0001 and limit.warning==barrier.name,"swept translation cannot tunnel through thin barrier")
	# A diagonal planar drag must keep its tangent after hitting a wall.
	var wall:=P.block("steel",Vector3(0,.05,0),Vector3(.1,.1,2))
	var slide:=T.translation_slide([moving,wall],[moving.id],Vector3(1.5,0,.6),Vector3.UP)
	var slid: Vector3=slide.delta
	check(absf(slid.x-.9)<.0001 and absf(slid.z-.6)<.0001 and not str(slide.warning).is_empty(),"diagonal swept move clamps only normal and preserves tangential movement")
	check(P.geometry_error(slide.parts,[moving.id]).is_empty() and P.relation(slide.parts[0],wall)==0,"sliding ends at valid surface contact")
	var touching: Dictionary=slide.parts[0]
	var away:=T.translation_slide([touching,wall],[moving.id],Vector3(-.2,0,.1),Vector3.UP)
	check(away.delta.is_equal_approx(Vector3(-.2,0,.1)),"drag away from contact is not blocked")
	var axis_only:=T.translation_slide([moving,wall],[moving.id],Vector3(1.5,0,.6),Vector3.ZERO,{},false)
	check(absf(float(axis_only.delta.x)-.9)<.0001 and absf(float(axis_only.delta.z)-.36)<.0001,"axis-only sweep does not slide")
	var invalid:=P.empty()
	var intersecting: Dictionary=invalid.parts[0].duplicate(true)
	intersecting.id=P.new_id()
	invalid.parts.append(intersecting)
	invalid=P.with_contacts(invalid)
	check(P.validate(invalid)!="" and P.validate(invalid,true)=="","overlap drafts never pass strict authority")
	var warnings:=P.overlap_warnings(invalid.parts)
	check(warnings.has(invalid.parts[0].id) and warnings.has(intersecting.id),"both overlapping components receive persistent warnings")
	var recovering:=P.block("steel",Vector3(.10,.15,0))
	var old_depth:=P.overlap_depth(base,recovering)
	var separation:=T.translation_slide([base,recovering],[recovering.id],Vector3(.03,0,0),Vector3.ZERO)
	check(separation.delta.x>.029 and P.overlap_depth(base,separation.parts[1])<old_depth,"existing overlap can be gradually reduced")
	check(P.transition_error([base,recovering],separation.parts).is_empty(),"recovery is a legal editor transition")
	var worse:=recovering.duplicate(true)
	worse.position=[.05,.15,0]
	check(not P.transition_error([base,recovering],[base,worse]).is_empty(),"recovery cannot deepen existing collision")
	var resize_base:=P.block("steel",Vector3(.4,.15,0),Vector3(.2,.2,.2))
	var resize_design: Dictionary={"parts":[base,resize_base]}
	var both:=T.resize_faces(resize_design,resize_base.id,[{"axis":0,"positive":false,"travel":.2},{"axis":0,"positive":true,"travel":.2}])
	check(P.dimensions(both.design.parts[1]).x>.4 and P.relation(base,both.design.parts[1])!=1,"blocked face does not discard free symmetric face")
	var ghost:=P.block("steel",Vector3(.1,.15,0))
	var cleared:=P.clear_placement(ghost,[base],Vector3.RIGHT)
	check(P.relation(base,cleared)==0 and P.center(cleared).x>.29,"placement resolves overlap along surface normal")
	var group_left:=P.block("steel",Vector3(.3,.1,0),Vector3(.2,.2,.2))
	var group_right:=P.block("steel",Vector3(.5,.1,0),Vector3(.2,.2,.2))
	var blocker:=P.block("steel",Vector3(.1,.1,0),Vector3(.2,.2,.2))
	var group_design:=P.empty()
	group_design.parts=[blocker,group_left,group_right]
	group_design=P.with_contacts(group_design)
	var ids: Array=[group_left.id,group_right.id]
	group_design=P.grouped(group_design,ids,"rigid","Joined blocks")
	var stretched:=T.resize_group_faces(group_design,ids,[{"axis":0,"positive":false,"travel":.1},{"axis":0,"positive":true,"travel":.1}])
	var stretch_result: Dictionary=P.with_contacts(stretched.design)
	check(P.group_error(stretch_result).is_empty(),"independent group scaling preserves rigid contact")
	check(P.world_bounds(stretch_result.parts[1]).position.x>=.19999 and P.world_bounds(stretch_result.parts[2]).end.x>.6999,"blocked group face does not cancel expansion of opposite face")
	var free:=P.placement(Vector3(.123,2,.456),Vector3.DOWN,tiny,[],0.0)
	check(is_equal_approx(P.center(free).x,.123) and is_equal_approx(P.center(free).z,.456),"free positioning")
	var snapped:=P.placement(Vector3(.123,2,.456),Vector3.DOWN,tiny,[],.01)
	check(is_equal_approx(P.center(snapped).x,.12) and is_equal_approx(P.center(snapped).z,.46),"adjustable snapping")
	for axis in 3:
		for positive in [true,false]:
			var sized:=P.face_resize(rotated,axis,positive,.03)
			var sign_value:=1.0 if positive else -1.0
			var axis_vector:=P.orientation(rotated)[axis]
			var old_face:=P.center(rotated)-axis_vector*P.dimensions(rotated)[axis]*.5*sign_value
			var new_face:=P.center(sized)-axis_vector*P.dimensions(sized)[axis]*.5*sign_value
			check(old_face.is_equal_approx(new_face),"fixed opposite face %d %s"%[axis,positive])
			var symmetric:=P.face_resize(rotated,axis,positive,.03,true)
			check(P.center(rotated)==P.center(symmetric) and is_equal_approx(P.dimensions(symmetric)[axis],.26),"symmetric face %d %s"%[axis,positive])
	var malformed:=design.duplicate(true)
	malformed.parts[0].position=[NAN,0,0]
	check(P.validate(malformed)!="","reject nonfinite")
	malformed=design.duplicate(true)
	malformed.parts[0].dimensions=[0,1,1]
	check(P.validate(malformed)!="","reject zero dimension")
	malformed=design.duplicate(true)
	malformed.parts[1].id=malformed.parts[0].id
	check(P.validate(malformed)!="","reject duplicate ID")
	var parsed: Variant=JSON.parse_string(JSON.stringify(design))
	var round_trip_error:=P.validate(parsed)
	check(round_trip_error=="","JSON round trip: "+round_trip_error)
	if parsed is Dictionary and not parsed.get("attachments",[]).is_empty():
		parsed.attachments[0].a_face=float(parsed.attachments[0].a_face)+.5
		check(P.validate(parsed)!="","reject fractional persisted face ID")
	var legacy: Dictionary={"name":"Old frame","parts":[{"type":"wood_frame","x":0,"y":0,"z":0}]}
	var upgraded:=P.from_legacy(legacy)
	check(P.validate(upgraded)=="" and not legacy.has("version"),"explicit nonmutating migration")
	legacy.parts.append({"type":"dc_motor","x":1,"y":0,"z":0})
	check(P.from_legacy(legacy).is_empty(),"never silently convert functional legacy")
	check(M.mass("steel",Vector3.ONE)>M.mass("softwood",Vector3.ONE),"material density")
	var joined:=P.grouped(design,[base.id,tiny.id],"rigid","Chassis")
	check(not joined.is_empty() and P.validate(joined)=="","persistent rigid join")
	check(P.expand_rigid(joined,[tiny.id]).size()==2,"rigid selection expands atomically")
	var split:=P.separated(joined,[tiny.id])
	check(split.parts==joined.parts and split.groups.is_empty(),"separation preserves geometry and dissolves single member join")
	var clone:=P.copied(joined,[base.id,tiny.id],Vector3(1,0,0))
	check(clone.parts.size()==2 and clone.groups.size()==1 and clone.parts[0].id!=base.id,"copy remaps nested identities")
	var corrupted:=joined.duplicate(true)
	corrupted.groups[0].members.append(corrupted.groups[0].id)
	check(P.validate(corrupted)!="","reject cyclic hierarchy")
	var demo:=P.demonstration()
	check(P.validate(demo)=="","precision demonstration is a valid blueprint")
	check(P.unanchored(demo).is_empty() and demo.groups.size()==1,"demonstration is connected and grouped")
	if failures.is_empty():print("PRECISION_MODEL PASS ",checks);quit(0)
	else:printerr("PRECISION_MODEL FAIL ",failures.size(),"/",checks);quit(1)
