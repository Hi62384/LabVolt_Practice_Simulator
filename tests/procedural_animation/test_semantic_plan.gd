extends SceneTree
const Semantic=preload("res://scripts/procedural_animation/semantic_plan.gd")
const Recovery=preload("res://scripts/procedural_animation/semantic_recovery.gd")
const SemanticRepair=preload("res://scripts/procedural_animation/semantic_repair.gd")
const Player=preload("res://scripts/procedural_animation/playback.gd")
const Document=preload("res://scripts/procedural_animation/document.gd")
const Canvas=preload("res://scripts/procedural_animation/canvas.gd")
var failures: Array[String]=[]
var checks:=0
func _initialize() -> void:call_deferred("run")
func check(ok: bool,message: String) -> void:
	checks+=1
	if not ok:failures.append(message);push_error(message)

static func atom() -> Dictionary:
	return {"title":"Structure of an atom","objects":[{"id":"atom","shape":"sphere","size":[4,4],"material":"glass"},{"id":"nucleus","shape":"sphere","inside":"atom","relative_size":.3,"material":"metal"},{"id":"electrons","shape":"sphere","around":"atom","relative_size":.08,"count":6,"material":"copper"}],"beats":[{"say":"The nucleus sits at the center of the atom.","focus":["nucleus"],"intent":"introduce"},{"say":"Electrons are represented around the nucleus in this simplified picture.","focus":["electrons"],"intent":"inspect"}]}

static func mechanism() -> Dictionary:
	return {"title":"An illustrative rotary assembly","objects":[{"id":"shaft","shape":"cylinder","size":[2,1.1],"material":"metal"},{"id":"wheel","shape":"gear","size":[2,2],"attach":"shaft","side":"center","teeth":12,"material":"copper"},{"id":"pin","shape":"sphere","inside":"wheel","relative_size":.14,"material":"metal"}],"beats":[{"say":"The copper gear is fixed to the shaft.","focus":["shaft","wheel"],"intent":"introduce"},{"say":"Turning the shaft rotates the gear and its central pin together.","focus":["wheel"],"intent":"process","actions":[{"op":"rotate","target":"shaft","by":180}]}]}

static func resonance() -> Dictionary:
	return {"title":"Series RLC resonance","objects":[{"id":"response","shape":"graph","model":"current","argument":"f","range":[20,1000],"x_label":"Frequency (Hz)","y_label":"Current (A)"}],"model":{"parameters":{"f":[20,20,1000],"r":[10,10,10],"l":[.01,.01,.01],"c":[.0001,.0001,.0001],"v":[10,10,10]},"derived":{"current":{"expression":"v/sqrt(r*r+pow(tau*f*l-1/(tau*f*c),2))","unit":"A"}}},"beats":[{"say":"As frequency increases, the series RLC current peaks at resonance before falling again.","focus":["response"],"intent":"process","actions":[{"op":"sweep","quantity":"f","to":1000}]}]}

func compile_fixture(source: Dictionary) -> Dictionary:
	var original:=JSON.stringify(source)
	var compiled:=Semantic.compile(source)
	check(compiled.get("ok",false),source.title+": "+str(compiled.get("error","")))
	check(JSON.stringify(source)==original,"Compiler does not mutate provider source")
	if not compiled.get("ok",false):return {}
	var runtime: Dictionary=compiled.slide.elements[0].scene
	check(Document.compile(runtime).get("ok",false),"Expanded runtime passes production validation")
	check(int(compiled.receipt.source_bytes)<int(compiled.receipt.expanded_bytes),"Semantic source is more compact than the runtime")
	check(not runtime.has("semantic_plan"),"Runtime contains no unresolved semantic source")
	return compiled

func test_atom() -> void:
	var source:=atom()
	var compiled:=compile_fixture(source)
	if compiled.is_empty():return
	var ids: Dictionary=compiled.receipt.identities
	var player:=Player.new()
	check(player.load_scene(compiled.slide.elements[0].scene),"Atom loads in real playback")
	if player.scene.is_empty():return
	var outer: Transform2D=player.object_pose(player.objects[ids.atom.group]).transform
	var inner: Transform2D=player.object_pose(player.objects[ids.nucleus.group]).transform
	check(outer.origin.distance_to(inner.origin)<.001,"Nucleus is centered by a containment relationship")
	var copies:=0
	var signs:=0
	for key in player.objects:
		if not str(key).begins_with(str(ids.electrons.group)+"_b"):continue
		if player.objects[key].type=="ellipse":copies+=1
		elif player.objects[key].type=="line" and str(key).ends_with("_minus"):signs+=1
	check(copies==6,"Radial pattern creates exactly six electron bodies")
	check(signs==copies,"Every electron has a distinct negative charge glyph")
	var repeat:=Semantic.compile(source)
	check(repeat.ok and repeat.receipt.cache_hit,"Bounded structural cache reuses an identical plan")
	repeat.slide.title="changed"
	check(Semantic.compile(source).slide.title==source.title,"Cache returns isolated copies")
	check(not Semantic.compile(source,"Different exact narration cannot be substituted.").ok,"Exact narration mismatches are rejected")

func test_mechanism() -> void:
	var compiled:=compile_fixture(mechanism())
	if compiled.is_empty():return
	var ids: Dictionary=compiled.receipt.identities
	var player:=Player.new()
	check(player.load_scene(compiled.slide.elements[0].scene),"Novel attachment assembly loads")
	if player.scene.is_empty():return
	player.seek(4.)
	var before: Transform2D=player.object_pose(player.objects[ids.wheel.group]).transform
	player.seek(8.)
	var after: Transform2D=player.object_pose(player.objects[ids.wheel.group]).transform
	check(before.x.dot(after.x)<0.,"Attached wheel inherits the shaft's half turn")
	check(compiled.slide.beats[0].animation_windows.visual==[0.,4.] and compiled.slide.beats[1].animation_windows.visual==[4.,8.],"Every narration beat receives a contiguous authored interval")
	player.seek(4.)
	check(player.object_pose(player.objects[ids.wheel.group]).transform.is_equal_approx(before),"Seeking reconstructs the same assembly transform")

func test_model() -> void:
	var compiled:=compile_fixture(resonance())
	if compiled.is_empty():return
	var player:=Player.new()
	check(player.load_scene(compiled.slide.elements[0].scene),"Shared-state graph loads")
	if player.scene.is_empty():return
	var graph_id: String=compiled.receipt.identities.response.body
	var frequency:=1./(TAU*sqrt(.01*.0001))
	check(absf(player.sample_point(graph_id,frequency).y-1.)<.001,"Calculated series RLC peak matches independent analytic result")
	for at in [0.,1.,2.,3.,4.]:
		player.seek(float(at))
		var cursor:=player.graph_cursor(player.objects[graph_id])
		var f:=lerpf(20.,1000.,clampf(float(at)/3.68,0.,1.))
		var x:=TAU*f*.01-1./(TAU*f*.0001)
		var current:=10./sqrt(100.+x*x)
		check(absf(cursor.x-f)<.02 and absf(cursor.y-current)<.001,"Graph cursor follows the same frequency and physical model at "+str(at))

func test_path_follow() -> void:
	var source: Dictionary={"title":"Route motion","objects":[{"id":"track","shape":"path","size":[4,1],"points":[[-2,0],[0,0],[2,1]]},{"id":"marker","shape":"sphere","size":[.4,.4]}],"beats":[{"say":"The marker follows the first part of the route.","focus":["marker"],"intent":"process","actions":[{"op":"follow","target":"marker","path":"track","to":.5}]},{"say":"The marker continues along the same route to its end.","focus":["marker"],"intent":"process","actions":[{"op":"follow","target":"marker","path":"track","to":1.}]}]}
	var compiled:=compile_fixture(source)
	if compiled.is_empty():return
	var player:=Player.new()
	check(player.load_scene(compiled.slide.elements[0].scene),"Route motion loads in production playback")
	if player.scene.is_empty():return
	var ids: Dictionary=compiled.receipt.identities
	for at in [0.,4.,8.]:
		player.seek(float(at))
		var path: Dictionary=player.path_geometry(ids.track.body)
		var expected: Dictionary=preload("res://scripts/procedural_animation/motion_math.gd").path_sample(path,float(at)/8.)
		var target: Vector2=player.object_pose(player.objects[ids.track.body]).transform*expected.position
		var actual: Vector2=player.object_pose(player.objects[ids.marker.group]).transform.origin
		check(actual.distance_to(target)<.002,"Path follower shares the rendered route at "+str(at))
	var invalid:=source.duplicate(true);invalid.beats[1].actions[0].from=.2
	check(not Semantic.compile(invalid).ok,"Discontinuous route progress is rejected")

func test_spatial_semantics() -> void:
	var source: Dictionary={"title":"Cutaway of a fictional rotary instrument","objects":[{"id":"instrument","shape":"spatial","geometry":{"view":"isometric","parts":[{"id":"housing","shape":"shell","size":[3,2,3],"material":"metal","opening":100},{"id":"shaft","shape":"cylinder","size":[.5,1.5,.5],"inside":"housing","material":"copper"},{"id":"wheel","shape":"gear","size":[1.4,1.4,.24],"attach":"shaft","side":"center","material":"metal","teeth":10}]}}],"beats":[{"say":"The open shell lets us see the shaft and wheel.","focus":["instrument/shaft","instrument/wheel"],"intent":"inspect"},{"say":"The shaft turns and carries the attached wheel around.","focus":["instrument/wheel"],"intent":"process","actions":[{"op":"rotate","target":"instrument/shaft","axis":"y","by":180}]}]}
	var built:=compile_fixture(source)
	if built.is_empty():return
	var player:=Player.new()
	check(player.load_scene(built.slide.elements[0].scene),"Compact spatial assembly reaches the native renderer contract")
	if player.scene.is_empty():return
	var id: String=built.receipt.identities.instrument.body
	var native: Dictionary=player.compiled.spatial_scenes[id]
	var shaft_id: String=built.receipt.identities["instrument/shaft"].spatial_part
	var wheel_id: String=built.receipt.identities["instrument/wheel"].spatial_part
	check(native.indexed[wheel_id].parent==shaft_id,"Native wheel inherits the shaft transform")
	check(native.indexed[shaft_id].tracks.ry[-1][1]==180.,"Beat compiles native rotation without camera/keyframe authoring")
	check(native.triangles>0 and native.triangles<=12000,"Expanded native geometry remains within resource budget")
	var bad:=source.duplicate(true);bad.objects[0].geometry.parts[1].inside="wheel"
	check(not Semantic.compile(bad).ok,"Spatial cyclic placement is rejected")

func test_beat_layout() -> void:
	var source: Dictionary={"title":"Progressive view and contact","objects":[{"id":"first","shape":"box","size":[3,2],"material":"wood"},{"id":"second","shape":"sphere","size":[2,2],"material":"metal"}],"beats":[{"say":"First we inspect the wooden block by itself.","focus":["first"],"hide":["second"],"intent":"inspect"},{"say":"Now the sphere appears as a separate object beside the block.","focus":["second"],"show":["second"],"intent":"name_parts"}]}
	var built:=compile_fixture(source)
	if built.is_empty():return
	var player:=Player.new();check(player.load_scene(built.slide.elements[0].scene),"Beat-aware framing loads")
	if player.scene.is_empty():return
	var art: Dictionary=player.objects.art
	player.seek(0.);var initial:=player.property(art,"scale")
	player.seek(4.);check(player.property(art,"scale")<initial,"Later object does not consume opening framing space")
	check(built.receipt.framing.views.size()==2,"Visibility changes create distinct stable teaching views")
	check(built.receipt.layout_check.ok,"Separated objects pass silhouette collision verification")
	var contact:=source.duplicate(true);contact.beats[1].intent="process";contact.beats[1].actions=[{"op":"move","target":"second","to":"first"}]
	var overlap:=Semantic.compile(contact)
	check(overlap.ok and not overlap.receipt.layout_check.ok,"Unintended overlapping bodies remain renderable but produce unresolved diagnostics")
	contact.objects[1].overlap=["first"]
	var allowed:=Semantic.compile(contact)
	check(allowed.ok and allowed.receipt.layout_check.ok,"Explicit intentional contact is not misclassified")
	var inset:=source.duplicate(true);inset.beats[0].view="closeup"
	var focused:=Semantic.compile(inset)
	check(focused.ok and focused.receipt.framing.closeup_mask,"Explicit closeup uses a bounded presentation clip")

func test_scoped_repair() -> void:
	var source:=atom()
	var outcome: Dictionary={"review_findings":[{"finding":{"code":"incorrect_geometry","reason":"The named nucleus has an incorrect relative dimension.","semantic_field":{"section":"object","id":"nucleus","field":"relative_size"}}}]}
	var scope:=SemanticRepair.scope(source,{},outcome)
	check(scope.size()==1,"Concrete reviewer finding permits exactly one semantic field")
	var patched:=SemanticRepair.apply(source,scope,{"semantic_patch":[{"section":"object","id":"nucleus","field":"relative_size","value":.25}]})
	check(patched.ok and Semantic.compile(patched.source).ok,"Scoped semantic correction recompiles the scene")
	check(source.objects[1].relative_size!=.25,"Repair never mutates original source")
	var unrelated:=SemanticRepair.apply(source,scope,{"semantic_patch":[{"section":"object","id":"atom","field":"size","value":[1,1]}]})
	check(not unrelated.ok,"Unrelated geometry cannot be changed by a narrow correction")
	outcome.review_findings[0].finding.code="layout"
	check(SemanticRepair.scope(source,{},outcome).is_empty(),"Layout finding does not authorize scientific dimensional change")
	var shorthand:=atom()
	shorthand.objects[0].appearance=shorthand.objects[0].material;shorthand.objects[0].erase("material")
	shorthand.beats[0].focus="nucleus"
	var normalized:=Semantic.compile(shorthand)
	check(normalized.get("ok",false) and normalized.get("receipt",{}).get("source_normalizations",[]).size()>=2,"Safe shorthand is normalized without a provider request")

static func social_scene() -> Dictionary:
	return {"title":"A simple greeting","objects":[{"id":"people","shape":"spatial","size":[5,4],"geometry":{"view":"front","parts":[{"id":"speaker","shape":"human","size":[1.4,3.2,.85],"material":"fabric","skin":"medium"},{"id":"listener","shape":"human","size":[1.4,3.2,.85],"beside":"speaker","side":"right","clearance":.65,"material":"plastic","skin":"dark"}]}}],"beats":[{"say":"One person stands beside another at a comfortable distance.","focus":["people/speaker","people/listener"],"intent":"introduce"},{"say":"They can greet the other person with a friendly wave.","focus":["people/speaker.right_arm"],"intent":"process","actions":[{"op":"wave","target":"people/speaker.right_arm"}]}]}

func test_asset_and_layout() -> void:
	var compiled:=compile_fixture(social_scene())
	if not compiled.is_empty():
		var player:=Player.new()
		check(player.load_scene(compiled.slide.elements[0].scene),"Articulated reusable human assembly loads")
		if not player.scene.is_empty():
			var ids: Dictionary=compiled.receipt.identities
			var native: Dictionary=player.compiled.spatial_scenes[ids.people.body]
			var arm: String=ids["people/speaker.right_arm"].spatial_part
			var forearm: String=ids["people/speaker.right_forearm"].spatial_part
			check(not native.indexed[ids["people/listener"].spatial_part].has("parent"),"Neighboring actors are not mechanically attached")
			check(native.indexed[forearm].parent==arm,"Forearm shares its real joint hierarchy")
			check(native.indexed[arm].tracks.rz.size()>=4 and native.indexed[forearm].tracks.rz.size()>=6,"Wave expands to coordinated arm and elbow tracks")
			check(native.triangles<=12000 and native.order.size()<=48,"Native characters retain resource accounting")
	var source: Dictionary={"title":"A layout of samples","objects":[{"id":"stand","shape":"box","size":[1,2]},{"id":"a","shape":"box","size":[1,1],"beside":"stand"},{"id":"b","shape":"sphere","size":[1,1],"beside":"stand"},{"id":"c","shape":"box","size":[1,1],"beside":"stand","rotation":45}],"beats":[{"say":"Three samples are arranged separately beside the stand.","focus":["a","b","c"],"intent":"inspect"}]}
	var arranged:=compile_fixture(source)
	if not arranged.is_empty():check(arranged.receipt.layout_check.ok,"Presentation siblings use separate slots without an AI repair")
	var motion: Dictionary={"title":"Coupled illustrative shafts","objects":[{"id":"driver","shape":"gear","size":[2,2],"teeth":12},{"id":"follower","shape":"gear","size":[1,1],"teeth":6,"beside":"driver","drive":{"source":"driver","ratio":-2}}],"beats":[{"say":"The linked shaft turns in the opposite direction twice as far.","focus":["driver","follower"],"intent":"process","actions":[{"op":"rotate","target":"driver","by":90}]}]}
	var driven:=compile_fixture(motion)
	if not driven.is_empty():
		var player:=Player.new()
		check(player.load_scene(driven.slide.elements[0].scene),"Dependent motion compiles")
		if not player.scene.is_empty():
			player.seek(4.)
			check(is_equal_approx(player.property(player.objects[driven.receipt.identities.follower.group],"rotation"),-180.),"Dependent rotation follows declared exact ratio")

func test_limits() -> void:
	var invalid:=atom();invalid.objects[0].inside="nucleus"
	check(not Semantic.compile(invalid).ok,"Cyclic attachment graph fails deterministically")
	invalid=atom();invalid.objects[1].id="atom"
	check(not Semantic.compile(invalid).ok,"Duplicate semantic IDs are rejected")
	invalid=atom();invalid.beats[0].focus=["unknown"]
	check(not Semantic.compile(invalid).ok,"Unknown focus cannot silently disappear")
	invalid=atom();invalid.beats[0].actions=5
	check(not Semantic.compile(invalid).ok,"Malformed array is a diagnostic, not a crash")
	invalid=atom();invalid.beats[0].focus=["atom","atom"]
	var dedup:=Semantic.compile(invalid)
	check(dedup.ok and not dedup.receipt.source_normalizations.is_empty(),"Identical focus references are deduplicated locally")
	var long_story:=atom()
	long_story.beats=[]
	for i in 8:long_story.beats.append({"say":"This is a simplified representation of the atom.","focus":["atom"],"intent":"inspect"})
	var compiled:=Semantic.compile(long_story)
	check(compiled.ok,"Eight beats do not consume eight renderer stages")
	if compiled.ok:check(compiled.slide.beats.size()==8 and compiled.slide.beats[-1].animation_windows.visual[1]==32.,"All eight beats retain complete timing")

static func matrix_scene() -> Dictionary:
	return {"title":"A linear shear of a square","objects":[{"id":"square","shape":"polygon","size":[2,2],"points":[[-1,-1],[1,-1],[1,1],[-1,1]],"material":"schematic"}],"beats":[{"say":"A square has four straight sides.","focus":["square"],"intent":"introduce"},{"say":"A horizontal shear moves each point according to its vertical coordinate.","focus":["square"],"intent":"transform","actions":[{"op":"morph","target":"square","points":[[-2,-1],[0,-1],[2,1],[0,1]]}]}]}

static func vessel_scene() -> Dictionary:
	return {"title":"Cross-section of an unfamiliar liquid sampler","objects":[{"id":"sampler","shape":"spatial","geometry":{"view":"isometric","parts":[{"id":"container","shape":"vessel","size":[2.8,3.2,2.8],"wall":.08,"material":"glass"},{"id":"probe","shape":"cylinder","size":[.4,2.4,.4],"inside":"container","material":"metal"},{"id":"ring","shape":"torus","size":[1.5,.4,1.5],"attach":"probe","side":"above","material":"copper"}]}}],"beats":[{"say":"A transparent container reveals a metal probe and its attached ring.","focus":["sampler/container","sampler/probe","sampler/ring"],"intent":"inspect"},{"say":"The probe rises slightly, carrying its ring upward.","focus":["sampler/probe","sampler/ring"],"intent":"process","actions":[{"op":"move","target":"sampler/probe","direction":"above","distance":.25}]}]}

static func economics_scene() -> Dictionary:
	return {"title":"Demand and price","objects":[{"id":"demand","shape":"graph","model":"demand","argument":"price","range":[0,20],"x_label":"Price","y_label":"Quantity demanded"}],"model":{"parameters":{"price":[0,0,20]},"derived":{"demand":{"expression":"100-4*price","unit":"units"}}},"beats":[{"say":"In this illustrative linear demand model, a higher price corresponds to a lower quantity demanded.","focus":["demand"],"intent":"process","actions":[{"op":"sweep","quantity":"price","to":20}]}]}

static func overlay_scene() -> Dictionary:
	return {"title":"Comparing two linear models","objects":[{"id":"first","shape":"graph","model":"a","argument":"x","range":[0,10],"x_label":"Time (s)","y_label":"Distance (m)","legend":"First"},{"id":"second","shape":"graph","model":"b","argument":"x","range":[0,10],"x_label":"Time (s)","y_label":"Distance (m)","overlay":"first","legend":"Second"}],"model":{"parameters":{"x":[0,0,10]},"derived":{"a":{"expression":"2*x","unit":"m"},"b":{"expression":"x+5","unit":"m"}}},"beats":[{"say":"Compare the two illustrative distances at a shared time.","focus":["first","second"],"intent":"comparison"},{"say":"As time advances, both cursors use the same time value.","focus":["first","second"],"intent":"process","actions":[{"op":"sweep","quantity":"x","to":10}]}]}

static func biology_scene() -> Dictionary:
	return {"title":"Illustrative flower and insect","objects":[{"id":"nature","shape":"spatial","geometry":{"view":"auto","parts":[{"id":"flower","shape":"flower","material":"tissue","petals":5},{"id":"visitor","shape":"insect","material":"copper","wings":2,"beside":"flower","side":"right","clearance":.6}]}}],"beats":[{"say":"The radial flower and a winged insect are shown side by side.","focus":["nature/flower","nature/visitor"],"intent":"introduce"},{"say":"The insect moves its wings in this slowed illustrative motion.","focus":["nature/visitor"],"intent":"process","actions":[{"op":"flap","target":"nature/visitor","by":30}]}]}

func test_shared_plot_and_assets() -> void:
	var source:=overlay_scene()
	var built:=Semantic.compile(source)
	check(built.get("ok",false),"Same-unit graph overlay compiles: "+str(built.get("error","")))
	if built.get("ok",false):
		var objects: Array=built.slide.elements[0].scene.objects.filter(func(o):return o.type=="graph")
		check(objects.size()==2,"Both model curves survive compilation")
		if objects.size()==2:
			check(objects[0].legend!=objects[1].legend and objects[0].color!=objects[1].color,"Distinct automatic legend colors")
			for field in ["x","y","width","height","y_min","y_max","x_min","x_max"]:check(objects[0][field]==objects[1][field],"Both traces share "+field)
			check(float(objects[0].y_max)>=20. and float(objects[0].y_min)<=0.,"Shared range covers both curves")
		check(built.receipt.framing.views[0].graphs.size()==1,"Overlay uses one plot plane")
	var invalid:=source.duplicate(true);invalid.model.derived.b.unit="A"
	check(not Semantic.compile(invalid).get("ok",false),"Incompatible units cannot share axes")
	invalid=source.duplicate(true);invalid.objects[0].overlay="second"
	check(not Semantic.compile(invalid).get("ok",false),"Overlay cycles rejected")
	built=Semantic.compile(biology_scene())
	check(built.get("ok",false),"Procedural biological assets compile: "+str(built.get("error","")))
	if built.get("ok",false):
		var ids: Dictionary=built.receipt.identities
		check(ids.has("nature/flower.petal5") and ids.has("nature/visitor.left_wing1") and ids.has("nature/visitor.right_leg3"),"Biological parts expose stable semantic identities")
		var player:=Player.new()
		check(player.load_scene(built.slide.elements[0].scene),"Biological animation plays")
		if not player.scene.is_empty():
			var native: Dictionary=player.compiled.spatial_scenes[ids.nature.body]
			var wing: String=ids["nature/visitor.left_wing1"].spatial_part
			var spatial: Script=preload("res://scripts/procedural_animation/spatial_document.gd")
			var rest: Dictionary=spatial.world_states(native,player.inputs,4.)
			var moving: Dictionary=spatial.world_states(native,player.inputs,4.+4.*.92/6.)
			check(not rest[wing].transform.is_equal_approx(moving[wing].transform),"Wing rotates about its procedural root joint")

func test_benchmarks() -> void:
	var records: Array=[]
	for source in [atom(),mechanism(),resonance(),social_scene(),matrix_scene(),vessel_scene(),economics_scene(),belt_scene(),grip_scene(),overlay_scene(),biology_scene(),particle_scene(),annotation_scene()]:
		var fresh: Dictionary=source.duplicate(true)
		fresh.title=str(fresh.title)+" (benchmark)"
		var started:=Time.get_ticks_usec()
		var compiled:=Semantic.compile(fresh)
		var elapsed:=float(Time.get_ticks_usec()-started)/1000.
		check(compiled.get("ok",false),"Independent fixture compiles: "+str(fresh.title)+": "+str(compiled.get("error","")))
		if not compiled.get("ok",false):continue
		started=Time.get_ticks_usec()
		var cached:=Semantic.compile(fresh)
		var cache_elapsed:=float(Time.get_ticks_usec()-started)/1000.
		check(cached.get("ok",false) and cached.receipt.cache_hit,"Measured cache hit for "+str(fresh.title))
		var receipt: Dictionary=compiled.receipt
		records.append({"subject":source.title,"source_bytes":receipt.source_bytes,"expanded_bytes":receipt.expanded_bytes,"cold_ms":elapsed,"cached_ms":cache_elapsed,"layout_ok":receipt.get("layout_check",{}).get("ok",false)})
	print("SEMANTIC_BENCHMARK "+JSON.stringify({"evidence":"authored fixture; no provider calls or token estimates","subjects":records}))

func test_directed_views_and_native_focus() -> void:
	var crowded: Dictionary={"title":"Inspect separated subjects","objects":[{"id":"large","shape":"box","size":[4,4]},{"id":"small","shape":"sphere","size":[.6,.6]},{"id":"other","shape":"box","size":[3,3]}],"beats":[{"say":"These are three independent examples.","focus":["large","small","other"],"intent":"comparison"},{"say":"Inspect the small round example in more detail.","focus":["small"],"intent":"inspect"}]}
	var built:=Semantic.compile(crowded)
	check(built.get("ok",false),"Independent views compile: "+str(built.get("error","")))
	if built.get("ok",false):check(not built.receipt.framing.automatic_successive_views.is_empty(),"Small independent inspection gets automatic close-up")
	var covered: Dictionary={"title":"An opaque obstruction","objects":[{"id":"panel","shape":"spatial","geometry":{"view":"front","parts":[{"id":"subject","shape":"sphere","size":[1,1,1]},{"id":"screen","shape":"box","size":[3,3,.3],"attach":"subject","side":"behind","material":"metal"}]}}],"beats":[{"say":"Inspect the named round subject behind the obstruction.","focus":["panel/subject"],"intent":"inspect","annotations":[{"target":"panel/subject","text":"Subject"}]}]}
	var hidden:=Semantic.compile(covered)
	check(hidden.get("ok",false),"Occlusion diagnostic retains a structurally safe scene: "+str(hidden.get("error","")))
	if hidden.get("ok",false):check(hidden.receipt.layout_check.issues.any(func(issue):return issue.code=="native_focus_occluded"),"Native opaque box obstruction is diagnosed rather than approved")
	covered.objects[0].geometry.parts[1].material="glass"
	var clear:=Semantic.compile(covered)
	check(clear.get("ok",false),"Transparent housing compiles")
	if clear.get("ok",false):
		check(not clear.receipt.layout_check.issues.any(func(issue):return issue.code=="native_focus_occluded"),"Transparent housing does not count as opaque occlusion")
		check(int(clear.receipt.callouts.get("native_routed",0))==1,"Native part receives a screen-space leader")
	var labeled:=Semantic.compile(atom())
	check(labeled.get("ok",false) and labeled.receipt.automatic_annotations.size()>0,"Part names inferred from semantic identity at naming beats")

static func belt_scene() -> Dictionary:
	return {"title":"An ideal open belt transmission","objects":[{"id":"driver","shape":"pulley","size":[2,2],"material":"metal"},{"id":"driven","shape":"pulley","size":[1,1],"beside":"driver","clearance":.7,"material":"copper"}],"links":[{"id":"belt","from":"driver","to":"driven","route":"belt"}],"beats":[{"say":"An open belt connects the two pulleys without slipping.","focus":["driver","driven","belt"],"intent":"introduce"},{"say":"The smaller pulley turns twice as far as the larger one.","focus":["driver","driven","belt"],"intent":"process","actions":[{"op":"rotate","target":"driver","by":180}]}]}

func test_mechanical_transmission() -> void:
	var source:=belt_scene()
	var built:=compile_fixture(source)
	if built.is_empty():return
	var player:=Player.new()
	check(player.load_scene(built.slide.elements[0].scene),"Ideal belt loads in playback")
	if player.scene.is_empty():return
	var receipt: Dictionary=built.receipt.mechanical_transmissions[0]
	check(is_equal_approx(float(receipt.ratio),2.) and absf(float(receipt.analytic_length)-float(receipt.sampled_length))/float(receipt.analytic_length)<.005,"Belt uses tangent route and physical radius ratio")
	for at in [4.,5.,6.,7.,8.]:
		player.seek(float(at))
		var ids: Dictionary=built.receipt.identities
		var driver:=player.property(player.objects[ids.driver.group],"rotation")
		var driven:=player.property(player.objects[ids.driven.group],"rotation")
		check(absf(driven-2.*driver)<.001,"No-slip angular relation holds throughout the beat")
		var path: Dictionary=player.path_geometry(str(receipt.route),false)
		var expected: Dictionary=preload("res://scripts/procedural_animation/motion_math.gd").path_sample(path,-deg_to_rad(driver)*80./float(receipt.sampled_length),true)
		var pose: Transform2D=player.object_pose(player.objects[receipt.route],false).transform
		var actual: Transform2D=player.object_pose(player.objects[str(receipt.route)+"_m1"],false).transform
		check(actual.origin.distance_to(pose*expected.position)<.05,"Belt marker shares exact driver phase")
	var invalid:=source.duplicate(true);invalid.beats[1].actions.append({"op":"move","target":"driven","direction":"right","distance":.5})
	check(not Semantic.compile(invalid).get("ok",false),"Moving a fixed-center belt pulley is rejected rather than disconnected")

static func grip_scene() -> Dictionary:
	return {"title":"A rigidly carried object","objects":[{"id":"panel","shape":"spatial","geometry":{"view":"front","parts":[{"id":"carrier","shape":"box","size":[1.3,1.2,1],"material":"metal"},{"id":"cargo","shape":"sphere","size":[.5,.5,.5],"beside":"carrier","side":"right","clearance":0.,"material":"copper"}]}}],"beats":[{"say":"The carrier holds the object after establishing contact.","focus":["panel/carrier","panel/cargo"],"intent":"inspect","actions":[{"op":"grab","target":"panel/cargo","carrier":"panel/carrier"}]},{"say":"As the carrier turns and moves, the held object travels with it.","focus":["panel/carrier","panel/cargo"],"intent":"process","actions":[{"op":"rotate","target":"panel/carrier","axis":"z","by":90},{"op":"move","target":"panel/carrier","direction":"above","distance":1.}]},{"say":"After release the object stays at its last position as the carrier moves away.","focus":["panel/cargo","panel/carrier"],"intent":"process","actions":[{"op":"release","target":"panel/cargo"},{"op":"move","target":"panel/carrier","direction":"left","distance":1.5}]}]}

func test_rigid_grasp() -> void:
	var source:=grip_scene()
	var built:=compile_fixture(source)
	if built.is_empty():return
	var player:=Player.new()
	check(player.load_scene(built.slide.elements[0].scene),"Timed grasp uses production spatial document")
	if player.scene.is_empty():return
	var ids: Dictionary=built.receipt.identities
	var native: Dictionary=player.compiled.spatial_scenes[ids.panel.body]
	var held: String=ids["panel/cargo"].spatial_part
	var carrier: String=ids["panel/carrier"].spatial_part
	var spatial: Script=preload("res://scripts/procedural_animation/spatial_document.gd")
	var initial: Dictionary=spatial.world_states(native,player.inputs,0.)
	var expected_offset: Vector3=initial[carrier].transform.basis.orthonormalized().transposed()*(initial[held].transform.origin-initial[carrier].transform.origin)
	for at in [0.,4.,5.,6.,7.99]:
		player.seek(float(at))
		var states: Dictionary=spatial.world_states(native,player.inputs,float(at))
		var actual: Vector3=states[carrier].transform.basis.orthonormalized().transposed()*(states[held].transform.origin-states[carrier].transform.origin)
		check(actual.distance_to(expected_offset)<.002,"Held object maintains rigid local contact at "+str(at))
	var released: Dictionary=spatial.world_states(native,player.inputs,8.)
	var ending: Dictionary=spatial.world_states(native,player.inputs,12.)
	check(released[held].transform.is_equal_approx(ending[held].transform),"Released object holds its deterministic endpoint")
	check(not released[carrier].transform.is_equal_approx(ending[carrier].transform),"Carrier independently moves away after release")
	var invalid:=source.duplicate(true);invalid.objects[0].geometry.parts[1].clearance=3.
	check(not Semantic.compile(invalid).get("ok",false),"Remote grasp is rejected")
	invalid=source.duplicate(true);invalid.beats[2].actions.append({"op":"move","target":"panel/cargo","direction":"right","distance":1.})
	check(not Semantic.compile(invalid).get("ok",false),"Competing held-object transforms are rejected")

static func particle_scene(carrier: Variant="electrons") -> Dictionary:
	return {"title":"Mobile electrons in a conductor","objects":[{"id":"copper","shape":"rectangle","size":[5,1.2],"material":"copper"},{"id":"mobile_electrons","shape":"particles","inside":"copper","size":[4.6,.85],"carrier":carrier,"motion":"flowing","count":24,"rate":.18}],"beats":[{"say":"In a copper conductor, mobile electrons can move through the metal.","focus":["copper","mobile_electrons"],"intent":"continuous","annotations":[{"target":"mobile_electrons","text":"Mobile electrons"}]}]}

func test_particle_contract() -> void:
	var source:=particle_scene()
	var built:=compile_fixture(source)
	if not built.is_empty():
		var player:=Player.new()
		check(player.load_scene(built.slide.elements[0].scene),"Generated electron field loads through production playback")
		var body_id: String=built.receipt.identities.mobile_electrons.body
		var item: Dictionary=player.objects[body_id]
		check(item.carrier=="electron" and item.motion=="flow" and int(item.count)==24,"Plural carrier and motion aliases preserve particle identity and count")
		check(built.semantic_source.objects[1].carrier=="electron" and built.receipt.source_normalizations.size()>=2,"Alias repair is recorded without another AI request")
		player.seek(.2)
		var before: Array=player.particle_samples(item)
		player.seek(1.)
		check(before!=player.particle_samples(item),"Electron field actually moves")
		player.seek(.2)
		check(before==player.particle_samples(item),"Electron motion is deterministic under seeking")
	for pair in [[" Electron ","electron"],["free_electrons","electron"],["conduction electrons","electron"],["charge packets","packet"],["dots","particle"]]:
		var result:=Semantic.compile(particle_scene(pair[0]))
		check(result.get("ok",false) and result.get("semantic_source",{}).get("objects",[{},{}])[1].get("carrier")==pair[1],"Supported unambiguous alias: "+str(pair[0]))
	for invalid in ["ion","protons","charge",42,{"kind":"electron"}]:
		var bad:=particle_scene(invalid)
		var rejected:=Semantic.compile(bad)
		check(not rejected.get("ok",false) and rejected.get("field")=="objects[1].carrier","Unsupported carrier reports exact authored field: "+str(invalid))
		var scope:=SemanticRepair.compiler_scope(bad,str(rejected.get("field","")),str(rejected.get("error","")))
		check(scope.size()==1 and scope[0].target=={"section":"object","id":"mobile_electrons","field":"carrier"},"Compiler repair is scoped to the offending carrier")
	var routed: Dictionary={"title":"Routed electron motion","objects":[{"id":"wire","shape":"path","size":[5,.3],"points":[[-2.5,0],[2.5,0]]},{"id":"mobile","shape":"particles","route":"wire","carrier":"free electrons","count":12}],"beats":[{"say":"Mobile electrons are represented along a conducting path.","focus":["wire","mobile"],"intent":"continuous"}]}
	var route_result:=Semantic.compile(routed)
	check(route_result.get("ok",false),"Named route defaults to directed flow instead of invalid thermal motion: "+str(route_result.get("error","")))
	if route_result.get("ok",false):
		var items: Array=route_result.slide.elements[0].scene.objects.filter(func(o):return o.type=="particles")
		check(items.size()==1 and items[0].motion=="flow" and items[0].carrier=="electron","Routed particles inherit their declared path")
	routed.objects[1].motion="thermal"
	check(Semantic.compile(routed).get("field","")=="objects[1].motion","Explicit thermal and route conflict is not silently reinterpreted")
	var raw: Dictionary={"version":2,"title":"Electron measurement","duration":4.,"objects":[{"id":"e","type":"particles","motion":"flow","carrier":"electrons","points":[[20,60],[480,60]],"count":4,"rate":.2}],"measurements":[{"id":"charge","type":"crossings","source":"e","at":.5,"start":0.,"end":4.,"direction":"total","weight":1.602176634e-19,"unit":"C"}]}
	var canonical:=Document.compile(raw)
	check(canonical.get("ok",false),"Direct renderer source accepts the same electron alias: "+str(canonical.get("error","")))
	if canonical.get("ok",false):check(canonical.scene.objects[0].carrier=="electron","Direct compiler canonicalizes electron semantics before validation")
	raw.measurements[0].weight=1.
	check(not Document.compile(raw).get("ok",false),"Plural electron spelling cannot bypass physical charge magnitude validation")
	raw.objects[0].carrier="particle"
	check(not Document.compile(raw).get("ok",false),"Generic particle markers cannot be counted as coulombs")
	raw.objects[0].carrier="ion"
	var invalid_runtime:=Document.compile(raw)
	check(not invalid_runtime.get("ok",false) and invalid_runtime.get("issues",[{}])[0].get("code")=="invalid_charge_carrier","Direct runtime error identifies invalid carrier field")

static func annotation_scene() -> Dictionary:
	return {"title":"Electric charge and its unit","objects":[{"id":"sample","shape":"sphere","size":[1.4,1.4],"material":"copper"}],"beats":[{"say":"Electric charge is measured in coulombs. The diagram identifies the unit without claiming a measured amount.","focus":["sample"],"intent":"inspect","annotations":[{"target":"sample","text":"Electric charge","quantity":"coulomb","unit":"C"}]}]}

func test_annotation_contract() -> void:
	for pair in [["coulomb","C"],["volts","V"],["amperes","A"],["ohms","Ω"],["newtons","N"],["seconds","s"],["degrees celsius","°C"],["meters per second","m/s"],["microcoulombs","µC"]]:
		var source:=annotation_scene()
		var label: Dictionary=source.beats[0].annotations[0]
		label.quantity=pair[0];label.unit=pair[1]
		var built:=Semantic.compile(source,source.beats[0].say)
		check(built.get("ok",false),"Unit-only annotation compiles: "+str(pair)+": "+str(built.get("error","")))
		if not built.get("ok",false):continue
		var objects: Array=built.slide.elements[0].scene.objects
		check(not objects.any(func(o):return o.type=="value") and objects.any(func(o):return o.type=="text" and o.get("text")=="Unit: "+str(pair[1])),"Unit caption never invents a numeric readout")
		check(not built.semantic_source.beats[0].annotations[0].has("quantity") and source.beats[0].annotations[0].quantity==pair[0],"Normalization preserves original source and exact narration")
		check(built.receipt.source_normalizations.any(func(row):return row.kind=="unit_only_annotation"),"Unit correction is recorded")
	var bare:=annotation_scene()
	bare.beats[0].annotations[0].erase("unit")
	var built:=Semantic.compile(bare)
	check(built.get("ok",false) and built.get("semantic_source",{}).get("beats",[{}])[0].get("annotations",[{}])[0].get("unit")=="C","Missing explicit unit gets recognized descriptive symbol")
	var valid:=annotation_scene()
	valid.model={"parameters":{"q":[2.,0.,5.]},"derived":{"charge":{"expression":"q","unit":"C"}}}
	valid.beats[0].say="In this illustrative model the charge is two coulombs."
	valid.beats[0].annotations[0].quantity="charge"
	valid.beats[0].annotations[0].erase("unit")
	built=Semantic.compile(valid)
	check(built.get("ok",false),"Declared numeric readout inherits model unit: "+str(built.get("error","")))
	if built.get("ok",false):
		var player:=Player.new()
		check(player.load_scene(built.slide.elements[0].scene),"Declared charge readout loads")
		var values: Array=player.scene.objects.filter(func(o):return o.type=="value")
		check(values.size()==1 and values[0].unit=="C" and is_equal_approx(player.property(values[0],"value"),2.),"Real charge value remains numerical")
	valid.beats[0].annotations[0].unit="coulombs"
	built=Semantic.compile(valid)
	check(built.get("ok",false) and built.semantic_source.beats[0].annotations[0].unit=="C","Equivalent unit spelling retains valid readout")
	valid.beats[0].annotations[0].unit="mA"
	var invalid:=Semantic.compile(valid)
	check(not invalid.get("ok",false) and invalid.get("field")=="beats[0].annotations[0].unit","Incompatible unit is not silently converted")
	var named:=annotation_scene()
	named.model={"parameters":{"coulomb":[3.,0.,4.]}}
	built=Semantic.compile(named)
	check(built.get("ok",false) and built.slide.elements[0].scene.objects.any(func(o):return o.type=="value" and o.quantity.name=="coulomb"),"Exact model declaration wins over unit vocabulary")
	var unknown:=annotation_scene()
	unknown.beats[0].annotations[0].quantity="missing_charge"
	unknown.beats[0].annotations.append({"target":"sample","text":"Current","quantity":"missing_current","unit":"A"})
	invalid=Semantic.compile(unknown)
	check(not invalid.get("ok",false) and invalid.get("field")=="beats[0].annotations[0].quantity" and invalid.get("issues",[]).size()==2,"All undefined annotations identify exact source fields")
	var scope:=SemanticRepair.compiler_scope(unknown,str(invalid.get("field","")),str(invalid.get("error","")),invalid.get("issues",[]))
	check(scope.size()==2 and scope[0].target.id=="beat1/annotation1" and scope[1].target.id=="beat1/annotation2","One patch can repair multiple missing readouts")
	var patched:=SemanticRepair.apply(unknown,scope,{"semantic_patch":[{"section":"annotation","id":"beat1/annotation1","field":"quantity","value":null},{"section":"annotation","id":"beat1/annotation2","field":"quantity","value":null}]})
	check(patched.get("ok",false) and Semantic.compile(patched.get("source",{})).get("ok",false),"Exact optional quantity removal retains text and unit")
	check(not SemanticRepair.apply(unknown,scope,{"semantic_patch":[{"section":"annotation","id":"beat1/annotation1","field":"text","value":"Invented claim"}]}).get("ok",false),"Quantity repair cannot change unrelated text")
	var salvage:=SemanticRepair.annotation_preview(unknown,invalid.get("issues",[]))
	check(not salvage.is_empty() and salvage.changes.size()==2 and Semantic.compile(salvage.source,unknown.beats[0].say).get("ok",false),"Local annotation salvage is structurally playable")
	var conflict:=annotation_scene()
	conflict.beats[0].annotations[0].unit="V"
	invalid=Semantic.compile(conflict)
	check(not invalid.get("ok",false) and invalid.get("field")=="beats[0].annotations[0].unit" and SemanticRepair.annotation_preview(conflict,invalid.get("issues",[])).is_empty(),"Conflicting units require correction instead of hidden salvage")

func test_native_mesh_cache() -> void:
	var geometry: Script=preload("res://scripts/procedural_animation/spatial_geometry.gd")
	for kind in ["sphere","cylinder","cone","box","torus","vector"]:
		var spec: Dictionary={"id":"cache_check","type":kind}
		var first: Mesh=geometry.primitive(spec,{})
		check(first!=null and first.get_surface_count()>0,"Native "+kind+" mesh exists")
		if first==null:continue
		var second: Mesh=geometry.primitive(spec,{})
		check(first==second,"Native "+kind+" shares immutable cached geometry")
	check(geometry.mesh_bytes>0 and geometry.mesh_bytes<=geometry.MESH_CACHE_BYTES,"Native mesh cache tracks its bounded vertex/index memory")

func native_frames() -> void:
	if OS.get_environment("LABVOLT_CAPTURE_VISUALS")!="1" or DisplayServer.get_name()=="headless":return
	var path:=OS.get_environment("LABVOLT_GEOMETRY_OUTPUT")
	if path.is_empty():return
	test_native_mesh_cache()
	for source in [atom(),mechanism(),resonance(),social_scene(),matrix_scene(),vessel_scene(),economics_scene(),belt_scene(),grip_scene(),overlay_scene(),biology_scene(),particle_scene(),annotation_scene()]:
		var compiled:=Semantic.compile(source)
		if not compiled.ok:continue
		var viewport:=SubViewport.new();viewport.size=Vector2i(960,520);viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
		root.add_child(viewport)
		var canvas:=Canvas.new();canvas.size=Vector2(960,520);canvas.show_progress=false;viewport.add_child(canvas)
		var player:=Player.new()
		if not player.load_scene(compiled.slide.elements[0].scene):viewport.queue_free();continue
		for beat in compiled.slide.beats:
			var interval: Array=beat.animation_windows.visual
			for fraction in [.05,.5,.9]:
				player.seek(lerpf(float(interval[0]),float(interval[1]),fraction));player.playing=false
				canvas.show_checkpoint("semantic_plan",player.snapshot())
				for tick in 3:await process_frame
				await RenderingServer.frame_post_draw
				var image:=viewport.get_texture().get_image()
				check(not image.is_empty(),"Native semantic plan produces actual pixels")
				if not image.is_empty():check(image.save_png(path.path_join("semantic_plan_"+str(source.title).replace(" ","_")+"_"+str(beat.id)+"_"+str(fraction)+".png"))==OK,"Semantic frame saved")
				for id in canvas.spatial_views:
					var spatial_view: SubViewport=canvas.spatial_views[id]
					for entry in spatial_view.entries.values():
						if entry.drawable is MeshInstance3D:check(entry.drawable.mesh!=null and entry.drawable.mesh.get_surface_count()>0,"Native scene has every declared drawable mesh")
					var evidence: Dictionary=spatial_view.framing_evidence()
					check(evidence.tested>0 and evidence.outside.is_empty() and evidence.clipped.is_empty(),"Native overview keeps moving meshes in frame: "+str(evidence))
		viewport.queue_free();await process_frame

func test_live_authoring_contract() -> void:
	var contract=preload("res://scripts/procedural_animation/semantic_authoring_contract.gd")
	var schema: Dictionary=contract.response_format().schema
	check(schema.properties.objects.items.properties.shape.enum==contract.SHAPES and schema.properties.beats.items.properties.intent.enum==contract.INTENTS,"Provider schema shares the exact compiler vocabulary")
	check(schema.properties.objects.items.properties.keys().size()==contract.OBJECT_FIELDS.size()+1,"Provider schema covers all canonical object fields")
	var source: Dictionary={"title":"Real provider vocabulary","objects":[{"id":"vault","shape":"path","label":"Stone vault","material":"stone","points":[[-1,0],[0,1],[1,0]]},{"id":"battery","shape":"component","label":"Battery","material":"schematic","placement":{"beside":"vault","side":"right"}},{"id":"resistor","shape":"component","label":"Resistor","placement":{"beside":"battery"}}],"beats":[{"say":"The illustration identifies a stone vault beside two circuit symbols.","focus":["vault","battery","resistor"],"intent":"relationship"}]}
	var built:=Semantic.compile(source)
	check(built.get("ok",false),"Known vocabulary and nested placement compile: "+str(built.get("error","")))
	if built.get("ok",false):
		check(built.semantic_source.objects[1].symbol=="battery" and built.semantic_source.objects[2].symbol=="resistor","Component names resolve to their actual symbols")
		check(built.semantic_source.beats[0].intent=="static_relationship" and not built.semantic_source.objects[1].has("placement"),"Alias normalization preserves placement and intent")
	var invalid:=source.duplicate(true)
	invalid.objects[0].material="unknown_unverified_material"
	invalid.objects[0].erase("points")
	invalid.objects[1].symbol="not_a_symbol"
	var rejected:=Semantic.compile(invalid)
	check(not rejected.get("ok",false) and rejected.get("issues",[]).size()>=3,"Batch preflight finds independent field errors together")
	var atom_source:=atom()
	atom_source.objects[0].material="copper"
	var clearer:=Semantic.compile(atom_source)
	check(clearer.get("ok",false),"Recognizable atom glyph compiles")
	if clearer.get("ok",false):
		check(clearer.semantic_source.objects[0].shape=="atom" and clearer.semantic_source.objects[0].material=="atom_outline" and clearer.semantic_source.objects[2].material=="electron","Atoms and electrons have distinct schematic identities")
	var people: Dictionary={"title":"A person and phone","objects":[{"id":"you","shape":"custom","label":"You"},{"id":"phone","shape":"component","label":"Phone","attach":"you","side":"right"}],"beats":[{"say":"A person can hold a phone while waiting at a stop.","focus":["you","phone"],"intent":"inspect"}]}
	built=Semantic.compile(people)
	check(built.get("ok",false),"Recognizable human and phone replace missing generic geometry: "+str(built.get("error","")))
	if built.get("ok",false):
		var ids: Dictionary=built.receipt.identities
		var objects: Array=built.slide.elements[0].scene.objects
		check(objects.any(func(row):return row.id==ids.you.body+"_torso") and objects.any(func(row):return row.id==ids.phone.body+"_screen"),"Human and phone have defining geometry, not text placeholders")
	people.objects[1].erase("side")
	built=Semantic.compile(people)
	check(built.get("ok",false),"Implicitly held phone compiles: "+str(built.get("error","")))
	if built.get("ok",false):
		var ids: Dictionary=built.receipt.identities
		var player:=Player.new()
		check(player.load_scene(built.slide.elements[0].scene),"Handheld phone loads in playback")
		var person: Dictionary=player.objects[ids.you.group]
		var phone: Dictionary=player.objects[ids.phone.group]
		var offset: Vector2=(player.object_pose(person,false).transform as Transform2D).affine_inverse()*player.object_pose(phone,false).transform.origin
		check(phone.parent==person.id and offset.x>0. and offset.y<0. and offset.length()<40.,"Implicit phone is attached inside the human silhouette at the hand")
		check(player.objects.has(ids.you.body+"_forearm_r"),"Human has a bent arm reaching the phone")
	var route: Dictionary={"title":"Count charge crossing a line","objects":[{"id":"wire","shape":"line","size":[4,.3],"material":"metal"},{"id":"marker","shape":"line","points":[[0,-.4],[0,.4]],"attach":"wire","side":"center","overlap":["wire"]},{"id":"packets","shape":"particles","carrier":"packet","route":"wire","motion":"flow","count":4}],"beats":[{"say":"Illustrative charge packets pass the marked point on this wire.","focus":["wire","marker","packets"],"intent":"continuous"}]}
	built=Semantic.compile(route)
	check(built.get("ok",false),"Line used as a route becomes an actual path: "+str(built.get("error","")))
	if built.get("ok",false):
		var marker: String=built.receipt.identities.marker.body
		var rows: Array=built.slide.elements[0].scene.objects.filter(func(row):return row.id==marker)
		check(rows.size()==1 and absf(float(rows[0].width))<.001 and float(rows[0].height)>0.,"Explicit vertical line endpoints survive compilation")

func test_clipping_diagnostics_and_repeat_layout() -> void:
	var scene: Dictionary={"version":2,"title":"Brief clipping keyframe","duration":8.,"objects":[{"id":"body","type":"circle","x":450,"y":250,"radius":25},{"id":"label","type":"text","text":"Moving label","x":300,"y":250,"width":200,"font":24,"tracks":{"x":[[0.,300.],[.17,950.],[.35,300.],[8.,300.]]}}]}
	var quality:=Document.quality_report(scene)
	check(not quality.ok and quality.issues.any(func(issue):return issue.field=="label" and issue.get("code")=="moving_label_clipping" and "Moving label clips" in issue.message and absf(float(issue.get("time",-1.))-.17)<.001),"Brief authored label keyframe is rejected with the specific label diagnostic")
	scene.objects[1].tracks.x[1][1]=650.
	check(Document.quality_report(scene).ok,"A label staying inside the artwork passes")
	var connection: Dictionary={"version":2,"title":"Brief connection clipping","duration":8.,"objects":[{"id":"body","type":"circle","x":250,"y":280,"radius":20},{"id":"first","type":"group","x":150,"y":240,"sockets":{"tip":[0,0]}},{"id":"last","type":"group","x":450,"y":260,"sockets":{"tip":[0,0]},"tracks":{"x":[[0.,450.],[.17,1000.],[.35,450.],[8.,450.]]}},{"id":"wire","type":"path","stroke":4.,"connection":{"from":{"object":"first","socket":"tip"},"to":{"object":"last","socket":"tip"},"route":"straight"}}]}
	quality=Document.quality_report(connection)
	check(not quality.ok and quality.issues.any(func(issue):return issue.field=="wire" and issue.get("code")=="moving_connection_clipping" and "Moving connection clips" in issue.message),"Moving connected geometry has its own clipping diagnostic")
	connection.objects[2].tracks.x[1][1]=800.
	check(Document.quality_report(connection).ok,"A connected path staying inside the artwork passes")
	var source: Dictionary={"title":"A row of people between two landmarks","objects":[{"id":"sign","shape":"sign","size":[.7,1.5]},{"id":"crowd","shape":"human","count":3,"pattern":"row","size":[.6,1.4],"beside":"sign"},{"id":"building","shape":"building","size":[1.6,1.5],"beside":"crowd"}],"beats":[{"say":"The people stand between the bus stop sign and the building.","focus":["sign","crowd","building"],"intent":"inspect"}]}
	var built:=Semantic.compile(source)
	check(built.get("ok",false) and built.get("receipt",{}).get("layout_check",{}).get("ok",false),"Row layout reserves the entire repeated group: "+str(built.get("error",""))+" "+str(built.get("receipt",{}).get("layout_check",{}).get("issues",[])))
	check(Document._model_id("wheel_turns_per_crank_turn") and Document._model_id(&"wheel_turns_per_crank_turn") and Document._model_id("a".repeat(64)),"String and StringName descriptive identifiers are accepted directly")
	for invalid_name in ["", "1current", "_current", "Current", "current-a", "current\n", "a".repeat(65), "café"]:
		check(not Document._model_id(invalid_name),"Invalid or oversized shared name is rejected: "+JSON.stringify(invalid_name))
	var graph:=resonance()
	var old: Dictionary=graph.model.derived.current
	graph.model.derived.erase("current")
	graph.model.derived.wheel_turns_per_crank_turn=old
	graph.objects[0].model="wheel_turns_per_crank_turn"
	built=Semantic.compile(graph)
	check(built.get("ok",false),"Descriptive shared model identifier is admitted without truncating formula references: "+str(built.get("error","")))
	var json_graph: Variant=JSON.parse_string(JSON.stringify(graph))
	check(Semantic.compile(json_graph).get("ok",false),"Equivalent JSON-authored shared model compiles")
	var explicit_name: Dictionary=resonance()
	explicit_name.model.derived={&"wheel_turns_per_crank_turn":old}
	explicit_name.objects[0].model="wheel_turns_per_crank_turn"
	built=Semantic.compile(explicit_name)
	check(built.get("ok",false),"Explicit StringName model declaration compiles: "+str(built.get("error","")))
	if built.get("ok",false):
		var player:=Player.new()
		check(player.load_scene(built.slide.elements[0].scene),"Descriptive shared model survives runtime loading")
		check(absf(player.sample_point(built.receipt.identities.response.body,1./(TAU*sqrt(.01*.0001))).y-1.)<.001,"Canonicalized name still computes the correct resonance peak")
		check(built.slide.elements[0].scene.derived.keys().all(func(key):return key is String),"Canonical model declaration keys are ordinary Strings")
	var malformed: Dictionary=resonance()
	malformed.model.derived[123]=old
	check(not Semantic.compile(malformed).get("ok",false),"Non-text model declaration is not silently converted into an identifier")
	graph.objects[0].model="a".repeat(65)
	graph.model.derived[graph.objects[0].model]=old
	check(not Semantic.compile(graph).get("ok",false),"Shared identifier budget remains bounded")
	check(not Document._object_id("a".repeat(25)) and not Document._id("a".repeat(25)),"Existing object and socket identity budgets are unchanged")

func test_recorded_provider_plans() -> void:
	var cases: Variant=JSON.parse_string(FileAccess.get_file_as_string("res://tests/procedural_animation/recorded_live_semantic_plans.json"))
	check(cases is Array and cases.size()==8,"All eight original provider plans are present")
	if not cases is Array:return
	var complete:=0
	var direct:=0
	for fixture: Dictionary in cases:
		var plan: Dictionary=fixture.plan
		var original:=JSON.stringify(plan)
		var script: String=" ".join(plan.beats.map(func(beat):return str(beat.say)))
		var direct_result:=Semantic.compile(plan,script)
		print("RECORDED_DIRECT "+JSON.stringify({"title":plan.title,"compiled":direct_result.get("ok",false),"error":direct_result.get("error",""),"layout":direct_result.get("receipt",{}).get("layout_check",{}).get("issues",[])}))
		var recovered:=Recovery.recover(plan,script)
		check(JSON.stringify(plan)==original,"Recorded plan stays immutable")
		check(recovered.get("available",0)>0,plan.title+": recorded source yields real renderable artwork")
		check(recovered.get("narration","")==script,plan.title+": exact original narration retained")
		if recovered.get("complete",false):complete+=1
		if recovered.get("kind")=="full_source_preview":direct+=1
		for section: Dictionary in recovered.get("scenes",[]):
			if section.result.is_empty():continue
			var built: Dictionary=section.result.compiled
			var scene: Dictionary=built.slide.elements[0].scene
			check(built.narration==section.narration,plan.title+": recovered scene matches its original narration beat")
			var player:=Player.new()
			check(player.load_scene(scene),plan.title+": recovered scene is accepted by runtime")
			check(scene.objects.any(func(row):return row.type not in ["text","group","camera","value"]),plan.title+": recovered preview includes non-text artwork")
		print("RECORDED_PLAN "+JSON.stringify({"title":plan.title,"kind":recovered.get("kind"),"available":recovered.get("available",0),"planned":recovered.get("scenes",[]).size(),"complete":recovered.get("complete",false)}))
	check(complete==8,"Every recorded narration has playable artwork throughout")
	for fixture: Dictionary in cases:
		var plan: Dictionary=fixture.plan
		if "bus stop" in str(plan.title).to_lower():
			var built:=Semantic.compile(plan)
			check(built.get("ok",false),"Recorded bus-stop scene compiles")
			if built.get("ok",false):
				var issues: Array=built.receipt.layout_check.issues
				check(not issues.any(func(issue):return issue.code=="unintended_overlap" and issue.field is Array and "phone" in issue.field),"Handheld phone no longer overlaps unrelated people in the original scene: "+str(issues))
		if "hand pump" in str(plan.title).to_lower() or "moon phases" in str(plan.title).to_lower():
			var built:=Semantic.compile(plan)
			check(built.get("ok",false),plan.title+": authored motion compiles without replacing the story")
			if built.get("ok",false):check(built.receipt.source_normalizations.size()>0,plan.title+": explicit normalization receipt retained")
	for fixture: Dictionary in cases:
		var retry: Dictionary=fixture.get("retry_reply",{})
		if not retry.get("beats") is Array:continue
		var script: String=" ".join(retry.beats.map(func(beat):return str(beat.say)))
		var candidate:=Recovery.recover(retry,script)
		print("RECORDED_RETRY "+JSON.stringify({"title":retry.title,"available":candidate.get("available",0),"planned":candidate.get("scenes",[]).size(),"complete":candidate.get("complete",false)}))
		# Malformed secondary plans need not replace a better first plan.
		# Every usable recovered section must retain its exact narration.
		for section in candidate.get("scenes",[]):
			if not section.result.is_empty():check(section.result.compiled.narration==section.narration,"Secondary recovery preserves the actual beat")
	print("RECORDED_CORPUS direct=%d complete=%d total=%d"%[direct,complete,cases.size()])

func native_recorded_frames() -> void:
	if OS.get_environment("LABVOLT_CAPTURE_VISUALS")!="1" or DisplayServer.get_name()=="headless":return
	var path:=OS.get_environment("LABVOLT_GEOMETRY_OUTPUT")
	if path.is_empty():return
	var cases: Variant=JSON.parse_string(FileAccess.get_file_as_string("res://tests/procedural_animation/recorded_live_semantic_plans.json"))
	if not cases is Array:return
	var frame_count:=0
	for i in cases.size():
		var plan: Dictionary=cases[i].plan
		var script: String=" ".join(plan.beats.map(func(beat):return str(beat.say)))
		var recovered:=Recovery.recover(plan,script)
		var sections: Array=recovered.get("scenes",[])
		for j in sections.size():
			var section: Dictionary=sections[j]
			if section.result.is_empty():continue
			var built: Dictionary=section.result.compiled
			var player:=Player.new()
			if not player.load_scene(built.slide.elements[0].scene):
				check(false,"Recorded frame source loads");continue
			var viewport:=SubViewport.new();viewport.size=Vector2i(960,520);viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
			root.add_child(viewport)
			var canvas:=Canvas.new();canvas.size=Vector2(960,520);canvas.show_progress=false;viewport.add_child(canvas)
			for k in built.slide.beats.size():
				var interval: Array=built.slide.beats[k].animation_windows.visual
				player.seek(lerpf(float(interval[0]),float(interval[1]),.5));player.playing=false
				canvas.show_checkpoint("recorded_plan",player.snapshot())
				for tick in 3:await process_frame
				await RenderingServer.frame_post_draw
				var image:=viewport.get_texture().get_image()
				check(not image.is_empty(),"Recorded generation renders real pixels")
				if not image.is_empty():
					check(image.save_png(path.path_join("recorded_%02d_section_%02d_beat_%02d.png"%[i+1,j+1,k+1]))==OK,"Recorded frame saved")
					frame_count+=1
			viewport.queue_free();await process_frame
	print("RECORDED_NATIVE_FRAMES count=%d"%frame_count)

func test_route_motion_and_assembly() -> void:
	var source: Dictionary={"title":"Air enters a chamber","objects":[{"id":"chamber","shape":"box","material":"glass"},{"id":"inlet_valve","shape":"component","label":"Inlet valve","beside":"chamber","side":"left"},{"id":"inlet_path","shape":"path","label":"Air inlet"},{"id":"air","shape":"particles","carrier":"particle","motion":"flow","route":"inlet_path"}],"links":[{"from":"chamber","to":"inlet_valve"}],"beats":[{"say":"Air enters the chamber through the inlet.","focus":["chamber","inlet_valve","air"],"intent":"process","actions":[{"op":"follow","target":"air","path":"inlet_path","to":1}]}]}
	var built:=Semantic.compile(source)
	check(built.get("ok",false),"A missing path resolves from its unique declared inlet endpoints: "+str(built.get("error","")))
	if built.get("ok",false):
		var player:=Player.new()
		check(player.load_scene(built.slide.elements[0].scene),"Endpoint flow loads")
		var ids: Dictionary=built.receipt.identities
		var route: Dictionary=player.objects[ids.inlet_path.body]
		check(route.connection.from.object==ids.inlet_valve.group and route.connection.to.object==ids.chamber.group,"Inlet direction follows declared components")
		var air: Dictionary=player.objects[ids.air.body]
		player.seek(.2)
		var before: Array=player.particle_samples(air)
		player.seek(1.)
		check(player.particle_samples(air)!=before,"Routed air actually flows")
	var belt:=belt_scene()
	belt.objects.append({"id":"holder","shape":"group","size":[3,3],"beside":"driver","clearance":.7})
	belt.objects[1].erase("beside");belt.objects[1].erase("clearance");belt.objects[1].inside="holder"
	built=Semantic.compile(belt)
	check(built.get("ok",false),"Belt supports a sprocket held by a fixed assembly: "+str(built.get("error","")))
	belt.beats[1].actions.append({"op":"move","target":"holder","direction":"right","distance":.5})
	check(not Semantic.compile(belt).get("ok",false),"A moving belt ancestor still fails physical admission")

func test_recognizable_geometry() -> void:
	var source: Dictionary={"title":"Objects at a stop","objects":[{"id":"bench","shape":"box","label":"Bench"},{"id":"stop_sign","shape":"rectangle","label":"Bus stop sign","beside":"bench"},{"id":"safe_place","shape":"rectangle","label":"Staffed place","beside":"stop_sign"},{"id":"you","shape":"custom","label":"You","beside":"bench","side":"left"}],"beats":[{"say":"A person waits by a bench and a bus stop sign.","focus":["bench","stop_sign","you"],"intent":"introduce"},{"say":"The person moves toward the staffed building without walking through it.","focus":["you","safe_place"],"intent":"process","actions":[{"op":"move","target":"you","to":"safe_place"}]}]}
	var built:=Semantic.compile(source)
	check(built.get("ok",false),"Recognizable setting compiles: "+str(built.get("error","")))
	if built.get("ok",false):
		check(built.semantic_source.objects[0].shape=="bench" and built.semantic_source.objects[1].shape=="bus_sign" and built.semantic_source.objects[2].shape=="building","Ordinary named objects use meaningful silhouettes")
		check(built.semantic_source.beats[1].actions[0].op=="approach","Approaching a solid does not require moving into it")
	var cycle: Dictionary={"title":"Relative architectural layout","objects":[{"id":"wall","shape":"rectangle","above":"pier"},{"id":"arch","shape":"path","beside":"wall","side":"right","points":[[-.5,0],[.5,0]]},{"id":"pier","shape":"rectangle","below":"arch"}],"beats":[{"say":"The arch spans from the wall toward the outside pier.","focus":["wall","arch","pier"],"intent":"inspect"}]}
	built=Semantic.compile(cycle)
	check(built.get("ok",false),"A redundant directional placement cycle is resolved locally: "+str(built.get("error","")))
	if built.get("ok",false):
		var player:=Player.new();player.load_scene(built.slide.elements[0].scene)
		var ids: Dictionary=built.receipt.identities
		var wall: Vector2=player.object_pose(player.objects[ids.wall.group],false).transform.origin
		var pier: Vector2=player.object_pose(player.objects[ids.pier.group],false).transform.origin
		check(wall.y<pier.y and wall.x<pier.x,"Resolved wall remains above and left of pier")
	var bad:=cycle.duplicate(true);bad.objects[1].erase("beside");bad.objects[1].above="wall";bad.objects[1].erase("side");bad.objects[2].erase("below");bad.objects[2].above="arch"
	check(not Semantic.compile(bad).get("ok",false),"Contradictory directional cycles are not silently erased")

func run() -> void:
	create_timer(120.).timeout.connect(func():quit(1))
	test_atom();test_mechanism();test_model();test_path_follow();test_spatial_semantics();test_beat_layout();test_scoped_repair();test_asset_and_layout();test_limits();test_directed_views_and_native_focus();test_mechanical_transmission();test_rigid_grasp();test_shared_plot_and_assets();test_particle_contract();test_annotation_contract();test_live_authoring_contract();test_clipping_diagnostics_and_repeat_layout();test_route_motion_and_assembly();test_recognizable_geometry();test_recorded_provider_plans();test_benchmarks()
	await native_frames()
	await native_recorded_frames()
	print("SEMANTIC_PLAN "+("PASS" if failures.is_empty() else "FAIL")+" checks="+str(checks))
	quit(0 if failures.is_empty() else 1)
