extends RefCounted
## Isolated production-renderer evidence for bounded vision review and local
## debug packages. No desktop capture, audio, provider calls or live seeks.
const Slide=preload("res://scripts/campus/academics/educational_slide.gd")
const Renderer=preload("res://scripts/campus/academics/educational_slide_renderer.gd")
const Playback=preload("res://scripts/procedural_animation/playback.gd")
const Evidence=preload("res://scripts/campus/academics/presentation_evidence.gd")
const FRAME_SIZE:=Vector2i(800,350)
const MAX_FRAMES:=8
const MAX_JPEG_BYTES:=524288
const MAX_CAPTURE_BYTES:=48*1024*1024

static func sample_plan(document: Dictionary,options: Dictionary={}) -> Dictionary:
	return Evidence.sample_plan(document,options)

static func _current(guard: Callable) -> bool:
	return guard.is_valid() and bool(guard.call())

static func capture(host: Node,spec: Dictionary,guard: Callable,options: Dictionary={}) -> Dictionary:
	if not is_instance_valid(host) or not host.is_inside_tree() or DisplayServer.get_name()=="headless":return {"status":"renderer_unavailable","rendered_review":false}
	if not _current(guard):return {"status":"cancelled","rendered_review":false}
	var source:=spec.duplicate(true);source.prepared_direct=true
	var document: Dictionary=options.get("document",{})
	if document.is_empty():document=Slide.compile(source,0)
	else:document=document.duplicate(true)
	if not document.get("ok",false) or document.get("beats",[]).is_empty():return {"status":"invalid_presentation","errors":document.get("errors",[]),"rendered_review":false}
	var players: Dictionary={}
	for element: Dictionary in document.elements:
		if element.kind!="animation":continue
		var player:=Playback.new()
		if not player.load_scene(element.scene):return {"status":"invalid_scene","scene":str(element.id),"rendered_review":false}
		player.playing=false;players[element.id]=player
	if players.is_empty():return {"status":"no_animation","rendered_review":false}
	var requested_size: Variant=options.get("frame_size",FRAME_SIZE)
	var frame_size:=FRAME_SIZE
	if requested_size is Vector2i:frame_size=requested_size
	elif requested_size is Vector2:frame_size=Vector2i(requested_size)
	elif requested_size is Array and requested_size.size()==2:frame_size=Vector2i(int(requested_size[0]),int(requested_size[1]))
	frame_size=Vector2i(clampi(frame_size.x,320,1600),clampi(frame_size.y,140,700))
	var plan:=Evidence.sample_plan(document,options)
	var tree:=host.get_tree()
	var viewport:=SubViewport.new();viewport.size=frame_size;viewport.disable_3d=true;viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	host.add_child(viewport)
	var renderer:=Renderer.new();viewport.add_child(renderer)
	renderer.scale=Vector2(float(frame_size.x)/1600.,float(frame_size.y)/700.)
	var samples: Array=[]
	var frames: Array=[]
	var images: Array[Image]=[]
	var motion_samples: Array=[]
	var byte_count:=0
	var failure:=""
	var omissions: Array=[]
	var beats: Array=document.beats
	for i in beats.size():
		if not _current(guard):failure="cancelled";break
		var beat: Dictionary=beats[i]
		var current:=Slide.apply_beat(document,i)
		for action: Dictionary in beat.get("animation_commands",[]):
			var player: RefCounted=players.get(str(action.get("target","")))
			if player==null or not player.command(action.command):failure="invalid_command";break
		if not failure.is_empty():break
		var windows: Dictionary=beat.get("animation_windows",{})
		var starts: Dictionary={}
		for id in players:starts[id]={"clock":players[id].clock,"playing":players[id].playing,"speed":players[id].speed}
		var slot: Dictionary=plan.timeline[i]
		for point: Dictionary in Evidence.samples_for_beat(i,plan,options):
			if not _current(guard):failure="cancelled";break
			var fraction:=float(point.fraction)
			var elapsed:=float(point.neutral_offset)
			var neutral_time:=float(slot.start)+elapsed
			var active_elapsed:=float(slot.spoken_duration)*fraction
			var demonstration_time:=float(slot.demonstration_start)+active_elapsed
			for id in players:
				var player: RefCounted=players[id]
				var scene_time:=float(starts[id].clock)
				if windows.has(id):
					scene_time=lerpf(float(windows[id][0]),float(windows[id][1]),fraction)
					# The next cue owns its reveal boundary. Capture the last
					# state inside this cue, including short pre-boundary holds,
					# so its narration cannot be paired with the following view.
					if fraction==1. and i+1<beats.size():scene_time=maxf(float(windows[id][0]),scene_time-.01)
				elif starts[id].playing:scene_time+=active_elapsed*float(starts[id].speed)
				player.seek(scene_time,demonstration_time)
			var evidence:=Evidence.sample(players,current,beat,neutral_time/float(plan.playback_rate),frame_size)
			evidence.neutral_timeline_seconds=neutral_time
			evidence.active_demonstration_seconds=demonstration_time
			motion_samples.append(evidence)
			var selected: Array=plan.frames.filter(func(frame):return int(frame.beat_index)==i and absf(float(frame.neutral_offset)-elapsed)<.000001)
			if selected.is_empty():
				if motion_samples.size()%16==0:await tree.process_frame
				continue
			var states: Dictionary={}
			for id in players:
				var state: Dictionary=players[id].snapshot();state.playing=false
				for focus in beat.get("focus_ids",[]):
					var parts:=str(focus).split(".",false,1)
					if parts.size()==2 and parts[0]==id:state.highlight=parts[1];break
				states[id]=state
			current.animation_states=states;current.presentation_revision=i+1
			renderer.configure(current)
			# Nested native 3D viewports need their own render turn as well.
			for tick in 3:await tree.process_frame
			if not _current(guard):failure="cancelled";break
			var image:=viewport.get_texture().get_image()
			if image==null or image.is_empty():failure="frame_read_failed";break
			image.convert(Image.FORMAT_RGB8)
			var frame_number:=samples.size()+1
			var metadata: Dictionary={"frame":frame_number,"scene_id":str(options.get("scene_id",document.get("id",document.get("title","")))),"beat":str(beat.get("id",i)),"beat_index":i,"fraction":fraction,"presentation_seconds":evidence.presentation_seconds,"neutral_timeline_seconds":neutral_time,"scene_times":evidence.scene_times,"parameters":evidence.parameters,"narration":str(beat.get("narration","")),"validation_status":str(options.get("validation_status","awaiting_review")),"capture_resolution":[frame_size.x,frame_size.y],"capture_source":"isolated_production_renderer","timing":str(plan.timing_source),"selection_reasons":selected[0].reasons,"visible_objects":[],"label_overlaps":evidence.label_overlaps,"clipped_objects":evidence.clipped_objects}
			metadata.focus_ids=beat.get("focus_ids",[]).duplicate()
			metadata.simulation_times=evidence.simulation_times;metadata.derived_values=evidence.derived_values;metadata.numeric_errors=evidence.numeric_errors;metadata.arrow_label_overlaps=evidence.arrow_label_overlaps
			metadata.graph_label_overlaps=evidence.graph_label_overlaps;metadata.layout_issues=evidence.layout_issues;metadata.generated_annotations=evidence.generated_annotations
			for id in evidence.objects:
				if evidence.objects[id].visible:metadata.visible_objects.append(id)
			var spatial: Dictionary={}
			var projections: Dictionary={}
			for element_id in renderer.animation_views:
				var canvas: Control=renderer.animation_views[element_id]
				if not canvas.is_visible_in_tree():continue
				for region_id in canvas.spatial_views:
					var region: Dictionary=canvas.player.objects[region_id]
					if not canvas.player.visible_at_time(region) or float(canvas.player.object_pose(region).alpha)<.15:continue
					var state: Dictionary=canvas.spatial_views[region_id].state_evidence()
					var entry: Dictionary=evidence.objects.get(str(element_id)+"."+str(region_id),{})
					if not entry.get("visible",false):continue
					if entry.has("region_transform"):
						var numbers: Array=entry.region_transform
						var mapping:=Transform2D(Vector2(numbers[0],numbers[1]),Vector2(numbers[2],numbers[3]),Vector2(numbers[4],numbers[5]))
						var gain:=Vector2(entry.region_size[0],entry.region_size[1])/Vector2(state.viewport_size[0],state.viewport_size[1])
						for node: Dictionary in state.nodes.values():
							if node.has("position_region_pixels"):
								var pixel:=mapping*(Vector2(node.position_region_pixels[0],node.position_region_pixels[1])*gain)
								node.position_pixels=[pixel.x,pixel.y]
					spatial[str(element_id)+"."+str(region_id)]=state
					if int(state.framing.tested)>0 and (not state.framing.outside.is_empty() or not state.framing.clipped.is_empty()):projections[str(element_id)+"."+str(region_id)]=state.framing
			if not spatial.is_empty():metadata.spatial=spatial;evidence.spatial=spatial
			if not projections.is_empty():metadata.camera_bounds=projections
			var jpeg:=image.save_jpg_to_buffer(.9)
			if byte_count+jpeg.size()>MAX_CAPTURE_BYTES:
				omissions.append({"kind":"frame","frame":frame_number,"reason":"capture_byte_budget"});continue
			byte_count+=jpeg.size()
			samples.append(metadata);images.append(image)
			if options.get("include_frames",false):frames.append({"name":"frame_%04d.jpg"%frame_number,"metadata":metadata,"jpeg":jpeg})
			var progress: Variant=options.get("progress")
			if progress is Callable and progress.is_valid():progress.call({"phase":"capturing_frames","completed":samples.size(),"total":plan.frames.size()})
		if not failure.is_empty():break
	viewport.queue_free()
	if not failure.is_empty():return {"status":failure,"rendered_review":false,"samples":samples,"omissions":omissions}
	if samples.is_empty():return {"status":"no_frames","rendered_review":false,"omissions":omissions}
	var sheets: Array=[]
	var per_sheet:=6 if options.get("include_frames",false) else MAX_FRAMES
	for start in range(0,images.size(),per_sheet):
		if not _current(guard):return {"status":"cancelled","rendered_review":false}
		var sheet:=await _contact_sheet(host,images.slice(start,start+per_sheet),samples.slice(start,start+per_sheet),guard)
		if sheet==null or sheet.is_empty():return {"status":"cancelled" if not _current(guard) else "contact_sheet_failed","rendered_review":false}
		var jpeg:=sheet.save_jpg_to_buffer(.8)
		var jpeg_limit:=clampi(int(options.get("max_jpeg_bytes",MAX_JPEG_BYTES)),16384,MAX_JPEG_BYTES)
		if not options.get("include_frames",false):
			if jpeg.size()>jpeg_limit:jpeg=sheet.save_jpg_to_buffer(.56)
			# Live animation review uses a tighter transport cap than debug
			# export. Preserve resolution and all frames; lower JPEG quality
			# only when necessary instead of silently dropping image review.
			if options.has("max_jpeg_bytes"):
				for quality in [.42,.30,.22]:
					if jpeg.size()<=jpeg_limit:break
					jpeg=sheet.save_jpg_to_buffer(quality)
			if jpeg.size()>jpeg_limit:return {"status":"image_budget_exceeded","rendered_review":false,"samples":samples,"image_bytes":jpeg.size()}
		sheets.append({"name":"contact_sheet_%02d.jpg"%(sheets.size()+1),"jpeg":jpeg,"first_frame":start+1,"last_frame":mini(images.size(),start+per_sheet),"resolution":[sheet.get_width(),sheet.get_height()]})
	var analysis:=Evidence.summarize(motion_samples)
	analysis.samples=motion_samples;analysis.timing_source=plan.timing_source;analysis.playback_rate=plan.playback_rate
	analysis.simulation_clock="Active neutral narration/demonstration seconds; deliberate inspection holds are excluded."
	return {"status":"captured","rendered_review":true,"jpeg":sheets[0].jpeg,"samples":samples,"frames":frames,"contact_sheets":sheets,"motion_analysis":analysis,"timeline":plan.timeline,"frame_selection":plan,"omissions":omissions,"capture_bytes":byte_count}

## The full candidate already contains narration, object geometry and
## formulas. Send a compact frame-to-beat map rather than repeating every
## visible object and its detailed state eight times. Debug data stays intact.
static func provider_evidence(visual: Dictionary,minimal: bool=false) -> Dictionary:
	var frames: Array=[]
	for sample: Dictionary in visual.get("samples",[]):
		var frame: Dictionary={"frame":sample.get("frame",0),"beat":sample.get("beat",""),"fraction":snappedf(float(sample.get("fraction",0)),.001)}
		var visible: Array=sample.get("visible_objects",[]).filter(func(id):return id is String and "::" not in id)
		# Include the actually visible focus first. Never cite a hidden
		# requested focus or let a long set of decorative IDs crowd it out.
		var relevant: Array=[]
		for id in sample.get("focus_ids",[]):
			if id in visible and id not in relevant:relevant.append(id)
		for id in visible:
			if id not in relevant:relevant.append(id)
		frame.visible_objects=relevant.slice(0,6 if minimal else 16)
		if visible.size()>frame.visible_objects.size():frame.omitted_visible_objects=visible.size()-frame.visible_objects.size()
		for key in ["scene_times","simulation_times"]:
			if minimal and key=="simulation_times":continue
			var times: Dictionary={}
			for id in sample.get(key,{}):times[id]=snappedf(float(sample[key][id]),.001)
			if not times.is_empty():frame[key]=times
		if not minimal:
			for key in ["label_overlaps","arrow_label_overlaps","graph_label_overlaps","layout_issues","clipped_objects","camera_bounds"]:
				if sample.has(key) and not sample[key].is_empty():frame[key]=sample[key]
			var numeric: Dictionary={}
			for id in sample.get("numeric_errors",{}):
				if not sample.numeric_errors[id].is_empty():numeric[id]=sample.numeric_errors[id]
			if not numeric.is_empty():frame.numeric_errors=numeric
		frames.append(frame)
	var source: Dictionary=visual.get("motion_analysis",{})
	var motion: Dictionary={"sample_count":source.get("sample_count",0),"timing_source":source.get("timing_source","representative_estimate"),"limits":"Finite samples, not proof; travel tracks visible ink features and includes camera motion. origin_travel_px separates object translation. State changes do not imply physical travel; intentional holds are allowed."}
	if not minimal:
		var objects: Dictionary={}
		var omitted:=0
		for field in ["objects","spatial_objects"]:
			for id in source.get(field,{}):
				var metric: Dictionary=source[field][id]
				var distance:=float(metric.get("distance_pixels",0.))
				var rotation:=float(metric.get("max_rotation_degrees_per_second",0.))
				var changes:=int(metric.get("value_changes",0))+int(metric.get("polarity_changes",0))+int(metric.get("text_changes",0))
				if distance<.5 and rotation<.1 and changes==0:continue
				if objects.size()>=16:omitted+=1;continue
				objects[id]={"travel_px":snappedf(distance,.1),"origin_travel_px":snappedf(float(metric.get("origin_distance_pixels",distance)),.1),"motion_channels":metric.get("motion_channels",[]),"max_px_s":snappedf(float(metric.get("max_speed_pixels_per_second",0.)),.1),"reversals":metric.get("direction_changes",0),"max_deg_s":snappedf(rotation,.1)}
				for key in ["value_changes","polarity_changes","text_changes"]:
					if int(metric.get(key,0))>0:objects[id][key]=metric[key]
		motion.moving_objects=objects
		motion.omitted_moving_objects=omitted
		motion.events=source.get("events",[]).slice(0,8)
	return {"frames":frames,"motion":motion,"full_evidence_retained_locally":true}

static func _contact_sheet(host: Node,images: Array,samples: Array,guard: Callable) -> Image:
	const THUMB:=Vector2i(800,350)
	const CAPTION_HEIGHT:=112
	var rows:=ceili(float(images.size())/2.)
	var viewport:=SubViewport.new();viewport.size=Vector2i(THUMB.x*2,(THUMB.y+CAPTION_HEIGHT)*rows);viewport.disable_3d=true;viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	host.add_child(viewport)
	var background:=ColorRect.new();background.color=Color("0b2030");background.size=Vector2(viewport.size);viewport.add_child(background)
	for index in images.size():
		var position:=Vector2((index%2)*THUMB.x,floori(float(index)/2.)*(THUMB.y+CAPTION_HEIGHT))
		var picture:=TextureRect.new();picture.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;picture.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		picture.texture=ImageTexture.create_from_image(images[index]);picture.position=position;picture.size=Vector2(THUMB);viewport.add_child(picture)
		var sample: Dictionary=samples[index]
		var caption:=Label.new();caption.position=position+Vector2(12.,THUMB.y+4.);caption.size=Vector2(THUMB.x-24.,CAPTION_HEIGHT-8.)
		caption.add_theme_font_size_override("font_size",20);caption.add_theme_color_override("font_color",Color("e2edf4"));caption.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;caption.clip_text=true
		var narration:=str(sample.narration)
		caption.text="#%d · %.2f s · %s · %s\n%s"%[int(sample.frame),float(sample.presentation_seconds),str(sample.beat),str(sample.validation_status),narration.left(180)+("… (excerpt; full text in metadata)" if narration.length()>180 else "")]
		viewport.add_child(caption)
	for tick in 3:await host.get_tree().process_frame
	var image: Image=viewport.get_texture().get_image() if _current(guard) else null
	viewport.queue_free()
	if image!=null and not image.is_empty():image.convert(Image.FORMAT_RGB8)
	return image
