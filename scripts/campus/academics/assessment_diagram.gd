extends RefCounted
## Reuses the existing circuit, graph and geometry renderers on assessment
## papers. A descriptor must have a supported view before it can be assessed.
const Graph=preload("res://scripts/math_ui/graph_canvas.gd")
const Diagram=preload("res://scripts/math_ui/diagram_view.gd")
const Table=preload("res://scripts/math_ui/table_editor.gd")
const Circuit=preload("res://scripts/worksheet_diagram.gd")
const Model=preload("res://scripts/math_ui/plot_model.gd")

static func supports(data: Dictionary) -> bool:
	match str(data.get("kind","")):
		"netlist":
			var parts: Variant=data.get("parts")
			if not parts is Array or parts.is_empty() or parts.size()>24:return false
			for part in parts:
				if not part is Dictionary:return false
				for key in ["id","kind","a","b","value"]:
					if not part.has(key):return false
			return true
		"legacy_ac":return int(data.get("topic",-1)) in range(11)
		"graph","complex_plane","unit_circle":
			return Model.valid_bounds(data.get("domain",[-10,10])) and Model.valid_bounds(data.get("range",[-5,5])) and (data.has("function") or not data.get("curves",[]).is_empty() or not data.get("points",[]).is_empty() or data.kind=="unit_circle")
		"triangle":return Model.triangle_valid(data.get("vertices",[]))
		"probability":return data.get("outcomes",[]) is Array and not data.get("outcomes",[]).is_empty()
		"circuit":return data.get("components",[]) is Array and not data.get("components",[]).is_empty()
		"statistics","table":return data.get("rows",[]) is Array and not data.get("rows",[]).is_empty()
	return false

static func mount(parent: Node,data: Dictionary,course: String="") -> Control:
	if not supports(data):return null
	var view: Control
	match str(data.kind):
		"netlist","legacy_ac":
			view=Circuit.new();view.course_id=course;view.descriptor=data.duplicate(true);parent.add_child(view)
		"graph","complex_plane","unit_circle":
			view=Graph.new();parent.add_child(view);view.configure(data,false)
		"statistics","table":
			view=Table.new();parent.add_child(view);view.configure(data,false)
		_:
			view=Diagram.new();parent.add_child(view);view.configure(data,false)
	return view
