extends SceneTree
const Document=preload("res://scripts/procedural_animation/document.gd")
const Player=preload("res://scripts/procedural_animation/playback.gd")
const Canvas=preload("res://scripts/procedural_animation/canvas.gd")
const Spatial=preload("res://scripts/procedural_animation/spatial_document.gd")
const Geometry=preload("res://scripts/procedural_animation/spatial_geometry.gd")
const Slide=preload("res://scripts/campus/academics/educational_slide.gd")
const Evidence=preload("res://scripts/campus/academics/presentation_evidence.gd")
const Review=preload("res://scripts/campus/academics/rendered_presentation_review.gd")
const Plans=preload("res://scripts/campus/academics/segment_minisegment_plan.gd")
const World=preload("res://scripts/campus/academics/animation_world_generation.gd")
const SafeEvidence=preload("res://scripts/campus/academics/animation_world_evidence.gd")
const Validation=preload("res://scripts/campus/academics/animation_validation.gd")
var checks:=0
var failures: Array[String]=[]

## An in-process receiver exercises the exact native review boundary without
## an API key or paid model. Its controlled response proves transport only.
class FrameReceiver extends Node:
	var frames: Array=[]
	var text_requests:=0
	var source_only:=false
	func supports_lecture_frames() -> bool:return true
	func reply(prompt: String,rendered: bool=false) -> Dictionary:
		var candidates: Variant=JSON.parse_string(prompt.substr(prompt.rfind("\n")+1))
		if not candidates is Array:return {"ok":false,"error":"Expected a final candidate array."}
		var decisions: Array=[]
		for candidate: Dictionary in candidates:
			var checks: Array=[]
			var relationships: Array=candidate.get("animation_world_story_context",{}).get("required_relationships",[])
			if relationships.is_empty():relationships=["Controlled native frame transport"]
			for relationship in relationships:
				checks.append({"relationship":relationship,"objects":[str(candidate.slide.elements[0].id)],"evidence":"The supplied frame contains the scene's visible geometry. This controlled transport fixture does not assess the scientific relationship.","source":"rendered_frame" if rendered and not source_only else "source_spec","frame_index":1})
			decisions.append({"id":candidate.id,"valid":true,"reason":"Controlled native transport fixture; no scientific approval.","checks":checks})
		return {"ok":true,"text":JSON.stringify({"decisions":decisions})}
	func respond_lecture_content(prompt: String,_timeout: float,_limit: int,_purpose: String,_guard: Callable) -> Dictionary:
		text_requests+=1
		return reply(prompt)
	func respond_lecture_frames(prompt: String,jpeg: PackedByteArray,_timeout: float,_limit: int,_guard: Callable) -> Dictionary:
		var image:=Image.new()
		var decoded:=image.load_jpg_from_buffer(jpeg)==OK
		var lines:=prompt.split("\n")
		var mapping: Variant=JSON.parse_string(lines[-2]) if lines.size()>=2 else null
		frames.append({"prompt_chars":prompt.length(),"encoded_chars":JSON.stringify(prompt).length(),"image_bytes":jpeg.size(),"decoded":decoded,"size":image.get_size() if decoded else Vector2i.ZERO,"mapping":mapping,"jpeg":jpeg})
		return reply(prompt,true)

func _initialize() -> void:call_deferred("run")
func check(value: bool,message: String) -> void:
	checks+=1
	if not value:failures.append(message);push_error(message)

static func pixel_difference(a: PackedByteArray,b: PackedByteArray) -> float:
	var first:=Image.new();var second:=Image.new()
	if first.load_jpg_from_buffer(a)!=OK or second.load_jpg_from_buffer(b)!=OK or first.get_size()!=second.get_size():return INF
	var total:=0.;var count:=0
	for y in range(0,first.get_height(),5):
		for x in range(0,first.get_width(),5):
			var one:=first.get_pixel(x,y);var two:=second.get_pixel(x,y)
			total+=absf(one.r-two.r)+absf(one.g-two.g)+absf(one.b-two.b);count+=3
	return total/maxi(1,count)

static func scene() -> Dictionary:
	return {"version":2,"title":"Readouts and a moving point","duration":4.,"objects":[
		{"id":"point","type":"circle","radius":12.,"y":220.,"color":"46dfc1","fill":"46dfc1","bindings":{"x":"100+100*t"}},
		{"id":"frequency","type":"value","x":620.,"y":220.,"width":40.,"font":32.,"value":.239,"precision":3,"unit":"Hz","color":"82c8dc","label_background":"0b2030","label_padding":4.},
		{"id":"tire","type":"circle","x":160.,"y":370.,"radius":55.,"color":"101010","fill":"101010","outline_color":"e2edf4","outline_width":3.},
		{"id":"current","type":"arrow","x":340.,"y":355.,"width":130.,"height":0.,"color":"ffc671","stroke":5.},
		{"id":"source","type":"component","symbol":"ac_source","x":600.,"y":330.,"width":80.,"height":80.,"bindings":{"polarity":"sin(t*tau)"}},
		{"id":"phase","type":"arc","x":470.,"y":370.,"radius":35.,"angle_start":30.,"angle_end":300.,"arrowhead":true,"color":"ff8184"}
	]}

static func presentation() -> Dictionary:
	return {"title":"Readout and motion diagnostics","prepared_direct":true,"elements":[{"id":"view","kind":"animation","stage":0,"scene":scene()}],"beats":[
		{"id":"begin","narration":"The bright dot moves to the right. The number shows the frequency in hertz.","stage":0,"focus_ids":["view.point","view.frequency"],"reveal_ids":["view"],"animation_commands":[{"target":"view","command":{"op":"play"}}],"animation_windows":{"view":[0.,2.]},"intent":"process"},
		{"id":"continue","narration":"The tire stays dark, but its bright outline makes its edge clear.","stage":0,"focus_ids":["view.tire"],"reveal_ids":[],"animation_windows":{"view":[2.,4.]},"intent":"inspect"}
	]}

func recorded_review_transport() -> void:
	var raw:=FileAccess.get_file_as_string("res://tests/animation_world/ac_review_recorded.json")
	var fixture: Dictionary=JSON.parse_string(raw)
	check(SafeEvidence.redact(raw)==raw,"Recorded AC fixture contains no credential-shaped text")
	var receiver:=FrameReceiver.new();root.add_child(receiver)
	var results: Array=[]
	var negative_checked:=false
	for entry: Dictionary in fixture.cases:
		var source: Dictionary=entry.candidate.duplicate(true)
		var compiled:=Slide.compile(source.slide,0)
		check(bool(compiled.get("ok",false))==bool(entry.structurally_renderable),str(entry.id)+": original structural status is preserved: "+str(compiled.get("errors",[])))
		if not entry.structurally_renderable:
			check(JSON.stringify(compiled.get("errors",[])).contains("if_placeholder"),"Original fourth-scene placeholder remains an explicit structural error: "+str(compiled.get("errors",[])))
			continue
		if not compiled.get("ok",false) or DisplayServer.get_name()=="headless":continue
		var stage:=World.stage_for_text(entry.narration,"recorded-review-transport","generated_explanation")
		stage.id=entry.id;stage.animation_world_request=fixture.request
		stage.animation_world_story_context=entry.story_context.duplicate(true)
		stage.trusted_facts[0].animation_world_intent=entry.story_context.intent
		# These historical scenes predate the new length targets. Exercise their
		# unchanged geometry/context without claiming new narration approval.
		source.id=entry.id;source.narration=entry.narration
		var plan: Dictionary={"minisegments":[source],"validation":{}}
		var before:=receiver.frames.size()
		var result:=await Plans.review(receiver,stage,plan,func():return true)
		check(result.get("ok",false),str(entry.id)+": controlled review boundary completes: "+str(result.get("errors",[])))
		check(receiver.frames.size()==before+1,str(entry.id)+": actual renderer contact sheet reaches the frame receiver")
		check(receiver.text_requests==0,str(entry.id)+": no text-only fallback")
		if receiver.frames.size()!=before+1:continue
		var sent: Dictionary=receiver.frames[-1]
		check(sent.prompt_chars<=Plans.MAX_PROMPT_CHARS and sent.encoded_chars<=Plans.MAX_PROMPT_ENCODED_CHARS,str(entry.id)+": entire encoded multimodal prompt fits transport budget")
		check(sent.image_bytes>4 and sent.image_bytes<=262144 and sent.decoded,str(entry.id)+": actual JPEG decodes within the 256 KiB transport ceiling")
		check(sent.size==Vector2i(1600,1848),str(entry.id)+": full eight-frame contact sheet retains native review resolution")
		check(sent.mapping is Dictionary and sent.mapping.get("frames",[]).size()==8,str(entry.id)+": compact evidence maps every one of the eight actual frames")
		var requests: Array=result.get("review_requests",[])
		check(requests.size()==1 and requests[0].rendered_visual_review.status=="reviewed_frames",str(entry.id)+": report records rendered-frame review")
		var receipts: Array=result.get("plan",{}).get("validation",{}).get("review_receipts",[])
		check(receipts.size()==1 and receipts[0].get("rendered_review",false) and receipts[0].source_sha256==JSON.stringify(source.slide).sha256_text(),str(entry.id)+": accepted frame checks are bound to the exact reviewed source")
		if not receipts.is_empty():
			var receipt: Dictionary=receipts[0].duplicate(true);receipt.scene_id=entry.id
			var layers:=Validation.generation_layers({"coverage":{"planned":1,"approved":1,"fully_approved":true},"review_receipts":[receipt]},[{"scene_id":entry.id,"slide":source.slide}])
			check(layers.rendered_visual.status=="passed" and layers.semantic_review.status=="passed",str(entry.id)+": grounded matching receipt supports the rendered layer")
		if not negative_checked:
			receiver.source_only=true
			var ungrounded:=await Plans.review(receiver,stage,plan,func():return true)
			receiver.source_only=false;negative_checked=true
			check(not ungrounded.get("ok",true) and ungrounded.get("review_unavailable",false),"Actual supplied pixels cannot be approved by source-only checks")
			var rejected_receipts: Array=ungrounded.get("review_requests",[{}])[0].get("review_receipts",[])
			check(rejected_receipts.size()==1 and rejected_receipts[0].validation_status=="unavailable" and not rejected_receipts[0].valid,"Ungrounded approval retains an unavailable receipt instead of image-transport approval")
		results.append({"scene":entry.id,"objects":source.slide.elements[0].scene.objects.size(),"encoded_chars":sent.encoded_chars,"jpeg_bytes":sent.image_bytes,"frames":sent.mapping.frames.size(),"status":"native_transport_verified_not_model_reviewed"})
		var output:=OS.get_environment("LABVOLT_GEOMETRY_OUTPUT")
		if not output.is_empty():
			var file:=FileAccess.open(output.path_join(str(entry.id)+"_review.jpg"),FileAccess.WRITE);file.store_buffer(sent.jpeg)
	if DisplayServer.get_name()!="headless":check(receiver.frames.size()==4,"Three original AC scenes and one negative evidence case use actual native frame review")
	var output:=OS.get_environment("LABVOLT_GEOMETRY_OUTPUT")
	if not output.is_empty():
		var file:=FileAccess.open(output.path_join("recorded-ac-review-transport.json"),FileAccess.WRITE);file.store_string(JSON.stringify({"ai_calls":false,"text_fallbacks":receiver.text_requests,"results":results},"  "))
	receiver.queue_free()

func native_offstage_review() -> void:
	var source: Dictionary={"version":2,"title":"Framing evidence","duration":1.,"objects":[
		{"id":"gone","type":"text","text":"Beyond the artwork","x":2500.,"y":200.,"font":24.},
		{"id":"header_hidden","type":"circle","x":200.,"y":20.,"radius":8.},
		{"id":"mask","type":"group","x":100.,"y":200.,"clip":[0,0,50,50]},
		{"id":"masked","type":"circle","parent":"mask","x":200.,"radius":8.},
		{"id":"partial","type":"graph","x":2500.,"y":150.,"width":500.,"height":300.,"function":"u","x_min":0.,"x_max":4.,"y_min":0.,"y_max":4.,"x_label":"Horizontal coordinate","y_label":"Value","tracks":{"x":[[0,2500],[1,850]]}}
	]}
	var slide: Dictionary={"title":"Only onstage geometry can be cited","prepared_direct":true,"elements":[{"id":"view","kind":"animation","scene":source}],"beats":[{"id":"frame","narration":"The graph moves into the visible artwork region.","focus_ids":["view.partial"],"reveal_ids":["view"],"animation_windows":{"view":[0.,1.]}}]}
	var captured:=await Review.capture(root,slide,func():return true,{"include_frames":true,"max_frames":2,"beat_durations":[1.],"frame_size":Vector2i(800,350)})
	check(captured.get("status")=="captured","Native offstage source remains structurally renderable: "+str(captured.get("errors",captured.get("status"))))
	if captured.get("status")!="captured":return
	check(captured.samples.size()==2 and captured.samples[0].visible_objects.is_empty(),"Offstage, header-clipped and ancestor-masked geometry cannot enter actual frame visible IDs")
	var first: Dictionary=captured.motion_analysis.samples[0].objects
	check(first["view.gone"].declared_visible and not first["view.gone"].visible and not first["view.masked"].visible,"Evidence separates declared visibility from actual stage and ancestor framing")
	var candidate: Dictionary={"id":"framing","slide":slide}
	var decision: Dictionary={"valid":true,"checks":[{"relationship":"Framing","objects":["view.gone"],"source":"rendered_frame","frame_index":1,"evidence":"The object is asserted to appear in the supplied first frame."}]}
	check(not Validation.review_evidence_error(decision,candidate,true,captured.samples).is_empty(),"Native receipt rejects an authored object entirely outside its cited frame")
	decision.checks[0].objects=["view"]
	check(not Validation.review_evidence_error(decision,candidate,true,captured.samples).is_empty(),"A container without an onstage child cannot support rendered approval")
	decision.checks[0].objects=["view.partial"];decision.checks[0].frame_index=2
	check(Validation.review_evidence_error(decision,candidate,true,captured.samples).is_empty(),"A partially framed object can be cited in the actual frame that contains it")
	var last: Dictionary=captured.motion_analysis.samples[-1].objects
	var offstage_annotations: Array=last.keys().filter(func(id):return last[id].type=="generated_annotation" and not last[id].visible)
	check(not offstage_annotations.is_empty() and offstage_annotations.all(func(id):return id not in captured.samples[-1].visible_objects),"Clipped graph furniture cannot supply generated visible evidence")
	check(pixel_difference(captured.frames[0].jpeg,captured.frames[1].jpeg)>.0001,"The second native frame contains the entering graph's actual rendered pixels")

func run() -> void:
	create_timer(75.).timeout.connect(func():quit(1))
	var source:=scene()
	check(Document.compile(source).get("ok",false),"Presentation appearance fields compile safely")
	var player:=Player.new();check(player.load_scene(source),"Production player accepts appearance source")
	var canvas:=Canvas.new();root.add_child(canvas);canvas.size=Vector2(960,520)
	player.playing=false;canvas.show_checkpoint("appearance",player.snapshot())
	var value_bounds:=canvas._highlight_rect(player.objects.frequency)
	var measured:=ThemeDB.fallback_font.get_string_size("0.239 Hz",HORIZONTAL_ALIGNMENT_LEFT,-1.,32).x
	check(value_bounds.size.x>=measured,"Readout bounds include the entire Hz unit beyond authored width")
	check(Document.quality_report(source).get("ok",false),"Contrasting tire outline preserves black rubber without rejecting contrast")
	var graph_source: Dictionary={"version":2,"title":"Continuous graph clock","duration":2.,"simulation":{"clock":"presentation"},"objects":[{"id":"wave","type":"graph","x":120.,"y":120.,"width":620.,"height":300.,"function":"sin(u+sim_t)","x_min":0.,"x_max":6.28,"y_min":-1.,"y_max":1.}]}
	var graph_player:=Player.new();check(graph_player.load_scene(graph_source),"Shared presentation simulation graph compiles")
	canvas.show_checkpoint("graph-clock",graph_player.snapshot());canvas.player.seek(0.,0.)
	var wave_a:=canvas._graph_points(canvas.player.objects.wave,0.,6.28)
	canvas.player.seek(0.,1.)
	var wave_b:=canvas._graph_points(canvas.player.objects.wave,0.,6.28)
	check(canvas.player.clock==0. and not wave_a[0].is_equal_approx(wave_b[0]),"Graph cache follows simulation time while authored scene time is held")
	canvas.show_checkpoint("appearance",player.snapshot())
	var collision_source:=source.duplicate(true)
	collision_source.objects.append({"id":"obstruction","type":"text","text":"This label crosses the vector","x":355.,"y":357.,"font":26.})
	var collision_player:=Player.new();check(collision_player.load_scene(collision_source),"Collision evidence uses a structurally valid production scene")
	var collision_doc: Dictionary={"elements":[{"id":"view","kind":"animation","rect":Rect2(0.,0.,1600.,700.)}]}
	var collisions:=Evidence.sample({"view":collision_player},collision_doc,{"id":"overlap"},0.,Vector2i(1600,700))
	check(collisions.arrow_label_overlaps.any(func(value):return value.arrow=="view.current" and value.label=="view.obstruction"),"Exact shaft/head polygons identify text crossed by a visible arrow")
	check(player.visual_bounds(player.objects.source).size.x>player.object_bounds(player.objects.source).size.x,"Polarity glyphs expand visual bounds without moving physical terminals")
	var spatial: Dictionary={"camera":{"position":[6,4,8],"target":[0,0,0],"frame_ids":["housing","rotor"]},"nodes":[
		{"id":"housing","type":"shell","inner_radius":.42,"angle_span":270.,"size":[4,3,4],"color":"82c8dc"},
		{"id":"rotor","type":"cylinder","size":[1.8,3.4,1.8],"color":"e2edf4"},
		{"id":"bar","type":"box","position":[0,0,0],"size":[.12,3,.12],"color":"ffc671","repeat":{"count":12,"axis":"y","radius":1.05}}
	]}
	var compiled:=Spatial.compile(spatial,PackedStringArray(["t","u","pi","tau","sim_t"]),4.)
	check(compiled.get("ok",false),"Open motor-like shell and radial repeated bars compile")
	if compiled.get("ok",false):
		check(compiled.order.size()==14 and compiled.repeat_instances.size()==12,"Repeated geometry expands once into bounded native nodes")
		check(compiled.indexed.has("bar") and compiled.indexed.has("bar_12"),"Repeated nodes retain stable deterministic IDs")
		check(is_equal_approx(Spatial.v3(compiled.indexed.bar.position).length(),1.05) and is_equal_approx(Spatial.v3(compiled.indexed.bar_7.position).length(),1.05),"Radial repeated node radius is geometrically consistent")
		var mesh:=Geometry.primitive(compiled.indexed.housing,compiled)
		check(mesh.get_surface_count()>0,"Shell has real native mesh surfaces")
		var arrays:=mesh.surface_get_arrays(0)
		check(arrays[Mesh.ARRAY_VERTEX].size()/3<=int(compiled.triangles),"Actual shell triangles stay below charged budget")
	var invalid:=spatial.duplicate(true);invalid.nodes[2].repeat.count=999
	check(not Spatial.compile(invalid,PackedStringArray(),4.).ok,"Oversized repeated geometry rejected before expansion")
	invalid=spatial.duplicate(true);invalid.nodes[0].inner_radius=.5
	check(not Spatial.compile(invalid,PackedStringArray(),4.).ok,"Zero-thickness hollow shell rejected")
	invalid=spatial.duplicate(true);invalid.camera.frame_ids=["missing"]
	check(not Spatial.compile(invalid,PackedStringArray(),4.).ok,"Auto camera cannot reference an unknown object")
	var doc:=Slide.compile(presentation(),0)
	check(doc.get("ok",false),"Production slide preserves intent and explicit windows")
	var timing: Dictionary={"max_frames":18,"beat_durations":[8.,4.],"part_durations":[2.,4.,4.],"part_beats":[0,0,1],"part_pauses_ms":[1000,1000,0],"timing_source":"measured_prepared_audio","playback_rate":.5}
	var plan:=Evidence.sample_plan(doc,timing)
	check(plan.frames.size()>6 and plan.frames.size()<=18,"Full evidence exceeds six frames while remaining bounded")
	check(is_equal_approx(float(plan.timeline[0].duration),8.) and is_equal_approx(float(plan.timeline[0].spoken_duration),6.),"Timeline separates measured narration duration and inspection holds")
	check(is_equal_approx(Evidence.fraction_at_offset(plan.timeline[0],2.5),1./3.),"Narration fraction holds steady during inspection")
	check(is_equal_approx(float(plan.timeline[1].demonstration_start),6.),"Physical demonstration clock excludes prior inspection holds")
	check(plan.frames.any(func(frame):return "inspection_hold_end" in frame.reasons),"Important hold boundaries captured explicitly")
	check(plan.event_probe.sample_count>0 and plan.event_probe.event_count>0,"Formula-driven polarity extrema and zero crossings inform frame selection")
	var many_beats:=doc.duplicate(true);many_beats.beats=[]
	for index in 11:
		var beat: Dictionary=doc.beats[0].duplicate(true);beat.id="section_"+str(index);many_beats.beats.append(beat)
	var coverage_plan:=Evidence.sample_plan(many_beats,{"max_frames":18,"inspect_numerical_events":false})
	check(coverage_plan.uncovered_beats.is_empty(),"Dense early events cannot displace every frame of a later narration beat")
	var previous:=-1.
	for frame: Dictionary in plan.frames:
		check(float(frame.presentation_seconds)>=previous,"Frames stay chronological at actual playback rate")
		previous=float(frame.presentation_seconds)
	var sample_a:={"presentation_seconds":0.,"beat":"a","objects":{"dot":{"visible":true,"position_pixels":[0.,0.],"rotation_degrees":0.}}}
	var sample_b:={"presentation_seconds":2.,"beat":"a","objects":{"dot":{"visible":true,"position_pixels":[100.,0.],"rotation_degrees":90.}}}
	var sample_c:={"presentation_seconds":2.01,"beat":"b","transition":"reset_replay","objects":{"dot":{"visible":true,"position_pixels":[0.,0.],"rotation_degrees":0.}}}
	var measured_motion:=Evidence.summarize([sample_a,sample_b,sample_c])
	check(is_equal_approx(float(measured_motion.objects.dot.max_speed_pixels_per_second),50.),"Speed uses displayed pixels per real presentation second")
	check(is_equal_approx(float(measured_motion.objects.dot.distance_pixels),100.),"Reset jump is excluded from physical travel measurements")
	if DisplayServer.get_name()!="headless":
		var before:=player.snapshot()
		var options:=timing.duplicate(true);options.document=doc;options.include_frames=true;options.frame_size=Vector2i(1600,700);options.scene_id="diagnostic_case";options.validation_status="unvalidated"
		var capture:=await Review.capture(root,presentation(),func():return true,options)
		check(capture.get("status","")=="captured","Native diagnostic frame capture completes")
		if capture.get("status","")=="captured":
			check(capture.frames.size()>6 and capture.frames.size()==capture.samples.size(),"Full package retains individual images and metadata")
			check(not capture.contact_sheets.is_empty() and capture.contact_sheets[0].resolution[1]>350,"Contact sheet includes actual rendered caption rows")
			check(capture.samples.all(func(sample):return sample.capture_source=="isolated_production_renderer" and sample.validation_status=="unvalidated" and not sample.narration.is_empty()),"Frames keep caption, source and unvalidated status")
			check(capture.motion_analysis.sample_count>capture.frames.size(),"Motion sampling complements selected still frames")
			check(JSON.stringify(before)==JSON.stringify(player.snapshot()),"Isolated export preserves live player state")
			var full_frame:=Image.new();full_frame.load_jpg_from_buffer(capture.frames[0].jpeg)
			var sheet_image:=Image.new();sheet_image.load_jpg_from_buffer(capture.contact_sheets[0].jpeg)
			var expected_thumb: Image=full_frame.duplicate();expected_thumb.resize(800,350,Image.INTERPOLATE_BILINEAR)
			var difference:=0.;var count:=0
			for y in range(0,350,5):
				for x in range(0,800,5):
					var expected:=expected_thumb.get_pixel(x,y);var actual:=sheet_image.get_pixel(x,y)
					difference+=absf(expected.r-actual.r)+absf(expected.g-actual.g)+absf(expected.b-actual.b);count+=3
			check(difference/float(count)<.015,"Contact-sheet thumbnail contains the complete captured frame without cropping")
			var number: Dictionary=capture.motion_analysis.samples[0].objects["view.frequency"]
			var box: Array=number.bounds_pixels
			var unit_ink:=0
			for y in range(maxi(0,int(box[1])),mini(full_frame.get_height(),int(box[1]+box[3]))):
				for x in range(maxi(0,int(box[0]+box[2]*.65)),mini(full_frame.get_width(),int(box[0]+box[2]))):
					var pixel:=full_frame.get_pixel(x,y)
					if pixel.b>.4 and pixel.g>.4:unit_ink+=1
			check(unit_ink>40,"Native readout visibly renders its complete unit beyond the old width clip")
			var replay_options:=options.duplicate(true);replay_options.erase("document")
			var replay:=await Review.capture(root,JSON.parse_string(JSON.stringify(presentation())),func():return true,replay_options)
			check(replay.status=="captured" and replay.frames.size()==capture.frames.size(),"A fresh renderer rebuilds the JSON-roundtripped 2D scene")
			if replay.status=="captured" and replay.frames.size()==capture.frames.size():
				check(pixel_difference(capture.frames[0].jpeg,replay.frames[0].jpeg)<.002 and pixel_difference(capture.frames[-1].jpeg,replay.frames[-1].jpeg)<.002,"Fresh 2D replay reproduces beginning and ending native images within 0.2 percent channel error")
				check(JSON.stringify(replay.samples[-1].scene_times)==JSON.stringify(capture.samples[-1].scene_times) and JSON.stringify(replay.samples[-1].parameters)==JSON.stringify(capture.samples[-1].parameters),"Fresh replay retains sampled clocks and parameters")
			var out:=OS.get_environment("LABVOLT_GEOMETRY_OUTPUT")
			if not out.is_empty():
				for sheet: Dictionary in capture.contact_sheets:
					var file:=FileAccess.open(out.path_join(sheet.name),FileAccess.WRITE);file.store_buffer(sheet.jpeg)
				for frame: Dictionary in capture.frames:
					var file:=FileAccess.open(out.path_join(frame.name),FileAccess.WRITE);file.store_buffer(frame.jpeg)
				var file:=FileAccess.open(out.path_join("rendering-evidence.json"),FileAccess.WRITE);file.store_string(JSON.stringify({"samples":capture.samples,"motion_analysis":capture.motion_analysis},"  "))
		var rejected:=await Review.capture(root,{"title":"Invalid","elements":[],"beats":[]},func():return true)
		check(rejected.status=="invalid_presentation" and not rejected.rendered_review,"Unsafe invalid source does not bypass structural validation for capture")
		var canceled:=await Review.capture(root,presentation(),func():return false)
		check(canceled.status=="cancelled","Diagnostic capture honors cancellation before rendering")
		var native_model:=spatial.duplicate(true)
		native_model.camera.frame_ids=["housing","assembly"]
		native_model.nodes[0].angle_start=120.
		native_model.nodes[1].parent="assembly";native_model.nodes[2].parent="assembly"
		native_model.nodes.append({"id":"assembly","type":"group","bindings":{"ry":"47*t"}})
		native_model.nodes.append({"id":"shaft","type":"cylinder","parent":"assembly","size":[.3,4.5,.3],"color":"e2edf4"})
		native_model.nodes.append({"id":"marker","type":"sphere","parent":"assembly","position":[.9,1.72,0.],"size":[.24,.24,.24],"color":"ff8184"})
		var native_scene: Dictionary={"version":2,"title":"Native cutaway with radial parts","duration":4.,"objects":[{"id":"mechanism","type":"spatial","x":35.,"y":100.,"width":890.,"height":390.,"spatial":native_model}]}
		var native_slide: Dictionary={"title":"A cutaway reveals the rotating assembly","prepared_direct":true,"elements":[{"id":"view","kind":"animation","scene":native_scene}],"beats":[{"id":"cutaway","narration":"The open housing lets us see the inner cylinder and the repeated bars.","focus_ids":["view.mechanism"],"reveal_ids":["view"],"animation_commands":[{"target":"view","command":{"op":"play"}}],"animation_windows":{"view":[0.,4.]}}]}
		var spatial_capture:=await Review.capture(root,native_slide,func():return true,{"include_frames":true,"max_frames":12,"frame_size":Vector2i(1600,700),"beat_durations":[4.],"timing_source":"representative_estimate"})
		check(spatial_capture.status=="captured","Native 3D cutaway can be exported through the production renderer")
		if spatial_capture.status=="captured":
			var first: Dictionary=spatial_capture.samples[0].spatial["view.mechanism"]
			var last: Dictionary=spatial_capture.samples[-1].spatial["view.mechanism"]
			check(first.nodes.has("bar_12") and first.framing.outside.is_empty(),"Native evidence resolves repeated nodes and camera framing")
			check(first.nodes.bar.position!=last.nodes.bar.position,"Native world positions reveal actual rotor-bar motion")
			check(float(spatial_capture.motion_analysis.spatial_objects["view.mechanism.marker"].max_speed_pixels_per_second)>5.,"Native projection evidence measures visible marker travel in displayed pixels per second")
			check(pixel_difference(spatial_capture.frames[0].jpeg,spatial_capture.frames[-1].jpeg)>.0001,"Asymmetric marker and sampling interval reveal actual visible native rotation")
			check(float(first.camera.size)>0.,"Auto-framed camera is recorded in native state evidence")
			var native_replay:=await Review.capture(root,JSON.parse_string(JSON.stringify(native_slide)),func():return true,{"include_frames":true,"max_frames":12,"frame_size":Vector2i(1600,700),"beat_durations":[4.],"timing_source":"representative_estimate"})
			check(native_replay.status=="captured","Fresh renderer rebuilds JSON-roundtripped native 3D source")
			if native_replay.status=="captured":
				check(pixel_difference(spatial_capture.frames[-1].jpeg,native_replay.frames[-1].jpeg)<.002,"Fresh native 3D replay reproduces the cutaway image within 0.2 percent channel error")
			var out:=OS.get_environment("LABVOLT_GEOMETRY_OUTPUT")
			if not out.is_empty():
				var file:=FileAccess.open(out.path_join("native-shell-contact-sheet.jpg"),FileAccess.WRITE);file.store_buffer(spatial_capture.contact_sheets[0].jpeg)
	if DisplayServer.get_name()!="headless":await native_offstage_review()
	await recorded_review_transport()
	canvas.queue_free()
	print("RENDERING_DIAGNOSTICS ","PASS" if failures.is_empty() else "FAIL"," checks=",checks," native=",DisplayServer.get_name()!="headless"," failures=",failures)
	quit(0 if failures.is_empty() else 1)
