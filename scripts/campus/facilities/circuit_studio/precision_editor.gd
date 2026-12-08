extends VBoxContainer
const P=preload("res://scripts/campus/facilities/circuit_studio/precision_model.gd")
const M=preload("res://scripts/campus/facilities/circuit_studio/precision_materials.gd")
const View=preload("res://scripts/campus/facilities/circuit_studio/precision_viewport.gd")
signal changed(value: Dictionary)
signal save_requested
var blueprint: Dictionary={}
var selection: Array=[]
var raw_selection: Array=[]
var assembly_library: Dictionary={}
var tree_items: Dictionary={}
var tree_signature: Array=[]
var invalid_fields: Dictionary={}
var mass_label: Label
var attachment_label: Label
var undo: Array[Dictionary]=[]
var redo: Array[Dictionary]=[]
var view: View
var tree: Tree
var inspector: VBoxContainer
var status: Label
var title_field: LineEdit
var library: VBoxContainer
var active_buttons: Dictionary={}
var tree_sync:=false
var field_sync:=false
var field_edit_key:=""
var field_edit_time:=0
var locked:=false
var open_categories: Dictionary={}
var search_text:=""

func _ready() -> void:
	size_flags_vertical=Control.SIZE_EXPAND_FILL
	var top:=HBoxContainer.new()
	add_child(top)
	title_field=LineEdit.new()
	title_field.text=str(blueprint.name)
	title_field.max_length=40
	title_field.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	top.add_child(title_field)
	title_field.text_changed.connect(_rename)
	_button(top,"Save blueprint",_request_save).theme_type_variation="PrimaryButton"
	var split:=HSplitContainer.new()
	split.size_flags_vertical=Control.SIZE_EXPAND_FILL
	add_child(split)
	var palette:=VBoxContainer.new()
	palette.custom_minimum_size.x=165
	split.add_child(palette)
	_label(palette,"STRUCTURAL MATERIALS")
	var search:=LineEdit.new()
	search.placeholder_text="Search materials"
	palette.add_child(search)
	var scroll:=ScrollContainer.new()
	scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	palette.add_child(scroll)
	library=VBoxContainer.new()
	library.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	scroll.add_child(library)
	search.text_changed.connect(func(value):search_text=value;_fill_library())
	var right_split:=HSplitContainer.new()
	right_split.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	split.add_child(right_split)
	var central:=VBoxContainer.new()
	central.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	central.custom_minimum_size.x=185
	right_split.add_child(central)
	var toolbar:=HFlowContainer.new()
	central.add_child(toolbar)
	var tools:=ButtonGroup.new()
	for tool in ["select","place"]:
		var b:=_button(toolbar,"↖ Select" if tool=="select" else "＋ Place",_tool.bind(tool))
		b.toggle_mode=true
		b.button_group=tools
		b.button_pressed=tool=="select"
		active_buttons[tool]=b
	_button(toolbar,"↶ Undo",_history.bind(false)).tooltip_text="Ctrl+Z"
	_button(toolbar,"↷ Redo",_history.bind(true)).tooltip_text="Ctrl+Y"
	_button(toolbar,"Duplicate",_duplicate)
	_button(toolbar,"Delete",_delete)
	_button(toolbar,"Join",_group.bind("rigid"))
	_button(toolbar,"Group",_group.bind("organization"))
	_button(toolbar,"Separate",_separate)
	_button(toolbar,"Fit",func():view.fit_view(not selection.is_empty()))
	var magnet:=_button(toolbar,"🧲 Snap",func():pass)
	magnet.toggle_mode=true
	magnet.button_pressed=true
	magnet.tooltip_text="Magnet: snap to grid in empty space. Surface contact always takes priority."
	magnet.toggled.connect(func(on):view.snap_enabled=on;view.update_grid();_status())
	var increments:=OptionButton.new()
	for mm in [.1,.5,1,5,10,20,50,100,250,300,500,1000]:
		increments.add_item("%.3f mm"%mm)
		increments.set_item_metadata(increments.item_count-1,float(mm)/1000.0)
	increments.add_item("Custom…")
	increments.set_item_metadata(increments.item_count-1,-1.0)
	increments.select(4)
	toolbar.add_child(increments)
	var custom:=SpinBox.new()
	custom.min_value=.1;custom.max_value=10000.0;custom.step=.1;custom.value=10.0;custom.suffix=" mm"
	custom.hide();toolbar.add_child(custom)
	custom.value_changed.connect(func(value):view.snap_step=value/1000.0;view.update_grid();_status())
	increments.item_selected.connect(func(index):
		var step: float=float(increments.get_item_metadata(index))
		custom.visible=step<0.0
		view.snap_step=custom.value/1000.0 if step<0.0 else step
		view.update_grid();_status())
	var angular:=OptionButton.new()
	for value in [0,1,5,15,30,45,90]:
		angular.add_item("Free angle" if value==0 else "%d°"%value)
		angular.set_item_metadata(angular.item_count-1,value)
	toolbar.add_child(angular)
	angular.item_selected.connect(func(index):view.angle_step=float(angular.get_item_metadata(index)))
	var axes:=_button(toolbar,"Local axes",func():pass)
	axes.toggle_mode=true
	axes.button_pressed=true
	axes.toggled.connect(func(on):view.local_axes=on;axes.text="Local axes" if on else "World axes";view.queue_redraw();view.overlay.queue_redraw())
	var projection:=_button(toolbar,"Perspective",func():pass)
	projection.toggle_mode=true
	projection.toggled.connect(func(on):view.orthographic=on;projection.text="Orthographic" if on else "Perspective";view._camera_update())
	view=View.new()
	view.blueprint=blueprint.duplicate(true)
	view.size_flags_vertical=Control.SIZE_EXPAND_FILL
	view.custom_minimum_size=Vector2(150,120)
	central.add_child(view)
	view.selection_changed.connect(_selection)
	view.committed.connect(_commit)
	view.feedback.connect(func(message):status.text=message)
	var hint:=_label(central,"Drag to move · Rings rotate · Face handles resize · Shift for symmetric scale / multi-select")
	hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	hint.theme_type_variation="MutedLabel"
	var side:=VBoxContainer.new()
	side.custom_minimum_size.x=200
	right_split.add_child(side)
	_label(side,"ASSEMBLY")
	if not assembly_library.is_empty():
		var insert:=OptionButton.new()
		insert.fit_to_longest_item=false
		insert.add_item("Insert saved assembly…")
		for id in assembly_library:
			if assembly_library[id].get("version",1)!=P.VERSION:continue
			insert.add_item(str(assembly_library[id].name)+" · "+str(id).right(6))
			insert.set_item_metadata(insert.item_count-1,id)
		insert.item_selected.connect(func(index):
			if index>0:_insert(str(insert.get_item_metadata(index)));insert.select(0))
		side.add_child(insert)
	tree=Tree.new()
	tree.hide_root=true
	tree.select_mode=Tree.SELECT_MULTI
	tree.custom_minimum_size.y=95
	tree.size_flags_vertical=Control.SIZE_EXPAND_FILL
	tree.multi_selected.connect(_tree_selected)
	side.add_child(tree)
	_label(side,"INSPECTOR")
	var props:=ScrollContainer.new()
	props.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	props.size_flags_vertical=Control.SIZE_EXPAND_FILL
	side.add_child(props)
	inspector=VBoxContainer.new()
	inspector.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	props.add_child(inspector)
	status=_label(self,"")
	status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	_fill_library()
	_refresh_tree()
	_refresh_inspector()
	_status()

func _button(parent: Node,title: String,action: Callable) -> Button:
	var button:=Button.new()
	button.text=title
	parent.add_child(button)
	button.pressed.connect(action)
	return button

func _label(parent: Node,title: String) -> Label:
	var label:=Label.new()
	label.text=title
	parent.add_child(label)
	return label

func _clear(parent: Node) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()

func _fill_library() -> void:
	_clear(library)
	var grouped: Dictionary={}
	var needle:=search_text.strip_edges().to_lower()
	for id in M.DATA:
		var info:=M.info(id)
		if not needle.is_empty() and not (str(info.name)+" "+str(info.category)).to_lower().contains(needle):continue
		if not grouped.has(info.category):grouped[info.category]=[]
		grouped[info.category].append(id)
	for category in grouped:
		var heading:=Button.new()
		heading.toggle_mode=true
		heading.button_pressed=bool(open_categories.get(category,category=="Wood")) or not needle.is_empty()
		heading.text=str(category)+"  ·  "+str(grouped[category].size())
		heading.alignment=HORIZONTAL_ALIGNMENT_LEFT
		library.add_child(heading)
		var cards:=VBoxContainer.new()
		library.add_child(cards)
		cards.visible=heading.button_pressed
		heading.toggled.connect(func(on):open_categories[category]=on;cards.visible=on)
		for id in grouped[category]:
			var info:=M.info(id)
			var button:=_button(cards,str(info.name),_choose.bind(str(id)))
			button.alignment=HORIZONTAL_ALIGNMENT_LEFT
			var image:=Image.create(22,22,false,Image.FORMAT_RGBA8)
			image.fill(Color(str(info.color)))
			button.icon=ImageTexture.create_from_image(image)
			button.tooltip_text="%s · %.0f kg/m³"%[info.name,info.density]

func _choose(id: String) -> void:
	if locked:return
	view.material_id=id
	_tool("place")

func _tool(kind: String) -> void:
	if locked:return
	view.cancel_action()
	view.tool=kind
	active_buttons[kind].button_pressed=true
	_status()

func _selection(ids: Array) -> void:
	var known: Array=blueprint.parts.map(func(part):return part.id)
	known.append_array(P.group_map(blueprint).keys())
	raw_selection=ids.filter(func(id):return id in known)
	selection=P.expand_rigid(blueprint,raw_selection)
	field_edit_key=""
	invalid_fields.clear()
	view.set_selection(selection)
	_refresh_tree()
	_refresh_inspector()
	_status()

func _tree_selected(item: TreeItem,_column: int,selected: bool) -> void:
	if tree_sync or locked:return
	var id: String=str(item.get_metadata(0))
	if id.is_empty():return
	if selected and id not in raw_selection:raw_selection.append(id)
	elif not selected:raw_selection.erase(id)
	selection=P.expand_rigid(blueprint,raw_selection)
	field_edit_key=""
	invalid_fields.clear()
	view.set_selection(selection)
	_refresh_inspector()
	_status()

func _refresh_tree() -> void:
	tree_sync=true
	var ids: Array=blueprint.parts.map(func(part):return part.id)
	var signature: Array=[ids,blueprint.get("groups",[]).duplicate(true)]
	if signature!=tree_signature or tree.get_root()==null:
		var collapsed: Dictionary={}
		for id in tree_items:
			collapsed[id]=tree_items[id].collapsed
		tree.clear()
		tree_items.clear()
		tree_signature=signature
		var root:=tree.create_item()
		var owner:=P.parents(blueprint)
		var groups:=P.group_map(blueprint)
		for group in blueprint.get("groups",[]):
			if not owner.has(group.id):_add_group(group.id,root,groups,collapsed)
		for part in blueprint.parts:
			if not owner.has(part.id):_add_leaf(part.id,root)
	var unanchored:=P.unanchored(blueprint)
	for part in blueprint.parts:
		var item: TreeItem=tree_items[part.id]
		item.set_text(0,("⚠ " if part.id in unanchored else "")+str(part.name))
		item.set_tooltip_text(0,"Disconnected from base assembly" if part.id in unanchored else "Attached")
		if part.id in raw_selection:item.select(0)
		else:item.deselect(0)
	for group in blueprint.get("groups",[]):
		var item: TreeItem=tree_items[group.id]
		if group.id in raw_selection:item.select(0)
		else:item.deselect(0)
	tree_sync=false

func _add_leaf(id: String,parent: TreeItem) -> void:
	var item:=tree.create_item(parent)
	item.set_metadata(0,id)
	tree_items[id]=item

func _add_group(id: String,parent: TreeItem,groups: Dictionary,collapsed: Dictionary) -> void:
	var group: Dictionary=groups[id]
	var item:=tree.create_item(parent)
	item.set_text(0,("▣ " if group.kind=="rigid" else "▸ ")+str(group.name))
	item.set_metadata(0,id)
	item.collapsed=bool(collapsed.get(id,false))
	tree_items[id]=item
	for member in group.members:
		if groups.has(member):_add_group(member,item,groups,collapsed)
		else:_add_leaf(member,item)

func _refresh_inspector() -> void:
	mass_label=null
	attachment_label=null
	_clear(inspector)
	var group_lookup:=P.group_map(blueprint)
	if raw_selection.size()==1 and group_lookup.has(raw_selection[0]):
		var group: Dictionary=group_lookup[raw_selection[0]]
		var group_name:=LineEdit.new()
		group_name.text=group.name;group_name.max_length=80;inspector.add_child(group_name)
		group_name.text_changed.connect(func(value):
			var candidate:=blueprint.duplicate(true)
			for member in candidate.get("groups",[]):
				if member.id==group.id:member.name=value
			_apply(candidate,"group_name",false))
	if selection.is_empty():
		_label(inspector,"Select a block to edit it.")
		return
	if selection.size()!=1:
		_label(inspector,"%d blocks selected"%selection.size())
		_label(inspector,"Drag or rotate together.")
		_material_selector()
		return
	var part: Dictionary=_selected_part()
	if part.is_empty():return
	var name_edit:=LineEdit.new()
	name_edit.text=part.name
	name_edit.max_length=80
	inspector.add_child(name_edit)
	name_edit.text_changed.connect(func(value):_change_property("name",value))
	var unanchored:=P.unanchored(blueprint)
	attachment_label=_label(inspector,"⚠ Unanchored" if part.id in unanchored else "Connected")
	var mass:=M.mass(part.material,P.dimensions(part))
	mass_label=_label(inspector,"Mass: %.4f kg"%mass)
	var table:=GridContainer.new()
	table.columns=4
	inspector.add_child(table)
	_label(table,"")
	for axis in ["X","Y","Z"]:_label(table,axis)
	for field in ["position","rotation","dimensions"]:
		_label(table,{"position":"Pos mm","rotation":"Rot °","dimensions":"Size mm"}[field])
		for axis in 3:
			var number:=LineEdit.new()
			number.name=field.capitalize()+str(axis)
			number.custom_minimum_size.x=43
			number.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			number.expand_to_text_length=false
			number.text=String.num(float(part[field][axis])*(1.0 if field=="rotation" else 1000.0),4)
			number.tooltip_text="Degrees" if field=="rotation" else "Millimetres"
			number.add_theme_constant_override("minimum_character_width",3)
			table.add_child(number)
			number.text_changed.connect(func(raw):_numeric_text(field,axis,raw))
	_material_selector()

func _material_selector() -> void:
	_label(inspector,"Material")
	var options:=OptionButton.new()
	options.fit_to_longest_item=false
	for id in M.DATA:
		options.add_item(str(M.info(id).name))
		options.set_item_metadata(options.item_count-1,id)
		if selection.size()==1 and _selected_part().material==id:options.select(options.item_count-1)
	inspector.add_child(options)
	options.item_selected.connect(func(index):_change_property("material",options.get_item_metadata(index)))

func _selected_part() -> Dictionary:
	for part in blueprint.parts:
		if part.id in selection:return part
	return {}

func _numeric_text(field: String,axis: int,raw: String) -> void:
	if locked or field_sync:return
	if not raw.is_valid_float() or not is_finite(float(raw)):
		invalid_fields[field+str(axis)]=true
		status.text="Enter a finite number before saving."
		return
	_number(field,axis,float(raw))

func _number(field: String,axis: int,raw: float) -> void:
	if locked or field_sync or selection.size()!=1:return
	if not is_finite(raw):
		invalid_fields[field+str(axis)]=true
		_status()
		return
	var candidate:=blueprint.duplicate(true)
	for part in candidate.parts:
		if part.id!=selection[0]:continue
		part[field][axis]=raw if field=="rotation" else raw/1000.0
	_apply(candidate,field+str(axis),false)

func _change_property(field: String,value: Variant) -> void:
	if locked or field_sync:return
	var candidate:=blueprint.duplicate(true)
	for part in candidate.parts:
		if part.id in selection:part[field]=value
	_apply(candidate,field,field=="material")

func _rename(value: String) -> void:
	if locked or field_sync:return
	if value.strip_edges().is_empty():
		invalid_fields["title"]=true
		status.text="Blueprint name cannot be blank."
		return
	var candidate:=blueprint.duplicate(true)
	candidate.name=value.strip_edges()
	_apply(candidate,"title",false,true)

func _commit(candidate: Dictionary) -> void:
	_apply(candidate,"",true)

func _apply(candidate: Dictionary,key: String,rebuild: bool,allow_empty_title:=false) -> void:
	if locked:return
	if candidate==blueprint:
		invalid_fields.erase(key)
		_status()
		return
	var error:=P.geometry_error(candidate.parts)
	if not error.is_empty():
		if not key.is_empty():invalid_fields[key]=true
		status.text=error
		view.set_blueprint(blueprint)
		return
	if not allow_empty_title:
		for part in candidate.parts:
			if str(part.name).strip_edges().is_empty():
				if not key.is_empty():invalid_fields[key]=true
				status.text="Component name cannot be blank"
				return
	candidate=P.with_contacts(candidate)
	var group_error:=P.group_error(candidate)
	if not group_error.is_empty():
		if not key.is_empty():invalid_fields[key]=true
		status.text=group_error
		view.set_blueprint(blueprint)
		return
	invalid_fields.erase(key)
	var now:=Time.get_ticks_msec()
	if key.is_empty() or field_edit_key!=key or now-field_edit_time>750:
		undo.append(blueprint.duplicate(true))
		if undo.size()>40:undo.pop_front()
	field_edit_key=key
	field_edit_time=now
	redo.clear()
	_install_blueprint(candidate,rebuild)

func _install_blueprint(candidate: Dictionary,rebuild: bool) -> void:
	blueprint=candidate.duplicate(true)
	var ids: Array=blueprint.parts.map(func(part):return part.id)
	ids.append_array(P.group_map(blueprint).keys())
	raw_selection=raw_selection.filter(func(id):return id in ids)
	selection=P.expand_rigid(blueprint,raw_selection)
	view.set_blueprint(blueprint)
	view.set_selection(selection)
	_refresh_tree()
	if rebuild:
		invalid_fields.clear()
		field_sync=true
		title_field.text=str(blueprint.name)
		_refresh_inspector()
		field_sync=false
	_status()
	changed.emit(blueprint.duplicate(true))

func _history(is_redo: bool) -> void:
	if locked:return
	view.cancel_action()
	var source:=redo if is_redo else undo
	var target:=undo if is_redo else redo
	if source.is_empty():return
	target.append(blueprint.duplicate(true))
	field_edit_key=""
	_install_blueprint(source.pop_back(),true)

func _delete() -> void:
	if locked or selection.is_empty():return
	_commit(P.remove_parts(blueprint,selection))

func _duplicate() -> void:
	if locked or selection.is_empty():return
	var candidate:=blueprint.duplicate(true)
	var originals: Array=candidate.parts.filter(func(part):return part.id in selection)
	var bounds:=P.world_bounds(originals[0])
	for part in originals:bounds=bounds.merge(P.world_bounds(part))
	var copies:=P.copied(blueprint,selection,Vector3(bounds.size.x,0,0))
	candidate.parts.append_array(copies.parts)
	if not candidate.has("groups"):candidate.groups=[]
	candidate.groups.append_array(copies.groups)
	_commit(candidate)

func _status() -> void:
	if not is_instance_valid(status):return
	var unanchored:=P.unanchored(blueprint).size()
	status.text="%s · %d selected · %d blocks · %d disconnected · %s"%[view.tool.capitalize(),selection.size(),blueprint.parts.size(),unanchored,"%.3f mm snap"%(view.snap_step*1000.0) if view.snap_enabled else "Free placement"]
	if unanchored>0:status.text+=" · Connect before fabrication"
	if selection.size()==1:
		var part:=_selected_part()
		if not part.is_empty():
			if is_instance_valid(mass_label):mass_label.text="Mass: %.4f kg"%M.mass(part.material,P.dimensions(part))
			if is_instance_valid(attachment_label):attachment_label.text="⚠ Unanchored" if part.id in P.unanchored(blueprint) else "Connected"
	if not invalid_fields.is_empty():status.text+=" · Correct the invalid inspector entry"

func set_locked(on: bool) -> void:
	locked=on
	if is_instance_valid(view):
		view.cancel_action()
		view.locked=on
	if is_instance_valid(title_field):title_field.editable=not on

func handle_key(event: InputEventKey) -> bool:
	if locked:return true
	if event.keycode==KEY_ESCAPE:
		if view.cancel_action():return true
		if view.tool!="select":_tool("select");return true
		return false
	if get_viewport().gui_get_focus_owner() is LineEdit:return false
	if event.keycode==KEY_DELETE:_delete();return true
	if event.ctrl_pressed and event.keycode==KEY_Z:_history(event.shift_pressed);return true
	if event.ctrl_pressed and event.keycode==KEY_Y:_history(true);return true
	return false


func _request_save() -> void:
	if locked:return
	if title_field.text.strip_edges().is_empty():
		status.text="Blueprint name cannot be blank."
		return
	if not invalid_fields.is_empty():
		status.text="Correct the invalid inspector entry or select another component to discard it."
		return
	save_requested.emit()

func _group(kind: String) -> void:
	if locked:return
	var candidate:=P.grouped(blueprint,selection,kind,"Joined structure" if kind=="rigid" else "Assembly")
	if candidate.is_empty():
		status.text="Select at least two ungrouped members; a rigid join needs connected faces."
		return
	var group: Dictionary=candidate.groups.back()
	_commit(candidate)
	if not P.group_map(blueprint).has(group.id):return
	raw_selection=[group.id]
	selection=P.expand_rigid(blueprint,raw_selection)
	view.set_selection(selection)
	_refresh_tree();_refresh_inspector();_status()

func _separate() -> void:
	if locked:return
	var candidate:=P.separated(blueprint,raw_selection)
	_commit(candidate)

func _insert(id: String) -> void:
	if locked or not assembly_library.has(id):return
	var source: Dictionary=assembly_library[id]
	if P.validate(source)!="":return
	var source_ids: Array=source.parts.map(func(part):return part.id)
	var low:=P.world_bounds(source.parts[0]).position.x
	for part in source.parts:low=minf(low,P.world_bounds(part).position.x)
	var high:=0.0
	for part in blueprint.parts:high=maxf(high,P.world_bounds(part).end.x)
	var copied:=P.copied(source,source_ids,Vector3(high-low+.01,0,0))
	var candidate:=blueprint.duplicate(true)
	candidate.parts.append_array(copied.parts)
	if not candidate.has("groups"):candidate.groups=[]
	candidate.groups.append_array(copied.groups)
	candidate=P.with_contacts(candidate)
	var inserted_ids: Array=copied.parts.map(func(part):return part.id)
	var grouped:=P.grouped(candidate,inserted_ids,"organization",str(source.name))
	if not grouped.is_empty():candidate=grouped
	_commit(candidate)
	var current_ids: Array=blueprint.parts.map(func(part):return part.id)
	if inserted_ids.all(func(part_id):return part_id in current_ids):_selection(inserted_ids)
