extends RefCounted
# Per-fabricated-copy passive controls. Never mutate a shared blueprint or save
# transient electrical history. Only the host's real mounted runtime writes these.
const Passive=preload("res://scripts/electronics/component_values/adjustable_passive.gd")
const Fluid=preload("res://scripts/campus/facilities/circuit_studio/precision_fluid.gd")

static func valid(profile: Dictionary) -> bool:
	var saved: Variant=profile.get("invention_passive_settings",{})
	if not saved is Dictionary or saved.size()>64:return false
	if saved.is_empty():return true
	var definitions: Dictionary=profile.get("blueprints",{})
	var designs: Dictionary=profile.get("inventions",{})
	var model=load("res://scripts/campus/facilities/circuit_studio/assembly_model.gd")
	for id in saved:
		if not id is String or not designs.has(id):return false
		var slots: Variant=saved[id]
		var count := int(profile.get("invention_copies",{}).get(id,0))
		if not slots is Dictionary or slots.size()>count:return false
		var precision=load("res://scripts/campus/facilities/circuit_studio/precision_model.gd")
		if designs[id].get("version",1)==precision.VERSION:
			for slot in slots:
				if not slot is String or not slot.is_valid_int() or str(int(slot))!=slot or int(slot)<0 or int(slot)>=count:return false
				if not Fluid.valid_inventory(designs[id],slots[slot]):return false
			continue
		var mounted: Array=model.flattened(id,designs,definitions).filter(func(part):return part.type=="pcb" and part.has("pin_map"))
		if mounted.size()!=1:return false
		var bp: Dictionary=definitions.get(mounted[0].ref,{})
		for slot in slots:
			if not slot is String or not slot.is_valid_int() or str(int(slot))!=slot or int(slot)<0 or int(slot)>=count:return false
			if not Passive.valid_package_settings(slots[slot],bp.get("parts",[]),definitions):return false
	return true

static func apply_updates(profile: Dictionary,updates: Array) -> String:
	if updates.size()>48:return "Too many invention control updates"
	var previous: Dictionary=profile.get("invention_passive_settings",{}).duplicate(true)
	var candidate := previous.duplicate(true)
	for entry in updates:
		if not entry is Dictionary or not entry.get("id") is String or not entry.get("slot") is int or not entry.get("settings") is Dictionary:return "Invalid invention control update"
		var id: String=entry.id
		if not candidate.has(id):candidate[id]={}
		candidate[id][str(entry.slot)]=entry.settings.duplicate(true)
	profile.invention_passive_settings=candidate
	if not valid(profile):
		profile.invention_passive_settings=previous
		return "Invalid invention passive settings"
	return ""
