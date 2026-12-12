extends SceneTree
const Field=preload("res://scripts/campus/facilities/circuit_studio/precision_magnetics.gd")
const P=preload("res://scripts/campus/facilities/circuit_studio/precision_model.gd")
const M=preload("res://scripts/campus/facilities/circuit_studio/precision_mechanics.gd")
const E=preload("res://scripts/campus/facilities/circuit_studio/precision_electrical.gd")
const R=preload("res://scripts/campus/facilities/circuit_studio/precision_runtime.gd")
var checks:=0
var errors: Array=[]
func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:errors.append(label);push_error(label)
func _initialize() -> void:call_deferred("run")
func run() -> void:
	_coupled_fixture()
	var sphere:=Field.demagnetization(Vector3.ONE)
	check(sphere.distance_to(Vector3.ONE/3.0)<.00001,"Spherical demagnetizing factors are one third")
	var plate:=Field.demagnetization(Vector3(1,.05,1))
	check(plate.y>.8 and absf(plate.x+plate.y+plate.z-1.0)<.00001,"Thin plate resists normal magnetization")
	var a:=PackedVector3Array([Vector3.ZERO])
	var b:=PackedVector3Array([Vector3(.02,.04,.01)])
	var ma:=Vector3(0,1,0);var mb:=Vector3(.5,0,.1)
	var wrench:=Field.pair_wrench(a,b,ma,mb,a[0],b[0],.003)
	var balance: Vector3=wrench.torque_a+wrench.torque_b+(b[0]-a[0]).cross(wrench.force)
	check(balance.length()<.000001,"Softened kernel conserves pair angular momentum")
	var reverse:=Field.pair_wrench(b,a,mb,ma,b[0],a[0],.003)
	check((Vector3(wrench.force)+Vector3(reverse.force)).length()<.000001,"Magnetic force is reciprocal")
	var design:=P.empty("Real coil attraction")
	var coil:=M.component("coil",Vector3(0,.2,0))
	var iron:=P.block("iron",Vector3(0,.245,0),Vector3(.01,.01,.01))
	var battery:=E.make_part("battery",Vector3(.25,.2,0))
	design.parts=[coil,iron,battery];design.simulation={"fixed":true,"gravity":0.0};design.wires=[]
	for pair in [[battery,0,coil,0],[coil,1,battery,1]]:
		design.wires.append(E.new_wire({"part":pair[0].id,"pin":"p"+str(pair[1])},{"part":pair[2].id,"pin":"p"+str(pair[3])}))
	design=P.with_contacts(design)
	var runtime:=R.new();var issue:=runtime.configure(design)
	check(issue.is_empty(),"Actual battery and coil circuit configures: "+issue)
	if issue.is_empty():
		for i in 4:runtime.advance(.008)
		var state:=runtime.snapshot()
		check(absf(float(state.measurements[coil.id].current))>.001,"Coil moment uses measured circuit current")
		check(float(state.measurements.get(iron.id,{}).get("magnetic_force",0.0))>0.0 and runtime._bodies[1].velocity.y<0.0,"Powered coil pulls loose iron without a special magnetic joint")
		runtime.close()
	# Permanent magnet passing a coil changes its flux and back EMF.
	var magnet:=P.block("permanent_magnet",Vector3(0,.25,0),Vector3(.02,.02,.02))
	var engine:=Field.new();engine.configure({"parts":[coil,magnet],"joints":[]})
	var poses: Dictionary={coil.id:P.pose(coil),magnet.id:P.pose(magnet)}
	engine.forces(poses,{}, {},{},.01)
	poses[magnet.id].origin.y-=.005
	engine.forces(poses,{}, {},{},.01)
	check(absf(float(engine.emfs.get(coil.id,0.0)))>.000001,"Moving permanent magnet induces actual coil voltage")
	if errors.is_empty():print("PRECISION_MAGNETIC_MATERIAL_PASS ",checks)
	else:print("PRECISION_MAGNETIC_MATERIAL_FAIL ",checks," ",errors)
	quit(0 if errors.is_empty() else 1)

func _coupled_fixture() -> void:
	var a:=M.component("coil",Vector3(0,.2,0))
	var b:=M.component("coil",Vector3(0,.29,0))
	var field:=Field.new()
	field.configure({"parts":[a,b],"joints":[],"simulation":{"advanced_magnetics":true}})
	var poses: Dictionary={a.id:P.pose(a),b.id:P.pose(b)}
	field.forces(poses,{a.id:{"current":1.0}}, {},{},.008)
	var coefficient:=float(field.mutuals.get(a.id,{}).get(b.id,0.0))
	check(coefficient>0.0 and is_equal_approx(coefficient,float(field.mutuals.get(b.id,{}).get(a.id,0.0))),"Spatial coil induction is reciprocal")
	if coefficient<=0.0:return
	var Solver=preload("res://scripts/electronics_solver.gd")
	var solver:=Solver.new()
	var parts: Array=[
		{"id":"source","kind":"V","a":"s","b":"g","value":5.0,"resistance":.1},
		{"id":"primary","kind":"L","a":"s","b":"g","value":.02,"resistance":1.0,"mutuals":{"secondary":coefficient}},
		{"id":"secondary","kind":"L","a":"x","b":"y","value":.02,"resistance":1.0,"mutuals":{"primary":coefficient}},
		{"id":"load","kind":"R","a":"x","b":"y","value":10.0}]
	var result:=solver.solve(parts,[],.0005)
	check(result.ok and absf(float(result.get("i",{}).get("load",0.0)))>1e-9,"Mutual induction drives an isolated secondary through the real matrix")
	parts[2].mutuals={"primary":coefficient*2.0}
	check(not solver.solve(parts,[],.0005).ok,"Nonreciprocal weak coupling is rejected by relative tolerance")
	parts[2].mutuals={}
	check(not solver.solve(parts,[],.0005).ok,"Missing reverse coupling is rejected")
	poses[b.id].origin.y+=.5
	field.forces(poses,{a.id:{"current":1.0}}, {},{},.008)
	check(absf(float(field.emfs.get(b.id,0.0)))>1e-9,"Separating energized coils induces geometry-motion EMF")
	solver.release_native()
