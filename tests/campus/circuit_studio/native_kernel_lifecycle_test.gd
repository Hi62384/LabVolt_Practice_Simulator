extends SceneTree
## Real Mono kernel ownership through reusable circuit and precision runtimes.
## No explicit GC, crash filtering or engine-error allowlist in this fixture.
const P=preload("res://scripts/campus/facilities/circuit_studio/precision_model.gd")
const Runtime=preload("res://scripts/campus/facilities/circuit_studio/precision_runtime.gd")
const Mechanics=preload("res://scripts/campus/facilities/circuit_studio/precision_mechanics.gd")
const Solver=preload("res://scripts/electronics_solver.gd")
const Station=preload("res://scripts/dc_station.gd")
const AssemblyWindow=preload("res://scripts/campus/facilities/circuit_studio/assembly_window.gd")
const PCBRun=preload("res://scripts/campus/facilities/circuit_studio/assembly_pcb_runtime.gd")
const DCLab=preload("res://scripts/dc_lab.gd")
const ElectronicsUI=preload("res://scripts/electronics_ui.gd")
const ACBridge=preload("res://scripts/ac_supply_bridge.gd")
const State=preload("res://scripts/lab_state.gd")
const TeachingBoard=preload("res://scripts/campus/academics/teaching_board.gd")
const Calculator=preload("res://scripts/scientific_calculator.gd")
var failures:=0

func _initialize() -> void:call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if not ok:failures+=1;printerr("FAIL ",message)

func activate(solver: RefCounted) -> void:
	var result: Dictionary=solver.solve([{"id":"s","kind":"V","a":"p","b":"g","value":5.0},{"id":"r","kind":"R","a":"p","b":"g","value":1000.0}],[],.001)
	check(result.get("ok",false) and is_instance_valid(solver.linear_kernel),"Real native circuit solve")

func _board_cache_lifecycle() -> void:
	var board:=TeachingBoard.new()
	root.add_child(board)
	check(board.occupied_bounds==null,"Unused teaching board must not allocate a native geometry cache")
	var paper: Dictionary={"id":1,"revision":0,"board_lines":[],"board_notes":[]}
	board.reserve_external_ink(paper)
	check(board.occupied_bounds==null and board.external_board_objects.is_empty(),"Blank paper needs no native cache")
	paper.revision=1
	paper.board_lines=[PackedVector2Array([Vector2(.15,.3),Vector2(.25,.4)])]
	board.reserve_external_ink(paper)
	check(is_instance_valid(board.occupied_bounds) and board.external_board_objects.size()==1,"Ink allocates a cache and reserves physical bounds")
	if not is_instance_valid(board.occupied_bounds):
		board.free()
		return
	var first: WeakRef=weakref(board.occupied_bounds)
	var first_center: Vector2=board.external_board_objects[0].position if not board.external_board_objects.is_empty() else Vector2.ZERO
	paper.revision=2
	paper.board_lines.append(PackedVector2Array([Vector2(.75,.6),Vector2(.85,.7)]))
	board.reserve_external_ink(paper)
	check(first.get_ref()==board.occupied_bounds and board.external_board_objects.size()==2,"Appending ink reuses the revision cache")
	# Same next revision and a larger path count on a different document would
	# otherwise be treated as an append to the previous document's geometry.
	var next_paper: Dictionary={"id":2,"revision":3,"board_lines":[PackedVector2Array([Vector2(.65,.3),Vector2(.75,.4)]),PackedVector2Array([Vector2(.65,.65)]),PackedVector2Array([Vector2(.85,.6)])],"board_notes":[]}
	board.reserve_external_ink(next_paper)
	check(first.get_ref()==null and is_instance_valid(board.occupied_bounds),"Paper switch disposes the previous native cache")
	check(board.external_board_objects.size()==3 and board.external_board_objects.all(func(region: Dictionary):return region.position.distance_to(first_center)>50.),"Paper switch must not retain old ink reservations")
	var second: WeakRef=weakref(board.occupied_bounds)
	root.remove_child(board)
	check(second.get_ref()==null and board.occupied_bounds==null,"Removing board from tree releases native ownership")
	root.add_child(board)
	board.reserve_external_ink(next_paper)
	check(is_instance_valid(board.occupied_bounds) and board.external_board_objects.size()==3,"Re-entered board rebuilds identical paper revision")
	var third: WeakRef=weakref(board.occupied_bounds)
	board.reserve_external_ink({"id":2,"revision":4,"board_lines":[],"board_notes":[]})
	check(third.get_ref()==null and board.occupied_bounds==null and board.external_board_objects.is_empty(),"Erasing the last mark releases the cache")
	board.reserve_external_ink({"id":2,"revision":5,"board_lines":[],"board_notes":[{"text":"Notes"}]})
	check(is_instance_valid(board.occupied_bounds) and board.external_board_objects.size()==1,"Notes-only paper retains its reserved panel")
	var final_cache: WeakRef=weakref(board.occupied_bounds)
	board.free()
	check(final_cache.get_ref()==null,"Board destruction releases its active cache")
	var detached:=TeachingBoard.new()
	detached.reserve_external_ink(next_paper)
	check(is_instance_valid(detached.occupied_bounds),"Detached geometry reservation is safe before viewport setup")
	if is_instance_valid(detached.occupied_bounds):
		var detached_cache: WeakRef=weakref(detached.occupied_bounds)
		detached.free()
		check(detached_cache.get_ref()==null,"Detached board destruction releases the native cache")
	else:detached.free()

func _calculator_lifecycle() -> void:
	var calc:=Calculator.new()
	calc.advanced_app=true
	root.add_child(calc)
	var calc_id: int=calc.math_engine.get_instance_id()
	var graph_id: int=calc.graph_workspace.plot.engine.get_instance_id()
	calc.free()
	check(not is_instance_id_valid(calc_id) and not is_instance_id_valid(graph_id),"Calculator destruction releases both managed engines")

func _run() -> void:
	_board_cache_lifecycle()
	_calculator_lifecycle()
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
	var window:=AssemblyWindow.new()
	root.add_child(window)
	window.set_process(false)
	for i in 2:
		var mounted:=PCBRun.new()
		var station:=Station.new()
		mounted.station=station
		activate(station.solver)
		window.test_pcb=mounted
		if i==0:
			window._release_test_pcb()
			window._release_test_pcb()
			check(window.test_pcb==null,"Returning to editor clears the test PCB")
		else:window.free()
		check(mounted.station==null and station.solver.linear_kernel==null,"Legacy test preview releases its retained circuit kernel")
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
