extends CanvasLayer

const Catalog = preload("res://scripts/campus/dorms/customization/furniture_catalog.gd")
const Widgets = preload("res://scripts/ui/design_system/widgets.gd")
const ShopTheme = preload("res://scripts/ui/design_system/theme.gd")
const Economy = preload("res://scripts/economy/temporary_playtest/policy.gd")

var game: Node
var status: Label
var balance: Label
var close_button: Button
var buttons := {}
var request_id := ""

func configure(owner_game: Node) -> void:
	game = owner_game
	layer = 12
	hide()
	game.electronics_trade.authority.operation_result.connect(_operation_result)
	game.session.leaving.connect(_reset)
	game.session.restarted.connect(_reset)

	var shade := ColorRect.new()
	shade.color = Color(0.03, 0.06, 0.08, 0.68)
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	shade.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var frame := PanelContainer.new()
	frame.theme = ShopTheme.create()
	frame.custom_minimum_size.x = 570
	center.add_child(frame)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	frame.add_child(body)

	var header := Widgets.header("Furniture Shop", "Place your purchases from the Decorate panel in your dorm.", close)
	body.add_child(header)
	close_button = header.get_child(0).get_child(1) as Button
	balance = Widgets.text("", "MutedLabel")
	body.add_child(balance)
	for sku in Catalog.ITEMS:
		var product: Dictionary = Catalog.ITEMS[sku]
		var card := PanelContainer.new()
		card.theme_type_variation = "CardPanel"
		body.add_child(card)
		var row := HBoxContainer.new()
		card.add_child(row)
		var copy := VBoxContainer.new()
		copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		copy.add_theme_constant_override("separation", 4)
		row.add_child(copy)
		copy.add_child(Widgets.text(product.name, "SubtitleLabel"))
		copy.add_child(Widgets.text(product.description, "MutedLabel"))
		var button := Widgets.action("Buy", "cart", _purchase.bind(sku), true)
		button.custom_minimum_size.x = 122
		button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(button)
		buttons[sku] = button
	status = Widgets.text("", "MutedLabel")
	status.custom_minimum_size.y = 24
	body.add_child(status)

func open() -> void:
	status.text = "" if request_id.is_empty() else "Confirming purchase…"
	_refresh()
	show()
	close_button.grab_focus()
	game.release_mouse()

func close() -> bool:
	if not visible:
		return false
	hide()
	game.capture()
	return true

func _reset() -> void:
	request_id = ""
	hide()

func _refresh() -> void:
	var profile: RefCounted = game.electronics.profile
	var dorm: Dictionary = profile.data.get("dorm", {})
	var economy: Dictionary = profile.get_meta("economy_display", {}) if game.session.online else Economy.display_snapshot(true)
	var unlimited := bool(economy.get("unlimited_purchases", false))
	balance.text = "Playtest purchases are free" if unlimited else "Balance  $%d" % int(profile.data.get("dollars", 0))
	for sku in buttons:
		var button: Button = buttons[sku]
		var owned: bool = sku in dorm.get("owned_furniture", [])
		var price: int = Catalog.ITEMS[sku].price
		button.text = "Owned" if owned else ("Buy" if unlimited else "Buy  $%d" % price)
		button.tooltip_text = button.text
		button.disabled = owned or dorm.is_empty() or not request_id.is_empty()
	if dorm.is_empty():
		status.text = "Your dorm is not available yet."

func _purchase(sku: String) -> void:
	if not visible or not request_id.is_empty() or buttons[sku].disabled:
		return
	if not game.shop_room.near_furniture_counter(game.player.global_position):
		status.text = "Move closer to the Furniture Shop counter."
		return
	if game.session.online:
		var authority: Node = game.electronics_trade.authority
		if not authority.bound or authority.inventory_conflict:
			status.text = "The host inventory is not ready."
			return
		request_id = Crypto.new().generate_random_bytes(16).hex_encode()
		status.text = "Confirming purchase…"
		_refresh()
		if authority.submit("buy_furniture", [sku], request_id) == "":
			request_id = ""
			status.text = "The purchase could not be sent."
			_refresh()
		return
	var message: String = game.electronics.profile.buy_furniture(sku)
	status.text = message
	_refresh()

func _operation_result(operation: String, result: Dictionary) -> void:
	if operation != "buy_furniture" or request_id.is_empty() or result.get("request_id", "") != request_id:
		return
	request_id = ""
	status.text = result.get("message", "Furniture added to your dorm.") if result.get("ok", false) else result.get("error", "Purchase failed.")
	_refresh()
