extends SceneTree
const Transcript=preload("res://scripts/campus/ai/speech_transcript.gd")
var failures: Array[String]=[]

func _initialize() -> void:
	for pair: Array in [
		["Now compare two shots.","Now, compare 2 shots!"],
		["Now compare two shots.","Now compare two shots.\u200b"],
		["The word is \"current\".","The word is “current”."],
		["My bench press record is 315 pounds.","My bench press record is three hundred and fifteen pounds."],
		["The voltage is 12.5 V.","The voltage is twelve point five volts."],
		["The current is -2 A.","The current is negative two amperes."],
		["It draws 0.005 A.","It draws zero point zero zero five amps."],
		["Use 1,250 ohms.","Use one thousand two hundred fifty ohms."],
		["I can't do it. Let's ask Dr. Volts.","I cannot do it, let us ask Doctor Volts!"],
		["2 + 3 = 5.","Two plus three equals five."],
		["12 / 3 = 4.","Twelve divided by three equals four."],
		["The load is 20 mA.","The load is twenty milliamps."],
		["This is 3.3 kΩ.","This is three point three kiloohms."],
		["Use 5 mW and 2 MW.","Use five milliwatts and two megawatts."],
		["Use 4.7 µF and 10 nH.","Use four point seven microfarads and ten nanohenries."],
		["The frequency is 5 MHz.","The frequency is five megahertz."],
		["Use 5 H.","Use five henries."],
		["2 * (3 + 4) = 14.","Two times open parenthesis three plus four close parenthesis equals fourteen."],
		["Ask Mr. Bro (our teacher).","Ask Mister Bro, our teacher."],
		["I am here as a student.","I am here as a student."],
		["The signal is DC.","The signal is D C."],
		["Use V = IR.","Use voltage equals current times resistance."],
		["Use I = V/R.","Use current equals voltage divided by resistance."],
		["Use P = VI.","Use power equals voltage times current."],
		["The angle is θ.","The angle is theta."],
		["The current is 0.150 A.","The current is zero point one five zero amperes."],
		["The RMS value.","The R.M.S. value."],
		["The value is 2.5e-3.","The value is two point five times ten to the power of negative three."],
		["The result is 3².","The result is three squared."],
		["Divide by √2.","Divide by the square root of two."],
		["Use I = ΔQ / Δt.","Use current equals the change in charge divided by the change in time."],
		["V_rms = V_peak / √2.","RMS voltage equals peak voltage divided by the square root of two."],
		["2 × 3 = 6.","Two times three equals six."],
		["6 ÷ 2 = 3.","Six divided by two equals three."],
		["The result is R₁.","The result is R subscript one."],
		["The RMS value.","The root mean square value."],
		["Use 1e+3 V.","Use one times ten to the power of three volts."],
		["Compare 2.5e-3, then 2.5e-2.","Compare two point five times ten to the power of negative three, then two point five times ten to the power of negative two."]
	]:
		if not Transcript.matches(pair[0],pair[1]):failures.append("Equivalent: "+str(pair)+" => "+Transcript.canonical(pair[0])+" / "+Transcript.canonical(pair[1]))
	for pair: Array in [
		["Now compare two shots.","Now compare three shots."],
		["Now compare two shots.","Compare two shots."],
		["Now compare two shots.","Now compare two shots. They are equal."],
		["I am not\u200bable.","I am notable."],
		["The voltage is 12.5 V.","The voltage is one hundred twenty five volts."],
		["The current is -2 A.","The current is two amperes."],
		["Do not touch the terminal.","Do touch the terminal."],
		["Use 3 mA.","Use three megaamperes."],
		["Use 3 MA.","Use three milliamperes."],
		["Use 5 mW.","Use 5 MW."],
		["Use 5 mW.","Use five MW."],
		["Use 5 mF.","Use 5 MF."],
		["Use 5 mHz.","Use 5 MHz."],
		["The value is 5 H.","The value is 5 h."],
		["2 * (3 + 4) = 14.","2 * 3 + 4 = 14."],
		["x * (y + z).","x * y + z."],
		["The interval is [1, 2].","The interval is (1, 2)."],
		["The answer is 2 + 3.","The answer is two times three."],
		["Use V = IR.","Use voltage equals current divided by resistance."],
		["Use I = V/R.","Use current equals voltage divided by power."],
		["Use P = VI.","Use power equals voltage times current plus two."],
		["The angle is θ.","The angle is phi."],
		["My record is 315 pounds.","My record is three hundred fifty pounds."],
		["The value is 12.05.","The value is twelve point five."],
		["Say one two.","Say three."],
		["The value is 2.5e-3.","The value is two point five times ten to the power of three."],
		["The result is 3².","The result is three cubed."],
		["Divide by √2.","Divide by the square root of three."],
		["Use I = ΔQ / Δt.","Use current equals the change in time divided by the change in charge."],
		["V_rms = V_peak / √2.","RMS voltage equals peak voltage times the square root of two."],
		["The result is R₁.","The result is R subscript two."],
		["Use 2.5e-3.4.","Use two point five times ten to the power of negative three."],
		["Use 1e+3 V.","Use one times ten to the power of negative three volts."],
		["Yes.","Yes. I promise."],
		["...","!"],
		["A line.",""]
	]:
		if Transcript.matches(pair[0],pair[1]):failures.append("Mismatch accepted: "+str(pair))
	for original in ["Use V = IR.","Apply I = V/R.","The value is 5 kΩ.","The angle is θ.","Divide by √2.","Use I = ΔQ / Δt.","V_rms = V_peak / √2.","2 × 3 = 6.","6 ÷ 2 = 3.","The result is R₁.","The RMS value.","The value is 2.5e-3."]:
		var spoken:=Transcript.spoken_form(original)
		if spoken==original or not Transcript.matches(original,spoken):failures.append("Unsafe or missing spoken-form conversion: "+original)
	var diagnostic:=Transcript.comparison("Now compare two shots.","Now compare three shots.")
	if diagnostic.matched or diagnostic.first_difference!=2 or diagnostic.expected_token!="2" or diagnostic.actual_token!="3" or not diagnostic.short_utterance:failures.append("Short transcript mismatch lacks precise local evidence")
	for failure: String in failures:push_error(failure)
	print("SPEECH_TRANSCRIPT ","PASS" if failures.is_empty() else "FAIL")
	quit(0 if failures.is_empty() else 1)
