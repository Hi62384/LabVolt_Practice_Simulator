extends SceneTree
const Equipment=preload("res://scripts/campus/items/equipment_configuration.gd")
const Profile=preload("res://scripts/electronics_profile.gd")
const Dorm=preload("res://scripts/campus/dorms/authority/persistent_dorm.gd")
const Transfer=preload("res://scripts/ui/personal_inventory/discard_transfer.gd")

func _initialize() -> void:call_deferred("run")

func _intent(profile: Dictionary, action: Dictionary) -> Dictionary:
	# Saved JSON numbers are floats; the real cabinet client sends an int.
	action.revision=int(profile.dorm.revision)
	return Dorm.apply_intent(profile,profile.dorm.owner,action)

func _choose(reader: Node, id: String) -> void:
	var selector: OptionButton=reader.calculator_selector
	for index in selector.item_count:
		if selector.get_item_metadata(index)==id:
			selector.select(index)
			selector.item_selected.emit(index)
			assert(reader.mounted_calculator_id==id)
			return
	assert(false,"Calculator missing from selector: "+id)

func run() -> void:
	create_timer(75.0).timeout.connect(func():quit(1))
	# Test inventory transactions with actual saved profiles, including two
	# customized copies of the same model and one different legacy model.
	var profile := Profile.new()
	profile.open("multi-calculator-regression")
	var options := Equipment.defaults(Equipment.CALCULATOR)
	var other_options := options.duplicate(true)
	other_options.appearance.shell=1
	for configuration in [options,other_options]:
		var purchase := profile.buy_study_tool("calculator",6,configuration)
		assert(profile.operation_succeeded,purchase)
	var first: String=profile.data.dorm.calculator_options.keys()[0]
	var second: String=profile.data.dorm.calculator_options.keys()[1]
	assert(first!=second)
	options=profile.data.dorm.calculator_options[first].duplicate(true)
	other_options=profile.data.dorm.calculator_options[second].duplicate(true)
	assert(options!=other_options)
	var purchase := profile.buy_study_tool("calculator_financial",6)
	assert(profile.operation_succeeded,purchase)
	assert(first in profile.data.dorm.carry_items and second in profile.data.dorm.carry_items and "calculator_financial" in profile.data.dorm.carry_items)
	assert(Profile.valid(JSON.parse_string(JSON.stringify(profile.data))))
	var loaded := Profile.new()
	loaded.open("multi-calculator-regression")
	assert(loaded.data.dorm.carry_items==profile.data.dorm.carry_items)
	# JSON changes numeric types and can round floating-point body dimensions.
	# Compare the canonical equipment configuration, then verify that subsequent
	# transfers preserve the actual saved configuration of each individual copy.
	for key in [first,second]:
		var canonical := Equipment.quote(Equipment.CALCULATOR,0,loaded.data.dorm.calculator_options[key],true)
		assert(not canonical.is_empty(),"Saved calculator configuration is invalid")
		assert(Profile.same(canonical.configuration,profile.data.dorm.calculator_options[key]),"Saved calculator configuration changed")
	options=loaded.data.dorm.calculator_options[first].duplicate(true)
	other_options=loaded.data.dorm.calculator_options[second].duplicate(true)
	var working: Dictionary=loaded.data
	var stored := _intent(working,{"op":"carry_item","item":second,"carry":false})
	assert(stored.ok,str(stored.get("error","Store operation failed")))
	var retrieved := _intent(stored.profile,{"op":"carry_item","item":second,"carry":true})
	assert(retrieved.ok,str(retrieved.get("error","Retrieve operation failed")))
	assert(first in retrieved.profile.dorm.carry_items and second in retrieved.profile.dorm.carry_items)
	var world_drop := Dorm.move_world_supply(retrieved.profile,second,false)
	assert(world_drop.ok,str(world_drop.get("error","World drop failed")))
	var world_pickup := Dorm.move_world_supply(world_drop.profile,second,true,other_options)
	assert(world_pickup.ok,str(world_pickup.get("error","World pickup failed")))
	assert(first in world_pickup.profile.dorm.carry_items and second in world_pickup.profile.dorm.carry_items)
	var discarded := Transfer.take(world_pickup.profile,{"location":"hotbar","item":{"kind":"supply","id":second}},{})
	assert(discarded.ok,str(discarded.get("error","Discard failed")))
	var received := Transfer.give(discarded.profile,discarded.parcel,6)
	assert(received.ok,str(received.get("error","Transfer failed")))
	assert(Profile.same(discarded.parcel.calculator_options[second],other_options),"Discard lost the selected calculator configuration")
	assert(Profile.same(received.profile.dorm.calculator_options[first],options),"Transfer changed the calculator that remained in the hotbar")
	assert(Profile.same(received.profile.dorm.calculator_options[second],other_options),"Transfer changed the returned calculator")
	assert(first in received.profile.dorm.carry_items and second in received.profile.dorm.carry_items)
	var bag_profile: Dictionary=received.profile.duplicate(true)
	var bag := "a".repeat(24)
	bag_profile.dorm.backpacks={bag:{"size":"backpack_small","location":"back","items":[]}}
	var packed := _intent(bag_profile,{"op":"bag_pack","bag":bag,"item":{"kind":"supply","id":second}})
	assert(packed.ok,str(packed.get("error","Pack failed")))
	assert(second not in packed.profile.dorm.carry_items)
	var unpacked := _intent(packed.profile,{"op":"bag_unpack","bag":bag,"slot":0})
	assert(unpacked.ok,str(unpacked.get("error","Unpack failed")))
	assert(second in unpacked.profile.dorm.carry_items and first in unpacked.profile.dorm.carry_items)
	assert(Profile.same(unpacked.profile.dorm.calculator_options[first],options) and Profile.same(unpacked.profile.dorm.calculator_options[second],other_options),"Packing or unpacking changed a calculator")
	print("MULTI_CALCULATOR_INVENTORY_PASS")
	var duplicate: Dictionary=unpacked.profile.duplicate(true)
	duplicate.dorm.carry_items.append(first)
	assert(not Profile.valid(duplicate))
	var full: Dictionary=unpacked.profile.dorm.duplicate(true)
	full.supply_counts["notebook"]=1
	full.supply_counts["calculator"]=1
	full.carry_items=[first,second,"calculator_financial","notebook","pencil_case","calculator"]
	assert(Dorm.valid(full,unpacked.profile.inventory,unpacked.profile.get("component_instances",{})),"Six distinct hotbar entries should be valid")
	assert(Dorm.receive_purchase(full,"supply","calculator_basic",6)!="hotbar" and full.carry_items.size()==6,"A seventh item must not enter the hotbar")

	# Exercise the real reader, hotbar, and selector against an actual game scene.
	var game: Node=load("res://scenes/Main.tscn").instantiate()
	root.add_child(game)
	for frame in 5:await process_frame
	var routes: Array=game.front.body.find_children("*","Button",true,false).filter(func(button):return button.text=="Singleplayer")
	assert(routes.size()==1)
	routes[0].pressed.emit()
	await process_frame
	var play: Array=game.front.body.find_children("*","Button",true,false).filter(func(button):return button.text=="Play")
	assert(play.size()==1)
	play[0].pressed.emit()
	for frame in 5:await process_frame
	var dorm: Dictionary=game.electronics.profile.data.dorm
	dorm.supply_counts={"notebook":1,first:1,second:1,"calculator_financial":1}
	dorm.calculator_options={first:options,second:other_options}
	dorm.carry_items=["notebook",first,second,"calculator_financial"]
	game.hotbar._sync_dorm_items()
	assert(game.hotbar.calculator_slots().size()==3)
	game.electronics.open("notes",1)
	await game.electronics.open_notebook()
	var reader: Node=game.paper_ui
	assert(reader.reading and reader.calculator_selector.visible and reader.calculator_selector.item_count==3)
	assert(reader.calculator_selector.get_item_text(0)!=reader.calculator_selector.get_item_text(1))
	for frame in 3:await process_frame
	var toolbar: Control=reader.calculator_selector.get_parent().get_parent()
	var toolbar_height: float=toolbar.size.y
	var workspace_size: Vector2=reader.workspace_view.size
	var selector_size: Vector2=reader.calculator_selector.size
	assert(selector_size.y<=64.0 and selector_size.x<=181.0,"Calculator selector expanded the toolbar")
	assert(reader.save_status.autowrap_mode==TextServer.AUTOWRAP_OFF,"Autosaved must not wrap vertically")
	var original_page: Control=reader.page_view
	_choose(reader,first)
	assert(Profile.same(reader.calculator_widget.equipment_options,options),"Wrong configuration for first calculator")
	reader.calculator_widget.display.text="12"
	reader.calculator_widget.memory=12.0
	reader.calculator_widget.pending_number=7.0
	reader.calculator_widget.pending_operator="+"
	reader.calculator_drawer.set_locked(true)
	_choose(reader,second)
	assert(reader.page_view==original_page and reader.calculator_widget.graph_storage_key==second)
	assert(Profile.same(reader.calculator_widget.equipment_options,other_options),"Wrong configuration for second calculator")
	assert(reader.calculator_widget.memory==0.0 and reader.calculator_widget.display.text!="12")
	reader.calculator_widget.display.text="34"
	_choose(reader,"calculator_financial")
	assert(reader.calculator_widget.model=="calculator_financial")
	_choose(reader,first)
	assert(reader.calculator_widget.display.text=="12" and reader.calculator_widget.memory==12.0 and reader.calculator_widget.pending_number==7.0 and reader.calculator_widget.pending_operator=="+")
	assert(reader.calculator_drawer.locked)
	_choose(reader,second)
	assert(reader.calculator_widget.display.text=="34")
	var paper: Dictionary=game.school.papers[reader.document_id]
	# Moving a hotbar item changes the label, not which physical copy is selected.
	var available: Array[Dictionary]=game.hotbar.calculator_slots()
	var from: int=available[0].slot
	var to: int=available[1].slot
	var moved: Dictionary=game.hotbar.slots[from]
	game.hotbar.slots[from]=game.hotbar.slots[to]
	game.hotbar.slots[to]=moved
	reader._refresh_calculators(paper)
	assert(reader.mounted_calculator_id==second and reader.calculator_widget.display.text=="34","Reordering hotbar lost the selected calculator")
	assert(reader.calculator_selector.get_item_metadata(reader.calculator_selector.selected)==second)
	dorm.carry_items.erase(second)
	game.hotbar._sync_dorm_items()
	reader._refresh_calculators(paper)
	assert(reader.calculator_selector.item_count==2 and reader.mounted_calculator_id!=second)
	dorm.carry_items.erase("calculator_financial")
	game.hotbar._sync_dorm_items()
	reader._refresh_calculators(paper)
	assert(not reader.calculator_selector.visible and reader.mounted_calculator_id==first)
	for frame in 3:await process_frame
	assert(is_equal_approx(toolbar.size.y,toolbar_height) and reader.workspace_view.size.is_equal_approx(workspace_size),"Removing calculators must not resize the paper workspace")
	assert(reader.page_view==original_page,"Calculator count must not rebuild the document")
	# A long calculator label and opening the popup must not influence the
	# fixed slot, even when all six hotbar slots are calculators.
	for count in range(2,7):
		reader.calculator_selector.clear()
		for index in count:reader.calculator_selector.add_item("%d · "%(index+1)+"Long calculator model ".repeat(5))
		reader.calculator_selector.select(0)
		reader.calculator_selector.show()
		for frame in 2:await process_frame
		assert(reader.calculator_selector.size.is_equal_approx(selector_size) and is_equal_approx(toolbar.size.y,toolbar_height),"Calculator labels/count must not change geometry")
		assert(reader.workspace_view.size.is_equal_approx(workspace_size),"Paper viewport shifted")
	reader.calculator_selector.clear()
	reader.calculator_choices.clear()
	reader._refresh_calculators(paper)
	var restricted: Dictionary=paper.duplicate(true)
	restricted.project.course_id="MTH147"
	restricted.math_policy={"calculator_allowed":false}
	reader._refresh_calculators(restricted)
	assert(not reader.calculator_selector.visible and reader.calculator_selector.item_count==0 and not is_instance_valid(reader.calculator_widget),"Restricted assessment must remove the calculator and its selector options")
	reader._refresh_calculators(restricted)
	assert(reader.calculator_choices.is_empty() and reader.mounted_calculator_id.is_empty(),"Repeated restricted refresh must remain safe")
	restricted.math_policy.calculator_allowed=true
	reader._refresh_calculators(restricted)
	assert(reader.mounted_calculator_id==first and reader.calculator_widget.display.text=="12","Allowed math assessment must restore the same calculator state")
	reader._refresh_calculators(paper)
	assert(reader.mounted_calculator_id==first and reader.calculator_widget.display.text=="12")
	dorm.carry_items.erase(first)
	game.hotbar._sync_dorm_items()
	reader._refresh_calculators(paper)
	assert(not reader.calculator_selector.visible and not is_instance_valid(reader.calculator_widget))
	reader.close()
	game.queue_free()
	await process_frame
	print("MULTI_CALCULATOR_PASS")
	quit()
