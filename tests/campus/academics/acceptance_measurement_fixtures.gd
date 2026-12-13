extends RefCounted
## TEST DATA ONLY. Specification B/E/G examples composed with the production
## declarative language. No production fallback, live model, or audible timing
## evidence is provided by these deterministic scenes.
const F = preload("res://tests/campus/academics/generated_presentation_fixtures.gd")

static func all() -> Array:
	return [current_comparison(), phasor_projection(), rms_heating()]

static func _during(item: Dictionary, from: float, until: float = -1.0) -> Dictionary:
	item.start = from
	if until >= 0.0:item.end = until
	return item

static func current_comparison() -> Dictionary:
	var objects: Array = [
		F._label("packet_scale", "Illustrative packets: 0.5 C each; equal paths",60,110,F.GREEN,24),
		F._label("detector_label", "Count",435,150,F.AMBER,24),
		F._path("sparse_conduit",[[260,205],[690,205]]),
		F._path("dense_conduit",[[260,310],[690,310]]),
		{"id":"sparse_parcels","type":"particles","points":[[260,205],[690,205]],"count":4,"motion":"flow","carrier":"packet","rate":0,"bindings":{"rate":"carrier_rate"},"color":F.GREEN,"radius":8},
		{"id":"dense_parcels","type":"particles","points":[[260,310],[690,310]],"count":8,"motion":"flow","carrier":"packet","rate":0,"bindings":{"rate":"carrier_rate"},"color":F.PURPLE,"radius":8},
		F._line("counting_gate",475,170,0,180,F.AMBER),
		F._label("sparse_density","Low: 4 / length",55,205,F.GREEN,23),
		F._label("dense_density","High: 8 / length",55,310,F.PURPLE,23),
		F._label("crossed_heading","Crossed",750,165,F.AMBER,24),
		F._value("sparse_counter","low_n","packets",745,205,F.GREEN,0),
		F._value("dense_counter","high_n","packets",745,310,F.PURPLE,0),
		F._value("sparse_charge","low_q","C",745,245,F.GREEN,1),
		F._value("dense_charge","high_q","C",745,350,F.PURPLE,1),
		F._label("shared_timer_label","Time",60,395,"e2edf4",26),
		F._value("shared_timer","span_s","s",380,395,F.AMBER,2),
		F._label("interval_label","4 s window",595,395,"e2edf4",24),
		_during(F._label("equal_speed","Equal speed; twice the packet density.",60,455,"e2edf4",26),0,5),
		_during(F._label("measured_totals","Q: {low_q} C and {high_q} C; Δt: {span_s} s",60,455,F.AMBER,26),5,6),
		_during(F._label("average_equation","I = ΔQ / Δt",60,445,F.AMBER,30),6,7),
		_during(F._label("current_units","1 A = 1 C/s",60,490,"e2edf4",24),6,7),
		_during(F._label("sparse_substitution","Low: I = {low_q} C / {span_s} s = {low_i} A",60,445,F.GREEN,28),7),
		_during(F._label("dense_substitution","High: I = {high_q} C / {span_s} s = {high_i} A",60,490,F.PURPLE,28),7)
	]
	var measurements: Array = [
		{"id":"span_s","type":"elapsed","start":1,"end":5,"unit":"s"},
		{"id":"low_n","type":"crossings","source":"sparse_parcels","at":0.5,"start":1,"end":5,"direction":"forward","weight":1,"unit":"packets"},
		{"id":"high_n","type":"crossings","source":"dense_parcels","at":0.5,"start":1,"end":5,"direction":"forward","weight":1,"unit":"packets"},
		{"id":"low_q","type":"derived","expression":".5*low_n","unit":"C"},
		{"id":"high_q","type":"derived","expression":".5*high_n","unit":"C"},
		{"id":"low_i","type":"derived","expression":"low_q/maxf(span_s,.001)","unit":"A"},
		{"id":"high_i","type":"derived","expression":"high_q/maxf(span_s,.001)","unit":"A"}
	]
	var scene := F._scene("More charge per second without faster packets",objects,9,{"carrier_rate":[0,0,.25]},measurements)
	scene.subtitle = "Equal paths, speed and packet charge · density changes · illustrative packets, not electrons"
	var fixture := F._pack("acceptance_density_current","ELM253",1,"quantities","current-and-charge-flow",scene,
		["Each dot represents half a coulomb, not an individual electron. The two equal paths have the same packet speed, but the lower path has twice as many packets per length.",
		 "Start both streams and the same stopwatch together. A counter increments only when a packet actually crosses the yellow counting line.",
		 "The denser stream sends more charge across its counting line. Corresponding packets still move at exactly the same speed in both paths.",
		 "Stop after four seconds. Four packets carried two coulombs through the upper line; eight carried four coulombs through the lower line.",
		 "Average current is transferred charge divided by the measured time interval. One ampere means one coulomb per second.",
		 "The upper measurement gives two coulombs divided by four seconds, or half an ampere. The lower gives four coulombs divided by four seconds, or one ampere.",
		 "Doubling the charge density doubled the current while speed stayed fixed. Current is a charge flow rate, so a larger current does not by itself prove that each electron moves faster."],
		[["illustration.sparse_parcels","illustration.dense_parcels"],["illustration.counting_gate","illustration.shared_timer"],["illustration.sparse_counter","illustration.dense_counter"],["illustration.sparse_charge","illustration.dense_charge"],["illustration.average_equation"],["illustration.sparse_substitution","illustration.dense_substitution"],["illustration.sparse_density","illustration.dense_density"]],
		[0.0,1.0,3.0,5.0,6.0,7.0,8.0],
		{1:[{"target":"illustration","command":{"op":"parameter","id":"carrier_rate","value":.25}}],3:[{"target":"illustration","command":{"op":"parameter","id":"carrier_rate","value":0}}]},
		{"wire":"illustration.sparse_conduit","counting_point":"illustration.counting_gate"})
	fixture.acceptance_cases = ["5B", "5E"]
	# Whole-second samples repeat the equally spaced particle pattern. Include
	# a fractional-time frame so a frame sequence visibly demonstrates motion.
	fixture.capture_samples = [{"time":1.25,"beat":1,"label":"density_in_motion","seated":false}]
	fixture.numeric_expectations = {"window_start_s":1,"window_end_s":5,"duration_s":4,"path_length_px":430,"same_speed_px_s":107.5,"low_crossings":4,"high_crossings":8,"low_charge_c":2,"high_charge_c":4,"low_average_a":.5,"high_average_a":1}
	fixture.scientific_scope = "Steady replenished positive illustrative packets; density-only comparison, not a microscopic electron-speed or material model. Counters use real path events."
	return fixture

static func phasor_projection() -> Dictionary:
	# GraphGeometry reserves (76,44) pixels and (94,112) of dimensions.
	# Thus the actual plot is x476..882, y150..330: 27 pixels per volt.
	var wave := F._graph("projected_wave","peak_v*sin(tau*hertz*u+phase_rad)",400,106,500,292,0,4,-10.0/3.0,10.0/3.0,"time (s)","voltage (V)",F.GREEN)
	wave.bindings = {"x_max":"cycle_s","progress":"clampf(t*hertz,0,1)"}
	var reference := F._graph("zero_phase_wave","peak_v*sin(tau*hertz*u)",400,106,500,292,0,4,-10.0/3.0,10.0/3.0,"time (s)","voltage (V)",F.PURPLE)
	reference.bindings = {"x_max":"cycle_s"}
	reference.start = 10
	reference.alpha = .7
	var objects: Array = [
		F._label("model_label","v = A sin(2πft + φ)",60,110,"e2edf4",25),
		F._label("rotor_label","Rotating vector",75,145,F.GREEN,24),
		F._label("projection_label","Height",285,145,F.AMBER,24),
		F._line("real_axis",75,240,250,0,"708494",false),
		F._line("imag_axis",175,160,0,160,"708494",false),
		{"id":"amplitude_ring","type":"circle","x":175,"y":240,"radius":54,"bindings":{"radius":"27*peak_v"},"color":"708494","stroke":2},
		{"id":"rotating_arm","type":"arrow","x":175,"y":240,"width":54,"height":0,"bindings":{"width":"27*peak_v*cos(tau*hertz*t+phase_rad)","height":"-27*instant_v"},"color":F.GREEN,"stroke":5},
		{"id":"height_arm","type":"arrow","x":325,"y":240,"width":0,"height":0,"bindings":{"height":"-27*instant_v"},"color":F.AMBER,"stroke":5},
		{"id":"tip_to_height","type":"line","x":229,"y":240,"width":96,"height":0,"bindings":{"x":"175+27*peak_v*cos(tau*hertz*t+phase_rad)","y":"240-27*instant_v","width":"150-27*peak_v*cos(tau*hertz*t+phase_rad)"},"color":F.AMBER,"stroke":2},
		reference,wave,
		{"id":"height_to_curve","type":"line","x":325,"y":240,"width":151,"height":0,"bindings":{"y":"240-27*instant_v","width":"151+406*(hertz*t-floorf(hertz*t))"},"color":F.AMBER,"stroke":2,"layer":2},
		{"id":"curve_cursor","type":"point","x":476,"y":240,"radius":7,"bindings":{"x":"476+406*(hertz*t-floorf(hertz*t))","y":"240-27*instant_v"},"color":F.AMBER,"layer":3},
		F._label("peak_label","Peak A",60,410,F.GREEN,24),F._value("peak_number","peak_v","V",60,455,F.GREEN,1),
		F._label("frequency_label","Frequency f",280,410,F.AMBER,24),F._value("frequency_number","hertz","Hz",280,455,F.AMBER,2),
		F._label("period_label","Period T",510,410,F.BLUE,24),F._value("period_number","cycle_s","s",510,455,F.BLUE,2),
		F._label("phase_label","Phase φ",730,410,F.PURPLE,24),F._value("phase_number","phase_deg","°",730,455,F.PURPLE,0),
		_during(F._label("control_summary","Separate controls: height, repetition rate, and starting phase.",60,495,"e2edf4",23),0,10),
		_during(F._label("phase_legend","Green leads the purple zero-phase reference by one quarter-cycle.",60,495,F.PURPLE,23),10)
	]
	var measurements: Array = [{"id":"cycle_s","type":"derived","expression":"1/hertz","unit":"s"},{"id":"phase_deg","type":"derived","expression":"180*phase_rad/pi","unit":"degrees"},{"id":"instant_v","type":"derived","expression":"peak_v*sin(tau*hertz*t+phase_rad)","unit":"V"}]
	var scene := F._scene("A rotating vector traces a sine wave",objects,12,{"peak_v":[2,1,3],"hertz":[.25,.125,.5],"phase_rad":[0,0,PI/2]},measurements)
	scene.subtitle = "Peak magnitude convention · shared vertical scale · one-cycle plot repeats horizontally"
	var fixture := F._pack("acceptance_phasor_sine","ELM253",2,"phase","phasor-model",scene,
		["This rotating arrow has a peak magnitude of two volts. Its vertical height is the instantaneous voltage; the yellow projection carries that same height onto the time plot.",
		 "After a quarter-cycle the vector points upward. Its projection reaches positive two volts, and the traced sine wave reaches the same positive peak.",
		 "After half a cycle the vector points left and the voltage crosses zero. It now changes from positive to negative polarity.",
		 "After three quarters of a cycle the vector points downward. The projection and the wave both reach negative two volts.",
		 "One complete turn takes four seconds. The period is four seconds and the frequency is one quarter of a cycle per second.",
		 "Increase the peak magnitude to three volts. The circle, vertical projection and sine wave grow together; the four-second period stays unchanged.",
		 "Now double the frequency to half a cycle per second. Each complete turn takes two seconds, so the period halves while the peak stays three volts.",
		 "Finally give the green wave a ninety-degree starting phase. It leads the purple reference by one quarter-cycle; both still have the same amplitude and frequency."],
		[["illustration.rotating_arm","illustration.height_arm"],["illustration.curve_cursor","illustration.projected_wave"],["illustration.height_arm"],["illustration.rotating_arm","illustration.curve_cursor"],["illustration.period_number","illustration.frequency_number"],["illustration.amplitude_ring","illustration.peak_number"],["illustration.frequency_number","illustration.period_number"],["illustration.phase_number","illustration.zero_phase_wave"]],
		[0.0,1.0,2.0,3.0,4.0,5.0,8.0,10.0],
		{5:[{"target":"illustration","command":{"op":"parameter","id":"peak_v","value":3}}],6:[{"target":"illustration","command":{"op":"parameter","id":"hertz","value":.5}}],7:[{"target":"illustration","command":{"op":"parameter","id":"phase_rad","value":PI/2}}]})
	fixture.acceptance_cases = ["5G"]
	fixture.capture_samples = [{"time":8.5,"beat":6,"label":"faster_positive_peak","seated":false}]
	fixture.numeric_expectations = {"initial_peak_v":2,"initial_hz":.25,"initial_period_s":4,"changed_peak_v":3,"changed_hz":.5,"changed_period_s":2,"phase_lead_degrees":90,"shared_vertical_px_per_v":27}
	fixture.scientific_scope = "Peak-valued rotating reference for a prescribed sinusoid; one-period graph uses matching dynamic axes. Parameter changes compare models, not physical motor dynamics."
	return fixture

static func rms_heating() -> Dictionary:
	var current := F._graph("signed_current","2*sin(tau*u/4)",70,130,380,240,0,4,-2.4,2.4,"time (s)","current (A)",F.GREEN)
	current.bindings = {"progress":"clampf(span_s/4,0,1)"};current.end = 5
	var square := F._graph("squared_current","4*pow(sin(tau*u/4),2)",70,130,380,240,0,4,0,4.8,"time (s)","current squared (A²)",F.PURPLE)
	square.start = 5;square.end = 7
	var comparison := F._graph("ac_comparison","2*sin(tau*u/4)",70,130,380,240,0,4,-2.4,2.4,"time (s)","current (A)",F.GREEN)
	comparison.start = 7
	var dc := F._graph("equivalent_dc","rms_a",70,130,380,240,0,4,-2.4,2.4,"time (s)","current (A)",F.PURPLE)
	dc.start = 7
	var power := F._graph("resistor_power","40*pow(sin(tau*u/4),2)",535,130,350,240,0,4,0,48,"time (s)","heating power (W)",F.AMBER)
	power.bindings = {"progress":"clampf(span_s/4,0,1)"}
	var dc_power := F._graph("dc_power_line","dc_w",535,130,350,240,0,4,0,48,"time (s)","heating power (W)",F.PURPLE)
	dc_power.start = 7
	var objects: Array = [
		F._label("ideal_conditions","10 Ω resistor · sine peak 2 A · cycle 4 s",60,110,"e2edf4",24),
		_during(F._label("dc_legend","Purple: DC",735,110,F.PURPLE,23),7),
		current,square,comparison,dc,power,dc_power,
		_during({"id":"heat_glow","type":"rectangle","x":635,"y":370,"width":170,"height":45,"color":F.AMBER,"fill":F.AMBER,"bindings":{"alpha":".12+.7*instant_w/40"}},0,4),
		_during({"id":"heating_resistor","type":"component","symbol":"resistor","x":650,"y":375,"width":140,"height":35,"color":F.AMBER},0,4),
		_during({"id":"signed_arrow","type":"arrow","x":235,"y":395,"width":0,"height":0,"bindings":{"width":"50*instant_a"},"color":F.GREEN,"stroke":5},0,4),
		_during(F._label("current_label","Signed current",65,435,F.GREEN,23),0,4),
		_during(F._value("instant_current","instant_a","A",65,480,F.GREEN,2),0,4),
		_during(F._label("energy_label","Heat so far",350,435,"e2edf4",23),0,4),
		_during(F._value("energy_meter","energy_j","J",350,480,F.AMBER,2),0,4),
		_during(F._label("power_label","P = R × i²",650,435,F.AMBER,23),0,4),
		_during(F._value("power_meter","instant_w","W",650,480,F.AMBER,2),0,4),
		_during(F._label("signed_mean_result","One cycle: mean i = {mean_a} A; heat = {energy_j} J",60,410,F.GREEN,26),4,5),
		_during(F._label("zero_is_not_cold","0 A signed mean is not zero heating.",60,470,F.AMBER,26),4,5),
		_during(F._label("square_then_mean","Square, then average: mean(i²) = {mean_a2} A²",60,410,F.PURPLE,27),5,6),
		_during(F._label("take_root","Take the root: I_RMS = √{mean_a2} = {rms_a} A",60,410,F.PURPLE,27),6,7),
		_during(F._label("equivalent_heating","Same 10 Ω: AC and {rms_a} A DC average {mean_w} W",60,410,F.PURPLE,25),7),
		_during(F._label("full_cycle_heat","Mean heat = {mean_w} W; over {span_s} s → {energy_j} J",60,470,F.AMBER,26),5)
	]
	var measurements: Array = [
		{"id":"span_s","type":"elapsed","start":0,"end":4,"unit":"s"},
		# This ideal ampere-scale readout rounds to 1e-12 A, so mathematical
		# zeros do not display floating-point sine residue. The graph and
		# analytic integrals retain the original continuous sine relationship.
		{"id":"instant_a","type":"derived","expression":"roundf(2*sin(tau*span_s/4)*1e12)/1e12","unit":"A"},
		{"id":"instant_w","type":"derived","expression":"10*pow(instant_a,2)","unit":"W"},
		{"id":"mean_a","type":"derived","expression":"2*(1-cos(tau*span_s/4))/(tau/4*maxf(span_s,.001))","unit":"A"},
		{"id":"square_sum","type":"derived","expression":"4*(span_s/2-sin(tau*span_s/2)/tau)","unit":"A² s"},
		{"id":"mean_a2","type":"derived","expression":"square_sum/maxf(span_s,.001)","unit":"A²"},
		{"id":"rms_a","type":"derived","expression":"sqrt(maxf(mean_a2,0))","unit":"A"},
		{"id":"energy_j","type":"derived","expression":"10*square_sum","unit":"J"},
		{"id":"mean_w","type":"derived","expression":"energy_j/maxf(span_s,.001)","unit":"W"},
		{"id":"dc_w","type":"derived","expression":"10*pow(rms_a,2)","unit":"W"},
		{"id":"dc_j","type":"derived","expression":"dc_w*span_s","unit":"J"}
	]
	var scene := F._scene("RMS means equal heating, not signed average",objects,8,{},measurements)
	scene.subtitle = "Analytic integral of the displayed current · fixed resistance · no thermal-temperature model"
	var fixture := F._pack("acceptance_rms_heating","ELM253",1,"quantities","rms-meaning",scene,
		["Drive the same ideal ten-ohm resistor with this alternating current. Its peak is two amperes and one full cycle takes four seconds.",
		 "At positive two amperes the resistor receives forty watts. Heating depends on resistance times current squared.",
		 "At negative two amperes the current arrow reverses, but the resistor still receives forty watts. Both current directions transfer energy into heat.",
		 "After one complete cycle the signed average current is zero. Yet the resistor received eighty joules, so cancelling positive and negative current cannot describe its heating.",
		 "First square each current value so neither direction cancels. Average those squares over the complete cycle; the mean square is two amperes squared.",
		 "Now take the square root. The root mean square current is the square root of two, about one point four one four amperes; this is smaller than the two-ampere peak.",
		 "A steady current of that RMS value through the same ten-ohm resistor gives twenty watts. Over four seconds it supplies the same eighty joules as the alternating current, although their instantaneous powers differ."],
		[["illustration.signed_current"],["illustration.signed_arrow","illustration.heating_resistor"],["illustration.signed_arrow","illustration.power_meter"],["illustration.signed_mean_result"],["illustration.squared_current","illustration.square_then_mean"],["illustration.take_root"],["illustration.equivalent_dc","illustration.dc_power_line"]],
		[0.0,1.0,3.0,4.0,5.0,6.0,7.0])
	fixture.acceptance_cases = ["5G"]
	fixture.numeric_expectations = {"peak_a":2,"resistance_ohm":10,"period_s":4,"positive_peak_w":40,"negative_peak_w":40,"cycle_signed_mean_a":0,"mean_square_a2":2,"rms_a":sqrt(2.0),"average_w":20,"ac_energy_j":80,"equivalent_dc_energy_j":80}
	fixture.scientific_scope = "Prescribed sinusoidal current in one fixed ideal resistor. Displayed energy is the verified analytic integral of R*i², not a temperature or general circuit simulation."
	return fixture
