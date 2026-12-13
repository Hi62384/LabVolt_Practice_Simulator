extends RefCounted
# Optional schema 1. Persist EEPROM protection/bytes, measured resistors and
# adjustable-passive settings, never running firmware or solver history.
const LIMIT := 786432
static func whole(value: Variant,maximum: int) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value)>=0 and float(value)<=maximum and float(value)==floor(float(value))
static func passive_valid(state: Variant) -> bool:
	if not state is Dictionary or state.size()!=3 or state.get("schema")!=1 or state.get("model")!="adjustable_passive":return false
	var setting: Variant=state.get("setting")
	return (setting is float or setting is int) and is_finite(float(setting)) and setting>=0 and setting<=1

# Only capture controls of actual adjustable devices, including nested packages.
static func passive_states(board: Dictionary) -> Dictionary:
	var result := {}
	var catalog=load("res://scripts/electronics_catalog.gd")
	var model_helper=load("res://scripts/electronics/component_values/adjustable_passive.gd")
	for device in load("res://scripts/breadboard_model.gd").devices(board):
		var model: Dictionary=catalog.simulation_entry(str(device.part.type))
		if not model_helper.supports(model):continue
		var state: Dictionary=device.part.duplicate()
		state.merge(board.get("controls",{}).get(device.id,{}),true)
		var setting: float=model_helper.setting(model,model_helper.value(model,state))
		result[device.id]={"schema":1,"model":"adjustable_passive","setting":setting}
	return result

# Assign real stock identities before deployment, respecting reserved/dorm stock.
# Avoid generating a new identity for an already allocated instance.
static func ensure_adjustable(profile: Dictionary,design: Dictionary,unavailable: Array=[]) -> bool:
	var defaults := design.duplicate(true)
	defaults.erase("controls")
	for part in defaults.get("parts",[]):part.erase("setting")
	var states := passive_states(defaults)
	if states.is_empty():return false
	var wanted := {}
	var templates := {}
	for part in design.get("parts",[]):
		var root := "board/"+str(part.id)
		var runtime := {}
		for device in states:
			if device==root or device.begins_with(root+"/"):
				runtime["board/unit"+str(device).trim_prefix(root)]=states[device]
		if runtime.is_empty():continue
		wanted[part.type]=int(wanted.get(part.type,0))+1
		templates[part.type]=runtime
	var owned: Dictionary=profile.get("component_instances",{}).duplicate(true)
	var changed := false
	for type in wanted:
		var available := int(profile.get("inventory",{}).get(type,0))
		var total := 0
		var free := 0
		for id in owned:
			if owned[id].type!=type:continue
			total+=1
			if id not in unavailable:free+=1
		while free<int(wanted[type]) and total<available and owned.size()<1000:
			var id := Crypto.new().generate_random_bytes(16).hex_encode()
			while owned.has(id):id=Crypto.new().generate_random_bytes(16).hex_encode()
			owned[id]={"type":type,"root":"board/unit","component_runtime":templates[type].duplicate(true)}
			free+=1;total+=1;changed=true
	if changed:profile.component_instances=owned
	return changed

static func valid(runtime: Variant) -> bool:
	if not runtime is Dictionary or runtime.size()>64 or var_to_bytes(runtime).size()>LIMIT:return false
	for id in runtime:
		if not id is String or id.is_empty() or id.length()>256:return false
		var state=runtime[id]
		if preload("res://scripts/physical_resistors.gd").valid(state) or passive_valid(state):continue
		if not state is Dictionary or state.get("schema")!=1 or state.get("model")!="eeprom25":return false
		for key in state:
			if key not in ["schema","model","memory","status"]:return false
		if not state.get("memory") is Dictionary or state.memory.size()>32768 or not whole(state.get("status"),255):return false
		for address in state.memory:
			if not address is String or not address.is_valid_int() or str(int(address))!=address or not whole(int(address),32767) or not whole(state.memory[address],255):return false
	return true
static func registry(value: Variant,stock: Dictionary) -> bool:
	if not value is Dictionary or value.size()>1000:return false
	var counts := {}
	for id in value:
		if not id is String or id.is_empty() or id.length()>96:return false
		var item=value[id]
		if not item is Dictionary or not item.get("type") is String or not item.get("root") is String or not item.root.begins_with("board/") or item.root.length()>256:return false
		for key in item:
			if key not in ["type","root","component_runtime"]:return false
		if not valid(item.get("component_runtime")):return false
		for device in item.component_runtime:
			if device!=item.root and not device.begins_with(item.root+"/"):return false
		counts[item.type]=int(counts.get(item.type,0))+1
		if counts[item.type]>int(stock.get(item.type,0)):return false
	return true
static func capture(states: Dictionary) -> Dictionary:
	var result := {}
	for id in states:
		if passive_valid(states[id]):result[str(id)]=states[id].duplicate(true);continue
		if states[id] is Dictionary and preload("res://scripts/physical_resistors.gd").valid(states[id].get("resistor")):
			result[str(id)]=states[id].resistor.duplicate(true);continue
		if not states[id] is Dictionary or not states[id].has("memory"):continue
		result[str(id)]={"schema":1,"model":"eeprom25","memory":states[id].memory.duplicate(true),"status":int(states[id].get("status",0))&0x8c}
	return result
static func restore(runtime: Dictionary) -> Dictionary:
	var result := {}
	if not valid(runtime):return result
	for id in runtime:
		if passive_valid(runtime[id]):continue # A knob is not firmware state.
		if preload("res://scripts/physical_resistors.gd").valid(runtime[id]):result[id]={"resistor":runtime[id].duplicate(true)}
		else:result[id]={"memory":runtime[id].memory.duplicate(true),"status":int(runtime[id].status)&0x8c}
	return result
static func materialize(profile: Dictionary,design: Dictionary,unavailable: Array = [],assign_unbound := true) -> Dictionary:
	var result := design.duplicate(true);result.component_runtime={};result.instance_ids={}
	var owned: Dictionary=profile.get("component_instances",{});var used := {}
	var sorted_ids: Array=owned.keys();sorted_ids.sort()
	var stored: Array=profile.get("dorm",{}).get("instances",[])+unavailable
	# Reserve explicitly chosen identities before filling any generic slots.
	var explicit := {}
	for part in design.get("parts",[]):
		var chosen := str(design.get("instance_ids",{}).get(str(part.id),""))
		if not chosen.is_empty() and chosen not in stored and owned.has(chosen) and owned[chosen].type==part.type:explicit[chosen]=str(part.id)
	for part in design.get("parts",[]):
		var selected := str(design.get("instance_ids",{}).get(str(part.id),""))
		if selected in stored or used.has(selected) or not owned.has(selected) or owned[selected].type!=part.type:selected=""
		if selected=="" and assign_unbound:
			for id in sorted_ids:
				if id not in stored and not used.has(id) and not explicit.has(id) and owned[id].type==part.type:selected=id;break
		if selected=="":continue
		used[selected]=true;result.instance_ids[str(part.id)]=selected
		var item: Dictionary=owned[selected];var root := "board/"+str(part.id)
		for device in item.component_runtime:result.component_runtime[root+str(device).trim_prefix(item.root)]=item.component_runtime[device].duplicate(true)
	# Explicit design edits take precedence; otherwise restore the owned knob.
	var devices := passive_states(result)
	for device in result.component_runtime:
		var saved: Variant=result.component_runtime[device]
		if not devices.has(device) or not passive_valid(saved):continue
		if not result.has("controls"):result.controls={}
		if not result.controls.has(device):result.controls[device]={}
		if not result.controls[device].has("setting"):
			var restored_setting: float=float(saved.setting)
			if str(device).count("/")==1:
				for part in result.parts:
					if "board/"+str(part.id)==device and part.has("setting"):restored_setting=float(part.setting);break
			result.controls[device].setting=restored_setting
	return result
# Save off-bench knob edits to owned instances, without assigning identities to
# unrelated components or replacing their EEPROM/calibration data.
static func _remember_kit_passives(profile: Dictionary,design: Dictionary,unavailable: Array) -> Dictionary:
	var settings := passive_states(design)
	if settings.is_empty():return {"ok":true,"board":design}
	ensure_adjustable(profile,design,unavailable)
	var assigned := materialize(profile,design,unavailable)
	var result := design.duplicate(true)
	var owned: Dictionary=profile.get("component_instances",{}).duplicate(true)
	for part in result.get("parts",[]):
		var root := "board/"+str(part.id)
		var leaves := {}
		for device in settings:
			if device==root or device.begins_with(root+"/"):leaves[device]=device
		if leaves.is_empty():continue
		var instance := str(assigned.get("instance_ids",{}).get(str(part.id),""))
		if not owned.has(instance):return {"ok":false,"error":"Not enough unreserved adjustable components"}
		if not result.has("instance_ids"):result.instance_ids={}
		result.instance_ids[str(part.id)]=instance
		var record: Dictionary=owned[instance]
		if not result.has("controls"):result.controls={}
		for device in leaves:
			var setting: float=float(assigned.get("controls",{}).get(device,{}).get("setting",settings[device].setting))
			var state := {"schema":1,"model":"adjustable_passive","setting":setting}
			record.component_runtime[record.root+str(device).trim_prefix(root)]=state
			result.controls[device]={"setting":setting}
	if not registry(owned,profile.inventory):return {"ok":false,"error":"Invalid adjustable component inventory"}
	profile.component_instances=owned
	return {"ok":true,"board":result}

static func sync_kit_adjustables(profile: Dictionary,previous: Dictionary,candidate: Dictionary,unavailable: Array=[]) -> Dictionary:
	var before: Dictionary=profile.get("component_instances",{}).duplicate(true)
	var prior := _remember_kit_passives(profile,previous,unavailable)
	if not prior.ok:
		profile.component_instances=before
		return prior
	var updated := candidate.duplicate(true)
	# Keep migrated bindings when a legacy board is edited for the first time.
	var previous_types := {}
	for part in previous.get("parts",[]):previous_types[str(part.id)]=str(part.type)
	if not updated.has("instance_ids"):updated.instance_ids={}
	for part in updated.get("parts",[]):
		var id := str(part.id)
		var instance := str(prior.board.get("instance_ids",{}).get(id,""))
		if previous_types.get(id,"")==str(part.type) and not instance.is_empty() and not updated.instance_ids.has(id) and instance not in updated.instance_ids.values():
			updated.instance_ids[id]=instance
	var next := _remember_kit_passives(profile,updated,unavailable)
	if not next.ok:profile.component_instances=before
	return next

static func retain(profile: Dictionary,board: Dictionary,states: Dictionary) -> String:
	var runtime := capture(states)
	# Preserve stored nonvolatile data if the active simulator has not published it yet.
	for device in board.get("component_runtime",{}):
		var prior: Variant=board.component_runtime[device]
		if not passive_valid(prior) and not runtime.has(device):runtime[device]=prior
	runtime.merge(passive_states(board),true)
	runtime.merge(preload("res://scripts/physical_resistors.gd").parameters(board),false)
	if not valid(runtime):return "Nonvolatile component state exceeds persistence limits"
	var owned: Dictionary=profile.get("component_instances",{}).duplicate(true)
	var ids: Dictionary=board.get("instance_ids",{}).duplicate(true);var assigned := {};var grouped := {}
	for part in board.get("parts",[]):
		var root := "board/"+str(part.id);var memory := {}
		for device in runtime:
			if device==root or device.begins_with(root+"/"):memory[device]=runtime[device]
		if memory.is_empty():continue
		var instance := str(ids.get(str(part.id),""))
		if assigned.has(instance) or not owned.has(instance) or owned[instance].type!=part.type:instance=""
		if instance=="":
			var candidates: Array=owned.keys();candidates.sort()
			for candidate in candidates:
				if not assigned.has(candidate) and owned[candidate].type==part.type:instance=candidate;break
		if instance=="":instance=Crypto.new().generate_random_bytes(16).hex_encode()
		assigned[instance]=true;ids[str(part.id)]=instance
		owned[instance]={"type":str(part.type),"root":root,"component_runtime":memory}
		grouped.merge(memory)
	if not registry(owned,profile.inventory):return "Nonvolatile instances exceed owned master stock"
	profile.component_instances=owned;board.instance_ids=ids;board.component_runtime=grouped
	return ""
static func selected(profile: Dictionary,items: Dictionary,excluded: Array=[]) -> Dictionary:
	var result := {};var counts := {};var owned: Dictionary=profile.get("component_instances",{})
	var ids: Array=owned.keys();ids.sort()
	for id in ids:
		var type: String=owned[id].type
		if id in excluded or int(counts.get(type,0))>=int(items.get(type,0)):continue
		result[id]=owned[id].duplicate(true);counts[type]=int(counts.get(type,0))+1
	return result

# Match Custom.materials: recipes consume raw leaves, including nested packages.
# The existing root/runtime schema already represents state below a package root.
static func _craft_slots(id: String,definitions: Dictionary,prefix: String,slots: Array) -> void:
	for part in definitions[id].parts:
		var path := prefix+str(part.id)
		if str(part.type).begins_with("ic:"):_craft_slots(str(part.type),definitions,path+"/",slots)
		else:slots.append({"type":str(part.type),"path":path})
static func craft(profile: Dictionary,id: String,definitions: Dictionary,reserved: Dictionary={}) -> String:
	var custom=load("res://scripts/custom_circuit.gd")
	var error: String=custom.validate(id,definitions)
	if error!="":return error
	var inventory: Dictionary=profile.get("inventory",{}).duplicate(true)
	var owned: Dictionary=profile.get("component_instances",{}).duplicate(true)
	if not registry(owned,inventory):return "Invalid owned component instances"
	if not reserved.get("counts",{}) is Dictionary or not reserved.get("instance_ids",[]) is Array:return "Invalid crafting availability"
	var counts: Dictionary=custom.materials(id,definitions)
	var excluded: Array=reserved.get("instance_ids",[])
	var exclusions := {}
	for instance in excluded:
		if not instance is String or exclusions.has(instance) or not owned.has(instance):return "Invalid crafting availability"
		exclusions[instance]=true
	var candidates := {};var generic := {};var ids: Array=owned.keys();ids.sort()
	for type in counts:
		var unavailable: Variant=reserved.get("counts",{}).get(type,0)
		if not whole(unavailable,100000):return "Invalid crafting availability"
		if int(inventory.get(type,0))-int(unavailable)<int(counts[type]):return "Recall deployed components first"
		var total := 0;var held := 0;candidates[type]=[]
		for instance in ids:
			if owned[instance].type!=type:continue
			total+=1
			if instance in excluded:held+=1
			else:candidates[type].append(instance)
		if held>int(unavailable):return "Invalid crafting availability"
		generic[type]=int(inventory.get(type,0))-total-maxi(0,int(unavailable)-held)
		if int(generic[type])<0:return "Recall deployed components first"
		if candidates[type].size()+int(generic[type])<int(counts[type]):return "Recall deployed components first"
	var slots: Array=[];_craft_slots(id,definitions,"",slots)
	var runtime := {};var consumed := [];var root := "board/crafted"
	for slot in slots:
		var type: String=slot.type
		if candidates[type].is_empty():
			if int(generic[type])<1:return "Crafting materials are unavailable"
			generic[type]-=1;continue
		# Same deterministic owned-instance preference as stock transfers.
		var instance: String=candidates[type].pop_front();var item: Dictionary=owned[instance]
		consumed.append(instance)
		for device in item.component_runtime:
			var target := root+"/"+str(slot.path)+str(device).trim_prefix(item.root)
			if runtime.has(target):return "Crafted component state identity conflict"
			runtime[target]=item.component_runtime[device].duplicate(true)
	if not valid(runtime):return "Crafted component state exceeds persistence limits"
	for instance in consumed:owned.erase(instance)
	for type in counts:inventory[type]=int(inventory.get(type,0))-int(counts[type])
	inventory[id]=int(inventory.get(id,0))+1
	if not consumed.is_empty():
		var package := Crypto.new().generate_random_bytes(16).hex_encode()
		while owned.has(package):package=Crypto.new().generate_random_bytes(16).hex_encode()
		owned[package]={"type":id,"root":root,"component_runtime":runtime}
	if not registry(owned,inventory):return "Crafted component instances exceed persistence limits"
	# Publish stock and ownership together only after the complete plan validates.
	profile.inventory=inventory;profile.component_instances=owned
	return ""
