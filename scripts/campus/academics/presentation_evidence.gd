extends RefCounted
## Bounded, deterministic evidence from the production evaluators. Samples
## describe what was checked; they are not a proof of arbitrary mathematics.
const Layout=preload("res://scripts/procedural_animation/presentation_layout.gd")
const Graph=preload("res://scripts/procedural_animation/graph_geometry.gd")
const MotionMath=preload("res://scripts/procedural_animation/motion_math.gd")
const Playback=preload("res://scripts/procedural_animation/playback.gd")
const FRAME_LIMIT:=96
const MOTION_LIMIT:=360

static func beat_duration(beat: Dictionary,index: int,options: Dictionary) -> float:
	var durations: Array=options.get("beat_durations",[])
	if index<durations.size() and (durations[index] is float or durations[index] is int) and is_finite(float(durations[index])) and float(durations[index])>0.:return clampf(float(durations[index]),.05,600.)
	return clampf(float(str(beat.get("narration","")).length())*.065,1.,120.)+float(beat.get("inspection_ms",0))*.001

static func _add(candidates: Dictionary,beat_index: int,fraction: float,priority: int,reason: String,neutral_offset: float=-1.) -> void:
	var bounded:=clampf(fraction,0.,1.)
	var key:=str(beat_index)+":"+str(roundi(bounded*100000.))+":"+str(roundi(neutral_offset*100000.))
	if not candidates.has(key):candidates[key]={"beat_index":beat_index,"fraction":bounded,"priority":priority,"reasons":[]}
	if neutral_offset>=0.:candidates[key].neutral_offset=neutral_offset
	candidates[key].priority=maxi(int(candidates[key].priority),priority)
	if reason not in candidates[key].reasons:candidates[key].reasons.append(reason)

static func _parts(index: int,options: Dictionary) -> Array:
	var result: Array=[]
	var durations: Array=options.get("part_durations",[])
	var beats: Array=options.get("part_beats",[])
	var pauses: Array=options.get("part_pauses_ms",[])
	var cursor:=0.
	var spoken:=0.
	for part in mini(durations.size(),beats.size()):
		if int(beats[part])!=index:continue
		var duration:=clampf(float(durations[part]),.05,600.)
		var hold:=clampf(float(pauses[part])*.001,0.,3.5) if part<pauses.size() else 0.
		result.append({"part":part,"start":cursor,"duration":duration,"hold":hold,"spoken_start":spoken})
		cursor+=duration+hold;spoken+=duration
	return result

static func fraction_at_offset(slot: Dictionary,offset: float) -> float:
	var parts: Array=slot.get("parts",[])
	if parts.is_empty():return clampf(offset/maxf(.001,float(slot.duration)),0.,1.)
	for part: Dictionary in parts:
		if offset<=float(part.start)+float(part.duration)+float(part.hold):return clampf((float(part.spoken_start)+clampf(offset-float(part.start),0.,float(part.duration)))/maxf(.001,float(slot.spoken_duration)),0.,1.)
	return 1.

static func offset_for_fraction(slot: Dictionary,fraction: float) -> float:
	var parts: Array=slot.get("parts",[])
	if parts.is_empty():return float(slot.duration)*fraction
	if fraction>=1.:return float(slot.duration)
	var spoken:=float(slot.spoken_duration)*fraction
	for part: Dictionary in parts:
		if spoken<=float(part.spoken_start)+float(part.duration):return float(part.start)+spoken-float(part.spoken_start)
	return float(slot.duration)

## Include visibility/keyframe boundaries and adjacent chronological states,
## not just evenly spaced narration frames. Selection remains reproducible.
static func sample_plan(document: Dictionary,options: Dictionary={}) -> Dictionary:
	var candidates: Dictionary={}
	var beats: Array=document.get("beats",[])
	var scenes: Dictionary={}
	for element: Dictionary in document.get("elements",[]):
		if element.get("kind")=="animation":scenes[element.id]=element.get("scene",{})
	var timeline: Array=[]
	var neutral:=float(options.get("presentation_start",0.))
	var demonstration:=0.
	var rate:=clampf(float(options.get("playback_rate",1.)),.1,4.)
	for index in beats.size():
		var beat: Dictionary=beats[index]
		var duration:=beat_duration(beat,index,options)
		var parts:=_parts(index,options)
		var spoken_duration:=duration
		if not parts.is_empty():
			duration=float(parts[-1].start)+float(parts[-1].duration)+float(parts[-1].hold)
			spoken_duration=float(parts[-1].spoken_start)+float(parts[-1].duration)
		timeline.append({"beat_index":index,"beat":str(beat.get("id",index)),"start":neutral,"duration":duration,"spoken_duration":spoken_duration,"demonstration_start":demonstration,"parts":parts,"presentation_seconds":neutral/rate,"presentation_duration":duration/rate,"narration":str(beat.get("narration","")),"transition":str(beat.get("transition","")),"timing_source":str(options.get("timing_source","representative_estimate"))})
		_add(candidates,index,0.,100 if index==0 else 55,"beat_start")
		_add(candidates,index,1.,100 if index==beats.size()-1 else 60,"beat_end")
		_add(candidates,index,.5,35,"midpoint")
		_add(candidates,index,.25,20,"motion_sequence")
		_add(candidates,index,.75,20,"motion_sequence")
		if beat.has("transition"):_add(candidates,index,0.,95,"transition_"+str(beat.transition))
		for part: Dictionary in parts:
			if float(part.hold)<=0.:continue
			var fraction:=(float(part.spoken_start)+float(part.duration))/maxf(.001,spoken_duration)
			_add(candidates,index,fraction,95,"inspection_hold_start",float(part.start)+float(part.duration))
			_add(candidates,index,fraction,95,"inspection_hold_end",float(part.start)+float(part.duration)+float(part.hold))
		var windows: Dictionary=beat.get("animation_windows",{})
		for id in windows:
			if not scenes.has(id) or not windows[id] is Array or windows[id].size()!=2:continue
			var start:=float(windows[id][0]);var end:=float(windows[id][1]);var span:=end-start
			if span<=.00001:continue
			for object: Dictionary in scenes[id].get("objects",[]):
				var events: Array=[]
				for key in ["start","end"]:
					if object.has(key):events.append({"time":float(object[key]),"reason":"visibility_"+str(object.id)})
				for key in object.get("tracks",{}):
					for point: Array in object.tracks[key]:events.append({"time":float(point[0]),"reason":"keyframe_"+str(object.id)+"_"+str(key)})
				for event: Dictionary in events:
					var fraction:=(float(event.time)-start)/span
					if fraction<0. or fraction>1.:continue
					_add(candidates,index,fraction,80,str(event.reason))
					# A short neighboring interval shows whether an event is a
					# smooth change, a reveal, a contact, or an intentional reset.
					var margin:=minf(.08,.25/maxf(duration,.01))
					_add(candidates,index,fraction-margin,45,"before_"+str(event.reason))
					_add(candidates,index,fraction+margin,45,"after_"+str(event.reason))
		neutral+=duration
		demonstration+=spoken_duration
	var event_probe:=_numerical_events(scenes,beats,timeline,candidates,options)
	var ranked: Array=candidates.values()
	for frame: Dictionary in ranked:
		var slot: Dictionary=timeline[int(frame.beat_index)]
		frame.neutral_offset=float(frame.get("neutral_offset",offset_for_fraction(slot,float(frame.fraction))))
		frame.neutral_seconds=float(slot.start)+float(frame.neutral_offset)
		frame.presentation_seconds=float(frame.neutral_seconds)/rate
	ranked.sort_custom(func(a,b):return a.priority>b.priority if a.priority!=b.priority else a.beat_index<b.beat_index if a.beat_index!=b.beat_index else a.fraction<b.fraction)
	var maximum:=clampi(int(options.get("max_frames",8)),1,FRAME_LIMIT)
	# Reserve chronological coverage before competing events consume the
	# budget. A long introductory reveal must not hide every later concept.
	var selected: Array=[]
	var coverage: Dictionary={}
	if not ranked.is_empty():
		for target in [{"beat":0,"fraction":0.},{"beat":beats.size()-1,"fraction":1.}]:
			if selected.size()>=maximum:break
			var choices:=ranked.filter(func(frame):return int(frame.beat_index)==int(target.beat) and is_equal_approx(float(frame.fraction),float(target.fraction)))
			if not choices.is_empty() and choices[0] not in selected:selected.append(choices[0]);coverage[target.beat]=1
	var available:=maximum-selected.size()
	var needed: Array=[]
	for index in beats.size():
		if not coverage.has(index):needed.append(index)
	for slot in mini(available,needed.size()):
		var index: int=needed[roundi(float(slot)*float(needed.size()-1)/maxi(1,mini(available,needed.size())-1))]
		var choices:=ranked.filter(func(frame):return int(frame.beat_index)==index and "midpoint" in frame.reasons)
		if not choices.is_empty():selected.append(choices[0]);coverage[index]=1
	while selected.size()<mini(maximum,ranked.size()):
		var best: Dictionary={};var score:=-INF
		for frame: Dictionary in ranked:
			if frame in selected:continue
			var value:=float(frame.priority)-35.*float(coverage.get(int(frame.beat_index),0))
			if value>score:score=value;best=frame
		if best.is_empty():break
		selected.append(best);coverage[best.beat_index]=int(coverage.get(best.beat_index,0))+1
	selected.sort_custom(func(a,b):return a.neutral_seconds<b.neutral_seconds if a.neutral_seconds!=b.neutral_seconds else a.beat_index<b.beat_index)
	var uncovered: Array=[]
	for index in beats.size():
		if not coverage.has(index):uncovered.append(str(beats[index].get("id",index)))
	var duration:=neutral-float(options.get("presentation_start",0.))
	return {"frames":selected,"timeline":timeline,"neutral_duration":duration,"presentation_duration":duration/rate,"demonstration_duration":demonstration,"candidate_count":ranked.size(),"selected_count":selected.size(),"omitted_frame_candidates":maxi(0,ranked.size()-selected.size()),"uncovered_beats":uncovered,"event_probe":event_probe,"timing_source":str(options.get("timing_source","representative_estimate")),"playback_rate":rate}

## Probe the real bounded evaluators for events that are invisible to a list
## of authored keyframes. This offline pass never runs the live presentation.
## Sign changes are interpolated estimates, not exact mathematical roots.
static func _numerical_events(scenes: Dictionary,beats: Array,timeline: Array,candidates: Dictionary,options: Dictionary) -> Dictionary:
	if not options.get("inspect_numerical_events",true):return {"sample_count":0,"status":"disabled"}
	var players: Dictionary={}
	for id in scenes:
		var player:=Playback.new()
		if player.load_scene(scenes[id]):player.playing=false;players[id]=player
	var sample_count:=0
	var events:=0
	for index in beats.size():
		var beat: Dictionary=beats[index]
		for action: Dictionary in beat.get("animation_commands",[]):
			if players.has(action.get("target","")):players[action.target].command(action.command)
		var slot: Dictionary=timeline[index]
		var starts: Dictionary={}
		for id in players:starts[id]={"clock":players[id].clock,"playing":players[id].playing,"speed":players[id].speed}
		var count:=clampi(ceili(float(slot.presentation_duration)*4.)+1,3,maxi(3,mini(65,int(MOTION_LIMIT/maxi(1,beats.size())))))
		var previous: Dictionary={};var before_previous: Dictionary={}
		for step in count:
			var offset:=float(slot.duration)*float(step)/float(count-1)
			var fraction:=fraction_at_offset(slot,offset)
			var active_elapsed:=float(slot.spoken_duration)*fraction
			var current: Dictionary={}
			for id in players:
				var player: RefCounted=players[id]
				var window: Array=beat.get("animation_windows",{}).get(id,[])
				var time:=lerpf(float(window[0]),float(window[1]),fraction) if window.size()==2 else float(starts[id].clock)+(active_elapsed*float(starts[id].speed) if starts[id].playing else 0.)
				player.seek(time,float(slot.demonstration_start)+active_elapsed)
				for item: Dictionary in player.ordered:
					if item.type in ["group","camera"] or not player.visible_at_time(item):continue
					var pose: Dictionary=player.object_pose(item)
					if float(pose.alpha)<.15:continue
					var key:=str(id)+"."+str(item.id)
					var state: Dictionary={"position":(pose.transform as Transform2D).origin,"fraction":fraction,"offset":offset}
					if item.type=="value":state.scalar=player.property(item,"value")
					elif item.type=="component" and (item.has("polarity") or item.get("bindings",{}).has("polarity") or item.get("tracks",{}).has("polarity")):state.scalar=player.property(item,"polarity")
					elif item.type=="arrow":state.vector=Vector2(player.property(item,"width"),player.property(item,"height"))*player.property(item,"progress")
					current[key]=state
					var old: Dictionary=previous.get(key,{})
					if old.is_empty():continue
					if state.has("scalar") and old.has("scalar") and is_finite(float(state.scalar)) and is_finite(float(old.scalar)) and float(state.scalar)*float(old.scalar)<0.:
						var weight:=absf(float(old.scalar))/(absf(float(old.scalar))+absf(float(state.scalar)))
						_add(candidates,index,lerpf(float(old.fraction),fraction,weight),90,"sampled_zero_crossing_"+key,lerpf(float(old.offset),offset,weight));events+=1
					elif state.has("vector") and old.has("vector") and (state.vector as Vector2).dot(old.vector)<-.001:
						var weight:=(old.vector as Vector2).length()/maxf(.001,(old.vector as Vector2).length()+(state.vector as Vector2).length())
						_add(candidates,index,lerpf(float(old.fraction),fraction,weight),90,"sampled_vector_reversal_"+key,lerpf(float(old.offset),offset,weight));events+=1
					var older: Dictionary=before_previous.get(key,{})
					if older.is_empty():continue
					var a: Vector2=old.position-older.position;var b: Vector2=state.position-old.position
					var scalar_extremum: bool=state.has("scalar") and old.has("scalar") and older.has("scalar") and (float(old.scalar)-float(older.scalar))*(float(state.scalar)-float(old.scalar))<-.000001
					if (a.length()>.1 and b.length()>.1 and a.dot(b)<0.) or scalar_extremum:
						_add(candidates,index,float(old.fraction),85,"sampled_extremum_"+key,float(old.offset));events+=1
			before_previous=previous;previous=current;sample_count+=1
	return {"sample_count":sample_count,"event_count":events,"limits":"Bounded samples with interpolated sign changes. Unsampled fast events and exact contact constraints remain unverified."}

static func samples_for_beat(index: int,plan: Dictionary,options: Dictionary) -> Array:
	var offsets: Array[float]=[]
	var slot: Dictionary=plan.timeline[index]
	var total_duration:=0.
	for beat: Dictionary in plan.timeline:total_duration+=float(beat.presentation_duration)
	var limit:=clampi(int(options.get("max_motion_samples",180)),2,MOTION_LIMIT)
	var share:=maxi(2,floori(float(limit)*float(slot.presentation_duration)/maxf(.01,total_duration)))
	var count:=mini(share,maxi(2,ceili(float(slot.presentation_duration)*4.)+1))
	for sample in count:offsets.append(float(slot.duration)*float(sample)/maxi(1,count-1))
	for frame: Dictionary in plan.frames:
		if int(frame.beat_index)==index and not offsets.any(func(value):return absf(value-float(frame.neutral_offset))<.000001):offsets.append(float(frame.neutral_offset))
	offsets.sort()
	var result: Array=[]
	for offset in offsets:result.append({"neutral_offset":offset,"fraction":fraction_at_offset(slot,offset)})
	return result

static func object_sample(player: RefCounted,item: Dictionary,mapping: Transform2D) -> Dictionary:
	var pose: Dictionary=player.object_pose(item)
	var transform: Transform2D=mapping*player.camera_transform()*(pose.transform as Transform2D)
	var bounds: Rect2=transform*(player.visual_bounds(item) as Rect2)
	var result: Dictionary={"type":str(item.type),"position_pixels":[transform.origin.x,transform.origin.y],"rotation_degrees":rad_to_deg(transform.get_rotation()),"alpha":float(pose.alpha),"visible":player.visible_at_time(item) and float(pose.alpha)>.001,"draw_layer":player.draw_layer(item),"bounds_pixels":[bounds.position.x,bounds.position.y,bounds.size.x,bounds.size.y]}
	if item.has("parent"):result.parent=item.parent
	if item.has("anchor"):result.anchor=item.anchor
	if item.has("follow"):result.follow=item.follow
	if item.type=="spatial":
		result.region_transform=[transform.x.x,transform.x.y,transform.y.x,transform.y.y,transform.origin.x,transform.origin.y]
		result.region_size=[player.property(item,"width"),player.property(item,"height")]
	if item.type=="value":
		result.value=player.property(item,"value");result.unit=str(item.get("unit",""));result.text=player.formatted_value(float(result.value),int(item.get("precision",2)))+(" "+result.unit if not result.unit.is_empty() else "")
	elif item.type in ["text","equation"]:
		result.text=str(item.get("text",""))
		for name in player.compiled.names:result.text=result.text.replace("{"+str(name)+"}",player.formatted_value(float(player.inputs[player.compiled.names.find(name)]),2))
	elif item.type in ["line","arrow"]:
		var tip: Vector2=transform*(Vector2(player.property(item,"width"),player.property(item,"height"))*player.property(item,"progress"))
		result.endpoint_pixels=[tip.x,tip.y]
		result.length_pixels=transform.origin.distance_to(tip)
		if item.type=="arrow":
			result.zero_vector=Vector2(player.property(item,"width"),player.property(item,"height")).length()*player.property(item,"progress")<.001
			if result.zero_vector:result.visible=false
	elif item.type=="graph":
		var cursor: float=player.property(item,"cursor")
		var value: Vector2=player.sample_point(item.id,cursor)
		result.cursor=cursor;result.graph_value=[value.x,value.y] if value.is_finite() else null
		result.scale=[player.property(item,"x_min"),player.property(item,"x_max"),player.property(item,"y_min"),player.property(item,"y_max")]
		var plot_size:=Graph.plot_size(Vector2(player.property(item,"width"),player.property(item,"height")),item.has("legend"))
		result.plot_dimensions_pixels=[plot_size.x*transform.x.length(),plot_size.y*transform.y.length()]
		result.axis_labels={"x":str(item.get("x_label","")),"y":str(item.get("y_label",""))}
	if item.type=="component" and (item.has("polarity") or item.get("bindings",{}).has("polarity") or item.get("tracks",{}).has("polarity")):
		result.polarity=player.property(item,"polarity")
		result.polarity_signs=["0","0"] if absf(float(result.polarity))<.0001 else ["+","−"] if float(result.polarity)>0. else ["−","+"]
	if item.type in ["text","equation","value"]:result.font_pixels=player.property(item,"font")*minf(transform.x.length(),transform.y.length())
	return result

static func _rectangle_polygon(rect: Rect2) -> PackedVector2Array:
	return PackedVector2Array([rect.position,Vector2(rect.end.x,rect.position.y),rect.end,Vector2(rect.position.x,rect.end.y)])

static func sample(players: Dictionary,document: Dictionary,beat: Dictionary,timestamp: float,frame_size: Vector2i) -> Dictionary:
	var objects: Dictionary={}
	var clocks: Dictionary={}
	var simulation_clocks: Dictionary={}
	var derived_values: Dictionary={}
	var numeric_errors: Dictionary={}
	var parameters: Dictionary={}
	var overlaps: Array=[]
	var clipped: Array=[]
	var labels: Array=[]
	var arrows: Array=[]
	var arrow_overlaps: Array=[]
	var frame_transform:=Transform2D(0.,Vector2(float(frame_size.x)/1600.,float(frame_size.y)/700.),0.,Vector2.ZERO)
	for element: Dictionary in document.get("elements",[]):
		if element.get("kind")!="animation" or not players.has(element.id):continue
		var player: RefCounted=players[element.id]
		clocks[element.id]=player.clock
		simulation_clocks[element.id]=player.simulation_time
		derived_values[element.id]=player.derived_values.duplicate()
		var values: Dictionary={}
		for name in player.scene.get("parameters",{}):
			var index: int=player.compiled.names.find(name)
			if index>=0:values[name]=player.inputs[index]
		parameters[element.id]=values
		if document.has("visible_ids") and element.id not in document.visible_ids:continue
		var region: Rect2=element.rect
		var mapping:=frame_transform*Layout.transform(region,bool(element.get("presentation_mode",false)))
		var allowed: Rect2=frame_transform*region
		for item: Dictionary in player.ordered:
			if item.type in ["group","camera"]:continue
			var id:=str(element.id)+"."+str(item.id)
			var value:=object_sample(player,item,mapping)
			objects[id]=value
			if not value.visible:continue
			var rect:=Rect2(float(value.bounds_pixels[0]),float(value.bounds_pixels[1]),float(value.bounds_pixels[2]),float(value.bounds_pixels[3]))
			if not allowed.grow(1.).encloses(rect):clipped.append(id)
			var transform: Transform2D=mapping*player.camera_transform()*player.object_pose(item).transform
			if item.type in ["text","equation","value"]:labels.append({"id":id,"rect":rect,"polygon":transform*_rectangle_polygon(player.visual_bounds(item))})
			elif item.type=="arrow":
				var endpoint:=Vector2(player.property(item,"width"),player.property(item,"height"))*clampf(player.property(item,"progress"),0.,1.)
				var geometry:=MotionMath.arrow_geometry(Vector2.ZERO,endpoint,clampf(player.property(item,"stroke"),.5,80. if player.scene.get("version",1)==2 else 20.))
				if not geometry.is_empty():
					var polygons: Array=[transform*geometry.head]
					if not geometry.shaft.is_empty():polygons.append(transform*geometry.shaft)
					arrows.append({"id":id,"rect":rect,"polygons":polygons})
		numeric_errors[element.id]=player.numeric_errors.values().duplicate(true)
	for i in labels.size():
		for j in range(i+1,labels.size()):
			var intersection: Rect2=labels[i].rect.intersection(labels[j].rect)
			if intersection.get_area()>4.:overlaps.append({"a":labels[i].id,"b":labels[j].id,"overlap_pixels":intersection.get_area()})
	for label: Dictionary in labels:
		for arrow: Dictionary in arrows:
			if not (label.rect as Rect2).intersects(arrow.rect):continue
			var area:=0.
			for polygon: PackedVector2Array in arrow.polygons:
				for intersection: PackedVector2Array in Geometry2D.intersect_polygons(label.polygon,polygon):
					var twice:=0.
					for index in intersection.size():twice+=intersection[index].cross(intersection[(index+1)%intersection.size()])
					area+=absf(twice)*.5
			if area>4.:arrow_overlaps.append({"arrow":arrow.id,"label":label.id,"overlap_pixels":area})
	return {"presentation_seconds":timestamp,"beat":str(beat.get("id","")),"transition":str(beat.get("transition","")),"scene_times":clocks,"simulation_times":simulation_clocks,"derived_values":derived_values,"numeric_errors":numeric_errors,"parameters":parameters,"objects":objects,"label_overlaps":overlaps,"arrow_label_overlaps":arrow_overlaps,"clipped_objects":clipped}

static func summarize(samples: Array) -> Dictionary:
	var metrics: Dictionary={}
	var spatial_metrics: Dictionary={}
	var previous_spatial: Dictionary={}
	var previous: Dictionary={}
	var directions: Dictionary={}
	var events: Array=[]
	for sample: Dictionary in samples:
		var reset: bool=not previous.is_empty() and sample.beat!=previous.beat and sample.get("transition","") in ["reset_replay","return_state","comparison","viewpoint","crossfade"]
		if reset:events.append({"presentation_seconds":sample.presentation_seconds,"beat":sample.beat,"kind":"intentional_transition_excluded_from_velocity"})
		if reset:previous_spatial.clear()
		var delta:=float(sample.presentation_seconds)-float(previous.get("presentation_seconds",sample.presentation_seconds))
		for id in sample.objects:
			var current: Dictionary=sample.objects[id]
			if not current.visible:continue
			if not metrics.has(id):metrics[id]={"samples":0,"distance_pixels":0.,"max_speed_pixels_per_second":0.,"min_sampled_speed_pixels_per_second":INF,"direction_changes":0,"max_rotation_degrees_per_second":0.,"stationary_sample_intervals":0}
			var metric: Dictionary=metrics[id];metric.samples+=1
			var old: Dictionary=previous.get("objects",{}).get(id,{})
			if reset or delta<=.000001 or old.is_empty() or not old.visible:directions.erase(id);continue
			var movement:=Vector2(float(current.position_pixels[0])-float(old.position_pixels[0]),float(current.position_pixels[1])-float(old.position_pixels[1]))
			var distance:=movement.length();var speed:=distance/delta
			metric.distance_pixels+=distance
			metric.max_speed_pixels_per_second=maxf(float(metric.max_speed_pixels_per_second),speed)
			metric.min_sampled_speed_pixels_per_second=minf(float(metric.min_sampled_speed_pixels_per_second),speed)
			metric.max_rotation_degrees_per_second=maxf(float(metric.max_rotation_degrees_per_second),absf(wrapf(float(current.rotation_degrees)-float(old.rotation_degrees),-180.,180.))/delta)
			if distance<.5:metric.stationary_sample_intervals+=1
			elif directions.has(id) and movement.dot(directions[id])<0.:metric.direction_changes+=1
			if distance>=.5:directions[id]=movement
			if speed>2500. and events.size()<64:events.append({"object":id,"presentation_seconds":sample.presentation_seconds,"kind":"large_sampled_displacement","speed_pixels_per_second":speed})
		for region in sample.get("spatial",{}):
			for node_id in sample.spatial[region].nodes:
				var node: Dictionary=sample.spatial[region].nodes[node_id]
				var id:=str(region)+"."+str(node_id)
				if not node.visible:previous_spatial.erase(id);continue
				if not spatial_metrics.has(id):spatial_metrics[id]={"samples":0,"distance_world_units":0.,"max_speed_world_units_per_second":0.,"distance_pixels":0.,"max_speed_pixels_per_second":0.,"max_rotation_degrees_per_second":0.}
				var metric: Dictionary=spatial_metrics[id];metric.samples+=1
				var old: Dictionary=previous_spatial.get(id,{})
				previous_spatial[id]={"time":sample.presentation_seconds,"node":node}
				var elapsed:=float(sample.presentation_seconds)-float(old.get("time",sample.presentation_seconds))
				if old.is_empty() or elapsed<=.000001:continue
				var old_node: Dictionary=old.node
				var distance:=Vector3(float(node.position[0])-float(old_node.position[0]),float(node.position[1])-float(old_node.position[1]),float(node.position[2])-float(old_node.position[2])).length()
				metric.distance_world_units+=distance;metric.max_speed_world_units_per_second=maxf(float(metric.max_speed_world_units_per_second),distance/elapsed)
				if node.has("position_pixels") and old_node.has("position_pixels"):
					var pixels:=Vector2(float(node.position_pixels[0])-float(old_node.position_pixels[0]),float(node.position_pixels[1])-float(old_node.position_pixels[1])).length()
					metric.distance_pixels+=pixels;metric.max_speed_pixels_per_second=maxf(float(metric.max_speed_pixels_per_second),pixels/elapsed)
				var rotation:=Quaternion.from_euler(Vector3(float(node.rotation_degrees[0]),float(node.rotation_degrees[1]),float(node.rotation_degrees[2]))*PI/180.)
				var old_rotation:=Quaternion.from_euler(Vector3(float(old_node.rotation_degrees[0]),float(old_node.rotation_degrees[1]),float(old_node.rotation_degrees[2]))*PI/180.)
				metric.max_rotation_degrees_per_second=maxf(float(metric.max_rotation_degrees_per_second),rad_to_deg(rotation.angle_to(old_rotation))/elapsed)
		previous=sample
	for metric: Dictionary in metrics.values():
		if not is_finite(float(metric.min_sampled_speed_pixels_per_second)):metric.min_sampled_speed_pixels_per_second=null
	return {"objects":metrics,"spatial_objects":spatial_metrics,"events":events,"sample_count":samples.size(),"units":"displayed pixels / actual presentation second; native 3D world distances use authored scene units","limits":"Finite sampled evidence, not proof. Native 3D motion uses selected rendered frames and does not establish surface visibility through occluders. Short rotations above the sampling Nyquist rate, symmetric surfaces, hidden motion and unsampled extrema may be missed. Zero crossings and inspection holds are allowed."}
