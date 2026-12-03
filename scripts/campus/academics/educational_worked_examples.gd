extends RefCounted
## Reviewed reasoning patterns for source examples that describe their answer
## in prose. Every match is conditional on the actual authoritative example;
## the complete source and its domain conditions remain the closing beat.
static func _step(text: String,narration: String) -> Dictionary:
	return {"text":text,"narration":narration}

static func closing_summary(source: String) -> Dictionary:
	if source.begins_with("In a 3–4–5 right triangle, choosing the angle opposite side 3 gives"):
		return {"equation":"sin θ = 3/5 = 0.6\ncos θ = 4/5 = 0.8","meaning":"Opposite: 3\nAdjacent: 4\nHypotenuse: 5"}
	if source.begins_with("0.0047 equals 4.7 × 10^−3, and 47000 equals 4.7 × 10^4 or 47 × 10^3."):
		return {"equation":"0.0047 = 4.7 × 10^(-3)\n47000 = 4.7 × 10^4 = 47 × 10^3","meaning":"Scientific: 1 ≤ |a| < 10\nEngineering: exponent multiple of 3"}
	return {}

static func steps(source: String) -> Array:
	if source.begins_with("0.0047 equals 4.7 × 10^−3, and 47000 equals 4.7 × 10^4 or 47 × 10^3."):
		return [_step("0.0047 = 4.7 × 10^(-3)","Move the decimal three places right to get four point seven. Divide by one thousand to keep the original value."),_step("47000 = 4.7 × 10^4","Move the decimal four places left. Multiply by ten thousand to keep the same number."),_step("47000 = 47 × 10^3","Engineering notation uses powers of ten in steps of three. Forty-seven times one thousand is the same value.")]
	if source.begins_with("For y = (x − 2)² + 1 with 0 ≤ x ≤ 1"):
		return [_step("y = (x − 2)² + 1\nAllowed inputs: 0 ≤ x ≤ 1","Keep the stated interval; an unconstrained minimum can lie outside the permitted inputs."),_step("Unconstrained vertex: (2, 1)\n2 > 1, so this input is excluded","The squared term is smallest at two, but two is beyond the right-hand boundary."),_step("y(0) = (0 − 2)² + 1 = 5","Evaluate the first included boundary using the original function."),_step("y(1) = (1 − 2)² + 1 = 2","Evaluate the second included boundary using the same function."),_step("The curve decreases on [0, 1]\nMinimum: y = 2 at x = 1","Both allowed endpoints lie to the left of the vertex, where this parabola decreases; the right endpoint gives the minimum.")]
	if source.begins_with("Doubling frequency doubles XL"):
		return [_step("XL = 2πfL\nXC = 1 / (2πfC)","Hold the inductance and capacitance fixed; first write the two frequency relationships."),_step("f₂ = 2f₁\nXL₂ = 2XL₁","Doubling frequency doubles the multiplier in inductive reactance."),_step("XC₂ = XC₁ / 2","Frequency is in the denominator for capacitive reactance, so doubling it halves that reactance.")]
	if source.begins_with("Two equal resistive admittances"):
		return [_step("Y₁ = 1/R\nY₂ = 1/R","Call the resistance of either equal branch R; each branch contributes the same conductance."),_step("Ytotal = 1/R + 1/R = 2/R","Parallel branches share voltage, so their conductances add."),_step("Req = 1/Ytotal = R/2","Take the reciprocal of total conductance; the equivalent resistance is half either branch resistance.")]
	if source.begins_with("A 9 V rise followed by a 3 V drop"):
		return [_step("First change: +9 V\nSecond change: −3 V","Choose one traversal direction; write a rise as positive and a drop as negative."),_step("ΔV = (+9) + (−3)","Add the signed changes; the second source opposes part of the first rise."),_step("ΔV = 6 V","The net change is a six-volt rise; adding the two magnitudes would discard the opposing sign.")]
	if source.begins_with("x + y = 2 together with 2x + 2y = 4"):
		return [_step("x + y = 2","Start with the first condition."),_step("2(x + y) = 2 × 2\n2x + 2y = 4","Doubling both sides reproduces the second equation; it adds no independent restriction."),_step("y = 2 − x","Any chosen real x gives a matching y, so there are infinitely many pairs."),_step("2x + 2y = 5\n4 ≠ 5","Changing the second right-hand side to five contradicts the first equation; no pair can satisfy both.")]
	if source.begins_with("1/(√2 + 1) becomes √2 − 1"):
		return [_step("1 / (√2 + 1)","The denominator contains a sum with a square root."),_step("(√2 − 1) / (√2 − 1) = 1","Multiply by this nonzero conjugate divided by itself, preserving the original value."),_step("(√2 + 1)(√2 − 1) = 2 − 1 = 1","The cross terms cancel, leaving the difference of two squares."),_step("1 / (√2 + 1) = √2 − 1","The numerator is the conjugate and the new denominator is one.")]
	if source.begins_with("In a 3–4–5 right triangle"):
		return [_step("Opposite = 3\nAdjacent = 4\nHypotenuse = 5","Choose the angle opposite the side of length three; side names depend on that chosen angle."),_step("sin θ = 3/5 = 0.6","Divide the opposite side by the hypotenuse to get sine."),_step("cos θ = 4/5 = 0.8","Divide the adjacent side by the same hypotenuse to get cosine.")]
	if source.begins_with("The wave y = 3 + sin t"):
		return [_step("y = 3 + sin t","This wave has midline three and sine amplitude one."),_step("ymin = 3 + (−1) = 2","The lowest sine value is minus one; adding the midline gives the lowest output."),_step("ymax = 3 + 1 = 4","The highest sine value is one; the output stays between two and four."),_step("2 ≤ y ≤ 4\nNo zero crossing","Every output is positive, so the graph never reaches zero.")]
	if source.begins_with("x² + 1 = 0 has no real solution"):
		return [_step("x² + 1 = 0","First state the equation and ask which number system is allowed."),_step("x² = −1","Subtract one from both sides; a real square cannot be negative."),_step("x = j  or  x = −j","In the complex numbers, j is defined so that its square is minus one; both signs are possible."),_step("j² + 1 = 0\n(−j)² + 1 = 0","Substitute each candidate into the original equation to verify it.")]
	if source.begins_with("Use sin²θ + cos²θ = 1 to rewrite"):
		return [_step("sin²θ + cos²θ = 1","Start with the unit-circle identity on its common domain."),_step("cos²θ = 1 − sin²θ","Subtract the same sine-squared term from both sides."),_step("1 − sin²θ = cos²θ","Read the equality in the requested direction; this is an identity, not a division by a possibly zero expression.")]
	if source.begins_with("For 3 sin(2t + π/2)"):
		return [_step("y = 3 sin(2t + π/2)\nA = 3; ω = 2; φ = π/2","Read the amplitude, angular rate and phase from the complete expression."),_step("T = 2π / 2 = π","One full cycle changes the angle by two pi; divide by the angular rate."),_step("h = −(π/2) / 2 = −π/4","Find the horizontal shift by solving for the input where the complete phase is zero; the shift is to the left.")]
	if source.begins_with("Starting from V0 = 0, after one time constant"):
		return [_step("V0 = 0\nt = τ = RC","Use the stated zero initial voltage and substitute one time constant."),_step("V(τ) = Vs(1 − e⁻¹)","At that time the exponential argument is minus one."),_step("1 − e⁻¹ ≈ 0.632\nV(τ) ≈ 0.632 Vs","The voltage is about sixty-three point two percent of its final value; it has not fully charged.")]
	if source.begins_with("log_2(8) = 3 because 2³ = 8"):
		return [_step("2³ = 8","Ask which exponent on base two produces eight."),_step("log_2(8) = 3","The logarithm records that exponent, so it is three."),_step("ln(8) / ln(2) = 3","Changing to natural logarithms gives the same exponent; the positive base is not one.")]
	if source.begins_with("The product rule gives ln(2 × 3)"):
		return [_step("ln(2 × 3) = ln(6)","First identify multiplication inside a logarithm with positive arguments."),_step("ln(2) + ln(3) = ln(6)","The product rule gives the same value as the sum of the two logarithms."),_step("ln(2 + 3) = ln(5)","A sum is a different argument; the product rule does not split this five into the sum of those logarithms.")]
	if source.begins_with("A power ratio of 100 gives 20 dB"):
		return [_step("P₂ / P₁ = 100\nlog_10(100) = 2","A power ratio of one hundred is ten to the power two."),_step("G = 10 × 2 = 20 dB","The power-ratio definition multiplies that logarithm by ten."),_step("V₂ / V₁ = 10\nlog_10(10) = 1","For equal resistances only, a voltage ratio of ten corresponds to the square of that ratio in power."),_step("G = 20 × 1 = 20 dB","The voltage-ratio form therefore uses a factor of twenty and gives the same answer.")]
	if source.begins_with("In two independent fair coin tosses"):
		return [_step("HH   HT   TH   TT","List all four equally likely ordered outcomes of two independent fair tosses."),_step("P(HT) = 1/4\nP(TH) = 1/4","Exactly one head occurs in two different, mutually exclusive orders."),_step("1/4 + 1/4 = 1/2","Add those two sequence probabilities to find exactly one head."),_step("1 − 1/4 = 3/4","At least one head excludes only the no-head outcome; use its complement.")]
	if source.begins_with("At 60 Hz with four poles"):
		return [_step("f = 60 Hz; p = 4\nns = 120f / p","Identify the frequency and pole count before calculating synchronous speed."),_step("ns = 120 × 60 / 4 = 1800 rpm","Convert electrical cycles to mechanical revolutions using the pole count."),_step("s = (1800 − 1746) / 1800 = 0.03","Slip compares the speed difference with synchronous speed, not rotor speed."),_step("s = 0.03 = 3%","Multiply the dimensionless slip fraction by one hundred to express percent.")]
	if source.begins_with("x⁴ − 5x² + 4 = 0 becomes"):
		return [_step("u = x²\nu² − 5u + 4 = 0","Substitute u for the repeated square; x to the fourth becomes u squared."),_step("(u − 1)(u − 4) = 0\nu = 1  or  u = 4","Factor and use the zero-product rule."),_step("x² = 1  or  x² = 4","Return to the original variable before giving solutions."),_step("x = ±1  or  x = ±2","Include both square-root signs and check all four values in the original equation.")]
	if source.begins_with("With A = 10 and k = −1 per second"):
		return [_step("y = A exp(kt)\nA = 10; k = −1; t = 1","Use matching seconds for the time and inverse seconds for the rate."),_step("y = 10 exp(−1) = 10/e","Substitute the complete exponent; a negative rate produces decay."),_step("y ≈ 3.679","The value is positive and smaller than ten; exponential decay approaches zero without crossing it.")]
	if source.begins_with("Once the specified method gives Q1 = 4 and Q3 = 9"):
		return [_step("Q1 = 4\nQ3 = 9","Use the quartiles supplied by the specified convention; do not change quartile algorithms midway."),_step("IQR = Q3 − Q1","Interquartile range is the distance between the upper and lower quartiles."),_step("IQR = 9 − 4 = 5","Subtract and retain the original data unit.")]
	if source.begins_with("From a bag with two red and one blue item"):
		return [_step("First red: 2/3\nSecond red without replacement: 1/2","After a red draw is removed, one red item remains among two items."),_step("(2/3)(1/2) = 1/3","Multiply the first probability by the conditional second probability."),_step("Second red with replacement: 2/3","Replacing the item restores the original counts for the next independent draw."),_step("(2/3)² = 4/9","Multiply the restored probabilities; replacement changes the answer.")]
	if source.begins_with("(x² − 1)/(x − 1) simplifies"):
		return [_step("(x² − 1) / (x − 1)\nx ≠ 1","Record the original denominator restriction before cancelling anything."),_step("x² − 1 = (x − 1)(x + 1)","Factor the numerator as a difference of squares; expansion verifies the factors."),_step("(x − 1)(x + 1) / (x − 1) = x + 1","Because x is not one, the common nonzero factor can be divided out."),_step("Result: x + 1\nOriginal domain: x ≠ 1","The simplified expression keeps the original excluded value; simplification does not fill that hole.")]
	if source.begins_with("Use In = Iload + Vload/Rn"):
		return [_step("In = Iload + Vload/Rn","At the output node, the Norton source current splits into the load current and the current through the parallel resistance."),_step("In − Vload/Rn = Iload","Subtract the parallel-resistance current from both sides, keeping the same current directions."),_step("Iload = In − Vload/Rn\nRn > 0","The port voltage Vload is measured across the positive finite Norton resistance; its signed branch current is Vload divided by Rn."),_step("Keep voltage polarity and both current arrows consistent","A negative computed load current means it flows opposite the chosen reference arrow.")]
	if source.begins_with("Successive rotation of unit-circle coordinates gives"):
		return [_step("sin(A ± B) = sin A cos B ± cos A sin B","The vertical component after successive rotations combines both original components; choose matching upper signs or matching lower signs throughout."),_step("cos(A ± B) = cos A cos B ∓ sin A sin B","The horizontal component has the opposite sign on its cross term; a plus angle uses a minus cross term."),_step("A and B use one consistent angle unit\nSine and cosine ratios are dimensionless","Apply the same degree or radian convention to both angles before evaluating the identity.")]
	return []
