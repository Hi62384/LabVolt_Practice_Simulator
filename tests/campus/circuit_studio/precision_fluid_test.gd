extends SceneTree
const P=preload("res://scripts/campus/facilities/circuit_studio/precision_model.gd")
const M=preload("res://scripts/campus/facilities/circuit_studio/precision_mechanics.gd")
const R=preload("res://scripts/campus/facilities/circuit_studio/precision_runtime.gd")
const F=preload("res://scripts/campus/facilities/circuit_studio/precision_fluid.gd")
var failures: Array=[]
var checks:=0

func _init() -> void:call_deferred("run")

func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:failures.append(label);push_error(label)

func fixture(parts: Array,joints: Array) -> Dictionary:
	var d:=P.empty("Fluid test")
	d.parts=parts;d.joints=joints;d.simulation={"fixed":true,"gravity":0.0}
	return P.with_contacts(d)

func link(a: Dictionary,b: Dictionary,kind: String="fluid") -> Dictionary:
	return {"a":a.id,"b":b.id,"kind":kind}

## Complete player-constructible engine fixture: two timed cylinders
## sharing a shaft, atmospheric gas supply, finite fuel and a resisting
## load. No synthetic pressure or torque is applied after starter release.
func _sustained_engine() -> void:
	var shaft:=M.component("shaft",Vector3(0,.675,0))
	shaft.parameters.radius=.004;shaft.parameters.length=.2
	shaft.parameters.inertia=.01;shaft.parameters.damping=.02;shaft.parameters.load_torque=.01
	shaft=M.normalize(shaft)
	var fuel:=M.component("fuel_tank",Vector3(.4,.4,0))
	fuel.parameters.conductance=.00001
	var parts: Array=[shaft,fuel]
	var joints: Array=[]
	var cylinders: Array=[]
	for i in 2:
		var crank:=M.component("crankshaft",Vector3(0,.6+.15*i,0))
		crank.parameters.crank_phase=360.0*i
		var piston:=M.align_crank(crank,M.component("piston"))
		piston.parameters.spring=0.0;piston.parameters.damping=.5
		piston.parameters.conductance=.00002
		piston.parameters.fuel_fraction=.015 if i==0 else 0.0
		var z: float=.3+.3*i
		var inlet:=M.component("fluid_valve",Vector3(.4,.4,z))
		var outlet:=M.component("fluid_valve",Vector3(.6,.4,z))
		var vent:=M.component("fluid_vent",Vector3(.8,.4,z))
		var injector:=M.component("fuel_injector",Vector3(1.0,.4,z))
		for valve in [inlet,outlet]:
			valve.parameters.radius=.018;valve.parameters.conductance=.00002
		vent.parameters.radius=.025;vent.parameters.length=.04;vent.parameters.conductance=.00002
		inlet=M.normalize(inlet);outlet=M.normalize(outlet);vent=M.normalize(vent)
		injector.parameters.conductance=.00000002
		parts.append_array([crank,piston,inlet,outlet,vent,injector])
		cylinders.append(piston.id)
		joints.append_array([link(crank,piston,"crank"),link(crank,piston,"spark"),link(crank,inlet,"intake_cam"),link(crank,outlet,"exhaust_cam"),link(crank,injector,"fuel_cam"),link(vent,inlet),link(inlet,piston),link(piston,outlet),link(outlet,vent),link(fuel,injector),link(injector,piston,"fuel_feed")])
	var runtime:=R.new()
	var issue:=runtime.configure(fixture(parts,joints))
	check(issue.is_empty(),"Complete two-cylinder four-stroke engine validates: "+issue)
	if not issue.is_empty():return
	check(runtime.set_input(cylinders[0],{"ignite":true}),"Prime the game engine with its initial charge")
	check(runtime.set_input(shaft.id,{"torque":1.0}),"Temporary starter torque accepted")
	for i in 100:runtime.advance(.01)
	check(runtime.set_input(shaft.id,{"torque":0.0}),"Starter released")
	var start_angle: float=runtime.mechanical.angular_position(shaft.id)
	var before: Dictionary=runtime.snapshot().measurements.duplicate(true)
	var before_fuel: float=before[fuel.id].fuel_mass
	for i in 300:runtime.advance(.01)
	var after: Dictionary=runtime.snapshot().measurements
	var travel: float=runtime.mechanical.angular_position(shaft.id)-start_angle
	var speed: float=runtime.mechanical.angular_velocity(shaft.id)
	print("Engine after starter: travel=",travel," rad, speed=",speed," rad/s, fuel used=",before_fuel-float(after[fuel.id].fuel_mass))
	check(travel>TAU*2.0 and speed>1.0,"Fuel-powered engine continues under load through multiple cycles without starter torque")
	for id in cylinders:
		check(int(after[id].ignitions)>int(before[id].ignitions) and float(after[id].fuel_burned)>float(before[id].fuel_burned),"Cylinder continues firing and consuming fuel after starter release")
	check(float(after[fuel.id].fuel_mass)<before_fuel,"Sustained operation depletes finite tank inventory")
	runtime.close()

func run() -> void:
	_strand_fixture()
	_advanced_flow_fixture()
	_species_fixture()
	_open_liquid_fixture()
	var nominal:=M.component("fluid_pipe")
	var restricted:=nominal.duplicate(true)
	restricted.parameters.radius*=.5;restricted.parameters.length*=2.0
	check(absf(F.passage_conductance(restricted)/F.passage_conductance(nominal)-.03125)<1e-8,"Narrower, longer pipe increases flow restriction")
	_sustained_engine()
	var runtime:=R.new()
	var tank:=M.component("air_reservoir",Vector3(0,.4,0))
	var valve:=M.component("fluid_valve",Vector3(.2,.4,0))
	var cylinder:=M.component("pneumatic_cylinder",Vector3(.4,.4,0))
	var d:=fixture([tank,valve,cylinder],[link(tank,valve),link(valve,cylinder)])
	var issue:=runtime.configure(d)
	check(issue.is_empty(),"Compressed air circuit validates: "+issue)
	if issue.is_empty():
		var initial_moles:=0.0
		for n in runtime.fluid.nodes.values():initial_moles+=float(n.quantity)
		check(runtime.set_input(valve.id,{"fluid_opening":0.0}),"Close inline valve")
		for i in 20:runtime.advance(.01)
		check(runtime.mechanical.linear_position(cylinder.id)<1e-6,"Closed valve isolates pressure-driven cylinder")
		check(not runtime.set_input(valve.id,{"fluid_opening":2.0}),"Reject invalid valve state")
		check(runtime.set_input(valve.id,{"fluid_opening":1.0}),"Open inline valve")
		for i in 200:runtime.advance(.01)
		var observation: Dictionary=runtime.snapshot().measurements[cylinder.id]
		check(runtime.mechanical.linear_position(cylinder.id)>.001,"Actual pressure drives piston stroke")
		check(float(observation.fluid_pressure)>F.AMBIENT and float(observation.fluid_force)>0.0,"Pressure and force measurements are positive")
		check(runtime.mechanical.linear_position(cylinder.id)<=float(cylinder.parameters.stroke),"Piston respects configured stroke")
		var final_moles:=0.0
		for n in runtime.fluid.nodes.values():final_moles+=float(n.quantity)
		check(absf(final_moles-initial_moles)<1e-9,"Sealed gas network conserves moles")
		runtime.close()
	var liquid:=M.component("fluid_tank",Vector3(0,.4,0))
	var hydraulic:=M.component("hydraulic_cylinder",Vector3(.2,.4,0))
	check(not M.joint_error(fixture([liquid,hydraulic],[link(liquid,hydraulic)])).is_empty(),"Reject mismatched hydraulic media")
	liquid.parameters.medium=2;liquid.parameters.initial_pressure=500000.0
	liquid=M.normalize(liquid)
	issue=runtime.configure(fixture([liquid,hydraulic],[link(liquid,hydraulic)]))
	check(issue.is_empty(),"Oil pressure circuit validates: "+issue)
	if issue.is_empty():
		var amount:=0.0
		for n in runtime.fluid.nodes.values():amount+=float(n.quantity)
		for i in 50:runtime.advance(.01)
		var after:=0.0
		for n in runtime.fluid.nodes.values():after+=float(n.quantity)
		check(absf(after-amount)<1e-10,"Closed hydraulic network conserves uncompressed liquid volume")
		check(is_finite(runtime.mechanical.linear_position(hydraulic.id)) and runtime.mechanical.linear_position(hydraulic.id)>=0.0,"Liquid stiffness integration remains finite")
		runtime.close()
	var fuel:=M.component("fuel_tank",Vector3(0,.4,0))
	var injector:=M.component("fuel_injector",Vector3(.2,.4,0))
	var chamber:=M.component("combustion_chamber",Vector3(.4,.4,0))
	issue=runtime.configure(fixture([fuel,injector,chamber],[link(fuel,injector),link(injector,chamber,"fuel_feed")]))
	check(issue.is_empty(),"Fuel tank / injector / combustion chamber validates: "+issue)
	if issue.is_empty():
		var start_mass: float=float(runtime.snapshot().measurements[injector.id].fuel_mass)+float(runtime.snapshot().measurements[fuel.id].fuel_mass)
		for i in 20:runtime.advance(.01)
		var reading: Dictionary=runtime.snapshot().measurements
		var remaining: float=float(reading[injector.id].fuel_mass)+float(reading[fuel.id].fuel_mass)
		check(remaining<start_mass and float(reading[chamber.id].fuel_mass)>0.0,"Finite liquid fuel inventory feeds vapor")
		check(absf(start_mass-remaining-float(reading[chamber.id].fuel_mass))<1e-8,"Metering conserves modeled fuel mass")
		check(runtime.set_input(injector.id,{"fluid_opening":0.0}),"Close fuel injector")
		var cold_pressure:=float(reading[chamber.id].fluid_pressure)
		check(runtime.set_input(chamber.id,{"ignite":true}),"Spark command accepted")
		for i in 20:runtime.advance(.01)
		var hot: Dictionary=runtime.snapshot().measurements[chamber.id]
		check(float(hot.fuel_burned)>0.0 and float(hot.fuel_mass)<float(reading[chamber.id].fuel_mass),"Ignition consumes fuel and oxygen")
		check(float(hot.fluid_pressure)>cold_pressure and float(hot.fluid_temperature)>293.15,"Combustion raises chamber pressure and temperature")
		runtime.close()
	# A loaded piston transfers work to a rotary shaft through the rigid rod.
	var crank:=M.component("crankshaft",Vector3(0,.4,0))
	var drive_cylinder:=M.component("piston",Vector3(.2,.4,0))
	drive_cylinder.parameters.initial_pressure=600000.0
	drive_cylinder=M.align_crank(crank,drive_cylinder)
	var crank_fixture:=fixture([crank,drive_cylinder],[link(crank,drive_cylinder,"crank")])
	issue=runtime.configure(crank_fixture)
	check(issue.is_empty(),"Aligned pressure crank validates: "+issue)
	if issue.is_empty():
		check(runtime.set_input(crank.id,{"torque":.04}),"Manual crank starter accepted")
		for i in 10:runtime.advance(.002)
		runtime.set_input(crank.id,{"torque":0.0})
		var initial_angle: float=runtime.mechanical.angular_position(crank.id)
		for i in 10:runtime.advance(.002)
		var angle: float=runtime.mechanical.angular_position(crank.id)
		var state:=M.crank_kinematics(angle,float(crank.parameters.crank_throw),float(crank.parameters.rod_length))
		check(absf(angle-initial_angle)>.0001,"Pressurized crank continues rotating")
		check(absf(runtime.mechanical.linear_position(drive_cylinder.id)-state.x)<1e-6,"Slider-crank imposes exact piston displacement")
		check(absf(M.crank_kinematics(PI,float(crank.parameters.crank_throw),float(crank.parameters.rod_length)).x-2.0*float(crank.parameters.crank_throw))<1e-6,"Full crank stroke equals twice throw")
		runtime.close()
	# Verify the automatic timing state machine against an actual crank
	# mechanism. Step the crank through phases without relying on wall time.
	var timing_crank:=M.component("crankshaft",Vector3(0,.4,0))
	var intake:=M.component("fluid_valve",Vector3(.2,.4,0))
	var exhaust:=M.component("fluid_valve",Vector3(.4,.4,0))
	var timed_fuel:=M.component("fuel_injector",Vector3(.6,.4,0))
	var timed_chamber:=M.component("combustion_chamber",Vector3(.8,.4,0))
	timed_chamber.parameters.fuel_fraction=.02
	var timing_fixture:=fixture([timing_crank,intake,exhaust,timed_fuel,timed_chamber],[link(timing_crank,intake,"intake_cam"),link(timing_crank,exhaust,"exhaust_cam"),link(timing_crank,timed_fuel,"fuel_cam"),link(timing_crank,timed_chamber,"spark")])
	var mech:=M.new()
	check(M.joint_error(timing_fixture).is_empty(),"Valid automatic engine timing connections")
	check(mech.configure(timing_fixture).is_empty(),"Configure timed crank")
	var timing_runtime:=F.new();timing_runtime.configure(timing_fixture)
	for phase in [PI*.5,PI*1.5,PI*2.5,PI*3.5]:
		mech.stop_at_angle(timing_crank.id,phase)
		timing_runtime.advance(.002,mech)
		# The first step integrates the swept cam interval. Holding the
		# angle now measures the actual stationary opening at this phase.
		timing_runtime.advance(.002,mech)
		var stage:=F.cycle_stage(phase)
		check(is_equal_approx(float(timing_runtime.readings[intake.id].effective_opening),1.0 if stage=="Intake" else 0.0),"Intake opens only during intake")
		check(is_equal_approx(float(timing_runtime.readings[exhaust.id].effective_opening),1.0 if stage=="Exhaust" else 0.0),"Exhaust opens only during exhaust")
		check(is_equal_approx(float(timing_runtime.readings[timed_fuel.id].effective_opening),1.0 if stage=="Intake" else 0.0),"Injector opens only during intake")
	mech.stop_at_angle(timing_crank.id,4.0*PI+.01)
	timing_runtime.advance(.002,mech)
	check(int(timing_runtime.readings[timed_chamber.id].ignitions)==1 and float(timing_runtime.readings[timed_chamber.id].fuel_burned)>0.0,"Crossing the full cycle fires and consumes fuel")
	for i in 10:timing_runtime.advance(.002,mech)
	check(int(timing_runtime.readings[timed_chamber.id].ignitions)==1,"Stationary crank cannot repeatedly ignite")
	mech.stop_at_angle(timing_crank.id,3.5*PI)
	timing_runtime.advance(.002,mech)
	check(int(timing_runtime.readings[timed_chamber.id].ignitions)==1,"Reverse crossing does not trigger spark")
	mech.release_native()
	# Pressure-driven rotary output with a physically connected outlet.
	var pressure_source:=M.component("air_reservoir",Vector3(0,.6,0))
	pressure_source.parameters.initial_pressure=800000.0
	var turbine:=M.component("fluid_turbine",Vector3(.2,.6,0))
	var exhaust_vent:=M.component("fluid_vent",Vector3(.4,.6,0))
	var turbine_design:=fixture([pressure_source,turbine,exhaust_vent],[link(pressure_source,turbine),link(turbine,exhaust_vent,"turbine_out")])
	issue=runtime.configure(turbine_design)
	check(issue.is_empty(),"Pressure-driven turbine configures: "+issue)
	if issue.is_empty():
		for i in 100:runtime.advance(.01)
		var turbine_state: Dictionary=runtime.snapshot().measurements[turbine.id]
		check(float(turbine_state.turbine_torque)>0.0 and runtime.mechanical.angular_velocity(turbine.id)>0.0,"Pressure drop and flow drive actual shaft rotation")
		check(float(turbine_state.turbine_power)<=float(turbine_state.turbine_torque)*absf(float(turbine_state.omega))+.1,"Turbine reports finite shaft power")
		runtime.close()
	pressure_source.parameters.pressure_rating=200000.0
	pressure_source.parameters.seal_leak=.000001
	issue=runtime.configure(fixture([pressure_source],[]))
	check(issue.is_empty(),"Rated leaking reservoir configures")
	if issue.is_empty():
		var initial_quantity: float=runtime.fluid.nodes[pressure_source.id].quantity
		for i in 40:runtime.advance(.01)
		var observation: Dictionary=runtime.snapshot().measurements[pressure_source.id]
		check(float(observation.leaked_mass)>0.0 and float(runtime.fluid.nodes[pressure_source.id].quantity)<initial_quantity,"Leak removes modeled gas inventory")
		check(float(observation.seal_health)<1.0,"Pressure overload damages seal")
		var depleted: Dictionary=runtime.fluid_inventory()
		var saved_amount: float=runtime.fluid.nodes[pressure_source.id].quantity
		var persisted_design:=fixture([pressure_source],[])
		var settings=preload("res://scripts/electronics/component_values/invention_settings.gd")
		var profile: Dictionary={"inventions":{"inv:fluid":persisted_design},"invention_copies":{"inv:fluid":2}}
		check(settings.apply_updates(profile,[{"id":"inv:fluid","slot":0,"settings":depleted}]).is_empty(),"Host save transaction validates fluid inventory")
		check(settings.valid(profile),"Saved consumable record passes inventory authority validation")
		var json_record: Variant=JSON.parse_string(JSON.stringify(profile.invention_passive_settings["inv:fluid"]["0"]))
		runtime.close()
		check(runtime.configure(persisted_design).is_empty(),"Redeploy reservoir from unchanged blueprint")
		check(runtime.restore_fluid_inventory(json_record),"Restore persisted fluid state after JSON round trip")
		check(absf(float(runtime.fluid.nodes[pressure_source.id].quantity)-saved_amount)<1e-9,"Retrieved copy retains depleted gas")
		var tampered: Dictionary=depleted.duplicate(true)
		tampered.nodes[pressure_source.id][0]=-1.0
		check(not F.valid_inventory(persisted_design,tampered),"Negative persisted fluid quantity rejected")
		var fresh:=R.new()
		check(fresh.configure(persisted_design).is_empty() and absf(float(fresh.fluid.nodes[pressure_source.id].quantity)-initial_quantity)<1e-9,"Another fabricated copy starts full")
		fresh.close()
		check(runtime.set_input(pressure_source.id,{"refill":true}),"Owner refill command accepted")
		check(absf(float(runtime.fluid.nodes[pressure_source.id].quantity)-initial_quantity)<1e-9,"Refill restores reservoir inventory without restoring damaged seal")
		runtime.close()
	# Two phase-offset cylinders coupled to a shared shaft.
	var crank_a:=M.component("crankshaft",Vector3(0,.6,0))
	var crank_b:=M.component("crankshaft",Vector3(0,.75,0))
	crank_b.parameters.crank_phase=180.0
	var common_shaft:=M.component("shaft",Vector3(0,.675,0))
	common_shaft.parameters.radius=.004;common_shaft.parameters.length=.2;common_shaft=M.normalize(common_shaft)
	var piston_a:=M.align_crank(crank_a,M.component("piston"))
	var piston_b:=M.align_crank(crank_b,M.component("piston"))
	var phased:=fixture([common_shaft,crank_a,crank_b,piston_a,piston_b],[link(crank_a,piston_a,"crank"),link(crank_b,piston_b,"crank")])
	issue=runtime.configure(phased)
	check(issue.is_empty(),"Phased twin cylinder assembly configures: "+issue)
	if issue.is_empty():
		check(absf(runtime.mechanical.linear_position(piston_a.id))<1e-8 and absf(runtime.mechanical.linear_position(piston_b.id)-2.0*float(crank_b.parameters.crank_throw))<1e-8,"Phased cylinders initialize at different dead centres")
		check(runtime.set_input(common_shaft.id,{"torque":.1}),"Shared shaft starter")
		for i in 40:runtime.advance(.002)
		check(absf(runtime.mechanical.angular_velocity(crank_a.id)-runtime.mechanical.angular_velocity(crank_b.id))<1e-7,"Both crank disks share actual rotational speed")
		check(runtime.mechanical.linear_position(piston_a.id)>0.0 and runtime.mechanical.linear_position(piston_b.id)<2.0*float(crank_b.parameters.crank_throw),"Phased pistons reciprocate in opposite portions of cycle")
		runtime.close()
	check(absf(F._window_integral(4.0*PI,TAU,3.0*PI)-F._window_integral(0.0,TAU,3.0*PI)-PI)<1e-9,"Cam interval integration retains a complete skipped valve window")
	# Real rope body integration: taut link accelerates free payload while
	# identical slack link has no effect. Mounts are explicit fixed joints.
	var anchor:=P.block("steel",Vector3(0,.4,0),Vector3(.04,.04,.04))
	var payload:=P.block("steel",Vector3(.22,.4,0),Vector3(.04,.04,.04))
	var a:=M.component("attachment_hook",Vector3(0,.427,0))
	var b:=M.component("attachment_hook",Vector3(.22,.427,0))
	a.parameters.link_length=.1
	# Deliberately preload a short rope. Use a rating above the initial
	# constraint impulse so this test isolates tension from failure.
	a.parameters.break_force=100000.0
	var rope:=fixture([anchor,payload,a,b],[link(anchor,a,"fixed"),link(payload,b,"fixed"),link(a,b,"rope")])
	issue=runtime.configure(rope)
	check(issue.is_empty(),"Taut rope with mounted hooks validates: "+issue)
	if issue.is_empty():
		check(absf(float(runtime._environment.flexible_links[0].rest)-.1)<1e-8,"Explicit installed length is not stretched by configuration")
		runtime.advance(.002)
		check(float(runtime.snapshot().measurements[a.id].link_force)>0.0,"Taut rope reports force during the loaded step")
		for i in 5:runtime.advance(.008)
		check(P.center(runtime.snapshot().parts[1]).x<.219,"Tension moves a free body toward its anchor")
		runtime.close()
	rope.parts[2].parameters.link_length=.4
	issue=runtime.configure(rope)
	check(issue.is_empty(),"Slack rope validates: "+issue)
	if issue.is_empty():
		for i in 5:runtime.advance(.008)
		check(absf(P.center(runtime.snapshot().parts[1]).x-.22)<1e-6,"Slack rope does not pull or push")
		check(absf(float(runtime.snapshot().measurements[a.id].link_force))<1e-6,"Slack rope reports zero tension")
		runtime.close()
	var fitted:=rope.duplicate(true)
	fitted.parts[2].parameters.link_length=0.0
	issue=runtime.configure(fitted)
	check(issue.is_empty(),"Automatic rope length validates")
	if issue.is_empty():
		for i in 5:runtime.advance(.008)
		check(absf(P.center(runtime.snapshot().parts[1]).x-.22)<1e-6,"A newly fitted rope does not spontaneously move the unloaded body")
		check(absf(float(runtime.snapshot().measurements[a.id].link_force))<1e-6,"An unloaded fitted rope generates no tension")
		runtime.close()
	var Rope=preload("res://scripts/campus/facilities/circuit_studio/precision_rope_route.gd")
	var guide:=M.component("pulley",Vector3(.11,.427,-.02))
	var guided:=Rope.solve(P.center(a),P.center(b),[Rope.guide(guide)])
	check(not guided.is_empty() and float(guided.get("length",0.0))>P.center(a).distance_to(P.center(b)),"Rope route uses real pulley tangent and wrap length")
	if not guided.is_empty():
		var balance:=Vector3.ZERO
		for direction in guided.forces:balance+=Vector3(direction)
		check(balance.length()<1e-6,"Ideal guide reaction balances both rope-end forces")
	var guided_fixture:=rope.duplicate(true)
	guided_fixture.parts.append(guide)
	guided_fixture.parts[2].parameters.link_length=.1
	guided_fixture.joints.append(link(a,guide,"rope_guide"))
	check(M.joint_error(guided_fixture).is_empty(),"Valid routed rope construction")
	issue=runtime.configure(P.with_contacts(guided_fixture))
	check(issue.is_empty(),"Routed rope simulation configures: "+issue)
	if issue.is_empty():
		runtime.advance(.002)
		check(float(runtime.snapshot().measurements[guide.id].link_force)>0.0,"Pulley carries real rope reaction during the loaded step")
		runtime.close()
	var break_fixture:=rope.duplicate(true)
	break_fixture.parts[2].parameters.link_length=.01
	break_fixture.parts[2].parameters.break_force=.1
	issue=runtime.configure(P.with_contacts(break_fixture))
	check(issue.is_empty(),"Breakable rope configures")
	if issue.is_empty():
		runtime.advance(.008)
		check(bool(runtime.snapshot().measurements[a.id].link_broken),"Overload permanently breaks rope for this simulation")
		check(float(runtime.snapshot().measurements[a.id].link_force)==0.0,"Broken rope cannot continue transferring tension")
		runtime.close()
	if failures.is_empty():print("PRECISION_FLUID_PASS ",checks)
	else:print("PRECISION_FLUID_FAIL ",checks," ",failures)
	quit(0 if failures.is_empty() else 1)

func _advanced_flow_fixture() -> void:
	var choked:=F.gas_moles_per_second(300000,10000,300,.000001)
	check(choked>0.0 and absf(choked-F.gas_moles_per_second(300000,100000,300,.000001))<1e-12,"Gas flow saturates below sonic critical pressure ratio")
	check(F.gas_moles_per_second(300000,270000,300,.000001)<choked,"Subcritical flow depends on pressure ratio")
	check(F.gas_moles_per_second(100000,100000,300,.000001)==0.0,"Equal pressure has no directed gas flow")
	check(F.liquid_volume_per_second(1000000,.000001,1000.0)<.001,"High pressure liquid flow is orifice-limited")
	var a:=M.component("air_reservoir",Vector3(0,.3,0))
	var b:=M.component("air_reservoir",Vector3(.3,.3,0))
	a.parameters.initial_pressure=300000.0;b.parameters.initial_pressure=100000.0
	a.parameters.heat_loss=0.0;b.parameters.heat_loss=0.0
	var design:=fixture([a,b],[link(a,b)])
	design.simulation.advanced_flow=true
	var fluid:=F.new()
	fluid.configure(design)
	var total:=float(fluid.nodes[a.id].quantity)+float(fluid.nodes[b.id].quantity)
	var energy:=float(fluid.nodes[a.id].energy)+float(fluid.nodes[b.id].energy)
	for i in 100:fluid.advance(.002,null)
	check(absf(float(fluid.nodes[a.id].quantity)+float(fluid.nodes[b.id].quantity)-total)<1e-10,"Sealed compressible flow conserves moles")
	check(absf(float(fluid.nodes[a.id].energy)+float(fluid.nodes[b.id].energy)-energy)<1e-7,"Enthalpy transport conserves closed-system energy")
	check(float(fluid.readings[a.id].fluid_temperature)<float(a.parameters.initial_temperature),"Discharging insulated vessel cools")
	check(float(fluid.readings[b.id].fluid_temperature)>float(b.parameters.initial_temperature),"Receiving insulated vessel warms")

func _strand_fixture() -> void:
	var S=preload("res://scripts/campus/facilities/circuit_studio/precision_strand_solver.gd")
	var solver:=S.new()
	var a:=Vector3(-.15,.20,0);var b:=Vector3(.15,.20,0)
	check(solver.add("test",[a,b],.38,.002,.018,200.0,100.0,1000.0),"Allocate bounded colliding strand")
	var endpoints: Dictionary={"test":{"a":a,"b":b,"body_a":-1,"body_b":-2}}
	for i in 80:solver.step(endpoints,[],9.81,0.0,.008)
	var data: Dictionary=solver.readings.get("test",{})
	check(not data.is_empty() and not data.broken,"Slack strand remains intact")
	if data.is_empty():return
	var points: Array=data.points
	check(Vector3(points[points.size()/2]).y<a.y-.005,"Strand mass produces physical sag")
	check(Vector3(points.front()).is_equal_approx(a) and Vector3(points.back()).is_equal_approx(b),"Strand endpoints stay attached")
	var shape: Dictionary={"center":Vector3(0,.12,0),"basis":Basis.IDENTITY,"half":Vector3(.04,.04,.04),"round":false}
	var obstacle: Dictionary={"id":"obstacle","body":0,"fixed":true,"shape":shape,"bounds":AABB(Vector3(-.04,.08,-.04),Vector3(.08,.08,.08))}
	for i in 80:solver.step(endpoints,[obstacle],9.81,0.0,.008)
	data=solver.readings.get("test",{})
	check(not data.is_empty() and data.points.all(func(p):return Vector3(p).is_finite()),"Strand obstacle contacts remain finite")
	if not data.is_empty():
		var clear:=true
		for p in data.points:
			if absf(Vector3(p).x)<.038 and absf(Vector3(p).z)<.038 and absf(Vector3(p).y-.12)<.038:clear=false
		check(clear,"Strand is projected outside solid obstacle")
	var count:=0
	while solver.add("extra"+str(count),[a,b],.38,.002,.018,200.0,100.0,1000.0):count+=1
	check(solver.node_count<=S.MAX_NODES and solver.capacity_limited,"Strand allocation retains a hard global node budget")

func _species_fixture() -> void:
	var chamber:=M.component("combustion_chamber",Vector3(0,.3,0))
	chamber.parameters.fuel_fraction=.015;chamber.parameters.heat_loss=0.0
	var design:=fixture([chamber],[])
	design.simulation.advanced_combustion=true
	var f:=F.new();f.configure(design)
	var n: Dictionary=f.nodes[chamber.id]
	var mass:=F._gas_mass(n)
	var energy:=float(n.energy)
	check(f.set_input(chamber.id,{"ignite":true}),"Advanced gas mixture accepts spark")
	for i in 60:f.advance(.002,null)
	check(float(n.co2)>0.0 and float(n.steam)>0.0 and float(n.energy)>energy,"Combustion creates conserved product species and heat")
	check(absf(F._gas_mass(n)-mass)<1e-9,"Reaction conserves gas mass")
	var saved:=f.inventory_state()
	var restored:=F.new();restored.configure(design)
	check(restored.restore_inventory(design,saved),"Species inventory restores from compatible save record")
	check(absf(float(restored.nodes[chamber.id].co2)-float(n.co2))<1e-12 and absf(restored._temperature(restored.nodes[chamber.id])-f._temperature(n))<1e-4,"Saved product inventory and temperature round trip")

func _open_liquid_fixture() -> void:
	var source:=M.component("fluid_tank",Vector3(-.2,.3,0))
	var outlet:=M.component("liquid_outlet",Vector3(0,.3,0))
	source.parameters.initial_pressure=500000.0;source.parameters.initial_fill=.9;source.parameters.conductance=.00001;outlet.parameters.conductance=.00001
	var design:=fixture([source,outlet],[link(source,outlet)])
	var run:=R.new()
	var issue:=run.configure(design)
	check(issue.is_empty(),"Open liquid outlet fixture validates: "+issue)
	if not issue.is_empty():return
	var initial:=float(run.fluid.nodes[source.id].quantity)
	for i in 100:run.advance(.01)
	var network:=float(run.fluid.nodes[source.id].quantity)+float(run.fluid.nodes[outlet.id].quantity)
	var outside: float=run.open_fluid.volume(1)
	check(outside>0.0,"Pressure-driven nozzle emits finite liquid parcels")
	check(absf(network+outside-initial)<1e-9,"Network plus free liquid conserves volume")
	check(run.open_fluid.particles.size()<=run.open_fluid.MAX_PARTICLES,"Open liquid work is bounded")
	check(not run.snapshot().get("liquid_particles",{}).is_empty(),"Free liquid publishes compact instanced render data")
	run.close()
	# Orient the nozzle down into a real open collector. The incoming
	# packet's mass is taken from the nozzle inventory, never synthesized
	# by the collector. Keep the target stationary for a deterministic shot.
	var collector:=M.component("liquid_collector",Vector3(0,.08,0))
	outlet.position=P.encode(Vector3(0,.18,0))
	outlet.rotation=[180.0,0.0,0.0]
	var capture_design:=fixture([collector,outlet],[])
	capture_design.simulation={"fixed":true,"gravity":0.0}
	issue=run.configure(capture_design)
	check(issue.is_empty(),"Open liquid collector fixture configures: "+issue)
	if not issue.is_empty():return
	var packet:=run.open_fluid.PARCEL_VOLUME
	run.fluid.nodes[outlet.id].quantity=packet
	run.fluid.nodes[outlet.id].jet_speed=2.0
	var nozzle_pose:=P.pose(outlet)
	check(F.port_position(outlet,true).distance_to(nozzle_pose.origin+nozzle_pose.basis.y*float(outlet.parameters.length)*.5)<1e-6,"Discharge direction and visible nozzle port share the same axis")
	for i in 20:run.advance(.01)
	check(absf(float(run.fluid.nodes[collector.id].quantity)-packet)<1e-12,"Directed free liquid is recovered into the real collector")
	check(absf(float(run.open_fluid.total_recovered)-packet)<1e-12 and run.open_fluid.volume(1)<1e-12,"Collection transfers, rather than duplicates, the liquid parcel")
	run.close()
