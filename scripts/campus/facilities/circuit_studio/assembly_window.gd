extends Window
const Precision=preload("res://scripts/campus/facilities/circuit_studio/precision_model.gd")
const PrecisionView=preload("res://scripts/campus/facilities/circuit_studio/precision_viewport.gd")
const PrecisionEditor=preload("res://scripts/campus/facilities/circuit_studio/precision_editor.gd")
const PrecisionExamples=preload("res://scripts/campus/facilities/circuit_studio/precision_examples.gd")
var precision_editor: PrecisionEditor
const Model=preload("res://scripts/campus/facilities/circuit_studio/assembly_model.gd")
const StudioTheme=preload("res://scripts/ui/design_system/theme.gd")
const PCBRun=preload("res://scripts/campus/facilities/circuit_studio/assembly_pcb_runtime.gd")
var game: Node
var profile: RefCounted
var body: VBoxContainer
var frame: VBoxContainer
var notice: Label
var header: HBoxContainer
var library_grid: GridContainer
var library_details: VBoxContainer
var library_selection := ""
var library_query := ""
var library_sort := 0
var library_page := 0
var library_list_view := false
var palette_query := ""
var palette_category := "All parts"
var placement_controls: Dictionary={}
var pending_saved_blueprint := ""
var reveal_saved_blueprint := false
var library_count: Label
var library_prev: Button
var library_next: Button
var palette: ItemList
var part_icons: Dictionary={}
var current_preview: Control
var tool_hint: Label
var blueprint_label: Label
var control_label: Label
var inspector_title: Label
var draft: Dictionary={}
var editing_id: String=""
var page: String="library"
var name_field: LineEdit
var mode_a: OptionButton
var mode_b: OptionButton
var drive_a: OptionButton
var drive_b: OptionButton
var part_kind: OptionButton
var part_x: SpinBox
var part_y: SpinBox
var part_z: SpinBox
var part_control: OptionButton
var part_ref: OptionButton
var pin_row: VBoxContainer
var pin_choices: Dictionary={}
var selected_part := -1
var viewport_tool := "select"
var undo_stack: Array[Dictionary]=[]
var redo_stack: Array[Dictionary]=[]
var camera_state: Dictionary={}
var placement_kind := "wood_frame"
var test_view: Control
var test_status: Label
var test_pcb: RefCounted
var test_parts: Array=[]
var test_switches: Dictionary={}
var test_touch_active: Dictionary={}
var test_passive_fields := {}
var test_output: Dictionary={}
var test_clock := 0.0
var discard_prompt: ConfirmationDialog
var discard_action: Callable = Callable()
var remove_prompt: ConfirmationDialog
var remove_target := ""
var copies_prompt: ConfirmationDialog
var copies_target := ""
var validation_refresh: Callable = Callable()
var pending_host_save := ""
var pending_host_revision := false
# Preserve PCB settings while filtering or changing the parts palette.
var reference_cache: Dictionary={}
var reference_kind := ""
var pin_mapping_cache: Dictionary={}
var pin_mapping_ref := ""

func open_station(owner_game: Node) -> void:
	game=owner_game;profile=game.electronics.profile
	title="Invention Assembly Studio";borderless=true;theme=StudioTheme.create()
	var available:=Vector2i(game.get_viewport().get_visible_rect().size)
	size=Vector2i(maxi(650,available.x-8),maxi(470,available.y-8))
	for type in ["Button","OptionButton","LineEdit","SpinBox","Label"]:theme.set_font_size("font_size",type,14)
	for type in ["Button","OptionButton"]:
		for state in ["normal","hover","pressed","disabled","hover_pressed"]:
			var style:=theme.get_stylebox(state,type).duplicate() as StyleBox
			style.content_margin_left=8;style.content_margin_right=8;style.content_margin_top=5;style.content_margin_bottom=5
			theme.set_stylebox(state,type,style)
	min_size=Vector2i(650,470)
	close_requested.connect(_close)
	game.release_mouse()
	game.invention_world.placement_finished.connect(func(_blueprint_id: String,message: String):
		if page=="library":notice.text=message)
	var authority=game.electronics_trade.authority
	if is_instance_valid(authority):authority.operation_result.connect(_on_host_operation_result)
	game.session.leaving.connect(func():
		if not is_instance_valid(self) or pending_host_save.is_empty():return
		pending_host_save=""
		if page in ["editor","precision"] and is_instance_valid(notice):
			notice.text="Host disconnected before blueprint save confirmation; reconnect and retry."
			if is_instance_valid(precision_editor):precision_editor.set_locked(false)
			if validation_refresh.is_valid():validation_refresh.call())
	_library()
	popup_centered()

func _on_host_operation_result(operation: String,result: Dictionary) -> void:
	if not is_instance_valid(self):return
	if operation=="metadata" and not pending_host_save.is_empty() and str(result.get("request_id",""))==pending_host_save:
		pending_host_save=""
		if bool(result.get("ok",false)):
			var revised:=pending_host_revision
			_focus_saved_blueprint(pending_saved_blueprint)
			if page=="precision" and is_instance_valid(precision_editor):
				editing_id=pending_saved_blueprint;pending_saved_blueprint=""
				precision_editor.set_locked(false);precision_editor.mark_saved()
				notice.text="New revision saved. Existing copies keep their original design." if revised else "Blueprint saved."
				return
			pending_saved_blueprint=""
			_library()
			notice.text="New revision saved. Existing copies keep their original design." if revised else "Blueprint saved. Fabricate a copy to place it."
		else:
			if is_instance_valid(precision_editor):precision_editor.set_locked(false)
			if validation_refresh.is_valid() and page=="editor":validation_refresh.call()
			notice.text="Host rejected blueprint save: "+str(result.get("error","Save failed."))
	elif page=="library":_library()

func _close() -> void:
	if _has_unsaved_changes():
		_prompt_discard(_close_now)
	else:
		_close_now()

func _close_now() -> void:
	_release_test_pcb()
	hide();queue_free()
	if is_instance_valid(game) and game.front.in_game:game.capture()

# Closing the editor or returning to the library must never silently erase a
# draft. Include changes visible in the inspector, not only applied changes.
func _has_unsaved_changes() -> bool:
	if page=="precision":return editing_id.is_empty() or profile.data.get("inventions",{}).get(editing_id,{})!=draft
	if page not in ["editor","test"]:return false
	if editing_id.is_empty():return true
	var stored: Dictionary=profile.data.get("inventions",{}).get(editing_id,{})
	if stored.is_empty():return true
	var candidate: Dictionary=draft.duplicate(true)
	if page=="editor" and is_instance_valid(name_field):
		candidate.name=name_field.text.strip_edges()
		candidate.controls={"A":"toggle" if mode_a.selected==1 else "hold","B":"toggle" if mode_b.selected==1 else "hold"}
		candidate.drive={"A":["manual","pcb","both"][drive_a.selected],"B":["manual","pcb","both"][drive_b.selected]}
		if selected_part>=0 and selected_part<candidate.parts.size() and is_instance_valid(part_kind) and part_kind.selected>=0:
			var part: Dictionary=candidate.parts[selected_part]
			part.x=int(part_x.value)
			part.y=int(part_y.value)
			part.z=int(part_z.value)
			part.control="" if part_control.selected==0 else "A" if part_control.selected==1 else "B"
			var palette_kind:=str(part_kind.get_item_metadata(part_kind.selected))
			if palette_kind==str(part.type):
				if part.type in ["pcb","nested"] and part_ref.selected>=0:
					part.ref=str(part_ref.get_item_metadata(part_ref.selected))
				if part.type=="pcb" and pin_choices.size()==4:
					part.pin_map={}
					for role in pin_choices:
						var choice: OptionButton=pin_choices[role]
						# A missing/deleted PCB pin may leave an empty selector.
						# Treat it as an unsaved invalid edit instead of indexing -1.
						if choice.selected<0:return true
						part.pin_map[role]=int(choice.get_item_metadata(choice.selected))
	# Saved older inventions may omit drive, implicitly meaning manual.
	if not stored.has("drive") and candidate.get("drive",{})=={"A":"manual","B":"manual"}:
		candidate.erase("drive")
	return candidate!=stored

func _prompt_discard(on_confirm: Callable) -> void:
	# A canceled exclusive window remains alive until its queued deletion.
	# Reuse it instead of creating a second exclusive child in the same frame.
	discard_action=on_confirm
	if is_instance_valid(discard_prompt) and not discard_prompt.is_queued_for_deletion():
		discard_prompt.popup_centered()
		return
	var prompt:=ConfirmationDialog.new()
	discard_prompt=prompt
	prompt.title="Discard unsaved invention changes?"
	prompt.dialog_text="Changes since the last saved blueprint will be lost. Discard them?"
	add_child(prompt)
	prompt.confirmed.connect(func():
		var action: Callable=discard_action
		discard_action=Callable()
		discard_prompt=null
		prompt.queue_free()
		if action.is_valid():action.call())
	# Keep the canceled dialog hidden and reusable, rather than leaving an
	# exclusive window queued for deletion while opening a new one.
	prompt.canceled.connect(func():discard_action=Callable();prompt.hide())
	prompt.popup_centered()

func _go_library() -> void:
	if _has_unsaved_changes():
		_prompt_discard(_library)
	else:
		_library()

func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:return
	if page=="precision":
		if is_instance_valid(precision_editor) and precision_editor.handle_key(event):return
		if event.keycode==KEY_ESCAPE:_close()
		return
	if event.keycode==KEY_ESCAPE:
		if page=="editor" and viewport_tool!="select":
			# Escape only leaves the active tool. Preserve the same pending
			# inspector edits that Select, Save, and Test already commit.
			if not _commit_selected_changes():return
			viewport_tool="select"
			_editor()
		else:_close()
	elif page=="editor":
		if event.keycode==KEY_DELETE and selected_part>=0:_remove_part(selected_part)
		elif event.ctrl_pressed and event.keycode==KEY_Z:
			_history(redo_stack,undo_stack) if event.shift_pressed else _history(undo_stack,redo_stack)
		elif event.ctrl_pressed and event.keycode==KEY_Y:_history(redo_stack,undo_stack)

func _release_test_pcb() -> void:
	if is_instance_valid(test_pcb):test_pcb.close()
	test_pcb=null

func _exit_tree() -> void:
	_release_test_pcb()

func _ui(title_text: String) -> void:
	_release_test_pcb()
	for child in get_children():remove_child(child);child.queue_free()
	var panel:=PanelContainer.new();panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);add_child(panel)
	var column:=VBoxContainer.new();panel.add_child(column)
	frame=column
	column.add_theme_constant_override("separation",8)
	header=HBoxContainer.new();header.name="StudioHeader";column.add_child(header)
	if page in ["editor","precision"]:_button(header,"Library",_go_library)
	var heading:=_label(header,title_text)
	heading.theme_type_variation="SubtitleLabel"
	heading.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	if page!="editor":_button(header,"Close",_close)
	column.add_child(HSeparator.new())
	body=VBoxContainer.new();body.name="StudioBody";body.size_flags_horizontal=Control.SIZE_EXPAND_FILL;body.size_flags_vertical=Control.SIZE_EXPAND_FILL
	column.add_child(body)
	notice=_label(column,"");notice.theme_type_variation="MutedLabel";notice.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	notice.custom_minimum_size.y=16 if page=="precision" else 22

func _sidebar(parent: Control,title_text: String,width: int) -> VBoxContainer:
	var panel:=PanelContainer.new();panel.custom_minimum_size.x=width
	panel.size_flags_vertical=Control.SIZE_EXPAND_FILL
	panel.theme_type_variation="CardPanel";parent.add_child(panel)
	var column:=VBoxContainer.new();column.add_theme_constant_override("separation",6);panel.add_child(column)
	var heading:=_label(column,title_text);heading.theme_type_variation="SubtitleLabel"
	var scroll:=ScrollContainer.new();scroll.name=title_text.replace(" ","")+"Scroll"
	scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED;column.add_child(scroll)
	var content:=VBoxContainer.new();content.size_flags_horizontal=Control.SIZE_EXPAND_FILL;content.add_theme_constant_override("separation",6);scroll.add_child(content)
	return content

func _section(parent: Node,value: String) -> void:
	parent.add_child(HSeparator.new())
	_label(parent,value).theme_type_variation="MutedLabel"

func _preview_for(design: Dictionary,thumbnail: bool) -> Control:
	if design.get("version",1)==Precision.VERSION:
		var precision:=PrecisionView.new()
		precision.blueprint=design.duplicate(true)
		precision.thumbnail_mode=thumbnail
		precision.inspection_only=true
		precision.custom_minimum_size=Vector2(105,100) if thumbnail else Vector2(150,155)
		precision.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		return precision
	var view=preload("res://scripts/campus/facilities/circuit_studio/assembly_preview.gd").new()
	view.design=design
	view.library=profile.data.get("inventions",{}).duplicate(true)
	view.library["inv:preview"]=design
	view.pcbs=profile.data.get("blueprints",{})
	view.thumbnail_mode=thumbnail
	view.auto_fit=true
	view.custom_minimum_size=Vector2(105,100) if thumbnail else Vector2(150,155)
	view.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	return view

func _label(parent: Node,value: String) -> Label:
	var label:=Label.new();label.text=value;parent.add_child(label);return label

func _button(parent: Node,value: String,action: Callable) -> Button:
	var button:=Button.new();button.text=value;button.custom_minimum_size.y=30;parent.add_child(button);button.pressed.connect(action);return button

func _row(parent: Node) -> HBoxContainer:
	var row:=HBoxContainer.new();parent.add_child(row);return row

func _library() -> void:
	page="library";_ui("Inventions")
	selected_part=-1
	viewport_tool="select"
	undo_stack.clear()
	redo_stack.clear()
	camera_state={}
	var toolbar:=HFlowContainer.new();body.add_child(toolbar)
	var search:=LineEdit.new();search.name="InventionSearch";search.placeholder_text="Search inventions...";search.text=library_query;search.size_flags_horizontal=Control.SIZE_EXPAND_FILL;toolbar.add_child(search)
	var sort:=OptionButton.new();sort.add_item("Name");sort.add_item("Part count");sort.add_item("Available copies");sort.select(library_sort);toolbar.add_child(sort)
	var create:=_button(toolbar,"New invention",_new_invention)
	create.theme_type_variation="PrimaryButton"
	create.tooltip_text="Create a precision invention with Build, Wire and Simulate workspaces."
	_button(toolbar,"Motor example",_motor_example).tooltip_text="Open the wired DC motor in the precision editor without fabricating or saving it."
	var examples:=MenuButton.new();examples.text="Engineering examples";toolbar.add_child(examples)
	var example_entries:=PrecisionExamples.entries()
	for index in example_entries.size():
		examples.get_popup().add_item(example_entries[index].name,index)
		examples.get_popup().set_item_tooltip(index,example_entries[index].description)
	examples.get_popup().id_pressed.connect(func(index):editing_id="";draft=PrecisionExamples.make(example_entries[index].id);_editor())
	var layout:=_row(body);layout.size_flags_vertical=Control.SIZE_EXPAND_FILL
	var left:=VBoxContainer.new();left.size_flags_horizontal=Control.SIZE_EXPAND_FILL;layout.add_child(left)
	var library_tools:=_row(left)
	var library_title:=_label(library_tools,"My inventions");library_title.theme_type_variation="SubtitleLabel";library_title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_button(library_tools,"Grid",func():library_list_view=false;_refresh_library())
	_button(library_tools,"List",func():library_list_view=true;_refresh_library())
	var scroll:=ScrollContainer.new();scroll.name="InventionGridScroll";scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL;scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED;left.add_child(scroll)
	library_grid=GridContainer.new();library_grid.name="InventionGrid";library_grid.columns=2;library_grid.size_flags_horizontal=Control.SIZE_EXPAND_FILL;scroll.add_child(library_grid)
	var footer:=_row(left)
	library_prev=_button(footer,"Previous",func():library_page-=1;_refresh_library())
	library_count=_label(footer,"");library_count.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	library_next=_button(footer,"Next",func():library_page+=1;_refresh_library())
	library_details=_sidebar(layout,"Blueprint details",270)
	search.text_changed.connect(func(value: String):library_query=value;library_page=0;_refresh_library())
	sort.item_selected.connect(func(index: int):library_sort=index;library_page=0;_refresh_library())
	_refresh_library()

# Distinguish equal display names independently of card order, filtering,
# pagination and short-ID collisions. UUIDs do not encode revision order.
static func _blueprint_identity_tags(designs: Dictionary) -> Dictionary:
	var groups: Dictionary={}
	for id in designs:
		var key:=str(designs[id].name).strip_edges().to_lower()
		var group: Array=groups.get(key,[])
		group.append(str(id))
		groups[key]=group
	var tags: Dictionary={}
	for group in groups.values():
		if group.size()<2:continue
		var width:=8
		var longest:=0
		for id in group:longest=maxi(longest,str(id).length())
		while width<longest:
			var seen: Dictionary={}
			for id in group:seen[str(id).right(width)]=true
			if seen.size()==group.size():break
			width+=1
		for id in group:tags[id]="ID · "+str(id).right(width)
	return tags

func _refresh_library() -> void:
	library_grid.columns=1 if library_list_view or size.x<850 else 2
	for child in library_grid.get_children():library_grid.remove_child(child);child.queue_free()
	for child in library_details.get_children():library_details.remove_child(child);child.queue_free()
	var designs: Dictionary=profile.data.get("inventions",{})
	var copies: Dictionary=profile.data.get("invention_copies",{})
	# Godot String.contains("") is false. An empty or whitespace-only search
	# means "show all", not "hide all", including after saving a blueprint.
	var needle:=library_query.strip_edges().to_lower()
	var ids:=designs.keys()
	if not needle.is_empty():
		ids=ids.filter(func(id):return str(designs[id].name).to_lower().contains(needle))
	ids.sort_custom(func(a,b):
		if library_sort==1 and designs[a].parts.size()!=designs[b].parts.size():return designs[a].parts.size()>designs[b].parts.size()
		if library_sort==2 and int(copies.get(a,0))!=int(copies.get(b,0)):return int(copies.get(a,0))>int(copies.get(b,0))
		var left_name:=str(designs[a].name).to_lower()
		var right_name:=str(designs[b].name).to_lower()
		return str(a)<str(b) if left_name==right_name else left_name<right_name)
	const PAGE_SIZE:=6
	var pages:=maxi(1,ceili(float(ids.size())/PAGE_SIZE))
	library_page=clampi(library_page,0,pages-1)
	if reveal_saved_blueprint:
		var selected_position:=ids.find(library_selection)
		if selected_position>=0:library_page=int(float(selected_position)/PAGE_SIZE)
		reveal_saved_blueprint=false
	var visible_ids:=ids.slice(library_page*PAGE_SIZE,(library_page+1)*PAGE_SIZE)
	if library_selection not in visible_ids:library_selection=str(visible_ids[0]) if not visible_ids.is_empty() else ""
	library_prev.disabled=library_page==0;library_next.disabled=library_page>=pages-1
	library_count.text="%d inventions · %d / %d"%[ids.size(),library_page+1,pages]
	var identity_tags:=_blueprint_identity_tags(designs)
	for id in visible_ids:
		var panel:=PanelContainer.new()
		panel.name="InventionCard_"+str(library_grid.get_child_count())
		panel.set_meta("blueprint_id",str(id))
		panel.tooltip_text=str(designs[id].name)+" · "+str(id)
		panel.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		panel.add_theme_stylebox_override("panel",StudioTheme.card_style("Common",str(id)==library_selection))
		library_grid.add_child(panel)
		var card: BoxContainer=HBoxContainer.new() if library_list_view else VBoxContainer.new()
		card.add_theme_constant_override("separation",6);panel.add_child(card)
		var thumb:=_preview_for(designs[id],true)
		thumb.custom_minimum_size=Vector2(115,85) if library_list_view else Vector2(105,148)
		thumb.size_flags_horizontal=Control.SIZE_SHRINK_BEGIN if library_list_view else Control.SIZE_EXPAND_FILL
		card.add_child(thumb)
		# A transparent button fills the thumbnail, so the card image itself
		# selects the design without starting a live viewport interaction.
		var thumb_button:=Button.new();thumb_button.flat=true;thumb_button.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		thumb_button.tooltip_text="Select "+str(designs[id].name);thumb.add_child(thumb_button)
		thumb_button.pressed.connect(_select_blueprint.bind(str(id)))
		var metadata:=VBoxContainer.new();metadata.size_flags_horizontal=Control.SIZE_EXPAND_FILL;metadata.add_theme_constant_override("separation",4);card.add_child(metadata)
		var display_name:=str(designs[id].name)
		var heading:=_label(metadata,display_name);heading.name="BlueprintTitle";heading.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;heading.tooltip_text=display_name
		# The revision identity has its own row, so long names cannot hide it.
		if identity_tags.has(str(id)):
			var tag:=_label(metadata,str(identity_tags[str(id)]));tag.name="BlueprintIdentity";tag.theme_type_variation="MutedLabel"
			tag.autowrap_mode=TextServer.AUTOWRAP_ARBITRARY;tag.tooltip_text=str(id)
		_label(metadata,"%d parts · %d copies"%[designs[id].parts.size(),int(copies.get(id,0))]).theme_type_variation="MutedLabel"
		var select:=_button(metadata,"Selected" if str(id)==library_selection else "Select",_select_blueprint.bind(str(id)))
		if str(id)==library_selection:select.theme_type_variation="PrimaryButton"
	if library_selection.is_empty():
		_label(library_details,"No inventions match your search." if not designs.is_empty() else "Create your first invention to get started.").autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		return
	var id:=library_selection
	var design: Dictionary=designs[id]
	var cost:=Model.price(id,designs,profile.data.get("blueprints",{}))
	var structure_error:=Model.structure_error(id,designs,profile.data.get("blueprints",{}))
	var count:=int(copies.get(id,0))
	var details_title:=_label(library_details,str(design.name));details_title.name="DetailsTitle";details_title.theme_type_variation="SubtitleLabel"
	details_title.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	details_title.tooltip_text=id
	if identity_tags.has(id):
		var tag:=_label(library_details,str(identity_tags[id]));tag.name="DetailsIdentity";tag.theme_type_variation="MutedLabel";tag.autowrap_mode=TextServer.AUTOWRAP_ARBITRARY;tag.tooltip_text=id
	library_details.add_child(_preview_for(design,false))
	_label(library_details,"Right drag: orbit · Scroll: zoom").theme_type_variation="MutedLabel"
	_label(library_details,"%d parts · %d available copies"%[design.parts.size(),count])
	var legacy: bool=design.get("version",1)!=Precision.VERSION
	_label(library_details,"Legacy grid blueprint" if legacy else "Precision blueprint").theme_type_variation="MutedLabel"
	if legacy:
		_label(library_details,"Existing grid design retained for compatibility. New inventions use the precision editor.").autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	_label(library_details,"Fabrication cost: $%d"%cost if cost>=0 else "Invalid blueprint")
	if not structure_error.is_empty():_label(library_details,structure_error).autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	var edit:=_button(library_details,"Edit legacy" if legacy else "Edit",func():editing_id=id;draft=design.duplicate(true);_editor())
	edit.theme_type_variation="PrimaryButton"
	var actions:=HFlowContainer.new();library_details.add_child(actions)
	_button(actions,"Simulate",func():
		editing_id=id;draft=design.duplicate(true)
		if design.get("version",1)==Precision.VERSION:_editor();precision_editor._workspace("simulate")
		else:_test_draft()).disabled=cost<0
	if Precision.can_upgrade_legacy(design):
		_button(actions,"Precision copy",func():editing_id="";draft=Precision.from_legacy(design);_editor("Original legacy blueprint preserved. Inspect existing gaps before fabrication."))
	_button(actions,"Duplicate legacy" if legacy else "Duplicate",func():editing_id="";draft=design.duplicate(true);draft.name=(str(draft.name).left(34)+" copy");_editor())
	var fabricate:=_button(actions,"Fabricate",_fabricate.bind(id))
	fabricate.disabled=cost<0 or not structure_error.is_empty() or count>=100
	if count>=100:fabricate.tooltip_text="Maximum 100 copies. Discard unused copies before fabricating more."
	_button(actions,"Place copy",_place.bind(id)).disabled=cost<0 or not structure_error.is_empty() or count<1
	if count>0 and not game.session.online:_button(actions,"Discard copies",_discard_copies.bind(id))
	_button(actions,"Remove blueprint",_request_remove.bind(id)).theme_type_variation="DangerButton"

func _select_blueprint(id: String) -> void:
	library_selection=id
	_refresh_library()

func _focus_saved_blueprint(id: String) -> void:
	if id.is_empty():return
	library_selection=id
	library_query=""
	library_page=0
	reveal_saved_blueprint=true

# All fresh designs enter the precision path; version 1 is only for explicit
# compatibility operations on existing saved blueprints.
func _new_invention() -> void:
	editing_id=""
	draft=Precision.empty("New invention")
	_editor()

func _motor_example() -> void:
	editing_id=""
	draft=PrecisionExamples.make("wired_motor")
	_editor("Open Simulate, press Run and operate the physical switch. This is an unsaved precision example.")

func _precision_editor(message: String) -> void:
	page="precision"
	validation_refresh=Callable()
	_ui("Precision construction")
	notice.text=message
	precision_editor=PrecisionEditor.new()
	precision_editor.blueprint=draft.duplicate(true)
	precision_editor.assembly_library=profile.data.get("inventions",{}).duplicate(true)
	precision_editor.custom_library=profile.data.get("blueprints",{}).duplicate(true)
	precision_editor.changed.connect(func(value):draft=value)
	precision_editor.save_requested.connect(_save)
	body.add_child(precision_editor)
	if not editing_id.is_empty() and profile.data.get("inventions",{}).get(editing_id,{})==draft:precision_editor.mark_saved()

func _editor(message: String="") -> void:
	if draft.get("version",1)==Precision.VERSION:
		_precision_editor(message)
		return
	validation_refresh=Callable()
	# Opening another part starts from its saved settings, not a previous selection.
	reference_cache.clear()
	reference_kind=""
	pin_mapping_cache.clear()
	pin_mapping_ref=""
	# _ui queues the old controls for deletion. Never populate those old widgets
	# while the new part palette is being constructed.
	part_ref=null
	pin_row=null
	palette=null
	control_label=null
	blueprint_label=null
	inspector_title=null
	pin_choices.clear()
	page="editor";_ui("Edit legacy invention")
	notice.text=message
	name_field=LineEdit.new();name_field.text=str(draft.get("name",""));name_field.max_length=40;name_field.size_flags_horizontal=Control.SIZE_EXPAND_FILL;header.add_child(name_field)
	name_field.placeholder_text="Invention name"
	var save:=_button(header,"Save blueprint",_save)
	var test:=_button(header,"Test",_test_draft);test.theme_type_variation="PrimaryButton"
	_button(header,"Close",_close)
	var preview:=preload("res://scripts/campus/facilities/circuit_studio/assembly_preview.gd").new()
	current_preview=preview
	preview.design=draft.duplicate(true)
	preview.library=profile.data.get("inventions",{}).duplicate(true)
	preview.library["inv:preview"]=draft.duplicate(true)
	preview.pcbs=profile.data.get("blueprints",{})
	preview.selected_index=selected_part
	if camera_state.is_empty():preview.auto_fit=true;camera_state=preview.camera_state
	else:preview.camera_state=camera_state
	var layout:=_row(body);layout.name="EditorColumns";layout.size_flags_vertical=Control.SIZE_EXPAND_FILL
	var library:=_sidebar(layout,"Parts library",176)
	var canvas:=VBoxContainer.new();canvas.name="AssemblyViewportColumn"
	canvas.size_flags_horizontal=Control.SIZE_EXPAND_FILL;canvas.size_flags_vertical=Control.SIZE_EXPAND_FILL
	layout.add_child(canvas)
	var inspector:=_sidebar(layout,"Inspector",220)
	# Wrap toolbar actions rather than clipping the Undo/Redo buttons on
	# small screens, where the parts palette and inspector must also fit.
	var tools:=HFlowContainer.new()
	tools.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	canvas.add_child(tools)
	var tool_group:=ButtonGroup.new()
	for tool in ["select","place","move","rotate"]:
		var button:=_button(tools,tool.capitalize(),_set_viewport_tool.bind(tool))
		button.toggle_mode=true
		button.button_group=tool_group
		button.button_pressed=viewport_tool==tool
	var undo_button:=_button(tools,"Undo",_history.bind(undo_stack,redo_stack))
	var redo_button:=_button(tools,"Redo",_history.bind(redo_stack,undo_stack))
	_button(tools,"Fit",func():preview.fit_view())
	preview.custom_minimum_size=Vector2(150,150)
	preview.size_flags_vertical=Control.SIZE_EXPAND_FILL
	preview.tooltip_text="Right drag to orbit. Middle drag to pan. Scroll to zoom."
	canvas.add_child(preview)
	tool_hint=_label(canvas,"");tool_hint.theme_type_variation="MutedLabel";tool_hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	_set_viewport_tool(viewport_tool)
	_label(canvas,"Right drag: orbit  ·  Middle drag: pan  ·  Scroll: zoom").theme_type_variation="MutedLabel"
	var validation:=_label(canvas,"");validation.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	validation.theme_type_variation="MutedLabel"
	var lookup:=LineEdit.new();lookup.name="PartSearch"
	lookup.placeholder_text="Find parts"
	if selected_part>=0:palette_query="";palette_category="All parts"
	lookup.text=palette_query
	library.add_child(lookup)
	var category:=OptionButton.new();category.name="PartCategory"
	for value in ["All parts","Structural","Mechanical","Electrical","Blueprints"]:category.add_item(value)
	category.select(maxi(0,["All parts","Structural","Mechanical","Electrical","Blueprints"].find(palette_category)))
	library.add_child(category)
	palette=ItemList.new();palette.name="PartPalette";palette.custom_minimum_size.y=220;palette.size_flags_vertical=Control.SIZE_EXPAND_FILL;palette.allow_reselect=true;library.add_child(palette)
	part_kind=OptionButton.new();library.add_child(part_kind);part_kind.hide()
	_fill_parts(palette_query)
	lookup.text_changed.connect(func(value: String):palette_query=value;_fill_parts(value))
	category.item_selected.connect(func(index: int):palette_category=category.get_item_text(index);_fill_parts(lookup.text))
	palette.item_selected.connect(_choose_palette_part)
	inspector_title=_label(inspector,"New part" if selected_part<0 else "Selected part")
	inspector_title.theme_type_variation="SubtitleLabel"
	_section(inspector,"Transform")
	var position:=GridContainer.new()
	position.columns=2
	inspector.add_child(position)
	part_x=_axis(position,"X");part_y=_axis(position,"Y");part_y.min_value=0;part_z=_axis(position,"Z")
	_section(inspector,"Properties")
	control_label=_label(inspector,"Control channel")
	part_control=OptionButton.new();inspector.add_child(part_control)
	for value in ["None","A","B"]:part_control.add_item(value)
	blueprint_label=_label(inspector,"Blueprint")
	part_ref=OptionButton.new();part_ref.fit_to_longest_item=false;inspector.add_child(part_ref)
	part_kind.item_selected.connect(func(index: int):
		placement_kind=str(part_kind.get_item_metadata(index))
		_reference_options())
	part_ref.item_selected.connect(func(_index: int):_pin_options())
	# Keep PCB pin assignment beside the selected part instead of hiding the
	# mapping controls below the entire 3D assembly editor.
	pin_row=VBoxContainer.new()
	pin_row.add_theme_constant_override("separation",6)
	inspector.add_child(pin_row)
	_reference_options()
	if selected_part>=0 and selected_part<draft.parts.size():
		var part: Dictionary=draft.parts[selected_part]
		# The selected item's real properties must populate the inspector.
		# Otherwise edits silently target the next added part instead.
		for index in part_kind.item_count:
			if str(part_kind.get_item_metadata(index))==str(part.type):
				part_kind.select(index)
				placement_kind=str(part.type)
				break
		part_control.select(1 if part.get("control","")=="A" else 2 if part.get("control","")=="B" else 0)
		_reference_options()
		for index in part_ref.item_count:
			if str(part_ref.get_item_metadata(index))==str(part.get("ref","")):
				part_ref.select(index)
				break
		_pin_options()
		if part.type=="pcb" and part.has("pin_map"):
			for role in pin_choices:
				var choice: OptionButton=pin_choices[role]
				for index in choice.item_count:
					if int(choice.get_item_metadata(index))==int(part.pin_map.get(role,-1)):
						choice.select(index)
						break
		part_x.value=part.x
		part_y.value=part.y
		part_z.value=part.z
		preview.placement_height=int(part_y.value)
		inspector_title.text=str(Model.PARTS[part.type].name)
		var part_image:=TextureRect.new();part_image.texture=_part_icon(str(part.type));part_image.custom_minimum_size=Vector2(0,48)
		part_image.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;part_image.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		inspector.add_child(part_image)
		_section(inspector,"Part actions")
		var apply:=_button(inspector,"Apply selected changes",_apply_selected)
		apply.tooltip_text="Apply position, control, PCB pins and an intentional part-type replacement from the library."
		var rotate:=_button(inspector,"Rotate %d°"%[int(part.get("turns",0))*90],_rotate_part.bind(selected_part))
		if part.type=="hinge":
			var forward:=Model.rotate_grid(Vector3i.FORWARD,int(part.get("turns",0)))
			rotate.tooltip_text="Moving side: %+d X, %+d Z. Mount a frame or servo on the opposite side."%[forward.x,forward.z]
		_button(inspector,"Duplicate part",_duplicate_part.bind(selected_part))
		_button(inspector,"Delete selected",_remove_part.bind(selected_part)).theme_type_variation="DangerButton"
	# An untouched invention already contains its starter frame at (0,0,0).
	# Suggest an available cell so the first Add part click actually adds a part.
	if selected_part<0:
		var occupied_cells: Dictionary={}
		for item in draft.parts:
			occupied_cells[Vector3i(item.x,item.y,item.z)]=true
		var found_cell:=false
		for y in 7:
			for z in 7:
				for x in range(1,7):
					var candidate:=Vector3i(x,y,z)
					if occupied_cells.has(candidate):continue
					part_x.value=x;part_y.value=y;part_z.value=z
					found_cell=true
					break
				if found_cell:break
			if found_cell:break
	part_y.value_changed.connect(func(value: float):preview.placement_height=int(value))
	preview.cell_clicked.connect(_viewport_click)
	var add:=_button(library,"Add part",_add_part);add.theme_type_variation="PrimaryButton"
	add.disabled=part_kind.item_count==0
	lookup.text_changed.connect(func(_value: String):add.disabled=part_kind.item_count==0)
	category.item_selected.connect(func(_index: int):add.disabled=part_kind.item_count==0)
	_label(library,"Choose a part, then click a grid cell or Add part.").autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	_section(inspector,"Invention settings")
	_label(inspector,"Channel A").theme_type_variation="MutedLabel"
	mode_a=_mode(inspector,"A",str(draft.get("controls",{}).get("A","hold")))
	drive_a=_drive_mode(inspector,"A",str(draft.get("drive",{}).get("A","manual")))
	_label(inspector,"Channel B").theme_type_variation="MutedLabel"
	mode_b=_mode(inspector,"B",str(draft.get("controls",{}).get("B","toggle")))
	drive_b=_drive_mode(inspector,"B",str(draft.get("drive",{}).get("B","manual")))
	_sync_palette_selection()
	_update_property_visibility()
	if selected_part<0 and part_kind.selected>=0:
		var kind:=str(part_kind.get_item_metadata(part_kind.selected))
		if kind in ["dc_motor","servo","switch"]:part_control.select(int(placement_controls.get(kind,1)))
	var refresh:=func():
		var error:=_draft_error()
		validation.text=("%d parts · %s"%[draft.parts.size(),"Unsaved changes" if _has_unsaved_changes() else "Saved"]) + (" · Ready to test" if error.is_empty() else " · "+error)
		save.disabled=not error.is_empty() or not pending_host_save.is_empty()
		test.disabled=save.disabled
		var staged: Dictionary=_staged_draft()
		undo_button.disabled=undo_stack.is_empty() and (staged.has("error") or staged.draft==draft)
		redo_button.disabled=redo_stack.is_empty() or (not staged.has("error") and staged.draft!=draft)
	name_field.text_changed.connect(func(_value: String):refresh.call())
	for choice in [mode_a,mode_b,drive_a,drive_b,part_kind,part_control,part_ref]:
		choice.item_selected.connect(func(_index: int):refresh.call())
	for field in [part_x,part_y,part_z]:
		field.value_changed.connect(func(_value: float):refresh.call())
	validation_refresh=refresh
	for choice in pin_choices.values():
		choice.item_selected.connect(func(_index: int):refresh.call())
	refresh.call()

func _fill_parts(query: String) -> void:
	part_kind.clear()
	if is_instance_valid(palette):palette.clear()
	var needle:=query.strip_edges().to_lower()
	for key in Model.PARTS:
		var item: Dictionary=Model.PARTS[key]
		if not needle.is_empty() and not str(item.name+" "+item.group).to_lower().contains(needle):continue
		if palette_category=="Structural" and item.group!="Material":continue
		if palette_category=="Mechanical" and key not in ["wheel","hinge","dc_motor","servo"]:continue
		if palette_category=="Electrical" and key not in ["dc_motor","servo","battery","switch"]:continue
		if palette_category=="Blueprints" and key not in ["pcb","nested"]:continue
		part_kind.add_item(str(item.name))
		part_kind.set_item_metadata(part_kind.item_count-1,key)
		part_kind.get_popup().set_item_tooltip(part_kind.item_count-1,str(item.group))
		if is_instance_valid(palette):
			palette.add_item(str(item.name),_part_icon(str(key)))
			palette.set_item_tooltip(palette.item_count-1,str(item.group))
		if key==placement_kind:part_kind.select(part_kind.item_count-1)
	if is_instance_valid(part_ref) and is_instance_valid(pin_row):_reference_options()
	_sync_palette_selection()

func _part_icon(kind: String) -> Texture2D:
	if part_icons.has(kind):return part_icons[kind]
	var color: String=str(Model.PARTS[kind].color)
	var shape: String='<path d="M3 10 L16 3 L29 10 L16 17 Z" fill="#'+color+'"/><path d="M3 10 V23 L16 30 V17 Z" fill="#'+color+'" opacity=".55"/><path d="M16 17 L29 10 V23 L16 30 Z" fill="#'+color+'" opacity=".8"/>'
	match kind:
		"wheel":shape='<ellipse cx="16" cy="16" rx="11" ry="14" fill="#27343c" stroke="#8da4ae" stroke-width="2"/><ellipse cx="19" cy="16" rx="5" ry="8" fill="#9badb5"/>'
		"dc_motor":shape='<rect x="2" y="7" width="22" height="18" rx="6" fill="#9aadb8"/><ellipse cx="23" cy="16" rx="5" ry="9" fill="#617985"/><path d="M25 16 H31" stroke="#cad5d9" stroke-width="4"/>'
		"battery":shape='<rect x="3" y="8" width="25" height="17" rx="3" fill="#b79c4b"/><path d="M28 13h3v7h-3M7 16h8M11 12v8" stroke="#ecf0df" stroke-width="2"/>'
		"switch":shape='<rect x="4" y="11" width="24" height="17" rx="3" fill="#8d9ca3"/><rect x="9" y="4" width="14" height="14" rx="4" fill="#df7562"/>'
		"pcb":shape='<rect x="3" y="5" width="26" height="22" rx="2" fill="#348a6b"/><rect x="10" y="10" width="12" height="12" fill="#283941"/><path d="M3 12h7M3 20h7M22 12h7M22 20h7" stroke="#d1b86c" stroke-width="2"/>'
	var svg: String='<svg xmlns="http://www.w3.org/2000/svg" width="32" height="32" viewBox="0 0 32 32">'+shape+'</svg>'
	var image:=Image.new()
	if image.load_svg_from_string(svg)!=OK:return null
	var texture:=ImageTexture.create_from_image(image)
	part_icons[kind]=texture
	return texture

func _sync_palette_selection() -> void:
	if not is_instance_valid(palette):return
	palette.deselect_all()
	if part_kind.selected>=0 and part_kind.selected<palette.item_count:palette.select(part_kind.selected)

func _choose_palette_part(index: int) -> void:
	if index<0 or index>=part_kind.item_count:return
	var kind:=str(part_kind.get_item_metadata(index))
	if selected_part>=0:
		if not _commit_selected_changes():return
		selected_part=-1
		placement_kind=kind
		viewport_tool="place"
		_editor()
		return
	part_kind.select(index)
	part_kind.item_selected.emit(index)
	if kind in ["dc_motor","servo","switch"]:
		if part_control.selected==0:part_control.select(1)
	else:part_control.select(0)
	_set_viewport_tool("place")
	for button in find_children("*","Button",true,false):
		if button.text=="Place" and button.toggle_mode:button.button_pressed=true
	if validation_refresh.is_valid():validation_refresh.call()

func _set_viewport_tool(tool: String) -> void:
	viewport_tool=tool
	if is_instance_valid(current_preview):current_preview.set("active_tool",tool)
	if is_instance_valid(tool_hint):
		tool_hint.text={"select":"Select a part to inspect it. Click a part in the library to start building.","place":"Click an exposed part face to snap a new part beside it, or click the grid.","move":"Select a part first, then click its new position.","rotate":"Click a part to rotate it 90°."}.get(tool,"")

func _update_property_visibility() -> void:
	if not is_instance_valid(part_kind) or not is_instance_valid(part_ref):return
	var kind:=str(part_kind.get_item_metadata(part_kind.selected)) if part_kind.selected>=0 else ""
	if is_instance_valid(control_label):
		control_label.visible=kind in ["dc_motor","servo","switch"]
		part_control.visible=control_label.visible
	if is_instance_valid(blueprint_label):
		blueprint_label.visible=kind in ["pcb","nested"]
		part_ref.visible=blueprint_label.visible
	if selected_part<0 and is_instance_valid(inspector_title) and Model.PARTS.has(kind):inspector_title.text="Place "+str(Model.PARTS[kind].name)

func _test_draft() -> void:
	# A part inspector is staged while the user types. Testing should always
	# use those visible values, even when Apply has not been pressed separately.
	if page=="editor":
		if not _commit_selected_changes():return
		var validation_error:=_draft_error()
		if not validation_error.is_empty():
			notice.text=validation_error
			return
	# Older saved designs may have no explicit drive map. Validation treats
	# those as manual; the live preview must use the same default.
	if not draft.has("drive"):draft.drive={"A":"manual","B":"manual"}
	page="test"
	_ui("Test invention")
	_button(header,"Back to editor",func():_editor())
	notice.text="Temporary test copy · The saved blueprint is not changed."
	var layout:=_row(body);layout.size_flags_vertical=Control.SIZE_EXPAND_FILL
	var viewport_column:=VBoxContainer.new();viewport_column.size_flags_horizontal=Control.SIZE_EXPAND_FILL;viewport_column.size_flags_vertical=Control.SIZE_EXPAND_FILL;layout.add_child(viewport_column)
	var test_controls:=_sidebar(layout,"Test controls",300)
	test_view=preload("res://scripts/campus/facilities/circuit_studio/assembly_preview.gd").new()
	test_view.design=draft
	test_view.library=profile.data.get("inventions",{}).duplicate(true)
	test_view.library["inv:preview"]=draft
	test_view.pcbs=profile.data.get("blueprints",{})
	test_view.set("auto_fit",true)
	test_view.custom_minimum_size=Vector2(150,150);test_view.size_flags_vertical=Control.SIZE_EXPAND_FILL
	viewport_column.add_child(test_view)
	_label(viewport_column,"Right drag: orbit · Scroll: zoom").theme_type_variation="MutedLabel"
	test_parts=Model.flattened("inv:preview",test_view.library,test_view.pcbs)
	Model.connect_wheels(test_parts)
	test_clock=0.0
	test_switches={"A":false,"B":false}
	test_touch_active.clear()
	test_output={"A":0.0,"B":0.0}
	var controls:=HFlowContainer.new();test_controls.add_child(controls)
	_label(test_controls,"Operate the switches below to test the assembly.").autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	for channel in ["A","B"]:
		var selected_channel:=String(channel)
		var hold_mode: bool=str(draft.controls.get(selected_channel,"hold"))=="hold"
		var button: Button
		if hold_mode:
			button=_button(controls,"Hold "+selected_channel,func():pass)
			button.button_down.connect(func():test_switches[selected_channel]=true)
			button.button_up.connect(func():test_switches[selected_channel]=false)
		else:
			button=_button(controls,"Switch "+selected_channel,func():test_switches[selected_channel]=not test_switches[selected_channel])
			button.toggle_mode=true
		button.disabled=not test_parts.any(func(part):return part.type=="switch" and part.control==selected_channel)
	_button(controls,"Reset test",_test_draft)
	for index: int in range(test_view.joints.size()):
		var joint: Dictionary=test_view.joints[index]
		if joint.control!="":continue
		var button:=_button(controls,"Hinge %d"%(index+1),func():joint.manual=not joint.manual)
		button.toggle_mode=true
	test_status=_label(test_controls,"");test_status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	if draft.drive.A=="manual" and draft.drive.B=="manual":return
	for part in test_parts:
		if part.type!="pcb" or not part.has("pin_map"):continue
		test_pcb=PCBRun.new()
		if not test_pcb.configure(part.ref,test_view.pcbs,part.pin_map):
			notice.text="The mounted PCB could not start."
			_release_test_pcb()
			return
		var inputs:=VBoxContainer.new()
		_section(test_controls,"PCB inputs")
		test_controls.add_child(inputs)
		_test_pcb_controls(inputs)
		break

func _test_input(id: String,pressed: bool,reverse: bool=false,command: Dictionary={}) -> void:
	if not is_instance_valid(test_pcb):return
	if not test_pcb.input(id,pressed,reverse,command):
		notice.text="Could not apply that PCB input in the test."

func _test_pcb_controls(parent: VBoxContainer) -> void:
	# Use the same input commands as the mounted world panel. Previously only
	# buttons and toggles were testable, leaving sliders and serial inputs blind.
	test_passive_fields.clear()
	for entry in test_pcb.inputs:
		var id:=str(entry.id)
		var kind:=str(entry.kind)
		var row:=HFlowContainer.new();parent.add_child(row)
		_label(row,str(entry.name))
		if kind=="button":
			var hold:=_button(row,"Hold",func():pass)
			hold.button_down.connect(func():_test_input(id,true))
			hold.button_up.connect(func():_test_input(id,false))
		elif kind=="toggle":
			_button(row,"Toggle",func():_test_input(id,true))
		elif kind=="io_encoder":
			for steps in [-1,1]:
				_button(row,"−" if steps<0 else "+",func():_test_input(id,true,false,{"op":"turn","steps":steps}))
		elif kind=="io_selector":
			var selector:=OptionButton.new()
			row.add_child(selector)
			for index in 3:selector.add_item(str(index))
			selector.item_selected.connect(func(index: int):_test_input(id,true,false,{"op":"select","position":index}))
		elif kind=="io_keypad":
			for number in 12:
				var button:=_button(row,["1","2","3","4","5","6","7","8","9","*","0","#"][number],func():pass)
				button.button_down.connect(func():_test_input(id,true,false,{"op":"key","key":number,"pressed":true}))
				button.button_up.connect(func():_test_input(id,false,false,{"op":"key","key":number,"pressed":false}))
		elif kind in ["io_slider","io_joystick","xpt2046"]:
			var x_label:=_label(row,"Level" if kind=="io_slider" else "X")
			var x:=HSlider.new()
			x.min_value=0.0;x.max_value=1.0;x.step=.05;x.value=.5
			x.custom_minimum_size.x=130;row.add_child(x)
			var y:=HSlider.new()
			y.min_value=0.0;y.max_value=1.0;y.step=.05;y.value=.5
			if kind!="io_slider":
				_label(row,"Y")
				row.add_child(y)
			# Use a bound callback per device to avoid a loop-scoped lambda
			# forwarding axis changes to a different PCB input row.
			x.value_changed.connect(_test_axes_changed.bind(kind,id,x,y))
			if kind!="io_slider":y.value_changed.connect(_test_axes_changed.bind(kind,id,x,y))
			if kind=="io_joystick":
				var press:=_button(row,"Press on/off",func():pass)
				press.toggle_mode=true
				press.toggled.connect(_test_joystick_toggled.bind(id,x,y))
			elif kind=="xpt2046":
				var touch:=_button(row,"Touch on/off",func():pass)
				touch.toggle_mode=true
				touch.toggled.connect(_test_touch_toggled.bind(id,x,y))
		elif entry.has("passive"):
			for reverse in [true,false]:
				_button(row,"−" if reverse else "+",_test_input.bind(id,true,reverse,{}))
			var field:=LineEdit.new();field.placeholder_text="Value ("+str(entry.passive.unit)+")";row.add_child(field)
			field.text_submitted.connect(_test_passive_input.bind(id))
			test_passive_fields[id]={"field":field,"model":entry.passive}
		elif kind in ["battery_adjustable","battery_generator","battery_generator_adjustable"]:
			var settings: Array=["wave"] if kind=="battery_generator" else ["voltage"] if kind=="battery_adjustable" else ["voltage","frequency","wave"]
			for setting in settings:
				var setting_row:=row if settings.size()==1 else HFlowContainer.new()
				if setting_row!=row:parent.add_child(setting_row)
				var setting_name: String={"voltage":"Voltage","frequency":"Frequency","wave":"Waveform"}[setting]
				for reverse in [true,false]:
					_button(setting_row,setting_name+(" −" if reverse else " +"),_test_source_input.bind(id,reverse,setting))
		else:
			_button(row,"−",func():_test_input(id,true,true))
			_button(row,"+",func():_test_input(id,true,false))

func _test_passive_input(raw: String,id: String) -> void:
	_test_input(id,true,false,{"passive_value":raw})

func _test_source_input(id: String,reverse: bool,setting: String) -> void:
	_test_input(id,true,reverse,{"source_adjust":setting})

func _test_axes_changed(_value: float,kind: String,id: String,x: HSlider,y: HSlider) -> void:
	match kind:
		"io_slider":_test_input(id,true,false,{"op":"move","x":x.value})
		"io_joystick":_test_input(id,true,false,{"op":"move","x":x.value,"y":y.value})
		"xpt2046":
			if test_touch_active.get(id,false):
				_test_input(id,true,false,{"op":"touch","x":x.value,"y":y.value,"pressed":true})

func _test_touch_toggled(pressed: bool,id: String,x: HSlider,y: HSlider) -> void:
	test_touch_active[id]=pressed
	if pressed:_test_input(id,true,false,{"op":"touch","x":x.value,"y":y.value,"pressed":true})
	else:_test_input(id,false,false,{"op":"release"})

func _test_joystick_toggled(pressed: bool,id: String,x: HSlider,y: HSlider) -> void:
	if pressed:_test_input(id,true,false,{"op":"press","pressed":true})
	else:
		_test_input(id,false,false,{"op":"release"})
		x.set_value_no_signal(.5)
		y.set_value_no_signal(.5)

# Match placed-world controls when a PCB fails: manual switches remain
# independent, while a failed or stale PCB output cannot energize a motor.
func _test_channels() -> Dictionary:
	var channels: Dictionary={}
	var pcb_ok: bool=bool(test_output.get("ok",true)) and str(test_output.get("error","")).is_empty()
	for channel in ["A","B"]:
		var voltage: float=float(test_output.get(channel,0.0)) if pcb_ok else 0.0
		channels[channel]=Model.energized(str(draft.get("drive",{}).get(channel,"manual")),bool(test_switches.get(channel,false)),voltage)
	return channels

func _process(delta: float) -> void:
	if page!="test" or not is_instance_valid(test_status):return
	if is_instance_valid(test_pcb):
		test_clock+=delta
		var steps:=0
		while test_clock>=.05 and steps<4:
			test_output=test_pcb.tick(.05)
			test_clock-=.05
			steps+=1
		if not test_passive_fields.is_empty():
			var states: Dictionary=test_pcb.input_states()
			for id in test_passive_fields:
				var item: Dictionary=test_passive_fields[id]
				if is_instance_valid(item.field) and not item.field.has_focus():item.field.text=preload("res://scripts/electronics/component_values/adjustable_passive.gd").display(item.model,states.get(id,{}))
	var battery:=test_parts.any(func(part):return part.type=="battery")
	var channels: Dictionary=_test_channels()
	test_view.preview_power(delta,channels,battery)
	var active_motors:=test_parts.filter(func(part):return part.type=="wheel" and battery and channels.get(part.get("motor_control",""),false)).size()
	active_motors+=test_view.joints.filter(func(joint):return joint.control!="" and battery and channels.get(joint.control,false)).size()
	test_status.text="Battery %s  ·  %d active motors  ·  PCB A %.2f V  ·  PCB B %.2f V"%["connected" if battery else "missing",active_motors,test_output.A,test_output.B]
	var error:=String(test_output.get("error",""))
	if not error.is_empty():test_status.text+="\n"+error

func _viewport_click(cell: Vector3i,index: int) -> void:
	if viewport_tool=="rotate":
		if index>=0:_rotate_part(index)
		return
	if viewport_tool=="select":
		# Keep staged inspector edits when changing selection or clicking
		# empty space. Leave invalid edits visible for correction.
		if not _commit_selected_changes():return
		if selected_part!=index:
			selected_part=index
			_editor()
		return
	# Placement is a fresh-part action, not a move of the previously selected
	# part. Deselect a clean selection before using the placement inspector.
	# Refuse a dirty selection rather than silently losing staged edits.
	if viewport_tool=="place" and selected_part>=0:
		var staged: Dictionary=_staged_draft()
		if staged.has("error") or staged.draft!=draft:
			notice.text="Apply pending changes to the selected part before placing a new part."
			return
		selected_part=-1
	if absi(cell.x)>6 or absi(cell.z)>6 or cell.y<0 or cell.y>6:return
	for occupied_index in draft.parts.size():
		var part: Dictionary=draft.parts[occupied_index]
		if viewport_tool=="move" and occupied_index==selected_part:continue
		if Vector3i(part.x,part.y,part.z)==cell:
			notice.text="Another part occupies that grid cell."
			return
	part_x.value=cell.x
	part_y.value=cell.y
	part_z.value=cell.z
	if viewport_tool=="place":
		_add_part()
	elif selected_part>=0 and selected_part<draft.parts.size():
		# Moving an existing part must apply the rest of the staged inspector
		# too (control and PCB pin mapping), just like selecting a new part.
		# _commit_selected_changes records one undoable edit for the whole move.
		if not _commit_selected_changes():return
		_editor()

func _rotate_part(index: int) -> void:
	if index<0 or index>=draft.parts.size():return
	if not _commit_selected_changes():return
	_track_edit()
	var part: Dictionary=draft.parts[index]
	var turns:=posmod(int(part.get("turns",0))+1,4)
	if turns==0:part.erase("turns")
	else:part.turns=turns
	selected_part=index
	_editor()

func _track_edit() -> void:
	undo_stack.append(draft.duplicate(true))
	if undo_stack.size()>40:undo_stack.pop_front()
	redo_stack.clear()

func _history(source: Array[Dictionary],target: Array[Dictionary]) -> void:
	var requested_redo: bool=is_same(source,redo_stack)
	var discarded_invalid:=false
	if page=="editor":
		var staged: Dictionary=_staged_draft()
		if staged.has("error"):
			discarded_invalid=true
		elif staged.draft!=draft:
			# Valid visible edits are one undoable transaction. An invalid
			# staged coordinate (e.g. an occupied cell) was never applied:
			# let Undo restore the previous successful action instead of
			# blocking Undo behind an impossible inspector change.
			if not _commit_selected_changes():discarded_invalid=true
			elif requested_redo:
				_editor("New edits replaced the redo history.")
				return
	if source.is_empty():
		if discarded_invalid:_editor("Unapplied invalid inspector edits were discarded.")
		return
	target.append(draft.duplicate(true))
	draft=source.pop_back()
	selected_part=-1
	_editor("Unapplied invalid inspector edits were discarded." if discarded_invalid else "")
func _mode(parent: Node,label_text: String,selected: String) -> OptionButton:
	_label(parent,"Control "+label_text)
	var choice:=OptionButton.new();parent.add_child(choice)
	choice.add_item("Hold");choice.add_item("Toggle")
	choice.select(1 if selected=="toggle" else 0)
	return choice

func _drive_mode(parent: Node,label_text: String,selected: String) -> OptionButton:
	_label(parent,"Drive "+label_text)
	var choice:=OptionButton.new();parent.add_child(choice)
	for value in ["Manual","PCB output","Both"]:choice.add_item(value)
	choice.select(["manual","pcb","both"].find(selected))
	choice.tooltip_text="Manual uses the physical switch. PCB output activates above 2.5 V. Both requires the switch AND the PCB output."
	return choice

func _axis(parent: Node,label_text: String) -> SpinBox:
	_label(parent,label_text)
	var axis:=SpinBox.new();axis.min_value=-6;axis.max_value=6;axis.step=1;axis.custom_minimum_size.x=72;parent.add_child(axis)
	return axis

func _reference_options() -> void:
	# Rebuilding the search palette must not silently switch an existing part
	# to the first PCB/nested blueprint in the user's library.
	if reference_kind in ["pcb","nested"] and part_ref.selected>=0:
		reference_cache[reference_kind]=str(part_ref.get_item_metadata(part_ref.selected))
	var kind:=str(part_kind.get_item_metadata(part_kind.selected)) if part_kind.selected>=0 else ""
	var desired_ref: String=str(reference_cache.get(kind,""))
	if desired_ref.is_empty() and selected_part>=0 and selected_part<draft.parts.size():
		var selected: Dictionary=draft.parts[selected_part]
		if str(selected.type)==kind:desired_ref=str(selected.get("ref",""))
	part_ref.clear()
	var library: Dictionary=profile.data.get("blueprints",{}) if kind=="pcb" else profile.data.get("inventions",{}) if kind=="nested" else {}
	var desired_index: int=-1
	for id in library:
		if kind=="pcb" and str(library[id].get("package",""))!="PCB":continue
		if kind=="nested" and str(id)==editing_id:continue
		part_ref.add_item(str(library[id].get("name",id)));part_ref.set_item_metadata(part_ref.item_count-1,str(id))
		if str(id)==desired_ref:desired_index=part_ref.item_count-1
	if desired_index>=0:part_ref.select(desired_index)
	part_ref.disabled=kind not in ["pcb","nested"]
	reference_kind=kind
	_update_property_visibility()
	_pin_options()

func _pin_options() -> void:
	# Read staged selector values before destroying the widgets. In particular,
	# typing in the part-search field must not reset a customized pin mapping.
	if not pin_mapping_ref.is_empty() and pin_choices.size()==4:
		var staged: Dictionary={}
		for role in ["power","ground","A","B"]:
			var old: OptionButton=pin_choices[role]
			if is_instance_valid(old) and old.selected>=0:
				staged[role]=int(old.get_item_metadata(old.selected))
		if staged.size()==4:pin_mapping_cache[pin_mapping_ref]=staged
	for child in pin_row.get_children():pin_row.remove_child(child);child.queue_free()
	pin_choices.clear()
	pin_mapping_ref=""
	if part_kind.selected<0 or str(part_kind.get_item_metadata(part_kind.selected))!="pcb" or part_ref.selected<0:return
	_label(pin_row,"PCB PIN MAPPING")
	var ref:=str(part_ref.get_item_metadata(part_ref.selected))
	var bp: Dictionary=profile.data.get("blueprints",{}).get(ref,{})
	if bp.is_empty():return
	var wanted_map: Dictionary=pin_mapping_cache.get(ref,{})
	if wanted_map.is_empty() and selected_part>=0 and selected_part<draft.parts.size():
		var selected: Dictionary=draft.parts[selected_part]
		if str(selected.type)=="pcb" and str(selected.get("ref",""))==ref:
			wanted_map=selected.get("pin_map",{})
	for role in ["power","ground","A","B"]:
		_label(pin_row,{"power":"5 V pin","ground":"Ground pin","A":"Output A","B":"Output B"}[role])
		var choice:=OptionButton.new()
		choice.fit_to_longest_item=false
		choice.custom_minimum_size.x=170
		pin_row.add_child(choice)
		pin_choices[role]=choice
		if role in ["A","B"]:choice.add_item("Unused");choice.set_item_metadata(0,-1)
		for index in bp.pins.size():
			choice.add_item(str(bp.pins[index].get("name","Pin "+str(index+1))))
			choice.set_item_metadata(choice.item_count-1,index)
		# Generic connector labels have no VCC/GND names. Start with
		# distinct supply pins instead of presenting a short-circuit map.
		if role=="ground" and bp.pins.size()>1:choice.select(1)
		var wanted: String={"power":"VCC","ground":"GND","A":"OUT_A","B":"OUT_B"}[role]
		for index in bp.pins.size():
			if str(bp.pins[index].get("name","")).to_upper()==wanted:choice.select(index+(1 if role in ["A","B"] else 0));break
		if wanted_map.has(role):
			for index in choice.item_count:
				if int(choice.get_item_metadata(index))==int(wanted_map[role]):
					choice.select(index)
					break
		# Rebuilt pin selectors must participate in the same live validation.
		if validation_refresh.is_valid():
			choice.item_selected.connect(func(_index: int):validation_refresh.call())
	pin_mapping_ref=ref

func _sync_fields() -> void:
	draft.name=name_field.text.strip_edges()
	draft.controls={"A":"toggle" if mode_a.selected==1 else "hold","B":"toggle" if mode_b.selected==1 else "hold"}
	draft.drive={"A":["manual","pcb","both"][drive_a.selected],"B":["manual","pcb","both"][drive_b.selected]}

func _add_part() -> void:
	if part_kind.selected<0:return
	var kind:=str(part_kind.get_item_metadata(part_kind.selected))
	var ref: String=str(part_ref.get_item_metadata(part_ref.selected)) if kind in ["pcb","nested"] and part_ref.selected>=0 else ""
	if kind in ["pcb","nested"] and ref.is_empty():
		notice.text="Save a compatible blueprint first."
		return
	# A cleared selector (or a deleted PCB pin) must never be turned into
	# connector zero or passed to get_item_metadata(-1) when adding a part.
	if kind=="pcb":
		for role in ["power","ground","A","B"]:
			var choice: OptionButton=pin_choices.get(role)
			if not is_instance_valid(choice) or choice.selected<0:
				notice.text="Configure PCB supply and output pins."
				return
	if draft.parts.size()>=Model.MAX_PARTS:
		notice.text="A design holds at most 32 parts."
		return
	for existing in draft.parts:
		if int(existing.x)==int(part_x.value) and int(existing.y)==int(part_y.value) and int(existing.z)==int(part_z.value):
			notice.text="Another part occupies that grid cell."
			return
	if selected_part>=0 and selected_part<draft.parts.size():
		var pending: Dictionary=_preview_selected_part()
		if pending.has("error"):
			notice.text=str(pending.error)
			return
		if pending.has("part") and pending.part!=draft.parts[selected_part]:
			# The part inspector doubles as the placement palette. Do not
			# silently discard staged edits just because Add was pressed.
			notice.text="Apply the selected part's changes first, or click empty grid space to deselect it before adding."
			return
	var staged: Dictionary=_staged_draft()
	if staged.has("error"):
		notice.text=str(staged.error)
		return
	var part: Dictionary={"type":kind,"x":int(part_x.value),"y":int(part_y.value),"z":int(part_z.value),"control":"" if part_control.selected==0 else "A" if part_control.selected==1 else "B","ref":ref}
	if kind=="pcb" and pin_choices.size()==4:
		part.pin_map={}
		for role in pin_choices:part.pin_map[role]=int(pin_choices[role].get_item_metadata(pin_choices[role].selected))
	_track_edit()
	draft=staged.draft
	draft.parts.append(part)
	placement_kind=kind
	placement_controls[kind]=part_control.selected
	# Keep Place and Add Part usable for consecutive placements. The new part
	# can still be inspected by selecting it on the canvas.
	selected_part=-1
	_editor()
func _apply_selected() -> void:
	if selected_part<0 or selected_part>=draft.parts.size() or part_kind.selected<0:return
	var before: Dictionary=draft.duplicate(true)
	if not _commit_selected_changes(true):return
	if before==draft:
		notice.text="Selected part already has those settings."
		return
	_editor("Changes applied.")

# Use the same inspector-to-model path for Apply, Save and Test. Previously
# Save/Test could silently discard pending coordinates, controls and PCB pins.
# Evaluate the visible inspector as a non-mutating draft. Save/Test feedback
# must agree with what the user sees before pressing Apply.
func _preview_selected_part(replace_type := false) -> Dictionary:
	if selected_part<0 or selected_part>=draft.parts.size() or not is_instance_valid(part_kind) or part_kind.selected<0:return {}
	var changed: Dictionary=draft.parts[selected_part].duplicate(true)
	var palette_kind:=str(part_kind.get_item_metadata(part_kind.selected))
	if replace_type:changed.type=palette_kind
	changed.x=int(part_x.value)
	changed.y=int(part_y.value)
	changed.z=int(part_z.value)
	changed.control="" if part_control.selected==0 else "A" if part_control.selected==1 else "B"
	# Browsing the placement palette alone must not replace a selected part.
	if replace_type or palette_kind==str(changed.type):
		if changed.type in ["pcb","nested"]:
			if part_ref.selected<0:return {"error":"Choose a blueprint for the selected part."}
			changed.ref=str(part_ref.get_item_metadata(part_ref.selected))
		else:changed.ref=""
		if changed.type=="pcb":
			if pin_choices.size()==4:
				changed.pin_map={}
				for role in pin_choices:
					var choice: OptionButton=pin_choices[role]
					if choice.selected<0:return {"error":"Configure PCB supply and output pins."}
					changed.pin_map[role]=int(choice.get_item_metadata(choice.selected))
		else:changed.erase("pin_map")
	return {"part":changed}

func _staged_draft(replace_type := false) -> Dictionary:
	var candidate: Dictionary=draft.duplicate(true)
	if page!="editor" or not is_instance_valid(name_field):return {"draft":candidate}
	candidate.name=name_field.text.strip_edges()
	candidate.controls={"A":"toggle" if mode_a.selected==1 else "hold","B":"toggle" if mode_b.selected==1 else "hold"}
	candidate.drive={"A":["manual","pcb","both"][drive_a.selected],"B":["manual","pcb","both"][drive_b.selected]}
	var preview: Dictionary=_preview_selected_part(replace_type)
	if preview.has("error"):return preview
	if preview.has("part"):candidate.parts[selected_part]=preview.part
	return {"draft":candidate}

func _commit_selected_changes(replace_type := false) -> bool:
	var staged: Dictionary=_staged_draft(replace_type)
	if staged.has("error"):
		notice.text=str(staged.error)
		return false
	var candidate: Dictionary=staged.draft
	if candidate==draft:return true
	if selected_part>=0 and selected_part<draft.parts.size():
		var changed: Dictionary=candidate.parts[selected_part]
		if changed!=draft.parts[selected_part]:
			for index in draft.parts.size():
				if index==selected_part:continue
				var other: Dictionary=candidate.parts[index]
				if int(other.x)==int(changed.x) and int(other.y)==int(changed.y) and int(other.z)==int(changed.z):
					notice.text="Another part occupies that grid cell."
					return false
	_track_edit()
	draft=candidate
	return true
func _duplicate_part(index: int) -> void:
	if index<0 or index>=draft.parts.size() or draft.parts.size()>=Model.MAX_PARTS:return
	if not _commit_selected_changes():return
	var original: Dictionary=draft.parts[index]
	var occupied: Dictionary={}
	for part in draft.parts:occupied[Vector3i(part.x,part.y,part.z)]=true
	var origin:=Vector3i(original.x,original.y,original.z)
	for offset in [Vector3i.RIGHT,Vector3i.BACK,Vector3i.LEFT,Vector3i.FORWARD,Vector3i.UP,Vector3i.DOWN]:
		var cell: Vector3i=origin+offset
		if absi(cell.x)>6 or absi(cell.z)>6 or cell.y<0 or cell.y>6 or occupied.has(cell):continue
		var duplicate: Dictionary=original.duplicate(true)
		duplicate.x=cell.x;duplicate.y=cell.y;duplicate.z=cell.z
		var candidate: Dictionary=draft.duplicate(true);candidate.parts.append(duplicate)
		var designs: Dictionary=profile.data.get("inventions",{}).duplicate(true)
		designs["inv:duplicate_check"]=candidate
		# Check nested footprints as well as the direct cells.
		if Model._expanded_check("inv:duplicate_check",designs,Vector3i.ZERO,0,{})!="":continue
		_track_edit();draft=candidate;selected_part=draft.parts.size()-1;_editor("Part duplicated.");return
	notice.text="No adjacent free cell. Move another part or place a new one."

func _remove_part(index: int) -> void:
	if index<0 or index>=draft.parts.size():return
	_track_edit()
	_sync_fields()
	draft.parts.remove_at(index)
	selected_part=-1
	_editor()

func _draft_error() -> String:
	if draft.get("version",1)==Precision.VERSION:return Precision.validate(draft)
	var designs: Dictionary=profile.data.get("inventions",{}).duplicate(true)
	var candidate: Dictionary=draft.duplicate(true)
	candidate.name=name_field.text.strip_edges()
	candidate.controls={"A":"toggle" if mode_a.selected==1 else "hold","B":"toggle" if mode_b.selected==1 else "hold"}
	candidate.drive={"A":["manual","pcb","both"][drive_a.selected],"B":["manual","pcb","both"][drive_b.selected]}
	if page=="editor":
		var staged: Dictionary=_preview_selected_part()
		if staged.has("error"):return str(staged.error)
		if staged.has("part"):candidate.parts[selected_part]=staged.part
	var frozen: Dictionary=Model.fabricated_dependencies(designs,profile.data.get("invention_copies",{}))
	var revised: bool=not editing_id.is_empty() and frozen.has(editing_id) and designs.get(editing_id,{})!=candidate
	var test_id: String="inv:draft" if editing_id.is_empty() or revised else editing_id
	designs[test_id]=candidate
	# Drafts may be assembled and tested incrementally. Physical connectivity
	# becomes mandatory when fabricating or placing the finished invention.
	return Model.validate(test_id,designs,profile.data.get("blueprints",{}))

func _save() -> void:
	if not pending_host_save.is_empty():notice.text="Waiting for host blueprint confirmation.";return
	if page!="precision" and not _commit_selected_changes():return
	var error:=_draft_error()
	if error!="":notice.text=error;return
	var revised: bool=editing_id!="" and Model.fabricated_dependencies(profile.data.get("inventions",{}),profile.data.get("invention_copies",{})).has(editing_id) and profile.data.get("inventions",{}).get(editing_id,{})!=draft
	var id: String="inv:"+Crypto.new().generate_random_bytes(12).hex_encode() if editing_id=="" or revised else editing_id
	var before: Dictionary=profile.data.duplicate(true)
	var candidate: Dictionary=before.duplicate(true)
	if not candidate.has("inventions"):candidate.inventions={}
	candidate.inventions[id]=draft.duplicate(true)
	if not preload("res://scripts/electronics_profile.gd").valid(candidate):notice.text="Invalid invention profile data";return
	if game.session.online:
		# Only host acknowledgement makes the new revision visible. Do not
		# fabricate against an optimistic, possibly rejected, local blueprint.
		# A local host processes a queued RPC synchronously. Install the
		# receipt ID before dispatch so an immediate acknowledgement is not lost.
		var operation_id:=Crypto.new().generate_random_bytes(16).hex_encode()
		pending_host_save=operation_id
		pending_host_revision=revised
		pending_saved_blueprint=id
		if page=="precision" and is_instance_valid(precision_editor):precision_editor.set_locked(true)
		var accepted: String=game.electronics_trade.authority.submit("metadata",[candidate],operation_id)
		if accepted.is_empty():
			if pending_host_save==operation_id:pending_host_save=""
			if is_instance_valid(precision_editor):precision_editor.set_locked(false)
			notice.text="Could not queue blueprint save; retry after reconnecting."
			return
		if pending_host_save==operation_id:
			notice.text="Saving blueprint on the host…"
			if validation_refresh.is_valid():validation_refresh.call()
		return
	profile.data=candidate
	if profile.save()!=OK:
		profile.data=before;notice.text="Could not save blueprint";return
	_focus_saved_blueprint(id)
	if page=="precision" and is_instance_valid(precision_editor):
		editing_id=id;precision_editor.mark_saved()
		notice.text="New revision saved. Existing copies keep their original design." if revised else "Blueprint saved."
		return
	_library();notice.text="New revision saved. Existing copies keep their original design." if revised else "Blueprint saved. Fabricate a copy to place it."

func _fabricate(id: String) -> void:
	var message: String=profile.fabricate_invention(id)
	_library();notice.text=message

func _place(id: String) -> void:
	var message: String=game.invention_world.request_place(id)
	notice.text=message

func _can_discard(id: String) -> String:
	if game.session.online:return "Discarding fabricated copies is unavailable in hosted sessions."
	if int(profile.data.get("invention_copies",{}).get(id,0))<1:return "There are no fabricated copies to discard."
	for item in game.invention_world.placed.values():
		if str(item.get("id",""))==id:return "Retrieve all placed copies of this invention first."
	return ""

func _finish_discard(id: String) -> String:
	var error: String=_can_discard(id)
	if not error.is_empty():return error
	var before: Dictionary=profile.data.duplicate(true)
	profile.data.invention_copies.erase(id)
	profile.data.get("invention_passive_settings",{}).erase(id)
	if profile.save()!=OK:
		profile.data=before
		return "Could not save the copy discard; no copies were removed."
	return ""

func _discard_copies(id: String) -> void:
	var error: String=_can_discard(id)
	if not error.is_empty():
		notice.text=error
		return
	var count: int=int(profile.data.invention_copies[id])
	var name: String=str(profile.data.get("inventions",{}).get(id,{}).get("name",id))
	copies_target=id
	var description: String="Permanently discard %d fabricated copies of %s? The saved blueprint will remain."%[count,name]
	if is_instance_valid(copies_prompt) and not copies_prompt.is_queued_for_deletion():
		copies_prompt.dialog_text=description
		copies_prompt.popup_centered()
		return
	var confirm:=ConfirmationDialog.new()
	copies_prompt=confirm
	confirm.title="Discard fabricated copies?"
	confirm.dialog_text=description
	add_child(confirm)
	confirm.confirmed.connect(func():
		var target: String=copies_target
		copies_target=""
		copies_prompt=null
		confirm.queue_free()
		if target.is_empty():return
		var result: String=_finish_discard(target)
		if result.is_empty():
			_library()
			notice.text="Fabricated copies discarded. You can now remove this blueprint."
		else:notice.text=result)
	# Reuse the hidden modal after cancel. Deleting and immediately reopening an
	# exclusive child produces a Godot window error before the next frame.
	confirm.canceled.connect(func():copies_target="";confirm.hide())
	confirm.popup_centered()

func _request_remove(id: String) -> void:
	if not profile.data.get("inventions",{}).has(id):return
	remove_target=id
	var description: String="Permanently remove %s? This cannot be undone."%str(profile.data.inventions[id].get("name",id))
	if is_instance_valid(remove_prompt) and not remove_prompt.is_queued_for_deletion():
		remove_prompt.dialog_text=description
		remove_prompt.popup_centered()
		return
	var prompt:=ConfirmationDialog.new()
	remove_prompt=prompt
	prompt.title="Remove invention blueprint?"
	prompt.dialog_text=description
	add_child(prompt)
	prompt.confirmed.connect(func():
		var target: String=remove_target
		remove_target=""
		remove_prompt=null
		prompt.queue_free()
		if not target.is_empty():_remove(target))
	prompt.canceled.connect(func():remove_target="";prompt.hide())
	prompt.popup_centered()

func _remove(id: String) -> void:
	var before: Dictionary=profile.data.duplicate(true)
	if int(profile.data.get("invention_copies",{}).get(id,0))>0:
		notice.text="Use or clear fabricated copies before removing this blueprint.";return
	for other in profile.data.get("inventions",{}):
		if other==id:continue
		for part in profile.data.inventions[other].parts:
			if part.type=="nested" and part.ref==id:
				notice.text="Another blueprint includes this design.";return
	profile.data.inventions.erase(id)
	if profile.save()!=OK:profile.data=before;notice.text="Could not remove blueprint";return
	_library()
