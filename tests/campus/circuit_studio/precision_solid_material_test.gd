extends SceneTree
const Solid=preload("res://scripts/campus/facilities/circuit_studio/precision_solid_fem.gd")
const P=preload("res://scripts/campus/facilities/circuit_studio/precision_model.gd")
const R=preload("res://scripts/campus/facilities/circuit_studio/precision_runtime.gd")
const Deform=preload("res://scripts/campus/facilities/circuit_studio/precision_deformation.gd")
var checks:=0
var errors: Array=[]
func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:errors.append(label);push_error(label)
func _initialize() -> void:call_deferred("run")
func run() -> void:
	_fatigue_fixture()
	var size:=Vector3(.1,.04,.04)
	var solid:=Solid.new()
	check(solid.configure(size,.3,[{"face":0}]),"Conforming tetrahedra produce a positive definite constrained stiffness")
	var loads: Array=[{"point":Vector3(.05,0,0),"force":Vector3(100,0,0)}]
	var result:=solid.solve(2e9,Vector3.ZERO,loads)
	check(not result.is_empty() and result.deflection>0.0 and result.tension>0.0,"Axial load produces finite tensile deformation")
	var steel:=solid.solve(200e9,Vector3.ZERO,loads)
	check(absf(float(result.deflection)/float(steel.deflection)-100.0)<.001,"Elastic displacement is inversely proportional to modulus")
	var reversed:=solid.solve(2e9,Vector3.ZERO,[{"point":Vector3(.05,0,0),"force":Vector3(-100,0,0)}])
	check(absf(float(reversed.deflection)-float(result.deflection))<1e-8 and reversed.compression>0.0,"Reversing axial force reverses stress without changing elastic compliance")
	var plate:=Solid.new()
	size=Vector3(.2,.02,.12)
	check(plate.configure(size,.3,[{"face":0},{"face":1}]),"Plate with opposing supported faces is solvable")
	var loaded:=plate.solve(2e9,Vector3.ZERO,[{"point":Vector3(0,.01,0),"force":Vector3(0,-100,0)}])
	var center:=Solid.index(1,2,1)
	check(loaded.displacements[center].y<0.0,"Plate bends between supports")
	check(loaded.displacements[Solid.index(0,2,1)]==Vector3.ZERO and loaded.displacements[Solid.index(2,2,1)]==Vector3.ZERO,"Both supported faces remain fixed")
	var offsets: Array=[]
	for displacement in loaded.displacements:offsets.append(P.encode(displacement))
	var data: Dictionary={"mode":"solid","nodes":offsets}
	check(Deform.mesh(size,data).get_surface_count()==1,"Solid mesh generated from solved displacements")
	var deformed:=P.block("nylon",Vector3(0,.3,0),size);deformed.deformation=data
	check(P.collision_shapes(deformed).size()==8,"Solid collision follows the deformed cells")
	# Real connected two-support fixture; neither load nor stress is faked
	# through a manually assigned result dictionary.
	var design:=P.empty("Two-support plate")
	var base:=P.block("steel",Vector3(0,.025,0),Vector3(.3,.05,.2))
	var left:=P.block("steel",Vector3(-.12,.12,0),Vector3(.04,.14,.12))
	var right:=P.block("steel",Vector3(.12,.12,0),Vector3(.04,.14,.12))
	var span:=P.block("nylon",Vector3(0,.18,0),Vector3(.2,.02,.12))
	var weight:=P.block("steel",Vector3(0,.215,0),Vector3(.06,.05,.06))
	design.parts=[base,left,right,span,weight];design.simulation={"fixed":true,"gravity":9.81};design=P.with_contacts(design)
	var runtime:=R.new()
	var issue:=runtime.configure(design)
	check(issue.is_empty(),"Mounted two-support plate configures: "+issue)
	if issue.is_empty():
		runtime.advance(.008)
		var state:=runtime.snapshot()
		var reading: Dictionary=state.measurements.get(span.id,{})
		check(reading.get("structural_model","")=="solid" and float(reading.get("stress_pa",0.0))>0.0,"Real redundant support path uses 3D solid stiffness")
		check(P.center(state.parts[3]).is_equal_approx(P.center(span)),"Plate rest coordinate remains anchored")
		runtime.close()
	if errors.is_empty():print("PRECISION_SOLID_MATERIAL_PASS ",checks)
	else:print("PRECISION_SOLID_MATERIAL_FAIL ",checks," ",errors)
	quit(0 if errors.is_empty() else 1)

func _fatigue_fixture() -> void:
	var S=preload("res://scripts/campus/facilities/circuit_studio/precision_structural.gd")
	var steady: Dictionary={}
	for i in 1000:S.fatigue_step(steady,80.0,100.0)
	check(float(steady.get("fatigue",0.0))==0.0,"Steady elastic load does not invent fatigue cycles")
	var cyclic: Dictionary={}
	for i in 1000:S.fatigue_step(cyclic,80.0 if i%2==0 else -80.0,100.0)
	check(float(cyclic.get("fatigue",0.0))>.1 and float(cyclic.get("fatigue_cycles",0.0))>100.0,"Reversed stress accumulates Miner fatigue")
	var gentle: Dictionary={}
	for i in 1000:S.fatigue_step(gentle,10.0 if i%2==0 else -10.0,100.0)
	check(float(gentle.get("fatigue",0.0))==0.0,"Small cycles remain below the illustrative endurance threshold")
