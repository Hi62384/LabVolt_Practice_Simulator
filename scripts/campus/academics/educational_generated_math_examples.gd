extends RefCounted
## Bounded, source-derived working for generated mathematics lessons. These
## preparation-time patterns use the existing expression parser, never code.
## The caller appends the complete authoritative source as the closing beat.
const Math=preload("res://scripts/campus/academics/educational_math_support.gd")

static func _step(text: String,narration: String) -> Dictionary:
	return {"text":text,"narration":narration}

static func _number(text: String) -> Variant:
	var value: Variant=Math.number(text)
	return value if value!=null and is_finite(float(value)) and absf(float(value))<=100000000. else null

static func _format(value: float,digits: int=6) -> String:
	if absf(value-round(value))<.000000001:return str(roundi(value))
	return (("%."+str(digits)+"f")%value).rstrip("0").rstrip(".")

static func _fraction(numerator: int,denominator: int) -> String:
	if denominator==0:return ""
	if denominator<0:numerator=-numerator;denominator=-denominator
	var a:=absi(numerator);var b:=denominator
	while b!=0:
		var remainder:=a%b;a=b;b=remainder
	var divisor:=maxi(1,a)
	numerator=int(numerator/divisor);denominator=int(denominator/divisor)
	return str(numerator) if denominator==1 else "%d/%d"%[numerator,denominator]

static func _root(value: String) -> String:
	var evaluated: Variant=_number(value)
	if evaluated==null or float(evaluated)<0.:return ""
	var root:=sqrt(float(evaluated))
	if absf(root-round(root))<.000000001:return str(roundi(root))
	return "√("+value+")"

static func steps(source: String,_resources: Dictionary={}) -> Array:
	if source.length()>16000:return []
	var notation:=scientific_parameters(source)
	if not notation.is_empty():return _scientific_steps(notation)
	var conversion:=complex_conversion_parameters(source)
	if not conversion.is_empty():return _conversion_steps(conversion)
	if source.begins_with("Solve this system") and "The coefficient determinant is D=" in source:return _determinants(source)
	if source.begins_with("Find ALL x in "):return _trigonometric_solutions(source)
	if source.begins_with("Complete the square to solve "):return _complete_square(source)
	if source.begins_with("Given theta=") and "half-angle identity" in source:return _half_angle(source)
	if source.begins_with("v(t)=") and "phase shift s" in source:return _waveform(source)
	if source.begins_with("For y=") and "360*" in source:return _displayed_waveform(source)
	if source.begins_with("Calculate (") and "De Moivre" in source:return _complex_power(source)
	if source.begins_with("sin t + cos t = √2 sin(t + π/4)"):return _sum_wave(source)
	if source.begins_with("Solve ") and "Take logarithms:" in source:return _exponential(source)
	if source.begins_with("Draw one card from a standard 52-card deck, no jokers."):return _card_probability(source)
	var radical:=radical_parameters(source)
	if not radical.is_empty():return _radical_steps(radical)
	var frequencies:=frequency_parameters(source)
	if not frequencies.is_empty():return _frequency_steps(frequencies)
	return []

static func radical_parameters(source: String) -> Dictionary:
	var matched:=RegEx.create_from_string("^Solve sqrt\\(x\\+([0-9]{1,7})\\)=x over the reals[.]").search(source)
	if matched==null:return {}
	var offset:=int(matched.get_string(1))
	if offset<=0 or offset>1000000:return {}
	var discriminant:=1+4*offset
	var root:=roundi(sqrt(float(discriminant)))
	# This generator supplies exact integer roots. Do not invent a rounded
	# solution for an unsupported irrational or differently written problem.
	if root*root!=discriminant:return {}
	return {"offset":offset,"valid":int((1+root)/2),"extraneous":int((1-root)/2)}

static func _radical_steps(p: Dictionary) -> Array:
	var offset:=int(p.offset);var valid:=int(p.valid);var invalid:=int(p.extraneous)
	return [_step("√(x + %d) = x\nx ≥ 0"%offset,"A square root is nonnegative, so any solution must make the right-hand side nonnegative too."),_step("x + %d = x²\nx² − x − %d = 0"%[offset,offset],"Square both sides and move all terms to one side. Squaring may introduce a candidate that fails the original equation."),_step("(x − %d)(x + %d) = 0\nx = %d or %d"%[valid,-invalid,valid,invalid],"Factor the quadratic and keep both candidates long enough to check them in the unsquared equation."),_step("√(%d + %d) = %d\n√(%d + %d) = %d ≠ %d"%[valid,offset,valid,invalid,offset,-invalid,invalid],"Substitute each candidate into the original square root. The negative candidate produces a positive left-hand side and must be rejected."),_step("x = %d"%valid,"Only the nonnegative candidate satisfies the original equation, so this is the complete real solution.")]

static func frequency_parameters(source: String) -> Dictionary:
	var matched:=RegEx.create_from_string("^Construct the frequency distribution for generated observations (\\[[^\\]\\n]{1,800}\\])[.]").search(source)
	if matched==null:return {}
	var observations: Variant=JSON.parse_string(matched.get_string(1))
	if not observations is Array or observations.size()<2 or observations.size()>64:return {}
	var counts: Dictionary={}
	for observation in observations:
		if not (observation is int or observation is float) or not is_finite(float(observation)) or absf(float(observation))>10000. or float(observation)!=round(float(observation)):return {}
		var value:=int(observation)
		counts[value]=int(counts.get(value,0))+1
	if counts.size()<2 or counts.size()>6:return {}
	var values:=counts.keys();values.sort()
	var rows: Array=[]
	for value in values:rows.append([value,counts[value]])
	return {"observations":observations,"rows":rows,"count":observations.size()}

static func _frequency_steps(p: Dictionary) -> Array:
	var values: Array[String]=[];var equations: Array[String]=[];var counts: Array[String]=[]
	for row: Array in p.rows:
		values.append(str(row[0]));equations.append("f(%s) = %s"%[str(row[0]),str(row[1])]);counts.append(str(row[1]))
	return [_step("n = %d\nDistinct readings: %s"%[int(p.count),", ".join(values)],"Count every supplied observation, then list each different reading once in increasing order."),_step("\n".join(equations),"For each distinct reading, count all its occurrences in the complete supplied list. Each frequency belongs to that reading, not to its position in the list."),_step("%s = %d\nΣf = n"%[" + ".join(counts),int(p.count)],"Add the frequencies and check that they equal the original number of observations; this catches a missed or double-counted reading.")]

static func _determinants(source: String) -> Array:
	var determinant:=RegEx.create_from_string("The coefficient determinant is D=([^\\n]+?)[.](?:\\n|$)").search(source)
	if determinant==null:return []
	var d_text:=determinant.get_string(1)
	var d: Variant=_number(d_text)
	if d==null or is_zero_approx(float(d)):return []
	var replacements:=RegEx.create_from_string("Replace column ([123]) with b[.] The replacement determinant is ([^,]+), so ([xyz])=([^\\n]+)[.]").search_all(source)
	if replacements.size()<2 or replacements.size()>3:return []
	var result: Array=[_step("D = "+d_text+" ≠ 0","Use the supplied coefficient determinant; because it is nonzero, the system has one solution."),_step("xᵢ = Dᵢ / D","For Cramer's rule, divide each supplied replacement determinant by the same coefficient determinant.")]
	var columns: Array=[]
	for replacement: RegExMatch in replacements:
		var column:=int(replacement.get_string(1));var variable:=replacement.get_string(3)
		if column in columns or variable!=["x","y","z"][column-1]:return []
		columns.append(column)
		var numerator:=replacement.get_string(2).strip_edges()
		var answer:=replacement.get_string(4).get_slice("=",replacement.get_string(4).get_slice_count("=")-1).strip_edges().trim_suffix(".")
		var n: Variant=_number(numerator);var expected: Variant=_number(answer)
		if n==null or expected==null or not is_equal_approx(float(n)/float(d),float(expected)):return []
		result.append(_step("%s = (%s) / (%s)\n= %s"%[variable,numerator,d_text,answer],"For "+variable+", substitute the supplied replacement determinant and divide, keeping the fractions exact."))
	return result

static func _trigonometric_solutions(source: String) -> Array:
	var match_value:=RegEx.create_from_string("Find ALL x in \\[([^,]+),([^\\]]+)\\] degrees satisfying (sin|cos|tan)\\(([^\\n]+?)\\) = ([+−0-9.eE-]+)[.]").search(source)
	if match_value==null:return []
	var low: Variant=_number(match_value.get_string(1));var high: Variant=_number(match_value.get_string(2));var target: Variant=_number(match_value.get_string(5))
	var phase:=RegEx.create_from_string("^([+−0-9.eE-]+)\\*x\\+\\(([^)]+)\\)$").search(match_value.get_string(4))
	if low==null or high==null or target==null or phase==null or float(low)>float(high):return []
	var a: Variant=_number(phase.get_string(1));var b: Variant=_number(phase.get_string(2))
	if a==null or b==null or is_zero_approx(float(a)):return []
	var kind:=match_value.get_string(3)
	if kind!="tan" and absf(float(target))>1.:return []
	var reference:=rad_to_deg(atan(float(target)) if kind=="tan" else asin(float(target)) if kind=="sin" else acos(float(target)))
	var period:=180. if kind=="tan" else 360.
	var branches: Array[float]=[reference]
	if kind=="sin" and not is_equal_approx(reference,180.-reference):branches.append(180.-reference)
	elif kind=="cos" and not is_zero_approx(reference):branches.append(-reference)
	var phase_low:=minf(float(a)*float(low)+float(b),float(a)*float(high)+float(b))
	var phase_high:=maxf(float(a)*float(low)+float(b),float(a)*float(high)+float(b))
	var answers: Array[float]=[]
	for branch: float in branches:
		var start:=ceili((phase_low-branch)/period-.00000001)
		var finish:=floori((phase_high-branch)/period+.00000001)
		if finish-start>48:return []
		for turn in range(start,finish+1):
			var x:=(branch+period*turn-float(b))/float(a)
			if x<float(low)-.00000001 or x>float(high)+.00000001:continue
			var angle:=deg_to_rad(float(a)*x+float(b))
			var checked:=tan(angle) if kind=="tan" else sin(angle) if kind=="sin" else cos(angle)
			if not is_equal_approx(checked,float(target)):return []
			if not answers.any(func(previous):return absf(previous-x)<.000001):answers.append(x)
	if answers.is_empty() or answers.size()>16:return []
	answers.sort()
	var families: Array[String]=[]
	for branch: float in branches:families.append("θ ≈ %s° + %s°k"%[_format(branch),_format(period)])
	var answer_text: Array[String]=[]
	for value: float in answers:answer_text.append(_format(value)+"°")
	return [_step("%s(θ) = %s\nθ = %s"%[kind,match_value.get_string(5),match_value.get_string(4)],"Solve for the whole phase angle first; the interval in the question applies to x."),_step("α = %s⁻¹(%s) ≈ %s°"%[kind,match_value.get_string(5),_format(reference)],"The inverse function gives one reference angle in degrees, not the complete solution set."),_step("\n".join(families),"Tangent repeats after one hundred eighty degrees; include every admissible integer turn." if kind=="tan" else "Include both distinct angle branches and add complete turns of three hundred sixty degrees."),_step("x = (θ − (%s)) / (%s)"%[phase.get_string(2),phase.get_string(1)],"Undo the shift and scale in the phase for every admissible angle."),_step("x ≈ "+", ".join(answer_text),"Keep all solutions in the closed requested interval, including valid endpoints, and substitute back to check them.")]

static func _complete_square(source: String) -> Array:
	var found:=RegEx.create_from_string("Complete the square to solve x²\\+\\((-?[0-9]+)\\)\\*x\\+\\((-?[0-9]+)\\)=0").search(source)
	if found==null:return []
	var b:=int(found.get_string(1));var c:=int(found.get_string(2))
	if absi(b)>10000 or absi(c)>1000000:return []
	var h:=_fraction(-b,2);var k:=_fraction(b*b-4*c,4)
	var value:=float(b*b-4*c)/4.
	var radical:=_root(_fraction(absi(b*b-4*c),4))
	var roots:="x = %s ± %s%s"%[h,"j" if value<0. else "",radical]
	if is_zero_approx(value):roots="x = "+h
	return [_step("x² + (%d)x + (%d) = 0"%[b,c],"Start from the supplied equation with leading coefficient one."),_step("x² + (%d)x = %d\nAdd (%s)² to both sides"%[b,-c,_fraction(b,2)],"Move the constant, halve the coefficient of x, and add the square of that half to preserve equality."),_step("(x − (%s))² = %s\nh = %s; k = %s"%[h,k,h,k],"The left side is now one perfect square; read the center and the squared-side value from this form."),_step(roots,"Take both square-root signs."+(" A negative squared-side value requires the imaginary unit j." if value<0. else " Keep a non-square radical exact.")),_step("2(%s) + (%d) = 0\n(%s)² + (%d)(%s) + (%d) + (%s) = 0"%[h,b,h,b,h,c,k],"Check the center and constant terms: substituting either root cancels the cross term and gives zero in the original equation.")]

static func _half_angle(source: String) -> Array:
	var found:=RegEx.create_from_string("Given theta=(-?[0-9]+) degrees, evaluate (sin|cos)\\(theta/2\\)").search(source)
	if found==null:return []
	var theta:=int(found.get_string(1));var kind:=found.get_string(2)
	if absi(theta)>720:return []
	var cosines:={0:[1,1],60:[1,2],90:[0,1],120:[-1,2],180:[-1,1],240:[-1,2],270:[0,1],300:[1,2]}
	var normalized:=posmod(theta,360)
	if not cosines.has(normalized):return []
	var pair: Array=cosines[normalized]
	var cosine:=_fraction(int(pair[0]),int(pair[1]))
	var numerator:=int(pair[1])+int(pair[0])*(1 if kind=="cos" else -1)
	var squared:=_fraction(numerator,2*int(pair[1]))
	var half:=float(theta)/2.
	var actual:=cos(deg_to_rad(half)) if kind=="cos" else sin(deg_to_rad(half))
	var sign_value:=-1 if actual<-.000000001 else 1
	var sign_text:="−" if sign_value<0 else "+"
	var operation:="+" if kind=="cos" else "−"
	if not is_equal_approx(actual*actual,float(_number(squared))):return []
	return [_step("θ / 2 = %s°\nSign = %s1"%[_format(half),sign_text],"Locate the half angle on the unit circle to choose the sign before taking a square root."),_step("%s²(θ/2) = (1 %s cos θ) / 2"%[kind,operation],"Use the half-angle identity for the requested function; this equation first gives its squared magnitude."),_step("cos(%d°) = %s\n(1 %s (%s)) / 2 = %s"%[theta,cosine,operation,cosine,squared],"Substitute the exact cosine of the original angle and simplify the fraction."),_step("%s(%s°) = %s%s"%[kind,_format(half),"−" if sign_value<0 else "",_root(squared)],"Take the exact square root and apply the sign determined from the half-angle quadrant.")]

static func waveform_parameters(source: String) -> Dictionary:
	var displayed:=RegEx.create_from_string("^For y=([+−0-9.eE-]+)\\+\\(([+−0-9.eE-]+)\\)\\*(sin|cos)\\(360\\*\\(([xt])-\\(([+−0-9.eE-]+)\\)\\)/\\(([+−0-9.eE-]+)\\)\\)").search(source)
	if displayed!=null:
		var offset: Variant=_number(displayed.get_string(1));var scale: Variant=_number(displayed.get_string(2));var shift: Variant=_number(displayed.get_string(5));var period: Variant=_number(displayed.get_string(6))
		if offset==null or scale==null or shift==null or period==null or is_zero_approx(float(scale)) or float(period)<=0. or float(period)>100000. or 1./float(period)>100000000.:return {}
		return {"amplitude":float(scale),"amplitude_magnitude":absf(float(scale)),"offset":float(offset),"period":float(period),"frequency":1./float(period),"shift":float(shift),"phase":-TAU*float(shift)/float(period),"kind":displayed.get_string(3),"input_symbol":displayed.get_string(4),"angle_unit":"degrees"}
	var found:=RegEx.create_from_string("^v\\(t\\)=([0-9.]+)\\*sin\\(2\\*pi\\*([0-9.]+)\\*t\\+\\((-?[0-9]+)\\*pi/6\\)\\) V").search(source)
	if found==null:return {}
	var amplitude: Variant=_number(found.get_string(1));var frequency: Variant=_number(found.get_string(2))
	var phase_index:=int(found.get_string(3))
	if amplitude==null or frequency==null or float(amplitude)<=0. or float(frequency)<=0. or float(frequency)>100000. or absi(phase_index)>120:return {}
	var phase:=float(phase_index)*PI/6.
	return {"amplitude":float(amplitude),"amplitude_magnitude":float(amplitude),"offset":0.,"frequency":float(frequency),"phase":phase,"period":1./float(frequency),"shift":-phase/(TAU*float(frequency)),"phase_index":phase_index,"kind":"sin","input_symbol":"t","angle_unit":"radians"}

static func closing_summary(source: String) -> Dictionary:
	var notation:=scientific_parameters(source)
	if not notation.is_empty():return {"equation":_scientific_equation(notation),"meaning":"Normalized coefficient: 1 ≤ |a| < 10."}
	var conversion:=complex_conversion_parameters(source)
	if not conversion.is_empty():return {"equation":_conversion_result(conversion),"meaning":"r: magnitude; θ: angle in degrees. a: real; b: imaginary."}
	var p:=waveform_parameters(source)
	if p.is_empty() or p.get("angle_unit","")!="degrees":return {}
	var a:=float(p.amplitude);var d:=float(p.offset);var period:=float(p.period);var h:=float(p.shift)
	var input:=str(p.input_symbol)
	var translated:=input if is_zero_approx(h) else "%s %s %s"%[input,"-" if h>0. else "+",_format(absf(h))]
	var equation:="y = %s %s %s * %s(360 * (%s) / %s)"%[_format(d),"-" if a<0. else "+",_format(absf(a)),str(p.kind),translated,_format(period)]
	# These generated sources explicitly specify seconds. A differently worded
	# equation can still be summarized without inventing a time or output unit.
	var seconds:="period (s)" in source or "seconds" in source.to_lower()
	var time_unit:=" s" if seconds else " input units"
	var frequency_unit:=" Hz" if seconds else " per input unit"
	var meaning:="Amplitude = %s; midline y = %s\nT = %s%s; f = %s%s\nh = %s%s; %s ≤ y ≤ %s"%[_format(absf(a)),_format(d),_format(period),time_unit,_format(1./period),frequency_unit,_format(h),time_unit,_format(d-absf(a)),_format(d+absf(a))]
	var narration:="The amplitude is %s about midline %s, with period %s%s and frequency %s%s. In this displayed degree form the horizontal shift is %s%s and the output ranges from %s to %s."%[_format(absf(a)),_format(d),_format(period)," seconds" if seconds else " input units",_format(1./period)," hertz" if seconds else " cycles per input unit",_format(h)," seconds" if seconds else " input units",_format(d-absf(a)),_format(d+absf(a))]
	return {"equation":equation,"meaning":meaning,"narration":narration}

static func _displayed_waveform(source: String) -> Array:
	var p:=waveform_parameters(source)
	if p.is_empty() or p.get("angle_unit","")!="degrees":return []
	var a:=float(p.amplitude);var d:=float(p.offset);var t:=float(p.period);var h:=float(p.shift)
	var points: Array[String]=[]
	for index in 5:
		var angle:=PI*.5*index
		var value:=d+a*(sin(angle) if p.kind=="sin" else cos(angle))
		points.append("(%s, %s)"%[_format(h+t*index/4.),_format(value)])
	return [_step("D = %s; A = %s\nh = %s s; T = %s s"%[_format(d),_format(a),_format(h),_format(t)],"Match the supplied offset, signed coefficient, horizontal shift and period to the displayed form; the angle inside the function is in degrees."),_step("Amplitude = |%s| = %s\nMidline: y = %s"%[_format(a),_format(absf(a)),_format(d)],"Amplitude is the magnitude of the coefficient; a negative coefficient reflects the waveform about its midline."),_step("T = %s s\nf = 1 / (%s) = %s Hz"%[_format(t),_format(t),_format(1./t)],"The period is in seconds and its reciprocal is frequency in hertz."),_step("Minimum = %s − %s = %s\nMaximum = %s + %s = %s"%[_format(d),_format(absf(a)),_format(d-absf(a)),_format(d),_format(absf(a)),_format(d+absf(a))],"Subtract and add the amplitude to the midline to find the complete output range."),_step("%s starts at h = %s s; T/4 = %s s\n"%[str(p.input_symbol),_format(h),_format(t/4.)]+", ".join(points),"Evaluate five quarter-cycle positions from the displayed shift through one complete period; each pair is input time in seconds followed by the output value.")]

static func complex_power_parameters(source: String) -> Dictionary:
	var found:=RegEx.create_from_string("^Calculate \\(([+−0-9.eE-]+)\\+j\\*\\(([+−0-9.eE-]+)\\)\\)\\^([0-9]+) in rectangular form using De Moivre").search(source)
	if found==null:return {}
	var real_value: Variant=_number(found.get_string(1));var imaginary: Variant=_number(found.get_string(2));var exponent:=int(found.get_string(3))
	if real_value==null or imaginary==null or exponent<1 or exponent>12:return {}
	var a:=float(real_value);var b:=float(imaginary);var magnitude:=sqrt(a*a+b*b)
	if magnitude==0.:return {}
	var real_result:=1.;var imaginary_result:=0.
	for _index in exponent:
		var next_real:=real_result*a-imaginary_result*b
		imaginary_result=real_result*b+imaginary_result*a;real_result=next_real
		if not is_finite(real_result) or not is_finite(imaginary_result) or maxf(absf(real_result),absf(imaginary_result))>1000000000000.:return {}
	var phase:=atan2(b,a);var result_magnitude:=pow(magnitude,exponent)
	if absf(real_result-result_magnitude*cos(exponent*phase))>maxf(1.,result_magnitude)*.000000001 or absf(imaginary_result-result_magnitude*sin(exponent*phase))>maxf(1.,result_magnitude)*.000000001:return {}
	return {"real":a,"imaginary":b,"power":exponent,"magnitude":magnitude,"phase":phase,"result_real":real_result,"result_imaginary":imaginary_result,"result_magnitude":result_magnitude,"result_phase":exponent*phase}

static func _complex_power(source: String) -> Array:
	var p:=complex_power_parameters(source)
	if p.is_empty():return []
	var a:=_format(float(p.real));var b:=_format(float(p.imaginary));var n:=int(p.power)
	var phase:=_format(rad_to_deg(float(p.phase)))
	var sign_text:=" − " if float(p.result_imaginary)<0. else " + "
	var result:=_format(float(p.result_real))+sign_text+_format(absf(float(p.result_imaginary)))+"j"
	return [_step("z = %s + j(%s)\nr = √((%s)² + (%s)²) ≈ %s"%[a,b,a,b,_format(float(p.magnitude))],"Keep the supplied rectangular components and use their perpendicular distances to obtain the nonnegative magnitude."),_step("θ = atan2(%s, %s) ≈ %s°"%[b,a,phase],"Use both component signs in the two-argument arctangent so the angle belongs to the correct quadrant; keep full precision internally."),_step("r^%d = (√((%s)² + (%s)²))^%d\n≈ %s"%[n,a,b,n,_format(float(p.result_magnitude))],"Raise the magnitude to the requested integer power."),_step("%dθ ≈ %d × (%s°)\n≈ %s°"%[n,n,phase,_format(rad_to_deg(float(p.result_phase)))],"Multiply the original angle by the same integer power; complete turns may be removed without changing the point."),_step("Re(z^%d) = r^%d cos(%dθ) ≈ %s\nIm(z^%d) = r^%d sin(%dθ) ≈ %s\nz^%d ≈ %s"%[n,n,n,_format(float(p.result_real)),n,n,n,_format(float(p.result_imaginary)),n,result],"Project the powered magnitude back onto both axes; an independent repeated rectangular multiplication confirms the final components.")]

static func _sum_wave(_source: String) -> Array:
	return [_step("a = 1; b = 1\nR = √(a² + b²) = √2","Read the sine and cosine coefficients separately and combine their perpendicular contributions to find the resultant amplitude."),_step("cos φ = 1/√2; sin φ = 1/√2\nφ = π/4 rad","Both coefficients are positive, so the phase is in the first quadrant."),_step("√2 sin(t + π/4)\n= √2[sin t cos(π/4) + cos t sin(π/4)]\n= sin t + cos t","Expand the angle sum and substitute the equal sine and cosine values of pi over four to recover both original terms."),_step("Amplitude = √2; midline = 0\nPeriod = 2π; shift = −π/4","The input angle is in radians; this resultant has zero offset and a horizontal shift to the left by pi over four."),_step("t = 0: sin 0 + cos 0 = 1\n√2 sin(π/4) = 1","Check the stated input zero in both forms; both give exactly one.")]

static func _waveform(source: String) -> Array:
	var parameters:=waveform_parameters(source)
	var at:=RegEx.create_from_string("and v\\(([0-9]+)/([0-9]+)\\) V").search(source)
	if parameters.is_empty() or at==null:return []
	var amplitude:=float(parameters.amplitude);var frequency:=float(parameters.frequency)
	var phase_index:=int(parameters.phase_index);var numerator:=int(at.get_string(1));var denominator:=int(at.get_string(2))
	if denominator<=0 or denominator>100000 or numerator>100000:return []
	if not is_equal_approx(float(frequency),round(float(frequency))):return []
	var f:=roundi(float(frequency));var sample:=_fraction(numerator,denominator)
	var phase_coefficient:=_fraction(12*f*numerator+phase_index*denominator,6*denominator)
	var argument:=float(_number(phase_coefficient))*PI
	var result:=float(amplitude)*sin(argument)
	var shift:=_fraction(-phase_index,12*f)
	return [_step("A = %s V; f = %d Hz\nφ = %dπ/6 rad"%[_format(float(amplitude)),f,phase_index],"Compare the supplied waveform with amplitude times sine of angular frequency times time plus phase; the angle is in radians."),_step("ω = 2πf = %dπ rad/s\nT = 1/%d s ≈ %s s"%[2*f,f,_format(1./float(f))],"One cycle is two pi radians; frequency determines both angular frequency and the reciprocal period."),_step("h = −φ/ω\n= %s s"%shift,"Set the complete phase to zero to find the horizontal shift; its unit is seconds, not radians."),_step("t = %s s\nωt + φ = (%s)π rad"%[sample,phase_coefficient],"Substitute the requested time into the complete angle before applying sine."),_step("v(%s) = %s sin((%s)π)\n≈ %s V"%[sample,_format(float(amplitude)),phase_coefficient,_format(result)],"Evaluate sine in radians and multiply by the amplitude; the sign gives the instantaneous voltage polarity.")]

static func _exponential(source: String) -> Array:
	var found:=RegEx.create_from_string("^Solve ([0-9.]+)\\^\\(([+−0-9.eE-]+)\\*x\\+\\(([+−0-9.eE-]+)\\)\\)=([0-9.]+)[.] Give x to ([1-8]) decimal places[.]").search(source)
	if found==null:return []
	var base: Variant=_number(found.get_string(1));var coefficient: Variant=_number(found.get_string(2));var shift: Variant=_number(found.get_string(3));var target: Variant=_number(found.get_string(4))
	if base==null or coefficient==null or shift==null or target==null or float(base)<=0. or is_equal_approx(float(base),1.) or is_zero_approx(float(coefficient)) or float(target)<=0.:return []
	var value:=(log(float(target))/log(float(base))-float(shift))/float(coefficient)
	if not is_finite(value) or not is_equal_approx(pow(float(base),float(coefficient)*value+float(shift)),float(target)):return []
	var answer:=("%."+found.get_string(5)+"f")%value
	return [_step("%s^(%sx + (%s)) = %s"%[found.get_string(1),found.get_string(2),found.get_string(3),found.get_string(4)],"Both sides are positive; the given base is positive and different from one."),_step("(%sx + (%s)) ln(%s) = ln(%s)"%[found.get_string(2),found.get_string(3),found.get_string(1),found.get_string(4)],"Take natural logarithms of both sides, bringing the complete exponent down as a multiplier."),_step("%sx + (%s) = ln(%s) / ln(%s)"%[found.get_string(2),found.get_string(3),found.get_string(4),found.get_string(1)],"Divide by the nonzero logarithm of the base."),_step("x = (ln(%s)/ln(%s) − (%s)) / %s\n≈ %s"%[found.get_string(4),found.get_string(1),found.get_string(3),found.get_string(2),answer],"Subtract the shift, divide by the coefficient, and round only the final answer to the requested decimal places.")]

static func _card_probability(source: String) -> Array:
	var found:=RegEx.create_from_string("Find P\\(card is suit (hearts|diamonds|clubs|spades) (AND|OR) rank (ace|[2-9]|10|jack|queen|king)\\)").search(source)
	if found==null:return []
	var intersection:=found.get_string(2)=="AND"
	var count:=1 if intersection else 16
	return [_step("N = 52 equally likely cards","The standard deck has fifty-two cards and no jokers; every single card is equally likely."),_step("Suit: 13 cards\nRank: 4 cards\nBoth: 1 card","Exactly one card has both the named suit and the named rank."),_step("F = 1" if intersection else "F = 13 + 4 − 1 = 16","For AND, count only the intersection." if intersection else "For inclusive OR, add both counts and subtract their one shared card so it is counted once."),_step("P = F / N\n= %d/52 = %s"%[count,_fraction(count,52)],"Divide favorable cards by all fifty-two equally likely cards and reduce the exact fraction.")]

## Parse exact generated problem forms; do not invent numbers from a title.
static func scientific_parameters(source: String) -> Dictionary:
	var match_result:=RegEx.create_from_string("^Express ([+-]?[0-9]{1,8})e([+-]?[0-9]{1,3}) in normalized scientific notation[.]").search(source)
	if match_result==null:return {}
	var coefficient:=int(match_result.get_string(1))
	var exponent:=int(match_result.get_string(2))
	if coefficient==0 or absi(exponent)>100:return {}
	var shift:=str(absi(coefficient)).length()-1
	var mantissa:=float(coefficient)/pow(10.,shift)
	return {"coefficient":coefficient,"exponent":exponent,"shift":shift,"mantissa":mantissa,"normalized_exponent":exponent+shift,"original":match_result.get_string(1)+"e"+match_result.get_string(2)}

static func _scientific_equation(p: Dictionary) -> String:
	return "%d × 10^(%d) = %s × 10^(%d)"%[int(p.coefficient),int(p.exponent),_format(float(p.mantissa),8),int(p.normalized_exponent)]

static func _scientific_steps(p: Dictionary) -> Array:
	return [
		_step("%d × 10^(%d)"%[int(p.coefficient),int(p.exponent)],"Read the supplied coefficient and power of ten separately."),
		_step("%d = %s × 10^(%d)"%[int(p.coefficient),_format(float(p.mantissa),8),int(p.shift)],"Move the decimal until the coefficient has magnitude at least one and less than ten. Preserve its sign."),
		_step("%d + %d = %d"%[int(p.exponent),int(p.shift),int(p.normalized_exponent)],"Combine the original exponent with the decimal shift, so the value does not change."),
		_step(_scientific_equation(p),"This is normalized scientific notation.")
	]

static func complex_conversion_parameters(source: String) -> Dictionary:
	var numeric:="([+-]?[0-9]+(?:[.][0-9]+)?(?:[eE][+-]?[0-9]+)?)"
	var polar:=RegEx.create_from_string("^Convert "+numeric+" exp\\(j\\*\\("+numeric+" degrees\\)\\) to rectangular form[.]").search(source)
	if polar!=null:
		var radius: Variant=_number(polar.get_string(1))
		var degrees: Variant=_number(polar.get_string(2))
		if radius==null or degrees==null or float(radius)<0. or float(radius)>10000. or absf(float(degrees))>360000.:return {}
		var angle:=deg_to_rad(float(degrees))
		return {"direction":"rectangular","radius":float(radius),"degrees":float(degrees),"real":float(radius)*cos(angle),"imaginary":float(radius)*sin(angle)}
	var rectangular:=RegEx.create_from_string("^Convert "+numeric+"\\+j\\*\\("+numeric+"\\) to (polar|exponential) form[.]").search(source)
	if rectangular==null:return {}
	var real_value: Variant=_number(rectangular.get_string(1))
	var imaginary: Variant=_number(rectangular.get_string(2))
	if real_value==null or imaginary==null:return {}
	var a:=float(real_value);var b:=float(imaginary)
	var magnitude:=sqrt(a*a+b*b)
	if magnitude<=0. or magnitude>10000.:return {}
	return {"direction":rectangular.get_string(3),"radius":magnitude,"degrees":rad_to_deg(atan2(b,a)),"real":a,"imaginary":b}

static func _conversion_result(p: Dictionary) -> String:
	if p.direction=="rectangular":
		return "z ≈ %.5f %s j%.5f"%[float(p.real),"-" if float(p.imaginary)<0. else "+",absf(float(p.imaginary))]
	if p.direction=="exponential":
		return "z ≈ %.5f exp(j × %.5f°)"%[float(p.radius),float(p.degrees)]
	return "z ≈ %.5f ∠ %.5f°"%[float(p.radius),float(p.degrees)]

static func _conversion_steps(p: Dictionary) -> Array:
	if p.direction=="rectangular":
		return [
			_step("r = %s; θ = %s°"%[_format(float(p.radius),8),_format(float(p.degrees),8)],"Use the supplied magnitude and angle. The angle is in degrees."),
			_step("a = r cos θ; b = r sin θ","The real coordinate is the horizontal projection; the imaginary coordinate is the vertical projection."),
			_step("a ≈ %.5f; b ≈ %.5f"%[float(p.real),float(p.imaginary)],"Evaluate cosine and sine in degree mode, keeping full precision until rounding."),
			_step(_conversion_result(p),"Combine the two signed coordinates in rectangular form.")
		]
	return [
		_step("a = %s; b = %s"%[_format(float(p.real)),_format(float(p.imaginary))],"Read the signed horizontal and vertical coordinates."),
		_step("r = √(a² + b²) ≈ %.5f"%float(p.radius),"The magnitude is the nonnegative distance from the origin."),
		_step("θ = atan2(b,a) ≈ %.5f°"%float(p.degrees),"Use both signs to select the correct quadrant. Report the angle in degrees."),
		_step(_conversion_result(p),"Write the requested form and round to five decimal places.")
	]
