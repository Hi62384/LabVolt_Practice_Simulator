extends SceneTree
## Real Mono kernel ownership through reusable circuit and precision runtimes.
## No explicit GC, crash filtering or engine-error allowlist in this fixture.
const P=preload("res://scripts/campus/facilities/circuit_studio/precision_model.gd")
const Runtime=preload("res://scripts/campus/facilities/circuit_studio/precision_runtime.gd")
const Solver=preload("res://scripts/electronics_solver.gd")
const Station=preload("res://scripts/dc_station.gd")
const DCLab=preload("res://scripts/dc_lab.gd")
const ElectronicsUI=preload("res://scripts/electronics_ui.gd")
const ACBridge=preload("res://scripts/ac_supply_bridge.gd")
const State=preload("res://scripts/lab_state.gd")
var failures:=0

func _initialize() -> void:call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if not ok:failures+=1;printerr("FAIL ",message)

func activate(solver: RefCounted) -> void:
	var result: Dictionary=solver.solve([{"id":"s","kind":"V","a":"p","b":"g","value":5.0},{"id":"r","kind":"R","a":"p","b":"g","value":1000.0}],[],.001)
	check(result.get("ok",false) and is_instance_valid(solver.linear_kernel),"Real native circuit solve")

func _run() -> void:
	var lab:=DCLab.new()
	var bench:=Station.new()
	var ac:=ACBridge.new(State.new())
	lab.benches=[bench]
	lab.ac_bridges=[ac]
	activate(bench.solver)
	activate(ac.solver)
	bench.solver.network_solver=Solver.new()
	var coupled: RefCounted=bench.solver.network_solver
	activate(coupled)
	bench.coupled_cache={"solver":coupled}
	root.add_child(lab)
	lab.set_process(false)
	# Simulate the exact permanent scene-exit cleanup with retained references
	# to demonstrate that release does not rely on the CLR or GD refcounts.
	lab.free()
	check(bench.solver.linear_kernel==null and ac.solver.linear_kernel==null and coupled.linear_kernel==null,"Lab exit releases all owned native solvers")
	activate(bench.solver)
	bench.release_native()
	var ui:=ElectronicsUI.new()
	var preview: RefCounted=ui.design_preview
	activate(preview.solver)
	root.add_child(ui)
	ui.set_process(false)
	ui.free()
	check(preview.solver.linear_kernel==null,"Editor exit releases its preview solver")
	var runtime:=Runtime.new()
	var design: Dictionary=P.demonstration()
	for i in 4:
		var issue: String=runtime.configure(design)
		check(issue.is_empty(),"Configure precision simulation "+str(i))
		if not issue.is_empty():break
		var mechanical: RefCounted=runtime.mechanical
		var environment: RefCounted=runtime._environment
		check(is_instance_valid(mechanical._kernel) and is_instance_valid(environment._fast_kernel),"Real Mono mechanical and contact kernels allocated")
		runtime.advance(.01)
		runtime.close()
		runtime.close()
		check(mechanical._kernel==null and environment._fast_kernel==null,"Repeated close releases both retained kernel owners")
	runtime.close()
	print("NATIVE_KERNEL_LIFECYCLE ", "PASS" if failures==0 else "FAIL ",failures)
	quit(failures)
