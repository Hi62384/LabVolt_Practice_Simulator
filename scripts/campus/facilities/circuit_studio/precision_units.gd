extends RefCounted
## Shared physical measurement formatting. Editable text fields keep plain decimals.
static func decimal(value: float) -> String:
	if value==0.0:return "0"
	var decimals:=3 if absf(value)>=.001 else clampi(3-floori(log(absf(value))/log(10.0)),3,30)
	var result:=String.num(value,decimals)
	if "." in result:result=result.rstrip("0").trim_suffix(".")
	return "0" if result=="-0" else result

static func quantity(value: float,unit: String="") -> String:
	if not is_finite(value):return "Unavailable"
	if unit=="kg":return quantity(value*1000.0,"g")
	if value==0.0:return "0"+(" "+unit if not unit.is_empty() else "")
	var power:=2 if unit=="m²" else (3 if unit=="m³" else 1)
	if unit in ["A","V","W","F","H","Ω","g","m","m²","m³","N","N·m","Pa","S/m","Ω·m","J/kg·K","W/m·K","Hz","T"]:
		for pair in [["T",1e12],["G",1e9],["M",1e6],["k",1e3],["",1.0],["m",1e-3],["µ",1e-6],["n",1e-9],["p",1e-12],["f",1e-15],["a",1e-18]]:
			var scale:=pow(float(pair[1]),power)
			if absf(value)>=scale:
				return decimal(value/scale)+" "+str(pair[0])+unit
	if absf(value)<.001 or absf(value)>=1e9:
		var exponent:=floori(log(absf(value))/log(10.0))
		var superscript:=""
		for digit in str(exponent):
			superscript+="⁻" if digit=="-" else "⁰¹²³⁴⁵⁶⁷⁸⁹".substr(int(digit),1)
		return decimal(value/pow(10.0,exponent))+" × 10"+superscript+(" "+unit if not unit.is_empty() else "")
	return decimal(value)+(" "+unit if not unit.is_empty() else "")
