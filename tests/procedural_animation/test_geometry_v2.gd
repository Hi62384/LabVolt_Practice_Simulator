extends SceneTree
const Document=preload("res://scripts/procedural_animation/document.gd")
const Player=preload("res://scripts/procedural_animation/playback.gd")
const Canvas=preload("res://scripts/procedural_animation/canvas.gd")
const MotionMath=preload("res://scripts/procedural_animation/motion_math.gd")
var failures: Array[String]=[]
var checks:=0

func _initialize() -> void:call_deferred("run")

func check(condition: bool,message: String) -> void:
	checks+=1
	if not condition:failures.append(message);push_error(message)

## The reported AC cutaway used layer 2 for the opaque wire and layer 4
## for a group of six electron dots. Children omitted their own layer.
## Before group layers propagated, their geometry existed but was overpainted.
static func group_visibility_scene() -> Dictionary:
	var scene: Dictionary={"version":2,"title":"Visible grouped particles","duration":3.,"objects":[
		{"id":"cutaway","type":"round_rect","x":126.,"y":152.,"width":377.,"height":50.,"radius":15.,"layer":2.,"color":"D0E4EE","fill":"123746"},
		{"id":"carriers","type":"group","layer":4.,"tracks":{"alpha":[[0.,0.],[.2,0.],[1.,1.]]},"bindings":{"x":"16*cos(tau*t/3)"}},
		{"id":"nested","type":"group","parent":"carriers","layer":2.},
		{"id":"caption","type":"text","parent":"carriers","text":"Moving particles","x":240.,"y":240.,"font":24.}
	]}
	for index in 6:
		scene.objects.append({"id":"dot_"+str(index),"type":"circle","parent":"carriers","x":168.+57.*index,"y":177.,"radius":8.,"fill":"54E8FF"})
	scene.objects.append({"id":"nested_dot","type":"circle","parent":"nested","layer":-1.,"x":700.,"y":180.,"radius":10.,"fill":"ffc671"})
	return scene

func check_group_visibility() -> void:
	var source:=group_visibility_scene()
	var player:=Player.new()
	check(player.load_scene(source),"Grouped particle visibility regression compiles")
	check(player.draw_layer(player.objects.dot_0)==4. and player.draw_layer(player.objects.nested_dot)==5.,"Child and nested child layers include ancestor offsets")
	check(player.draw_layer(player.objects.caption)==12.,"Foreground label default is relative to its group")
	var ids: Array=player.ordered.map(func(item):return item.id)
	check(ids.find("cutaway")<ids.find("dot_0"),"Grouped particles are painted above the opaque cutaway")
	check(ids.find("dot_0")<ids.find("dot_1"),"Equal inherited layers retain authored order")
	player.seek(0.)
	check(float(player.object_pose(player.objects.dot_0).alpha)==0.,"Group reveal still hides its children at the opening beat")
	player.seek(1.);player.playing=false
	check(float(player.object_pose(player.objects.dot_0).alpha)==1.,"Group reveal makes children fully visible at the narrated beat")
	check(player.diagnostic_sample().objects.any(func(item):return item.id=="dot_0" and item.draw_layer==4.),"Debug evidence records the effective particle layer")
	var focus_canvas:=Canvas.new();root.add_child(focus_canvas);focus_canvas.player=player;focus_canvas.set_focus_ids(["carriers"])
	check(focus_canvas._is_highlighted("dot_0") and focus_canvas._is_highlighted("nested_dot") and not focus_canvas._is_highlighted("cutaway"),"Narrated group focus reaches its visible descendants only")
	focus_canvas.free()
	if OS.get_environment("LABVOLT_CAPTURE_VISUALS")!="1" or DisplayServer.get_name()=="headless":return
	var viewport:=SubViewport.new();viewport.size=Vector2i(960,520);viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var canvas:=Canvas.new();viewport.add_child(canvas);canvas.size=Vector2(960,520);canvas.show_progress=false
	canvas.show_checkpoint("group-visibility",player.snapshot())
	for tick in 3:await process_frame
	await RenderingServer.frame_post_draw
	var image:=viewport.get_texture().get_image()
	check(not image.is_empty(),"Native grouped-particle frame is available")
	if not image.is_empty():
		for index in 6:
			var center: Vector2=player.object_pose(player.objects["dot_"+str(index)]).transform.origin
			var cyan_pixels:=0
			for y in range(roundi(center.y)-4,roundi(center.y)+5):
				for x in range(roundi(center.x)-4,roundi(center.x)+5):
					var pixel:=image.get_pixel(x,y)
					if pixel.g>.65 and pixel.b>.7 and pixel.r<.65:cyan_pixels+=1
			check(cyan_pixels>=60,"Native cutaway visibly contains particle "+str(index+1))
		var destination:=OS.get_environment("LABVOLT_GEOMETRY_OUTPUT")
		if not destination.is_empty():check(image.save_png(destination.path_join("grouped-particles.png"))==OK,"Grouped-particle frame saved")
	viewport.queue_free()

func run() -> void:
	create_timer(40.).timeout.connect(func():quit(1))
	# The renderer and its bounds use this exact geometry, not independent
	# approximations. Verify signed directions, width, shortening and reveal.
	for angle in range(0,360,15):
		var direction:=Vector2.from_angle(deg_to_rad(float(angle)))
		for length in [.5,5.,24.,120.,300.]:
			for width in [.5,3.,12.,40.,80.]:
				var start:=Vector2(12.,-8.)
				var end:=start+direction*float(length)
				var arrow:=MotionMath.arrow_geometry(start,end,float(width))
				var head: PackedVector2Array=arrow.head
				check(head[0].is_equal_approx(end),"Arrow tip remains at exact endpoint")
				check(((head[1]+head[2])*.5).is_equal_approx(arrow.base),"Arrowhead is centered on shaft")
				check(head[1].distance_to(head[2])>float(arrow.stroke),"Arrowhead wider than shaft")
				check((end-arrow.base).dot(direction)>0. and (arrow.base-start).dot(direction)>=-.001,"Shaft base remains on segment")
				check(absf((head[1]-head[2]).dot(direction))<.001,"Head rotates with signed direction")
	check(MotionMath.arrow_geometry(Vector2.ZERO,Vector2.ZERO,40.).is_empty(),"Zero magnitude has no visible arrow")
	var relation_scene: Dictionary={"version":2,"title":"Shared current and waveform","duration":4,"objects":[{"id":"wave","type":"graph","x":30,"y":100,"width":550,"height":300,"function":"sin(u)","x_min":0,"x_max":4,"y_min":-2,"y_max":2,"x_label":"Time (s)","y_label":"Current (A)","legend":"Current","marker":{},"bindings":{"cursor":"t"}},{"id":"reading","type":"value","x":650,"y":200,"width":250,"unit":"A","bindings":{"value":"sin(t)"}},{"id":"direction","type":"arrow","x":750,"y":340,"height":0,"stroke":8,"bindings":{"width":"100*sin(t)"}}],"relations":[{"id":"graph_readout","target":{"object":"reading","channel":"value"},"source":{"object":"wave","channel":"cursor_y"}},{"id":"direction_current","target":{"object":"direction","channel":"width"},"source":{"object":"reading","channel":"value"},"factor":100}]}
	check(Document.quality_report(relation_scene).ok,"Graph, readout and signed vector agree on shared clock")
	var wrong_relation:=relation_scene.duplicate(true)
	wrong_relation.objects[2].bindings.width="-100*sin(t)"
	check(not Document.quality_report(wrong_relation).ok,"Signed vector disagreement rejected from sampled numeric relationship")
	wrong_relation=relation_scene.duplicate(true);wrong_relation.relations[0].source.object="missing"
	check(not Document.compile(wrong_relation).ok,"Nonexistent relation target rejected")
	var source: Dictionary={"version":2,"title":"Shared mechanical geometry","duration":4,"objects":[
		{"id":"frame","type":"group","x":300,"y":260,"bindings":{"rotation":"45*t"}},
		{"id":"beam","type":"round_rect","parent":"frame","width":240,"height":20,"origin":"center","fill":"82c8dc","color":"82c8dc","sockets":{"left":[0,10],"right":[240,10]}},
		{"id":"basket","type":"round_rect","anchor":{"to":"beam","socket":"left","rotate":true},"width":40,"height":30,"pivot":[20,15],"color":"ffc671","fill":"ffc671","paint":{"kind":"weave","color":"9f5e2b","spacing":8}},
		{"id":"end","type":"circle","anchor":{"to":"beam","socket":"right"},"radius":8,"color":"46dfc1","fill":"46dfc1"},
		{"id":"stream","type":"path","x":560,"y":160,"curve":[[0,0],[200,0],[-60,180],[200,180]],"stroke":40,"color":"82c8dc"},
		{"id":"follower","type":"point","follow":{"path":"stream","progress":"t/4"},"radius":6,"color":"e2edf4"},
		{"id":"water","type":"particles","route":"stream","motion":"flow","count":8,"rate":.1,"radius":3,"color":"e2edf4"},
		{"id":"quadratic","type":"path","x":100,"y":105,"curve_mode":"quadratic","curve":[[0,0],[40,-30],[80,0]],"stroke":4},
		{"id":"graph","type":"graph","x":530,"y":330,"width":400,"height":172,"function":"sin(u)","x_min":0,"x_max":4,"y_min":-1.2,"y_max":1.2,"marker":{"guide":true},"bindings":{"cursor":"t"}},
		{"id":"z_body","type":"circle","x":470,"y":360,"radius":25,"color":"82c8dc","fill":"82c8dc"},
		{"id":"a_detail","type":"circle","x":470,"y":360,"radius":12,"color":"46dfc1","fill":"46dfc1"},
		{"id":"a_label","type":"text","text":"Attached","x":205,"y":450,"font":24,"width":180}
	]}
	var player:=Player.new()
	var compiled:=Document.compile(source)
	check(compiled.ok,"Version 2 geometry compiles: "+str(compiled.get("error","")))
	if not compiled.ok:quit(1);return
	check(player.load_scene(source),"V2 scene loads")
	check(Document.parse(JSON.stringify(source)).ok,"JSON-decoded V2 version is accepted")
	for version in [true,"2",1.5,3,null]:
		var bad_version:=source.duplicate(true);bad_version.version=version
		check(not Document.compile(bad_version).ok,"Unsupported or nonnumeric version rejected: "+str(version))
	player.seek(0.)
	check(player.object_pose(player.objects.basket).transform*Vector2(20,15)==Vector2(180,260),"Basket pivot starts at beam's left socket")
	player.seek(2.)
	var beam: Transform2D=player.object_pose(player.objects.beam).transform
	var basket: Transform2D=player.object_pose(player.objects.basket).transform
	check((basket*Vector2(20,15)).is_equal_approx(beam*Vector2(0,10)),"Rotated joint remains attached")
	check((basket*Vector2(20,15)).is_equal_approx(Vector2(300,140)),"Beam rotates about center")
	check(is_equal_approx(basket.get_rotation(),PI/2.),"Anchor inherits rotation")
	check((player.object_pose(player.objects.end).transform as Transform2D).origin.is_equal_approx(Vector2(300,380)),"Other socket stays connected")
	var middle: Transform2D=player.object_pose(player.objects.follower).transform
	player.seek(4.)
	check((player.object_pose(player.objects.follower).transform as Transform2D).origin.is_equal_approx(Vector2(760,340)),"Bezier follower reaches rendered path endpoint")
	player.seek(2.)
	check((player.object_pose(player.objects.follower).transform as Transform2D).is_equal_approx(middle),"Seek restores same curved-path motion")
	check(player.ordered[-1].id=="a_label","Labels default to foreground")
	var ids: Array=player.ordered.map(func(item):return item.id)
	check(ids.find("z_body")<ids.find("a_detail"),"Same layer preserves authored order")
	check(player.compiled.paths.water==player.compiled.paths.stream,"Particles use the exact compiled curved route")
	check(player.object_pose(player.objects.water).transform==player.object_pose(player.objects.stream).transform,"Particles inherit route transform")
	check(player.graph_cursor(player.objects.graph).is_equal_approx(Vector2(2,sin(2.))),"Graph marker samples displayed function at shared time")
	check(compiled.paths.quadratic.points.size()==17,"Quadratic curve has bounded sampled geometry")
	var path: PackedVector2Array=compiled.paths.stream.points
	check(path.size()>8,"Curve compiled to smooth samples")
	var prefix:=Canvas.traced_points(path,.5)
	check(prefix.size()>2 and prefix.size()<path.size(),"Partial trace is a continuous prefix")
	var invalid:=source.duplicate(true);invalid.version=1
	check(not Document.compile(invalid).ok,"V1 rejects V2-only fields")
	invalid=source.duplicate(true);invalid.objects[2].anchor.socket="missing"
	check(not Document.compile(invalid).ok,"Unknown socket rejected")
	invalid=source.duplicate(true);invalid.objects[4].curve.append([0,0])
	check(not Document.compile(invalid).ok,"Malformed cubic rejected")
	invalid=source.duplicate(true);invalid.objects[2].pivot=[0,"unsafe"]
	check(not Document.compile(invalid).ok,"Malformed pivot rejected")
	var many: Dictionary={"version":2,"title":"Composite budget","duration":2,"objects":[]}
	for i in 72:many.objects.append({"id":"part_"+str(i),"type":"circle","x":40+i%12*70,"y":110+floori(i/12.)*55,"radius":12})
	check(Document.compile(many).ok,"Detailed 72-part scene fits V2")
	many.version=1
	check(not Document.compile(many).ok,"Legacy budget unchanged")
	var legacy: Dictionary={"version":1,"title":"Legacy","duration":2,"objects":[{"id":"z","type":"rectangle","x":120,"y":180,"width":80,"height":40},{"id":"a","type":"circle","x":120,"y":180,"radius":8}]}
	check(player.load_scene(legacy),"Legacy scene still loads")
	check(Document.parse(JSON.stringify(legacy)).ok,"JSON-decoded V1 version is accepted")
	check(player.ordered[0].id=="a" and (player.object_pose(player.objects.z).transform as Transform2D).origin==Vector2(120,180),"V1 origins and layer ordering preserved")
	var legacy_group: Dictionary={"version":1,"title":"Legacy group layers","duration":2.,"objects":[{"id":"group","type":"group","layer":6.},{"id":"child","type":"circle","parent":"group","x":120.,"y":180.,"layer":1.},{"id":"body","type":"rectangle","x":100.,"y":160.,"layer":2.}]}
	check(player.load_scene(legacy_group) and player.ordered[0].id=="child" and player.draw_layer(player.objects.child)==1.,"V1 group layers retain original absolute child ordering")
	# Safe style aliases are shared by both Animation World and lectures.
	var style: Dictionary={"version":2,"title":"Line thickness aliases","duration":2.,"objects":[{"id":"wire","type":"line","x":120.,"y":180.,"width":500.,"height":0.,"stroke":"4px","color":"82c8dc"},{"id":"cutaway","type":"round_rect","x":120.,"y":210.,"width":500.,"height":50.,"radius":12.,"stroke":"#82c8dc","fill":"123746"}]}
	var styled:=Document.normalize_authoring_scene(style)
	check(styled.ok and styled.repairs.size()==2 and Document.compile(style).ok,"String width and nonconflicting hex stroke normalize before compile")
	check(styled.scene.objects[0].stroke==4. and styled.scene.objects[0].width==500. and styled.scene.objects[1].color=="#82c8dc" and not styled.scene.objects[1].has("stroke"),"Style repair does not reinterpret line displacement or rounded rectangle geometry")
	check(Document.normalize_authoring_scene(styled.scene).repairs.is_empty() and style.objects[0].stroke=="4px","Normalization is idempotent and preserves original source")
	var conflict:=style.duplicate(true)
	conflict.objects[0].stroke="#ffc671"
	check(not Document.compile(conflict).ok,"Conflicting colors still require explicit correction")
	conflict.objects[0].stroke="unknown"
	check(not Document.compile(conflict).ok,"Unknown nonnumeric strings are not silently guessed")
	conflict.objects[0].stroke="4.5"
	check(Document.compile(conflict).ok,"Quoted finite numeric thickness is accepted")
	var invalid_version:=style.duplicate(true)
	invalid_version.version="2"
	check(not Document.compile(invalid_version).get("ok",false),"Quoted thickness normalization does not crash on or admit a nonnumeric scene version")
	# Straight arrows carry their own heads; cursor shorthand must retain
	# motion through the same validated formula evaluator, not become zero.
	var alias_scene: Dictionary={"version":2,"title":"Moving graph cursor","duration":1.,"loop":true,"simulation":{"clock":"presentation","period":1.},"objects":[{"id":"right","type":"arrow","x":140.,"y":190.,"width":100.,"height":0.,"arrowhead":true},{"id":"left","type":"arrow","x":240.,"y":220.,"width":-100.,"height":0.,"arrowhead":true},{"id":"graph","type":"graph","x":480.,"y":100.,"width":420.,"height":280.,"x_min":0.,"x_max":1.,"y_min":-1.2,"y_max":1.2,"x_label":"Time (s)","y_label":"Current (A)","function":"sin(tau*u)","marker":{},"cursor":"fmod(sim_t,1)"}]}
	var alias_normalized:=Document.normalize_authoring_scene(alias_scene)
	check(alias_normalized.ok and alias_normalized.repairs.size()==3 and Document.normalize_authoring_scene(alias_normalized.scene).repairs.is_empty(),"All three harmless authoring aliases normalize idempotently")
	var alias_player:=Player.new()
	var alias_loaded:=alias_player.load_scene(alias_scene)
	check(alias_loaded,"Native playback accepts the repaired cursor and straight arrows")
	if alias_loaded:
		alias_player.seek(.25,.25)
		var positive_cursor: Vector2=alias_player.graph_cursor(alias_player.objects.graph)
		alias_player.seek(.75,.75)
		var negative_cursor: Vector2=alias_player.graph_cursor(alias_player.objects.graph)
		check(positive_cursor.is_equal_approx(Vector2(.25,1.)) and negative_cursor.is_equal_approx(Vector2(.75,-1.)),"Exact graph cursor formula follows both signed half-cycles")
		check(alias_player.objects.left.width==-100. and alias_player.objects.left.x==240. and alias_player.objects.right.width==100.,"Signed arrow direction and placement remain unchanged")
	var bad_alias:=alias_scene.duplicate(true)
	bad_alias.objects[2].bindings={"cursor":"0"}
	check(not Document.compile(bad_alias).get("ok",false),"Conflicting cursor definitions are not silently discarded")
	bad_alias=alias_scene.duplicate(true);bad_alias.objects[2].cursor="undeclared_variable"
	check(not Document.compile(bad_alias).get("ok",false),"Moved cursor expressions still require declared variables and valid formulas")
	bad_alias=alias_scene.duplicate(true);bad_alias.objects[0].arrowhead=false
	check(not Document.compile(bad_alias).get("ok",false),"Explicitly contradictory arrowhead false is not silently ignored")
	check(alias_scene.objects[0].arrowhead and alias_scene.objects[2].cursor=="fmod(sim_t,1)","Alias normalization never mutates the recorded source")
	var missing_marker:=alias_scene.duplicate(true)
	missing_marker.objects[2].erase("marker")
	check(Document.compile(missing_marker).get("ok",false),"Formula cursor requests an implicit native graph marker")
	missing_marker.objects[2].marker=false
	check(not Document.compile(missing_marker).get("ok",false),"Explicit malformed marker is not overwritten")
	missing_marker=alias_scene.duplicate(true);missing_marker.objects[2].erase("marker");missing_marker.objects[2].plot_style="scatter"
	check(not Document.compile(missing_marker).get("ok",false),"No implicit marker on unsupported scatter plots")
	await check_group_visibility()
	check(player.load_scene(source),"Reload V2 scene")
	var canvas:=Canvas.new()
	root.add_child(canvas)
	canvas.size=Vector2(960,520)
	player.seek(2.);player.playing=false
	check(canvas.show_checkpoint("geometry-v2",player.snapshot()),"Production canvas accepts compiled checkpoint")
	canvas.set_focus_ids(["beam"])
	check(not canvas.show_diagnostic_bounds,"Diagnostic boxes default off")
	if OS.get_environment("LABVOLT_CAPTURE_VISUALS")=="1" and DisplayServer.get_name()!="headless":
		for i in 3:await process_frame
		await RenderingServer.frame_post_draw
		var image:=root.get_texture().get_image()
		check(not image.is_empty(),"Actual renderer produced frame")
		var destination:=OS.get_environment("LABVOLT_GEOMETRY_OUTPUT")
		if not destination.is_empty():check(image.save_png(destination.path_join("geometry-v2.png"))==OK,"Native frame saved")
	print("GEOMETRY_V2 ", "PASS" if failures.is_empty() else "FAIL"," checks=",checks," failures=",failures)
	quit(0 if failures.is_empty() else 1)
