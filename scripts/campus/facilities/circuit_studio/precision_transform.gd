extends RefCounted
## Editor-only swept transforms. Strict blueprint validation remains the
## authority for saving, fabricating, deploying and running simulation.
const P=preload("res://scripts/campus/facilities/circuit_studio/precision_model.gd")
const Mechanics=preload("res://scripts/campus/facilities/circuit_studio/precision_mechanics.gd")
const MAX_SWEEP_STEPS:=160

static func _translated(part: Dictionary,delta: Vector3) -> Dictionary:
	var next:=part.duplicate(true)
	next.position=P.encode(P.center(part)+delta)
	return next

## Continuous separating-axis interval for translating OBBs. Touching/sliding
## is allowed; intersections are prevented before the end of a fast drag.
static func _entry_contact(a: Dictionary,b: Dictionary,delta: Vector3) -> Dictionary:
	var best: Dictionary={}
	var targets: Array=[]
	var epsilon:=P.tolerance(a,b)
	for shape in P.collision_shapes(b):targets.append({"shape":shape,"bounds":P.shape_aabb(shape).grow(epsilon)})
	targets.sort_custom(func(x,y):return x.bounds.position.x<y.bounds.position.x)
	for sa in P.collision_shapes(a):
		var start_bounds:=P.shape_aabb(sa)
		var swept:=start_bounds.merge(AABB(start_bounds.position+delta,start_bounds.size)).grow(P.tolerance(a,b))
		for item in targets:
			if item.bounds.position.x>swept.end.x:break
			if not swept.intersects(item.bounds):continue
			var hit:=_shape_entry(sa,item.shape,delta,epsilon)
			if not hit.is_empty() and (best.is_empty() or float(hit.fraction)<float(best.fraction)):best=hit
	return best

static func _shape_entry(a: Dictionary,b: Dictionary,delta: Vector3,epsilon: float) -> Dictionary:
	var enter: float=-INF
	var leave:=1.0
	var normal:=Vector3.ZERO
	for axis in P.shape_axes(a,b):
		var av:=P.shape_interval(a,axis)
		var bv:=P.shape_interval(b,axis)
		var speed:=delta.dot(axis)
		if (av.y<=bv.x+epsilon and speed<=0.0) or (av.x>=bv.y-epsilon and speed>=0.0):return {}
		if absf(speed)<1e-12:
			if av.y<=bv.x+epsilon or bv.y<=av.x+epsilon:return {}
			continue
		var lo: float=(bv.x-av.y)/speed
		var hi: float=(bv.y-av.x)/speed
		var axis_enter:=minf(lo,hi)
		if axis_enter>enter:
			enter=axis_enter
			normal=-axis if speed>0.0 else axis
		leave=minf(leave,maxf(lo,hi))
		if enter>=leave:return {}
	if leave<=0.0 or enter>=1.0 or normal.is_zero_approx():return {}
	if enter<0.0 and delta.dot(normal)>=-1e-10:return {}
	return {"fraction":maxf(0.0,enter),"normal":normal}

static func translation_limit(parts: Array,ids: Array,delta: Vector3) -> Dictionary:
	var fraction:=1.0
	var warning:=""
	var normal:=Vector3.ZERO
	for a in parts:
		if a.id not in ids:continue
		var target:=_translated(a,delta)
		var bounds:=P.world_bounds(a)
		if delta.y<0.0 and bounds.position.y+delta.y<0.0:
			var floor_fraction:=clampf(bounds.position.y/-delta.y,0.0,1.0)
			if floor_fraction<fraction:
				fraction=floor_fraction;warning="Construction floor";normal=Vector3.UP
		var swept:=bounds.merge(P.world_bounds(target)).grow(P.EPS)
		for b in parts:
			if b.id in ids or not swept.intersects(P.world_bounds(b).grow(P.EPS)):continue
			# A whole swept AABB that only touches a support cannot intersect it.
			var overlap:=bounds.merge(P.world_bounds(target)).intersection(P.world_bounds(b)).size
			if minf(overlap.x,minf(overlap.y,overlap.z))<=P.tolerance(a,b):continue
			if Mechanics.allowed_overlap(target,b):continue
			if Mechanics.allowed_overlap(a,b) and P.relation(target,b)<=0:continue
			if P.intersects(a,b) and not Mechanics.allowed_overlap(a,b):
				var depth:=P.overlap_depth(a,b)
				if P.overlap_depth(_translated(a,delta*.001),b)<=depth+P.tolerance(a,b) and P.overlap_depth(target,b)<=depth+P.tolerance(a,b):continue
				fraction=0.0;warning=str(b.name);normal=(P.center(a)-P.center(b)).normalized()
				continue
			var hit:=_entry_contact(a,b,delta)
			if not hit.is_empty() and float(hit.fraction)<fraction:
				fraction=float(hit.fraction);warning=str(b.name);normal=hit.normal
	return {"fraction":fraction,"warning":warning,"normal":normal}

## Sweep to contact, then project the unused motion onto the allowed tangent.
## The original input plane is kept throughout; a wall must not force the
## component back to its drag start or push it outside the chosen axis plane.
static func translation_slide(parts: Array,ids: Array,delta: Vector3,plane_normal: Vector3,definitions: Dictionary={},allow_slide:=true) -> Dictionary:
	var working: Array=parts.duplicate(true)
	var total:=Vector3.ZERO
	var remaining:=delta
	var warning:=""
	var restriction:=plane_normal.normalized()
	for iteration in 6:
		if remaining.length_squared()<1e-16:break
		var limit:=translation_limit(working,ids,remaining)
		var fraction:=float(limit.fraction)
		var accepted:=remaining*fraction
		var candidate: Array=working.duplicate(true)
		for i in candidate.size():
			if candidate[i].id in ids:candidate[i]=_translated(candidate[i],accepted)
		# Float rounding or a construction bound must not invalidate the
		# whole drag. Retain the last valid swept interval.
		if not P.transition_error(working,candidate,ids,definitions).is_empty():
			var lo:=0.0
			var hi:=fraction
			for step in 18:
				var mid:=(lo+hi)*.5
				var probe: Array=working.duplicate(true)
				for i in probe.size():
					if probe[i].id in ids:probe[i]=_translated(probe[i],remaining*mid)
				if P.transition_error(working,probe,ids,definitions).is_empty():lo=mid;candidate=probe
				else:hi=mid
			fraction=lo
			accepted=remaining*fraction
			if lo==0.0:candidate=working
			warning="Construction limit"
		working=candidate
		total+=accepted
		if fraction>=1.0-1e-7:break
		if not str(limit.warning).is_empty():warning=str(limit.warning)
		if not allow_slide:break
		var normal: Vector3=limit.normal
		remaining*=1.0-fraction
		if normal.is_zero_approx():break
		# Correct only within the drag plane. This preserves XY/XZ/YZ
		# constraints even when the obstacle is tilted.
		var tangent_normal:=normal-restriction*normal.dot(restriction)
		if tangent_normal.length_squared()<1e-10:break
		tangent_normal=tangent_normal.normalized()
		var inward:=remaining.dot(tangent_normal)
		if inward>=-1e-10:break
		remaining-=tangent_normal*inward
	return {"delta":total,"parts":working,"warning":warning}

static func _error(before: Dictionary,design: Dictionary,ids: Array,definitions: Dictionary) -> String:
	var issue:=P.transition_error(before.parts,design.parts,ids,definitions)
	if not issue.is_empty():return issue
	if not design.get("groups",[]).is_empty():
		issue=P.group_error(P.with_contacts(design))
		if not issue.is_empty():return issue
	if not design.get("joints",[]).is_empty():return Mechanics.joint_error(design)
	return ""

## For rotations and shape changes, sample the actual transform path rather
## than merely testing its end. Never jump beyond the checked interval when
## the safety budget is exhausted. Translation uses the exact SAT above.
static func _safe_axial_spin(before: Dictionary,after: Dictionary,ids: Array) -> bool:
	if ids.size()!=1:return false
	var original: Dictionary={};var target: Dictionary={}
	for part in before.parts:
		if part.id==ids[0]:original=part;break
	for part in after.parts:
		if part.id==ids[0]:target=part;break
	if original.is_empty() or target.is_empty() or original.type not in ["spur_gear","helical_gear","internal_gear","worm_wheel","worm","bevel_gear","face_gear"]:return false
	if not P.center(original).is_equal_approx(P.center(target)) or original.parameters!=target.parameters or Mechanics.axis(original).dot(Mechanics.axis(target))<.999999:return false
	var radius:=P.dimensions(original).x*.5
	var envelope: Dictionary=original.duplicate(true)
	# A solid cylinder bounds every angular orientation of the teeth.
	envelope.type="rotor";envelope.parameters={"radius":radius,"length":P.dimensions(original).y,"bore":0.0}
	for other in before.parts:
		if other.id==original.id or Mechanics.allowed_overlap(original,other) and Mechanics.allowed_overlap(target,other):continue
		if not P.world_bounds(envelope).grow(P.EPS).intersects(P.world_bounds(other)):continue
		if P.intersects(envelope,other):return false
	return true

static func sweep(before: Dictionary,ids: Array,make_candidate: Callable,motion: float,definitions: Dictionary={}) -> Dictionary:
	var end: Dictionary=make_candidate.call(1.0)
	if _safe_axial_spin(before,end,ids) and _error(before,end,ids,definitions).is_empty():return {"design":end,"warning":"","fraction":1.0}
	var moving_bounds:=AABB()
	var found:=false
	var feature:=INF
	for part in before.parts:
		if part.id not in ids:continue
		var box:=P.world_bounds(part).grow(maxf(motion,0.0))
		moving_bounds=box if not found else moving_bounds.merge(box)
		found=true
		var d:=P.dimensions(part)
		feature=minf(feature,minf(d.x,minf(d.y,d.z)))
	if not found:return {"design":end,"warning":"","fraction":1.0}
	var nearby:=moving_bounds.position.y<=0.0
	for part in before.parts:
		if part.id in ids:continue
		if not moving_bounds.intersects(P.world_bounds(part).grow(P.EPS)):continue
		nearby=true
		var d:=P.dimensions(part)
		feature=minf(feature,minf(d.x,minf(d.y,d.z)))
	var final_error:=_error(before,end,ids,definitions)
	if not nearby and final_error.is_empty():return {"design":end,"warning":"","fraction":1.0}
	var required:=maxi(1,ceili(motion/maxf(feature*.25,.000025)))
	var count:=mini(required,MAX_SWEEP_STEPS)
	var good:=0.0
	var result:=before
	for index in range(1,count+1):
		var fraction:=float(index)/float(required)
		var candidate: Dictionary=make_candidate.call(fraction)
		var issue:=_error(before,candidate,ids,definitions)
		if issue.is_empty():
			good=fraction
			result=candidate
			continue
		var bad:=fraction
		for _iteration in 20:
			var middle: float=(good+bad)*.5
			var trial: Dictionary=make_candidate.call(middle)
			if _error(before,trial,ids,definitions).is_empty():
				good=middle
				result=trial
			else:bad=middle
		return {"design":result,"warning":issue,"fraction":good}
	return {"design":result,"warning":"Transform stopped at the checked collision interval" if good<1.0 else "","fraction":good}


## Independent face requests: keep accepted faces even if another face is
## obstructed. Each step is swept against the geometry accepted so far.
static func resize_faces(before: Dictionary,id: String,requests: Array,definitions: Dictionary={},obstruct: bool=true) -> Dictionary:
	var working:=before.duplicate(true)
	var warning:=""
	for request in requests:
		var index:=-1
		for i in working.parts.size():
			if working.parts[i].id==id:index=i;break
		if index<0:break
		var origin: Dictionary=working.parts[index]
		var make:=func(fraction: float)->Dictionary:
			var candidate:=working.duplicate(true)
			candidate.parts[index]=P.face_resize(origin,int(request.axis),bool(request.positive),float(request.travel)*fraction,bool(request.get("symmetric",false)))
			return reflow_mesh(working,candidate,id,true)
		if obstruct:
			if origin.type in Mechanics.GEARS:
				var final_gear: Dictionary=make.call(1.0)
				var issue:=P.transition_error(working.parts,final_gear.parts,[],definitions)
				if issue.is_empty():working=final_gear
				else:warning=issue
				continue
			# A single-face box resize is monotonic: a valid endpoint proves
			# that its nested intermediate volumes cannot introduce overlap.
			if origin.type=="structural_block":
				var final: Dictionary=make.call(1.0)
				if P.transition_error(working.parts,final.parts,[id],definitions).is_empty():working=final;continue
			var swept:=sweep(working,[id],make,absf(float(request.travel)),definitions)
			working=swept.design
			if not str(swept.warning).is_empty():warning=str(swept.warning)
		else:working=make.call(1.0)
	return {"design":working,"warning":warning}

## Exact axis stretches for aligned boxes, uniform shape-preserving
## scaling for mixed orientations and mechanisms (no unrepresentable shear).
static func group_frame(parts: Array,ids: Array) -> Dictionary:
	var first: Dictionary={}
	for part in parts:
		if part.id in ids:first=part;break
	if first.is_empty():return {}
	var basis:=P.orientation(first)
	var inverse:=basis.inverse()
	var bounds:=AABB()
	var initialized:=false
	var stretchable:=true
	for part in parts:
		if part.id not in ids:continue
		var local:=inverse*P.orientation(part)
		var box:=Transform3D(local,inverse*P.center(part))*AABB(-P.dimensions(part)*.5,P.dimensions(part))
		bounds=box if not initialized else bounds.merge(box)
		initialized=true
		if part.type not in ["structural_block","electrical"]:stretchable=false
		for i in 3:
			var n:=local[i].abs()
			if maxf(n.x,maxf(n.y,n.z))<.999999:stretchable=false
	return {"basis":basis,"bounds":bounds,"center":basis*bounds.get_center(),"stretchable":stretchable}

static func _group_face_candidate(before: Dictionary,ids: Array,axis: int,positive: bool,travel: float,symmetric: bool=false) -> Dictionary:
	var frame:=group_frame(before.parts,ids)
	if frame.is_empty():return before.duplicate(true)
	var basis: Basis=frame.basis
	var inverse:=basis.inverse()
	var box: AABB=frame.bounds
	var uniform: bool=not frame.stretchable
	var factor:=clampf(1.0+travel*(2.0 if symmetric else 1.0)/maxf(box.size[axis],P.MIN_DIMENSION),.001,1000.0)
	var anchor:=box.get_center()
	if not symmetric:anchor[axis]=box.position[axis] if positive else box.end[axis]
	var factors:=Vector3.ONE*factor if uniform else Vector3.ONE
	factors[axis]=factor
	var candidate:=before.duplicate(true)
	for i in candidate.parts.size():
		var part: Dictionary=before.parts[i]
		if part.id not in ids:continue
		var local_center:=inverse*P.center(part)
		var next: Dictionary
		if uniform:next=P.scaled_part(part,factor)
		else:
			var local_basis:=inverse*P.orientation(part)
			var dimensions:=P.dimensions(part)
			for j in 3:dimensions[j]*=(local_basis[j]*factors).length()
			next=P.normalize_dimensions(part,dimensions)
		next.position=P.encode(basis*(anchor+(local_center-anchor)*factors))
		candidate.parts[i]=next
	return candidate

static func resize_group_faces(before: Dictionary,ids: Array,requests: Array,definitions: Dictionary={},obstruct: bool=true) -> Dictionary:
	var working:=before.duplicate(true)
	var frame:=group_frame(before.parts,ids)
	if frame.is_empty():return {"design":working,"warning":""}
	var warning:=""
	for request in requests:
		if absf(float(request.travel))<1e-10:continue
		var origin:=working
		var make:=func(fraction: float)->Dictionary:
			return _group_face_candidate(origin,ids,int(request.axis),bool(request.positive),float(request.travel)*fraction,bool(request.get("symmetric",false)))
		var extent: AABB=frame.bounds
		var motion:=absf(float(request.travel))*(maxf(1.0,extent.size.length()/maxf(extent.size[int(request.axis)],P.MIN_DIMENSION)) if not frame.stretchable else 1.0)
		if obstruct:
			var swept:=sweep(working,ids,make,motion,definitions)
			working=swept.design
			if not str(swept.warning).is_empty():warning=str(swept.warning)
		else:working=make.call(1.0)
	return {"design":working,"warning":warning}

## Preserve the mounting plane of functional packages during inspector edits.
static func preserve_mount(original: Dictionary,target: Dictionary,design: Dictionary) -> Dictionary:
	if P.dimensions(original).is_equal_approx(P.dimensions(target)):return target
	var basis:=P.orientation(original)
	var normal:=Vector3.ZERO
	var priority:=-INF
	if P.world_bounds(original).position.y<=P.EPS:
		normal=Vector3.UP;priority=2.0
	for edge in design.get("attachments",[]):
		if edge.a!=original.id and edge.b!=original.id:continue
		var face:=int(edge.a_face if edge.a==original.id else edge.b_face)
		var outward:=basis[int(face/2)]*(1.0 if face%2==1 else -1.0)
		var n: Vector3=-outward
		var change:=absf(P.support(basis,P.dimensions(target)*.5,n)-P.support(basis,P.dimensions(original)*.5,n))
		if change<=P.EPS:continue
		if n.y>priority:normal=n;priority=n.y
	if normal.is_zero_approx():
		var next:=target.duplicate(true)
		var deficit:=maxf(0.0,-P.world_bounds(next).position.y)
		if deficit>P.EPS:next.position=P.encode(P.center(next)+Vector3.UP*deficit)
		return next
	var next:=target.duplicate(true)
	var change:=P.support(P.orientation(target),P.dimensions(target)*.5,normal)-P.support(basis,P.dimensions(original)*.5,normal)
	next.position=P.encode(P.center(original)+normal*change)
	var deficit:=maxf(0.0,-P.world_bounds(next).position.y)
	if deficit>P.EPS:next.position=P.encode(P.center(next)+Vector3.UP*deficit)
	return next

## A generated support can be translated as a unit without dragging
## unrelated assemblies, the foundation, or a motor housing.
static func _gear_support(design: Dictionary,id: String) -> Array:
	for group in design.get("groups",[]):
		if group.kind!="assembly" or group.name!="Rotational support":continue
		var ids:=P.leaves(design,[group.id])
		if id not in ids:continue
		if design.parts.filter(func(part):return part.id in ids and part.id!=id and part.type not in ["shaft","bearing"]).is_empty():return ids
	return [id]

static func _gear_pinned(part: Dictionary,design: Dictionary,own_support: Array) -> bool:
	for member in design.parts:
		if member.id not in own_support:continue
		if member.id!=part.id and member.type!="shaft":continue
		for other in design.parts:
			if other.id in own_support:continue
			var connection:=Mechanics.shaft_connection(member,other)
			if not connection.is_empty() and connection.kind=="shaft":return true
	return false

## Reconstruct each previously engaged pair in its original shaft frames.
## Do not use the placement snap to change axes or overwrite tooth settings.
static func _reflow_pair(source: Dictionary,target: Dictionary,old_source: Dictionary,old_target: Dictionary,kind: String) -> Dictionary:
	var next:=target.duplicate(true)
	var axis:=Mechanics.axis(source)
	var offset:=P.center(old_target)-P.center(old_source)
	var pa:=Mechanics.pitch_radius(source);var pb:=Mechanics.pitch_radius(target)
	if kind in ["gear","internal"]:
		var radial:=offset-axis*offset.dot(axis)
		if radial.length_squared()<1e-12:return {}
		var distance:=absf(pa-pb) if kind=="internal" else pa+pb
		next.position=P.encode(P.center(source)+axis*offset.dot(axis)+radial.normalized()*distance)
		if source.type=="spur_gear" and target.type=="spur_gear" and Mechanics.axis(target).dot(axis)>.999:
			var phased:=Mechanics.snap_to(next,source)
			if not Mechanics.engagement(phased,source).is_empty():next.rotation=phased.rotation
	elif kind=="bevel":
		var apex:=P.center(source)+axis*pa/tan(deg_to_rad(float(source.parameters.cone_angle)))
		next.position=P.encode(apex-Mechanics.axis(target)*pb/tan(deg_to_rad(float(target.parameters.cone_angle))))
	elif kind=="worm":
		var normal:=axis.cross(Mechanics.axis(target)).normalized()
		if normal.length_squared()<.5:return {}
		next.position=P.encode(P.center(source)+offset-normal*offset.dot(normal)+normal*signf(offset.dot(normal))*(pa+pb))
	elif kind=="face":
		if source.type=="face_gear":
			var radial:=offset-axis*offset.dot(axis)
			if radial.length_squared()<1e-12:return {}
			next.position=P.encode(P.center(source)+radial.normalized()*pa+axis*(float(source.parameters.face_width)*.5+pb))
		else:
			var face_axis:=Mechanics.axis(target)
			var outward: Vector3=-offset+face_axis*offset.dot(face_axis)
			if outward.length_squared()<1e-12:return {}
			next.position=P.encode(P.center(source)-outward.normalized()*pb-face_axis*(float(target.parameters.face_width)*.5+pa))
	elif kind=="rack":
		if source.type=="rack":
			var n:=P.orientation(source).y
			next.position=P.encode(P.center(source)+offset-n*offset.dot(n)+n*(float(source.parameters.height)*.5+pb))
		else:
			var n:=P.orientation(target).y
			next.position=P.encode(P.center(source)+offset-n*offset.dot(n)-n*(float(target.parameters.height)*.5+pa))
	else:return {}
	return next if not Mechanics.engagement(source,next).is_empty() else {}

## Reflow a connected external gear train, preserving its old centre-line
## directions and moving generated bearings with their gears. A diameter
## gizmo can quantize to whole teeth at the established module; an explicit
## module edit is never silently rewritten.
static func reflow_mesh(before: Dictionary,after: Dictionary,id: String,preserve_pitch: bool=false) -> Dictionary:
	var previous: Dictionary={};var current: Dictionary={}
	for part in before.parts:previous[part.id]=part
	for part in after.parts:current[part.id]=part
	var original: Dictionary=previous.get(id,{})
	var edited: Dictionary=current.get(id,{})
	var supported: Array=Mechanics.GEARS
	if original.is_empty() or edited.is_empty() or original.type not in supported or original.parameters==edited.parameters:return after
	var old_p: Dictionary=original.parameters;var new_p: Dictionary=edited.parameters
	var geometry_changed: bool=not P.dimensions(original).is_equal_approx(P.dimensions(edited)) or not Mechanics._module_match(original,edited) or old_p.get("helix_angle")!=new_p.get("helix_angle") or old_p.get("handedness")!=new_p.get("handedness") or old_p.get("cone_angle")!=new_p.get("cone_angle")
	if not geometry_changed:return after
	var adjacent: Dictionary={}
	for edge in Mechanics.connections(before.parts,before.get("joints",[])).edges:
		if edge.kind not in ["gear","internal","bevel","worm","face","rack"] or previous[edge.a].type not in supported or previous[edge.b].type not in supported:continue
		if not adjacent.has(edge.a):adjacent[edge.a]=[]
		if not adjacent.has(edge.b):adjacent[edge.b]=[]
		adjacent[edge.a].append(edge.b);adjacent[edge.b].append(edge.a)
	if not adjacent.has(id):return after
	var component: Array=[id];var seen: Dictionary={id:true}
	var cursor:=0
	while cursor<component.size():
		var member: String=component[cursor];cursor+=1
		for neighbor in adjacent.get(member,[]):
			if not seen.has(neighbor):seen[neighbor]=true;component.append(neighbor)
	if preserve_pitch and not is_equal_approx(float(old_p.module),float(new_p.module)):
		var requested: Dictionary=edited.duplicate(true)
		requested.parameters.module=old_p.module
		if original.type=="worm":
			requested.parameters.pitch_diameter=maxf(.0001,P.dimensions(edited).x-2.0*float(old_p.module))
		elif original.type=="rack":
			requested.parameters.teeth=clampi(roundi(P.dimensions(edited).x/(PI*float(old_p.module))),3,256)
		else:
			var addendum: float=5.0 if original.type=="internal_gear" else 2.0
			requested.parameters.teeth=clampi(roundi(P.dimensions(edited).x/float(old_p.module)-addendum),3,256)
		# A diameter change must not shrink a fitted shaft bore or change its pitch.
		if old_p.has("bore"):requested.parameters.bore=old_p.bore
		requested=Mechanics.normalize(requested)
		if not Mechanics.part_error(requested).is_empty():return before
		edited=requested;current[id]=edited
	# Bevel pitch cones share one apex. For diameter/tooth-count changes
	# recompute both cones at their original included shaft angle.
	var adjusted: Dictionary={}
	for member in component:
		for neighbor in adjacent.get(member,[]):
			if str(member)>str(neighbor):continue
			var a: Dictionary=current[member];var b: Dictionary=current[neighbor]
			if a.type!="bevel_gear" or b.type!="bevel_gear" or not Mechanics._module_match(a,b):continue
			if is_equal_approx(Mechanics.pitch_radius(a),Mechanics.pitch_radius(previous[member])) and is_equal_approx(Mechanics.pitch_radius(b),Mechanics.pitch_radius(previous[neighbor])):continue
			if a.parameters.cone_angle!=previous[member].parameters.cone_angle or b.parameters.cone_angle!=previous[neighbor].parameters.cone_angle:continue
			var angle:=acos(clampf(Mechanics.axis(a).dot(Mechanics.axis(b)),-1.0,1.0))
			var ra:=Mechanics.pitch_radius(a);var rb:=Mechanics.pitch_radius(b)
			var cone_a:=rad_to_deg(atan2(ra*sin(angle),rb+ra*cos(angle)))
			var cone_b:=rad_to_deg(angle)-cone_a
			for item in [[member,cone_a],[neighbor,cone_b]]:
				var key: String=item[0];var cone: float=item[1]
				if adjusted.has(key) and absf(float(adjusted[key])-cone)>.001:return before
				var replacement: Dictionary=current[key].duplicate(true)
				replacement.parameters.cone_angle=cone
				replacement=Mechanics.normalize(replacement)
				if not Mechanics.part_error(replacement).is_empty():return before
				current[key]=replacement;adjusted[key]=cone
	var supports: Dictionary={};var pinned: Dictionary={}
	for member in component:
		supports[member]=_gear_support(before,member)
		pinned[member]=_gear_pinned(previous[member],before,supports[member])
	var anchor: String=str(adjacent[id][0])
	for member in component:
		if pinned[member]:anchor=member;break
	# Radial resizing does not drag a gear off a fixed shaft.
	if pinned[id]:
		var direction:=Mechanics.axis(original)
		var axial: float=(P.center(edited)-P.center(original)).dot(direction)
		var centered: Dictionary=edited.duplicate(true)
		centered.position=P.encode(P.center(original)+direction*axial)
		current[id]=centered
	var solved: Dictionary={anchor:current[anchor]}
	var pending: Array=[anchor];cursor=0
	while cursor<pending.size():
		var parent: String=pending[cursor];cursor+=1
		for neighbor in adjacent.get(parent,[]):
			if solved.has(neighbor):continue
			var source: Dictionary=solved[parent];var target: Dictionary=current[neighbor].duplicate(true)
			var old_source: Dictionary=previous[parent];var old_target: Dictionary=previous[neighbor]
			var kind: String=Mechanics.engagement(old_source,old_target).kind
			var aligned:=_reflow_pair(source,target,old_source,old_target,kind)
			var compatible:=not aligned.is_empty()
			if compatible:target=aligned
			else:
				# Never leave incompatible teeth intersecting. A deliberately
				# changed pitch/hand/cone may disengage, whereas a requested
				# pitch-preserving edit must not silently break a transmission.
				if preserve_pitch:return before
				var offset:=P.center(old_target)-P.center(old_source)
				if offset.length_squared()<1e-12:return before
				var distance:=maxf(offset.length(),(P.dimensions(source).length()+P.dimensions(target).length())*.5+P.EPS*4.0)
				# Ordinary external gears need only their radial outside diameters.
				if kind=="gear":
					var n:=Mechanics.axis(source)
					var radial:=offset-n*offset.dot(n)
					distance=maxf(radial.length(),(P.dimensions(source).x+P.dimensions(target).x)*.5+P.EPS*4.0)
					target.position=P.encode(P.center(source)+n*offset.dot(n)+radial.normalized()*distance)
				else:target.position=P.encode(P.center(source)+offset.normalized()*distance)
			if pinned[neighbor]:
				if compatible and Mechanics.engagement(source,current[neighbor]).is_empty():return before
				if not compatible and P.intersects(source,current[neighbor]):return before
				target=current[neighbor]
			solved[neighbor]=target;pending.append(neighbor)
	# Do not break a compatible loop merely because it was traversed along
	# a spanning tree. Fixed shafts or overconstrained geometry stay put.
	for parent in adjacent:
		if not solved.has(parent):continue
		for neighbor in adjacent[parent]:
			if not solved.has(neighbor):continue
			var a: Dictionary=solved[parent];var b: Dictionary=solved[neighbor]
			if Mechanics._module_match(a,b) and Mechanics.engagement(a,b).is_empty() and (preserve_pitch or (parent!=id and neighbor!=id)):return before if preserve_pitch else after
	var result:=after.duplicate(true)
	var updates: Dictionary={}
	for member in solved:
		var target: Dictionary=solved[member]
		var delta:=P.center(target)-P.center(previous[member])
		# Translate the generated support laterally from its pre-edit gear centre.
		# An axial size edit must not lift the bearing off its foundation.
		var support_axis:=Mechanics.axis(previous[member])
		if solved[member].type in ["spur_gear","helical_gear","internal_gear"] and adjacent[member].all(func(n):return previous[n].type in ["spur_gear","helical_gear","internal_gear"]):delta-=support_axis*delta.dot(support_axis)
		updates[member]=target
		for support_id in supports[member]:
			if support_id==member or not current.has(support_id) or updates.has(support_id):continue
			var support: Dictionary=current[support_id].duplicate(true)
			support.position=P.encode(P.center(previous[support_id])+delta)
			updates[support_id]=support
	for i in result.parts.size():
		if updates.has(result.parts[i].id):result.parts[i]=updates[result.parts[i].id]
	return result

## Apply typed inspector geometry edits with the same swept rules as gizmos.
## Discrete functional settings must be accepted or rejected as a whole.
static func inspector_limit(before: Dictionary,after: Dictionary,id: String,key: String,definitions: Dictionary={}) -> Dictionary:
	var original: Dictionary={}
	var target: Dictionary={}
	var index:=-1
	for part in before.parts:
		if part.id==id:original=part;break
	for i in after.parts.size():
		if after.parts[i].id==id:target=after.parts[i];index=i;break
	if original.is_empty() or target.is_empty():return {"design":after,"warning":""}
	var motion:=P.center(original).distance_to(P.center(target))+P.dimensions(original).distance_to(P.dimensions(target))
	motion+=deg_to_rad(P.vector(original.rotation).distance_to(P.vector(target.rotation)))*maxf(P.dimensions(original).length(),P.dimensions(target).length())
	if motion<=1e-12:return {"design":after,"warning":""}
	# Discrete gear changes, including an automatic support reposition, are
	# validated together as one edit, not interpolated into invalid teeth.
	if original.type in Mechanics.GEARS and (key.begins_with("functional.") or key.begins_with("dimensions")):return {"design":after,"warning":""}
	if key.begins_with("position"):
		var delta:=P.center(target)-P.center(original)
		var limit:=translation_limit(before.parts,[id],delta)
		var result:=after.duplicate(true)
		result.parts[index].position=P.encode(P.center(original)+delta*float(limit.fraction))
		return {"design":result,"warning":("Obstructed by "+str(limit.warning)) if float(limit.fraction)<1.0 else ""}
	var parameter:=key.trim_prefix("functional.")
	if key.begins_with("functional."):
		if original.type=="electrical":return {"design":after,"warning":""}
		if parameter in ["teeth","segments","starts","handedness","turns","pole_pairs"]:return {"design":after,"warning":""}
		if not original.parameters.has(parameter) or not target.parameters.has(parameter):return {"design":after,"warning":""}
	elif not key.begins_with("dimensions") and not key.begins_with("rotation"):
		return {"design":after,"warning":""}
	var make:=func(fraction: float)->Dictionary:
		var result:=after.duplicate(true)
		var part:=original.duplicate(true)
		if key.begins_with("dimensions"):
			part=P.normalize_dimensions(original,P.dimensions(original).lerp(P.dimensions(target),fraction))
		elif key.begins_with("rotation"):
			part.rotation=P.encode(P.vector(original.rotation).lerp(P.vector(target.rotation),fraction))
		else:
			part.parameters[parameter]=lerpf(float(original.parameters[parameter]),float(target.parameters[parameter]),fraction)
			part=Mechanics.normalize(part)
		if key.begins_with("dimensions") or key.begins_with("functional."):
			part=preserve_mount(original,part,before)
		result.parts[index]=part
		return result
	# A typed dimension is an absolute target, not a mouse-travel budget.
	# Shrinking a mounted box cannot cross an intervening obstacle if its
	# final pose is valid; accept the requested value in one transaction.
	if key.begins_with("dimensions") and original.type in ["structural_block","electrical"] and _error(before,after,[id],definitions).is_empty():
		return {"design":after,"warning":"","fraction":1.0}
	return sweep(before,[id],make,motion,definitions)
