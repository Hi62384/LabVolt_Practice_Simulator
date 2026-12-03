extends RefCounted
## Use the existing bounded mathematical parser for readable formula excerpts
## and real arithmetic; never evaluate generated scripts or prose.
const Math=preload("res://scripts/mth147/math_core.gd")
const Parser=preload("res://scripts/mth147/parser.gd")
const WORDS:=["for","from","the","and","but","with","where","then","that","this","its","has","are","is","per","one","two","use","get"]

static func ascii(source: String) -> String:
	var text:=source.strip_edges().replace("−","-").replace("×","*").replace("÷","/").replace("²","^2").replace("³","^3").replace("⁴","^4").replace("¹","^1").replace("⁰","^0").replace("π","pi")
	text=RegEx.create_from_string("√([0-9]+(?:[.][0-9]+)?)").sub(text,"sqrt($1)",true).replace("√(","sqrt(")
	text=RegEx.create_from_string("[|]([^|]+)[|]").sub(text,"abs($1)",true)
	return text

static func _quantity(source: String) -> Dictionary:
	var text:=ascii(source).trim_suffix(".").strip_edges()
	var factor:=1.
	if text.ends_with("%"):
		text=text.trim_suffix("%").strip_edges();factor=.01
	if text.ends_with("°"):text=text.trim_suffix("°").strip_edges()
	var unit:=RegEx.create_from_string("\\s*([mkµ]?)(VA|var|Hz|ohms|amps|A|V|C|s|J|Ω|W|T|S|F|H)(\\^2)?$").search(text)
	if unit!=null:
		factor*={"m":.001,"k":1000.,"µ":.000001}.get(unit.get_string(1),1.)
		if not unit.get_string(3).is_empty():factor*=factor
		text=text.left(unit.get_start()).strip_edges()
	return {"text":text,"factor":factor}

static func _logic_value(text: String,depth: int=0) -> Variant:
	if text in ["0","1"]:return int(text)
	if depth>8:return null
	var call:=RegEx.create_from_string("^(AND|OR|NOT|NAND|XOR)\\((.*)\\)$").search(text)
	if call==null:return null
	var body:=call.get_string(2)
	var parts: Array[String]=[];var start:=0;var level:=0
	for i in body.length():
		if body[i]=="(":level+=1
		elif body[i]==")":level-=1
		elif body[i]=="," and level==0:parts.append(body.substr(start,i-start).strip_edges());start=i+1
	parts.append(body.substr(start).strip_edges())
	var kind:=call.get_string(1)
	if parts.size()!=(1 if kind=="NOT" else 2):return null
	var values: Array=[]
	for part in parts:
		var value: Variant=_logic_value(part,depth+1)
		if value==null:return null
		values.append(value)
	match kind:
		"NOT":return 1-int(values[0])
		"AND":return int(values[0])*int(values[1])
		"NAND":return 1-int(values[0])*int(values[1])
		"OR":return maxi(int(values[0]),int(values[1]))
		"XOR":return int(values[0])^int(values[1])
	return null

static func number(source: String) -> Variant:
	var quantity:=_quantity(source)
	var logic: Variant=_logic_value(quantity.text)
	if logic!=null:return float(logic)*float(quantity.factor)
	# An explicit pi angle is in radians unless a degree mark says otherwise.
	# Preserve the established degree convention for numeric classroom angles.
	var angle_unit:="radians" if "°" not in source and RegEx.create_from_string("\\bpi\\b").search(quantity.text)!=null else "degrees"
	var value:=Math.evaluate(quantity.text,{},angle_unit)
	return float(value.value)*float(quantity.factor) if value.get("ok",false) else null

static func rounding_error(source: String) -> float:
	# Printed source results often use = for a rounded engineering decimal.
	# Permit only half the last shown decimal place (at least two decimals),
	# scaled with its actual SI unit. Integer discrepancies remain exact.
	var quantity:=_quantity(source)
	var literal:=RegEx.create_from_string("^[+-]?[0-9]+[.]([0-9]{2,})$").search(quantity.text)
	return .5*pow(10.,-literal.get_string(1).length())*float(quantity.factor) if literal!=null else 0.

const MATH_WORDS:=["pi","alpha","beta","gamma","delta","epsilon","theta","lambda","mu","rho","sigma","phi","omega","sqrt","cbrt","root","sin","cos","tan","asin","acos","atan","atan2","sec","csc","cot","abs","factorial","choose","ln","log","exp","Vpeak","Vrms","Vp","Vs","Ip","Is","Np","Ns","Req","RAW","RAB","RWB","RL","Rth","Vth","Iload","Vload","In","Rn","Pout","Pin","PF","XL","XC","phase","torque","rpm","Mean","Wb","Hz","rad","dB","mA","mV","mW","kV","kW","kΩ","Ytotal","ymin","ymax","Vmin","Vmax","Imin","Imax","HT","TH","ns","IQR","ms","VA","var","Vpk","Ipk","VL","IL","Vphase","Vparallel","Itotal","Ibranch","Xnet","Zp","Yp","Ztotal","Rp","Va","Vb","Vab","Vnet","Vone","Pmax","Pload","AND","OR","NOT","NAND","XOR","Lower","Upper","Vport","ab","ac","bc","mx","ax","bx","cx","xy","xz","yz","aei","bfg","cdh","ceg","bdi","afh","det","ei","fh","di","fg","dh","eg","Dx","Dy","Dz"]

static func _math_word(word: String) -> bool:
	return word.length()==1 or word in MATH_WORDS

static func _expression(source: String) -> bool:
	# A display excerpt preserves complete mathematical notation, including
	# classroom forms such as sin θ and ln 8. It is never numerically executed.
	var text:=source.strip_edges().trim_suffix(".")
	if text.is_empty() or text.length()>220:return false
	for word: RegExMatch in RegEx.create_from_string("[A-Za-z]+").search_all(text):
		if not _math_word(word.get_string()):return false
	if RegEx.create_from_string("[^A-Za-z0-9 ._+*/()\\[\\]{}^=,!|−–—×÷²³⁴°πθφωαβγδελμρσΦΩητΔΣ√±∓≠≤≥<>%·:⁻¹₂₃₄₀₅₆₇₈₉]").search(text.replace("-","−"))!=null:return false
	var depth:=0
	for character in text:
		if character in "([{":depth+=1
		elif character in ")]}":depth-=1
		if depth<0:return false
	return depth==0 and text[-1] not in "+*/−−^=,:("

static func formula(source: String) -> String:
	var text:=source.replace("\n","; ").strip_edges().trim_suffix(".")
	var equals:=text.find("=")
	if equals<1:return ""
	var before:=text.left(equals).strip_edges()
	# Find the complete math island after the last prose word. Do not keep
	# trying shorter suffixes: that turned ln 8/ln 2 = 3 into the false 2 = 3.
	var start:=0
	for word: RegExMatch in RegEx.create_from_string("[A-Za-z]+").search_all(before):
		if not _math_word(word.get_string()):start=word.get_end()
	var depth:=0
	for i in before.length():
		if before[i] in "([{":depth+=1
		elif before[i] in ")]}":depth-=1
		elif depth==0 and before[i] in ",;:":start=i+1
	var left:=before.substr(start).strip_edges()
	var after:=text.substr(equals+1).strip_edges()
	var end:=after.length()
	for word: RegExMatch in RegEx.create_from_string("[A-Za-z]+").search_all(after):
		if not _math_word(word.get_string()):
			# Never cut an implicit product after its coefficient (2ab -> 2).
			# Unknown attached mathematical notation stays in the full source cue.
			if word.get_start()>0 and after[word.get_start()-1] not in " \t":return ""
			end=word.get_start();break
	depth=0
	for i in mini(end,after.length()):
		if after[i] in "([{":depth+=1
		elif after[i] in ")]}":depth-=1
		elif depth==0 and (after[i] in ",;:" or (after[i]=="." and i+1<after.length() and after[i+1]==" ")):end=i;break
	var right:=after.left(end).strip_edges().trim_suffix(".")
	return left+" = "+right if _expression(left) and _expression(right) else ""

static func formulas(source: String) -> Array[String]:
	var result: Array[String]=[]
	var clauses:=source.replace("\n","; ").replace(". ","; ").replace(" and ","; ").split(";",false)
	for clause in clauses:
		var value:=formula(str(clause))
		if not value.is_empty() and value not in result:result.append(value)
	return result

static func has_prose(source: String) -> bool:
	return RegEx.create_from_string("[A-Za-z]+").search_all(source).any(func(word):return not _math_word(word.get_string()) and word.get_string()!="or")

static func board_cues(source: String,expression: String="",prefer_last: bool=false) -> String:
	# Keep the board as a small set of reading cues. Complete authoritative
	# wording remains in narration and source_text, including all conditions.
	if source.begins_with("Setting an ideal independent voltage source to zero"):
		return "Zero ideal independent voltage source → short\nTerminal voltage stays zero"
	if source.begins_with("Setting an ideal independent current source to zero"):
		return "Zero ideal independent current source → open\nBranch current stays zero"
	var definitions:=RegEx.create_from_string("\\b([A-Za-z])\\s+(?:is|gives|sets|represents)\\s+(?:the\\s+)?([^,;.]+)").search_all(source)
	var cues: Array[String]=[]
	for definition: RegExMatch in definitions:
		var cue:=definition.get_string(1)+": "+definition.get_string(2).strip_edges()
		if cue.length()<=90 and cue not in cues:cues.append(cue)
	if cues.is_empty():
		var clauses:=source.replace("\n","; ").replace(". ","; ").split(";",false)
		for clause in clauses:
			var text:=str(clause).strip_edges().trim_suffix(".")
			if not expression.is_empty() and "=" in text:
				for equation in formulas(text):
					text=text.replace(equation,"").replace(equation.replace(" = ","="),"").strip_edges()
				if "=" in text or text.length()<8:continue
			if not text.is_empty():cues.append(text)
	if cues.is_empty() and expression.is_empty():cues.append(source.strip_edges())
	if prefer_last:cues.reverse()
	var output: Array[String]=[]
	for cue: String in cues.slice(0,2):
		if not expression.is_empty() and not output.is_empty() and (" ".join(output).length()+cue.length()>90):break
		if cue.length()>80:
			var boundary:=cue.rfind(" ",76)
			cue=cue.left(boundary if boundary>0 else 76)+"…"
		output.append(cue)
	if prefer_last:output.reverse()
	return "\n".join(output)
