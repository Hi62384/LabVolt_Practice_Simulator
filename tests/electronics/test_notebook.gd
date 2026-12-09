extends SceneTree
func _initialize():call_deferred("run")
func run():
	var game=load("res://scenes/Main.tscn").instantiate();root.add_child(game)
	for i in 5:await process_frame
	var route = game.front.body.find_children("*","Button",true,false).filter(func(button):return button.text=="Singleplayer")
	assert(route.size()==1)
	route[0].pressed.emit()
	await process_frame
	var play = game.front.body.find_children("*","Button",true,false).filter(func(button):return button.text=="Play")
	assert(play.size()==1)
	play[0].pressed.emit()
	for i in 5:await process_frame
	game.electronics.profile.data.dorm.supply_counts["notebook"]=1
	game.electronics.profile.data.dorm["carry_items"]=["notebook"]
	var store=load("res://scripts/notebook_store.gd")
	assert(store.write(game.characters.selected, {"page":0,"pages":3}))
	var legacy_uid: String=store.read(game.characters.selected).document_uid
	game.electronics.open("notes",1)
	await game.electronics.open_notebook()
	var notebooks = game.school.papers.values().filter(func(paper):return paper.get("notebook",false))
	assert(notebooks.size()==1)
	var id=notebooks[0].id
	assert(game.school.papers[id].notebook)
	game.school.request({"op":"page","id":id,"page":2})
	game.school.request({"op":"stroke","id":id,"page":2,"points":[Vector2(.1,.2),Vector2(.3,.4)],"color":"123456","width":3.0})
	game.electronics.save_notebook()
	var saved=store.read(game.characters.selected)
	assert(saved.page==2 and saved.strokes["2"].size()==1)
	assert(store.read("different-character").is_empty())
	game.school.papers.clear()
	game.school.request({"op":"notebook"})
	var restored=game.school.papers.values()[0]
	assert(restored.page==2 and restored.strokes==saved.strokes and restored.document_uid==legacy_uid)
	var legacy_id: int=restored.id
	game.school.request({"op":"stow","id":legacy_id})
	const Equipment = preload("res://scripts/campus/items/equipment_configuration.gd")
	var options := Equipment.defaults(Equipment.NOTEBOOK)
	options.hardware.merge({"pages":1,"ruling":1,"size":1,"orientation":1},true)
	options.appearance.merge({"cover":1,"shell":2},true)
	var balance: int=game.electronics.profile.data.dollars
	var purchase: String=game.electronics.profile.buy_study_tool("notebook",6,options)
	assert(game.electronics.profile.operation_succeeded,purchase)
	var supplies=preload("res://scripts/campus/dorms/authority/persistent_dorm.gd")
	var price: int=Equipment.quote("notebook",supplies.TOOL_PRICES.notebook,options).price
	var debit:=preload("res://scripts/economy/temporary_playtest/policy.gd").purchase_debit(balance,price,true)
	assert(price>supplies.TOOL_PRICES.notebook and int(game.electronics.profile.data.dollars)==debit.next_balance)
	var copies: Array=game.electronics.profile.data.dorm.carry_items.filter(func(item):return not supplies.notebook_uid(item).is_empty())
	assert(copies.size()==1)
	var key: String=copies[0]
	var uid: String=supplies.notebook_uid(key)
	var transfer=preload("res://scripts/ui/personal_inventory/discard_transfer.gd")
	var removed: Dictionary=transfer.take(game.electronics.profile.data,{"location":"hotbar","item":{"kind":"supply","id":key}},{})
	assert(removed.ok and removed.parcel.notebook_options[key]==options)
	var received: Dictionary=transfer.give(removed.profile,removed.parcel,6)
	assert(received.ok and received.profile.dorm.notebook_options[key]==options)
	game.electronics.open("notes",1)
	await game.electronics.open_notebook(key)
	var new_papers: Array=game.school.papers.values().filter(func(paper):return paper.get("document_uid","")==uid)
	assert(new_papers.size()==1 and new_papers[0].strokes.is_empty())
	var copy: Dictionary=new_papers[0]
	assert(game.school.page_count(copy)==32 and copy.notebook_configuration==options)
	await process_frame
	assert(game.paper_ui.page_view.custom_minimum_size==Vector2(830,590))
	assert(game.paper_ui.page_view.page_ruling=="grid" and not is_instance_valid(game.paper_ui.page_type_control))
	var fixed_revision: int=copy.revision
	game.school.request({"op":"notebook_ruling","id":copy.id,"page":0,"ruling":"blank"})
	assert(copy.revision==fixed_revision and copy.page_rulings.is_empty())
	var visual: Dictionary=game.school_world.visuals[copy.id]
	assert(visual.hit.shape.size.x>visual.hit.shape.size.z)
	assert(visual.prop.get_meta("equipment_shell")[0].material_override.albedo_color.is_equal_approx(Color("27745e")))
	game.school.request({"op":"notebook_page","id":copy.id})
	assert(game.school.page_count(copy)==32)
	assert(game.paper_ui._reader_key(copy)!=game.paper_ui._reader_key(restored))
	game.school.request({"op":"stroke","id":copy.id,"page":0,"points":[Vector2(.2,.2),Vector2(.7,.4)],"color":"AA3322","width":8.0})
	game.electronics.save_notebook()
	var modern: Dictionary=store.read(game.characters.selected,uid)
	assert(modern.strokes["0"][0].color=="AA3322")
	assert(store.read(game.characters.selected).strokes==saved.strokes)
	game.paper_ui.close()
	game.school.papers.erase(copy.id)
	game.school.request({"op":key})
	new_papers=game.school.papers.values().filter(func(paper):return paper.get("document_uid","")==uid)
	assert(new_papers.size()==1 and new_papers[0].strokes==modern.strokes and new_papers[0].notebook_configuration==options)
	# Hybrid is an additional purchase option, not a change to legacy index values.
	var hybrid_options := Equipment.defaults(Equipment.NOTEBOOK)
	hybrid_options.hardware.ruling=4
	assert(Equipment.value(Equipment.NOTEBOOK,hybrid_options,"hardware","ruling","")=="hybrid")
	assert(not Equipment.quote(Equipment.NOTEBOOK,0,hybrid_options).is_empty())
	for i in 4:
		var fixed_options := Equipment.defaults(Equipment.NOTEBOOK)
		fixed_options.hardware.ruling=i
		var fixed_fixture := {"notebook":true,"notebook_configuration":fixed_options,"page_rulings":{"0":"dotted"}}
		assert(not Equipment.notebook_is_hybrid(fixed_fixture))
		assert(Equipment.notebook_page_ruling(fixed_fixture,0)==Equipment.NOTEBOOK_PAGE_TYPES[i])
	assert(store.valid({"page_rulings":{"0":"blank","1":"grid"}}))
	assert(not store.valid({"page_rulings":{"0":"hybrid"}}))
	assert(not store.valid({"page_rulings":{"100":"grid"}}))
	assert(not store.valid({"page_rulings":{"01":"grid"}}))
	assert(not store.valid({"page_rulings":[]}))
	game.school.request({"op":"stow","id":new_papers[0].id})
	var hybrid_purchase: String=game.electronics.profile.buy_study_tool("notebook",6,hybrid_options)
	assert(game.electronics.profile.operation_succeeded,hybrid_purchase)
	var hybrid_keys: Array=game.electronics.profile.data.dorm.carry_items.filter(func(item):return not supplies.notebook_uid(item).is_empty() and item!=key)
	assert(hybrid_keys.size()==1)
	var hybrid_key: String=hybrid_keys[0]
	var hybrid_uid: String=supplies.notebook_uid(hybrid_key)
	game.electronics.open("notes",1)
	await game.electronics.open_notebook(hybrid_key)
	var hybrid_papers: Array=game.school.papers.values().filter(func(paper):return paper.get("document_uid","")==hybrid_uid)
	assert(hybrid_papers.size()==1)
	var hybrid: Dictionary=hybrid_papers[0]
	var hybrid_id: int=hybrid.id
	await process_frame
	assert(is_instance_valid(game.paper_ui.page_type_control) and game.paper_ui.page_type_control.item_count==4)
	assert(game.paper_ui.page_view.page_ruling=="lined")
	game.school.request({"op":"stroke","id":hybrid_id,"page":0,"points":[Vector2(.2,.3),Vector2(.4,.5)],"color":"123456","width":3.0})
	var original_page: Control=game.paper_ui.page_view
	game.paper_ui.page_type_control.select(1)
	game.paper_ui.page_type_control.item_selected.emit(1)
	assert(hybrid.page_rulings=={"0":"grid"} and game.paper_ui.page_view.page_ruling=="grid")
	assert(game.paper_ui.page_view==original_page and hybrid.strokes["0"].size()==1 and game.paper_ui.ink.strokes.size()==1)
	game.paper_ui.turn_page(1)
	assert(game.paper_ui.page_type_control.selected==0 and game.paper_ui.page_view.page_ruling=="lined")
	game.paper_ui.page_type_control.select(2)
	game.paper_ui.page_type_control.item_selected.emit(2)
	assert(hybrid.page_rulings=={"0":"grid","1":"blank"} and game.paper_ui.page_view.page_ruling=="blank")
	var before_invalid: int=hybrid.revision
	game.school.request({"op":"notebook_ruling","id":hybrid_id,"page":-1,"ruling":"dotted"})
	game.school.request({"op":"notebook_ruling","id":hybrid_id,"page":12,"ruling":"dotted"})
	game.school.request({"op":"notebook_ruling","id":hybrid_id,"page":1,"ruling":"hybrid"})
	assert(hybrid.revision==before_invalid)
	game.electronics.save_notebook()
	var hybrid_saved: Dictionary=store.read(game.characters.selected,hybrid_uid)
	assert(hybrid_saved.page_rulings==hybrid.page_rulings and hybrid_saved.strokes==hybrid.strokes)
	game.paper_ui.close()
	game.school.papers.erase(hybrid_id)
	game.school.request({"op":hybrid_key})
	hybrid_papers=game.school.papers.values().filter(func(paper):return paper.get("document_uid","")==hybrid_uid)
	assert(hybrid_papers.size()==1)
	hybrid=hybrid_papers[0]
	assert(hybrid.page_rulings==hybrid_saved.page_rulings and hybrid.strokes==hybrid_saved.strokes)
	game.paper_ui.open_sheet(hybrid.id)
	assert(game.paper_ui.page_view.page_ruling=="blank")
	game.paper_ui.turn_page(-1)
	assert(game.paper_ui.page_view.page_ruling=="grid")
	game.paper_ui.page_type_control.select(3)
	game.paper_ui.page_type_control.item_selected.emit(3)
	assert(game.paper_ui.page_view.page_ruling=="dotted")
	game.paper_ui.page_type_control.select(0)
	game.paper_ui.page_type_control.item_selected.emit(0)
	assert(game.paper_ui.page_view.page_ruling=="lined" and not hybrid.page_rulings.has("0"))
	assert(hybrid.strokes["0"].size()==1 and hybrid.page_rulings["1"]=="blank")
	game.paper_ui.close()
	print("HYBRID_NOTEBOOK_PASS")
	# Supply a complete worksheet, since the world also renders these fixtures.
	var assignment := {"title":"Identical worksheet","course_id":"ETY155","kind":"lab","topic":0,"difficulty":0,"source":"Regression fixture","theory":"Ohm’s law","data":"12 V across 1 kΩ","procedure":"Calculate the current.","questions":[]}
	var first: int=game.school._give(1,assignment,false,false)
	var second: int=game.school._give(1,assignment,false,false)
	assert(first!=0 and second!=0)
	assert(game.paper_ui._reader_key(game.school.papers[first])!=game.paper_ui._reader_key(game.school.papers[second]))
	game.school.papers[first].answers["temporary"]="first answer"
	assert(game.school.papers[second].answers.is_empty())
	# Let both worksheet previews render before reporting success.
	for i in 3:await process_frame
	print("INDEPENDENT_DOCUMENTS PASS")
	print("PASS: notebook manager opens paper, page and ink persist, character isolation, reopened notebook restores content")
	quit()
