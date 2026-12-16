extends SceneTree
# Synthetic fixture. No profile.open(), user save paths, engine scenes or live data.
const Ledger=preload("res://scripts/inventory_authority/ledger.gd")
const Dorm=preload("res://scripts/campus/dorms/authority/persistent_dorm.gd")
const Board=preload("res://scripts/breadboard_model.gd")
class MemoryHistory:
	extends RefCounted
	func lookup_op(state: Dictionary,owner: String,id: String) -> Dictionary:
		var receipts: Dictionary=state.accounts.get(owner,{}).get("receipts",{})
		return {"ok":true,"found":receipts.has(id),"value":receipts.get(id)}
class MemoryLedger:
	extends "res://scripts/inventory_authority/ledger.gd"
	var reject := false
	var commits := 0
	func _init() -> void:receipt_history=MemoryHistory.new()
	func persist(next: Dictionary) -> bool:
		if reject:return false
		state=next.duplicate(true);commits+=1;return true
const Profile = preload("res://scripts/electronics_profile.gd")
const Render = preload("res://scripts/campus/dorms/integration/render_adapter.gd")
const Economy = preload("res://scripts/economy/temporary_playtest/policy.gd")
var checks := 0
func check(value: bool,label: String) -> void:
	checks+=1
	assert(value,label)
func initial() -> Dictionary:
	return {"schema":1,"dollars":137,"inventory":{"r1000":8,"r220":4},"capacity":40,"equipped":"starter","kits":{"starter":{"name":"Starter","items":{"r1000":4},"board":Board.empty()}},"notebook":"keep notes","programs":{"test":"keep code"},"reward_ids":{"old":50},"analyzer":false}
func _check_furniture(owner: String, secret: String) -> void:
	var legacy := initial()
	var profile := Profile.new()
	profile.data = Dorm.migrate(legacy, owner).profile
	var purchase := {"op":"edit", "revision":0, "edit":{"op":"place", "item":{
		"id":"oak_end_table", "kind":"oak_end_table", "x":-1.5, "z":2.0, "rotation":1
	}}}
	check(not Dorm.apply_intent(profile.data, owner, purchase).ok, "unowned furniture cannot be placed")
	profile.buy_furniture("unknown_sku")
	check(not profile.operation_succeeded, "unknown furniture cannot be bought")
	profile.buy_furniture("oak_end_table")
	check(profile.operation_succeeded and profile.data.dorm.owned_furniture == ["oak_end_table"], "offline purchase grants furniture")
	var debit := Economy.purchase_debit(legacy.dollars, Dorm.Furniture.ITEMS.oak_end_table.price, true)
	check(profile.data.dollars == debit.next_balance, "offline furniture uses the economy policy")
	var placed := Dorm.apply_intent(profile.data, owner, purchase)
	check(placed.ok, "purchased furniture can be placed and rotated")
	if placed.ok:
		var saved: Dictionary = JSON.parse_string(JSON.stringify(placed.profile))
		check(Dorm.migrate(saved, owner).ok, "furniture and layout survive profile JSON reload")
		var projection := Dorm.public_room(saved)
		check(not projection.has("owned_furniture") and not projection.customization.has("owned_furniture"), "public room omits unplaced inventory")
		var room := Node3D.new()
		Render.apply(room, {"side":"west", "center":Vector3.ZERO}, projection.customization)
		var furniture_node: Node3D
		for child in room.get_children():
			if child.position.is_equal_approx(Vector3(-1.5, 0, 2)):
				furniture_node = child
		check(is_instance_valid(furniture_node) and furniture_node.get_child_count() == 6 and is_equal_approx(furniture_node.rotation.y, PI / 2), "purchased furniture renders at its saved position and rotation")
		room.free()
		var picked_up := Dorm.apply_intent(saved, owner, {"op":"edit", "revision":1, "edit":{"op":"pickup", "id":"oak_end_table"}})
		check(picked_up.ok and picked_up.profile.dorm.owned_furniture == ["oak_end_table"], "pickup returns furniture to the owned catalog")

	var ledger := MemoryLedger.new()
	check(ledger.bind(2, owner, secret, legacy).ok, "furniture buyer enrolls with an older profile")
	ledger.reject = true
	check(not ledger.transact(2, "buy-rug", "buy_furniture", ["accent_rug"]).ok, "failed host save rejects furniture purchase")
	check(ledger.account(2).profile.dorm.get("owned_furniture", []).is_empty() and ledger.account(2).profile.dollars == legacy.dollars, "failed save grants no ownership or debit")
	ledger.reject = false
	check(not ledger.transact(2, "fake-price", "buy_furniture", ["accent_rug", 0]).ok, "host rejects price supplied by client")
	check(ledger.transact(2, "buy-rug", "buy_furniture", ["accent_rug"]).ok, "host accepts a furniture SKU")
	check(ledger.transact(2, "buy-rug", "buy_furniture", ["accent_rug"]).ok, "host accepts replay of recorded receipt")
	check(not ledger.transact(2, "buy-rug-again", "buy_furniture", ["accent_rug"]).ok, "host rejects duplicate purchase")
	check(ledger.account(2).profile.dorm.owned_furniture == ["accent_rug"], "host grants one furnishing per SKU")

func _initialize() -> void:
	var a := "a".repeat(48);var b := "b".repeat(48);var secret := "1".repeat(64)
	var legacy := initial();var before := legacy.duplicate(true)
	var migration := Dorm.migrate(legacy,a)
	check(migration.ok and migration.changed,"legacy migrated")
	check(legacy==before,"migration input immutable")
	for key in before:check(migration.profile[key]==before[key],"unrelated field "+str(key))
	check(Dorm.migrate(migration.profile,a).changed==false,"migration idempotent")
	check(not Dorm.apply_intent(migration.profile,a,{"op":"carry_item","revision":0,"item":"kit:starter","carry":true}).ok,"deployed kit cannot be claimed from an empty cabinet")
	var kit_on_shelf: Dictionary=migration.profile.duplicate(true)
	kit_on_shelf.dorm.stored_kits=["starter"]
	check(Dorm.valid(kit_on_shelf.dorm,kit_on_shelf.inventory,kit_on_shelf.get("component_instances",{})),"stored kit fixture valid")
	var kit_taken:=Dorm.apply_intent(kit_on_shelf,a,{"op":"carry_item","revision":0,"item":"kit:starter","carry":true})
	check(kit_taken.ok and "kit:starter" in kit_taken.profile.dorm.carry_items and kit_taken.profile.dorm.stored_kits.is_empty(),"kit transfers from cabinet exactly once")
	check(not Dorm.apply_intent(kit_taken.profile,a,{"op":"carry_item","revision":1,"item":"kit:starter","carry":true}).ok,"kit cannot be taken twice")
	var kit_returned:=Dorm.apply_intent(kit_taken.profile,a,{"op":"carry_item","revision":1,"item":"kit:starter","carry":false})
	check(kit_returned.ok and not "kit:starter" in kit_returned.profile.dorm.carry_items and kit_returned.profile.dorm.stored_kits==["starter"],"kit returns to cabinet")
	check(not Dorm.apply_intent(kit_returned.profile,a,{"op":"carry_item","revision":1,"item":"kit:starter","carry":true}).ok,"stale kit pickup rejected")
	var portable: Dictionary=migration.profile.duplicate(true)
	var portable_id: String="c".repeat(32)
	portable.dorm.usb_drives={portable_id:{"name":"Lab files","capacity_mb":8,"location":"connected"}}
	check(Dorm.valid(portable.dorm,portable.inventory,portable.get("component_instances",{})),"connected USB fixture valid")
	check(not Dorm.apply_intent(portable,a,{"op":"carry_item","revision":0,"item":"usb:"+portable_id,"carry":true}).ok,"connected USB cannot be claimed from cabinet")
	portable.dorm.usb_drives[portable_id].location="cabinet"
	var usb_taken:=Dorm.apply_intent(portable,a,{"op":"carry_item","revision":0,"item":"usb:"+portable_id,"carry":true})
	check(usb_taken.ok and usb_taken.profile.dorm.usb_drives[portable_id].location=="hotbar","cabinet USB can be carried")
	portable=migration.profile.duplicate(true)
	portable.dorm.portable_laptops={portable_id:{"tier":"basic","location":"placed"}}
	check(Dorm.valid(portable.dorm,portable.inventory,portable.get("component_instances",{})),"placed laptop fixture valid")
	check(not Dorm.apply_intent(portable,a,{"op":"carry_item","revision":0,"item":"laptop:"+portable_id,"carry":true}).ok,"placed laptop cannot be claimed from cabinet")
	portable.dorm.portable_laptops[portable_id].location="cabinet"
	var laptop_taken:=Dorm.apply_intent(portable,a,{"op":"carry_item","revision":0,"item":"laptop:"+portable_id,"carry":true})
	check(laptop_taken.ok and laptop_taken.profile.dorm.portable_laptops[portable_id].location=="hotbar","cabinet laptop can be carried")
	var kit_ledger:=MemoryLedger.new()
	check(kit_ledger.bind(7,a,secret,kit_on_shelf).ok,"stored kit enrollment")
	check(kit_ledger.transact(7,"take-kit","dorm",[{"op":"carry_item","revision":0,"item":"kit:starter","carry":true}]).ok,"stored kit transfer committed")
	check(kit_ledger.transact(7,"take-kit","dorm",[{"op":"carry_item","revision":0,"item":"kit:starter","carry":true}]).ok and kit_ledger.account(7).profile.dorm.carry_items.count("kit:starter")==1,"kit transfer replay is idempotent")
	kit_ledger.unbind(7)
	var saved_kit_state: Dictionary=kit_ledger.state.duplicate(true)
	var rejoined_kit:=MemoryLedger.new();rejoined_kit.state=saved_kit_state
	var kit_rebind: Dictionary=rejoined_kit.bind(8,a,secret,kit_on_shelf)
	if not kit_rebind.ok:push_error("Kit reconnect failed: "+str(kit_rebind.get("error","unknown")))
	check(kit_rebind.ok and "kit:starter" in rejoined_kit.account(8).profile.dorm.carry_items and rejoined_kit.account(8).profile.dorm.stored_kits.is_empty(),"kit location persists through reconnect")
	check(not Dorm.migrate(migration.profile,b).ok,"identity conflict")
	var l := MemoryLedger.new()
	check(l.bind(11,a,secret,legacy).ok,"first enrollment")
	check(l.account(11).profile.dorm.room_id=="dorm_"+a,"assignment before returned snapshot")
	var room: String=l.account(11).profile.dorm.room_id
	check(not l.bind(12,a,secret,legacy).ok,"connected clone rejected")
	l.unbind(11)
	check(l.bind(99,a,secret,legacy).ok,"stale peer rejoin")
	check(l.account(11).is_empty() and l.account(99).profile.dorm.room_id==room,"stable room independent of peer")
	var store := {"op":"storage","revision":0,"item":"r1000","delta":3,"instances":[]}
	var store_result: Dictionary=l.transact(99,"store","dorm",[store])
	if not store_result.ok:push_error("Store failed: "+str(store_result.get("error","unknown")))
	check(store_result.ok,"store")
	check(l.free_stock(99,"r1000")==1 and l.account(99).profile.inventory.r1000==8,"allocation conserves master inventory")
	check(l.transact(99,"store","dorm",[store]).ok and l.account(99).profile.dorm.storage.r1000==3,"receipt replay no duplicate")
	var changed := store.duplicate();changed.delta=4
	check(not l.transact(99,"store","dorm",[changed]).ok,"changed replay rejected")
	var snapshot := l.state.duplicate(true);l.reject=true
	check(not l.transact(99,"fail","dorm",[{"op":"storage","revision":1,"item":"r1000","delta":1}]).ok,"save failure reported")
	check(l.state==snapshot,"save failure changes neither inventory nor allocation")
	l.reject=false
	check(l.transact(99,"retrieve","dorm",[{"op":"storage","revision":1,"item":"r1000","delta":-3}]).ok,"retrieve")
	check(l.free_stock(99,"r1000")==4 and l.account(99).profile.inventory.r1000==8,"retrieve conservation")
	var restored := MemoryLedger.new();restored.state=l.state.duplicate(true)
	check(restored.bind(41,a,secret,legacy).ok and restored.account(41).profile.dorm.room_id==room,"synthetic restart")
	for index in 24:
		var id := ("%048x"%(index+100))
		check(restored.bind(100+index,id,("%064x"%(index+100)),initial()).ok,"historical owner "+str(index))
	check(restored.state.accounts.size()==25,"logical rooms exceed eight entrances")
	var d: Dictionary=restored.account(41).profile.dorm
	check(not Dorm.may_enter(d,a,b),"private visitor rejected")
	check(Dorm.may_enter(d,a,a),"owner allowed")
	var invited := d.duplicate(true);invited.policy="Invited";invited.invited=[b]
	check(Dorm.may_enter(invited,a,b),"explicit invite")
	check(not Dorm.may_enter(invited,a,"peer:41"),"peer string is not authenticated identity")
	check(not restored.transact(41,"bad-policy","dorm",[{"op":"policy","revision":2,"value":"Friends"}]).ok,"unsupported friends policy")
	var bad := {"op":"edit","revision":2,"edit":{"op":"move","item":{"id":"bed","kind":"bed","x":-3.0,"z":0.0,"rotation":0}}}
	check(not restored.transact(41,"blocked-door","dorm",[bad]).ok,"placement blocks doorway")
	var public := Dorm.public_room(restored.account(41).profile)
	for key in ["inventory","notebook","programs","storage","instances","credential"]:
		check(not public.has(key),"public excludes "+key)
	var specific := initial();specific.component_instances={"unique":{"type":"r1000","root":"board/r","component_runtime":{}}}
	var u := MemoryLedger.new();check(u.bind(2,b,"2".repeat(64),specific).ok,"unique instance enrollment")
	check(u.transact(2,"unique-store","dorm",[{"op":"storage","revision":0,"item":"r1000","delta":1,"instances":["unique"]}]).ok,"specific instance store")
	check(u.account(2).profile.component_instances.has("unique"),"instance bytes stay in master registry")
	check(not u.transact(2,"unique-twice","dorm",[{"op":"storage","revision":1,"item":"r1000","delta":1,"instances":["unique"]}]).ok,"instance cannot occupy storage twice")
	check(not u.transact(2,"overflow","dorm",[{"op":"storage","revision":1,"item":"r1000","delta":8}]).ok,"overcapacity rejects")
	check(not u.transact(999,"unbound","dorm",[{"op":"policy","revision":0,"value":"Open"}]).ok,"stale unbound peer rejected")
	var forged: Dictionary = u.account(2).profile.duplicate(true);forged.dorm.policy="Open";forged.dollars=9999
	check(u.transact(2,"metadata-forge","metadata",[forged]).ok,"metadata merge")
	check(u.account(2).profile.dorm.policy=="Private" and u.account(2).profile.dollars==137,"metadata cannot overwrite ownership/privacy/economy")
	var failed := MemoryLedger.new();failed.reject=true
	check(not failed.bind(3,a,secret,initial()).ok and failed.bindings.is_empty() and failed.state.accounts.is_empty(),"failed first enrollment publishes no binding")
	_check_furniture(a, secret)
	print("Synthetic in-memory authority checks: ",checks)
	quit()

