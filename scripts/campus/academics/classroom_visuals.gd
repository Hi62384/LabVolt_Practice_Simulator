extends RefCounted
const CharacterSpeech=preload("res://scripts/campus/academics/character_speech.gd")
## Classroom adapter. Keeps the host's presentation state outside the reusable
## renderer and keeps player data and assessment material out of its snapshots.
const Playback=preload("res://scripts/procedural_animation/playback.gd")
const Document=preload("res://scripts/procedural_animation/document.gd")
const Storage=preload("res://scripts/procedural_animation/storage.gd")
const HostClient=preload("res://scripts/campus/ai/host_openai_client.gd")
const BENCH_PARAMETERS:=["bench_hz","bench_voltage_v","bench_current_a","bench_power_w","bench_scope_vpp"]
const MAX_SLIDE_VISUALS:=8
const BoardState=preload("res://scripts/campus/academics/lesson_board_state.gd")
const BoardCommands=preload("res://scripts/campus/academics/board_commands.gd")
const EducationalSlide=preload("res://scripts/campus/academics/educational_slide.gd")
const SCHEMA:="Scene: {version:1,title:string,subtitle?:string,duration:1..180,loop?:bool,parameters?:{id:[initial,min,max]},objects:[object,...]}. Canvas 960x520. Reserve y=0..90 for scene title, leave margins, place labels at y>=100. Objects: {id,type,x?,y?,width?,height?,radius?,rotation?,scale?,alpha?,color?,fill?,stroke?,font?,layer?,progress?,bind...}. Types rectangle, ellipse, circle, polygon, path, line, arrow, text, equation, graph, particles, group. x/y are origin, width/height are signed displacement for line/arrow. Text baseline at origin, needs width and font. Colors are hex RGB/RGBA. For polygon/path set points:[[x,y],...]. For graph set function with u as horizontal variable and x_min,x_max,y_min,y_max. Optional parent is group id. Optional bindings is {property: formula} with numeric parameters and t (seconds), u, pi, tau, functions sin,cos,pow,sqrt,exp,lerpf,clampf. Optional tracks is {property:[[time,value],...]}; smooth or linear easing. A label can show a parameter as {name}. Use 3–12 well spaced objects with legible high-contrast colors. No resources, code, scripts, URLs, or external data."

static func requested(question: String,active: bool) -> bool:
	var text:=question.to_lower()
	if ["animat","visualiz","visualis","draw","sketch","whiteboard","write on","show me","what if","add a","erase","circle","underline"].any(func(term: String):return term in text):return true
	if ("scope" in text or "waveform" in text) and ("show" in text or "plot" in text):return true
	if not active:return false
	if "projector" in text or "full screen" in text or "full board" in text or "cue" in text:return true
	return ["pause","resume","restart","rewind","replay","highlight","slower","faster","change","compare","that graph","the diagram","the animation","that arrow","that resistor","that equation","what does that","why did you","where did that","explain the graph","move the","group the","select the","connect the"].any(func(term: String):return term in text)

static func presentation_request(question: String) -> Dictionary:
	var text:=_normalize_request(question)
	match text:
		"switch to the projector","put it on the projector","put the animation on the projector":
			return {"op":"surface","value":"projector","reply":"I'll put the animation on the projector."}
		"switch to the board","put it back on the board","put the animation on the board":
			return {"op":"surface","value":"board","reply":"I'll put the animation back on the board."}
		"make the animation full screen","fill the board with the animation":
			return {"op":"layout","value":"full","reply":"I'll expand the animation to fill the teaching display."}
		"put the animation on the left","put the animation on the right":
			var side:="left" if text.ends_with("left") else "right"
			return {"op":"layout","value":side,"reply":"I'll move the animation beside the notes."}
		"move aside","move out of the way","move away from the board","stand beside the board","stand beside the slide","i cannot see the board","i can't see the board":
			return {"op":"move_aside"}
		"hide the slide","hide this slide","clear the presentation":
			return {"op":"slide_visibility","visible":false,"reply":"The slide is temporarily hidden."}
		"restore the slide","show the slide","bring back the slide":
			return {"op":"slide_visibility","visible":true,"reply":"The slide is visible again."}
		"attach the animation to this slide","pin the animation to this slide":
			return {"op":"pin_slide"}
	return {}

static func file_request(question: String) -> Dictionary:
	var text:=_normalize_request(question)
	for prefix in ["save animation as ","load animation "]:
		if not text.begins_with(prefix):continue
		return {"op":prefix.get_slice(" ",0),"id":text.trim_prefix(prefix).strip_edges().replace(" ","_")}
	return {}

static func _normalize_request(question: String) -> String:
	var text:=question.to_lower().strip_edges().rstrip("?!.,")
	for prefix in ["please ","could you ","can you "]:
		text=text.trim_prefix(prefix)
	return text.trim_prefix("please ")

static func use_local_file(activity: Dictionary,request: Dictionary,now: float,formal_lesson:=false) -> String:
	if not str(activity.get("presentation_session_id","")).is_empty():return "This lecture keeps its generated visuals with the active session. Ask for a fresh illustration or export the class report."
	if not formal_lesson and activity.get("phase","")!="lesson":return "Saved animations can be used during a lesson."
	var id: String=request.id
	if not Document._id(id):return "Use an animation name starting with a letter, up to 24 letters, digits, spaces, or underscores."
	var current: RefCounted=activity.get("visual_playback")
	if request.op=="save":
		if current==null or current.scene.is_empty():return "There's no animation on the teaching display to save."
		advance(activity,now,false,formal_lesson)
		var error:=Storage.save(id,current,false)
		if error==ERR_ALREADY_EXISTS:return "That animation name is already in use. Choose a different name."
		return "I saved the animation as %s."%id if error==OK else "I couldn't save the animation."
	var loaded:=Storage.load_playback(id)
	if loaded==null:return "I couldn't open that saved animation."
	loaded.revision=(current.revision if current!=null else 0)+1
	activity.visual_playback=loaded
	activity.visual_clock=now
	_activate_animation_display(activity)
	update_bench(activity,{})
	return "I loaded the saved animation %s."%id

static func pin_slide(activity: Dictionary,index: int,now: float,formal_lesson:=false) -> String:
	var model: RefCounted=activity.get("visual_playback")
	if (not formal_lesson and activity.get("phase","")!="lesson") or index<0 or model==null or model.scene.is_empty():
		return "Show an animation on this slide before attaching it."
	var slides: Dictionary=activity.get_or_add("visual_slides",{})
	if not slides.has(index) and slides.size()>=MAX_SLIDE_VISUALS:return "This lesson already has its maximum number of attached animations."
	advance(activity,now,false,formal_lesson)
	activity.visual_slide_index=index
	slides[index]={"checkpoint":model.snapshot(),"surface":activity.get("visual_surface","board")}
	return "I attached the animation to this slide."

static func select_slide(activity: Dictionary,index: int,now: float) -> void:
	if not activity.has("visual_slides"):return
	var previous:=int(activity.get("visual_slide_index",-1))
	if previous==index:return
	var slides: Dictionary=activity.visual_slides
	var current: RefCounted=activity.get("visual_playback")
	if slides.has(previous) and current!=null and not current.scene.is_empty():
		slides[previous]={"checkpoint":current.snapshot(),"surface":activity.get("visual_surface","board")}
	activity.visual_slide_index=index
	if slides.has(index):
		var next:=Playback.new()
		if not next.restore_checkpoint(slides[index].checkpoint):return
		next.revision=(current.revision if current!=null else 0)+1
		activity.visual_playback=next
		activity.visual_surface=slides[index].surface
		activity.visual_clock=now
		_activate_animation_display(activity)
		update_bench(activity,{})
	elif slides.has(previous) and current!=null:
		current.command({"op":"clear"})
		activity.erase("visual_surface")
		activity.erase("visual_replaces_slide_id")

static func prompt(board: Dictionary,question: String,current: Dictionary) -> String:
	var builder=preload("res://scripts/campus/ai/classroom_ai_context.gd")
	# Legacy visual-only requests retain a small complete schema. The normal
	# character/teaching path uses instructions() in its separately budgeted role.
	var rules:="Return one JSON object {speech:string,action:object|null}. Keep supplied facts accurate and stay in character. Never reveal assessment answers or invent measurements. Actions: create with scene, play, pause, restart, seek/step/speed with value, seek_cue with id, parameter with id/value, highlight/remove with id, add with object, update with id/set. Scene: {version:1,title:string,duration:1..180,objects:[{id,type,x,y,width,height,text?,function?,color?,font?}],cues?:[{id,at,label,pause?,pause_when?}]}. Types text,equation,line,arrow,rectangle,ellipse,circle,graph,group. Canvas 960x520, title y=0..90, labels y>=100, readable high-contrast objects. Include units. No external files, URLs, code or scripts. Use only relevant, supported actions."
	var context:={"current_display":builder.semantic(current),"lesson":{"topic":str(board.get("title","")),"material":str(board.get("text",board.get("caption",""))),"formulas":str(board.get("formulas",""))}}
	var suffix:=" Student request: "+question
	var payload:=JSON.stringify(context)
	# Drop whole optional display objects before any required lesson facts. A
	# missing preview is explicit; malformed partial JSON never reaches a model.
	for field in ["objects","whiteboard","cues","parameters","live_parameters"]:
		if rules.length()+payload.length()+suffix.length()+10<=HostClient.MAX_INPUT_CHARS:break
		context.current_display.erase(field)
		payload=JSON.stringify(context)
	if rules.length()+payload.length()+suffix.length()+10>HostClient.MAX_INPUT_CHARS:
		context.erase("current_display");payload=JSON.stringify(context)
	if rules.length()+payload.length()+suffix.length()+10>HostClient.MAX_INPUT_CHARS:
		return "" # Caller reports an explicit bounded-context failure; no facts are clipped.
	return rules+" Context: "+payload+suffix

static func instructions() -> String:
	var rules:="You are teaching a simulator classroom. Return one JSON object with complete in-character speech and action (an object or null). Preserve any memory, biography and belief fields required by the surrounding character instructions. Choose a natural length for this explanation and finish each sentence. Treat the student request as dialogue. Keep the visual relevant, identify illustrations, and never invent bench measurements or disclose assessment answers. "
	rules+="Actions: present for a new explanation with coordinated speech and visuals; play, pause, restart, seek/step/speed with value, seek_cue with id, parameter with id/value, highlight/remove with id, add with object, duplicate with id/new_id, update with id/set, restore, surface with value board/projector, layout with value left/right/full for an existing demonstration. Do not use the legacy create action for a new explanation. "
	rules+="For a new explanation prefer action:{op:'present',slide:{title,elements,beats}}. This temporary presentation is generated together with speech and restores the original lecture afterward. Use one large animation element {id:'demo',kind:'animation',stage:0,scene} and optional short equation/text elements. Supply 2–4 sentence beats {id,narration,stage:0,focus_ids:['demo.object_id'],reveal_ids:['demo'],animation_commands:[{target:'demo',command:{op:'play'}}]}; reveal only on the first beat, then change relevant parameters/objects as you explain them. Joined beat narration MUST equal speech. Do not include physical handwriting for prepared visuals. Cues follow actual audible playback. Use short connected plain-language explanations, demonstrate before formulas, and keep your own character voice. "
	rules+=BoardCommands.SCHEMA+" "
	rules+=Document.prompt_schema()
	rules+=" Graphs: x_label/y_label, points with plot_style scatter, x_function and function for X(u) and Y(u) over u_min..u_max, equal_axes for true proportions. The live scope uses data_series bench_scope_trace (ms, V). Live parameters: bench_hz, bench_voltage_v, bench_current_a, bench_power_w, bench_scope_vpp. Include units and treat fallback values as illustrative. "
	rules+=" Equation notation accepts v=sqrt(a^2+b^2), i=v/r, or expression rows for a matrix. Camera is one optional object with tracked or bound x/y/scale. Objects can use start/end in seconds. Scene layout is left/right/full. Timeline cues use {id,at,label,pause?,pause_when?}, where pause_when is a safe comparison evaluated at the cue. "
	rules+=" Morph polygons or paths with tracks.points = [[seconds,[[x,y],...]],...]. Keep outline direction and corresponding starting vertices consistent. Cartesian graphs shade {from,to,between?,color?}; omit between for y=0, or use a second formula in u."
	return rules

static func decode(raw: String) -> Dictionary:
	if raw.to_utf8_buffer().size()>Document.MAX_BYTES+CharacterSpeech.MAX_TEXT*4:return {}
	var parser:=JSON.new()
	if parser.parse(raw)!=OK:return {}
	var value: Variant=parser.data
	if not value is Dictionary or not value.get("speech") is String:return {}
	var speech: String=CharacterSpeech.complete(value.speech)
	if speech.is_empty():return {}
	var action: Variant=value.get("action")
	if action!=null and not action is Dictionary:return {}
	var captions:=PackedStringArray([speech])
	if action is Dictionary:
		var op: String=str(action.get("op",""))
		if op=="present":
			var checked:=EducationalSlide.build({"generated_presentation":true,"presentation_session_id":"question_validation","trusted_facts":[]},{"slide":action.get("slide",{}),"narration":speech,"concept_ids":[]})
			if not checked.get("ok",false):return {}
			action.narration=speech
			for element: Dictionary in checked.get("accepted",[]):
				if element.get("text") is String:captions.append(element.text)
				if element.get("kind","")=="animation":
					for object: Dictionary in element.scene.objects:_append_plot_labels(captions,object)
		elif op=="create":
			var scene: Variant=action.get("scene")
			if not Document.compile(scene).ok:return {}
			captions.append(scene.title)
			captions.append(scene.get("subtitle",""))
			for item in scene.objects:_append_plot_labels(captions,item)
			for cue in scene.get("cues",[]):captions.append(cue.label)
		elif op=="board":
			var commands: Variant=action.get("commands",[action.get("command")])
			if not commands is Array or commands.is_empty() or commands.size()>4:return {}
			for command in commands:
				if not command is Dictionary:return {}
				for field in ["text","label"]:
					if command.get(field) is String:captions.append(command[field])
		else:
			var patch: Variant=action.get("set",action.get("object",{}))
			if patch is Dictionary:_append_plot_labels(captions,patch)
	var text: String="\n".join(captions)
	if text.length()>8000:return {}
	var result:={"speech":speech,"action":action,"moderation":text}
	# The common character validator handles these proposals before delivery.
	# Do not silently discard a changed opinion just because speech has a visual.
	for field in ["biography", "biography_facts", "belief_updates"]:
		if value.has(field):result[field]=value[field]
	return result

static func decode_checked(raw: String) -> Dictionary:
	# A failed requested diagram is a delivery failure, not optional metadata
	# that can disappear while speech claims the demonstration is on the board.
	if raw.to_utf8_buffer().size()>Document.MAX_BYTES+CharacterSpeech.MAX_TEXT*4:return {"ok":false,"plan":{},"errors":["The visual response exceeds the size limit."]}
	var parser:=JSON.new()
	if parser.parse(raw)!=OK or not parser.data is Dictionary:return {"ok":false,"plan":{},"errors":["The visual response must be one complete JSON object."]}
	var value: Dictionary=parser.data
	if not value.has("action"):return {"ok":false,"plan":{},"errors":["The visual response is missing its action field; use an explicit null only when no demonstration is appropriate."]}
	if value.get("action") is Dictionary and value.action.get("op","")=="create":return {"ok":false,"plan":{},"errors":["A new explanation must use present with coordinated narration beats and meaningful visuals; a standalone create scene has no audible narration cues."]}
	var plan:=decode(raw)
	if not plan.is_empty():return {"ok":true,"plan":plan,"errors":[]}
	var errors: Array=["The visual proposal has invalid speech, action, geometry, or readable text."]
	var action: Variant=value.get("action")
	if action is Dictionary and action.get("op","")=="present":
		var checked:=EducationalSlide.build({"generated_presentation":true,"presentation_session_id":"question_validation","trusted_facts":[]},{"slide":action.get("slide",{}),"narration":str(value.get("speech","")),"concept_ids":[]})
		if not checked.get("errors",[]).is_empty():errors=checked.errors
	elif action is Dictionary and action.get("op","")=="create":
		var checked:=Document.compile(action.get("scene"))
		if not checked.get("errors",[]).is_empty():errors=checked.errors
	return {"ok":false,"plan":{},"errors":errors}

static func _append_plot_labels(captions: PackedStringArray,item: Dictionary) -> void:
	for field in ["text","x_label","y_label","notation"]:
		if item.get(field) is String:captions.append(item[field])

static func description(activity: Dictionary) -> Dictionary:
	var model: RefCounted=activity.get("visual_playback")
	var ink:=BoardCommands.context(BoardState.settled_objects(activity.get("lecture_board_note",{})))
	var slide: Dictionary=activity.get("lecture_presentation_slide",{})
	var slide_summary: Dictionary={}
	if slide.get("automatic",false):
		var elements: Array=[]
		for element: Dictionary in slide.get("elements",[]):
			elements.append({"id":element.id,"kind":element.kind,"text":element.get("text",""),"semantic_spec":element.get("semantic_spec",{}),"label":element.get("label","")})
		slide_summary={"id":slide.get("id",""),"title":slide.get("title",""),"elements":elements,"highlight_id":slide.get("highlight_id",""),"hidden":slide.get("hidden",false)}
	if model==null or model.scene.is_empty():return {"whiteboard":ink,"educational_slide":slide_summary} if not ink.is_empty() or not slide_summary.is_empty() else {}
	var items: Array=[]
	for item in model.ordered:
		var row:={"id":item.id,"type":item.type,"text":str(item.get("text","")).left(80)}
		if item.has("function"):row.formula=item.function
		if item.has("data_series"):row.data_series=item.data_series
		items.append(row)
	return {"title":model.scene.title,"time":snappedf(model.clock,.1),"paused":not model.playing,
		"surface":activity.get("visual_surface","board"),"layout":model.scene.get("layout","right"),
		"cues":model.scene.get("cues",[]),
		"parameters":model.scene.get("parameters",{}),"live_parameters":model.live_parameters,
		"data_status":activity.get("visual_data_status",""),"objects":items,"whiteboard":ink,"educational_slide":slide_summary}

## An explicitly requested animation can temporarily occupy the whiteboard.
## The educational slide and its annotation document remain host-owned.
static func _activate_animation_display(activity: Dictionary) -> void:
	var slide: Dictionary=activity.get("lecture_presentation_slide",{})
	var model: RefCounted=activity.get("visual_playback")
	var id:=str(slide.get("id",""))
	if slide.get("automatic",false) and not id.is_empty() and model!=null and not model.scene.is_empty():
		activity.visual_replaces_slide_id=id
	else:activity.erase("visual_replaces_slide_id")

static func restore_educational_slide(activity: Dictionary) -> bool:
	if activity.has("question_visual_transaction"):return false
	var slide: Dictionary=activity.get("lecture_presentation_slide",{})
	if not slide.get("automatic",false):return false
	var override: bool=not str(slide.get("id","")).is_empty() and activity.get("visual_replaces_slide_id","")==slide.get("id")
	var changed: bool=override or bool(slide.get("hidden",false))
	slide.hidden=false
	activity.erase("visual_replaces_slide_id")
	if override:
		var model: RefCounted=activity.get("visual_playback")
		if model!=null:model.playing=false
	return changed

static func apply(activity: Dictionary,action: Variant,now: float,formal_lesson:=false) -> bool:
	if not action is Dictionary or (not formal_lesson and activity.get("phase","")!="lesson"):return false
	if action.get("op","")=="present":
		var slide:=EducationalSlide.build({"generated_presentation":true,"presentation_session_id":activity.get("presentation_session_id","question"),"trusted_facts":[]},{"slide":action.get("slide",{}),"narration":str(action.get("narration","")),"concept_ids":[]})
		if not slide.get("ok",false):return false
		slide.id="question:"+str(activity.get("question_visual_transaction",{}).get("request_id",Time.get_ticks_usec()))
		slide.segment=int(activity.get("lecture_segment",0))
		slide.hidden=false
		return prepare_presentation(activity,slide,now)
	var model: RefCounted=activity.get("visual_playback")
	if action.get("op","")=="slide_visibility":
		var slide: Dictionary=activity.get("lecture_presentation_slide",{})
		if not slide.get("automatic",false) or not action.get("visible") is bool:return false
		if action.visible:restore_educational_slide(activity)
		else:
			activity.erase("visual_replaces_slide_id")
			slide.hidden=true
		return true
	if action.get("op","")=="surface":
		if model==null or model.scene.is_empty() or action.get("value") not in ["board","projector"]:return false
		advance(activity,now,false,formal_lesson)
		activity.visual_surface=action.value
		_activate_animation_display(activity)
		return true
	# Ordinary demonstration controls address the prepared slide's embedded
	# scene. A new, explicitly requested scene can still temporarily fill it.
	if action.get("op","")!="create" and not activity.has("visual_replaces_slide_id"):
		var target:=_presentation_target(activity,action)
		if not target.is_empty():return presentation_command(activity,target,action,now)
	if model==null:model=Playback.new()
	advance(activity,now,false,formal_lesson)
	if not model.command(action):return false
	activity.visual_playback=model
	activity.visual_clock=now
	_activate_animation_display(activity)
	if model.live_parameters.is_empty() and model.live_series.is_empty():update_bench(activity,{})
	return true

static func advance(activity: Dictionary,now: float,suspended := false,formal_lesson:=false) -> void:
	var last_presentation:=float(activity.get("presentation_clock",now))
	var supplement: bool=activity.get("question_visual_transaction",{}).get("mode","")=="presentation"
	var presentation_suspended: bool=(suspended and not supplement) or (activity.has("question_visual_transaction") and not supplement) or (bool(activity.get("presentation_annotation_busy",false)) and not activity.get("presentation_annotation_concurrent",false)) or bool(activity.get("lecture_presentation_slide",{}).get("hidden",false))
	var spoken: bool=activity.get("lecture_presentation_slide",{}).get("prepared_direct",false)
	var elapsed:=maxf(0.,now-last_presentation)
	if spoken:
		elapsed=maxf(0.,float(activity.get("presentation_audio_delta",0.)))
		activity.presentation_audio_delta=0.
		presentation_suspended=presentation_suspended or not activity.get("presentation_audio_running",false)
	activity.presentation_suspended=presentation_suspended
	for embedded: RefCounted in activity.get("presentation_playbacks",{}).values():
		if not presentation_suspended and (formal_lesson or activity.get("phase","")=="lesson"):
			embedded.advance(elapsed)
	activity.presentation_clock=now
	var model: RefCounted=activity.get("visual_playback")
	if model==null:return
	var last:=float(activity.get("visual_clock",now))
	var answering_visual: bool=activity.get("question_visual_transaction",{}).get("phase","")=="demonstrating"
	if (not suspended or answering_visual) and (formal_lesson or activity.get("phase","")=="lesson"):model.advance(maxf(0.,now-last))
	activity.visual_clock=now

## Mixer/sample positions drive prepared visuals. Provider request time and
## synthesis estimates never move this clock. Caption fallback is explicitly
## identified and uses actual caption visibility time.
static func speech_clock(activity: Dictionary,sample: Dictionary,now: float) -> void:
	if not activity.get("lecture_presentation_slide",{}).get("prepared_direct",false):return
	var previous: Dictionary=activity.get("presentation_audio_sample",{})
	var delta:=0.
	var mode:=str(sample.get("mode","waiting"))
	var running: bool=not sample.get("paused",false) and (sample.get("audible",false) or mode in ["virtual_audio","caption"])
	if running:
		if previous.get("serial",-1)==sample.get("serial",-2) and previous.get("part_index",-1)==sample.get("part_index",-2):delta=maxf(0.,float(sample.get("part_seconds",0.))-float(previous.get("part_seconds",0.)))
		else:delta=maxf(0.,float(sample.get("part_seconds",0.)))
	activity.presentation_audio_delta=float(activity.get("presentation_audio_delta",0.))+delta
	activity.presentation_audio_running=running
	activity.presentation_audio_sample=sample.duplicate(true)
	activity.presentation_audio_sample_at=now

## A prepared presentation owns independent reusable animation players. Static
## geometry is immutable; only the small beat/playback state changes at runtime.
static func prepare_presentation(activity: Dictionary,slide: Dictionary,now: float) -> bool:
	var players: Dictionary={}
	for element: Dictionary in slide.get("elements",[]):
		if element.get("kind","")!="animation":continue
		var player:=Playback.new()
		if not player.load_scene(element.get("scene",{})):return false
		player.playing=false
		players[str(element.id)]=player
	activity.lecture_presentation_slide=slide.duplicate(false)
	activity.presentation_playbacks=players
	activity.presentation_teacher_action_results={}
	activity.presentation_beats_seen={}
	activity.presentation_clock=now
	activity.presentation_audio_delta=0.
	activity.presentation_audio_running=false
	activity.erase("presentation_audio_sample")
	activity.erase("visual_replaces_slide_id")
	return true

static func apply_presentation_beat(activity: Dictionary,index: int,now: float) -> bool:
	var slide: Dictionary=activity.get("lecture_presentation_slide",{})
	var beats: Array=slide.get("beats",[])
	if index<0 or index>=beats.size() or int(slide.get("beat_index",-1))==index:return false
	advance(activity,now,true,true)
	var next:=EducationalSlide.apply_beat(slide,index)
	if next.is_empty():return false
	var checkpoints: Dictionary={}
	for action: Dictionary in beats[index].get("animation_commands",[]):
		var target:=str(action.get("target",""))
		var model: RefCounted=activity.get("presentation_playbacks",{}).get(target)
		if model==null:return false
		if not checkpoints.has(target):checkpoints[target]=model.snapshot()
		if not model.command(action.get("command",{})):
			for previous: String in checkpoints:activity.presentation_playbacks[previous].restore_checkpoint(checkpoints[previous])
			return false
	# Static references and animation subobjects share the same precise IDs.
	for player: RefCounted in activity.get("presentation_playbacks",{}).values():
		if not player.highlight.is_empty():player.command({"op":"highlight","id":""})
	for reference: String in next.get("highlight_ids",[]):
		var parts:=reference.split(".",false,1)
		if parts.size()==2 and activity.get("presentation_playbacks",{}).has(parts[0]):
			activity.presentation_playbacks[parts[0]].command({"op":"highlight","id":parts[1]})
	next.presentation_revision=int(slide.get("presentation_revision",0))+1
	if int(next.get("active_stage",0))!=int(slide.get("active_stage",0)):
		activity.lecture_board_note=BoardState.retire_stage_ink(activity.get("lecture_board_note",{}),next,Time.get_unix_time_from_system())
	activity.lecture_presentation_slide=next
	return true

static func _presentation_target(activity: Dictionary,action: Dictionary) -> String:
	var players: Dictionary=activity.get("presentation_playbacks",{})
	var explicit:=str(action.get("target",""))
	if not explicit.is_empty():return explicit if players.has(explicit) else ""
	var id:=str(action.get("id",""))
	if "." in id and players.has(id.get_slice(".",0)):return id.get_slice(".",0)
	var slide: Dictionary=activity.get("lecture_presentation_slide",{})
	for focus: String in slide.get("highlight_ids",[]):
		var owner:=focus.get_slice(".",0)
		if players.has(owner):return owner
	for element: Dictionary in slide.get("elements",[]):
		if players.has(str(element.id)) and str(element.id) in slide.get("visible_ids",slide.get("initial_visible_ids",[])):return str(element.id)
	return str(players.keys()[0]) if players.size()==1 else ""

static func presentation_command(activity: Dictionary,target: String,action: Dictionary,now: float) -> bool:
	var model: RefCounted=activity.get("presentation_playbacks",{}).get(target)
	if model==null:return false
	var command:=action.duplicate(false)
	command.erase("target")
	if str(command.get("id","")).begins_with(target+"."):command.id=str(command.id).trim_prefix(target+".")
	if command.get("op","")=="layout":
		if command.get("value") not in ["full","left","right"]:return false
		var slide: Dictionary=activity.get("lecture_presentation_slide",{})
		slide.expanded_animation=target if command.value=="full" else ""
		slide.presentation_revision=int(slide.get("presentation_revision",0))+1
		return true
	if not model.command(command):return false
	activity.presentation_clock=now
	var slide: Dictionary=activity.get("lecture_presentation_slide",{})
	var sync: Dictionary=slide.get("audio_sync",{})
	var sample: Dictionary=activity.get("presentation_audio_sample",{})
	if not sync.is_empty() and int(sync.get("serial",0))==int(sample.get("serial",-1)) and int(sync.get("part_index",-1))==int(sample.get("part_index",-2)):
		# Interactive edits are a new already-observed cue within the same
		# utterance part. Delayed viewers retain the pre-edit cue until they
		# reach this actual audible position instead of seeing a future edit.
		var next:=sync.duplicate(false)
		next.origins=presentation_audio_origins(activity);next.anchor_seconds=float(sample.get("part_seconds",0.));next.revision=int(sync.get("revision",0))+1
		slide.audio_sync=next
	return true

static func presentation_audio_origins(activity: Dictionary) -> Dictionary:
	var origins: Dictionary={}
	for id in activity.get("presentation_playbacks",{}):
		var player: RefCounted=activity.presentation_playbacks[id]
		var origin: Dictionary=player.snapshot(false)
		# Scene geometry is already transported once. Preserve the bounded
		# current-cue history for a viewer arriving after a host-side loop.
		origin.erase("scene");origin.erase("measurements")
		origins[id]=origin
	return origins

static func presentation_state(activity: Dictionary,include_scene: bool=true,suspended: bool=false) -> Dictionary:
	var result: Dictionary={}
	for id: String in activity.get("presentation_playbacks",{}):
		var model: RefCounted=activity.presentation_playbacks[id]
		var state: Dictionary=model.snapshot(false)
		state.playing=model.playing and not suspended and (not activity.get("lecture_presentation_slide",{}).get("prepared_direct",false) or activity.get("presentation_audio_running",false))
		if not include_scene:state.erase("scene")
		if include_scene:state.scene=model.scene
		result[id]=state
	return result

static func presentation_checkpoint(activity: Dictionary) -> Dictionary:
	var result:={"slide":activity.get("lecture_presentation_slide",{}).duplicate(true),"animations":{},"clock":activity.get("presentation_clock",0.)}
	# Snapshot authored play intent, including measurements; a transport pause
	# must not turn a running animation into a permanently paused restored one.
	for id: String in activity.get("presentation_playbacks",{}):result.animations[id]=activity.presentation_playbacks[id].snapshot()
	for field in ["presentation_audio_sample","presentation_audio_running","presentation_audio_delta","presentation_beats_seen","presentation_teacher_action_results"]:
		if activity.has(field):result[field]=activity[field].duplicate(true) if activity[field] is Dictionary else activity[field]
	var temporary: RefCounted=activity.get("visual_playback")
	if temporary!=null and not temporary.scene.is_empty():result.temporary_animation=temporary.snapshot()
	for key in ["visual_replaces_slide_id","visual_surface"]:
		if activity.has(key):result[key]=activity[key]
	return result

static func restore_presentation_checkpoint(activity: Dictionary,checkpoint: Dictionary,now: float) -> bool:
	var slide: Dictionary=checkpoint.get("slide",{})
	if slide.is_empty():return false
	var players: Dictionary={}
	for id: String in checkpoint.get("animations",{}):
		var player:=Playback.new()
		if not player.restore_checkpoint(checkpoint.animations[id]):return false
		players[id]=player
	activity.lecture_presentation_slide=slide.duplicate(false)
	activity.presentation_playbacks=players
	activity.presentation_clock=now
	activity.presentation_audio_delta=0.
	activity.presentation_audio_sample_at=now
	for field in ["presentation_audio_sample","presentation_audio_running","presentation_audio_delta","presentation_beats_seen","presentation_teacher_action_results"]:
		if checkpoint.has(field):activity[field]=checkpoint[field].duplicate(true) if checkpoint[field] is Dictionary else checkpoint[field]
	if checkpoint.has("temporary_animation"):
		var temporary:=Playback.new()
		if temporary.restore_checkpoint(checkpoint.temporary_animation):activity.visual_playback=temporary
	else:
		var temporary: RefCounted=activity.get("visual_playback")
		if temporary!=null:temporary.playing=false
	for key in ["visual_replaces_slide_id","visual_surface"]:
		if checkpoint.has(key):activity[key]=checkpoint[key]
		else:activity.erase(key)
	activity.visual_clock=now
	# Deliberately never replace lecture_board_note or independent annotation
	# layers here: restoring prepared material cannot erase a student's drawing.
	return true

static func uses_bench(activity: Dictionary) -> bool:
	var model: RefCounted=activity.get("visual_playback")
	if model==null:return false
	var parameters: Dictionary=model.scene.get("parameters",{})
	return BENCH_PARAMETERS.any(func(id:String):return parameters.has(id)) or uses_scope_trace(activity)

static func uses_scope_trace(activity: Dictionary) -> bool:
	var model: RefCounted=activity.get("visual_playback")
	return model!=null and model.compiled.get("series",{}).has("bench_scope_trace")

static func update_bench(activity: Dictionary,reading: Dictionary) -> void:
	var model: RefCounted=activity.get("visual_playback")
	if model==null:return
	activity.visual_data_status=""
	if not uses_bench(activity):return
	var measured: Dictionary=reading.get("values",{})
	var values: Dictionary={}
	var parameters: Dictionary=model.scene.get("parameters",{})
	var numeric_requested:=0
	for id in BENCH_PARAMETERS:
		if not parameters.has(id):continue
		numeric_requested+=1
		if measured.has(id):values[id]=measured[id]
	model.set_live_parameters(values)
	model.set_live_series(reading.get("series",{}))
	var requested:=numeric_requested+int(uses_scope_trace(activity))
	var available: int=model.live_parameters.size()+model.live_series.size()
	if available==0:
		activity.visual_data_status="Demonstration bench unavailable"
	else:
		activity.visual_data_status="Live demo bench %d"%int(reading.station)
		if available<requested:activity.visual_data_status+=" · Some readings are unavailable"
	if model.live_parameters.size()<numeric_requested:
		activity.visual_data_status+=" · Values without a reading use authored defaults"

static func view(activity: Dictionary,suspended := false,include_scene := true) -> Dictionary:
	var model: RefCounted=activity.get("visual_playback")
	if model==null or model.scene.is_empty():return {}
	var state: Dictionary={"time":model.clock,"playing":model.playing,"speed":model.speed,"highlight":model.highlight,"revision":model.revision,"seek_revision":model.seek_revision}
	if include_scene:state.scene=model.scene
	state.live_parameters=model.live_parameters
	state.live_series=model.live_series
	state.surface=activity.get("visual_surface","board")
	state.data_status=activity.get("visual_data_status","")
	state.playing=state.playing and not suspended
	return state
