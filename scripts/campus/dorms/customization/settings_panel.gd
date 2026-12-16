extends PanelContainer
signal dismissed
signal edit_layout_requested
signal setting_requested(op: String,value: Variant)

const UI = preload("res://scripts/ui/design_system/widgets.gd")
const T = preload("res://scripts/ui/design_system/tokens.gd")
const Dorm = preload("res://scripts/campus/dorms/authority/persistent_dorm.gd")
const Layout = preload("res://scripts/campus/dorms/world/dorm_layout.gd")
const POLICIES := ["Private","Invited","Open"]

var access: OptionButton
var door: CheckButton
var room_size: Label
var upgrade: Button
var balance: Label
var notice: Label
var layout: Button
var current_tier := 0
var current_policy := "Private"
var funds := 0
var pending := false
var confirming := false

func _ready() -> void:
	add_theme_stylebox_override("panel",T.surface(Color("122931"),Color("607e7e"),18))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation",12)
	add_child(column)
	var header := HBoxContainer.new()
	column.add_child(header)
	header.add_child(UI.text("Dorm settings","TitleLabel"))
	header.add_child(UI.action("Close","close",func():dismissed.emit()))
	var privacy := _section(column,"Visitors")
	var access_row := HBoxContainer.new()
	privacy.add_child(access_row)
	access_row.add_child(UI.text("Who can enter"))
	access = OptionButton.new()
	for label in ["Only me","Invited players","Anyone"]:access.add_item(label)
	access_row.add_child(access)
	access.item_selected.connect(func(index):setting_requested.emit("policy",POLICIES[index]))
	door = CheckButton.new()
	door.text = "Let permitted visitors open the door"
	door.toggled.connect(func(on):setting_requested.emit("guest_door",on))
	privacy.add_child(door)
	var expand := _section(column,"Room size")
	room_size = UI.text("","MutedLabel")
	expand.add_child(room_size)
	var purchase := HBoxContainer.new()
	expand.add_child(purchase)
	balance = UI.text("","MutedLabel")
	balance.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	purchase.add_child(balance)
	upgrade = UI.action("Expand","plus",_confirm_upgrade,true)
	purchase.add_child(upgrade)
	layout = UI.action("Edit layout","palette",func():edit_layout_requested.emit())
	column.add_child(layout)
	notice = UI.text("","MutedLabel")
	column.add_child(notice)

func _section(parent: VBoxContainer,title: String) -> VBoxContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel",T.surface(Color("19363d"),Color("35595e"),12))
	parent.add_child(card)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation",8)
	card.add_child(content)
	content.add_child(UI.text(title,"SubtitleLabel"))
	return content

func show_profile(profile: Dictionary,message := "") -> void:
	var dorm: Dictionary = profile.get("dorm",{})
	funds = int(profile.get("dollars",0))
	current_tier = int(dorm.get("expansion",0))
	current_policy = str(dorm.get("policy","Private"))
	access.select(maxi(0,POLICIES.find(current_policy)))
	door.set_pressed_no_signal(bool(dorm.get("guest_door_unlocked",true)))
	pending = false
	confirming = false
	notice.text = message
	_sync_controls()

func set_waiting() -> void:
	pending = true
	confirming = false
	notice.text = "Saving…"
	_sync_controls()

func _sync_controls() -> void:
	access.disabled = pending
	door.disabled = pending or current_policy == "Private"
	layout.disabled = pending
	balance.text = "Balance  $%d" % funds
	room_size.text = "%.1f × %.1f m   ·   %d / %d upgrades" % [Layout.ROOM_WIDTH+Layout.extra_width(current_tier),Layout.ROOM_DEPTH,current_tier,Dorm.EXPANSION_PRICES.size()]
	var complete := current_tier >= Dorm.EXPANSION_PRICES.size()
	upgrade.disabled = pending or complete or funds < Dorm.EXPANSION_PRICES[mini(current_tier,Dorm.EXPANSION_PRICES.size()-1)]
	if complete:
		upgrade.text = "Fully expanded"
	else:
		upgrade.text = ("%s  $%d" % ["Confirm" if confirming else "Expand",Dorm.EXPANSION_PRICES[current_tier]])
		if upgrade.disabled and not pending and notice.text.is_empty():notice.text = "You need more money for the next expansion."

func _confirm_upgrade() -> void:
	if confirming:
		setting_requested.emit("expand",null)
	else:
		confirming = true
		notice.text = "Adds %.1f m of width. Confirm to buy the upgrade." % Layout.EXPANSION_WIDTH
		_sync_controls()
