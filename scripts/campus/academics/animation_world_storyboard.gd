extends RefCounted
## Animation World only: separate renderability from educational admission.
## Drafts are still compiled by the production scene/beat compilers, never
## executed as model-authored code or promoted into a lecture.
const Slide=preload("res://scripts/campus/academics/educational_slide.gd")
const Player=preload("res://scripts/procedural_animation/playback.gd")
const Spatial=preload("res://scripts/procedural_animation/spatial_document.gd")
const Document=preload("res://scripts/procedural_animation/document.gd")
const MotionMath=preload("res://scripts/procedural_animation/motion_math.gd")
const Speech=preload("res://scripts/campus/academics/character_speech.gd")
const MathText=preload("res://scripts/campus/academics/speech_math.gd")
const MAX_LABELS:=5
const MAX_WORDS:=18

static func normalized(text: String) -> String:
	return RegEx.create_from_string("\\s+").sub(Speech.presentation_text(MathText.display(text))," ",true).strip_edges()

static func compile_draft(item: Dictionary,stage: Dictionary) -> Dictionary:
	var spec: Variant=item.get("slide")
	if not stage.has("animation_world_text") or not Slide.generated_input_error(spec).is_empty():return {}
	var source:=Slide.normalize_generated(spec)
	source.prepared_direct=true
	source.session_id=str(stage.get("presentation_session_id",""))
	# Malformed optional storyboard windows must not reach the runtime.
	# They can be omitted in a clearly unvalidated preview only.
	if not window_errors(source).is_empty():
		for beat: Dictionary in source.beats:beat.erase("animation_windows")
	var document:=Slide.compile(source,int(stage.get("index",0)))
	if not document.get("ok",false):return {}
	if normalized(str(document.get("narration","")))!=normalized(str(stage.animation_world_text)):return {}
	if not document.get("elements",[]).any(func(element):return element.get("kind","") in ["animation","diagram","equation"]):return {}
	var preview: Dictionary={"id":str(item.get("id","debug_preview")),"method":"brief_explanation","purpose":str(item.get("purpose","Debug preview")),"narration":str(document.narration),"slide":source,"prepared_slide":document,"slide_document":document,"preview_only":true,"completion_requirements":[]}
	document.origin="animation_world_unvalidated_preview"
	document.preview_only=true
	return preview

## Windows refer to authored scene seconds, NOT guessed speech seconds.
## Only forward bounded windows on scenes without autonomous pause cues are
## allowed. Ordinary continuous playback remains available for cyclic or
## stateful demonstrations.
static func window_errors(spec: Dictionary) -> Array[String]:
	var errors: Array[String]=[]
	var scenes: Dictionary={}
	for element in spec.get("elements",[]):
		if not element is Dictionary or not element.get("id") is String:return ["Malformed storyboard element."]
		if element.get("kind","")=="animation" and element.get("scene") is Dictionary:scenes[str(element.id)]=element.scene
	var last: Dictionary={}
	var visible: Array=[]
	var previous_stage:=-1
	for beat in spec.get("beats",[]):
		if not beat is Dictionary or not Slide._valid_stage(beat.get("stage",0)):return ["Malformed storyboard beat."]
		for field in ["hide_ids","reveal_ids","animation_commands"]:
			if not beat.get(field,[]) is Array:return ["Malformed storyboard beat "+field+"."]
		var stage:=int(beat.get("stage",0))
		if previous_stage!=stage:
			visible=visible.filter(func(id):return spec.elements.any(func(element):return element.id==id and element.get("persistent",false)))
		previous_stage=stage
		for target in beat.get("hide_ids",[]):visible.erase(target)
		for target in beat.get("reveal_ids",[]):
			if target not in visible:visible.append(target)
		var windows: Variant=beat.get("animation_windows",{})
		if not windows is Dictionary or windows.size()>4:
			errors.append("animation_windows must map at most four animation IDs to [start,end] seconds.")
			continue
		for id in windows:
			var value: Variant=windows[id]
			if not id is String or not scenes.has(id) or not value is Array or value.size()!=2:
				errors.append("Invalid storyboard window target "+str(id)+".");continue
			if id not in visible:errors.append("Storyboard window "+id+" refers to a hidden animation.")
			var scene: Dictionary=scenes[id]
			var duration: Variant=scene.get("duration")
			if not Document._number(duration,1.,180.) or not Document._number(value[0],0.,float(duration)) or not Document._number(value[1],0.,float(duration)) or float(value[1])<float(value[0]):
				errors.append("Window for "+id+" must be forward and within its scene duration.");continue
			if float(value[0])+0.001<float(last.get(id,0.)):errors.append("Window for "+id+" runs backward; use a new scene to repeat an earlier demonstration.")
			last[id]=float(value[1])
			if scene.get("cues",[]) is Array and scene.get("cues",[]).any(func(cue):return cue is Dictionary and cue.get("pause",false)):
				errors.append("Window "+id+" cannot override autonomous pause cues.")
			for action in beat.get("animation_commands",[]):
				if not action is Dictionary or not action.get("command") is Dictionary:
					errors.append("Malformed storyboard command.");continue
				if action.get("target","")==id and action.command.get("op","") not in ["play","pause","highlight"]:
					errors.append("Window "+id+" cannot be combined with scene edits, seeks, or parameter commands on the same beat.")
	return errors

static func _visible_labels(player: RefCounted) -> Dictionary:
	var count:=0
	var words:=0
	var boxes: Array=[]
	var arrows: Array=[]
	var overlaps: Array[String]=[]
	var arrow_overlaps: Array[String]=[]
	for object: Dictionary in player.scene.objects:
		if not player.visible_at_time(object) or float(player.object_pose(object).alpha)<.15:continue
		var kind:=str(object.type)
		if kind in ["text","equation","value"]:
			var value:=str(object.get("text","")).strip_edges()
			count+=1
			words+=maxi(1,value.split(" ",false).size())
			if kind in ["text","value"]:
				var transform: Transform2D=player.camera_transform()*player.object_pose(object).transform
				var local: Rect2=player.object_bounds(object)
				if not local.has_area() or player.property(object,"progress")<=.001:continue
				var box: Rect2=transform*local
				var polygon:=PackedVector2Array([local.position,Vector2(local.end.x,local.position.y),local.end,Vector2(local.position.x,local.end.y)])
				for other: Dictionary in boxes:
					if box.intersects(other.box) and box.intersection(other.box).get_area()>20.:
						overlaps.append(str(other.id)+" / "+str(object.id))
				boxes.append({"id":object.id,"box":box,"polygon":transform*polygon})
		elif kind=="arrow":
			var endpoint:=Vector2(player.property(object,"width"),player.property(object,"height"))*clampf(player.property(object,"progress"),0.,1.)
			var width:=clampf(player.property(object,"stroke"),.5,80. if player.scene.get("version",1)==2 else 20.)
			var geometry:=MotionMath.arrow_geometry(Vector2.ZERO,endpoint,width)
			if geometry.is_empty():continue
			var transform: Transform2D=player.camera_transform()*player.object_pose(object).transform
			var polygons: Array=[transform*geometry.head]
			if not geometry.shaft.is_empty():polygons.append(transform*geometry.shaft)
			arrows.append({"id":object.id,"box":transform*geometry.bounds,"polygons":polygons})
		elif kind=="graph":
			for field in ["x_label","y_label"]:
				var label:=str(object.get(field,"")).strip_edges()
				if not label.is_empty():count+=1;words+=label.split(" ",false).size()
	# Compare actual arrowhead and shaft polygons against oriented text bounds.
	# Bounding rectangles alone falsely reject diagonal arrows. Do not ban
	# intentional overlaps between non-text shapes (wires, markers, joints).
	for label: Dictionary in boxes:
		for arrow: Dictionary in arrows:
			if not (label.box as Rect2).intersects(arrow.box):continue
			var collision:=false
			for polygon: PackedVector2Array in arrow.polygons:
				for overlap in Geometry2D.intersect_polygons(label.polygon,polygon):
					var area:=0.
					for i in overlap.size():area+=overlap[i].cross(overlap[(i+1)%overlap.size()])
					if absf(area)*.5>20.:
						collision=true
						break
				if collision:break
			if collision:arrow_overlaps.append(str(arrow.id)+" / "+str(label.id))
	return {"count":count,"words":words,"overlaps":overlaps,"arrow_overlaps":arrow_overlaps}

## Sample the same evaluator the renderer uses. This is a bounded readability
## and choreography check, not a claim that code can verify arbitrary science.
static func audit(spec: Dictionary) -> Dictionary:
	var errors:=window_errors(spec)
	var samples: Array=[]
	var scenes: Dictionary={}
	for element: Dictionary in spec.get("elements",[]):
		if element.get("kind","")!="animation":continue
		var player:=Player.new()
		if not player.load_scene(element.get("scene",{})):continue
		scenes[str(element.id)]=player
		var max_labels:=0
		var max_words:=0
		var overlaps: Array[String]=[]
		var arrow_overlaps: Array[String]=[]
		var duration:=float(player.scene.duration)
		var timeline_samples:=Document.layout_sample_times(player.scene)
		for at in timeline_samples:
			player.seek(at)
			var counts:=_visible_labels(player)
			max_labels=maxi(max_labels,int(counts.count))
			max_words=maxi(max_words,int(counts.words))
			for overlap in counts.overlaps:
				if overlap not in overlaps:overlaps.append(overlap)
			for overlap in counts.arrow_overlaps:
				if overlap not in arrow_overlaps:arrow_overlaps.append(overlap)
		samples.append({"scene":str(element.id),"max_visible_labels":max_labels,"max_visible_words":max_words,"duration_seconds":duration,"sample_count":timeline_samples.size(),"sampled_label_overlaps":overlaps,"sampled_arrow_label_overlaps":arrow_overlaps})
		if not arrow_overlaps.is_empty():errors.append(str(element.id)+": arrow ink crosses label text in sampled frames: "+", ".join(arrow_overlaps)+". Reserve room for the full arrow motion or move the label.")
		if not overlaps.is_empty():errors.append(str(element.id)+": labels intersect in sampled animation frames: "+", ".join(overlaps)+". Use separate positions or nonoverlapping reveal times.")
		if max_labels>MAX_LABELS or max_words>MAX_WORDS:
			errors.append(str(element.id)+": too much text at once (sampled "+str(max_labels)+" labels, "+str(max_words)+" words). Reveal only the labels needed for the current idea; fade old labels or build the next visual separately.")
	var beats: Array=spec.get("beats",[])
	if beats.size()>=3:
		var first: Dictionary=beats[0]
		var repeated:=true
		for index in range(1,beats.size()):
			var beat: Dictionary=beats[index]
			if beat.get("focus_ids",[])!=first.get("focus_ids",[]) or not beat.get("reveal_ids",[]).is_empty() or not beat.get("hide_ids",[]).is_empty() or not beat.get("animation_commands",[]).is_empty() or beat.has("animation_windows"):
				repeated=false;break
		if repeated:
			errors.append("Every later narration beat repeats the same visual focus without a new reveal, action, or timed window. Build the explanation in distinct steps instead of showing a completed diagram throughout.")
	# Measure actual visible change within authored beat windows, including
	# transforms and opacity, not merely the presence of keyframe metadata.
	for beat: Dictionary in beats:
		var windows: Variant=beat.get("animation_windows",{})
		if not windows is Dictionary:continue
		for id in windows:
			var value: Variant=windows[id]
			if not scenes.has(id) or not value is Array or value.size()!=2 or not Document._number(value[0],0.,180.) or not Document._number(value[1],0.,180.) or float(value[1])-float(value[0])<.05:continue
			var player: RefCounted=scenes[id]
			var first_state: Dictionary={}
			var changed:=false
			for index in 5:
				player.seek(lerpf(float(value[0]),float(value[1]),float(index)/4.))
				for object: Dictionary in player.scene.objects:
					if object.type in ["camera","group","text","equation","value","table"]:continue
					var pose: Dictionary=player.object_pose(object)
					var visible: bool=player.visible_at_time(object) and float(pose.alpha)>=.15
					var state: Array=[visible]
					if visible:
						state.append_array([pose.transform,pose.alpha,player.object_bounds(object),player.property(object,"progress",1.),player.property(object,"turns",1.)])
						if object.type=="graph" and object.has("marker"):
							var cursor: Vector2=player.graph_cursor(object)
							state.append(cursor if cursor.is_finite() else "hidden_cursor")
						if object.type=="graph" and object.has("function"):
							var lo: float=player.property(object,"u_min" if object.has("x_function") else "x_min")
							var hi: float=player.property(object,"u_max" if object.has("x_function") else "x_max")
							for sample in [0.,.5,1.]:
								var point: Vector2=player.sample_point(str(object.id),lerpf(lo,hi,sample*clampf(player.property(object,"progress"),0.,1.)))
								state.append(point if point.is_finite() else "undefined_sample")
						if object.type=="particles":state.append(player.particle_samples(object))
						if object.type=="spatial":state.append(Spatial.state_signature(player.compiled.spatial_scenes[object.id],player.inputs,player.clock))
						if object.get("tracks",{}).has("points"):state.append(player.morph_points(str(object.id),str(object.get("easing","smooth"))))
					if index==0:first_state[object.id]=state
					elif state!=first_state.get(object.id,[]):changed=true
			if not changed:errors.append(str(beat.get("id","beat"))+": the timed window has no changing explanatory geometry. Use a real action, reveal, or a zero-length hold.")
	return {"ok":errors.is_empty(),"errors":errors,"samples":samples}

## Allocate a single beat window over its actual speech parts. Parts may
## become ready asynchronously. Text-length weights are used only to divide
## multi-part beats; each individual part uses its measured playback fraction.
static func part_fraction(parts: Array,owners: Array,index: int,fraction: float,durations: Array=[]) -> float:
	var beat:=int(owners[index])
	var previous:=0.
	var total:=0.
	var own:=0.
	for i in parts.size():
		if int(owners[i])!=beat:continue
		var weight:=maxf(.001,float(durations[i])) if durations.size()==parts.size() else float(maxi(1,str(parts[i]).length()))
		total+=weight
		if i<index:previous+=weight
		elif i==index:own=weight
	return clampf((previous+own*clampf(fraction,0.,1.))/maxf(total,.001),0.,1.)
