extends RefCounted
## A private station and host CPU barrier for a precision invention. It uses the
## same solver, stateful device models and compiled firmware path as a bench.
const Electrical=preload("res://scripts/campus/facilities/circuit_studio/precision_electrical.gd")
const Station=preload("res://scripts/campus/facilities/circuit_studio/precision_station.gd")
const Board=preload("res://scripts/breadboard_model.gd")
const NativeHost=preload("res://scripts/native_circuit_host.gd")
const IO=preload("res://scripts/io_devices/controls.gd")
const IOD=preload("res://scripts/io_devices/devices.gd")
const STEP:=.0005
const MAX_DURATION:=.2
var station: RefCounted
var native_host=NativeHost.new()
var native_transfer=preload("res://scripts/native_program_transfer.gd").new()
var design: Dictionary={}
var definitions: Dictionary={}
var error: String=""
var backlog:=0.0
var signals: Dictionary={}
var servo_states: Dictionary={}
var elapsed:=0.0
var _closed:=true
var _has_native:=false
var _native_revision:=-1
var _audio_board: Dictionary={}
var _audio_owners: Dictionary={}
var _integrated_signals: Dictionary={}
const Damage=preload("res://scripts/campus/facilities/circuit_studio/precision_damage.gd")
var damage: Dictionary={}
var _damage_models: Dictionary={}
const Materials=preload("res://scripts/campus/facilities/circuit_studio/precision_materials.gd")
var _wired_ids: Dictionary={}
var _electrical_damage_ids: Array=[]
var _idle_thermal_ids: Array=[]
var _thermal_contacts: Array=[]
var _thermal_clock:=0.0
var _nested_damage: Dictionary={}
const Flow=preload("res://scripts/campus/facilities/circuit_studio/precision_wire_flow.gd")
var wire_flow:=Flow.new()
var wire_damage: Dictionary={}
var _wire_ratings: Dictionary={}
var _wire_pairs: Dictionary={}
var _wire_links: Dictionary={}
var _wire_topology: Array=[]

func configure(blueprint: Dictionary,library: Dictionary={}) -> bool:
	close()
	error=""
	definitions=library.duplicate(true);definitions.merge(blueprint.get("definitions",{}),true)
	for part in blueprint.get("parts",[]):
		if not part is Dictionary:error="Invalid invention component";return false
		var issue:=Electrical.part_error(part,definitions)
		if not issue.is_empty():error=issue;return false
	error=Electrical.wire_error(blueprint,definitions)
	if not error.is_empty():return false
	design=blueprint.duplicate(true)
	station=Station.new()
	station.solver.primitive_limit=384
	station.solver.reuse_exact_dc=true
	station.committed=_on_committed
	station.portable_slot=true
	station.board=Electrical.to_board(design,definitions)
	station.board_epoch=1
	_wired_ids=Electrical.wired_ids(design)
	for part in design.get("parts",[]):
		var model:=Electrical.entry(part,definitions)
		var rating:=Damage.limits(part,model)
		if not rating.is_empty():
			damage[part.id]=Damage.initial()
			_damage_models[part.id]=rating
			if part.type=="structural_block" and not _wired_ids.has(part.id):_idle_thermal_ids.append(part.id)
			else:_electrical_damage_ids.append(part.id)
	_configure_thermal()
	_configure_wires()
	for device in Board.devices(station.board):
		var relative:=str(device.id).trim_prefix("board/")
		var model:=Electrical.Catalog.simulation_entry(str(device.part.type))
		if model.get("kind","")=="LED":station.led_resistance[relative]=float(model.get("ron",10.0))
		if not relative.contains("/"):continue
		var proxy:=Electrical.make_part(str(device.part.type))
		if proxy.is_empty():continue
		var rating:=Damage.limits(proxy,model)
		if not rating.is_empty():
			damage[relative]=Damage.initial();_damage_models[relative]=rating;_nested_damage[relative]=true
			_electrical_damage_ids.append(relative)
	var expanded:=Board.expand(station.board)
	_has_native=expanded.parts.any(func(p):return p.kind=="native_controller")
	_audio_board={"parts":[],"definitions":{}}
	for device in Board.devices(station.board):
		var model: Dictionary=Electrical.Catalog.simulation_entry(str(device.part.type))
		if model.get("kind","") not in ["speaker","buzzer","piezo"]:continue
		var relative:=str(device.id).trim_prefix("board/")
		_audio_board.parts.append({"id":relative,"type":str(device.part.type)})
		_audio_owners[device.id]=relative.split("/")[0]
		if _audio_owners.size()>=8:break
	var count: int=expanded.parts.filter(func(p):return p.kind not in ["controller","native_controller","stateful","io_device"]).size()
	var primitive_limit:=96 if _has_native else 384
	station.solver.primitive_limit=primitive_limit
	if count>primitive_limit:
		error="Invention expands to %d electrical primitives; this simulation supports %d. Reduce the active circuit size."%[count,primitive_limit]
		close()
		return false
	_closed=false
	return true

func close() -> void:
	native_host.close()
	if is_instance_valid(station):
		station.committed=Callable()
		station.release_native()
	station=null;backlog=0.0;elapsed=0.0
	design.clear();definitions.clear();signals.clear();servo_states.clear()
	_closed=true
	_has_native=false;_native_revision=-1
	_audio_board.clear();_audio_owners.clear()
	_integrated_signals.clear()
	damage.clear();_damage_models.clear();_nested_damage.clear()
	_wired_ids.clear();_electrical_damage_ids.clear();_idle_thermal_ids.clear();_thermal_contacts.clear();_thermal_clock=0.0
	wire_damage.clear();_wire_ratings.clear();_wire_pairs.clear();_wire_links.clear();_wire_topology.clear()
	wire_flow=Flow.new()

func step(dt: float,feedback: Dictionary={}) -> Dictionary:
	elapsed=0.0
	_integrated_signals.clear()
	if _closed or not is_instance_valid(station):return {"ok":false,"error":error if not error.is_empty() else "Electrical simulation is closed","elapsed":0.0,"signals":{}}
	if not is_finite(dt) or dt<0 or dt>MAX_DURATION:
		error="Electrical step must be non-negative and at most 200 ms"
		return {"ok":false,"error":error,"elapsed":0.0,"signals":{}}
	station.board.precision_feedback=feedback.duplicate(true)
	var before: float=station.solver.time
	if _has_native and (_native_revision!=int(station.revision) or not native_host.fault.is_empty()):
		native_host.refresh([station])
		_native_revision=int(station.revision)
	if not native_host.fault.is_empty():error=native_host.fault;return _step_result()
	if native_host.active:
		# Submitted time is owned here until the asynchronous instruction barrier
		# commits it. Never advance mechanics while firmware is still waiting.
		if backlog+dt>MAX_DURATION+1e-9:
			error="Native circuit queue is full; wait for the pending step"
			return _step_result()
		backlog+=dt
		if not station.result.get("ok",false):station.step(0.0)
		if has_pending_step():native_host.advance([station],[],STEP,false)
		# A chronological GPIO edge may commit only part of the requested CPU
		# quantum. Debit that real electrical time now, even while its worker
		# transaction is still pending, and continue polling that transaction.
		backlog=maxf(0.0,backlog-maxf(0.0,float(station.solver.time)-before))
	else:
		if dt==0.0:return _step_result()
		var count:=maxi(1,ceili(dt/STEP))
		var h:=dt/float(count)
		for i in count:
			station.step(h)
			if not station.result.get("ok",false):break
	elapsed=maxf(0.0,float(station.solver.time)-before)
	error=native_host.fault if not native_host.fault.is_empty() else str(station.result.get("error",""))
	return _step_result()

func _step_result() -> Dictionary:
	var reported:=signals.duplicate(true)
	if elapsed>0.0:
		for id in _integrated_signals:
			for field in ["current","voltage"]:reported[id][field]=float(_integrated_signals[id][field])/elapsed
	return {"ok":error.is_empty() and bool(station.result.get("ok",true)),"error":error,"time":float(station.solver.time),"elapsed":elapsed,"pending":has_pending_step(),"signals":reported}

func has_pending_step() -> bool:
	return native_host.active and (native_host.scheduler.waiting or backlog>=STEP-1e-10)

func _on_committed(dt: float) -> void:
	_update_wire_damage(dt)
	_update_damage(dt)
	_thermal_clock+=dt
	if _thermal_clock>=.02:
		_advance_thermal(_thermal_clock)
		_thermal_clock=0.0
	_update_signals(dt)
	for id in signals:
		if not _integrated_signals.has(id):_integrated_signals[id]={"current":0.0,"voltage":0.0}
		for field in ["current","voltage"]:_integrated_signals[id][field]+=float(signals[id].get(field,0.0))*dt

func advance(dt: float,feedback: Dictionary={}) -> Dictionary:
	return step(dt,feedback)

func _update_signals(dt: float) -> void:
	var voltage: Dictionary=station.result.get("v",{})
	var current: Dictionary=station.result.get("i",{})
	for part in design.get("parts",[]):
		if str(part.get("type","")) not in Electrical.ACTUATORS:continue
		var id:=str(part.id);var prefix:="board/"+id
		var rail:=float(voltage.get(prefix+"/p0",0))-float(voltage.get(prefix+"/p1",0))
		var state: Dictionary={"voltage":rail,"current":float(current.get(prefix,0)),"signal":0.0}
		if part.type=="servo":
			var decoder: Dictionary=servo_states.get(id,{"angle":float(part.parameters.get("initial_angle",90.0))})
			state.signal=float(voltage.get(prefix+"/p2",0))-float(voltage.get(prefix+"/p1",0))
			if rail>=float(part.parameters.get("voltage",5.0))*.8 and rail<=float(part.parameters.get("voltage",5.0))*1.25:
				IOD.servo_tick([prefix+"/p0",prefix+"/p1",prefix+"/p2"],voltage,decoder,rail,dt,float(part.parameters.get("speed",300.0)))
				if bool(decoder.get("signal_valid",false)):state.target_angle=float(decoder.get("target",90))
			else:decoder.clear()
			state.signal_valid=bool(decoder.get("signal_valid",false))
			servo_states[id]=decoder
		signals[id]=state

func set_input(id: String,command: Dictionary) -> bool:
	if _closed or not is_instance_valid(station):return false
	if command.has("device_path"):
		if not command.device_path is String or command.device_path.is_empty() or command.device_path.length()>512:return false
		id+="/"+str(command.device_path)
		command=command.duplicate(true);command.erase("device_path")
	var wanted:="board/"+id.trim_prefix("board/")
	for device in Board.devices(station.board):
		if device.id!=wanted:continue
		var part: Dictionary=device.part
		var model: Dictionary=Electrical.Catalog.simulation_entry(str(part.type))
		var kind:=str(model.get("kind",""))
		if kind=="native_controller":
			var control: Variant=command.get("native_control",command)
			if not control is Dictionary:return false
			var issue: String=native_transfer.apply(0,0,{"op":"native_control","id":wanted,"board_epoch":int(station.board_epoch),"controls":control},station)
			if not issue.is_empty():error=issue;return false
			return true
		if command.has("source_voltage"):
			if kind!="portable_source":return false
			var source=preload("res://scripts/electronics/portable_sources.gd")
			if not source._adjustable(model):return false
			var requested: Variant=command.source_voltage
			if not (requested is float or requested is int) or not is_finite(float(requested)):return false
			var low: float=source._minimum(model)
			var high: float=source._maximum(model)
			var increment: float=(high-low)/maxf(1.0,float(model.get("steps",60)))
			var accepted:=clampf(float(requested),low,high)
			if increment>0.0:accepted=clampf(low+snappedf(accepted-low,increment),low,high)
			var controls: Dictionary=station.board.controls.get(wanted,{}).duplicate(true)
			controls.source_voltage=accepted
			station.board.controls[wanted]=controls
			station.revision+=1
			return true
		if command.has("setting"):
			if kind not in ["pot","variable_resistor","variable_cap","variable_inductor","photoresistor","photodiode","solar_panel"]:return false
			var raw: Variant=command.setting
			if not (raw is float or raw is int) or not is_finite(float(raw)) or raw<0 or raw>1:return false
			station.board.controls[wanted]={"setting":float(raw)}
			station.revision+=1
			return true
		if kind in ["controller","native_controller"]:
			if command.has("run"):
				if not command.run is bool:return false
				if not station.board.has("programs"):station.board.programs={}
				var program: Dictionary=station.board.programs.get(wanted,{})
				program.run=command.run;station.board.programs[wanted]=program
			elif command.get("reset",false)==true:
				if kind=="controller":
					if station.firmware.has(wanted):station.firmware[wanted].reset()
				else:station.native_controls[wanted]={"reset":true}
			else:return false
			station.revision+=1
			return true
		if kind=="toggle" and command.has("pressed") and not command.has("toggle"):
			if not command.pressed is bool:return false
			station.board.controls[wanted]={"pressed":command.pressed};station.revision+=1;return true
		var action: Dictionary={"op":"input","id":wanted,"pressed":command.get("pressed",true),"hold":true,"reverse":command.get("reverse",false)}
		if kind=="portable_source":action.source_adjust=command.get("source_adjust","voltage")
		var defaults:=IO.defaults(kind)
		if not defaults.is_empty():
			var io_command:=command.duplicate(true)
			if kind=="io_encoder" and io_command.has("steps") and not io_command.has("op"):io_command.op="turn"
			io_command.revision=int(station.board.get("io_controls",{}).get(wanted,part.get("io_input",defaults)).get("revision",0))
			action.command=io_command
		var issue: String=station.apply(action)
		if not issue.is_empty():error=issue;return false
		return true
	return false

func input(id: String,command: Dictionary) -> bool:
	return set_input(id,command)

func input_states() -> Dictionary:
	var out: Dictionary={}
	if not is_instance_valid(station):return out
	for device in Board.devices(station.board):
		var part: Dictionary=device.part
		var model: Dictionary=Electrical.Catalog.simulation_entry(str(part.type))
		var kind:=str(model.get("kind",""))
		var manual:=Board.manual_input_type(str(part.type))
		var defaults:=IO.defaults(kind)
		if manual.is_empty() and defaults.is_empty() and kind not in ["controller","native_controller"]:continue
		var state:=defaults.duplicate(true)
		state.merge(part.get("io_input",{}),true)
		for field in ["pressed","setting","source_voltage","source_frequency","source_wave","run"]:
			if part.has(field):state[field]=part[field]
		state.merge(station.board.get("controls",{}).get(device.id,{}),true)
		state.merge(station.board.get("io_controls",{}).get(device.id,{}),true)
		state.merge(station.board.get("programs",{}).get(device.id,{}),true)
		state.erase("native_firmware");state.erase("firmware");state.erase("native_sources");state.erase("code_files")
		if kind in ["button","toggle"] and not state.has("pressed"):state.pressed=false
		if manual in ["pot10k","photodiode","photoresistor","solar_panel"] and not state.has("setting"):state.setting=.5 if manual=="pot10k" else .65
		if kind in ["variable_resistor","variable_cap","variable_inductor"] and not state.has("setting"):state.setting=preload("res://scripts/electronics/component_values/adjustable_passive.gd").default_setting(model)
		if kind=="portable_source" and not state.has("source_voltage"):state.source_voltage=preload("res://scripts/electronics/portable_sources.gd")._peak(model,state)
		out[str(device.id).trim_prefix("board/")]={"name":str(model.get("name",part.type)),"kind":kind,"state":state,"schema":Electrical.input_schema({"type":"electrical","parameters":{"catalog_id":str(part.type)}})}
	return out

func _configure_wires() -> void:
	var lookup: Dictionary={}
	for part in design.get("parts",[]):lookup[part.id]=part
	for wire in design.get("wires",[]):
		var a:=Electrical.terminal_position(lookup[wire.a.part],str(wire.a.pin),definitions)
		var b:=Electrical.terminal_position(lookup[wire.b.part],str(wire.b.pin),definitions)
		var length:=0.0
		var previous:=a
		for point in wire.get("points",[]):
			var p:=Electrical._vector(point)
			length+=previous.distance_to(p);previous=p
		length+=previous.distance_to(b)
		var rating:=Damage.wire_rating(float(wire.thickness),length)
		var signature:=Flow.key(Electrical.node(wire.a),Electrical.node(wire.b))
		_wire_pairs[wire.id]=signature
		_wire_ratings[wire.id]=rating
		_wire_links[signature]={"id":wire.id,"resistance":rating.resistance}
		wire_damage[wire.id]=Damage.initial()
		wire_damage[wire.id].current=0.0
		wire_damage[wire.id].rated_current=rating.current
		wire_damage[wire.id].resistance=rating.resistance
		wire_damage[wire.id].current_valid=false

## A mechanical disconnect is latched like thermal failure and is consumed
## by the next actual station solve. Reset reconstructs the original circuit.
func break_wire(id: String) -> void:
	if not wire_damage.has(id) or bool(wire_damage[id].failed):return
	wire_damage[id].failed=true
	wire_damage[id].health=0.0
	wire_damage[id].current=0.0
	wire_damage[id].current_valid=true
	wire_damage[id].warning="Failed open · Cable tension"
	station.failed_wire_pairs[_wire_pairs[id]]=true

func _update_wire_damage(dt: float) -> void:
	if wire_damage.is_empty() or not station.result.get("ok",false):return
	var links: Array=station.solved_wires
	if links!=_wire_topology:
		_wire_topology=links.duplicate(true)
		wire_flow.configure(links,_wire_links)
	var currents: Dictionary=wire_flow.measure(station.solved_parts,station.result)
	for id in wire_damage:
		var prior: Dictionary=wire_damage[id]
		var valid: bool=prior.failed or currents.get(id,{}).get("valid",false)
		var current: float=0.0 if prior.failed else float(currents.get(id,{}).get("current",0.0))
		if valid:
			wire_damage[id]=Damage.advance(prior,_wire_ratings[id],0.0,current,dt)
		wire_damage[id].current=current;wire_damage[id].current_valid=valid
		if wire_damage[id].failed:station.failed_wire_pairs[_wire_pairs[id]]=true

## Lumped thermal conduction through verified face attachments. Only links
## involving a structural block are added; no implicit electrical short.
## Two half-thickness resistances and the overlapping face area are used.
func _configure_thermal() -> void:
	var parts: Dictionary={}
	for part in design.get("parts",[]):parts[part.id]=part
	for edge in design.get("attachments",[]):
		var a: Dictionary=parts.get(edge.a,{})
		var b: Dictionary=parts.get(edge.b,{})
		if a.is_empty() or b.is_empty() or not damage.has(edge.a) or not damage.has(edge.b):continue
		if a.type!="structural_block" and b.type!="structural_block":continue
		var ka:=Materials.property_value(str(a.material),"Heat conduction")
		var kb:=Materials.property_value(str(b.material),"Heat conduction")
		if ka<=0.0 or kb<=0.0:continue
		var ax:=clampi(int(edge.a_face)/2,0,2)
		var bx:=clampi(int(edge.b_face)/2,0,2)
		var da:=Electrical._vector(a.dimensions)
		var db:=Electrical._vector(b.dimensions)
		var ba:=Basis.from_euler(Electrical._vector(a.rotation)*PI/180.0)
		var bb:=Basis.from_euler(Electrical._vector(b.rotation)*PI/180.0)
		var offset:=Electrical._vector(b.position)-Electrical._vector(a.position)
		var area:=1.0
		for j in 3:
			if j==ax:continue
			var half:=0.0
			for k in 3:half+=absf(ba[j].dot(bb[k]))*db[k]*.5
			var mid:=offset.dot(ba[j])
			area*=maxf(0.0,minf(da[j]*.5,mid+half)-maxf(-da[j]*.5,mid-half))
		if area<=0.0:continue
		var conductance:=area/maxf(1e-12,da[ax]*.5/ka+db[bx]*.5/kb)
		_thermal_contacts.append({"a":edge.a,"b":edge.b,"conductance":conductance})

func _advance_thermal(dt: float) -> void:
	for id in _idle_thermal_ids:
		if float(damage[id].temperature)>20.000001:
			damage[id]=Damage.advance(damage[id],_damage_models[id],0.0,0.0,dt)
	# Pairwise exact exponential exchange conserves energy and avoids
	# unstable explicit integration for tiny high-conductivity parts.
	for link in _thermal_contacts:
		var a: Dictionary=damage[link.a]
		var b: Dictionary=damage[link.b]
		var ca:=maxf(.00001,float(_damage_models[link.a].thermal_capacity))
		var cb:=maxf(.00001,float(_damage_models[link.b].thermal_capacity))
		var ta:=float(a.temperature)
		var tb:=float(b.temperature)
		var energy: float=(ta-tb)*(1.0-exp(-float(link.conductance)*dt*(1.0/ca+1.0/cb)))/(1.0/ca+1.0/cb)
		a.temperature=ta-energy/ca
		b.temperature=tb+energy/cb

func _update_damage(dt: float) -> void:
	if damage.is_empty() or not station.result.get("ok",false):return
	var currents: Dictionary=station.result.get("i",{})
	var voltages: Dictionary=station.result.get("v",{})
	var islands: Dictionary=station.result.get("islands",{})
	var primitive_by_id: Dictionary={}
	if not _nested_damage.is_empty():
		for primitive in station.solved_parts:primitive_by_id[str(primitive.id)]=primitive
	for id in _electrical_damage_ids:
		var prefix: String="board/"+str(id)
		var a:=prefix+"/p0"
		var b:=prefix+"/p1"
		if _nested_damage.has(id):
			var primitive: Dictionary=primitive_by_id.get(prefix,{})
			if not primitive.has("a") or not primitive.has("b"):continue
			a=str(primitive.a);b=str(primitive.b)
		var valid: bool=voltages.has(a) and voltages.has(b) and islands.get(a,"a")==islands.get(b,"b")
		var voltage:=float(voltages.get(a,0.0))-float(voltages.get(b,0.0)) if valid else 0.0
		var current:=float(currents.get(prefix,wire_flow.terminal_current.get(a,0.0))) if not _nested_damage.has(id) else float(currents.get(prefix,0.0))
		damage[id]=Damage.advance(damage[id],_damage_models[id],voltage,current,dt)
		if float(damage[id].health)<.999:station.component_health[id]=damage[id]
		if damage[id].failed:station.failed_components[id]=true

func _measurement(part: Dictionary,expanded: Array,device_states: Dictionary) -> Dictionary:
	var prefix:="board/"+str(part.id)
	var terminals:=Electrical.terminals(part,definitions)
	if terminals.size()<2:return {}
	var a:=prefix+"/p0";var b:=prefix+"/p1"
	var voltage: Dictionary=station.result.get("v",{})
	var islands: Dictionary=station.result.get("islands",{})
	var valid: bool=voltage.has(a) and voltage.has(b) and islands.get(a,"a")==islands.get(b,"b")
	var drop:=float(voltage.get(a,0))-float(voltage.get(b,0)) if valid else 0.0
	var current:=0.0
	var direct_current:=0.0
	var has_direct:=false
	var currents: Dictionary=station.result.get("i",{})
	var net: Dictionary=station.solver.topology.get("net",{})
	var target:=str(net.get(a,a))
	for primitive in expanded:
		var pid:=str(primitive.id)
		if pid!=prefix and not pid.begins_with(prefix+"/"):continue
		var amps:=float(currents.get(pid,0))
		if str(primitive.get("a",""))==a:direct_current+=amps;has_direct=true
		if str(primitive.get("b",""))==a:direct_current-=amps;has_direct=true
		if str(net.get(primitive.get("a",""),""))==target:current+=amps
		if str(net.get(primitive.get("b",""),""))==target:current-=amps
	# Pin identity, not the collapsed node, is authoritative for a short.
	if has_direct:current=direct_current
	elif wire_flow.terminal_current.has(a):current=float(wire_flow.terminal_current[a])
	var model:=Electrical.material_model(part) if part.type=="structural_block" else Electrical.entry(part,definitions)
	var result: Dictionary={"voltage":drop,"current":current,"power":drop*current,"voltage_valid":valid,"brightness":0.0,"kind":str(model.get("kind","")),"rating":str(model.get("rating",""))}
	if damage.has(part.id):result.merge(damage[part.id],true)
	if model.get("kind","")=="LED":
		result.brightness=Damage.led_brightness(current,model,damage.get(part.id,{}))
		result.brightness_max=float(model.get("brightness",1.0))
		result.brightness_output=result.brightness*result.brightness_max
	if model.get("kind","")=="seven_segment":
		var levels: Array=[]
		for index in 8:levels.append(clampf(float(currents.get(prefix+"/"+str(index),0))/.02,0,1))
		result.device_state={"levels":levels}
	if station.firmware_states.has(prefix):
		result.device_state=device_states.get(prefix,{})
		result.native_state=result.device_state if model.get("kind","")=="native_controller" else {}
	if servo_states.has(part.id):result.device_state=servo_states[part.id].duplicate(true)
	result.terminals={}
	for terminal in terminals:
		var pin:=prefix+"/"+str(terminal.id)
		result.terminals[terminal.id]={"label":terminal.label,"voltage":float(voltage.get(pin,0)),"island":str(islands.get(pin,""))}
	return result

func snapshot() -> Dictionary:
	if _closed or not is_instance_valid(station):return {"ok":false,"error":error,"time":0.0,"elapsed":0.0,"pending":false,"measurements":{},"signals":{},"inputs":{}}
	var readings: Dictionary={}
	var expanded: Array=station.solved_parts if not station.solved_parts.is_empty() else station.netlist()
	var device_states: Dictionary=station.public_device_states()
	var inputs:=input_states()
	for part in design.get("parts",[]):
		if Electrical.is_electrical(part) or (part.type=="structural_block" and _wired_ids.has(part.id)):
			readings[part.id]=_measurement(part,expanded,device_states)
		elif part.type=="structural_block" and damage.has(part.id):
			readings[part.id]=damage[part.id].duplicate(true)
	# Visible devices on a custom package retain their full relative identity.
	# The same public states drive nested 3D displays and direct surface input.
	for device in Board.devices(station.board):
		var relative:=str(device.id).trim_prefix("board/")
		if not relative.contains("/"):continue
		var owner:=relative.get_slice("/",0)
		if not readings.has(owner):continue
		var child:=relative.substr(owner.length()+1)
		var model: Dictionary=Electrical.Catalog.simulation_entry(str(device.part.type))
		var current:=float(station.result.get("i",{}).get(device.id,0.0))
		var visible: Dictionary={"kind":str(model.get("kind","")),"current":current,"brightness":clampf(current/.02,0,1) if model.get("kind","")=="LED" else 0.0,"device_state":device_states.get(device.id,{}),"input_state":inputs.get(relative,{}).get("state",{})}
		if damage.has(relative):visible.merge(damage[relative],true)
		if model.get("kind","")=="LED":
			visible.brightness=Damage.led_brightness(current,model,damage.get(relative,{}))
			visible.brightness_max=float(model.get("brightness",1.0));visible.brightness_output=visible.brightness*visible.brightness_max
		if model.get("kind","")=="seven_segment":
			var levels: Array=[]
			for segment in 8:levels.append(clampf(float(station.result.get("i",{}).get(str(device.id)+"/"+str(segment),0.0))/.02,0,1))
			visible.device_state={"levels":levels}
		if not readings[owner].has("children"):readings[owner].children={}
		readings[owner].children[child]=visible
	return {"ok":error.is_empty() and bool(station.result.get("ok",true)),"error":error,"time":float(station.solver.time),"elapsed":elapsed,"pending":has_pending_step(),"signals":signals.duplicate(true),"measurements":readings,"wire_measurements":wire_damage.duplicate(true),"inputs":inputs,"audio":audio_snapshot()}

## Feed the existing eight-voice spatial circuit audio player. Flatten only the
## audible catalogue identities, so network snapshots never carry firmware or
## another copy of the complete custom PCB definitions merely to play a sound.
func audio_snapshot() -> Dictionary:
	if _closed or not is_instance_valid(station) or _audio_owners.is_empty():return {}
	var currents: Dictionary={};var waveforms: Dictionary={}
	for id in _audio_owners:
		currents[id]=float(station.result.get("i",{}).get(id,0.0))
		if station.result.get("audio",{}).has(id):waveforms[id]=station.result.audio[id].duplicate(true)
	return {"board":_audio_board.duplicate(true),"result":{"i":currents,"audio":waveforms},"owners":_audio_owners.duplicate()}

func probe(a: Dictionary,b: Dictionary) -> Dictionary:
	if not is_instance_valid(station) or not station.result.get("ok",false):return {"ok":false,"error":"Run the circuit before probing"}
	var va:=Electrical.node(a);var vb:=Electrical.node(b)
	var v: Dictionary=station.result.get("v",{});var islands: Dictionary=station.result.get("islands",{})
	if not v.has(va) or not v.has(vb):return {"ok":false,"error":"Probe terminal is not in the circuit"}
	if islands.get(va,"a")!=islands.get(vb,"b"):return {"ok":false,"error":"Probe terminals belong to isolated floating circuits"}
	return {"ok":true,"voltage":float(v[va])-float(v[vb]),"time":float(station.solver.time)}

## Owner snapshots retain their debugger state. Other peers need physical
## outputs and controls, never CPU memory, private source, or circuit topology.
static func public_snapshot(state: Dictionary) -> Dictionary:
	return _public_value(state)

static func _public_value(value: Variant) -> Variant:
	if value is Dictionary:
		var safe: Dictionary={}
		for key in value:
			if str(key) in ["registers","variables","breakpoints","memory","stack","watch","serial","program","programs","source","firmware","native_firmware","native_sources","code_files","instructions","nodes","netlist","wires","layout","island","islands"]:continue
			safe[key]=_public_value(value[key])
		return safe
	if value is Array:
		var safe: Array=[]
		for item in value:safe.append(_public_value(item))
		return safe
	return value
