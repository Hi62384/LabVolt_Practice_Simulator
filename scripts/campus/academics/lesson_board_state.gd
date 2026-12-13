extends RefCounted
## Host-released, cumulative board state for ordinary offline lectures.
const MAX_HISTORY:=4
const MAX_TITLE:=54
const MAX_FORMULA:=100
const Primitives=preload("res://scripts/campus/academics/board_primitives.gd")
const Commands=preload("res://scripts/campus/academics/board_commands.gd")
const Layout=preload("res://scripts/campus/academics/board_layout.gd")
const PresentationLayout=preload("res://scripts/procedural_animation/presentation_layout.gd")
const Eraser=preload("res://scripts/campus/academics/board_eraser.gd")
const MAX_OBJECTS:=Commands.LIMIT
const SLOTS:=[Vector2(420,600),Vector2(1180,600),Vector2(420,425),Vector2(1180,425)]
const OBJECT_SIZE:=Vector2(700,150)
const TRACE_ORIGIN:=Vector2(800,565)
const SLIDE_TEMPLATES:=["concept_intro","diagram_explanation","comparison","formula_definitions","worked_example","graph_interpretation","practical_application","misconception"]

static func project_note(note: Dictionary,host_now: float) -> Dictionary:
	if note.is_empty() or not is_finite(host_now):return {}
	var result:=note.duplicate(true)
	# Modern documents render and track the marker from objects[].paths. Keep
	# legacy aliases on the host, but do not send those same paths twice.
	if int(result.get("object_version",0))==1:
		result.erase("trace");result.erase("extra_traces")
	result.clock_at=host_now;result.erase("_received_at")
	return result

static func receive_note(note: Dictionary,local_now: float) -> Dictionary:
	if note.is_empty() or not is_finite(local_now):return {}
	var result:=note.duplicate(true)
	if result.has("clock_at"):result._received_at=local_now
	return result

## Only the active presentation is replicated; temporary visual demonstrations
## never discard the educational slide or its independent annotation state.
static func visible_slide(activity: Dictionary,segment: int) -> Dictionary:
	var slide: Dictionary=activity.get("lecture_presentation_slide",{})
	if slide.is_empty() or int(slide.get("segment",-1))!=segment:return {}
	var id:=str(slide.get("id",""))
	if slide.get("automatic",false) and not id.is_empty() and activity.get("visual_replaces_slide_id","")==id:return {}
	# Prepared geometry is immutable. Replicate one document plus small playback
	# checkpoints instead of recursively copying its paths at each view refresh.
	var result:=slide.duplicate(false)
	# Physical ink and prepared text are one presentation checkpoint. Derive
	# replacement glyphs from the actual note, including its first published
	# stroke, instead of keeping a second flag that can outlive a failed write.
	result.handwritten_ids=handwritten_ids(activity.get("lecture_board_note",{}),result,Time.get_unix_time_from_system())
	# Reserve the target during the preview and the walk to the board, not
	# only once a physical stroke document has been published. The action
	# result or actual ink releases this reservation on failure or erasure.
	var reserved:=pending_write_target(activity,result)
	if not reserved.is_empty() and reserved not in result.handwritten_ids:result.handwritten_ids.append(reserved)
	var animations: Dictionary={}
	var paused: bool=(activity.has("question_visual_transaction") and activity.question_visual_transaction.get("mode","")!="presentation") or slide.has("paused_at") or bool(activity.get("presentation_suspended",false))
	for animation_id: String in activity.get("presentation_playbacks",{}):
		var model: RefCounted=activity.presentation_playbacks[animation_id]
		var checkpoint: Dictionary=model.snapshot(false)
		checkpoint.playing=model.playing and not paused and (not slide.get("prepared_direct",false) or activity.get("presentation_audio_running",false))
		animations[animation_id]=checkpoint
	if not animations.is_empty():result.animation_states=animations
	return result

const PREPARED_GEOMETRY_FIELDS:=["id","automatic","ok","presentation_version","prepared_direct","document_revision","title","heading","layout","elements","references","initial_visible_ids","_geometry_key"]
const PREPARED_STATE_FIELDS:=["segment","hidden","presentation_revision","beat_index","active_stage","highlight_id","highlight_ids","visible_ids","handwritten_ids","expanded_animation","duration","finish_at","paused_at","inspection_ms","audio_sync"]
const PREPARED_ELEMENT_FIELDS:=["id","kind","rect","text","font_size","line_height","math_operations","paths","color","width","persistent","stage","reveal_beat","presentation_mode"]

## Only renderer data crosses the classroom boundary. Authored prompts,
## alternate narration, validation and future beat instructions stay on host.
## Paths and measured text are immutable after compilation and can be shared.
static func prepared_slide_geometry(slide: Dictionary) -> Dictionary:
	var result: Dictionary={}
	for field in PREPARED_GEOMETRY_FIELDS:
		if field not in ["elements","references"] and slide.has(field):result[field]=slide[field]
	var elements: Array=[]
	for source: Dictionary in slide.get("elements",[]):
		var element: Dictionary={}
		for field in PREPARED_ELEMENT_FIELDS:
			if source.has(field):element[field]=source[field]
		# Live scenes belong to animation_states. Legacy prepared callers without
		# playback models can still display their compiled paused demonstration.
		if source.has("scene") and not slide.get("animation_states",{}).has(str(source.get("id",""))):element.scene=source.scene
		elements.append(element)
	result.elements=elements
	var references: Dictionary={}
	for id in slide.get("references",{}):
		var reference: Dictionary={}
		for field in ["element_id","rect","kind","object_id"]:
			if slide.references[id].has(field):reference[field]=slide.references[id][field]
		references[id]=reference
	result.references=references
	return result

## Cache by immutable container identity as well as explicit document revision.
## A repaired/replaced same-ID document must never reuse an older peer baseline.
static func prepare_slide_transport(slide: Dictionary,context: String,previous: Dictionary={}) -> Dictionary:
	if not slide.get("automatic",false):return {}
	var signature: Array=[context,str(slide.get("id","")),slide.get("document_revision",1)]
	if previous.get("signature",[])==signature and is_same(previous.get("elements"),slide.get("elements")) and is_same(previous.get("references"),slide.get("references")):
		return previous
	var revision:=int(previous.get("revision",0))+1
	var geometry:=prepared_slide_geometry(slide)
	var key:=context+":"+str(slide.get("id",""))+":"+str(slide.get("document_revision",1))+":"+str(revision)
	geometry._geometry_key=key
	return {"signature":signature,"elements":slide.get("elements"),"references":slide.get("references"),"revision":revision,"key":key,"geometry":geometry}

static func slide_transport_receipt(slide: Dictionary) -> Dictionary:
	if not slide.get("automatic",false):return {}
	var scenes: Dictionary={}
	for id in slide.get("animation_states",{}):
		var state: Dictionary=slide.animation_states[id]
		scenes[id]=int(state.get("scene_revision",state.get("revision",0)))
	return {"geometry_key":str(slide.get("_geometry_key","")),"scenes":scenes}

static func project_slide(slide: Dictionary,host_now: float,include_geometry: bool=true,scene_revisions: Dictionary={},geometry: Dictionary={}) -> Dictionary:
	if slide.is_empty() or not is_finite(host_now):return {}
	if not slide.get("automatic",false):
		var legacy:=slide.duplicate(true)
		legacy.clock_at=host_now;legacy.erase("_received_at")
		return legacy
	if geometry.is_empty():geometry=prepared_slide_geometry(slide)
	var result: Dictionary=geometry.duplicate(false) if include_geometry else {"id":slide.get("id",""),"automatic":true,"_geometry_key":geometry.get("_geometry_key",""),"document_revision":slide.get("document_revision",1)}
	for field in PREPARED_STATE_FIELDS:
		if slide.has(field):result[field]=slide[field]
	var states: Dictionary={}
	for id in slide.get("animation_states",{}):
		var source: Dictionary=slide.animation_states[id]
		var state:=source.duplicate(false)
		if not include_geometry and int(scene_revisions.get(id,-1))==int(source.get("scene_revision",source.get("revision",0))):state.erase("scene")
		states[id]=state
	if not states.is_empty():result.animation_states=states
	result.clock_at=host_now;result.erase("_received_at")
	return result

static func receive_slide(slide: Dictionary,local_now: float,previous: Dictionary={}) -> Dictionary:
	if slide.get("automatic",false):
		if not is_finite(local_now):return {}
		var same: bool=str(slide.get("id",""))==str(previous.get("id","")) and str(slide.get("_geometry_key",""))==str(previous.get("_geometry_key","")) and slide.get("document_revision",1)==previous.get("document_revision",1)
		var result: Dictionary={}
		if not slide.has("elements"):
			if not same or not previous.has("elements"):return {}
			# Copy only immutable fields. Absent hidden/paused flags in a fresh
			# checkpoint intentionally clear their prior values.
			for field in PREPARED_GEOMETRY_FIELDS:
				if previous.has(field):result[field]=previous[field]
		result.merge(slide,true)
		var states: Dictionary={}
		for id in slide.get("animation_states",{}):
			var state: Dictionary=slide.animation_states[id].duplicate(false)
			if not state.has("scene"):
				var old: Dictionary=previous.get("animation_states",{}).get(id,{})
				if not same or not old.has("scene") or int(old.get("scene_revision",old.get("revision",-1)))!=int(state.get("scene_revision",state.get("revision",0))):return {}
				state.scene=old.scene
			states[id]=state
		if not states.is_empty():result.animation_states=states
		if result.has("clock_at"):result._received_at=local_now
		return result
	return receive_note(slide,local_now)

static func remaining(note: Dictionary,local_now: float) -> float:
	var reference:=float(note.get("paused_at",local_now))
	if not note.has("paused_at") and note.has("clock_at") and note.has("_received_at"):
		reference=float(note.clock_at)+maxf(0.,local_now-float(note._received_at))
	return clampf(float(note.get("finish_at",0.))-reference,0.,float(note.get("duration",0.)))

## Keep every stage's strokes in the note/history, but render annotations only
## with their owned visible targets. Ordinary student or question ink is not
## presentation-owned and remains independent of prepared slide changes.
static func annotation_visible(item: Dictionary,slide: Dictionary) -> bool:
	var owner:=str(item.get("presentation_id",""))
	if owner.is_empty():return true
	if item.get("presentation_failed",false) or owner!=str(slide.get("id","")):return false
	if not item.get("presentation_persistent",false) and int(item.get("presentation_stage",0))!=int(slide.get("active_stage",0)):return false
	var visible: Array=slide.get("visible_ids",slide.get("initial_visible_ids",[]))
	for target in item.get("presentation_targets",[]):
		var element:=str(slide.get("references",{}).get(str(target),{}).get("element_id",""))
		if element.is_empty() or element not in visible:return false
		if not str(slide.get("expanded_animation","")).is_empty() and element!=str(slide.expanded_animation):return false
	return true

static func pending_write_target(activity: Dictionary,slide: Dictionary) -> String:
	if not slide.get("automatic",false):return ""
	var beats: Array=slide.get("beats",[])
	var index:=maxi(0,int(slide.get("beat_index",-1)))
	if index>=beats.size() or activity.get("presentation_teacher_action_results",{}).has(index):return ""
	var action: Dictionary=beats[index].get("teacher_action",{})
	if action.get("op","")!="write" or not str(action.get("text","")).is_empty():return ""
	var target:=str(action.get("target",""))
	if target not in slide.get("visible_ids",slide.get("initial_visible_ids",[])):return ""
	for item: Dictionary in activity.get("lecture_board_note",{}).get("objects",[]):
		if str(item.get("presentation_id",""))==str(slide.get("id","")) and str(item.get("presentation_replaces",""))==target:
			return ""
	return target

## Stage-only teacher ink has no owner in the new layout. Remove it from
## both rendering and collision/packing state, retaining persistent and
## independent ink. Never alter a physical action that is still in progress.
static func retire_stage_ink(note: Dictionary,slide: Dictionary,now: float) -> Dictionary:
	if note.is_empty() or remaining(note,now)>0.:return note
	var owner:=str(slide.get("id",""))
	var stage:=int(slide.get("active_stage",0))
	if owner.is_empty():return note
	var retired: bool=note.get("objects",[]).any(func(item):
		return str(item.get("presentation_id",""))==owner and not item.get("presentation_persistent",false) and int(item.get("presentation_stage",0))!=stage)
	if not retired:return note
	var retained:=settled_objects(note).filter(func(item):
		return str(item.get("presentation_id",""))!=owner or item.get("presentation_persistent",false) or int(item.get("presentation_stage",0))==stage)
	return {"id":str(note.get("id",""))+":stage:"+str(stage),"segment":note.get("segment",0),"objects":retained,"target_ids":[],"active_id":"","object_version":1,"metadata_only":true,"duration":.01,"finish_at":now,"annotation_revision":int(note.get("annotation_revision",0))+1,"text":"","trace":PackedVector2Array(),"extra_traces":[]}

static func handwritten_ids(note: Dictionary,slide: Dictionary,now: float) -> Array[String]:
	var result: Array[String]=[]
	var finished:=remaining(note,now)<=0.
	for item: Dictionary in note.get("objects",[]):
		var id:=str(item.get("presentation_replaces",""))
		if id.is_empty() or id in result or not annotation_visible(item,slide):continue
		if finished and ((note.get("erasing",false) and item.id in note.get("target_ids",[])) or item.id in note.get("retired_ids",[]) or item.id==note.get("replaced_id","")):continue
		result.append(id)
	return result

## Map immutable source references to the actual fitted pen geometry once per
## write. Glyph path ranges survive uniform fitting and board translation.
## At most 90 physical glyphs can produce fewer than 128 named/token entries.
static func _annotation_reference_rects(item: Dictionary,owner: String) -> Dictionary:
	var result:={owner:Layout.ink_bounds(item.paths,item.position,3.)}
	var notation:=Primitives.equation_geometry(str(item.text))
	var glyphs: Array=notation.get("glyphs",[])
	if glyphs.is_empty():
		glyphs=[]
		Primitives.text_paths(str(item.text),true,glyphs)
	var characters:=""
	for glyph: Dictionary in glyphs:characters+=str(glyph.character)
	var aliases:={"pi":"π","alpha":"α","beta":"β","gamma":"γ","delta":"δ","epsilon":"ε","theta":"θ","lambda":"λ","mu":"μ","rho":"ρ","sigma":"σ","phi":"φ","omega":"ω","sqrt":"√"}
	var cursor:=0
	var token_index:=0
	for token: RegExMatch in RegEx.create_from_string("[A-Za-zΔΩ]+|[0-9]+(?:[.][0-9]+)?").search_all(str(item.text)):
		var word:=token.get_string()
		var printed:=str(aliases.get(word,word))
		var first:=characters.find(printed,cursor)
		if first<0 and word.is_valid_float():
			printed=String.num(float(word),10)
			first=characters.find(printed,cursor)
		if first>=0 and first+printed.length()<=glyphs.size():
			var paths: Array=[]
			for index in range(first,first+printed.length()):
				for path_index in range(int(glyphs[index].first),int(glyphs[index].last)):
					if path_index<item.paths.size():paths.append(item.paths[path_index])
			var region:=Layout.ink_bounds(paths,item.position,3.)
			if region.has_area():
				result[owner+"."+word]=region
				result[owner+".token_"+str(token_index)]=region
			cursor=first+printed.length()
		token_index+=1
		if token_index>=63:break
	return result

static func handwritten_reference_rects(note: Dictionary,slide: Dictionary,now: float) -> Dictionary:
	var result: Dictionary={}
	var replaced:=handwritten_ids(note,slide,now)
	for item: Dictionary in note.get("objects",[]):
		if str(item.get("presentation_replaces","")) not in replaced or not annotation_visible(item,slide):continue
		for id in item.get("presentation_reference_rects",{}):
			if slide.get("references",{}).has(id):result[id]=item.presentation_reference_rects[id]
	return result

static func presentation_reference(note: Dictionary,slide: Dictionary,id: String,now: float,players: Dictionary={}) -> Dictionary:
	var source: Dictionary=slide.get("references",{}).get(id,{})
	if source.is_empty():return {}
	var owner:=str(source.get("element_id",""))
	if source.has("object_id") and players.has(owner):
		for element: Dictionary in slide.get("elements",[]):
			if str(element.id)!=owner or element.kind!="animation":continue
			var current:=source.duplicate(false)
			current.rect=PresentationLayout.object_reference(players[owner],str(source.object_id),element.rect,element.get("presentation_mode",false))
			current.exact=true
			return current
	var physical:=handwritten_reference_rects(note,slide,now)
	if not physical.has(owner):return source
	var result:=source.duplicate(false)
	result.rect=physical.get(id,physical[owner])
	result.handwritten=true
	result.exact=physical.has(id)
	if not result.exact:result.fallback_reason="The written token could not be mapped; target the complete handwritten expression."
	return result

## A board revision contains settled objects plus one bounded in-progress action.
## The host creates this before approaching the board and starts its clock only
## when the teacher reaches focus_offset(). Clients only render this document.
static func prepare_note(previous: Dictionary,key: String,segment: int,action: Dictionary,now: float) -> Dictionary:
	if key.is_empty() or not is_finite(now):return {}
	var objects:=settled_objects(previous)
	var external: Array=action.get("external_board_objects",[])
	var obstacles: Array[Dictionary]=objects.duplicate()
	for item: Dictionary in external:obstacles.append(item)
	if action.has("board_command"):
		var compiled:=Commands.compile(objects,action.board_command,segment,action.get("board_region",Layout.CANVAS),external,action.get("presentation_text_region",Rect2()),bool(action.get("prefer_large_semantic",false)))
		if compiled.is_empty() and action.get("auto_retire_local",false) and action.board_command.get("op","")=="draw":
			var retired: Array[String]=[]
			for old: Dictionary in objects:
				if not old.get("local_teaching",false) or old.get("persistent",false) or not str(old.get("group","")).is_empty() or old.id in action.get("preserve_object_ids",[]):continue
				retired.append(str(old.id))
				var retry: Dictionary=action.board_command.duplicate(true)
				retry.retire_ids=retired.duplicate()
				compiled=Commands.compile(objects,retry,segment,action.get("board_region",Layout.CANVAS),external)
				if not compiled.is_empty():break
		if compiled.is_empty():return {}
		if compiled.has("items") and compiled.get("physical_move",false):
			return _physical_edit(objects,compiled.items,key,segment,now)
		if compiled.has("items"):
			return {"id":key,"segment":segment,"objects":compiled.items,"target_ids":[],"active_id":"","erasing":false,"duration":.01,"finish_at":now+.01,"focus":compiled.focus,"object_version":1,"metadata_only":true,"text":"","trace":PackedVector2Array(),"extra_traces":[]}
		if compiled.has("item"):
			var item: Dictionary=compiled.item
			# Attach ownership before the first stroke checkpoint is published.
			# Late metadata edits could be missed by the renderer's note cache.
			if action.has("presentation_id"):
				for field in ["presentation_id","presentation_stage","presentation_targets","presentation_persistent","presentation_replaces"]:
					if action.has(field):item[field]=action[field].duplicate() if action[field] is Array else action[field]
				if not str(action.get("presentation_replaces","")).is_empty():item.presentation_reference_rects=_annotation_reference_rects(item,str(action.presentation_replaces))
			if action.get("auto_retire_local",false):item.local_teaching=true
			if action.has("expected_fact_id") and not compiled.get("instant",false):
				item.fact_id=str(action.expected_fact_id)
				item.concept_ids=action.get("concept_ids",[item.fact_id]).duplicate()
				item.teaching_purpose=str(action.get("purpose","")).left(500)
			if compiled.has("retire_ids"):
				return _retire_and_draw(objects,item,compiled.retire_ids,key,segment,now)
			if not compiled.get("instant",false) and objects.any(func(old):return old.id==item.id):
				var edited: Array[Dictionary]=[]
				for old in objects:edited.append(item if old.id==item.id else old)
				return _physical_edit(objects,edited,key,segment,now)
			var retained: Array[Dictionary]=[]
			for old in objects:
				if old.id!=item.id:retained.append(old)
			objects=retained
			objects.append(item)
			var duration:=.01 if compiled.get("instant",false) else _stroke_seconds(item)
			return {"id":key,"segment":segment,"objects":objects,"target_ids":[],"active_id":item.id if not compiled.get("instant",false) else "","metadata_only":compiled.get("instant",false),"erasing":false,"duration":duration,"finish_at":now+duration,"focus":item.position,"object_version":1,"text":item.text,"trace":PackedVector2Array(),"extra_traces":[]}
		action=compiled.merged({"type":"erase_board"})
	var erasing:=str(action.get("type",""))=="erase_board"
	var targets: Array[String]=[]
	if erasing:targets=erase_targets(previous,action)
	var region: Variant=action.get("region")
	var remainders: Dictionary={}
	if erasing and region is Rect2 and not action.get("erase_all",false) and action.get("object_ids",[]).is_empty():
		# Region erasure is spatial, not an instruction to delete every object
		# whose bounding box happens to overlap the rectangle.
		targets.clear()
		for item: Dictionary in objects:
			if not Eraser.bounds(item).intersects(region):continue
			var local:=Rect2(region.position-item.position,region.size)
			var clipped:=Eraser.outside(item.get("paths",[]),local)
			if clipped==item.get("paths",[]):continue
			targets.append(str(item.id))
			if not clipped.is_empty():
				var remainder:=item.duplicate(true)
				remainder.paths=clipped;remainder.kind="drawing";remainder.text="";remainder.label=""
				remainder.partial_erase=true
				remainders[str(item.id)]=remainder
	if erasing and targets.is_empty():return {}
	var note:={"id":key,"segment":segment,"objects":objects,"target_ids":targets,"erasing":erasing,
		"duration":1.6,"text":"","trace":PackedVector2Array(),"extra_traces":[],"object_version":1}
	if not erasing:
		var content:=Primitives.for_action(action)
		if str(content.text).is_empty() and content.paths.is_empty():return {}
		var occupied:={}
		for item in objects:
			occupied[int(item.get("slot",-1))]=true
			for i in SLOTS.size():
				if Rect2(item.position-item.size*.5,item.size).intersects(Rect2(SLOTS[i]-OBJECT_SIZE*.5,OBJECT_SIZE)):occupied[i]=true
		var slot:=-1
		for candidate in SLOTS.size():
			if not occupied.has(candidate):slot=candidate;break
		var position: Vector2=SLOTS[maxi(slot,0)]
		var size:=OBJECT_SIZE
		if action.has("board_region") or action.get("objective_curriculum",false):
			var bounds:=_ink_rect(content.paths)
			var area: Rect2=action.get("board_region",Layout.CANVAS)
			if not bounds.has_area():return {}
			size=bounds.size
			position=_place_ink(bounds,obstacles,"",area)
			if not position.is_finite() or objects.size()>=MAX_OBJECTS:
				var protected: Array=action.get("preserve_object_ids",[])
				for old in objects:
					if int(old.get("segment",segment))>=segment or old.id in protected:continue
					var replacement:=_place_ink(bounds,obstacles,str(old.id),area)
					if not replacement.is_finite():continue
					position=replacement
					note.replaced_id=old.id
					note.erase_seconds=Eraser.duration(Eraser.bounds(old))
					break
			if not position.is_finite() or (objects.size()>=MAX_OBJECTS and not note.has("replaced_id")):return {}
			var recentered: Array[PackedVector2Array]=[]
			for path: PackedVector2Array in content.paths:
				var shifted:=PackedVector2Array()
				for point in path:shifted.append(point-bounds.get_center())
				recentered.append(shifted)
			content.paths=recentered
			slot=-1
		elif slot<0 or objects.size()>=MAX_OBJECTS:return {}
		var object_id:="board:"+key
		var order:=1
		for old in objects:order=maxi(order,int(old.get("creation_order",0))+1)
		var item:={"id":object_id,"creation_order":order,"segment":segment,"slot":slot,"position":position,"size":size,
			"text":content.text,"kind":content.kind,"paths":content.paths,"fact_id":str(action.get("expected_fact_id",""))}
		objects.append(item)
		note.active_id=object_id
		note.text=content.text
		note.duration=_stroke_seconds(item)+float(note.get("erase_seconds",0.))
		if not content.paths.is_empty():
			note.trace=content.paths[0]
			note.extra_traces=content.paths.slice(1)
		note.focus=item.position
	else:
		note.kind="erase"
	if erasing:
		var phases: Array[Dictionary]=[]
		if region is Rect2 and not action.get("erase_all",false) and action.get("object_ids",[]).is_empty():
			note.focus=region.get_center()
			note.partial_remainders=remainders
			phases.append({"kind":"erase","id":targets[0],"ids":targets.duplicate(),"partial_ids":remainders.keys(),"rect":region,"seconds":Eraser.duration(region)})
		else:
			var previous_object: Dictionary={}
			for item in objects:
				if item.id not in targets:continue
				if not note.has("focus"):note.focus=item.position
				if not previous_object.is_empty():phases.append(_travel_phase(previous_object,item,1.,"erase_board"))
				phases.append(_erase_phase(item))
				previous_object=item
		_set_phases(note,phases)
		# When intentionally clearing the teaching canvas, wipe the combined
		# occupied area in one continuous operation if it is cheaper than
		# repeated object-by-object transfers. Never sweep over student ink.
		if action.get("erase_all",false) and targets.size()>1:
			var combined:=Rect2()
			var have_bounds:=false
			for item: Dictionary in objects:
				if item.id not in targets:continue
				var ink:=Eraser.bounds(item)
				combined=combined.merge(ink) if have_bounds else ink
				have_bounds=true
			var blocked:=external.any(func(item):return Layout.object_bounds(item).intersects(combined))
			if have_bounds and not blocked and Eraser.duration(combined)<float(note.duration):
				note.focus=combined.get_center()
				_set_phases(note,[{"kind":"erase","id":targets[0],"ids":targets.duplicate(),"rect":combined,"seconds":Eraser.duration(combined)}])
	elif note.has("replaced_id"):
		var prior_object: Dictionary=objects.filter(func(item):return item.id==note.replaced_id)[0]
		var new_object: Dictionary=objects[-1]
		_set_phases(note,[_erase_phase(prior_object),
			_travel_phase(prior_object,new_object,0.,"write_board"),
			{"kind":"write","id":new_object.id,"seconds":_stroke_seconds(new_object)}])
	if previous.has("paused_at"):note.paused_at=now
	# Reset this after walking. Route time must not consume writing time.
	note.finish_at=now+float(note.duration)
	return note

## The retired objects remain in the animated revision until their physical
## erasure finishes; settled previews and later commands see only live ink.
static func _retire_and_draw(objects: Array[Dictionary],item: Dictionary,retired: Array,key: String,segment: int,now: float) -> Dictionary:
	var phases: Array[Dictionary]=[]
	var previous: Dictionary={}
	var first: Dictionary={}
	for old: Dictionary in objects:
		if old.id not in retired:continue
		if first.is_empty():first=old
		if not previous.is_empty():phases.append(_travel_phase(previous,old,1.,"erase_board"))
		phases.append(_erase_phase(old))
		previous=old
	if first.is_empty():return {}
	phases.append(_travel_phase(previous,item,0.,"write_board"))
	phases.append({"kind":"write","id":item.id,"seconds":_stroke_seconds(item)})
	var document:=objects.duplicate()
	document.append(item)
	var note:={"id":key,"segment":segment,"objects":document,"object_version":1,"target_ids":[],"active_id":item.id,"initial_target_id":first.id,"initial_erasing":true,"retired_ids":retired.duplicate(),"erasing":false,"focus":first.position,"text":item.get("text","")}
	_set_phases(note,phases)
	note.finish_at=now+float(note.duration)
	return note

static func _travel_phase(from: Dictionary,to: Dictionary,to_ratio: float,tool: String) -> Dictionary:
	# The endpoints can be anywhere inside the two bounded objects. This
	# conservative distance reserves enough ordinary walking time even for
	# equation widgets whose measured width is known only by the renderer.
	var distance: float=from.position.distance_to(to.position)+(float(from.size.x)+float(to.size.x))*.5
	return {"kind":"travel","from":from.id,"to":to.id,"from_ratio":0.,"to_ratio":to_ratio,"tool":tool,"seconds":maxf(.8,distance/200.)}

static func _erase_phase(item: Dictionary) -> Dictionary:
	var rect:=Eraser.bounds(item)
	return {"kind":"erase","id":item.id,"rect":rect,"seconds":Eraser.duration(rect)}

static func _set_phases(note: Dictionary,phases: Array) -> void:
	note.phases=phases
	note.duration=0.
	for i in phases.size():
		var phase: Dictionary=phases[i]
		if phase.kind=="travel":
			if i>0 and phases[i-1].kind=="erase" and phases[i-1].has("rect"):
				phase.from_pixel=Eraser.sample(phases[i-1].rect,1.).point
			if i+1<phases.size() and phases[i+1].kind=="erase" and phases[i+1].has("rect"):
				phase.to_pixel=Eraser.sample(phases[i+1].rect,0.).point
			if phase.has("from_pixel") and phase.has("to_pixel"):
				phase.seconds=maxf(.55,Primitives.stroke_travel_seconds(phase.from_pixel,phase.to_pixel,false))
		note.duration+=float(phase.seconds)

## Preview an entire declarative batch without mutating the live canvas.
static func validate_batch(previous: Dictionary,commands: Array,segment: int) -> bool:
	if commands.is_empty() or commands.size()>4:return false
	var note:=previous.duplicate(true)
	for index in commands.size():
		note=prepare_note(note,"preview:"+str(index),segment,{"board_command":commands[index]},0.)
		if note.is_empty():return false
	return true

static func _stroke_seconds(item: Dictionary) -> float:
	return maxf(1.2,Primitives.writing_seconds(item.get("paths",[])))

static func settled_objects(note: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary]=[]
	var targets: Array=note.get("target_ids",[])
	var replaced:=str(note.get("replaced_id",""))
	for source in note.get("objects",[]):
		if not source is Dictionary or str(source.get("id","")).is_empty():continue
		if source.id==replaced or source.id in note.get("retired_ids",[]):continue
		if note.get("erasing",false) and source.id in targets:
			var remainder: Dictionary=note.get("partial_remainders",{}).get(str(source.id),{})
			if not remainder.is_empty():result.append(remainder.duplicate(true))
			continue
		result.append(source.duplicate(true))
	return result

static func erase_targets(note: Dictionary,action: Dictionary) -> Array[String]:
	var result: Array[String]=[]
	var explicit: Variant=action.get("object_ids",[])
	var region: Variant=action.get("region")
	var erase_all: bool=action.get("erase_all",false)
	var candidates:=settled_objects(note)
	for item in candidates:
		if erase_all or (explicit is Array and item.id in explicit):result.append(item.id)
		elif region is Rect2 and region.intersects(Rect2(item.position-item.size*.5,item.size)):result.append(item.id)
	if result.is_empty() and explicit is Array and explicit.is_empty() and region==null and not candidates.is_empty():
		result.append(str(candidates[0].id))
	return result

static func focus_offset(note: Dictionary) -> Vector2:
	var point: Variant=note.get("focus",TRACE_ORIGIN)
	return point-TRACE_ORIGIN if point is Vector2 and point.is_finite() else Vector2.ZERO

## A writing action retains its selected identity in coverage/history. This
## separate display command chooses a complete, readable representation.
static func presentation_action(action: Dictionary,has_board: bool=true) -> Dictionary:
	var result:=action.duplicate(true)
	result.erase("delivery_fallback")
	result.type=str(action.get("executor",action.get("type","")))
	if has_board and action.get("segment_plan",false):
		var visual: Dictionary=action.get("visual_action",{})
		if visual.is_empty() and action.get("local_board_command") is Dictionary:
			result.type="draw_board";result.board_command=action.local_board_command
			return result
		if visual.get("op","")=="board" and visual.get("command") is Dictionary:
			result.type="draw_board";result.board_command=visual.command
			return result
		if result.type in ["explain","analogy","comparison","misconception","personal_story"] and (not result.get("trace",PackedVector2Array()).is_empty() or not str(result.get("symbol","")).is_empty()):
			result.type="draw_board"
			return result
		if result.type not in ["draw_board","static_slide","classroom_event","physical_demo","procedural_animation","check","prediction","directed_question"] and Primitives.can_write_text(str(action.get("board_text",""))):
			result.type="write_board"
			return result
	if has_board and action.get("supporting_visual") is Dictionary:
		result.merge(action.supporting_visual,true)
		result.type="draw_board"
		return result
	if result.type not in ["work_example","write_board"]:return result
	var worked: bool=result.type=="work_example"
	var fact: Variant=action.get("fact","")
	var text:=str(fact.get("text","") if fact is Dictionary else fact).strip_edges()
	if action.get("objective_curriculum",false):
		var ink_text:=concise_note(action,text)
		result.type="write_board" if has_board and not ink_text.is_empty() else "explain"
		result.board_text=ink_text
		if result.type=="explain":result.delivery_fallback="board_note_unavailable"
		result.trace=PackedVector2Array();result.extra_traces=[];result.erase("symbol")
		return result
	result.type="write_board" if has_board and Primitives.can_write_text(text) else "static_slide"
	result.slide_template="worked_example" if worked else "concept_intro"
	if result.type=="static_slide" and not worked:result.delivery_fallback="board_content_requires_slide" if has_board else "board_unavailable"
	result.trace=PackedVector2Array();result.extra_traces=[];result.erase("symbol")
	return result

## Narration keeps the complete fact. Never cut a formula or sentence mid-word.
static func concise_note(action: Dictionary,value: String) -> String:
	if Primitives.can_write_text(value):return value
	var lines:=value.replace("; ","\n").replace(". ",".\n").split("\n",false)
	for line in lines:
		var candidate:=line.strip_edges()
		if "=" in candidate and Primitives.can_write_text(candidate):return candidate
	for line in lines:
		var candidate:=line.strip_edges()
		if Primitives.can_write_text(candidate):return candidate
	var title:=str(action.get("objective_title","")).strip_edges()
	return title if Primitives.can_write_text(title) else ""

## Pack measured stroke extents into the reachable area; retain existing ink.
static func _ink_rect(paths: Array) -> Rect2:
	return Layout.ink_bounds(paths)

static func _place_ink(bounds: Rect2,objects: Array[Dictionary],ignored: String="",area: Rect2=Layout.CANVAS) -> Vector2:
	return Layout.place(bounds.size,objects,area,[ignored] if not ignored.is_empty() else [])

## A move/replace physically erases the old strokes before writing their new
## position/content. Retired IDs exist only for the animated transition.
static func _physical_edit(previous: Array[Dictionary],updated: Array,key: String,segment: int,now: float) -> Dictionary:
	var objects: Array[Dictionary]=[]
	var retired: Array[String]=[]
	var phases: Array[Dictionary]=[]
	var changes: Array[Dictionary]=[]
	for item: Dictionary in updated:
		var old: Dictionary={}
		for source in previous:
			if source.id==item.id:old=source;break
		objects.append(item)
		if old.is_empty() or (old.position==item.position and old.get("paths",[])==item.get("paths",[])):continue
		var ghost:=old.duplicate(true)
		ghost.id="retired:"+key+":"+str(item.id)
		objects.append(ghost);retired.append(ghost.id)
		changes.append({"old":ghost,"new":item})
	if changes.is_empty():return {}
	var prior: Dictionary={}
	for change in changes:
		var old: Dictionary=change.old
		var item: Dictionary=change.new
		if not prior.is_empty():
			var travel:=_travel_phase(prior,old,1.,"erase_board")
			travel.from_ratio=1.
			phases.append(travel)
		phases.append(_erase_phase(old))
		phases.append(_travel_phase(old,item,0.,"write_board"))
		phases.append({"kind":"write","id":item.id,"seconds":_stroke_seconds(item)})
		prior=item
	var note:={"id":key,"segment":segment,"objects":objects,"object_version":1,"target_ids":[],"active_id":prior.id,"initial_target_id":changes[0].old.id,"initial_erasing":true,"retired_ids":retired,"erasing":false,"focus":changes[0].old.position,"text":prior.get("text","")}
	_set_phases(note,phases)
	note.finish_at=now+float(note.duration)
	return note

static func slide_for(stage: Dictionary,action: Dictionary,now: float=-1.) -> Dictionary:
	var fact: Variant=action.get("fact","")
	var text:=str(fact.get("text","") if fact is Dictionary else fact).strip_edges()
	if text.is_empty():return {}
	var template:=str(action.get("slide_template","concept_intro"))
	if template not in SLIDE_TEMPLATES:template="concept_intro"
	var slide:={"id":str(action.get("id",action.get("key",text.sha256_text().left(16)))),"title":str(stage.get("title","Key idea")).left(100),"text":text,"layout":"text","template":template}
	var visual: Variant=stage.get("diagram",{})
	if visual is Dictionary and not visual.is_empty():
		slide.diagram=visual.duplicate(true);slide.layout="split"
		if template=="concept_intro":slide.template="graph_interpretation" if visual.get("kind","")=="graph" else "diagram_explanation"
	var notation: Variant=stage.get("math",{})
	if (notation is Dictionary and not notation.is_empty()) or (notation is String and not notation.is_empty()):
		slide.math=notation
		if slide.template=="concept_intro":slide.template="formula_definitions"
	# Leave room for two header lines, the template heading, and math notation.
	# Paging retains every word instead of clipping it below the physical board.
	slide.progressive=template=="worked_example"
	var limit: int=90 if slide.progressive else ((110 if slide.has("math") else 140) if slide.layout=="split" else (240 if slide.has("math") else 320))
	slide.pages=_worked_pages(slide.text,limit) if slide.progressive else _slide_pages(slide.text,limit)
	var page_seconds: Array[float]=[]
	var duration:=0.
	for page: String in slide.pages:
		var reading: bool=action.get("delivery_mode","")=="independent_material"
		var seconds:=maxf(4. if reading else 3.,float(page.length())/(12. if reading else 24.)+(1.8 if slide.progressive else 0.))
		page_seconds.append(seconds);duration+=seconds
	slide.page_seconds=page_seconds
	slide.duration=duration
	slide.finish_at=(Time.get_unix_time_from_system() if now<0. else now)+duration
	return slide

## Each client interpolates from the host's last clock sample. Receiving a
## paused slide or joining halfway through it never starts a fresh page clock.
static func slide_progress(slide: Dictionary,local_now: float) -> Dictionary:
	var pages: Array=slide.get("pages",[])
	if pages.is_empty():return {"index":0,"elapsed":0.,"delay":0.,"reveal":1.,"complete":true}
	var durations: Array=slide.get("page_seconds",[])
	if durations.size()!=pages.size() or not slide.has("finish_at"):
		return {"index":0,"elapsed":0.,"delay":0.,"reveal":1.,"complete":true}
	var left:=remaining(slide,local_now)
	var elapsed:=maxf(0.,float(slide.get("duration",0.))-left)
	var index:=0
	while index<pages.size()-1 and elapsed>=float(durations[index]):
		elapsed-=float(durations[index]);index+=1
	var seconds:=float(durations[index])
	var reveal:=clampf(elapsed/maxf(.1,seconds-1.8),0.,1.) if slide.get("progressive",false) else 1.
	return {"index":index,"elapsed":elapsed,"delay":maxf(0.,seconds-elapsed),"reveal":reveal,"complete":left<=0.}

static func visual_pending(state: Dictionary,now: float) -> bool:
	for field in ["lecture_board_note","lecture_presentation_slide"]:
		var display: Dictionary=state.get(field,{})
		if not display.is_empty() and remaining(display,now)>0.:return true
	return false

static func _slide_pages(text: String,limit: int) -> Array[String]:
	var pages: Array[String]=[];var page:=""
	for word in text.replace("\n"," ").split(" ",false):
		if not page.is_empty() and page.length()+word.length()+1>limit:pages.append(page);page=""
		page+=(" " if not page.is_empty() else "")+word
	if not page.is_empty():pages.append(page)
	return pages

static func _worked_pages(text: String,limit: int) -> Array[String]:
	var pages: Array[String]=[]
	var sentences:=text.replace("\n"," ").split(". ",false)
	for index in sentences.size():
		var sentence:=str(sentences[index]).strip_edges()
		if index<sentences.size()-1:sentence+="."
		# Keep a short final substitution/result together. Oversized explanatory
		# sentences still wrap into complete, bounded pages without losing words.
		pages.append_array(_slide_pages(sentence,limit))
	return pages

## Multiple independent interruptions may overlap. Keep a single wall-clock
## pause point and resume only after the last reason is cleared.
static func set_pause(state: Dictionary, reason: String, paused: bool, now: float) -> bool:
	if reason.is_empty() or not is_finite(now):return false
	var displays: Array[Dictionary]=[]
	for field in ["lecture_board_note","lecture_presentation_slide"]:
		var display: Variant=state.get(field,{})
		if display is Dictionary and not display.is_empty() and display.has("finish_at"):displays.append(display)
	if displays.is_empty():
		state.erase("_board_pause_reasons")
		return false
	var reasons: Dictionary=state.get("_board_pause_reasons",{})
	if paused:
		if reasons.has(reason):return false
		if reasons.is_empty():
			var changed:=false
			for display in displays:
				if now<float(display.finish_at):display.paused_at=now;changed=true
			if not changed:return false
		reasons[reason]=true
		state._board_pause_reasons=reasons
		return true
	if not reasons.has(reason):return false
	reasons.erase(reason)
	if reasons.is_empty():
		for display in displays:
			if display.has("paused_at"):
				display.finish_at=float(display.get("finish_at",now))+maxf(0.,now-float(display.paused_at))
				display.erase("paused_at")
		state.erase("_board_pause_reasons")
	else:state._board_pause_reasons=reasons
	return true

static func at(teaching: Dictionary,title: String,elapsed: float,duration: float) -> Dictionary:
	var stages: Array=teaching.get("stages",[])
	if stages.is_empty():return {"title":title,"text":str(teaching.get("worked",teaching.get("equipment_text",""))).left(900),"index":0,"count":1,"board_history":[]}
	var remaining:=maxf(0.0,elapsed)
	var index:=0
	for i in stages.size():
		var stage: Dictionary=stages[i]
		remaining-=maxf(.01,float(stage.get("duration_seconds",stage.get("duration",duration/stages.size()))))
		if remaining<0.0 or i==stages.size()-1:index=i;break
	return at_index(teaching, index)

static func at_index(teaching: Dictionary, index: int) -> Dictionary:
	var stages: Array=teaching.get("stages",[])
	if stages.is_empty():return {}
	index=clampi(index,0,stages.size()-1)
	var current: Dictionary=stages[index].duplicate(true)
	current.index=index;current.count=stages.size()
	var history: Array[Dictionary]=[]
	for i in range(maxi(0,index-MAX_HISTORY),index):
		var source: Dictionary=stages[i]
		var entry:={"title":str(source.get("title","Step %d"%(i+1))).left(MAX_TITLE)}
		var formula:=str(source.get("formulas",""))
		if not formula.is_empty():entry.formula=formula.left(MAX_FORMULA)
		history.append(entry)
	current.board_history=history
	return current
