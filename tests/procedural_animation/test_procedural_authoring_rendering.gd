extends SceneTree
## Native proof for test-authored compact plans. No provider calls, voice,
## factual approval or live-model generation performance is implied.
const Examples=preload("res://tests/procedural_animation/construction_examples.gd")
const Document=preload("res://scripts/procedural_animation/document.gd")
const Construction=preload("res://scripts/procedural_animation/construction.gd")
const Playback=preload("res://scripts/procedural_animation/playback.gd")
const Canvas=preload("res://scripts/procedural_animation/canvas.gd")
const Graph=preload("res://scripts/procedural_animation/graph_geometry.gd")
const VisualLayout=preload("res://scripts/procedural_animation/visual_layout.gd")
var checks: int=0
var failures: Array[String]=[]

func _initialize() -> void:call_deferred("run")
func check(condition: bool,message: String) -> void:
	checks+=1
	if not condition:failures.append(message);push_error(message)

func save_json(path: String,value: Variant) -> bool:
	var file:=FileAccess.open(path,FileAccess.WRITE)
	if file==null:return false
	file.store_string(JSON.stringify(value,"\t"));file.close()
	return true

func median(values: Array) -> float:
	var sorted: Array=values.duplicate();sorted.sort()
	if sorted.is_empty():return -1.
	return float(sorted[sorted.size()/2]) if sorted.size()%2==1 else (float(sorted[sorted.size()/2-1])+float(sorted[sorted.size()/2]))*.5

func benchmark_child(path: String) -> void:
	var source: Variant=JSON.parse_string(FileAccess.get_file_as_string(path))
	var start: int=Time.get_ticks_usec()
	var compiled: Dictionary=Document.compile(source)
	var elapsed: float=float(Time.get_ticks_usec()-start)/1000.
	print("CONSTRUCTION_COMPILE_SAMPLE "+JSON.stringify({"ok":compiled.ok,"milliseconds":elapsed,"objects":compiled.get("scene",{}).get("objects",[]).size(),"error":compiled.get("error","")}))
	quit(0 if compiled.ok else 1)

func cold_samples(path: String) -> Array:
	var result: Array=[]
	for repetition in 3:
		var output: Array=[]
		var code: int=OS.execute(OS.get_executable_path(),["--headless","--path",ProjectSettings.globalize_path("res://"),"--script","res://tests/procedural_animation/test_procedural_authoring_rendering.gd","--","--benchmark-path="+path],output,true)
		var found: Dictionary={}
		for chunk in output:
			for line in str(chunk).split("\n"):
				if line.begins_with("CONSTRUCTION_COMPILE_SAMPLE "):
					var data: Variant=JSON.parse_string(line.trim_prefix("CONSTRUCTION_COMPILE_SAMPLE "))
					if data is Dictionary:found=data
		check(code==0 and found.get("ok",false),"Fresh-process compile succeeds for "+path.get_file()+" sample "+str(repetition))
		if found.get("ok",false):result.append(float(found.milliseconds))
	return result

func warm_samples(source: Dictionary) -> Array:
	var result: Array=[]
	for repetition in 7:
		var start: int=Time.get_ticks_usec()
		var compiled: Dictionary=Document.compile(source)
		var elapsed: float=float(Time.get_ticks_usec()-start)/1000.
		check(compiled.ok,"Repeated full compiler accepts the same authored scene")
		result.append(elapsed)
	return result

func color_count(frame: Image,point: Vector2,radius: int,kind: String) -> int:
	var result: int=0
	for y in range(maxi(0,roundi(point.y)-radius),mini(frame.get_height(),roundi(point.y)+radius+1)):
		for x in range(maxi(0,roundi(point.x)-radius),mini(frame.get_width(),roundi(point.x)+radius+1)):
			var color: Color=frame.get_pixel(x,y)
			if kind=="marker" and color.r>.8 and color.g<.7 and color.b<.7:result+=1
			elif kind=="current" and color.r<.4 and color.g>.7 and color.b>.55:result+=1
			elif kind=="pin" and color.r>.65 and color.g>.7 and color.b>.75:result+=1
			elif kind=="wire" and color.r>.45 and color.g>.6 and color.b>.65:result+=1
	return result

func sampled_state(name: String,player: RefCounted,at: float) -> Dictionary:
	var result: Dictionary={"scene_time":at,"simulation_time":player.simulation_time}
	var cursor: Vector2=player.graph_cursor(player.objects.plot)
	result.graph_cursor=[cursor.x,cursor.y]
	match name:
		"instrument":
			var elapsed: float=clampf(at-1.,0.,7.)
			var angle: float=7.*exp(-.18*elapsed)*sin(TAU*elapsed/1.4)
			var tine: Dictionary=player.objects.inst_reeds_4_tine
			var pin: Dictionary=player.objects.inst_pins_4_head
			var physical: Transform2D=player.object_pose(tine,false).transform
			var pin_pose: Transform2D=player.object_pose(pin,false).transform
			var expected_tip:=Vector2(-142.*sin(deg_to_rad(angle)),-48.+142.*cos(deg_to_rad(angle)))
			var actual_tip: Vector2=physical*Vector2(0.,142.)
			check(physical.origin.distance_to(pin_pose.origin)<.000001,"Tine pivots stay mechanically attached to fixed pins")
			check(actual_tip.distance_to(expected_tip)<.0001,"Free tip follows independently calculated pivot rotation")
			check(absf(cursor.y-angle)<.00001,"Instrument graph uses the same independently checked angle")
			result.angle=angle;result.pivot=[physical.origin.x,physical.origin.y];result.tip=[actual_tip.x,actual_tip.y]
		"mathematics":
			var amount: float=.5-.5*cos(PI*clampf(at,0.,6.)/6.)
			var sx: float=1.+.6*amount
			var sy: float=1.-.6*amount
			var shear: float=.55*amount
			# Remove the known presentation-only layout transform when comparing
			# physical units; renderer pixels below retain that actual transform.
			var basis1: Dictionary=player.objects.plane_e1
			var basis2: Dictionary=player.objects.plane_e2
			var e1: Vector2=player.object_pose(basis1,false).transform.basis_xform(Vector2(player.property(basis1,"width"),player.property(basis1,"height")))
			var e2: Vector2=player.object_pose(basis2,false).transform.basis_xform(Vector2(player.property(basis2,"width"),player.property(basis2,"height")))
			var measured_area: float=-e1.cross(e2)/1600.
			check(e1.distance_to(Vector2(40.*sx,0.))<.0001 and e2.distance_to(Vector2(40.*shear,-40.*sy))<.0001,"Actual transformed basis vectors match the matrix")
			check(absf(measured_area-sx*sy)<.000001 and absf(cursor.y-measured_area)<.000001,"Cross product, determinant graph and geometry agree")
			check(absf(player.property(player.objects.reading,"value")-measured_area)<.000001,"Area readout agrees with independent geometric area")
			result.matrix=[[sx,shear],[0.,sy]];result.measured_area=measured_area
		"circuit":
			var omega: float=TAU*50.
			var reactance: float=omega*.12-1./(omega*.00005)
			var phase: float=atan2(reactance,40.)
			var expected: float=120./sqrt(40.*40.+reactance*reactance)*sin(omega*at*.005-phase)
			var supply: float=120.*sin(omega*at*.005)
			check(absf(cursor.x-at*.005)<.000001 and absf(cursor.y-expected)<.00001,"Slowed current cursor preserves the independently calculated physical50Hz waveform")
			var arrow: Dictionary=player.objects.loop_arrow
			var vector: Vector2=player.object_pose(arrow,false).transform.basis_xform(Vector2(player.property(arrow,"width"),player.property(arrow,"height")))
			check(absf(vector.x-34.*expected)<.00001,"Current arrow has independently calculated sign and magnitude")
			check(absf(player.property(player.objects.sum,"value")-supply)<.00001,"Actual voltage readout satisfies Kirchhoff voltage sum")
			for id in ["loop_left","loop_top","loop_right","loop_return"]:
				var object: Dictionary=player.objects[id]
				var geometry: Dictionary=player.path_geometry(id,false)
				var transform: Transform2D=player.object_pose(object,false).transform
				for endpoint in [["from",0],["to",geometry.points.size()-1]]:
					var reference: Dictionary=object.connection[endpoint[0]]
					var target: Dictionary=player.objects[reference.object]
					var socket: Vector2=player.object_pose(target,false).transform*player.socket_local(target,str(reference.socket))
					check((transform*geometry.points[endpoint[1]]).distance_to(socket)<.00001,"Compiled circuit wire reaches actual "+id+" terminal "+endpoint[0])
			result.current=expected;result.supply=supply;result.phase=phase
	return result

func native_pixels(name: String,canvas: Control,frame: Image,state: Dictionary) -> Dictionary:
	var player: RefCounted=canvas.player
	var transform: Transform2D=canvas.artwork.get_global_transform()*player.camera_transform()
	var pixels: Dictionary={}
	var graph: Dictionary=player.objects.plot
	if float(player.object_pose(graph).alpha)>.9:
		var local_graph: Dictionary=graph.duplicate(true);local_graph.x=0.;local_graph.y=0.
		var cursor:=Vector2(float(state.graph_cursor[0]),float(state.graph_cursor[1]))
		var point: Vector2=transform*player.object_pose(graph).transform*Graph.point(local_graph,cursor)
		pixels.marker=color_count(frame,point,8,"marker")
		check(pixels.marker>=4,"Native graph marker pixels occur at independently checked coordinates")
	if name=="instrument":
		var pin: Vector2=transform*player.object_pose(player.objects.inst_pins_4_head).transform.origin
		pixels.pin=color_count(frame,pin,6,"pin")
		check(pixels.pin>=3,"The actual fixed pivot is visibly rendered")
	elif name=="circuit":
		var arrow: Dictionary=player.objects.loop_arrow
		var endpoint: Vector2=transform*player.object_pose(arrow).transform*Vector2(34.*float(state.current),0.)
		pixels.arrow=color_count(frame,endpoint,6,"current")
		check(pixels.arrow>=3,"Actual arrowhead pixels point in the calculated current direction")
		var source: Dictionary=player.objects.loop_source
		var terminal: Vector2=transform*player.object_pose(source).transform*player.socket_local(source,"terminal_b")
		pixels.terminal=color_count(frame,terminal,5,"wire")
		check(pixels.terminal>=3,"Actual return wire contacts the source terminal")
	return pixels

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--benchmark-path="):
			benchmark_child(arg.trim_prefix("--benchmark-path="));return
	create_timer(170.).timeout.connect(func():quit(1))
	var native: bool=DisplayServer.get_name()!="headless" and OS.get_environment("LABVOLT_CAPTURE_VISUALS")=="1"
	if OS.get_environment("LABVOLT_CAPTURE_VISUALS")=="1":check(native,"Requested verification uses a real native renderer")
	var output: String=OS.get_environment("LABVOLT_GEOMETRY_OUTPUT")
	if output.is_empty():output=ProjectSettings.globalize_path("user://procedural-authoring-verification")
	check(DirAccess.make_dir_recursive_absolute(output)==OK,"Evidence destination is writable")
	var cases: Array=Examples.cases()
	var records: Array=[]
	var all_frames: Array=[]
	for entry in cases:
		var name: String=entry.name
		var spec: Dictionary=entry.scene
		var before: String=JSON.stringify(spec)
		var first_started: int=Time.get_ticks_usec()
		var compiled: Dictionary=Document.compile(spec)
		var first_ms: float=float(Time.get_ticks_usec()-first_started)/1000.
		check(compiled.ok,name+" compact example compiles through production engine: "+str(compiled.get("error","")))
		if not compiled.ok:continue
		check(JSON.stringify(spec)==before,name+" authoring remains unchanged")
		var numeric: Dictionary=Document.numerical_report(spec)
		check(numeric.ok,name+" passes actual numeric/relationship checks: "+JSON.stringify(numeric.get("issues",[])))
		var layout: Dictionary=VisualLayout.report(compiled.scene)
		check(layout.ok,name+" passes sampled readability/layout checks: "+JSON.stringify(layout.get("issues",[])))
		var record: Dictionary={"name":name,"authorship":"test-authored; not AI generated","construction":compiled.construction_metrics,"canonical_bytes":JSON.stringify(compiled.scene).to_utf8_buffer().size(),"canonical_objects":compiled.scene.objects.size(),"first_compile_ms":first_ms,"numeric":numeric,"layout":layout,"frames":[]}
		var source_path: String=output.path_join(name+"-source.json")
		var canonical_path: String=output.path_join(name+"-canonical.json")
		check(save_json(source_path,spec) and save_json(canonical_path,compiled.scene),"Both actual authoring representations saved")
		var cold_source: Array=cold_samples(source_path)
		var cold_canonical: Array=cold_samples(canonical_path)
		var warm_source: Array=warm_samples(spec)
		var warm_canonical: Array=warm_samples(compiled.scene)
		record.benchmark={"scope":"full Document.compile only, excluding process startup and file/JSON parsing; fresh process=first call, warm=same process repeated calls; no persistent construction cache or provider calls","cold_samples_per_representation":3,"warm_samples_per_representation":7,"compact_cold_ms":cold_source,"explicit_cold_ms":cold_canonical,"compact_warm_ms":warm_source,"explicit_warm_ms":warm_canonical,"compact_cold_median_ms":median(cold_source),"explicit_cold_median_ms":median(cold_canonical),"compact_warm_median_ms":median(warm_source),"explicit_warm_median_ms":median(warm_canonical)}
		var player:=Playback.new();check(player.load_scene(spec),name+" loads into real playback");player.playing=false
		var viewport:=SubViewport.new();viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS;root.add_child(viewport)
		var canvas:=Canvas.new();canvas.show_progress=false;viewport.add_child(canvas)
		var case_frames: Array=[]
		for dimensions in [Vector2i(960,520),Vector2i(1280,720)]:
			viewport.size=dimensions;canvas.size=Vector2(dimensions)
			for at in entry.times:
				player.seek(float(at));player.playing=false
				var state: Dictionary=sampled_state(name,player,float(at))
				check(canvas.show_checkpoint(name,player.snapshot()),"Canonical scene uses the production canvas")
				if not native:continue
				for tick in 3:await process_frame
				await RenderingServer.frame_post_draw
				var frame: Image=viewport.get_texture().get_image()
				check(not frame.is_empty(),"Native renderer produced "+name+" at "+str(at))
				if frame.is_empty():continue
				var filename: String="%s_%dx%d_t%.2f.png"%[name,dimensions.x,dimensions.y,float(at)]
				check(frame.save_png(output.path_join(filename))==OK,"Native frame saved")
				state.image=filename;state.viewport=[dimensions.x,dimensions.y]
				state.pixel_checks=native_pixels(name,canvas,frame,state)
				record.frames.append(state)
				if dimensions.x==960:case_frames.append(frame);all_frames.append(frame)
		if native and case_frames.size()==4:
			var sheet:=Image.create(1920,1040,false,Image.FORMAT_RGBA8);sheet.fill(Color("0b2030"))
			for index in case_frames.size():sheet.blit_rect(case_frames[index],Rect2i(0,0,960,520),Vector2i(index%2*960,index/2*520))
			check(sheet.save_png(output.path_join(name+"-contact-sheet.png"))==OK,"Native contact sheet saved")
		viewport.queue_free();await process_frame
		print("PROCEDURAL_AUTHORING_CASE "+JSON.stringify({"name":name,"compact_bytes":record.construction.source_bytes,"canonical_bytes":record.canonical_bytes,"objects":record.canonical_objects,"compact_cold_median_ms":record.benchmark.compact_cold_median_ms,"explicit_cold_median_ms":record.benchmark.explicit_cold_median_ms,"compact_warm_median_ms":record.benchmark.compact_warm_median_ms,"explicit_warm_median_ms":record.benchmark.explicit_warm_median_ms,"layout_ok":layout.ok}))
		records.append(record)
	if native and all_frames.size()==12:
		var sheet:=Image.create(2880,1170,false,Image.FORMAT_RGBA8);sheet.fill(Color("0b2030"))
		for index in all_frames.size():
			var thumbnail: Image=all_frames[index].duplicate();thumbnail.resize(720,390,Image.INTERPOLATE_LANCZOS)
			sheet.blit_rect(thumbnail,Rect2i(0,0,720,390),Vector2i(index%4*720,index/4*390))
		check(sheet.save_png(output.path_join("construction-overview.png"))==OK,"Three-domain overview saved")
	check(records.size()==3,"All three different subject domains verified")
	check(save_json(output.path_join("procedural-authoring-evidence.json"),{"native":native,"provider_calls":0,"checks":checks,"failures":failures,"cases":records}),"Structured verification evidence saved")
	print("PROCEDURAL_AUTHORING_RENDERING "+("PASS" if failures.is_empty() else "FAIL")+" native="+str(native)+" checks="+str(checks)+" failures="+JSON.stringify(failures))
	quit(0 if failures.is_empty() else 1)
