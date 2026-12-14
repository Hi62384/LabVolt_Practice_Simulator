extends SceneTree
## Real Mono kernel ownership through reusable circuit and precision runtimes.
## No explicit GC, crash filtering or engine-error allowlist in this fixture.
const P=preload("res://scripts/campus/facilities/circuit_studio/precision_model.gd")
const Runtime=preload("res://scripts/campus/facilities/circuit_studio/precision_runtime.gd")
const Mechanics=preload("res://scripts/campus/facilities/circuit_studio/precision_mechanics.gd")
const Solver=preload("res://scripts/electronics_solver.gd")
const Station=preload("res://scripts/dc_station.gd")
const DCLab=preload("res://scripts/dc_lab.gd")
const ElectronicsUI=preload("res://scripts/electronics_ui.gd")
const ACBridge=preload("res://scripts/ac_supply_bridge.gd")
const State=preload("res://scripts/lab_state.gd")
const Board=preload("res://scripts/campus/academics/teaching_board.gd")
const Calculator=preload("res://scripts/scientific_calculator.gd")
var failures:=0

func _initialize() -> void:call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if not ok:failures+=1;printerr("FAIL ",message)

func activate(solver: RefCounted) -> void:
	var result: Dictionary=solver.solve([{"id":"s","kind":"V","a":"p","b":"g","value":5.0},{"id":"r","kind":"R","a":"p","b":"g","value":1000.0}],[],.001)
	check(result.get("ok",false) and is_instance_valid(solver.linear_kernel),"Real native circuit solve")

func _owned_helpers() -> void:
	var board:=Board.new()
	root.add_child(board)
	check(board.occupied_bounds==null,"Idle teaching board allocates no native bounds cache")
	var paper: Dictionary={"id":1,"revision":1,"board_size":Vector2(5.7,2.55),"board_lines":[{"points":PackedVector2Array([Vector2(.46,.5),Vector2(.54,.5)]),"width":8.}]}
	board.reserve_external_ink(paper)
	var native_id: int=board.occupied_bounds.get_instance_id()
	check(board.external_board_objects.size()==1,"Native board reservation created")
	paper.id=2;paper.revision=2;paper.board_lines=[]
	board.reserve_external_ink(paper)
	check(board.occupied_bounds.get_instance_id()==native_id and board.external_board_objects.is_empty(),"Switching physical paper resets and reuses native cache")
	root.remove_child(board)
	check(board.occupied_bounds==null and not is_instance_id_valid(native_id),"Board exit explicitly releases native cache")
	board.free()
	var calc:=Calculator.new()
	calc.advanced_app=true
	root.add_child(calc)
	var calc_id: int=calc.math_engine.get_instance_id()
	var graph_id: int=calc.graph_workspace.plot.engine.get_instance_id()
	calc.free()
	check(not is_instance_id_valid(calc_id) and not is_instance_id_valid(graph_id),"Calculator destruction releases both managed engines")

func _run() -> void:
	_owned_helpers()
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
	# The visual demo is now an active structural assembly. Complex FEM bodies
	# deliberately bypass the rigid-body batch, so that demo cannot guarantee
	# allocation of the contact kernel. Exercise both real native backends with
	# an explicit rotary group and an independent, freely falling rigid block.
	var design:=P.empty("Native kernel lifecycle")
	var shaft:=Mechanics.component("shaft",Vector3(0,.15,0))
	var free_block:=P.block("abs",Vector3(.3,.2,0),Vector3(.02,.02,.02))
	design.parts=[shaft,free_block]
	design.simulation={"fixed":true,"gravity":9.81}
	design=P.with_contacts(design)
	for i in 4:
		var issue: String=runtime.configure(design)
		check(issue.is_empty(),"Configure precision simulation "+str(i)+": "+issue)
		if not issue.is_empty():break
		var mechanical: RefCounted=runtime.mechanical
		var environment: RefCounted=runtime._environment
		check(mechanical._fast_indices.has(shaft.id),"Fixture has a native rotary group")
		check(environment._simple_bodies.size()==1 and free_block.id in environment._simple_bodies[0].members,"Fixture has a simple free contact body")
		check(is_instance_valid(mechanical._kernel) and mechanical._kernel_ready,"Real Mono mechanical kernel allocated and configured")
		check(is_instance_valid(environment._fast_kernel),"Real Mono contact kernel allocated")
		check(runtime.set_input(shaft.id,{"torque":.0001}),"Accept physical shaft torque")
		runtime.advance(.01)
		check(mechanical.angular_velocity(shaft.id)>0.0,"Mechanical kernel advances a driven shaft")
		check(float(runtime._bodies[runtime._body_for[free_block.id]].velocity.y)<0.0,"Contact kernel advances a falling rigid body")
		runtime.close()
		runtime.close()
		check(mechanical._kernel==null and environment._fast_kernel==null,"Repeated close releases both retained kernel owners")
	# Structural-only bodies must not force a redundant rigid-contact kernel.
	var demo_issue: String=runtime.configure(P.demonstration())
	check(demo_issue.is_empty(),"Configure structural demonstration: "+demo_issue)
	if demo_issue.is_empty():
		var mechanical: RefCounted=runtime.mechanical
		var environment: RefCounted=runtime._environment
		check(is_instance_valid(mechanical._kernel),"Real mechanical kernel allocated for structural demonstration")
		check(not environment.structure.active_bodies.is_empty(),"Demonstration exercises structural solver")
		check(is_instance_valid(environment._fast_kernel)==(not environment._simple_bodies.is_empty()),"Contact kernel allocated exactly when eligible rigid bodies exist")
		runtime.advance(.01)
		runtime.close()
		check(mechanical._kernel==null and environment._fast_kernel==null,"Structural demonstration releases all allocated kernels")
	runtime.close()
	print("NATIVE_KERNEL_LIFECYCLE ", "PASS" if failures==0 else "FAIL ",failures)
	quit(failures)
