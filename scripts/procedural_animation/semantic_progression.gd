extends RefCounted
## Bounded visual-story evidence from the actual playback evaluator.
## Text, highlighting, camera drift, and repeated particle phase do not
## count as a newly demonstrated physical state. Sampled evidence is
## conservative; independent semantic review is still required.
const Player=preload("res://scripts/procedural_animation/playback.gd")
const Spec=preload("res://scripts/procedural_animation/spatial_document.gd")
const Motion=preload("res://scripts/procedural_animation/motion_math.gd")
const FRACTIONS:=[.005,.15,.30,.45,.60,.75,.90,.995]
const ADVANCE_OPS:=["move","slide","follow","rotate","hinge","scale","expand","compress","deform","morph","surface_slide","explode","reassemble","section","connect","bend_wire","stretch_wire","move_load","trace_node","compare_nodes","draw","sweep","increase_resistance","reverse_probes","set_mode","reveal_interior","operate","replace_load"]
const CHANGE_WORDS:="\\b(?:bend(?:s|ing)?|stretch(?:es|ing)?|reshape(?:s|d|ing)?|reposition(?:s|ed|ing)?|deform(?:s|ed|ing)?|expand(?:s|ed|ing)?|compress(?:es|ed|ing)?|swap(?:s|ped|ping)?|separat(?:e|es|ed|ing)|displac(?:e|es|ed|ing))\\b"
# A visibility reveal is valid for construction and inspection, not proof
# that a named part actually moved or changed shape.
const TRANSFORM_OPS:=["move","slide","follow","rotate","hinge","scale","expand","compress","deform","morph","surface_slide","explode","reassemble","bend_wire","stretch_wire","move_load"]
const GEOMETRY_WORDS:="\\b(?:bend(?:s|ing)?|stretch(?:es|ing)?|reshape(?:s|d|ing)?|reposition(?:s|ed|ing)?|deform(?:s|ed|ing)?|expand(?:s|ed|ing)?|compress(?:es|ed|ing)?|displac(?:e|es|ed|ing))\\b"
const MAX_STAGNANT_SECONDS:=8.5
const DISTINCT_STEPS:=["move","slide","follow","rotate","hinge","scale","expand","compress","deform","morph","surface_slide","explode","reassemble","section","bend_wire","stretch_wire","move_load","trace_node","compare_nodes","draw","sweep","increase_resistance","reverse_probes","set_mode","reveal_interior","operate","replace_load"]

static func _v2(values: Array,point: Vector2,scale: float) -> void:
	values.append(point.x*scale);values.append(point.y*scale)

static func _v3(values: Array,point: Vector3,scale: float) -> void:
	values.append(point.x*scale);values.append(point.y*scale);values.append(point.z*scale)

static func _pose2(transform: Transform2D) -> Array:
	var values: Array=[]
	_v2(values,transform.origin,.2);_v2(values,transform.x,10.);_v2(values,transform.y,10.)
	return values

static func _pose3(transform: Transform3D) -> Array:
	var values: Array=[]
	_v3(values,transform.origin,10.)
	for axis in [transform.basis.x,transform.basis.y,transform.basis.z]:_v3(values,axis,8.)
	return values

static func _parents(player: RefCounted,id: String) -> Array:
	var owners: Array=[id]
	var cursor:=str(player.objects[id].get("parent",""))
	while not cursor.is_empty() and cursor not in owners:
		owners.append(cursor);cursor=str(player.objects[cursor].get("parent",""))
	if player.objects[id].has("route"):
		var route: String=player.objects[id].route
		if route not in owners:owners.append_array(_parents(player,route))
	return owners

static func _snapshot(player: RefCounted) -> Dictionary:
	var states: Dictionary={};var ambient: Dictionary={};var owners: Dictionary={}
	for item: Dictionary in player.ordered:
		if item.type in ["group","camera","text","value","equation","table"] or not player.visible_at_time(item) or float(player.object_pose(item).alpha)<.15:continue
		var id: String=item.id
		if item.type=="spatial":
			var native: Dictionary=player.compiled.spatial_scenes[id]
			var world:=Spec.world_states(native,player.inputs,player.clock)
			for node: Dictionary in native.order:
				var state: Dictionary=world[node.id]
				if node.type in ["group","label"] or not state.visible or float(state.alpha)<.15:continue
				var name:=id+"/"+str(node.id)
				var shape:=_pose3(state.transform)
				var programs: Dictionary=native.programs[node.id]
				for key in ["deform","cut_offset"]:
					if node.has(key) or programs.has(key) or node.get("tracks",{}).has(key):shape.append(Spec.sample(node,programs,key,player.inputs,player.clock,float(node.get(key,0.)))*10.)
				if node.type=="particles":ambient[name]=fposmod(Spec.sample(node,programs,"progress",player.inputs,player.clock,float(node.get("progress",0.))),1.)
				states[name]=shape
				var ancestors:=_parents(player,id)
				var cursor: String=node.id
				while not cursor.is_empty():
					ancestors.append(id+"/"+cursor);cursor=str(native.indexed[cursor].get("parent",""))
				owners[name]=ancestors
			continue
		if maxf(Color(str(item.get("color","e2edf4"))).a,Color(str(item.get("fill","00000000"))).a)<.15:continue
		var progress: float=player.property(item,"progress")
		if item.type in ["line","arrow","path","graph","arc"] and progress<.015:continue
		var pose: Dictionary=player.object_pose(item,false)
		var shape:=_pose2(pose.transform)
		for key in ["width","height","radius"]:shape.append(player.property(item,key)*.2)
		if item.type!="particles":shape.append(progress*12.)
		if item.type=="component":shape.append(player.property(item,"polarity")*5.)
		if item.type in ["path","particles"] and player.compiled.paths.has(id):
			var path: Dictionary=player.path_geometry(id,false)
			shape.append(float(path.length)*.2)
			for fraction in [0.,.2,.4,.6,.8,1.]:
				var point: Vector2=Motion.path_sample(path,float(fraction)).position
				_v2(shape,point,.2)
		if item.type=="particles":
			shape.append(player.property(item,"rate")*20.)
			var particles: Array=player.particle_samples(item)
			if not particles.is_empty():ambient[id]=particles[0].position
		elif item.type=="graph":
			var cursor: Vector2=player.graph_cursor(item)
			if cursor.is_finite():ambient[id]=cursor
			if item.has("function") or item.has("model"):
				var low: float=player.property(item,"x_min")
				var high: float=player.property(item,"x_max")
				var scale: float=12./maxf(.000001,absf(player.property(item,"y_max")-player.property(item,"y_min")))
				for fraction in [0.,.25,.5,.75,1.]:
					var point: Vector2=player.sample_point(id,lerpf(low,high,float(fraction)))
					shape.append(point.y*scale if point.is_finite() else 0.)
		states[id]=shape;owners[id]=_parents(player,id)
	return {"states":states,"ambient":ambient,"owners":owners}

static func _different(a: Array,b: Array,margin: float=.45) -> bool:
	if a.size()!=b.size():return true
	for i in a.size():
		if absf(float(a[i])-float(b[i]))>margin:return true
	return false

static func _extend(envelope: Dictionary,states: Dictionary) -> void:
	for id in states:
		var values: Array=states[id]
		if not envelope.has(id):envelope[id]={"low":values.duplicate(),"high":values.duplicate()};continue
		var row: Dictionary=envelope[id]
		if row.low.size()!=values.size():envelope[id]={"low":values.duplicate(),"high":values.duplicate()};continue
		for j in values.size():
			row.low[j]=minf(float(row.low[j]),float(values[j]))
			row.high[j]=maxf(float(row.high[j]),float(values[j]))

static func _advanced(previous: Dictionary,next: Dictionary) -> Array:
	var changed: Array=[]
	for id in next:
		if not previous.has(id):changed.append(id);continue
		var a: Dictionary=previous[id];var b: Dictionary=next[id]
		if a.low.size()!=b.low.size():changed.append(id);continue
		for j in a.low.size():
			var margin:=maxf(.85,.18*maxf(float(a.high[j])-float(a.low[j]),float(b.high[j])-float(b.low[j])))
			if float(b.low[j])<float(a.low[j])-margin or float(b.high[j])>float(a.high[j])+margin:
				changed.append(id);break
	return changed

## Accumulate the range of every already-demonstrated subject. A repeating
## rotation or wave sampled at a different phase is not a new explanation.
## Explicit new actions can revisit old states (e.g. a mechanism returning).
static func _remember(history: Dictionary,current: Dictionary) -> void:
	for id in current:
		var row: Dictionary=current[id]
		_extend(history,{id:row.low})
		_extend(history,{id:row.high})

static func _issue(issues: Array,seen: Dictionary,code: String,source_index: int,beat: int,message: String) -> void:
	var key:=code+":"+str(source_index)
	if seen.has(key) or issues.size()>=10:return
	seen[key]=true
	issues.append({"code":code,"source_index":source_index,"beat":beat+1,"message":message})

static func _target_changed(target: String,ids: Array,owners: Dictionary,identities: Dictionary) -> bool:
	if target.is_empty():return not ids.is_empty()
	var record: Dictionary=identities.get(target,{})
	if record.is_empty():return false
	var candidates: Array=[]
	if record.has("spatial_part"):candidates.append(str(record.body)+"/"+str(record.spatial_part))
	else:
		candidates.append(str(record.get("body","")))
		if "/" not in target:candidates.append(str(record.get("group","")))
	for id in ids:
		if owners.get(id,[]).any(func(parent):return parent in candidates):return true
	return false

static func audit(slide: Dictionary,source: Dictionary,receipt: Dictionary) -> Dictionary:
	var player:=Player.new()
	if slide.get("elements",[]).is_empty() or not player.load_scene(slide.elements[0].get("scene",{})):return {"ok":false,"issues":[{"code":"story_unavailable","source_index":0,"message":"Visual progression could not be sampled."}],"beats":[]}
	var beats: Array=slide.get("beats",[])
	var segments: Array=receipt.get("pacing",{}).get("segments",[])
	var cues: Array=receipt.get("pacing",{}).get("aligned_action_cues",[])
	var demonstrated_envelope: Dictionary={}
	var scheduled: Array=receipt.get("pacing",{}).get("scheduled_steps",[])
	var previous_visible: Array=[]
	var stagnation:=0.;var max_stagnation:=0.
	var issues: Array=[];var seen: Dictionary={};var rows: Array=[]
	for i in beats.size():
		var beat: Dictionary=beats[i]
		var window: Array=beat.get("animation_windows",{}).get("visual",[0.,float(player.scene.duration)])
		var source_index: int=int(segments[i].source_index) if i<segments.size() else mini(i,source.beats.size()-1)
		var envelope: Dictionary={};var owners: Dictionary={};var changed: Dictionary={};var reveals: Dictionary={}
		var prior: Dictionary={};var old_ambient: Dictionary={}
		var foreground:=0;var background:=0;var moving_intervals:=0
		var idle_intervals:=0;var longest_idle:=0
		var first_visible: Array=[]
		for fraction in FRACTIONS:
			player.seek(lerpf(float(window[0]),float(window[1]),float(fraction)))
			var snapshot:=_snapshot(player)
			owners.merge(snapshot.owners,true)
			_extend(envelope,snapshot.states)
			if fraction==FRACTIONS[0]:first_visible=snapshot.states.keys()
			else:
				var moved:=false;var looping:=false
				for id in snapshot.states:
					if not prior.has(id):reveals[id]=true
					elif _different(prior[id],snapshot.states[id]):
						changed[id]=true;moved=true
				for id in snapshot.ambient:
					if old_ambient.has(id) and old_ambient[id]!=snapshot.ambient[id]:looping=true
				if moved:foreground+=1
				if looping:background+=1
				if moved or looping:
					moving_intervals+=1;idle_intervals=0
				else:
					idle_intervals+=1;longest_idle=maxi(longest_idle,idle_intervals)
			prior=snapshot.states;old_ambient=snapshot.ambient
		# Slow but substantial deformations must not disappear merely
		# because every neighboring sample is below the per-frame threshold.
		for id in envelope:
			var range_state: Dictionary=envelope[id]
			if _different(range_state.low,range_state.high):changed[id]=true
		if not changed.is_empty():foreground=maxi(1,foreground)
		var visible: Array=envelope.keys()
		var added: Array=visible.filter(func(id):return id not in previous_visible)
		var removed: Array=previous_visible.filter(func(id):return id not in visible)
		var advances:=_advanced(demonstrated_envelope,envelope)
		var actual_changes: Array=changed.keys()
		var affected: Array=actual_changes.duplicate()
		for id in reveals:
			if id not in affected:affected.append(id)
		for id in added:
			if id not in affected:affected.append(id)
		var demonstrated_steps: Array=[]
		for step in scheduled:
			if int(step.compiled_index)!=i or step.operation not in DISTINCT_STEPS:continue
			var evidence: Array=actual_changes if step.operation in TRANSFORM_OPS else affected
			if _target_changed(str(step.get("target","")),evidence,owners,receipt.get("identities",{})):demonstrated_steps.append(step.operation)
		# Meaningful new physical commands can return to previous geometry.
		# A different phase of an existing loop cannot grant this credit.
		var development: bool=not advances.is_empty() or not added.is_empty() or not removed.is_empty() or not demonstrated_steps.is_empty()
		var words:=str(beat.get("narration","")).split(" ",false).size()
		var seconds:=maxf(.5,float(words)/2.5)
		if development:stagnation=0.
		else:stagnation+=seconds
		max_stagnation=maxf(max_stagnation,stagnation)
		var narration: String=str(beat.get("narration","")).to_lower()
		var shape_claim: bool=RegEx.create_from_string(CHANGE_WORDS).search(narration)!=null
		var semantic_focus: Array=segments[i].get("semantic_focus",[]) if i<segments.size() else []
		var geometry_claim: bool=RegEx.create_from_string(GEOMETRY_WORDS).search(narration)!=null
		var focus_evidence: Array=actual_changes if geometry_claim else affected
		var focus_changes: bool=not focus_evidence.is_empty() if semantic_focus.is_empty() else semantic_focus.any(func(target):return _target_changed(str(target),focus_evidence,owners,receipt.get("identities",{})))
		# A literal operation can name a more precise subject than the
		# narration's broad focus, such as the other wire of a circuit.
		if geometry_claim and not focus_changes:
			focus_changes=cues.any(func(cue):return int(cue.compiled_index)==i and cue.operation in TRANSFORM_OPS and _target_changed(str(cue.get("target","")),actual_changes,owners,receipt.get("identities",{})))
		if shape_claim and not focus_changes:
			_issue(issues,seen,"undemonstrated_change",source_index,i,"Beat %d describes changing geometry but the visible physical subject does not change. Animate the actual named part or connected path, not its label."%(i+1))
		for cue in cues:
			if int(cue.compiled_index)!=i or cue.operation not in ADVANCE_OPS:continue
			var evidence: Array=actual_changes if cue.operation in TRANSFORM_OPS else affected
			if not _target_changed(str(cue.get("target","")),evidence,owners,receipt.get("identities",{})):
				_issue(issues,seen,"unrealized_spoken_action",source_index,i,"Beat %d promises '%s' but its target has no sampled physical change or reveal. Keep that exact spoken cue and change the visible target."%[i+1,str(cue.cue)])
		var motion_gap:=seconds*float(longest_idle)/float(FRACTIONS.size()-1)
		if beat.get("intent") in ["continuous","transform"] and motion_gap>4.5 and affected.is_empty():
			_issue(issues,seen,"idle_motion_window",source_index,i,"Beat %d leaves a narrated physical process visibly idle for %.1f seconds. Sustain or animate the relevant subject across this cue."%[i+1,motion_gap])
		if stagnation>MAX_STAGNANT_SECONDS:
			_issue(issues,seen,"stagnant_visual_story",source_index,i,"Beat %d continues the same visual state for about %.1f spoken seconds. Add a distinct demonstrated relationship, transformation, construction or comparison instead of more text or repeated motion."%[i+1,stagnation])
		rows.append({"beat":i+1,"source_index":source_index,"foreground_intervals":foreground,"recurring_intervals":background,"changed_objects":changed.keys(),"new_geometry":added,"removed_geometry":removed,"advanced_geometry":advances,"demonstrated_steps":demonstrated_steps,"moving_intervals":moving_intervals,"estimated_longest_idle_seconds":snappedf(motion_gap,.01),"stagnant_seconds":snappedf(stagnation,.01),"developed":development})
		_remember(demonstrated_envelope,envelope);previous_visible=visible
	return {"ok":issues.is_empty(),"issues":issues,"beats":rows,"max_stagnant_seconds":snappedf(max_stagnation,.01),"sample_count":beats.size()*FRACTIONS.size(),"policy":"Sampled visible geometry, foreground motion and state envelopes; text, camera-only movement and repeated tracer phase do not count as new concepts. Spoken seconds are estimates, not measured TTS."}
