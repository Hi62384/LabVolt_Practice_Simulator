extends RefCounted
## Formats assistant text using literal rich-text runs and the paper typesetter.
const MathLayout = preload("res://scripts/ui/paper_workspace/equations/layout.gd")
const SYMBOLS := {
	"cdot":"*", "times":"*", "div":"/", "pm":"±", "neq":"≠",
	"le":"≤", "leq":"≤", "ge":"≥", "geq":"≥", "approx":"≈",
	"infty":"∞", "to":"→", "rightarrow":"→",
	"left":"", "right":"", "displaystyle":"", "quad":" ", "qquad":" ",
}
const SCRIPT_DIGITS := ["₀₁₂₃₄₅₆₇₈₉", "⁰¹²³⁴⁵⁶⁷⁸⁹"]

class DisplayEquation extends Control:
	var plan: Dictionary
	var font: Font

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = plan.size
		tooltip_text = plan.source

	func _draw() -> void:
		MathLayout.draw(self,plan,Vector2.ZERO,font,Color("eef6fa"))

var source := ""
var index := 0

static func equation_source(latex: String) -> String:
	var reader := new()
	reader.source = latex.strip_edges()
	return reader._expression("",0).strip_edges()

func _expression(stop: String,depth: int) -> String:
	var result := ""
	while index < source.length() and (stop.is_empty() or source[index] != stop):
		result += _token(depth)
	if not stop.is_empty() and index < source.length():
		index += 1
	return result

func _argument(depth: int) -> String:
	while index < source.length() and source[index] in " \t":
		index += 1
	return _token(depth)

func _token(depth: int) -> String:
	if index >= source.length():
		return ""
	var glyph := source[index]
	index += 1
	if depth > 16:
		return glyph
	if glyph == "{":
		return _expression("}",depth+1)
	if glyph == "^" or glyph == "_":
		return glyph + "(" + _argument(depth+1) + ")"
	if glyph == "&" or glyph == "}":
		return ""
	if glyph != "\\" or index >= source.length():
		return glyph
	var start := index
	while index < source.length() and source[index].to_lower() in "abcdefghijklmnopqrstuvwxyz":
		index += 1
	if start == index:
		var escaped := source[index]
		index += 1
		return " " if escaped in ",:;! " else escaped
	var command := source.substr(start,index-start)
	match command:
		"frac","dfrac","tfrac":
			var numerator := _argument(depth+1)
			var denominator := _argument(depth+1)
			return "(%s)/(%s)" % [numerator,denominator]
		"sqrt":
			if index < source.length() and source[index] == "[":
				index += 1
				var root := _expression("]",depth+1)
				return "(%s)ⁿ√(%s)" % [_argument(depth+1),root]
			return "sqrt(%s)" % _argument(depth+1)
		"text","mathrm","mathbf","mathit","boxed","operatorname":
			return _argument(depth+1)
		"begin","end":
			_argument(depth+1)
			return ""
	return SYMBOLS.get(command,command)

static func _inline(latex: String) -> String:
	var value := equation_source(latex).replace(")/(",")⁄(").replace("*","×")
	var script := RegEx.new()
	script.compile(r"([_^])\(([0-9]+)\)")
	for match in script.search_all(value):
		var converted := ""
		var alphabet: String = SCRIPT_DIGITS[int(match.get_string(1) == "^")]
		for digit in match.get_string(2):
			converted += alphabet[int(digit)]
		value = value.replace(match.get_string(),converted)
	return value

static func _text(parent: VBoxContainer,value: String) -> void:
	if value.is_empty():
		return
	var rich := RichTextLabel.new()
	rich.fit_content = true
	rich.scroll_active = false
	rich.selection_enabled = true
	rich.add_theme_font_size_override("normal_font_size",15)
	rich.add_theme_color_override("default_color",Color("edf6fa"))
	parent.add_child(rich)
	var spans := RegEx.new()
	spans.compile(r"\\\((.*?)\\\)|\$([^\s\$\n][^\$\n]*?)\$|\*\*(.+?)\*\*")
	var lines := value.split("\n")
	for i in lines.size():
		var line := lines[i]
		var heading := line.begins_with("#") and line.find(" ") in [1,2,3,4,5,6]
		if heading:
			rich.push_bold()
			rich.push_font_size(17)
			line = line.substr(line.find(" ")+1)
		elif line.begins_with("- ") or line.begins_with("* "):
			line = "• " + line.substr(2)
		var cursor := 0
		for span in spans.search_all(line):
			rich.add_text(line.substr(cursor,span.get_start()-cursor))
			if not span.get_string(3).is_empty():
				rich.push_bold()
				rich.add_text(span.get_string(3))
				rich.pop()
			else:
				var math := span.get_string(1) if not span.get_string(1).is_empty() else span.get_string(2)
				rich.add_text(_inline(math))
			cursor = span.get_end()
		rich.add_text(line.substr(cursor))
		if heading:
			rich.pop()
			rich.pop()
		if i < lines.size()-1:
			rich.newline()

static func _equation_row(parent: VBoxContainer,latex: String) -> void:
	var expression := equation_source(latex)
	if expression.is_empty():
		return
	var font := ThemeDB.fallback_font
	var plan := MathLayout.build(expression,font,17)
	if not plan.ok:
		_text(parent,_inline(latex))
		return
	var scroll := ScrollContainer.new()
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	parent.add_child(scroll)
	var equation := DisplayEquation.new()
	equation.plan = plan
	equation.font = font
	scroll.add_child(equation)

static func append(parent: VBoxContainer,value: String) -> void:
	var blocks := RegEx.new()
	blocks.compile(r"(?s)\\\[(.*?)\\\]|\$\$(.*?)\$\$|\\begin\{(?:aligned|align\*?|equation\*?)\}(.*?)\\end\{(?:aligned|align\*?|equation\*?)\}")
	var cursor := 0
	for block in blocks.search_all(value):
		_text(parent,value.substr(cursor,block.get_start()-cursor).strip_edges())
		var latex := block.get_string(1) + block.get_string(2) + block.get_string(3)
		for row in latex.split("\\\\",false):
			_equation_row(parent,row)
		cursor = block.get_end()
	_text(parent,value.substr(cursor).strip_edges())
