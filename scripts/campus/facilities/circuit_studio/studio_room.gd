class_name CircuitStudioRoom
extends Node3D
## The workshop already provides the circuit maker, IC and PCB stations.
## Add only the invention bench and firmware console, sharing their adapter.

const Contract=preload("res://scripts/campus/facilities/circuit_studio/studio_contract.gd")
const Decor=preload("res://scripts/campus/presentation/decor/electronics_workshop.gd")
var adapter: CircuitStudioInteractionAdapter
var station_anchors: Dictionary={}
var mounted:=false

func build(owner_game: Node) -> bool:
	if mounted:return true
	var record:=Contract.room_record()
	if not Contract.valid_room_record(record):return false
	var shop: Node=owner_game.get("shop_room")
	if not is_instance_valid(shop):return false
	adapter=shop.get("workshop")
	if not is_instance_valid(adapter) or adapter.room_id!=Contract.ROOM_ID:return false
	for station in adapter.stations.values():
		if is_instance_valid(station):station_anchors[str(station.get_meta("action",""))]=station
	for action in ["prototype_bench","ic_builder","pcb_builder"]:
		if not station_anchors.has(action):return false
	var manifest: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(Contract.MANIFEST_PATH))
	name="InventionWorkshopContent"
	set_meta("room_id",Contract.ROOM_ID)
	var decor:=Decor.new();add_child(decor)
	for action in ["assembly_table","firmware_console"]:
		var at:=Contract.vector(manifest.workstations[action])
		var bench:=decor.build_station(Vector3(at.x,record.center[1],at.z),action,"INVENTION ASSEMBLY" if action=="assembly_table" else "FIRMWARE CONSOLE")
		bench.rotation.y=PI
		var target:=StaticBody3D.new();target.name=action.to_pascal_case();target.position=at
		target.collision_layer=4;target.collision_mask=0
		var hit:=CollisionShape3D.new();var shape:=BoxShape3D.new();shape.size=Vector3(2.6,.38,1.03);hit.shape=shape;target.add_child(hit);add_child(target)
		station_anchors[action]=target
		adapter.register_station(target,action)
	decor.batch_static_props()
	mounted=adapter.route_complete()
	return mounted

func interact(target: Node) -> bool:
	return is_instance_valid(adapter) and adapter.interact(target)

func is_ready() -> bool:
	return mounted and is_instance_valid(adapter) and adapter.route_complete()
