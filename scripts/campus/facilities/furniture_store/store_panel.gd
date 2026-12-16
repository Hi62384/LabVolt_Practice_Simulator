extends PanelContainer
signal close_requested
signal purchase_requested(sku: String, quantity: int)
const Catalog = preload("res://scripts/campus/facilities/furniture_store/catalog.gd")
const Model = preload("res://scripts/campus/facilities/furniture_store/product_model.gd")
const Art = preload("res://scripts/campus/facilities/furniture_store/product_art.gd")
const Rules = preload("res://scripts/campus/dorms/customization/placement_rules.gd")
var profile := {}
var economy := {}
var pending := false
var confirming := false
var selected_sku := ""
var built := false
var category: OptionButton
var search: LineEdit
var sorting: OptionButton
var ownership: OptionButton
var grid: GridContainer
var results_label: Label
var balance: Label
var title_label: Label
var description: Label
var finishes: OptionButton
var finish_skus: Array[String] = []
var finish_chips := {}
var price_label: Label
var status: Label
var qty: SpinBox
var buy: Button
var preview_root: Node3D
var preview_camera: Camera3D
var preview_mesh: Node3D
var selected_row := {}

func open_profile(snapshot: Dictionary, display: Dictionary) -> void:
	profile=snapshot.duplicate(true)
	economy=display.duplicate(true)
	if not built: _build()
	confirming=false
	if not pending: status.text="Purchased furniture is delivered to your dorm decoration catalog."
	show()
	_refresh()

func reset_session() -> void:
	pending=false
	confirming=false
	profile={}
	economy={}
	hide()

func _label(parent: Node, value: String, variation := "") -> Label:
	var node := Label.new()
	node.text=value
	if not variation.is_empty(): node.theme_type_variation=variation
	parent.add_child(node)
	return node

func _button(parent: Node, value: String, action: Callable) -> Button:
	var node := Button.new()
	node.text=value
	node.pressed.connect(action)
	parent.add_child(node)
	return node

func _build() -> void:
	built=true
	var skin := preload("res://scripts/ui/design_system/tokens.gd").surface(Color("142628"),Color("506760"),0)
	add_theme_stylebox_override("panel",skin)
	var outer := MarginContainer.new()
	add_child(outer)
	for edge in ["left","top","right","bottom"]: outer.add_theme_constant_override("margin_"+edge,24)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation",12)
	outer.add_child(column)
	var header := HBoxContainer.new()
	column.add_child(header)
	var brand := VBoxContainer.new()
	brand.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	header.add_child(brand)
	_label(brand,"Harbor Home","TitleLabel").add_theme_font_size_override("font_size",30)
	balance=_label(header,"","MutedLabel")
	_button(header,"Close  [Esc]",func(): close_requested.emit())
	var filters := HBoxContainer.new()
	column.add_child(filters)
	category=OptionButton.new()
	category.add_item("All categories")
	for item in Catalog.CATEGORIES: category.add_item(item)
	filters.add_child(category)
	search=LineEdit.new()
	search.placeholder_text="Search furniture…"
	search.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	filters.add_child(search)
	sorting=OptionButton.new()
	for item in ["Featured","Price: low to high","Price: high to low","Name A–Z"]: sorting.add_item(item)
	filters.add_child(sorting)
	ownership=OptionButton.new()
	for item in ["All items","Owned only","Not owned"]: ownership.add_item(item)
	filters.add_child(ownership)
	results_label=_label(column,"","MutedLabel")
	var body := HBoxContainer.new()
	body.size_flags_vertical=Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation",18)
	column.add_child(body)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	body.add_child(scroll)
	grid=GridContainer.new()
	grid.columns=2
	grid.add_theme_constant_override("h_separation",10)
	grid.add_theme_constant_override("v_separation",10)
	grid.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	scroll.add_child(grid)
	var detail := PanelContainer.new()
	detail.custom_minimum_size.x=300
	detail.theme_type_variation="CardPanel"
	body.add_child(detail)
	var detail_margin := MarginContainer.new()
	for edge in ["left","top","right","bottom"]: detail_margin.add_theme_constant_override("margin_"+edge,14)
	detail.add_child(detail_margin)
	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation",10)
	detail_margin.add_child(info)
	title_label=_label(info,"Select furniture","TitleLabel")
	title_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	title_label.custom_minimum_size.x=260
	var preview_scroll := ScrollContainer.new()
	preview_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	preview_scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	preview_scroll.custom_minimum_size.y=80
	info.add_child(preview_scroll)
	var preview_info := VBoxContainer.new()
	preview_info.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	preview_info.add_theme_constant_override("separation",8)
	preview_scroll.add_child(preview_info)
	var stage := SubViewportContainer.new()
	stage.stretch=true
	stage.custom_minimum_size=Vector2(250,215)
	preview_info.add_child(stage)
	var viewport := SubViewport.new()
	viewport.own_world_3d=true
	viewport.render_target_update_mode=SubViewport.UPDATE_WHEN_VISIBLE
	stage.add_child(viewport)
	preview_root=Node3D.new()
	viewport.add_child(preview_root)
	var environment := WorldEnvironment.new()
	environment.environment=Environment.new()
	environment.environment.background_mode=Environment.BG_COLOR
	environment.environment.background_color=Color("dfded4")
	environment.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color=Color("eee8db")
	environment.environment.ambient_light_energy=.8
	preview_root.add_child(environment)
	var light := DirectionalLight3D.new()
	light.rotation_degrees=Vector3(-48,-35,0)
	light.light_energy=1.25
	preview_root.add_child(light)
	Model.box(preview_root,Vector3(0,-.05,0),Vector3(8,.10,8),"c9c4b7")
	preview_camera=Camera3D.new()
	preview_camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	preview_root.add_child(preview_camera)
	preview_camera.position=Vector3(3,2.5,4)
	preview_camera.look_at(Vector3(0,.6,0))
	preview_camera.current=true
	var rotate := HBoxContainer.new()
	preview_info.add_child(rotate)
	_button(rotate,"↶ Rotate",func(): _rotate(-PI/4))
	_button(rotate,"Rotate ↷",func(): _rotate(PI/4))
	description=_label(preview_info,"","MutedLabel")
	description.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	var finish_row := HBoxContainer.new()
	preview_info.add_child(finish_row)
	_label(finish_row,"Finish","MutedLabel")
	finishes = OptionButton.new()
	finishes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	finishes.fit_to_longest_item = false
	finishes.clip_text = true
	finish_row.add_child(finishes)
	finishes.item_selected.connect(func(index):
		selected_sku = finish_skus[index]
		_show_selection()
		for card in grid.get_children():
			if card is Button:
				card.theme_type_variation = "PrimaryButton" if card.get_meta("sku","") == selected_sku else "Button")
	var row := HBoxContainer.new()
	info.add_child(row)
	_label(row,"Quantity")
	qty=SpinBox.new()
	qty.min_value=1
	qty.max_value=Catalog.MAX_ORDER
	qty.step=1
	qty.value=1
	qty.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	row.add_child(qty)
	price_label=_label(info,"","TitleLabel")
	buy=_button(info,"Buy furniture",_checkout)
	buy.theme_type_variation="PrimaryButton"
	buy.custom_minimum_size.y=44
	status=_label(column,"","MutedLabel")
	status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	for selector in [category,sorting,ownership]: selector.item_selected.connect(func(_index: int): _refresh())
	search.text_changed.connect(func(_text: String): _refresh())
	qty.value_changed.connect(func(_value: float):
		confirming=false
		_update_checkout())
	resized.connect(_layout)
	_layout()

func _layout() -> void:
	if is_instance_valid(grid): grid.columns=1 if size.x<820 else 2 if size.x < 1360 else 3

func _owned() -> Dictionary:
	return profile.get("dorm",{}).get("furnishings",{})

func _refresh() -> void:
	if not built: return
	var owned := _owned()
	var category_filter := "" if category.selected==0 else category.get_item_text(category.selected)
	var rows := Catalog.browse(category_filter,search.text)
	if ownership.selected==1: rows=rows.filter(func(row: Dictionary): return int(owned.get(row.sku,0))>0)
	elif ownership.selected==2: rows=rows.filter(func(row: Dictionary): return int(owned.get(row.sku,0))==0)
	match sorting.selected:
		1: rows.sort_custom(func(a: Dictionary,b: Dictionary): return int(a.price)<int(b.price))
		2: rows.sort_custom(func(a: Dictionary,b: Dictionary): return int(a.price)>int(b.price))
		3: rows.sort_custom(func(a: Dictionary,b: Dictionary): return str(a.name).naturalnocasecmp_to(str(b.name))<0)
	balance.text="Playtest purchases free" if economy.get("unlimited_purchases",false) else "Balance: $%s" % str(profile.get("dollars",0))
	results_label.text="%d products   ·   %d / %d owned" % [rows.size(),Catalog.total(owned),Catalog.MAX_OWNED]
	for child in grid.get_children():
		grid.remove_child(child)
		child.queue_free()
	if not rows.any(func(row: Dictionary): return str(row.sku)==selected_sku):
		selected_sku="" if rows.is_empty() else str(rows[0].sku)
	for row in rows:
		var card := Button.new()
		card.custom_minimum_size=Vector2(144,136)
		card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		card.alignment=HORIZONTAL_ALIGNMENT_CENTER
		card.icon_alignment=HORIZONTAL_ALIGNMENT_CENTER
		card.vertical_icon_alignment=VERTICAL_ALIGNMENT_TOP
		card.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
		card.add_theme_font_size_override("font_size",14)
		card.set_meta("sku",row.sku)
		card.clip_text=true
		card.icon=Art.texture(str(row.sku))
		card.expand_icon=true
		card.add_theme_constant_override("icon_max_width",105)
		card.text="%s\n$%d  ·  Owned %d" % [row.name,row.price,int(owned.get(row.sku,0))]
		card.tooltip_text=str(row.name)
		card.theme_type_variation="PrimaryButton" if str(row.sku)==selected_sku else "Button"
		grid.add_child(card)
		card.pressed.connect(_select.bind(str(row.sku)))
	if rows.is_empty(): _label(grid,"No matching furniture. Try another category or search.")
	_show_selection()

func _select(sku: String) -> void:
	if pending: return
	selected_sku=sku
	confirming=false
	qty.set_value_no_signal(1)
	_refresh()

func _show_selection() -> void:
	selected_row=Catalog.product(selected_sku)
	if is_instance_valid(preview_mesh):
		preview_root.remove_child(preview_mesh)
		preview_mesh.queue_free()
		preview_mesh=null
	if selected_row.is_empty():
		title_label.text="Select furniture"
		description.text="Choose a product to inspect its finish and size."
	else:
		title_label.text=str(selected_row.name)
		var footprint: Vector2=Rules.FOOTPRINTS[selected_row.kind]
		description.text="%s · %.2f × %.2f m\nOwned: %d  |  Delivered to dorm" % [selected_row.category,footprint.x,footprint.y,int(_owned().get(selected_sku,0))]
		preview_mesh=Model.make(selected_sku)
		preview_root.add_child(preview_mesh)
		var span := maxf(footprint.x,footprint.y)
		preview_camera.size=maxf(2.3,span*1.65)
		if selected_row.kind in ["wardrobe","bookcase","floor_lamp","standing_mirror","arc_lamp"]:preview_camera.size=maxf(2.75,preview_camera.size)
		preview_camera.look_at(Vector3(0,.65 if selected_row.kind in ["wardrobe","bookcase","floor_lamp","standing_mirror","arc_lamp"] else .4,0))
	_refresh_finishes()
	confirming=false
	_update_checkout()

func _refresh_finishes() -> void:
	finishes.clear()
	finish_skus.clear()
	if selected_row.is_empty():
		finishes.disabled = true
		return
	for sku in Catalog.ITEMS:
		var variant: Dictionary = Catalog.ITEMS[sku]
		if variant.kind != selected_row.kind:
			continue
		finish_skus.append(sku)
		if not finish_chips.has(sku):
			var image := Image.create_empty(32,16,false,Image.FORMAT_RGB8)
			image.fill(Color(variant.base))
			image.fill_rect(Rect2i(16,0,16,16),Color(variant.accent))
			finish_chips[sku] = ImageTexture.create_from_image(image)
		finishes.add_icon_item(finish_chips[sku],variant.name)
	finishes.select(finish_skus.find(selected_sku))
	finishes.disabled = pending or finish_skus.size() < 2

func _rotate(angle: float) -> void:
	if is_instance_valid(preview_mesh): preview_mesh.rotate_y(angle)

func _order_limit() -> int:
	var owned := _owned()
	return maxi(0,mini(Catalog.MAX_ORDER,mini(Catalog.MAX_PER_SKU-int(owned.get(selected_sku,0)),Catalog.MAX_OWNED-Catalog.total(owned))))

func _update_checkout() -> void:
	if not built: return
	var limit := _order_limit()
	qty.max_value=maxi(1,limit)
	finishes.disabled=pending or finish_skus.size()<2
	qty.editable=not pending and not selected_row.is_empty() and limit>0
	var cost := int(selected_row.get("price",0))*int(qty.value)
	var free: bool=economy.get("unlimited_purchases",false)
	price_label.text="Total: $0  (catalog $%d)" % cost if free else "Total: $%d" % cost
	var enough := free or int(profile.get("dollars",0))>=cost
	buy.disabled=pending or selected_row.is_empty() or limit<1 or not enough or not economy.get("ok",false)
	if pending: buy.text="Saving purchase…"
	elif selected_row.is_empty(): buy.text="Select an item"
	elif limit<1: buy.text="Furniture capacity reached"
	elif not economy.get("ok",false): buy.text="Waiting for inventory"
	elif not enough: buy.text="Insufficient funds"
	elif confirming: buy.text="Confirm purchase"
	else: buy.text="Buy furniture"

func _checkout() -> void:
	if buy.disabled: return
	if not confirming:
		confirming=true
		status.text="Confirm %d × %s. Furniture will be sent to your dorm." % [int(qty.value),selected_row.name]
		_update_checkout()
		return
	confirming=false
	pending=true
	status.text="Waiting for purchase confirmation…"
	_update_checkout()
	purchase_requested.emit(selected_sku,int(qty.value))

func accept_result(result: Dictionary, snapshot: Dictionary, display: Dictionary) -> void:
	pending=false
	confirming=false
	profile=snapshot.duplicate(true)
	economy=display.duplicate(true)
	if not built: return
	qty.set_value_no_signal(1)
	status.text="Purchase saved. Open Dorm Settings → Edit layout to place it." if result.get("ok",false) else "Purchase rejected: "+str(result.get("error","Inventory unavailable"))
	_refresh()
