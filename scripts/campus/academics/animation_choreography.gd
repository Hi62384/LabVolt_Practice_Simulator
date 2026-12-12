extends RefCounted
## Estimate the visible choreography using the actual bounded playback
## evaluator and the same beat/clock rules as the rendered review.
## This is evidence about staging and motion, not scientific proof.
const Slide=preload("res://scripts/campus/academics/educational_slide.gd")
const Player=preload("res://scripts/procedural_animation/playback.gd")
const Evidence=preload("res://scripts/campus/academics/presentation_evidence.gd")
const Layout=preload("res://scripts/procedural_animation/presentation_layout.gd")
const Graph=preload("res://scripts/procedural_animation/graph_geometry.gd")
const Motion=preload("res://scripts/procedural_animation/motion_math.gd")
const Spatial=preload("res://scripts/procedural_animation/spatial_document.gd")
const STATIC_INTENTS:=["introduce","name_parts","static_relationship","inspect","result"]
const DYNAMIC_INTENTS:=["process","continuous","transform"]
const FRACTIONS:=[0.,.11,.23,.37,.51,.66,.81,.93,1.]
# Coordinates are normalized to an 800x350 review frame. These thresholds
# distinguish a visible change from numeric noise; they are not physics units.
const VISIBLE_ALPHA:=.15
const CHANGE_PIXELS:=1.5

static func _graph_point(player: RefCounted,item: Dictionary,transform: Transform2D,value: Vector2) -> Vector2:
	if not value.is_finite():return Vector2.INF
	var box:=Rect2(player.property(item,"x_min"),player.property(item,"y_min"),player.property(item,"x_max")-player.property(item,"x_min"),player.property(item,"y_max")-player.property(item,"y_min"))
	var size:=Graph.plot_size(Vector2(player.property(item,"width"),player.property(item,"height")),item.has("legend"))
	box=Graph.effective_bounds(box,size,bool(item.get("equal_axes",item.has("x_function"))))
	if size.x<=0. or size.y<=0. or box.size.x<=0. or box.size.y<=0. or not box.grow(.00001).has_point(value):return Vector2.INF
	var point:=Graph.inset(item.has("legend"))+Vector2((value.x-box.position.x)/box.size.x,(box.end.y-value.y)/box.size.y)*size
	return transform*point

static func _object_state(player: RefCounted,item: Dictionary,mapping: Transform2D,allowed: Rect2) -> Dictionary:
	var kind:=str(item.type)
	if kind in ["camera","group"] or not player.visible_at_time(item):return {}
	var pose: Dictionary=player.object_pose(item)
	var alpha:=float(pose.alpha)
	if alpha<VISIBLE_ALPHA:return {}
	var transform: Transform2D=mapping*player.camera_transform()*(pose.transform as Transform2D)
	var bounds: Rect2=transform*(player.visual_bounds(item) as Rect2)
	if not allowed.intersects(bounds.grow(1.)):return {}
	var points:=PackedVector2Array([transform.origin,bounds.position,bounds.end])
	var state: Dictionary={"kind":kind,"alpha":alpha,"points":points,"rotation":transform.get_rotation()}
	var progress:=clampf(player.property(item,"progress",1.),0.,1.)
	if kind in ["text","equation","value","table"]:
		var label:=str(item.get("text",""))
		for symbol in player.compiled.names:label=label.replace("{"+str(symbol)+"}",player.formatted_value(float(player.inputs[player.compiled.names.find(symbol)]),2))
		if kind=="value":label+=" "+player.formatted_value(player.property(item,"value"),int(item.get("precision",2)))
		if kind=="table":label=JSON.stringify(item.get("cells",[]))
		state.label=label
	elif kind in ["line","arrow"]:
		var tip: Vector2=transform*(Vector2(player.property(item,"width"),player.property(item,"height"))*progress)
		if kind=="arrow" and tip.distance_to(transform.origin)<.5:return {}
		points.append(tip)
	elif kind=="graph":
		# Cursor motion and curve motion can occur while the graph's frame
		# is stationary. Sample the actual plot mapping, not object x/y.
		if item.has("marker"):points.append(_graph_point(player,item,transform,player.graph_cursor(item)))
		if item.has("function"):
			var low: float=player.property(item,"u_min" if item.has("x_function") else "x_min")
			var high: float=player.property(item,"u_max" if item.has("x_function") else "x_max")
			for fraction in [0.,.25,.5,.75,1.]:
				points.append(_graph_point(player,item,transform,player.sample_point(str(item.id),lerpf(low,high,float(fraction)*progress))))
	elif kind=="particles":
		# Preserve index alignment for moving charge/flow samples.
		var particles: Array=player.particle_samples(item)
		for particle: Dictionary in particles.slice(0,12):
			points.append(transform*(particle.position as Vector2) if particle.visible else Vector2.INF)
	elif kind in ["path","polygon"] and player.compiled.paths.has(item.id):
		var geometry: Dictionary=player.path_geometry(str(item.id))
		for fraction in [0.,.25,.5,.75,1.]:
			var location: Dictionary=Motion.path_sample(geometry,float(fraction)*player.path_reveal_progress(item))
			points.append(transform*(location.position as Vector2))
	elif kind=="spatial":
		# These are evaluated 3D channels, not an occlusion/pixel guarantee.
		var signature:=Spatial.state_signature(player.compiled.spatial_scenes[item.id],player.inputs,player.clock)
		state.spatial=signature.filter(func(row):return row[0]!="camera")
		state.spatial_camera=signature.filter(func(row):return row[0]=="camera")
	elif kind=="component":
		state.polarity=player.property(item,"polarity",0.)
	elif kind in ["arc","coil"]:
		state.progress=progress
		state.turns=player.property(item,"turns",1.)
	state.points=points
	# Remove presentation-camera motion before measuring physical action.
	# An overview pan is useful direction, but it does not make a stationary
	# mechanism turn or a fluid flow.
	var physical_pose: Transform2D=player.object_pose(item,false).transform
	var undo_presentation: Transform2D=mapping*physical_pose*transform.affine_inverse()
	var physical_points:=PackedVector2Array()
	for point in points:physical_points.append(undo_presentation*point if point.is_finite() else Vector2.INF)
	state.physical_points=physical_points
	state.physical_rotation=physical_pose.get_rotation()
	state.unit=str(item.get("parent",item.id))
	return state

static func _state(players: Dictionary,document: Dictionary) -> Dictionary:
	var result: Dictionary={}
	var frame:=Transform2D(0.,Vector2(.5,.5),0.,Vector2.ZERO)
	for element: Dictionary in document.get("elements",[]):
		if element.id not in document.get("visible_ids",[]):continue
		if element.kind!="animation":
			result[str(element.id)]={"kind":str(element.kind),"label":str(element.get("text","")),"alpha":1.,"points":PackedVector2Array(),"rotation":0.}
			continue
		if not players.has(element.id):continue
		var player: RefCounted=players[element.id]
		var region: Rect2=element.rect
		var mapping:=frame*Layout.transform(region,bool(element.get("presentation_mode",false)))
		for item: Dictionary in player.ordered:
			var state:=_object_state(player,item,mapping,frame*region)
			if not state.is_empty():result[str(element.id)+"."+str(item.id)]=state
	return result

static func _changed(before: Dictionary,after: Dictionary) -> bool:
	if absf(float(before.alpha)-float(after.alpha))>=.08:return true
	if absf(wrapf(float(before.rotation)-float(after.rotation),-PI,PI))>=.035:return true
	var a: PackedVector2Array=before.points
	var b: PackedVector2Array=after.points
	if a.size()!=b.size():return true
	for index in a.size():
		if a[index].is_finite()!=b[index].is_finite():return true
		if a[index].is_finite() and a[index].distance_to(b[index])>=CHANGE_PIXELS:return true
	if before.has("spatial") and after.has("spatial") and before.spatial!=after.spatial:return true
	for field in ["polarity","progress","turns"]:
		if before.has(field) and after.has(field) and absf(float(before[field])-float(after[field]))>=.04:return true
	return str(before.get("label",""))!=str(after.get("label",""))

static func _is_label(state: Dictionary) -> bool:
	return str(state.get("kind","")) in ["text","equation","value","table"]

static func _physical_change(before: Dictionary,after: Dictionary) -> bool:
	var a: PackedVector2Array=before.get("physical_points",before.points)
	var b: PackedVector2Array=after.get("physical_points",after.points)
	if a.size()!=b.size():return true
	for index in a.size():
		if a[index].is_finite()!=b[index].is_finite():return true
		if a[index].is_finite() and a[index].distance_to(b[index])>=CHANGE_PIXELS:return true
	if absf(wrapf(float(before.get("physical_rotation",0.))-float(after.get("physical_rotation",0.)),-PI,PI))>=.035:return true
	if before.has("spatial") and after.has("spatial") and before.spatial!=after.spatial:return true
	for field in ["progress","turns"]:
		if before.has(field) and after.has(field) and absf(float(before[field])-float(after[field]))>=.04:return true
	return false

static func _difference(before: Dictionary,after: Dictionary) -> Dictionary:
	var moved: Array=[]
	var state_changes: Array=[]
	var changed: Array=[]
	var shown: Array=[]
	var hidden: Array=[]
	for id in after:
		if not before.has(id):shown.append(id);continue
		if not _changed(before[id],after[id]):continue
		changed.append(id)
		if not _is_label(after[id]) and _physical_change(before[id],after[id]):moved.append(id)
		if before[id].has("polarity") and after[id].has("polarity") and absf(float(before[id].polarity)-float(after[id].polarity))>=.04:state_changes.append(id)
	for id in before:
		if not after.has(id):hidden.append(id)
	return {"motion":moved,"state":state_changes,"change":changed,"shown":shown,"hidden":hidden}

static func _visibility_events(events: Dictionary,difference: Dictionary,at: float,beat_index: int,state: Dictionary) -> void:
	for field in ["shown","hidden"]:
		for id in difference[field]:
			var record: Dictionary=events.get_or_add(id,{"shown":0,"hidden":0})
			record[field]=int(record[field])+1
			if field=="shown" and not record.has("first_shown"):
				record.first_shown=at;record.first_beat=beat_index
				if _is_label(state.get(id,{})):record.first_label=str(state[id].get("label",""))
			elif field=="hidden" and record.has("first_shown") and not record.has("first_hidden"):record.first_hidden=at

static func _first_instructional_reveal(id: String,event: Dictionary,initial: Dictionary,until: float,beat_index: int,narration: String) -> bool:
	if initial.has(id) or int(event.get("first_beat",-1))!=beat_index or not event.has("first_label"):return false
	if float(event.get("first_hidden",until))-float(event.get("first_shown",until))<2.:return false
	# A label first introduced for a narrated concept remains a new teaching
	# event when it is legitimately revisited in a later recap. Short pulses,
	# initially visible captions and subsequent appearances receive no credit.
	var ignored: Array=["the","and","for","are","was","has","its","our","not","but","can","you","one","two","per","this","that","with","from","into","then","have","will","your","their","what","when","where","which","same","unit","units"]
	# Short technical words such as ohm, amp, ion and gas still identify a
	# narrated concept when typography uses a compact label like "R: ohm".
	for token: RegExMatch in RegEx.create_from_string("[a-z]{3,}").search_all(str(event.first_label).to_lower()):
		var word:=token.get_string()
		if word in ignored:continue
		if RegEx.create_from_string("\\b"+word+"(?:s|es)?\\b").search(narration.to_lower())!=null:return true
	return false

static func _add_unique(destination: Array,source: Array) -> void:
	for id in source:
		if id not in destination:destination.append(id)

static func _counts(state: Dictionary,focus: Array) -> Dictionary:
	var labels:=0
	var words:=0
	var unfocused:=0
	var units: Dictionary={}
	for id in state:
		units[str(state[id].get("unit",id))]=true
		if not _is_label(state[id]):continue
		# Terminal signs are a state of an existing physical symbol, not
		# independent explanatory annotations competing for the label budget.
		if str(state[id].get("label","")).strip_edges() in ["+","-","−"]:continue
		labels+=1
		words+=str(state[id].get("label","")).split(" ",false).size()
		var relevant:=focus.any(func(target):return str(id)==str(target) or str(id).begins_with(str(target)+"."))
		if not relevant:unfocused+=1
	return {"objects":state.size(),"semantic_units":units.size(),"labels":labels,"words":words,"unfocused_labels":unfocused}

static func probe(spec: Dictionary,options: Dictionary={}) -> Dictionary:
	var source:=Slide.normalize_generated(spec)
	source.prepared_direct=true
	var document:=Slide.compile(source,0)
	if not document.get("ok",false):return {"status":"unavailable","reason":"Presentation could not be compiled for timeline sampling.","beats":[],"errors":[],"findings":[]}
	var players: Dictionary={}
	for element: Dictionary in document.elements:
		if element.kind!="animation":continue
		var player:=Player.new()
		if player.load_scene(element.scene):player.playing=false;players[element.id]=player
	if players.is_empty():return {"status":"no_animation","beats":[],"errors":[],"findings":[]}
	var rows: Array=[]
	var errors: Array[String]=[]
	var findings: Array=[]
	var prior_end: Dictionary={}
	var elapsed:=0.
	var total:=0.
	var moving: Array=[]
	var staged: Array=[]
	var visibility_events: Dictionary={}
	var initially_visible: Dictionary={}
	var dense_seconds:=0.
	var idle_run:=0.
	var longest_idle:=0.
	var idle_beats: Array=[]
	var has_explicit_process:=false
	var repetitive_flow_seconds:=0.
	var repetitive_flow_beats: Array=[]
	var longest_repetitive_flow:=0.
	var stagnant_flow_beats: Array=[]
	for index in document.beats.size():
		var beat: Dictionary=document.beats[index]
		var current:=Slide.apply_beat(document,index)
		for action: Dictionary in beat.get("animation_commands",[]):
			if players.has(action.get("target","")):players[action.target].command(action.command)
		var starts: Dictionary={}
		for id in players:starts[id]={"clock":players[id].clock,"playing":players[id].playing,"speed":players[id].speed}
		var windows: Dictionary=beat.get("animation_windows",{})
		var seconds:=Evidence.beat_duration(beat,index,options)
		var speech_seconds:=maxf(.05,seconds-float(beat.get("inspection_ms",0))*.001)
		var intent:=str(beat.get("intent",""))
		var dynamic: bool=intent in DYNAMIC_INTENTS
		has_explicit_process=has_explicit_process or dynamic
		var motion_ids: Array=[]
		var state_ids: Array=[]
		var change_ids: Array=[]
		var shown: Array=[]
		var hidden: Array=[]
		var first_state: Dictionary={}
		var previous: Dictionary={}
		var counts: Dictionary={}
		var active:=0.
		var last_action:=0.
		var last_physical_action:=0.
		var physical_active:=0.
		var prior_fraction:=0.
		var start_counts: Dictionary={}
		var explanatory_changes: Array=[]
		var boundary_changes: Array=[]
		for fraction in FRACTIONS:
			for id in players:
				var player: RefCounted=players[id]
				var scene_time:=float(starts[id].clock)
				if windows.has(id) and windows[id] is Array and windows[id].size()==2:
					scene_time=lerpf(float(windows[id][0]),float(windows[id][1]),float(fraction))
					# A following cue's reveal belongs to that cue, not to the
					# otherwise static sentence that just ended. Keep its final
					# sample inside the current interval; boundary evidence is
					# collected separately when the next beat starts.
					if fraction==1. and index+1<document.beats.size():scene_time=maxf(float(windows[id][0]),scene_time-.01)
				elif starts[id].playing:scene_time+=speech_seconds*float(fraction)*float(starts[id].speed)
				player.seek(scene_time,elapsed+speech_seconds*float(fraction))
			var state:=_state(players,current)
			var snapshot:=_counts(state,beat.get("focus_ids",[]))
			for key in snapshot:counts[key]=maxi(int(counts.get(key,0)),int(snapshot[key]))
			if float(fraction)==0.:
				first_state=state;start_counts=snapshot
				if index==0:initially_visible=state
				if index>0:
					var boundary:=_difference(prior_end,state)
					_visibility_events(visibility_events,boundary,elapsed,index,state)
					_add_unique(shown,boundary.shown);_add_unique(hidden,boundary.hidden)
					# Numeric measurements, captions and actual source polarity
					# communicate a new state. A running carrier field alone does not.
					for id in boundary.change:
						if (_is_label(state.get(id,{})) and str(prior_end.get(id,{}).get("label",""))!=str(state.get(id,{}).get("label",""))) or id in boundary.state:boundary_changes.append(id)
				previous=state
				continue
			var diff:=_difference(previous,state)
			_visibility_events(visibility_events,diff,elapsed+speech_seconds*float(fraction),index,state)
			_add_unique(motion_ids,diff.motion);_add_unique(change_ids,diff.change)
			_add_unique(state_ids,diff.state)
			_add_unique(shown,diff.shown);_add_unique(hidden,diff.hidden)
			for id in diff.change:
				if (_is_label(state.get(id,{})) and str(previous.get(id,{}).get("label",""))!=str(state.get(id,{}).get("label",""))) or id in diff.state:_add_unique(explanatory_changes,[id])
			if not diff.change.is_empty() or not diff.shown.is_empty() or not diff.hidden.is_empty():
				active+=float(fraction)-prior_fraction
				last_action=float(fraction)
			if not diff.motion.is_empty() or not diff.state.is_empty():
				physical_active+=float(fraction)-prior_fraction
				last_physical_action=float(fraction)
			previous=state;prior_fraction=float(fraction)
		# Include gradual motion spanning an entire beat, even if every
		# individual sampling interval was just below the pixel threshold.
		var overall:=_difference(first_state,previous)
		_add_unique(motion_ids,overall.motion);_add_unique(change_ids,overall.change)
		_add_unique(state_ids,overall.state)
		prior_end=previous
		_add_unique(moving,motion_ids)
		var meaningful:=not motion_ids.is_empty() or not shown.is_empty() or not hidden.is_empty() or not change_ids.is_empty()
		var static_tail:=seconds*(1.-(last_physical_action if dynamic else last_action))
		var row: Dictionary={"beat":str(beat.id),"intent":intent,"seconds":snappedf(seconds,.1),"visible_at_start":start_counts.get("objects",0),"max_visible_objects":counts.get("objects",0),"max_semantic_units":counts.get("semantic_units",0),"max_visible_labels":counts.get("labels",0),"max_visible_words":counts.get("words",0),"max_unfocused_labels":counts.get("unfocused_labels",0),"moving_geometry_count":motion_ids.size(),"moving_geometry":motion_ids.slice(0,8),"changed_content_count":change_ids.size(),"revealed":shown,"retired":hidden,"staging_changes":0,"active_sample_fraction":snappedf(active,.01),"unchanged_tail_seconds":snappedf(static_tail,.1)}
		rows.append(row)
		row.state_transformations=state_ids
		row.physical_action_sample_fraction=snappedf(physical_active,.01)
		row.explanatory_content_changes=explanatory_changes.size()+boundary_changes.size()
		row.narration_word_count=str(beat.get("narration","")).split(" ",false).size()
		var carriers_only:=not motion_ids.is_empty() and motion_ids.all(func(id):return previous.get(id,first_state.get(id,{})).get("kind","")=="particles")
		row.carrier_motion_only=carriers_only
		total+=seconds;elapsed+=speech_seconds
		if int(counts.get("labels",0))>=7 and int(counts.get("words",0))>=16 and int(counts.get("objects",0))>=16 and int(counts.get("unfocused_labels",0))>=4:dense_seconds+=seconds
		if not meaningful:
			idle_run+=seconds;longest_idle=maxf(longest_idle,idle_run);idle_beats.append(str(beat.id))
		else:idle_run=0.
		if dynamic and seconds>=3. and motion_ids.is_empty() and state_ids.is_empty():
			errors.append("Visual progression: beat "+str(beat.id)+" is marked "+intent+" but no physical action or meaningful state transformation occurs during its narration. Labels, blinking and camera movement alone do not demonstrate a process. Add or retime the actual action, or identify a genuine static explanation with the appropriate intent.")
		elif dynamic and seconds>=10. and not motion_ids.is_empty() and active>0. and static_tail>=6. and static_tail/seconds>=.65:
			errors.append("Visual progression: beat "+str(beat.id)+" finishes its visible change after roughly "+str(snappedf(seconds-static_tail,.1))+" seconds, then holds the same image through "+str(snappedf(static_tail,.1))+" seconds of a process explanation. Align the authored animation window with the spoken action.")
		if seconds>=10. and int(row.narration_word_count)>18:
			findings.append({"code":"overlong_visual_clause","severity":"warning","actual":{"beat":str(beat.id),"seconds":snappedf(seconds,.1),"words":row.narration_word_count},"reason":"A long spoken cue needs successive visual ideas aligned with its narration; a single moving element is insufficient."})
	var cyclic: Array=[]
	for id in visibility_events:
		var event: Dictionary=visibility_events[id]
		if int(event.shown)>1 or int(event.hidden)>1:cyclic.append(id)
	for row_index in rows.size():
		var row: Dictionary=rows[row_index]
		var first_instructional: Array=row.revealed.filter(func(id):return id in cyclic and _first_instructional_reveal(str(id),visibility_events[id],initially_visible,elapsed,row_index,str(document.beats[row_index].get("narration",""))))
		row.cyclic_visibility=row.revealed.filter(func(id):return id in cyclic)
		row.first_instructional_reveals=first_instructional
		row.revealed=row.revealed.filter(func(id):return id not in cyclic or id in first_instructional)
		row.retired=row.retired.filter(func(id):return id not in cyclic)
		row.staging_changes=row.revealed.size()+row.retired.size()
		# Count distinct instructional states after recurring blinking has
		# been removed, preserving a caption's genuine first teaching exposure.
		if row.carrier_motion_only and row.state_transformations.is_empty() and row.explanatory_content_changes==0 and row.staging_changes==0:
			repetitive_flow_seconds+=float(row.seconds);repetitive_flow_beats.append(str(row.beat))
			if repetitive_flow_seconds>longest_repetitive_flow:
				longest_repetitive_flow=repetitive_flow_seconds;stagnant_flow_beats=repetitive_flow_beats.duplicate()
		else:repetitive_flow_seconds=0.;repetitive_flow_beats.clear()
		_add_unique(staged,row.revealed);_add_unique(staged,row.retired)
		row.revealed=row.revealed.slice(0,12);row.retired=row.retired.slice(0,12)
	if longest_idle>=8. and longest_idle>=total*.25 and not moving.is_empty():
		findings.append({"code":"long_unchanged_explanation","severity":"warning","actual":{"longest_unchanged_seconds":snappedf(longest_idle,.1),"estimated_total_seconds":snappedf(total,.1),"beats":idle_beats.slice(0,8)},"reason":"The presentation contains a long stretch with unchanged visible content after or around movement. Check that each beat teaches a real new visual relationship. A justified focused static comparison is fine; repeated narration over a finished illustration is not."})
	if longest_repetitive_flow>=14.:
		var reason:="A carrier field repeats through "+str(snappedf(longest_repetitive_flow,.1))+" seconds while the explained content, measured state and visible context stay unchanged. Stage the narrated concepts, show a real measurement or change the demonstrated relationship; a moving particle field alone cannot satisfy visual progression."
		findings.append({"code":"repetitive_carriers_without_progression","severity":"error","actual":{"seconds":snappedf(longest_repetitive_flow,.1),"beats":stagnant_flow_beats},"reason":reason})
		errors.append("Visual progression: "+reason)
	if rows.size()>=3 and total>=15. and dense_seconds>=total*.65 and staged.size()<=2:
		var reason:="Most of the explanation keeps many visible labels and objects on screen without staging. Reveal only relevant details, retire obsolete labels, and isolate the current relationship. Merely highlighting a different object or moving a single decorative shape is not progressive explanation."
		findings.append({"code":"crowded_unchanging_composition","severity":"warning","actual":{"dense_seconds":snappedf(dense_seconds,.1),"total_seconds":snappedf(total,.1),"distinct_visibility_changes":staged.size(),"moving_geometry_count":moving.size()},"reason":reason})
		# Apply the hard gate only to explicitly authored process stories
		# with the combined density + stagnant staging symptoms, not to
		# a static circuit diagram merely because it has many labels.
		if has_explicit_process and moving.size()<=2:errors.append("Visual progression: "+reason)
	return {"status":"sampled","timing_source":str(options.get("timing_source","representative_estimate")),"beats":rows,"errors":errors,"findings":findings,"cyclic_visibility":cyclic,"semantic_staging_objects":staged,"sample_count":document.beats.size()*FRACTIONS.size(),"estimated_seconds":snappedf(total,.1),"limitations":"Sampled physical geometry excludes camera-only motion; repeated visibility cycles are not semantic stages. Timing is measured only when supplied with prepared speech evidence. Does not establish pixel occlusion or arbitrary physical truth."}
