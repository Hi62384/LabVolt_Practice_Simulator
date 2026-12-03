extends SceneTree
## Numerical examples are parsed from the actual generated lesson wording.
## These checks do not replace course preparation or rendered Main verification.
const Examples = preload("res://scripts/campus/academics/educational_generated_math_examples.gd")
var failures: Array[String] = []
var checked := 0

func _initialize() -> void:
	run.call_deferred()

func check(value: bool, message: String) -> void:
	checked += 1
	if not value:
		failures.append(message)
		printerr(message)

func text_of(steps: Array) -> String:
	var pieces: Array[String] = []
	for step: Dictionary in steps:
		pieces.append(str(step.get("text", "")))
	return "\n".join(pieces)

func example(source: String, label: String) -> Array:
	var result := Examples.steps(source)
	check(not result.is_empty() and result.size() <= 5, label + " has bounded worked steps")
	for step: Dictionary in result:
		check(not str(step.get("text", "")).is_empty() and not str(step.get("narration", "")).is_empty(), label + " has visible working and narration")
	return result

func run() -> void:
	var notation:="Express -47e-4 in normalized scientific notation."
	var normalized:=Examples.scientific_parameters(notation)
	check(is_equal_approx(float(normalized.get("mantissa",0.)),-4.7) and int(normalized.get("normalized_exponent",0))==-3,"signed scientific normalization preserves magnitude")
	check("10^(-3)" in text_of(example(notation,"scientific notation")),"scientific result uses compensated exponent")
	check(Examples.scientific_parameters("Express 0e3 in normalized scientific notation.").is_empty(),"reject zero normalization")
	var convert:="Convert 5 exp(j*(120 degrees)) to rectangular form. Round to 5 decimal places."
	var values:=Examples.complex_conversion_parameters(convert)
	check(is_equal_approx(float(values.get("real",0.)),-2.5) and is_equal_approx(float(values.get("imaginary",0.)),sqrt(3.)*2.5),"degree conversion preserves quadrant")
	check("-2.50000" in text_of(example(convert,"polar to rectangular")),"actual rectangular result")
	var reverse:="Convert -3+j*(-4) to polar form. Give nonnegative magnitude and angle in degrees."
	var polar:=Examples.complex_conversion_parameters(reverse)
	check(is_equal_approx(float(polar.get("radius",0.)),5.) and float(polar.get("degrees",0.))<-90.,"rectangular conversion preserves negative quadrant")
	example(reverse,"rectangular to polar")
	check(Examples.complex_conversion_parameters("Convert 5 exp(j*(120 radians)) to rectangular form.").is_empty(),"unsupported angle wording must not be treated as degrees")
	var determinants := "Solve this system using elimination.\nArrange coefficients in consistent variable order.\nThe coefficient determinant is D=847/9.\nReplace column 1 with b. The replacement determinant is -1694/9, so x=-1694/9/(847/9)=-2.\nReplace column 2 with b. The replacement determinant is -847/9, so y=-847/9/(847/9)=-1.\nReplace column 3 with b. The replacement determinant is 3388/9, so z=3388/9/(847/9)=4."
	var determinant_steps := example(determinants, "Cramer supplied determinants")
	var determinant_text := text_of(determinant_steps)
	check("x = (-1694/9) / (847/9)\n= -2" in determinant_text and "z = (3388/9) / (847/9)\n= 4" in determinant_text, "Actual rational determinants produce the supplied solutions")
	check("supplied" in str(determinant_steps[0].get("narration", "")) if not determinant_steps.is_empty() else false, "No claim to recompute an unavailable matrix")
	check(Examples.steps(determinants.replace("D=847/9.", "D=0.")).is_empty(), "Zero determinant is rejected")
	check(Examples.steps(determinants.replace("=-2.", "=-3.")).is_empty(), "Incorrect supplied determinant answer is rejected")
	check(Examples.steps(determinants.replace("column 2", "column 1")).is_empty(), "Repeated replacement columns are rejected")

	var trig := "Find ALL x in [0.0,360.0] degrees satisfying tan(2*x+(60)) = 1.73205080756888.\nFind a reference angle and filter to the closed requested interval."
	var trig_text := text_of(example(trig, "Tangent generated interval"))
	check("0°, 90°, 180°, 270°, 360°" in trig_text, "Tangent solution includes both valid closed endpoints and all periods")
	var sine_text := text_of(example("Find ALL x in [0,360] degrees satisfying sin(1*x+(0)) = 0.5.", "Sine two branches"))
	check("30°, 150°" in sine_text, "Both sine branches are retained")
	var cosine_text := text_of(example("Find ALL x in [0,360] degrees satisfying cos(-1*x+(0)) = -1.", "Cosine negative coefficient"))
	check(cosine_text.ends_with("x ≈ 180°"), "Coincident cosine branches are deduplicated after undoing a negative coefficient")
	check(Examples.steps("Find ALL x in [0,360] degrees satisfying sin(1*x+(0)) = 2.").is_empty(), "Out of domain inverse sine is rejected")
	check(Examples.steps("Find ALL x in [0,3600000] degrees satisfying tan(1*x+(0)) = 1.").is_empty(), "Unbounded enumeration is rejected")

	var square_text := text_of(example("Complete the square to solve x²+(0)*x+(-6)=0. Enter square center h in (x-h)²=k, k, and every exact root.", "Complete square real roots"))
	check("h = 0; k = 6" in square_text and "x = 0 ± √(6)" in square_text, "Original generated quadratic retains exact radical roots")
	var imaginary_text := text_of(example("Complete the square to solve x²+(-4)*x+(13)=0.", "Complete square complex roots"))
	check("h = 2; k = -9" in imaginary_text and "x = 2 ± j3" in imaginary_text, "Negative completed square value yields both complex roots")
	var rational_text := text_of(example("Complete the square to solve x²+(3)*x+(1)=0.", "Complete square rational center"))
	check("h = -3/2; k = 5/4" in rational_text, "Rational center and radicand remain exact")
	check(text_of(example("Complete the square to solve x²+(-6)*x+(9)=0.", "Repeated quadratic root")).contains("x = 3"), "Repeated zero-radical root is supported")

	var half_text := text_of(example("Given theta=240 degrees, evaluate sin(theta/2) exactly using a half-angle identity.", "Sine half angle"))
	check("θ / 2 = 120°" in half_text and "cos(240°) = -1/2" in half_text and "sin(120°) = √(3/4)" in half_text, "Half angle uses the actual quadrant and exact squared magnitude")
	var cosine_half := text_of(example("Given theta=240 degrees, evaluate cos(theta/2) exactly using a half-angle identity.", "Cosine half angle"))
	check("Sign = −1" in cosine_half and "cos(120°) = −√(1/4)" in cosine_half, "Cosine half angle retains the negative sign")
	check(Examples.steps("Given theta=17 degrees, evaluate sin(theta/2) exactly using a half-angle identity.").is_empty(), "Unsupported exact angle does not invent a rational cosine")

	var waveform := "v(t)=4.0*sin(2*pi*51*t+(-4*pi/6)) V, t in seconds and angle in radians.\nFind amplitude V, period s, angular frequency rad/s, phase shift s, and v(1/612) V.\nCompare A*sin(omega*t+phi)."
	var waveform_text := text_of(example(waveform, "Generated voltage waveform"))
	check("A = 4 V; f = 51 Hz" in waveform_text and "ω = 2πf = 102π rad/s" in waveform_text and "T = 1/51 s" in waveform_text, "Waveform derives its actual amplitude, frequency, angular frequency and period")
	check("= 1/153 s" in waveform_text and "ωt + φ = (-1/2)π rad" in waveform_text and waveform_text.ends_with("≈ -4 V"), "Waveform uses actual phase shift and requested sample, in radians")
	var waveform_parameters := Examples.waveform_parameters(waveform)
	check(is_equal_approx(float(waveform_parameters.get("phase", 0)), -2.0*PI/3.0) and is_equal_approx(float(waveform_parameters.get("shift", 0)), 1.0/153.0), "Graph parser and worked example share the actual phase and shift")
	check(Examples.steps(waveform.replace("2*pi*51", "2*pi*0")).is_empty(), "Zero frequency is rejected")
	check(Examples.steps(waveform.replace("v(1/612)", "v(1/0)")).is_empty(), "Invalid sample denominator is rejected")

	var exponential := "Solve 5^(5*x+(-4))=18. Give x to 5 decimal places.\nTake logarithms: (coefficient*x+shift)*ln(base)=ln(target)."
	check(text_of(example(exponential, "Generated exponential equation")).ends_with("≈ 1.15918"), "Logarithmic isolation rounds only the final actual solution")
	check(text_of(example(exponential.replace("5^(5*x+(-4))=18", "2^(3*x+(-1))=8"), "Alternate exponential equation")).ends_with("≈ 1.33333"), "Exponential calculation is not tied to a single generated example")
	check(Examples.steps(exponential.replace("5^(", "1^(")).is_empty(), "Unit exponential base is rejected")

	var card := "Draw one card from a standard 52-card deck, no jokers.\nFind P(card is suit diamonds AND rank 5). Here OR is inclusive."
	check(text_of(example(card, "Card intersection")).ends_with("= 1/52 = 1/52"), "Card intersection is one actual card out of fifty-two")
	var union_text := text_of(example(card.replace("AND", "OR"), "Card inclusive union"))
	check("13 + 4 − 1 = 16" in union_text and union_text.ends_with("= 16/52 = 4/13"), "Inclusive card union subtracts exactly one overlap and reduces")
	check(Examples.steps(card.replace("rank 5", "rank 22")).is_empty(), "Invalid card rank is rejected")
	var displayed_wave := "For y=-4.0+(6.0)*sin(360*(x-(-0.4))/(0.8)), find amplitude, period (s), frequency (Hz), displayed horizontal shift (s), midline, maximum and minimum. Report the shift in this displayed form."
	var displayed_parameters:=Examples.waveform_parameters(displayed_wave)
	check(displayed_parameters.get("kind","")=="sin" and displayed_parameters.get("angle_unit","")=="degrees" and displayed_parameters.get("input_symbol","")=="x", "Displayed waveform retains its function, original angle mode and input variable")
	check(is_equal_approx(float(displayed_parameters.get("amplitude",0)),6.) and is_equal_approx(float(displayed_parameters.get("offset",0)),-4.) and is_equal_approx(float(displayed_parameters.get("period",0)),.8) and is_equal_approx(float(displayed_parameters.get("shift",0)),-.4), "Displayed waveform graph parameters are read from the actual generated coefficients")
	var displayed_text:=text_of(example(displayed_wave,"Generated degree waveform"))
	check("f = 1 / (0.8) = 1.25 Hz" in displayed_text and "Minimum = -4 − 6 = -10" in displayed_text and "Maximum = -4 + 6 = 2" in displayed_text, "Actual waveform frequency, minimum and maximum are calculated")
	check("(-0.4, -4), (-0.2, 2), (0, -4), (0.2, -10), (0.4, -4)" in displayed_text, "Five requested quarter-cycle points use the actual shift, period, offset and sine coefficient")
	var displayed_summary:=Examples.closing_summary(displayed_wave)
	check(displayed_summary.get("equation","")=="y = -4 + 6 * sin(360 * (x + 0.4) / 0.8)", "Final waveform relation must retain every actual source parameter")
	check(displayed_summary.get("meaning","")=="Amplitude = 6; midline y = -4\nT = 0.8 s; f = 1.25 Hz\nh = -0.4 s; -10 ≤ y ≤ 2", "Final waveform summary must retain actual extrema, shift, source units and frequency")
	check("degree form" in str(displayed_summary.get("narration","")), "Final waveform narration must identify the displayed degree convention")
	var unitless_summary:=Examples.closing_summary(displayed_wave.replace("period (s)","period").replace("frequency (Hz)","frequency").replace("shift (s)","shift"))
	check("Hz" not in str(unitless_summary.get("meaning","")) and "seconds" not in str(unitless_summary.get("narration","")), "A source without a time unit must not acquire invented seconds or hertz in its summary")
	var cosine_wave:=displayed_wave.replace("(6.0)*sin", "(-6.0)*cos")
	var cosine_parameters:=Examples.waveform_parameters(cosine_wave)
	check(cosine_parameters.get("amplitude",0)==-6. and cosine_parameters.get("amplitude_magnitude",0)==6. and cosine_parameters.get("kind","")=="cos", "Negative cosine coefficient is preserved separately from nonnegative amplitude")
	check("(-0.4, -10), (-0.2, -4), (0, 2), (0.2, -4), (0.4, -10)" in text_of(example(cosine_wave,"Reflected cosine waveform")), "Cosine/reflection variation does not reuse sine quarter-point values")
	check(Examples.closing_summary(cosine_wave).get("equation","")=="y = -4 - 6 * cos(360 * (x + 0.4) / 0.8)", "Final waveform relation must preserve a different function and negative coefficient")
	check(Examples.waveform_parameters(displayed_wave.replace("/(0.8)","/(0)")).is_empty(), "Displayed zero period is rejected")
	check(Examples.waveform_parameters(displayed_wave.replace("(6.0)*sin","(0.0)*sin")).is_empty(), "Constant function does not claim a unique sinusoidal period")
	var power_source:="Calculate (-6.0+j*(-3.0))^5 in rectangular form using De Moivre's theorem."
	var power_parameters:=Examples.complex_power_parameters(power_source)
	check(power_parameters.get("real",0)==-6. and power_parameters.get("imaginary",0)==-3. and power_parameters.get("power",0)==5, "Complex power parser uses actual source components and exponent")
	check(power_parameters.get("result_real",0)==9234. and power_parameters.get("result_imaginary",0)==-9963., "Actual generated fifth power yields the independently checked rectangular components")
	var power_text:=text_of(example(power_source,"Generated complex fifth power"))
	check("atan2(-3, -6)" in power_text and "9234 − 9963j" in power_text, "Complex working preserves source quadrant and final negative imaginary sign")
	var alternate_power:="Calculate (1+j*(1))^3 in rectangular form using De Moivre's theorem."
	var alternate_parameters:=Examples.complex_power_parameters(alternate_power)
	check(alternate_parameters.get("result_real",0)==-2. and alternate_parameters.get("result_imaginary",0)==2., "An alternate complex power is calculated rather than reusing the fifth-power answer")
	check(not example(alternate_power,"Alternate complex cube").is_empty(), "Alternate complex source has complete worked steps")
	check(Examples.complex_power_parameters(power_source.replace(")^5", ")^3000")).is_empty(), "Unbounded power calculation is rejected")
	check(Examples.complex_power_parameters(power_source.replace("-6.0+j*(-3.0)","0+j*(0)")).is_empty(), "Zero has no fabricated polar angle")
	var sum_source:="sin t + cos t = √2 sin(t + π/4); checking t = 0 gives 1 on both sides."
	var sum_text:=text_of(example(sum_source,"Equal-frequency sine and cosine resultant"))
	check("R = √(a² + b²) = √2" in sum_text and "φ = π/4 rad" in sum_text and "Period = 2π; shift = −π/4" in sum_text and sum_text.ends_with("√2 sin(π/4) = 1"), "Resultant derivation calculates actual amplitude, quadrant, radian phase, period and source check")
	check(Examples.steps(sum_source.replace("sin t + cos t", "2 sin t + cos t")).is_empty(), "Changed coefficients cannot reuse the equal-coefficient derivation")
	var radical_source:="Solve sqrt(x+42)=x over the reals. Check the unsquared equation and reject extraneous roots."
	var radical_text:=text_of(example(radical_source,"Generated radical equation"))
	check("x² − x − 42 = 0" in radical_text and "x = 7 or -6" in radical_text and "√(-6 + 42) = 6 ≠ -6" in radical_text and radical_text.ends_with("x = 7"),"Radical equation derives both candidates and checks the unsquared equation before rejecting the extraneous root")
	check(text_of(example(radical_source.replace("42","12"),"Alternate radical equation")).ends_with("x = 4"),"Changed source offset must produce its own solution")
	check(Examples.radical_parameters(radical_source.replace("42","1000001")).is_empty(),"Oversized radical offset is rejected")
	check(Examples.radical_parameters(radical_source.replace("sqrt(x+42)","sqrt(2*x+42)")).is_empty(),"A different radical equation cannot inherit the original derivation")
	var frequency_source:="Construct the frequency distribution for generated observations [8, 8, 6, 6, 6, 6, 8, 6, 7, 8, 7, 5, 7, 5, 6, 7]. The value column lists the distinct readings; enter each occurrence count."
	var frequency_values:=Examples.frequency_parameters(frequency_source)
	check(frequency_values.get("rows",[])==[[5,2],[6,6],[7,4],[8,4]] and frequency_values.get("count",0)==16,"Frequency table counts the supplied unsorted observations exactly, including repeated values")
	var frequency_text:=text_of(example(frequency_source,"Generated frequency table"))
	check("f(5) = 2" in frequency_text and "f(6) = 6" in frequency_text and "2 + 6 + 4 + 4 = 16" in frequency_text,"Frequency reasoning displays every count and checks it against the original sample size")
	var alternate_frequency:="Construct the frequency distribution for generated observations [-2, 4, -2, 4, 4]."
	check(Examples.frequency_parameters(alternate_frequency).get("rows",[])==[[-2,2],[4,3]],"Frequency counts preserve signed readings and respond to different observations")
	check(Examples.frequency_parameters("Construct the frequency distribution for generated observations [1, \"2\"].").is_empty(),"String observations cannot masquerade as numeric readings")
	check(Examples.frequency_parameters("Construct the frequency distribution for generated observations [1, 2, 3, 4, 5, 6, 7].").is_empty(),"A distribution exceeding the readable diagram bound is rejected")
	check(Examples.steps("Do an unspecified example.").is_empty(), "Unsupported wording does not fabricate working")
	check(Examples.closing_summary("Do an unspecified example.").is_empty(), "Unsupported source must not acquire a fabricated final waveform summary")
	print("GENERATED_MATH_TEACHING ", "PASS" if failures.is_empty() else "FAIL", " checks=", checked, " failures=", failures.size())
	quit(0 if failures.is_empty() else 1)
