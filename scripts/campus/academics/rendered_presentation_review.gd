extends RefCounted
## Capture the production slide and spatial renderer, never the desktop or the
## player's surroundings. Authored windows are exact; untimed speech estimates
## are explicitly representative previews, not measured narration durations.
const Slide=preload("res://scripts/campus/academics/educational_slide.gd")
const Renderer=preload("res://scripts/campus/academics/educational_slide_renderer.gd")
const Playback=preload("res://scripts/procedural_animation/playback.gd")
const FRAME_SIZE:=Vector2i(800,350)
const MAX_FRAMES:=6
const MAX_JPEG_BYTES:=262144

static func capture(host: Node,spec: Dictionary,guard: Callable) -> Dictionary:
	if not is_instance_valid(host) or not host.is_inside_tree() or DisplayServer.get_name()=="headless":
		return {"status":"renderer_unavailable"}
	if not guard.is_valid() or not guard.call():return {"status":"cancelled"}
	var source:=spec.duplicate(true)
	source.prepared_direct=true
	var document:=Slide.compile(source,0)
	if not document.get("ok",false) or document.get("beats",[]).is_empty():return {"status":"invalid_presentation"}
	var players: Dictionary={}
	for element: Dictionary in document.elements:
		if element.kind!="animation":continue
		var player:=Playback.new()
		if not player.load_scene(element.scene):return {"status":"invalid_scene"}
		player.playing=false
		players[element.id]=player
	if players.is_empty():return {"status":"no_animation"}
	var tree:=host.get_tree()
	var viewport:=SubViewport.new()
	viewport.size=FRAME_SIZE
	viewport.disable_3d=true
	viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	host.add_child(viewport)
	var renderer:=Renderer.new()
	viewport.add_child(renderer)
	renderer.scale=Vector2(.5,.5)
	var samples: Array=[]
	var sheet:=Image.create_empty(FRAME_SIZE.x*2,FRAME_SIZE.y*3,false,Image.FORMAT_RGB8)
	sheet.fill(Color("0b2030"))
	var beats: Array=document.beats
	# Include the initial state, final state, and distributed intermediate
	# states. Replay every preceding command even if its frame isn't sampled.
	var wanted: Array[int]=[]
	var slots:=beats.size()*3
	for i in mini(MAX_FRAMES,slots):
		var index:=roundi(float(i)*float(slots-1)/float(maxi(1,mini(MAX_FRAMES,slots)-1)))
		if index not in wanted:wanted.append(index)
	var failure:=""
	for i in beats.size():
		if not guard.is_valid() or not guard.call():failure="cancelled";break
		var beat: Dictionary=beats[i]
		var current:=Slide.apply_beat(document,i)
		for action: Dictionary in beat.get("animation_commands",[]):
			var player: RefCounted=players.get(str(action.get("target","")))
			if player==null or not player.command(action.command):failure="invalid_command";break
		if not failure.is_empty():break
		var windows: Dictionary=beat.get("animation_windows",{})
		var approximate:=clampf(float(str(beat.get("narration","")).length())*.065,1.,20.)
		for frame in 3:
			if not guard.is_valid() or not guard.call():failure="cancelled";break
			var fraction:=float(frame)*.5
			for id in players:
				var player: RefCounted=players[id]
				if windows.has(id):
					var interval: Array=windows[id]
					player.seek(lerpf(float(interval[0]),float(interval[1]),fraction))
				elif frame>0 and player.playing:player.advance(approximate*.5)
			if i*3+frame not in wanted:continue
			var states: Dictionary={}
			for id in players:
				var state: Dictionary=players[id].snapshot()
				state.playing=false
				for focus in beat.get("focus_ids",[]):
					var parts:=str(focus).split(".",false,1)
					if parts.size()==2 and parts[0]==id:state.highlight=parts[1];break
				states[id]=state
			current.animation_states=states
			current.presentation_revision=i+1
			renderer.configure(current)
			# Two frames also give nested native 3D viewports time to render.
			await tree.process_frame
			await tree.process_frame
			await tree.process_frame
			if not guard.is_valid() or not guard.call():failure="cancelled";break
			var image:=viewport.get_texture().get_image()
			if image==null or image.is_empty():failure="frame_read_failed";break
			image.convert(Image.FORMAT_RGB8)
			var index:=samples.size()
			sheet.blit_rect(image,Rect2i(Vector2i.ZERO,FRAME_SIZE),Vector2i((index%2)*FRAME_SIZE.x,floori(float(index)/2.)*FRAME_SIZE.y))
			var clocks: Dictionary={}
			for id in states:clocks[id]=states[id].time
			var projections: Dictionary={}
			for element_id in renderer.animation_views:
				var canvas: Control=renderer.animation_views[element_id]
				if not canvas.is_visible_in_tree():continue
				for region_id in canvas.spatial_views:
					var region: Dictionary=canvas.player.objects[region_id]
					if not canvas.player.visible_at_time(region) or float(canvas.player.object_pose(region).alpha)<.15:continue
					var evidence: Dictionary=canvas.spatial_views[region_id].framing_evidence()
					if evidence.tested>0 and (not evidence.outside.is_empty() or not evidence.clipped.is_empty()):
						projections[str(element_id)+"."+str(region_id)]=evidence
			var sample: Dictionary={"frame":index+1,"beat":str(beat.get("id",i)),"fraction":fraction,"scene_times":clocks,"timing":"authored_window_or_representative_untimed_estimate"}
			if not projections.is_empty():sample.camera_bounds=projections
			samples.append(sample)
		if not failure.is_empty():break
	viewport.queue_free()
	if not failure.is_empty():return {"status":failure}
	if samples.is_empty():return {"status":"no_frames"}
	# Remove unused rows; avoid wasting image tokens on empty cells.
	sheet=sheet.get_region(Rect2i(0,0,FRAME_SIZE.x*2,ceili(float(samples.size())/2.)*FRAME_SIZE.y))
	var jpeg:=sheet.save_jpg_to_buffer(.82)
	if jpeg.size()>MAX_JPEG_BYTES:jpeg=sheet.save_jpg_to_buffer(.6)
	if jpeg.size()>MAX_JPEG_BYTES:return {"status":"image_budget_exceeded"}
	return {"status":"captured","jpeg":jpeg,"samples":samples}
