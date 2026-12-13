extends RefCounted
## Bounded numeric expressions. No objects, resources, strings, recursion, or
## game instance are exposed. Complexity is bounded independently of spelling.
const FUNCTIONS := ["absf","acos","asin","atan","atan2","ceilf","clampf","cos","exp","floorf","fmod","lerpf","log","maxf","minf","pow","roundf","signf","sin","sqrt","tan"]
const LIMIT := 1e6
const MAX_SOURCE_LENGTH := 1024
const MAX_TOKENS := 256
const MAX_OPERATIONS := 128
const MAX_DEPTH := 16
static var token := RegEx.create_from_string("(?:[0-9]+(?:\\.[0-9]*)?|\\.[0-9]+)(?:[eE][+-]?[0-9]+)?|[A-Za-z_][A-Za-z_0-9]*|[+*/%(),-]|<=|>=|==|!=|<|>|\\s+")

static func _failure(code: String,message: String,position: int=-1) -> Dictionary:
	return {"ok":false,"code":code,"message":message,"position":position,"program":null}

## Used by authoring, repairs and diagnostics; compile keeps its legacy API.
static func diagnose(source: Variant,names: PackedStringArray) -> Dictionary:
	if not source is String or source.strip_edges().is_empty():return _failure("invalid_syntax","A formula must be a nonempty numeric expression.")
	if source.length()>MAX_SOURCE_LENGTH:return _failure("expression_length","Formula exceeds %d characters; use named derived calculations."%MAX_SOURCE_LENGTH)
	var cursor:=0
	var depth:=0
	var count:=0
	var operations:=0
	for item in token.search_all(source):
		if item.get_start()!=cursor:return _failure("invalid_syntax","Unsupported token; only numeric arithmetic and approved functions are allowed.",cursor)
		var word:=item.get_string()
		cursor=item.get_end()
		if word.strip_edges().is_empty():continue
		count+=1
		if count>MAX_TOKENS:return _failure("expression_complexity","Formula exceeds %d tokens; use named derived calculations."%MAX_TOKENS,cursor)
		if word=="(":depth+=1
		elif word==")":depth-=1
		if depth<0:return _failure("invalid_syntax","Closing parenthesis has no matching opening parenthesis.",item.get_start())
		if depth>MAX_DEPTH:return _failure("expression_complexity","Formula exceeds nesting depth %d."%MAX_DEPTH,cursor)
		if word.is_valid_identifier():
			var is_call: bool=source.substr(cursor).strip_edges().begins_with("(")
			if is_call and word not in FUNCTIONS:return _failure("unsupported_function","Unsupported function '%s'. Accepted functions: %s."%[word,", ".join(FUNCTIONS)],item.get_start())
			if word not in names and word not in FUNCTIONS:return _failure("unknown_variable","Unknown variable '%s'; declare a parameter or derived calculation."%word,item.get_start())
			if word in FUNCTIONS and not is_call:return _failure("invalid_syntax","Function '%s' must be followed by arguments in parentheses."%word,item.get_start())
			if is_call:operations+=4
		elif word in ["+","-","*","/","%","<",">","<=",">=","==","!="]:operations+=1
		if operations>MAX_OPERATIONS:return _failure("expression_complexity","Formula exceeds %d weighted operations; use shared derived calculations."%MAX_OPERATIONS,cursor)
	if cursor!=source.length() or depth!=0:return _failure("invalid_syntax","Incomplete expression or unbalanced parentheses.",cursor)
	var result:=Expression.new()
	if result.parse(source,names)!=OK:return _failure("invalid_syntax",result.get_error_text())
	result.set_meta("numeric_divisors",_divisors(source,names))
	result.set_meta("numeric_cost",operations)
	return {"ok":true,"program":result,"tokens":count,"operations":operations}

## Only inspect divisors after a failed/non-finite evaluation. These bounded
## subexpressions are parsed from the already accepted allowlisted grammar.
static func _divisors(source: String,names: PackedStringArray) -> Array:
	var words: Array=token.search_all(source).filter(func(match_value):return not match_value.get_string().strip_edges().is_empty())
	var programs: Array=[]
	for i in words.size():
		if words[i].get_string() not in ["/","%"] or i+1>=words.size():continue
		var first:=i+1
		var last:=first
		while last<words.size() and words[last].get_string() in ["+","-"]:last+=1
		if last>=words.size():continue
		if words[last].get_string().is_valid_identifier() and last+1<words.size() and words[last+1].get_string()=="(":last+=1
		if words[last].get_string()=="(":
			var depth:=1
			while depth>0 and last+1<words.size():
				last+=1
				if words[last].get_string()=="(":depth+=1
				elif words[last].get_string()==")":depth-=1
		var expression:=Expression.new()
		if expression.parse(source.substr(words[first].get_start(),words[last].get_end()-words[first].get_start()),names)==OK:programs.append(expression)
	return programs

static func _zero_divisor(program: Expression,inputs: Array) -> bool:
	for divisor: Expression in program.get_meta("numeric_divisors",[]):
		var denominator: Variant=divisor.execute(inputs,null,false,true)
		if not divisor.has_execute_failed() and (denominator is float or denominator is int) and float(denominator)==0.:return true
	return false

static func compile(source: Variant,names: PackedStringArray) -> Expression:
	return diagnose(source,names).get("program")

static func references(source: String) -> PackedStringArray:
	var result:=PackedStringArray()
	for item in token.search_all(source):
		var word:=item.get_string()
		if word.is_valid_identifier() and word not in FUNCTIONS and word not in result:result.append(word)
	return result

## Failed physics must remain observable. Callers may draw a safe fallback,
## but must retain this result and cannot use the fallback as verified evidence.
static func evaluate(program: Expression,inputs: Array) -> Dictionary:
	if program==null:return _failure("invalid_syntax","Expression was not compiled.")
	var output: Variant=program.execute(inputs,null,false,true)
	if program.has_execute_failed():
		var message:=program.get_error_text()
		return _failure("division_by_zero" if "zero" in message.to_lower() or _zero_divisor(program,inputs) else "evaluation_error",message)
	if output is bool:output=1. if output else 0.
	if not (output is int or output is float) or not is_finite(float(output)):
		if _zero_divisor(program,inputs):return _failure("division_by_zero","A denominator evaluated to zero.")
		return _failure("non_finite_result","Expression produced a non-finite number.")
	if absf(float(output))>LIMIT:return _failure("out_of_range","Expression result exceeds the supported magnitude of %.0f."%LIMIT)
	return {"ok":true,"value":float(output)}

static func value(program: Expression,inputs: Array,fallback: float) -> float:
	# Allocation-free success path for graphs and native spatial sampling.
	# Detailed diagnostics are requested by validation/the playback owner.
	if program==null:return fallback
	var output: Variant=program.execute(inputs,null,false,true)
	if program.has_execute_failed():return fallback
	if output is bool:return 1. if output else 0.
	if not (output is int or output is float) or not is_finite(float(output)) or absf(float(output))>LIMIT:return fallback
	return float(output)
