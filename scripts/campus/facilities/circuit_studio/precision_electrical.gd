extends RefCounted
const Materials=preload("res://scripts/campus/facilities/circuit_studio/precision_materials.gd")
const Subparts=preload("res://scripts/campus/facilities/circuit_studio/precision_subparts.gd")
## Alternative physical frontend for the authoritative electronics catalogue.
## Pin identifiers are package ordinals, never renderer nodes or route vertices.
const Catalog=preload("res://scripts/electronics_catalog.gd")
const Custom=preload("res://scripts/custom_circuit.gd")
const Values=preload("res://scripts/electronics/component_values/values.gd")
const Devices=preload("res://scripts/device_models.gd")
const FirmwareSchema=preload("res://scripts/inventory_authority/firmware_schema.gd")
const IO=preload("res://scripts/io_devices/controls.gd")
const ACTUATORS: Array[String]=["dc_motor","servo","generator","coil","solenoid","contact","commutator"]
const MAX_WIRES:=1024
const MAX_BENDS:=32
const STATE_FIELDS: Array[String]=["firmware","native_firmware","native_sources","code_files","run","pressed","setting","source_voltage","source_frequency","source_wave","io_input"]

static func catalogue(definitions: Dictionary={}) -> Array:
	# Only the construction browser is deduplicated. Saved IDs, shop stock,
	# pricing, custom circuit definitions and the authoritative solver stay intact.
	var result: Array=[]
	var entries:=Custom.catalog(definitions)
	var ids:=entries.keys();ids.sort()
	var representatives: Dictionary={}
	for id in ids:
		if str(id).begins_with("cv1:"):continue
		var model: Dictionary=entries[id]
		var kind:=str(model.get("kind",""))
		var family:=str(model.get("passive_family",""))
		var key: String=str(id)
		var label:=str(model.name)
		var preferred: String=""
		match kind:
			"R":
				key="resistor";label="Resistor";preferred="r1000_t5_w25"
			"L":
				key="inductor";label="Inductor";preferred="l1"
			"C","polar_cap":
				if family.is_empty():family="film" if kind=="C" else "electrolytic"
				key="capacitor:"+family
				label=str({"ceramic":"Ceramic capacitor","film":"Film capacitor (non-polar)","electrolytic":"Polarized electrolytic capacitor","bipolar":"Non-polar electrolytic capacitor","supercap":"Supercapacitor"}.get(family,"Capacitor"))
				preferred=str({"ceramic":"passive_ceramic_10e-10","film":"passive_film_10e-8","electrolytic":"passive_electrolytic_10e-5","bipolar":"passive_bipolar_10e-5","supercap":"passive_supercap_10e-1"}.get(family,""))
			"LED":
				if model.get("led_color_option",false):key="led";label="LED";preferred="led"
			"V":
				if id=="battery":label="DC battery"
			"pot":
				if id=="pot10k":label="Potentiometer"
		var row: Dictionary={"id":id,"name":label,"category":"Custom" if str(id).begins_with("ic:") else "Electrical","subcategory":subcategory(model),"entry":model}
		if not representatives.has(key) or id==preferred:representatives[key]=row
	for row in representatives.values():result.append(row)
	result.sort_custom(func(a,b):return str(a.name).nocasecmp_to(str(b.name))<0)
	return result

static func catalog(definitions: Dictionary={}) -> Dictionary:
	return Custom.catalog(definitions)

static func subcategory(model: Dictionary) -> String:
	var kind:=str(model.get("kind",""))
	if kind=="module":return "Custom PCBs" if model.get("category","")=="PCB" else "Custom ICs"
	if kind in ["V","portable_source","solar_panel"]:return "Power sources"
	if kind in ["R","C","L","polar_cap","variable_resistor","variable_cap","variable_inductor","signal_transformer"]:return "Passive components"
	if kind in ["D","LED","bjt","photodiode","photoresistor"]:return "Semiconductors and sensors"
	if kind in ["controller","native_controller"]:return "Programmable components"
	if kind in ["button","toggle","pot"] or not IO.defaults(kind).is_empty():return "Switches and inputs"
	if kind in ["io_motor","io_vibration","io_servo","io_relay","io_bridge","speaker","buzzer"]:return "Actuators"
	if model.get("category","")=="Output":return "Displays and outputs"
	if kind=="logic" or kind in ["flip74","shift595"]:return "Logic"
	if kind=="opamp" or kind=="timer555":return "Analog ICs"
	return "Integrated circuits"

static func make_part(catalog_id: String,at: Vector3=Vector3(0,.05,0),definitions: Dictionary={}) -> Dictionary:
	var model: Dictionary=Custom.catalog_entry(definitions.get(catalog_id)) if catalog_id.begins_with("ic:") else Catalog.simulation_entry(catalog_id)
	if model.is_empty():return {}
	var size:=default_dimensions(model)
	if catalog_id.begins_with("ic:"):
		var footprint: Dictionary=definitions.get(catalog_id,{}).get("footprint",{})
		if not footprint.is_empty():size=Vector3(float(footprint.get("width",8))*.00254,maxf(.005,float(footprint.get("body_height_mm",25))*.001),float(footprint.get("height",8))*.00254)
	return {"id":"part:"+Crypto.new().generate_random_bytes(12).hex_encode(),"type":"electrical","name":str(model.name).left(80),"material":"abs","position":[at.x,at.y,at.z],"rotation":[0.0,0.0,0.0],"dimensions":[size.x,size.y,size.z],"parameters":{"catalog_id":catalog_id}}

static func component(catalog_id: String,at: Vector3=Vector3(0,.05,0),definitions: Dictionary={}) -> Dictionary:
	return make_part(catalog_id,at,definitions)

static func default_dimensions(model: Dictionary) -> Vector3:
	var kind:=str(model.get("kind",""));var count:int=model.get("pins",[]).size()
	if kind in ["R","D","L"]:return Vector3(.04,.012,.014)
	if kind in ["C","polar_cap","LED","photodiode"]:return Vector3(.02,.03,.02)
	if kind in ["V","portable_source"]:return Vector3(.07,.045,.045)
	if kind=="native_controller":return Vector3(.10,.025,.07)
	if kind=="module" and model.get("category","")=="PCB":return Vector3(.10,.025,.08)
	if kind in ["speaker","buzzer","io_motor","io_servo","io_vibration"]:return Vector3(.05,.045,.045)
	if model.get("category","")=="Output":return Vector3(.065,.025,.045)
	return Vector3(maxf(.025,minf(.14,float(count)*.004)),.02,.03)

static func entry(part: Dictionary,definitions: Dictionary={}) -> Dictionary:
	var kind:=str(part.get("type",""))
	if kind=="electrical":
		var id:=str(part.get("parameters",{}).get("catalog_id",""))
		return Custom.catalog_entry(definitions.get(id)) if id.begins_with("ic:") else Catalog.simulation_entry(id)
	if kind=="attachment_hook":return {"name":"Attachment hook","kind":"material_hook","pins":["Hook"],"rating":"Conducts through its mounted material"}
	if kind in ACTUATORS:
		var pins: Array=["+","−"]
		if kind=="servo":pins=["VCC","GND","SIGNAL"]
		if kind=="commutator":pins=["Brush +","Brush −","Winding A","Winding B"]
		return {"name":str(part.get("name",kind.capitalize())),"kind":kind,"category":"Electrical","pins":pins,"price":20,"rating":"Coupled electromechanical educational model"}
	return {}

static func is_electrical(part: Dictionary) -> bool:
	return str(part.get("type",""))=="electrical" or str(part.get("type","")) in ACTUATORS

static func part_error(part: Dictionary,definitions: Dictionary={}) -> String:
	if str(part.get("type",""))!="electrical":return ""
	if not part.get("parameters") is Dictionary:return "Electrical component requires parameters"
	var parameters: Dictionary=part.parameters
	if parameters.size()>STATE_FIELDS.size()+1 or not parameters.get("catalog_id") is String:return "Invalid electrical parameters"
	for key in parameters:
		if key!="catalog_id" and key not in STATE_FIELDS:return "Unknown electrical property: "+str(key)
	var id:=str(parameters.catalog_id)
	var model:=entry(part,definitions)
	if model.is_empty():return "Unknown electrical component"
	if id.begins_with("ic:"):
		var error:=Custom.validate(id,definitions)
		if not error.is_empty():return error
	if not FirmwareSchema.part(parameters):return "Invalid firmware image or source"
	if parameters.has("native_firmware") and (model.get("kind","")!="native_controller" or parameters.native_firmware.get("board","")!=model.get("board","")):return "Compiled firmware targets a different controller"
	if parameters.has("firmware"):
		if not parameters.firmware is String or parameters.firmware.length()>8192:return "Invalid controller program"
		if not preload("res://scripts/firmware_runtime.gd").compile(parameters.firmware).ok:return "Controller program does not compile"
	for key in ["run","pressed"]:
		if parameters.has(key) and not parameters[key] is bool:return "Invalid "+key
	for key in ["setting","source_voltage","source_frequency","source_wave"]:
		if not parameters.has(key):continue
		var value: Variant=parameters[key]
		if not (value is int or value is float) or not is_finite(float(value)):return "Invalid "+key
		if key=="setting" and (value<0 or value>1):return "Setting must be between zero and one"
		if key=="source_voltage" and (value<0 or value>30):return "Source voltage is outside supported range"
		if key=="source_frequency" and (value<.1 or value>200):return "Source frequency is outside supported range"
		if key=="source_wave" and (value!=floor(value) or value<0 or value>=preload("res://scripts/electronics/portable_sources.gd").WAVES.size()):return "Invalid waveform"
	if parameters.has("io_input"):
		var issue: String=preload("res://scripts/io_devices/host_adapter.gd").validate_controls({"input":parameters.io_input},{"input":str(model.get("kind",""))})
		if not issue.is_empty():return issue
	return ""

static func property_schema(part: Dictionary,definitions: Dictionary={}) -> Dictionary:
	if str(part.get("type",""))!="electrical":return {}
	var model:=entry(part,definitions)
	var fields:=Values.editable_fields(model)
	if model.get("source_mode","") in ["battery_adjustable","battery_generator_adjustable"] and fields.has("value"):
		fields.value.value=float(model.get("maximum",30.0))
	if model.get("led_color_option",false):
		var catalog_entries:=Catalog.all()
		var options: Array=[]
		for id in catalog_entries:
			if catalog_entries[id].get("led_color_option",false):options.append(id)
		var selected:=str(Values.resolve(str(part.parameters.catalog_id),catalog_entries).get("base_id",part.parameters.catalog_id))
		fields.color={"label":"LED colour","options":options,"value":selected}
	return fields

static func configure_property(part: Dictionary,key: String,value: Variant,definitions: Dictionary={}) -> Dictionary:
	if str(part.get("type",""))!="electrical":return {"ok":false,"error":"Not an electrical catalogue component"}
	var current:=entry(part,definitions)
	var id:=str(part.parameters.catalog_id)
	var base_catalog:=Catalog.all()
	var resolved:=Values.resolve(id,base_catalog)
	var base_id:=str(resolved.get("base_id",id))
	if current.get("fixed_catalog_variant",false) and current.get("kind","") not in ["C","polar_cap"]:
		base_id=str({"R":"r1000","L":"l1"}.get(str(current.get("kind","")),base_id))
	if not base_catalog.has(base_id):return {"ok":false,"error":"This package has no editable electrical ratings"}
	var settings: Dictionary={}
	for field in Values.fields(base_catalog[base_id]):
		if current.has(field):settings[str(field)]=current[field]
	if current.get("source_mode","") in ["battery_adjustable","battery_generator_adjustable"]:
		settings.value=float(current.get("maximum",30.0))
		var minimum:=float(current.get("minimum",0.0))
		if key=="value":value=maxf(float(value),minimum)
		if key=="minimum":value=minf(float(value),float(settings.value))
	if key=="color" and current.get("led_color_option",false):
		if not value is String or not base_catalog.get(value,{}).get("led_color_option",false):return {"ok":false,"error":"Choose a supported LED colour"}
		base_id=str(value)
	else:settings[key]=value
	var configured:=Values.configure(base_id,settings,base_catalog)
	if not configured.get("ok",false):return configured
	var copy:=part.duplicate(true)
	copy.parameters.catalog_id=configured.id
	return {"ok":true,"part":copy,"error":""}

## Local mounting height of a horizontal axial package. Keep its body
## circular at nonuniform dimensions and rest the body on the work surface.
static func axial_center(model: Dictionary,size: Vector3) -> float:
	var kind:=str(model.get("kind",""))
	var family:=str(model.get("worker_model",kind)) if kind=="worker_model" else kind
	var radial:=minf(size.y,size.z)
	if family=="fuse":return -size.y*.5+radial*.315
	if family in ["R","D","diode","zener","tvs"]:return -size.y*.5+radial*.3434
	if family=="L":return -size.y*.5+maxf(size.y*.3,radial*.37)
	return 0.0

## A structural block can be wired across its two marked local X faces.
## This is a bulk-resistance approximation; touching blocks do not implicitly
## connect circuits. Solver bounds keep extremely good insulators/conductors stable.
static func material_model(part: Dictionary) -> Dictionary:
	if part.get("type","")!="structural_block":return {}
	var conductivity:=Materials.property_value(str(part.get("material","")),"Conductivity")
	if conductivity<=0.0 or not is_finite(conductivity):return {}
	var dimensions:=_vector(part.get("dimensions",[.1,.1,.1]))
	var resistance:=clampf(dimensions.x/maxf(1e-30,conductivity*dimensions.y*dimensions.z),.000001,1e9)
	return {"kind":"material_resistor","pins":["Bulk −X","Bulk +X"],"resistance":resistance,"rating":"Approximate bulk resistance between opposite X faces"}

static func wired_ids(design: Dictionary) -> Dictionary:
	var ids: Dictionary={}
	for wire in design.get("wires",[]):
		ids[str(wire.a.part)]=true;ids[str(wire.b.part)]=true
	return ids

static func terminals(part: Dictionary,definitions: Dictionary={}) -> Array:
	var model:=material_model(part) if part.get("type","")=="structural_block" else entry(part,definitions)
	if model.is_empty():return []
	var size:=_vector(part.get("dimensions",[.04,.02,.03]))
	var names: Array=model.get("pins",[]);var out: Array=[]
	var kind:=str(model.get("kind",""))
	var package: Dictionary=definitions.get(str(part.get("parameters",{}).get("catalog_id","")),{})
	var physical: bool=kind=="module" and preload("res://scripts/package_editor/package_geometry.gd").explicit_pins(package)
	for i in names.size():
		var position: Vector3
		if kind=="material_hook":position=Vector3(0,size.y*.5,0)
		elif physical:
			var pin: Vector2i=preload("res://scripts/package_editor/package_geometry.gd").position(package.pins[i])
			position=Vector3((float(pin.x+.5)/maxf(1,float(package.footprint.width))-.5)*size.x,size.y*.25,(float(pin.y+.5)/maxf(1,float(package.footprint.height))-.5)*size.z)
		elif names.size()==2:
			position=Vector3(size.x*(-.5 if i==0 else .5),axial_center(model,size),0)
		elif names.size()<=4 and kind not in ["module","commutator"]:
			position=Vector3((float(i)/maxf(1,names.size()-1)-.5)*size.x*.8,-size.y*.2,size.z*.5)
		else:
			var left_count:=ceili(names.size()/2.0)
			var side:=0 if i<left_count else 1
			var index:=i if side==0 else names.size()-1-i
			var count:=left_count if side==0 else names.size()-left_count
			position=Vector3((float(index+.5)/maxf(count,1)-.5)*size.x,size.y*-.1,size.z*(-.5 if side==0 else .5))
		out.append({"id":"p%d"%i,"label":str(names[i]),"position":position,"index":i})
	return out

## Preserve existing wired bulk terminals, without offering new bulk pins.
static func visible_terminals(part: Dictionary,design: Dictionary,definitions: Dictionary={}) -> Array:
	var pins:=terminals(part,definitions)
	if part.type!="structural_block":return pins
	var used: Dictionary={}
	for wire in design.get("wires",[]):
		for endpoint in [wire.a,wire.b]:
			if endpoint.part==part.id:used[endpoint.pin]=true
	return pins.filter(func(t):return used.has(t.id))

## Approximate conduction through a homogeneous structural block. Two
## contacts use a direct distance-based resistance; three or more use a
## shared lumped body node. Hooks on different objects are not shorted.
static func hook_resistors(design: Dictionary) -> Array:
	var lookup: Dictionary={}
	var mounts: Dictionary={}
	var used:=wired_ids(design)
	for part in design.get("parts",[]):lookup[part.id]=part
	for joint in design.get("joints",[]):
		if joint.kind not in ["fixed","rotor","hinge"] or not lookup.has(joint.a) or not lookup.has(joint.b):continue
		if lookup[joint.b].type!="attachment_hook" or not used.has(joint.b):continue
		if lookup[joint.a].type not in ["structural_block","shaft","rotor","crankshaft","pulley","sprocket","spur_gear","helical_gear","bevel_gear","face_gear","worm","worm_wheel","internal_gear","rack"]:continue
		if not mounts.has(joint.a):mounts[joint.a]=[]
		mounts[joint.a].append(joint.b)
	var result: Array=[]
	for parent_id in mounts:
		var parent: Dictionary=lookup[parent_id]
		var conductivity:=Materials.property_value(str(parent.material),"Conductivity")
		if not is_finite(conductivity) or conductivity<=0.0:continue
		var size:=_vector(parent.dimensions)
		var volume:=size.x*size.y*size.z
		var ids: Array=mounts[parent_id]
		if ids.size()==2:
			var a: Dictionary=lookup[ids[0]];var b: Dictionary=lookup[ids[1]]
			var distance:=maxf(_vector(a.position).distance_to(_vector(b.position)),.0001)
			var area:=minf(volume/distance,minf(size.x*size.y,minf(size.x*size.z,size.y*size.z)))
			var resistance:=clampf(distance/maxf(1e-30,conductivity*area),.000001,1e9)
			result.append({"id":str(parent_id)+"/hook_pair","a":str(a.id)+"/p0","b":str(b.id)+"/p0","value":resistance})
		elif ids.size()>2:
			for id in ids:
				var hook: Dictionary=lookup[id]
				var distance:=maxf(_vector(hook.position).distance_to(_vector(parent.position)),.0001)
				var area:=minf(volume/(2.0*distance),minf(size.x*size.y,minf(size.x*size.z,size.y*size.z)))
				var resistance:=clampf(distance/maxf(1e-30,conductivity*area),.000001,1e9)
				result.append({"id":str(id)+"/mount","a":str(id)+"/p0","b":str(parent_id)+"/hook_body","value":resistance})
	return result

static func terminal_position(part: Dictionary,pin: String,definitions: Dictionary={}) -> Vector3:
	for terminal in terminals(part,definitions):
		if terminal.id==pin:
			return _vector(part.position)+Basis.from_euler(_vector(part.rotation)*PI/180.0)*terminal.position
	return Vector3.INF

static func _vector(raw: Array) -> Vector3:
	return Vector3(float(raw[0]),float(raw[1]),float(raw[2]))

static func node(endpoint: Dictionary,prefix: String="board/") -> String:
	return prefix+str(endpoint.part)+"/"+str(endpoint.pin)

static func new_wire(a: Dictionary,b: Dictionary,points: Array=[],color: String="49cdb8",thickness: float=.002) -> Dictionary:
	return {"id":"wire:"+Crypto.new().generate_random_bytes(12).hex_encode(),"a":a.duplicate(true),"b":b.duplicate(true),"points":points.duplicate(true),"color":color,"thickness":thickness}

static func wire_error(design: Dictionary,definitions: Dictionary={}) -> String:
	var wires: Variant=design.get("wires",[])
	if not wires is Array or wires.size()>MAX_WIRES:return "Too many electrical wires"
	var defs:=definitions.duplicate(true);defs.merge(design.get("definitions",{}),true)
	var pins: Dictionary={};var seen: Dictionary={};var pairs: Dictionary={}
	for part in design.get("parts",[]):
		if not part is Dictionary:continue
		pins[str(part.get("id",""))]=terminals(part,defs).map(func(t):return str(t.id))
	for wire in wires:
		if not wire is Dictionary or wire.size()!=6:return "Invalid electrical wire"
		if not _stable_id(wire.get("id"),"wire:") or seen.has(wire.id):return "Invalid or duplicate wire identity"
		seen[wire.id]=true
		for field in ["a","b"]:
			var endpoint: Variant=wire.get(field)
			if not endpoint is Dictionary or endpoint.size()!=2 or not endpoint.get("part") is String or not endpoint.get("pin") is String:return "Invalid wire terminal"
			if not pins.has(endpoint.part) or endpoint.pin not in pins[endpoint.part]:return "Wire terminal no longer exists"
		var a:=node(wire.a);var b:=node(wire.b)
		if a==b:return "A wire needs two different terminals"
		var key:=a+"|"+b if a<b else b+"|"+a
		if pairs.has(key):return "Terminals are already connected"
		pairs[key]=true
		if not wire.get("points") is Array or wire.points.size()>MAX_BENDS:return "Too many wire routing points"
		for point in wire.points:
			if not point is Array or point.size()!=3:return "Invalid 3D wire route"
			for value in point:
				if not (value is int or value is float) or not is_finite(float(value)) or absf(float(value))>100:return "Wire route exceeds construction space"
		var colour: Variant=wire.get("color")
		if not colour is String or not Color.html_is_valid(colour) or colour.trim_prefix("#").length() not in [6,8]:return "Invalid wire colour"
		var width: Variant=wire.get("thickness")
		if not (width is int or width is float) or not is_finite(float(width)) or width<.0001 or width>.05:return "Wire diameter must be 0.1–50 mm"
	return ""

static func _stable_id(value: Variant,prefix: String) -> bool:
	if not value is String or not value.begins_with(prefix) or value.length()!=prefix.length()+24:return false
	for c in value.substr(prefix.length()):
		if c not in "0123456789abcdef":return false
	return true

static func definitions_error(definitions: Variant) -> String:
	if not definitions is Dictionary or definitions.size()>128:return "Invalid embedded circuit library"
	for id in definitions:
		if not id is String or not id.begins_with("ic:"):return "Invalid embedded circuit identity"
		var error:=Custom.validate(id,definitions)
		if not error.is_empty():return error
	return ""

static func capture_definitions(catalog_id: String,definitions: Dictionary) -> Dictionary:
	var out: Dictionary={}
	if not catalog_id.begins_with("ic:") or not Custom.validate(catalog_id,definitions).is_empty():return out
	var pending: Array=[catalog_id]
	while not pending.is_empty():
		var id: String=pending.pop_back()
		if out.has(id):continue
		out[id]=definitions[id].duplicate(true)
		for part in definitions[id].parts:
			if str(part.type).begins_with("ic:"):pending.append(str(part.type))
	return out

static func to_board(design: Dictionary,definitions: Dictionary={}) -> Dictionary:
	var defs:=definitions.duplicate(true);defs.merge(design.get("definitions",{}),true)
	var used: Dictionary={}
	for part in design.get("parts",[]):
		var id:=str(part.get("parameters",{}).get("catalog_id",""))
		if id.begins_with("ic:"):used.merge(capture_definitions(id,defs),true)
	var board: Dictionary={"version":1,"rows":60,"parts":[],"wires":[],"ports":["P1","N1","A1","F1"],"precision_network":true,"precision_components":[],"definitions":used,"controls":{},"io_controls":{},"precision_feedback":{}}
	board.precision_hook_resistors=hook_resistors(design)
	var wired:=wired_ids(design)
	for part in design.get("parts",[]):
		if not is_electrical(part) and not (wired.has(part.id) and not material_model(part).is_empty()):continue
		board.precision_components.append(part.duplicate(true))
		if str(part.type)!="electrical":continue
		var state: Dictionary=part.parameters.duplicate(true)
		state.type=state.catalog_id;state.erase("catalog_id");state.id=part.id
		state.pins=terminals(part,defs).map(func(t):return str(part.id)+"/"+str(t.id))
		state.a=state.pins[0];state.b=state.pins[mini(1,state.pins.size()-1)]
		board.parts.append(state)
	for wire in design.get("wires",[]):board.wires.append([str(wire.a.part)+"/"+str(wire.a.pin),str(wire.b.part)+"/"+str(wire.b.pin)])
	return board

## Called only by BreadboardModel's explicit precision_network adapter. The
## normal breadboard path and every existing DeviceModels expansion are shared.
static func expand_board(board: Dictionary,prefix: String,voltages: Dictionary={},runtime: Dictionary={}) -> Dictionary:
	runtime=runtime.duplicate()
	runtime["__inputs"]=board.get("controls",{}).duplicate(true)
	runtime["__inputs"].merge(board.get("io_controls",{}),true)
	runtime["__programs"]=board.get("programs",{})
	var parts: Array=[];var wires: Array=[]
	for part in board.get("parts",[]):
		var nodes: Array=part.pins.map(func(pin):return prefix+str(pin))
		var id:=prefix+str(part.id)
		if str(part.type).begins_with("ic:"):
			var flat:=Custom.flatten(str(part.type),board.definitions,id+"/",nodes,voltages,runtime)
			parts.append_array(flat.parts);wires.append_array(flat.wires)
		else:
			var model:=Catalog.simulation_entry(str(part.type))
			var expanded:=Devices.expand(model,id,nodes,part,voltages,runtime)
			# Maximum brightness is an optical rating, not a series resistor.
			if model.get("kind","")=="LED":
				for primitive in expanded:
					if primitive.kind=="LED":primitive.ron=float(model.get("ron",10.0))
			parts.append_array(expanded)
	for part in board.get("precision_components",[]):
		if str(part.type)=="electrical":continue
		var id:=prefix+str(part.id)
		var nodes: Array=terminals(part).map(func(t):return id+"/"+str(t.id))
		if part.type=="structural_block":
			var model:=material_model(part)
			if nodes.size()==2 and not model.is_empty():
				parts.append({"id":id,"kind":"R","a":nodes[0],"b":nodes[1],"value":float(model.resistance)})
		else:parts.append_array(_actuator_parts(part,id,nodes,board.get("precision_feedback",{}).get(part.id,{})))
	for resistor in board.get("precision_hook_resistors",[]):
		parts.append({"id":prefix+str(resistor.id),"kind":"R","a":prefix+str(resistor.a),"b":prefix+str(resistor.b),"value":float(resistor.value)})
	for wire in board.wires:wires.append([prefix+str(wire[0]),prefix+str(wire[1])])
	return {"parts":parts,"wires":wires}

static func _actuator_parts(part: Dictionary,id: String,nodes: Array,feedback: Dictionary) -> Array:
	var p: Dictionary=part.get("parameters",{})
	var kind:=str(part.type)
	var nominal:=float(p.get("resistance",20.0 if kind=="servo" else 4.0))
	var effective:=Subparts.resistance(part,nominal)
	var resistance:=maxf(.001,float(feedback.get("resistance",effective)))
	var emf:=float(feedback.get("back_emf",0.0))
	if not is_finite(emf):emf=0.0
	if kind in ["dc_motor","generator"]:
		var inductance:=maxf(0.0,float(feedback.get("inductance",p.get("inductance",0.0))))
		if inductance>0.0:
			return [{"id":id,"kind":"L","a":nodes[0],"b":id+"/winding","value":inductance,"resistance":resistance},{"id":id+"/emf","kind":"V","a":id+"/winding","b":nodes[1],"value":emf,"resistance":0.0}]
		return [{"id":id,"kind":"V","a":nodes[0],"b":nodes[1],"value":emf,"resistance":resistance}]
	if kind in ["coil","solenoid"]:
		var inductance:=maxf(1e-9,float(feedback.get("inductance",p.get("inductance",.02))))
		var winding: Dictionary={"id":id,"kind":"L","a":nodes[0],"b":id+"/winding","value":inductance,"resistance":resistance}
		if kind=="coil" and feedback.has("mutuals"):
			var prefix:=id.trim_suffix(str(part.id))
			var mutual: Dictionary={}
			for other in feedback.mutuals:mutual[prefix+str(other)]=float(feedback.mutuals[other])
			if not mutual.is_empty():winding.mutuals=mutual
		return [winding,{"id":id+"/emf","kind":"V","a":id+"/winding","b":nodes[1],"value":emf,"resistance":0.0}]
	if kind=="servo":
		return [{"id":id,"kind":"R","a":nodes[0],"b":nodes[1],"value":resistance},{"id":id+"/signal","kind":"R","a":nodes[2],"b":nodes[1],"value":1e6}]
	if kind=="contact":
		return [{"id":id,"kind":"R","a":nodes[0],"b":nodes[1],"value":resistance if bool(feedback.get("closed",p.get("closed",false))) else float(p.get("off_resistance",1e12))}]
	if kind=="commutator":
		var closed:=bool(feedback.get("closed",true))
		var forward:=float(feedback.get("polarity",1.0))>=0
		return [{"id":id+"/brush_a","kind":"R","a":nodes[0],"b":nodes[2] if forward else nodes[3],"value":resistance if closed else float(p.get("off_resistance",1e12))},{"id":id+"/brush_b","kind":"R","a":nodes[1],"b":nodes[3] if forward else nodes[2],"value":resistance if closed else float(p.get("off_resistance",1e12))}]
	return []

static func price(part: Dictionary,definitions: Dictionary={}) -> int:
	var id:=str(part.get("parameters",{}).get("catalog_id",""))
	return Custom.price(id,definitions) if id.begins_with("ic:") else int(entry(part,definitions).get("price",20))

static func input_schema(part: Dictionary,definitions: Dictionary={}) -> Dictionary:
	var model:=entry(part,definitions);var kind:=str(model.get("kind",""))
	if kind in ["controller","native_controller"]:return {"kind":kind,"run":{"label":"Run program","type":"bool"}}
	if kind in ["button","toggle"]:return {"kind":kind,"pressed":{"label":"Pressed" if kind=="button" else "Closed","type":"bool"}}
	if kind=="pot" or kind in ["variable_resistor","variable_cap","variable_inductor","photoresistor","photodiode","solar_panel"]:return {"kind":kind,"setting":{"label":"Position" if kind=="pot" else "Setting","type":"number","minimum":0.0,"maximum":1.0,"step":.05}}
	if kind=="portable_source":
		var mode:=str(model.get("source_mode",""))
		var options: Array=["voltage"] if mode=="battery_adjustable" else ["wave"] if mode=="battery_generator" else ["voltage","frequency","wave"] if mode=="battery_generator_adjustable" else []
		if options.is_empty():return {}
		var result: Dictionary={"kind":mode,"source_adjust":{"label":"Adjust source","type":"action","options":options}}
		if "voltage" in options:
			var source=preload("res://scripts/electronics/portable_sources.gd")
			var low: float=source._minimum(model)
			var high: float=source._maximum(model)
			result.voltage={"minimum":low,"maximum":high,"steps":maxi(1,int(model.get("steps",60))),"initial":source._peak(model,{})}
		return result
	var defaults:=IO.defaults(kind)
	if not defaults.is_empty():return {"kind":kind,"state":defaults}
	return {}
