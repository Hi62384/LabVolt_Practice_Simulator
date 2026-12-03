extends RefCounted
## Display-only grammar. Never evaluate expressions or modify the grading
## parser. Preserve engineering names, units and literal unsupported rows.
const View=preload("res://scripts/math_ui/expression_view.gd")
const LEXER="(?:[0-9]+(?:\\.[0-9]*)?|\\.[0-9]+)(?:[eE][+-]?[0-9]+)?|[A-Za-zΑ-Ωα-ωµ]+(?:_[A-Za-zΑ-Ωα-ω0-9]+|[0-9]+)?|[+*/^=(),!\\[\\];%°√∛≤≥≠≈∠<>±−-]|\\s+"
const SUPERSCRIPTS={"⁰":"0","¹":"1","²":"2","³":"3","⁴":"4","⁵":"5","⁶":"6","⁷":"7","⁸":"8","⁹":"9","⁻":"-","⁺":"+"}
const SUBSCRIPTS={"₀":"0","₁":"1","₂":"2","₃":"3","₄":"4","₅":"5","₆":"6","₇":"7","₈":"8","₉":"9","ₐ":"a","ₑ":"e","ₓ":"x"}
const RELATIONS={"=":"equation","≈":"approx","≤":"le","≥":"ge","≠":"neq","<":"lt",">":"gt","∠":"complex_polar"}
const OPS={"+":"add","-":"sub","±":"pm","*":"mul","/":"div","^":"pow"}
const UNITS=["A","mA","µA","μA","V","mV","kV","C","s","ms","µs","μs","Hz","kHz","MHz","Ω","kΩ","MΩ","W","mW","kW","VA","var","J","F","µF","μF","nF","H","mH","T","Wb","rad","rpm","dB","%","°"]
const FUNCTIONS=["sqrt","cbrt","root","sin","cos","tan","asin","acos","atan","atan2","sec","csc","cot","abs","factorial","choose","ln","log","exp"]
static var lexer:=RegEx.create_from_string(LEXER)
static var identifier:=RegEx.create_from_string("^[A-Za-zΑ-Ωα-ωµ]")
static var measured_tokens:=RegEx.create_from_string("[A-Za-zΑ-Ωα-ωµ]+(?:_[A-Za-z0-9]+|[0-9]+)?|[0-9]+(?:[.][0-9]+)?")
var tokens: Array[String]=[]
var at:=0
var failed:=false
var nodes:=0

static func normalize(raw: String) -> String:
	var text:=raw.replace("×","*").replace("·","*").replace("÷","/").replace("−","-").replace("Mean square","Mean_square")
	var result:=""
	var index:=0
	while index<text.length():
		var character:=text[index]
		if SUPERSCRIPTS.has(character):
			var power:=""
			while index<text.length() and SUPERSCRIPTS.has(text[index]):
				power+=str(SUPERSCRIPTS[text[index]])
				index+=1
			result+="^("+power+")"
		elif SUBSCRIPTS.has(character):
			var sub:=""
			while index<text.length() and SUBSCRIPTS.has(text[index]):
				sub+=str(SUBSCRIPTS[text[index]])
				index+=1
			result+="_"+sub
		else:
			result+=character
			index+=1
	return result

static func parse(raw: String) -> Dictionary:
	if raw.strip_edges().is_empty() or raw.length()>256:return {}
	var source:=normalize(raw.strip_edges())
	var parser:=new()
	var cursor:=0
	for item: RegExMatch in lexer.search_all(source):
		if item.get_start()!=cursor:return {}
		cursor=item.get_end()
		var word:=item.get_string()
		if not word.strip_edges().is_empty():parser.tokens.append(word)
	if cursor!=source.length() or parser.tokens.size()>128:return {}
	var result: Dictionary
	if parser.peek() in RELATIONS:
		var prefix:=parser.take()
		result={"op":"relation_prefix","value":prefix,"args":[parser.expression(0,0)]}
	else:result=parser.expression(0,0)
	return result if not parser.failed and parser.at==parser.tokens.size() and not result.is_empty() else {}

func peek() -> String:
	return tokens[at] if at<tokens.size() else ""

func take() -> String:
	var token:=peek()
	at+=1
	return token

func expect(token: String) -> bool:
	if peek()!=token:
		failed=true
		return false
	at+=1
	return true

static func symbol(name: String) -> Dictionary:
	if name=="Mean_square":return {"op":"symbol","name":"Mean square","source_name":name}
	var split:=name.find("_")
	if split<0:
		var engineering:=RegEx.create_from_string("^([VIRPQLCZXYN])([0-9]+|rms|RMS|peak|pk|eq|AB|BA|A|B|L|C|p|s|th)$").search(name)
		if engineering!=null:split=engineering.get_end(1)
	if split>0:
		var suffix:=name.substr(split+1) if name[split]=="_" else name.substr(split)
		if not suffix.is_empty():
			return {"op":"subscript","source_name":name,"args":[{"op":"symbol","name":name.left(split)},{"op":"symbol","name":suffix}]}
	return {"op":"symbol","name":name}

func expression(minimum: int,depth: int) -> Dictionary:
	nodes+=1
	if depth>16 or nodes>160 or failed:
		failed=true
		return {}
	var word:=take()
	var left: Dictionary={}
	if word in ["+","-","√","∛"]:
		var arg:=expression(25 if word in ["+","-"] else 31,depth+1)
		left=arg if word=="+" else {"op":{"-":"neg","√":"sqrt","∛":"cbrt"}[word],"args":[arg]}
	elif word=="(":
		left=expression(0,depth+1)
		expect(")")
	elif word=="[":
		# Bracketed matrices and vectors are bounded and rectangular.
		var rows: Array=[]
		if peek()=="[":
			while not failed and rows.size()<6:
				if not expect("["):break
				var row:=read_cells("]",depth+1)
				rows.append(row)
				if not expect("]"):break
				if peek()!=",":break
				take()
			expect("]")
		else:
			rows.append(read_cells("]",depth+1))
			while peek()==";" and rows.size()<6 and not failed:
				take()
				rows.append(read_cells("]",depth+1))
			expect("]")
		if rows.is_empty() or rows[0].is_empty() or rows.any(func(row):return row.size()!=rows[0].size()):
			failed=true
			return {}
		left=rows[0][0] if rows.size()==1 and rows[0].size()==1 else {"op":"matrix","rows":rows}
	elif word.is_valid_float():
		left={"op":"num","value":word}
		if peek() in UNITS:
			left={"op":"text","value":word+" "+take()}
	elif identifier.search(word)!=null:
		if peek()=="(" and (word in FUNCTIONS or word.length()==1 or word in ["AND","OR","NOT","NAND","NOR","XOR"]):
			take()
			var args:=read_cells(")",depth+1)
			if not expect(")") or args.is_empty():
				failed=true
				return {}
			if word in ["sqrt","cbrt","sin","cos","tan","asin","acos","atan","sec","csc","cot","abs","ln","exp","factorial"] and args.size()!=1:
				failed=true
				return {}
			if word in ["root","atan2","choose"] and args.size()!=2:
				failed=true
				return {}
			left={"op":word,"args":args}
		elif word in FUNCTIONS and word not in ["root","atan2","choose","log"]:
			left={"op":word,"args":[expression(31,depth+1)]}
		else:left=symbol(word)
	else:
		failed=true
		return {}
	while not failed and not peek().is_empty():
		var next:=peek()
		if next=="!":
			if minimum>40:break
			take()
			left={"op":"factorial","args":[left]}
			continue
		var binding: int=5 if RELATIONS.has(next) else 10 if next in ["+","-","±"] else 20 if next in ["*","/"] else 30 if next=="^" else -1
		var implicit:=false
		# Only recognizable coefficient/variable or parenthesis products.
		# Do not silently turn multi-word prose into multiplication.
		if binding<0 and (next=="(" or next=="√" or next=="∛" or (identifier.search(next)!=null and (next.length()==1 or next in FUNCTIONS))):
			if left.get("op","") in ["num","pow","div","add","sub","neg"] or next=="(":
				binding=20
				implicit=true
		if binding<minimum:break
		var op: String="juxtapose" if implicit else str(RELATIONS.get(next,OPS.get(next,"")))
		if not implicit:take()
		var right:=expression(binding if next=="^" else binding+1,depth+1)
		left={"op":op,"args":[left,right]}
	return left

func read_cells(_closing: String,depth: int) -> Array:
	var cells: Array=[]
	while not failed and cells.size()<6:
		cells.append(expression(0,depth+1))
		if peek()!=",":break
		take()
	if cells.size()>=6 and peek()==",":failed=true
	return cells

static func _node_at(ast: Dictionary,path: Array) -> Dictionary:
	var node:=ast
	var index:=0
	while index<path.size():
		if node.get("op","") in ["matrix","determinant"]:
			var rows: Array=node.get("rows",[])
			if index+1>=path.size() or int(path[index])>=rows.size():return {}
			var row: Array=rows[int(path[index])]
			if int(path[index+1])>=row.size():return {}
			node=row[int(path[index+1])]
			index+=2
		else:
			var args: Array=node.get("args",[])
			if int(path[index])>=args.size():return {}
			node=args[int(path[index])]
			index+=1
	return node

## Immutable measured operations and token rectangles. Use the exact same
## two-dimensional layout for highlighting and drawing, including on guests.
static func compile_block(value: String,area: Rect2,preferred_font: int=42) -> Dictionary:
	if value.length()>1024:return {}
	var lines:=value.split("\n",false)
	if lines.is_empty() or lines.size()>12:return {}
	var expressions: Array[Dictionary]=[]
	var parsed_count:=0
	for line: String in lines:
		var ast:=parse(line)
		if ast.is_empty():ast={"op":"text","value":line}
		else:parsed_count+=1
		expressions.append(ast)
	if parsed_count==0:return {}
	var layout:=View.new()
	var result: Dictionary={}
	for fs: int in [preferred_font,38,34,30,28,26]:
		if fs>preferred_font:continue
		var y:=10.
		var operations: Array=[]
		var references: Dictionary={}
		var token_index:=0
		var fits:=true
		for ast: Dictionary in expressions:
			layout.set_expression(ast,fs)
			var bounds: Vector2=layout.custom_minimum_size-Vector2(24,24)
			if bounds.x+24.>area.size.x or y+bounds.y+10.>area.size.y or operations.size()+layout.operations.size()>256:
				fits=false
				break
			var shift:=Vector2(0.,y-12.)
			for source: Array in layout.operations:
				var operation:=source.duplicate()
				if operation[0]=="text":
					operation[2]+=shift
					var glyphs:=str(operation[1])
					var font_size:=int(operation[3])
					var baseline: Vector2=operation[2]
					for token: RegExMatch in measured_tokens.search_all(glyphs):
						var name:=token.get_string()
						var x:=layout.font.get_string_size(glyphs.left(token.get_start()),HORIZONTAL_ALIGNMENT_LEFT,-1.,font_size).x
						var width:=layout.font.get_string_size(name,HORIZONTAL_ALIGNMENT_LEFT,-1.,font_size).x
						var rect:=Rect2(baseline+Vector2(x,-layout.font.get_ascent(font_size)),Vector2(width,layout.font.get_height(font_size)))
						references[name]=rect
						references["token_"+str(token_index)]=rect
						token_index+=1
				else:
					operation[1]+=shift
					operation[2]+=shift
				operations.append(operation)
			for hit: Dictionary in layout.hits:
				var node:=_node_at(ast,hit.path)
				if node.has("source_name"):
					var rect: Rect2=hit.rect
					rect.position+=shift
					references[str(node.source_name)]=rect
			y+=bounds.y+10.
		if fits:
			result={"text":value,"rect":Rect2(area.position,Vector2(area.size.x,minf(area.size.y,y))),"font_size":fs,"line_height":float(fs)*1.35,"math_operations":operations,"math_refs":references}
			break
	layout.free()
	return result
