extends SceneTree
const Catalog = preload("res://scripts/campus/facilities/furniture_store/catalog.gd")
const Model = preload("res://scripts/campus/facilities/furniture_store/product_model.gd")
const Art = preload("res://scripts/campus/facilities/furniture_store/product_art.gd")
const Room = preload("res://scripts/campus/facilities/furniture_store/room_builder.gd")
const StorePanel = preload("res://scripts/campus/facilities/furniture_store/store_panel.gd")
const Dorm = preload("res://scripts/campus/dorms/authority/persistent_dorm.gd")
const Board = preload("res://scripts/breadboard_model.gd")
const Policy = preload("res://scripts/economy/temporary_playtest/policy.gd")
var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		failures+=1
		push_error(message)

class MemoryHistory:
	extends RefCounted
	func lookup_op(state: Dictionary, owner: String, id: String) -> Dictionary:
		var receipts: Dictionary=state.accounts.get(owner,{}).get("receipts",{})
		return {"ok":true,"found":receipts.has(id),"value":receipts.get(id)}

class MemoryLedger:
	extends "res://scripts/inventory_authority/ledger.gd"
	var reject := false
	func _init() -> void: receipt_history=MemoryHistory.new()
	func persist(next: Dictionary) -> bool:
		if reject: return false
		state=next.duplicate(true)
		return true

func _initialize() -> void: call_deferred("run")

func run() -> void:
	check(Catalog.ITEMS.size()==57,"57 unique SKUs including expanded finish ranges")
	check(Catalog.CATEGORIES.size()==6,"six categories")
	check(Catalog.browse("Bedroom").size()==6,"category filter")
	check(Catalog.browse("Decor","fern").size()==1,"combined filter")
	check(not Catalog.valid_owned({"invalid":1}),"reject unknown SKU")
	check(not Catalog.valid_owned({"sand_rug":17}),"reject overstock")
	check(not Catalog.valid_owned({"sand_rug":1.5}),"reject fractional count")
	for sku in Catalog.ITEMS:
		var model := Model.make(sku,true)
		check(model.get_child_count()>0,"geometry "+sku)
		check(Art.texture(sku)!=null,"thumbnail "+sku)
		model.free()
	var room := Room.new()
	root.add_child(room)
	room.position=Vector3(98,0,9.5)
	room.build()
	check(room.displays>=18 and is_instance_valid(room.counter),"showroom assembled")
	check(Catalog.near_counter(room.counter.global_position),"counter matches authority")
	check(not Catalog.near_counter(Vector3(92.6,5,5.7)),"reject wrong floor")
	await physics_frame
	await physics_frame
	var query := PhysicsShapeQueryParameters3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius=.32
	capsule.height=1.7
	query.shape=capsule
	query.collision_mask=1
	query.transform=Transform3D(Basis.IDENTITY,Vector3(89.0,.9,9.5))
	query.motion=Vector3(3.6,0,0)
	var space := room.get_world_3d().direct_space_state
	check(space.cast_motion(query)[0]>.99,"clear showroom entrance aisle")
	query.transform.origin=Vector3(92.6,.9,9.5)
	query.motion=Vector3(0,0,-2.2)
	check(space.cast_motion(query)[0]>.99,"clear access to front of checkout")
	var owner := "a".repeat(48)
	var initial := {"schema":1,"dollars":137,"inventory":{"r1000":8,"r220":4},"capacity":40,"equipped":"starter","kits":{"starter":{"name":"Starter","items":{"r1000":4},"board":Board.empty()}},"notebook":"keep notes","programs":{"test":"keep code"},"reward_ids":{"old":50},"analyzer":false}
	var ledger := MemoryLedger.new()
	var bound: Dictionary=ledger.bind(7,owner,"1".repeat(64),initial)
	check(bound.get("ok",false),"ledger bind")
	if not bound.get("ok",false):
		quit(1)
		return
	var room_profile: Dictionary = ledger.state.accounts[owner].profile.duplicate(true)
	room_profile.dollars = 600
	var door := Dorm.apply_intent(room_profile,owner,{"op":"guest_door","revision":0,"value":false})
	check(door.get("ok",false) and not door.profile.dorm.guest_door_unlocked,"guest lock persists in the dorm profile")
	var one := Dorm.apply_intent(door.profile,owner,{"op":"expand","revision":1})
	check(one.get("ok",false) and int(one.profile.dorm.expansion)==1 and int(one.profile.dollars)==420,"first expansion charges the saved balance")
	var two := Dorm.apply_intent(one.profile,owner,{"op":"expand","revision":2})
	check(two.get("ok",false) and int(two.profile.dorm.expansion)==2 and int(two.profile.dollars)==100,"second expansion charges its own price")
	check(not Dorm.apply_intent(two.profile,owner,{"op":"expand","revision":3}).ok,"third upgrade is unavailable")
	check(not Dorm.apply_intent(ledger.state.accounts[owner].profile,owner,{"op":"expand","revision":0}).ok,"upgrade requires funds even in the free furniture playtest")
	var placement := {"op":"edit","revision":3,"edit":{"op":"move","item":{"id":"bed","kind":"bed","x":-5.0,"z":-3.55,"rotation":0}}}
	check(Dorm.apply_intent(two.profile,owner,placement).ok,"layout editor can place furniture in the expanded area")
	var intent := {"op":"buy_furniture","revision":0,"sku":"sand_rug","quantity":2}
	var bought: Dictionary=ledger.transact(7,"buy-furn","dorm",[intent])
	check(bought.get("ok",false),"purchase: "+str(bought.get("error","")))
	if not bought.get("ok",false):
		quit(1)
		return
	var profile: Dictionary=ledger.state.accounts[owner].profile
	check(int(profile.dorm.get("furnishings",{}).get("sand_rug",0))==2,"ownership persisted")
	check(int(profile.dollars)==137,"playtest purchase preserves stored balance")
	check(ledger.transact(7,"buy-furn","dorm",[intent]).get("ok",false),"idempotent replay")
	check(int(ledger.state.accounts[owner].profile.dorm.get("furnishings",{}).get("sand_rug",0))==2,"replay does not duplicate")
	check(not ledger.transact(7,"stale-furn","dorm",[intent]).get("ok",false),"stale revision rejected")
	var revision := int(profile.dorm.revision)
	var wrong := {"op":"buy_furniture","revision":revision,"sku":"invalid","quantity":1}
	check(not ledger.transact(7,"wrong-furn","dorm",[wrong]).get("ok",false),"invalid SKU rejected")
	wrong.sku="sand_rug"
	wrong.quantity=0
	check(not ledger.transact(7,"zero-furn","dorm",[wrong]).get("ok",false),"zero quantity rejected")
	wrong.quantity=1
	ledger.reject=true
	var saved: Dictionary=ledger.state.duplicate(true)
	check(not ledger.transact(7,"failed-furn","dorm",[wrong]).get("ok",false),"save failure rejected")
	check(ledger.state==saved,"save failure changes nothing")
	ledger.reject=false
	check(Catalog.options(profile.dorm).size()==2,"two stable owned instances")
	check(Catalog.owned_kind(profile.dorm,Catalog.instance_id("sand_rug",1))=="rug","owned instance recognized")
	check(Catalog.owned_kind(profile.dorm,Catalog.instance_id("sand_rug",3)).is_empty(),"unowned copy rejected")
	# Real dorm-edit transaction validates ownership and persists the exact SKU instance.
	var item := {"id":Catalog.instance_id("sand_rug",1),"kind":"rug","x":0.0,"z":0.0,"rotation":0}
	var place := {"op":"edit","revision":int(profile.dorm.revision),"edit":{"op":"place","item":item}}
	var placed: Dictionary=ledger.transact(7,"place-rug","dorm",[place])
	check(placed.get("ok",false),"purchased rug can be placed: "+str(placed.get("error","")))
	profile=ledger.state.accounts[owner].profile
	check(profile.dorm.customization.items.any(func(entry: Dictionary): return entry.id==item.id),"placed instance persisted")
	check(Dorm.migrate(profile,owner).get("ok",false),"purchased furnishing survives migration")
	var forged: Dictionary=place.duplicate(true)
	forged.revision=int(profile.dorm.revision)
	forged.edit.item.id=Catalog.instance_id("sand_rug",3)
	check(not ledger.transact(7,"unowned-rug","dorm",[forged]).get("ok",false),"unowned placement rejected")
	forged.edit.item.id=Catalog.instance_id("sand_rug",2)
	forged.edit.item.kind="sofa"
	check(not ledger.transact(7,"wrong-kind","dorm",[forged]).get("ok",false),"forged kind rejected")
	var panel := StorePanel.new()
	root.add_child(panel)
	panel.size=Vector2(1280,720)
	panel.open_profile(profile,Policy.display_snapshot(true))
	check(panel.grid.get_child_count()==Catalog.ITEMS.size(),"all catalog cards")
	panel.search.text="fern"
	panel._refresh()
	check(panel.grid.get_child_count()==1 and panel.selected_sku=="fern_plant","search selects filtered product")
	var requests: Array=[]
	panel.purchase_requested.connect(func(sku: String, quantity: int): requests.append([sku,quantity]))
	panel._checkout()
	check(panel.confirming and requests.is_empty(),"explicit confirmation")
	panel._checkout()
	check(panel.pending and requests.size()==1,"one pending request")
	panel._checkout()
	check(requests.size()==1,"duplicate clicks blocked")
	panel.accept_result({"ok":false,"error":"test rejection"},profile,Policy.display_snapshot(true))
	check(not panel.pending and panel.status.text.contains("test rejection"),"rejection restores checkout")
	panel.queue_free()
	room.queue_free()
	await process_frame
	if failures==0: print("FURNITURE STORE PASS")
	else: print("FURNITURE STORE FAIL: ",failures)
	quit(0 if failures==0 else 1)
