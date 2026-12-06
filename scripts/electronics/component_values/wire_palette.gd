extends RefCounted
const NAMES := ["Red","Black","Blue","Green","Yellow","Orange","White","Purple","Gray","Brown"]
const COLORS := ["ed5555","30343a","4289ec","46b86b","edcb49","ed9644","f4f5f2","ad78da","929ba3","986c4a"]

static func add(parent: Control, current: Color, changed: Callable) -> OptionButton:
	var picker:=OptionButton.new()
	picker.name="WireColor"
	picker.accessibility_name="Wire color"
	picker.custom_minimum_size.y=34
	var index:=COLORS.find(current.to_html(false))
	for i in COLORS.size():
		picker.add_item(NAMES[i])
		picker.set_item_metadata(i,COLORS[i])
	if index<0:
		index=picker.item_count
		picker.add_item("Existing color")
		picker.set_item_metadata(index,current.to_html(false))
	picker.select(index)
	parent.add_child(picker)
	picker.item_selected.connect(func(selected: int):
		changed.call(Color(str(picker.get_item_metadata(selected)))))
	return picker
