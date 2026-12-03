extends RefCounted
## Reviewed, source-matched reasoning for digital applications. These steps
## explain the model; the caller retains the complete source as the last beat.
## Each narration is one sentence so it keeps its own speech/reveal boundary.

static func _step(text: String,narration: String) -> Dictionary:
	return {"text":text,"narration":narration}

static func steps(source: String) -> Array:
	var text:=source.strip_edges()
	if text.begins_with("Sketch a low-to-high transition on a time axis"):
		return [
			_step("Time →\nVoltage: low range → high range","Draw time horizontally and physical input voltage vertically; the rising trace moves from the device's low range toward its high range."),
			_step("Physical voltage changes continuously\nLogic interpretation: LOW → HIGH","Use the specified device thresholds to interpret those voltage ranges; the voltage during the transition need not represent a valid settled logic level."),
			_step("Represented logic: 0 → 1\nLogic 1 is not necessarily 1 V","The timing diagram represents a change from logic zero to logic one; it does not assign a universal one-volt value to a logical high.")]
	if text.begins_with("A 200 Hz waveform has T = 5 ms") and "high for 1 ms" in text:
		return [
			_step("f = 200 Hz\nT = 1/f","Frequency counts complete cycles each second; invert it to find the duration of one whole cycle."),
			_step("T = (1/200) s\nT = 0.005 s = 5 ms","One divided by two hundred is five thousandths of a second, which is five milliseconds."),
			_step("D = 1/5 = 0.2","Divide the one-millisecond high interval by the five-millisecond whole period; use the same time unit in both quantities."),
			_step("D = 0.2 = 20%","The high interval occupies one fifth of each cycle; multiplying that fraction by one hundred expresses it as twenty percent.")]
	if text.begins_with("A 200 Hz periodic waveform has a period of 1/200 s"):
		return [
			_step("f = 200 Hz\nT = 1/f","Two hundred complete cycles fit into one second, so divide that second by two hundred to find one period."),
			_step("T = (1/200) s = 0.005 s","Take the reciprocal of frequency; the answer is a duration rather than a count of cycles per second."),
			_step("T = 0.005 s = 5 ms","Convert seconds to milliseconds by multiplying the numerical value by one thousand.")]
	if text.begins_with("Binary 1011 has weights") or text.begins_with("Binary 1011 equals 8 + 2 + 1"):
		var result: Array=[
			_step("2³ = 8; 2² = 4\n2¹ = 2; 2⁰ = 1","The four binary positions have weights eight, four, two and one from left to right; each position doubles the weight to its right."),
			_step("N = 1×8 + 0×4 + 1×2 + 1×1","Multiply each bit by its position weight; the zero in the four's position contributes nothing but keeps the later bits in their correct positions."),
			_step("N = 8 + 0 + 2 + 1 = 11","Add the active weights to get eleven in decimal; reading the written bits as a decimal number would use the wrong place values.")]
		if "hexadecimal B" in text:result.append(_step("Decimal 11 uses the hexadecimal digit B","A single hexadecimal digit can represent values from zero through fifteen; the digit B represents the decimal value eleven."))
		return result
	if text.begins_with("For A = 1 and B = 0, AND is 0"):
		return [
			_step("A = 1; B = 0","Set the same two inputs for every gate so that the output comparison changes only the gate's rule."),
			_step("AND(1,0) = 0\nOR(1,0) = 1","AND needs both inputs high, while OR needs at least one high, so these two gates give different results for this row."),
			_step("NAND(1,0) = NOT(0) = 1","NAND complements the AND result; changing its zero to one gives this gate's output."),
			_step("XOR(1,0) = 1","Two-input XOR is high when its inputs differ, which they do in this selected row.")]
	if text.begins_with("A AND (B OR NOT B) simplifies to A"):
		return [
			_step("B = 0\nNOT(B) = 1\nOR(0,1) = 1","If B is zero, its complement is one, so the expression inside the bracket is one."),
			_step("B = 1\nNOT(B) = 0\nOR(1,0) = 1","If B is one, its complement is zero, and the same bracket is still one; these cases cover both Boolean values."),
			_step("AND(A,1) = A","Replace the bracket by one; AND with one preserves either possible value of the remaining input.")]
	if text.begins_with("For A = 1 and B = 0, NOT(A AND B) = 1"):
		return [
			_step("A = 1; B = 0\nAND(1,0) = 0","Start on the left side by evaluating the AND inside the brackets before applying its outer complement."),
			_step("NOT(AND(1,0)) = NOT(0) = 1","Complement the zero AND result to obtain one for the complete left side."),
			_step("OR(NOT(1),NOT(0)) = OR(0,1) = 1","On the right side, complement each input separately and then OR those results; this produces the same output for the selected row."),
			_step("Inputs: 00, 01, 10, 11\nBoth outputs: 1, 1, 1, 0","Check the other input rows as well; both expressions are one except when both original inputs are one, establishing agreement across the full Boolean table.")]
	if text.begins_with("Compare a latch enabled throughout a high interval"):
		return [
			_step("Latch enabled HIGH:\nQ follows changes in D","During the latch's enabled high interval, the stored output can follow changes in the data input in the stated timing model."),
			_step("Positive-edge flip-flop:\nSample D only at the rising edge","The positive-edge flip-flop instead takes a sample at the low-to-high clock transition, not throughout the whole high interval."),
			_step("After the edge:\nLatch can track; flip-flop holds","While the level remains high, a later data change can pass through the latch but does not immediately replace the flip-flop's stored sample when other controls are inactive.")]
	if text.begins_with("With controls inactive and D = 1 held across a rising edge") or text.begins_with("If D is 1 immediately before an active rising edge"):
		return [
			_step("D = 1","Use the stated enabled rising-edge model with other controls inactive; the data must satisfy the applicable setup and hold timing around that edge."),
			_step("Q = D","At the active edge, the flip-flop samples the data input to determine its next stored output."),
			_step("Q = 1","The sampled data is one, so the output becomes one after the edge in this model; later data changes wait for another active edge.")]
	if text.begins_with("Trace one input change through input read, logic evaluation and output update"):
		return [
			_step("Input read\nStore the sampled input values","Consider a change just after the input-read step; this scan still holds the earlier sampled value in its input image."),
			_step("Logic evaluation\nUse the stored input image","Evaluate the program using that stored image, so a physical change missed by the read cannot alter this scan's logic result immediately."),
			_step("Output update\nApply the calculated result","The output-update step applies the result already calculated from this scan's sampled inputs."),
			_step("Next scan: read → evaluate → update","The following read can capture the changed input, and a resulting output change follows evaluation and output update; the exact delay depends on scan timing in the stated model.")]
	if text.begins_with("With run = 1 and safety condition = 0, the AND interlock"):
		return [
			_step("R = 1; S = 0","Use R for the run command and S for the safety condition; the given run request is true while the safety condition is false."),
			_step("Y = AND(R,S)","An AND interlock requires both conditions to be true before its Boolean output can enable."),
			_step("Y = AND(1,0) = 0","Substitute the stated inputs; the false safety condition keeps the output disabled despite the run request."),
			_step("AND(1,1) = 1","Only the all-true input row enables this Boolean model; that logical result alone does not establish real hardware safety integrity.")]
	if text.begins_with("A simple interlock enables an output only when both the run command and safety condition are true"):
		return [
			_step("Y = AND(R,S)","Represent the run command by R and the safety condition by S; the AND function expresses their joint requirement."),
			_step("AND(0,0) = 0\nAND(0,1) = 0\nAND(1,0) = 0","If either condition is false, at least one input is zero and the output remains disabled in each of these three rows."),
			_step("AND(1,1) = 1","The remaining row enables the Boolean output because both conditions are true; verifying that logic is separate from establishing hardware safety integrity.")]
	return []
