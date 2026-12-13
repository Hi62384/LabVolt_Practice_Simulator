extends Node3D
const Precision=preload("res://scripts/campus/facilities/circuit_studio/precision_model.gd")
const Materials=preload("res://scripts/campus/facilities/circuit_studio/precision_materials.gd")
const Model=preload("res://scripts/campus/facilities/circuit_studio/assembly_model.gd")
const PCBRun=preload("res://scripts/campus/facilities/circuit_studio/assembly_pcb_runtime.gd")
const PrecisionRun=preload("res://scripts/campus/facilities/circuit_studio/precision_runtime.gd")
const PrecisionElectricalRun=preload("res://scripts/campus/facilities/circuit_studio/precision_electrical_runtime.gd")
const PrecisionArt=preload("res://scripts/campus/facilities/circuit_studio/precision_component_art.gd")
const PrecisionWorldView=preload("res://scripts/campus/facilities/circuit_studio/precision_world_view.gd")
const PCB_STEP := 0.05
const PCB_CATCHUP_LIMIT := 4
const MAX_PLACEMENTS := 48
const STRUCTURE_CHUNK_TARGET := 32768
const MAX_PRECISION_TRANSFER_BYTES := 2097152
const INTEREST_ENTER_DISTANCE_SQUARED := 42.0*42.0
const INTEREST_LEAVE_DISTANCE_SQUARED := 50.0*50.0
const PRECISION_MOTION_MAPS := ["poses","measurements","inputs","wire_points","wire_measurements","fracture_geometry"]
signal placement_finished(blueprint_id: String, message: String)
var game: Node
var placed: Dictionary={}
var visuals: Dictionary={}
var simulators: Dictionary={}
var precision_simulators: Dictionary={}
var precision_holders: Dictionary={}
var precision_panel: Window
var precision_transfers: Dictionary={}
var precision_transfer_sequence:=0
var precision_pointer_key:=""
var precision_pointer_clock:=0.0
var pcb_holders: Dictionary={}
var pcb_panel: Window
var local_hold: Dictionary={}
var send_clock:=0.0
var sync_clock:=0.0
var pending_motion: Dictionary={}
var pending_passives: Dictionary={}
var passive_clock:=0.0
var fluid_checkpoint_clock:=0.0
var saved_fluid: Dictionary={}
var sent_structure: Dictionary={}
var precision_motion_baselines: Dictionary={}
var precision_motion_join_baselines: Dictionary={}
var structural_additions: Dictionary={}
var structural_removals: Array=[]
var pending_blueprint := ""
var last_placement_result := ""

func build(owner_game: Node) -> void:
	game=owner_game
	game.session.restarted.connect(func():
		checkpoint_passives()
		pending_passives.clear();saved_fluid.clear()
		placed.clear()
		local_hold.clear()
		_finish_precision_pointer()
		_close_simulators()
		pcb_holders.clear()
		pending_motion.clear()
		sent_structure.clear()
		structural_additions.clear()
		structural_removals.clear()
		pending_blueprint=""
		_clear_visuals())
	game.session.roster_changed.connect(_roster_changed)

func _close_simulators() -> void:
	for simulator in simulators.values():
		if is_instance_valid(simulator.runtime) and simulator.runtime.has_method("close"):
			simulator.runtime.close()
	simulators.clear()
	for simulator in precision_simulators.values():simulator.close()
	precision_simulators.clear();precision_holders.clear();precision_transfers.clear()
	precision_motion_baselines.clear();precision_motion_join_baselines.clear()

func _exit_tree() -> void:
	# Explicitly stop native workers and break scheduler callback references
	# before RefCounted members are destroyed or the session disappears.
	_close_simulators()
	pcb_holders.clear()

func _roster_changed() -> void:
	if not multiplayer.is_server():return
	for key in placed.keys():
		if not game.session.roster.has(int(placed[key].owner)):_remove_placed(key)
		else:
			for control in ["A","B"]:
				if int(placed[key].holder[control]) != 0 and not game.session.roster.has(int(placed[key].holder[control])):
					placed[key].state[control]=false
					placed[key].holder[control]=0
					placed[key].expiry[control]=0
					# A disconnect can release a visible held switch without
					# changing the effective drive (for example Both when the
					# PCB output is low). Publish the new button state anyway.
					pending_motion[key]=true
	for holder_key in pcb_holders.keys():
		if not game.session.roster.has(int(pcb_holders[holder_key].peer)):
			_release_pcb(holder_key)
	_sync()

func _remove_placed(key: String) -> void:
	_capture_fluid_settings(key)
	if precision_pointer_key==key:_finish_precision_pointer()
	if pending_passives.has(key):checkpoint_passives()
	placed.erase(key)
	saved_fluid.erase(key)
	_forget_precision_motion(key)
	if simulators.has(key) and is_instance_valid(simulators[key].runtime) and simulators[key].runtime.has_method("close"):
		simulators[key].runtime.close()
	simulators.erase(key)
	if precision_simulators.has(key):precision_simulators[key].close();precision_simulators.erase(key)
	for hold in precision_holders.keys():
		if precision_holders[hold].key==key:precision_holders.erase(hold)
	pending_motion.erase(key)
	if visuals.has(key):
		var view: Node3D=visuals[key]
		if is_instance_valid(view):
			remove_child(view)
			view.queue_free()
		visuals.erase(key)
	for holder_key in pcb_holders.keys():
		if pcb_holders[holder_key].key==key:pcb_holders.erase(holder_key)

func request_place(id: String) -> String:
	if not game.front.in_game:return "Enter the game before placing an invention."
	if not pending_blueprint.is_empty():return "A placement request is already pending."
	if int(game.electronics.profile.data.get("invention_copies",{}).get(id,0))<1:return "Fabricate a copy first."
	var design: Dictionary=game.electronics.profile.data.get("inventions",{}).get(id,{})
	var drive: Dictionary=design.get("drive",{"A":"manual","B":"manual"})
	if drive.get("A","manual")!="manual" or drive.get("B","manual")!="manual":
		var live:=0
		for item in placed.values():
			if item.drive.A!="manual" or item.drive.B!="manual":live+=1
		if live>=8:return "Eight live PCB inventions are already placed. Retrieve one first."
	pending_blueprint=id
	if multiplayer.is_server():return _apply_place_local(id)
	command.rpc_id(1,{"op":"place","id":id})
	return "Waiting for placement confirmation."

func _apply_place_local(id: String) -> String:
	_apply(multiplayer.get_unique_id(),{"op":"place","id":id})
	return last_placement_result

func interact(target: Node,right: bool=false) -> bool:
	if not is_instance_valid(target) or target.get_meta("role","") not in ["invention","invention_control","invention_pcb","invention_hinge","invention_precision"]:return false
	var key:=str(target.get_meta("invention_key",""))
	if not placed.has(key):return true
	if target.get_meta("role")=="invention_precision":
		if not right and int(placed[key].owner)==multiplayer.get_unique_id() and is_instance_valid(visuals.get(key)):
			_finish_precision_pointer()
			var camera: Camera3D=game.camera
			if visuals[key].begin_input(camera.global_position,-camera.global_basis.z):
				if visuals[key].pointer_active:precision_pointer_key=key
				return true
		if is_instance_valid(precision_panel):precision_panel._close()
		precision_panel=preload("res://scripts/campus/facilities/circuit_studio/precision_live_panel.gd").new()
		add_child(precision_panel);precision_panel.open_invention(game,key)
		return true
	if target.get_meta("role")=="invention_hinge":
		_request({"op":"hinge","key":key,"joint":target.get_meta("joint")})
		return true
	if target.get_meta("role")=="invention":
		if int(placed[key].owner)==multiplayer.get_unique_id():_request({"op":"pickup","key":key})
		else:game.ui.log_message("Only the owner can retrieve this invention.")
		return true
	if target.get_meta("role")=="invention_pcb":
		if is_instance_valid(pcb_panel):
			pcb_panel._release_held_inputs()
			pcb_panel.hide()
			pcb_panel.queue_free()
		pcb_panel=preload("res://scripts/campus/facilities/circuit_studio/assembly_pcb_panel.gd").new()
		add_child(pcb_panel);pcb_panel.open_board(game,key)
		return true
	var control:=str(target.get_meta("control","A"))
	var mode:=str(placed[key].controls.get(control,"hold"))
	if mode=="hold":
		local_hold={"key":key,"control":control,"right":right}
		_request({"op":"control","key":key,"control":control,"pressed":true})
	else:_request({"op":"control","key":key,"control":control,"pressed":true})
	return true

func _request(action: Dictionary) -> void:
	if multiplayer.is_server():_apply(multiplayer.get_unique_id(),action)
	else:command.rpc_id(1,action)

func request_pcb_input(key: String,id: String,pressed: bool,reverse: bool=false,command: Dictionary={}) -> void:
	_request({"op":"pcb_input","key":key,"id":id,"pressed":pressed,"reverse":reverse,"command":command})

func _precision_pointer_input(id: String,values: Dictionary,key: String) -> void:
	if not is_inside_tree() or is_queued_for_deletion() or not is_instance_valid(game) or game.is_queued_for_deletion() or not game.is_inside_tree():return
	if not placed.has(key) or int(placed[key].owner)!=multiplayer.get_unique_id():return
	request_precision_input(key,id,values)

func _finish_precision_pointer() -> void:
	var key:=precision_pointer_key
	precision_pointer_key="";precision_pointer_clock=0.0
	if not key.is_empty() and is_instance_valid(visuals.get(key)):visuals[key].end_input()

func request_precision_input(key: String,id: String,values: Dictionary) -> void:
	_request({"op":"precision_input","key":key,"id":id,"values":values})

func retrieve_precision(key: String) -> void:
	_request({"op":"pickup","key":key})

@rpc("any_peer","call_remote","reliable")
func command(action: Dictionary) -> void:
	if multiplayer.is_server():_apply(multiplayer.get_remote_sender_id(),action)

func _profile(peer: int) -> Dictionary:
	if game.session.online:
		var authority=game.electronics_trade.authority
		if not authority.healthy:return {}
		return authority.ledger.account(peer).get("profile",{})
	return game.electronics.profile.data if peer==1 else {}

func _pose(peer: int) -> Vector3:
	return game.player.global_position if peer==1 else game.session.poses.get(peer,{}).get("position",Vector3.ZERO)

func _apply(peer: int,action: Dictionary) -> void:
	if not game.session.roster.has(peer):return
	var request_limit:=2048 if action.get("op","") in ["pcb_input","precision_input"] else 512
	if var_to_bytes(action).size()>request_limit:return
	var op:=str(action.get("op",""))
	if op=="place":
		var id:=str(action.get("id",""))
		var profile:=_profile(peer)
		var designs: Dictionary=profile.get("inventions",{})
		var copies:=int(profile.get("invention_copies",{}).get(id,0))
		if copies<1 or copies>100:_placement_result(peer,"You have no fabricated copies available.");return
		if Model.structure_error(id,designs,profile.get("blueprints",{}))!="":_placement_result(peer,"The invention has disconnected parts or invalid geometry.");return
		var slot:=0
		while placed.has(_key(peer,id,slot)) and slot<copies:slot+=1
		if slot>=copies:_placement_result(peer,"All fabricated copies of this invention are already placed.");return
		if placed.size()>=MAX_PLACEMENTS:_placement_result(peer,"The maximum number of active inventions has been reached.");return
		if designs[id].get("version",1)==Precision.VERSION:
			_place_precision(peer,id,slot,designs[id]);return
		var parts:=Model.flattened(id,designs,profile.get("blueprints",{}))
		var drive: Dictionary=designs[id].get("drive",{"A":"manual","B":"manual"}).duplicate(true)
		var wants_pcb: bool=drive.A!="manual" or drive.B!="manual"
		var pcb_runtime: RefCounted
		if wants_pcb:
			if simulators.size()>=8:_placement_result(peer,"Eight live PCB inventions are already placed.");return
			var mounted: Array=parts.filter(func(part):return part.type=="pcb" and part.has("pin_map"))
			if mounted.size()!=1:_placement_result(peer,"The blueprint needs one mapped PCB.");return
			pcb_runtime=PCBRun.new()
			if not pcb_runtime.configure(str(mounted[0].ref),profile.get("blueprints",{}),mounted[0].pin_map):_placement_result(peer,"The mounted PCB could not start.");return
			pcb_runtime.restore_passive_settings(profile.get("invention_passive_settings",{}).get(id,{}).get(str(slot),{}))
		var bounds:=_bounds(parts)
		var pose:=_pose(peer)
		var position:=_placement(pose,peer,bounds)
		if position==Vector3.INF:
			if is_instance_valid(pcb_runtime):pcb_runtime.close()
			_placement_result(peer,"Not enough clear space to place this invention.")
			return
		var features:={"battery":false,"wheel":false,"motor_a":false,"motor_b":false,"switch_a":false,"switch_b":false}
		for part in parts:
			if part.type=="battery":features.battery=true
			elif part.type=="wheel":features.wheel=true
			elif part.type=="dc_motor":features["motor_"+str(part.control).to_lower()]=true
			elif part.type=="switch":features["switch_"+str(part.control).to_lower()]=true
		Model.connect_wheels(parts)
		var key:=_key(peer,id,slot)
		placed[key]={"owner":peer,"id":id,"slot":slot,"name":str(designs[id].name),"parts":parts,"bounds":bounds,"features":features,"controls":designs[id].controls.duplicate(true),"drive":drive,"state":{"A":false,"B":false},"effective":{"A":false,"B":false},"pcb_voltage":{"A":0.0,"B":0.0},"pcb_error":"","pcb_inputs":pcb_runtime.inputs.duplicate(true) if wants_pcb else [],"pcb_controls":pcb_runtime.input_states() if wants_pcb else {},"expiry":{"A":0,"B":0},"holder":{"A":0,"B":0},"position":position,"yaw":0.0,"angle":0.0}
		placed[key]["hinge_angles"]={}
		visuals[key]=_create_view(key,placed[key])
		if wants_pcb:simulators[key]={"runtime":pcb_runtime,"clock":0.0}
		_sync()
		_placement_result(peer,"Invention placed successfully.")
		return
	var key:=str(action.get("key",""))
	if key.length()>110 or not placed.has(key):return
	var item: Dictionary=placed[key]
	if _distance_to_item(_pose(peer),item)>3.5:return
	if op=="precision_input":
		if peer!=int(item.owner) or not precision_simulators.has(key) or not action.get("id") is String or not action.get("values") is Dictionary:return
		var input_id: String=action.id
		var values: Dictionary=action["values"].duplicate(true)
		if values.has("device_path"):
			if not values.device_path is String or values.device_path.is_empty():return
			input_id+="/"+str(values.device_path)
			values.erase("device_path")
		if input_id.length()>512 or values.size()>8:return
		var input_record: Dictionary=precision_simulators[key].snapshot().get("inputs",{}).get(input_id,{})
		var kind:=str(input_record.get("kind",""))
		var suffix:=str(values.get("key","")) if kind=="io_keypad" else ""
		var hold_id:=key+"|"+input_id+":"+suffix
		# A held input belongs to this owner. Its renewal/release may precede
		# the next 10Hz visual revision; keep the initial reducer check, but
		# never strand a valid hold because the displayed revision is older.
		if precision_holders.has(hold_id) and values.has("revision"):
			if not values.revision is int or values.revision<0 or values.revision>2147483647:return
			values.erase("revision")
		if not precision_simulators[key].set_input(input_id,values):return
		if values.get("refill",false)==true:_capture_fluid_settings(key)
		var momentary: bool=kind in ["button","io_keypad","xpt2046","io_joystick"] and values.get("pressed",false)==true
		momentary=momentary or (kind=="io_joystick" and values.get("op","")=="move")
		if values.has("grab_target") or momentary or (values.has("torque") and float(values.torque)!=0.0):
			values.erase("revision")
			precision_holders[hold_id]={"key":key,"id":input_id,"values":values,"expiry":Time.get_ticks_msec()+650}
		elif values.get("op","")=="release":
			for token in precision_holders.keys():
				if precision_holders[token].key==key and precision_holders[token].id==input_id:precision_holders.erase(token)
		else:precision_holders.erase(hold_id)
		pending_motion[key]=true
		return
	if op=="hinge":
		var joint_index: Variant=action.get("joint")
		var view: Node3D=visuals.get(key)
		if not joint_index is int or not is_instance_valid(view):return
		var joints: Array=view.get_meta("joints",[])
		if joint_index<0 or joint_index>=joints.size() or joints[joint_index].control!="":return
		var joint: Dictionary=joints[joint_index]
		if joint.chain.is_empty() or _pose(peer).distance_to(view.to_global(Model.hinge_pose(joints,joint.chain)*joint.pivot))>3.5:return
		joints[joint_index].manual=not bool(joints[joint_index].manual)
		return
	if op=="pickup":
		if peer!=int(item.owner):return
		_capture_fluid_settings(key)
		if pending_passives.has(key):
			checkpoint_passives()
			if pending_passives.has(key):notice("Could not save the invention settings; retrieve it again after saving succeeds.");return
		_remove_placed(key);_sync();return
	if op=="pcb_input":
		if not simulators.has(key) or not action.get("id") is String or not action.get("pressed") is bool or not action.get("reverse",false) is bool or not action.get("command",{}) is Dictionary or action.get("command",{}).size()>8:return
		var input_id:=str(action.id)
		# Nested legal PCB controls include the full parent path. Do not silently
		# reject them at the old 96-character single-device UI boundary.
		if input_id.length()>512:return
		var input_record: Dictionary={}
		for entry in item.pcb_inputs:
			if entry.id==input_id:input_record=entry;break
		if input_record.is_empty():return
		var command_data: Dictionary=action.get("command",{})
		# An input cannot request an exclusive held lease while its underlying
		# hardware command says released. Verify both booleans agree before
		# forwarding anything to the circuit or changing control ownership.
		if str(command_data.get("op","")) in ["press","touch","key"] and command_data.get("pressed") is bool:
			if bool(command_data.pressed)!=bool(action.pressed):return
		# Only keypad inputs have independent per-key leases. A client-supplied
		# key on a joystick, touch input or button must not create a second lease.
		var suffix: String=""
		if input_record.kind=="io_keypad":
			var button_key: Variant=command_data.get("key")
			if command_data.get("op","")!="key" or not button_key is int or button_key<0 or button_key>=12:return
			suffix=str(button_key)
		elif command_data.has("key"):return
		if command_data.get("op","")=="release" and action.pressed:return
		var holder_key:=key+"|"+input_id+":"+suffix
		var holdable: bool=input_record.kind=="button" or str(command_data.get("op","")) in ["key","press","touch"] or (not action.pressed and input_record.kind in ["xpt2046","io_joystick"])
		var holder: Dictionary=pcb_holders.get(holder_key,{})
		# A held joystick or touchscreen belongs to one player for every input
		# command, not just press/move. A malformed release must not bypass it.
		if input_record.kind in ["io_joystick","xpt2046"]:
			if int(holder.get("peer",0)) not in [0,peer] and Time.get_ticks_msec()<=int(holder.get("expiry",0)):return
		if holdable:
			if action.pressed and int(holder.get("peer",0)) not in [0,peer] and Time.get_ticks_msec()<=int(holder.get("expiry",0)):return
			if not action.pressed and int(holder.get("peer",0))!=peer:return
		# Do not acquire, renew or release a lease for a command the actual
		# circuit/input reducer rejected. Otherwise stale or invalid input can
		# lock other players out without changing the device.
		if not simulators[key].runtime.input(input_id,action.pressed,bool(action.get("reverse",false)),command_data):return
		# A lightweight simulator/test double can acknowledge an input without
		# exposing a public-state snapshot. The lease must still be committed.
		if simulators[key].runtime.has_method("input_states"):
			var current: Dictionary=simulators[key].runtime.input_states()
			if item.get("pcb_controls",{})!=current:
				item.pcb_controls=current
				pending_motion[key]=true
		if input_record.has("passive") and item.has("slot") and simulators[key].runtime.has_method("passive_settings"):
			pending_passives[key]={"peer":int(item.owner),"id":str(item.id),"slot":int(item.slot),"settings":simulators[key].runtime.passive_settings()}
		if holdable:
			if action.pressed:pcb_holders[holder_key]={"peer":peer,"expiry":Time.get_ticks_msec()+650,"key":key,"id":input_id,"command":command_data.duplicate(true)}
			else:pcb_holders.erase(holder_key)
		return
	if op!="control":return
	var control:=str(action.get("control",""))
	if control not in ["A","B"] or not action.get("pressed") is bool:return
	if not bool(item.features.get("switch_"+control.to_lower(),false)):return
	var mode:=str(item.controls.get(control,""))
	if mode=="hold":
		if action.pressed and int(item.holder[control]) not in [0,peer] and Time.get_ticks_msec()<=int(item.expiry[control]):return
		if not action.pressed and int(item.holder[control])!=peer:return
		item.state[control]=bool(action.pressed)
		item.expiry[control]=Time.get_ticks_msec()+650 if action.pressed else 0
		item.holder[control]=peer if action.pressed else 0
	elif mode=="toggle" and action.pressed:item.state[control]=not bool(item.state[control])
	else:return
	pending_motion[key]=true

func _place_precision(peer: int,id: String,slot: int,design: Dictionary) -> void:
	if precision_simulators.size()+simulators.size()>=8:_placement_result(peer,"Eight live inventions are already placed. Retrieve one first.");return
	var runtime:=PrecisionRun.new()
	var issue:=runtime.configure(design)
	if not issue.is_empty():runtime.close();_placement_result(peer,issue);return
	var parts: Array=design.parts.duplicate(true)
	var bounds:=_bounds(parts)
	var position:=_placement(_pose(peer),peer,bounds)
	if position==Vector3.INF:runtime.close();_placement_result(peer,"Not enough clear space to place this invention.");return
	var key:=_key(peer,id,slot)
	if not runtime.fluid.nodes.is_empty():
		var stored: Dictionary=_profile(peer).get("invention_passive_settings",{}).get(id,{}).get(str(slot),{})
		if not stored.is_empty() and not runtime.restore_fluid_inventory(stored):
			runtime.close();_placement_result(peer,"Could not restore the fabricated copy fluid inventory.");return
		saved_fluid[key]=runtime.fluid_inventory()
	var snapshot:=runtime.snapshot()
	placed[key]={"owner":peer,"id":id,"slot":slot,"name":str(design.name),"parts":parts,"precision":design.duplicate(true),"precision_inputs":snapshot.inputs,"precision_motion":_precision_motion(snapshot),"bounds":bounds,"features":{"battery":false,"wheel":false},"controls":{"A":"hold","B":"toggle"},"drive":{"A":"manual","B":"manual"},"state":{"A":false,"B":false},"effective":{"A":false,"B":false},"pcb_voltage":{"A":0.0,"B":0.0},"pcb_error":"","pcb_inputs":[],"pcb_controls":{},"expiry":{"A":0,"B":0},"holder":{"A":0,"B":0},"position":position,"yaw":0.0,"angle":0.0,"hinge_angles":{}}
	precision_simulators[key]=runtime
	visuals[key]=_create_view(key,placed[key])
	runtime.configure_environment(float(bounds.center.y)-float(bounds.size.y)*.5-.015,_precision_space_clear.bind(key))
	_sync()
	_placement_result(peer,"Invention placed successfully.")

static func _distance_to_item(point: Vector3,item: Dictionary) -> float:
	var bounds: Dictionary=item.get("bounds",{"center":Vector3.ZERO,"size":Vector3.ZERO})
	var center: Vector3=item.position+bounds.center
	var half: Vector3=bounds.size*.5
	return point.distance_to(point.clamp(center-half,center+half))

func _precision_space_clear(bounds: AABB,key: String) -> bool:
	if not placed.has(key) or not is_instance_valid(visuals.get(key)):return false
	var query:=PhysicsShapeQueryParameters3D.new()
	var shape:=BoxShape3D.new()
	# Numerical floor contact is handled by the runtime. The tiny vertical
	# inset avoids treating a resting face as a new wall penetration.
	shape.size=bounds.size-Vector3(0,minf(.0002,bounds.size.y*.1),0)
	query.shape=shape;query.transform=Transform3D(Basis.IDENTITY,placed[key].position+bounds.get_center());query.collision_mask=1
	query.exclude=[visuals[key].get_rid(),visuals[key].solid.get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(query,1).is_empty()

static func _precision_motion(snapshot: Dictionary) -> Dictionary:
	var poses: Dictionary={}
	for part in snapshot.get("parts",[]):poses[part.id]=[part.position.duplicate(),part.rotation.duplicate()]
	return {"poses":poses,"measurements":snapshot.get("measurements",{}).duplicate(true),"inputs":snapshot.get("inputs",{}).duplicate(true),"audio":snapshot.get("audio",{}).duplicate(true),"wire_points":snapshot.get("wire_points",{}).duplicate(true),"wire_measurements":snapshot.get("wire_measurements",{}).duplicate(true),"fracture_geometry":snapshot.get("fracture_geometry",{}).duplicate(true),"liquid_particles":snapshot.get("liquid_particles",{}).duplicate(true),"warnings":snapshot.get("warnings",[]).duplicate(),"time":float(snapshot.get("time",0.0))}

## Only the 10 Hz broadcast path compares observations. A changed map entry is
## a complete part reading/pose/input/route; null removes an obsolete entry.
## Arrays such as warnings and audio are replaced only when their value changes.
static func _precision_motion_delta(current: Dictionary,previous: Dictionary) -> Dictionary:
	var delta: Dictionary={}
	for field in PRECISION_MOTION_MAPS:
		var now: Dictionary=current.get(field,{})
		var before: Dictionary=previous.get(field,{})
		var changed: Dictionary={}
		for id in now:
			if not before.has(id) or now[id]!=before[id]:changed[id]=now[id]
		for id in before:
			if not now.has(id):changed[id]=null
		if not changed.is_empty():delta[field]=changed
	for field in current:
		if field not in PRECISION_MOTION_MAPS and (not previous.has(field) or current[field]!=previous[field]):delta[field]=current[field]
	for field in previous:
		if field not in PRECISION_MOTION_MAPS and not current.has(field):delta[field]=null
	return delta

static func _merge_precision_motion(current: Dictionary,delta: Dictionary) -> Dictionary:
	var merged:=current.duplicate(false)
	for field in delta:
		if field in PRECISION_MOTION_MAPS and delta[field] is Dictionary:
			var entries: Dictionary=merged.get(field,{}).duplicate(false)
			for id in delta[field]:
				var value: Variant=delta[field][id]
				if value==null:entries.erase(id)
				else:entries[id]=value.duplicate(true) if value is Dictionary or value is Array else value
			merged[field]=entries
		elif delta[field]==null:merged.erase(field)
		else:
			var value: Variant=delta[field]
			merged[field]=value.duplicate(true) if value is Dictionary or value is Array else value
	return merged

static func _motion_row(item: Dictionary) -> Dictionary:
	if item.has("precision_motion"):
		return {"position":item.position,"yaw":item.yaw,"angle":item.angle,"bounds":item.bounds,"precision_motion":item.precision_motion}
	var row: Dictionary={"position":item.position,"yaw":item.yaw,"angle":item.angle,"state":item.state,"effective":item.effective,"pcb_voltage":item.pcb_voltage,"pcb_error":item.pcb_error,"hinge_angles":item.hinge_angles}
	if item.has("pcb_controls"):row.pcb_controls=item.pcb_controls
	return row

static func _motion_delta(current: Dictionary,previous: Dictionary) -> Dictionary:
	var delta: Dictionary={}
	for field in current:
		if field=="precision_motion":
			var changed:=_precision_motion_delta(current[field],previous.get(field,{}))
			if not changed.is_empty():delta[field]=changed
		elif not previous.has(field) or current[field]!=previous[field]:delta[field]=current[field]
	return delta

func _remember_precision_join(peer: int,key: String,item: Dictionary) -> void:
	if not item.has("precision_motion"):return
	if not precision_motion_join_baselines.has(peer):precision_motion_join_baselines[peer]={}
	# A newly interested peer can receive a full state between broadcasts. Its
	# first delta must use that exact state even if a value changes back before
	# the next tick. Afterwards it shares the ordinary per-invention baseline.
	precision_motion_join_baselines[peer][key]=_motion_row(item).duplicate(true)

func _forget_precision_join(peer: int,key: String) -> void:
	if not precision_motion_join_baselines.has(peer):return
	precision_motion_join_baselines[peer].erase(key)
	if precision_motion_join_baselines[peer].is_empty():precision_motion_join_baselines.erase(peer)

func _forget_precision_motion(key: String) -> void:
	precision_motion_baselines.erase(key)
	for peer in precision_motion_join_baselines.keys():_forget_precision_join(peer,key)

func _broadcast_motion() -> void:
	if not game.session.online:
		pending_motion.clear();return
	var rows: Dictionary={}
	var updates: Dictionary={}
	for key in pending_motion:
		if not placed.has(key):continue
		var row:=_motion_row(placed[key])
		rows[key]=row
		if row.has("precision_motion"):
			updates[key]=_motion_delta(row,precision_motion_baselines.get(key,{}))
			precision_motion_baselines[key]=row.duplicate(true)
		else:updates[key]=row
	for peer in sent_structure:
		var visible: Dictionary={}
		for key in rows:
			if not sent_structure[peer].has(key):continue
			var update: Dictionary=updates[key]
			if precision_motion_join_baselines.get(peer,{}).has(key):
				update=_motion_delta(rows[key],precision_motion_join_baselines[peer][key])
				_forget_precision_join(peer,key)
			if update.is_empty():continue
			visible[key]=update
			if update.has("precision_motion") and int(placed[key].owner)!=peer:
				visible[key]=update.duplicate(false)
				visible[key].precision_motion=PrecisionElectricalRun.public_snapshot(update.precision_motion)
		if not visible.is_empty():_send_motion(peer,visible)
	pending_motion.clear()

## Visible packages disclose their labels and pins, never another player's
## custom circuit netlist, firmware source or compiled private image.
static func _public_item(item: Dictionary,peer: int) -> Dictionary:
	if not item.has("precision") or int(item.owner)==peer:return item
	var result:=item.duplicate(true)
	for collection in [result.parts,result.precision.parts]:
		for part in collection:
			for field in ["firmware","native_firmware","native_sources","code_files"]:part.get("parameters",{}).erase(field)
	var public_definitions: Dictionary={}
	for id in result.precision.get("definitions",{}):
		var original: Dictionary=result.precision.definitions[id]
		public_definitions[id]=PrecisionArt.public_definition(original,result.precision.definitions)
	result.precision.definitions=public_definitions
	if result.has("precision_motion"):result.precision_motion=PrecisionElectricalRun.public_snapshot(result.precision_motion)
	if result.has("precision_inputs"):result.precision_inputs=PrecisionElectricalRun.public_snapshot(result.precision_inputs)
	return result

## A precision blueprint already contains its parts and the live snapshot
## already contains its inputs. Send each once, then restore the compatibility
## aliases on receipt. This keeps a legal near-1MiB design below the transfer cap.
static func _wire_item(item: Dictionary,peer: int) -> Dictionary:
	var result:=_public_item(item,peer).duplicate(false)
	if result.has("precision"):
		result.erase("parts")
		result.erase("precision_inputs")
	return result

func _send_large(peer: int,kind: String,payload: Dictionary) -> bool:
	var bytes:=var_to_bytes({"kind":kind,"payload":payload})
	if bytes.size()>MAX_PRECISION_TRANSFER_BYTES:
		push_error("Precision %s transfer exceeds its bounded packet budget."%kind)
		return false
	precision_transfer_sequence+=1
	var count:=ceili(float(bytes.size())/float(STRUCTURE_CHUNK_TARGET))
	for index in count:
		receive_precision_chunk.rpc_id(peer,precision_transfer_sequence,index,count,bytes.slice(index*STRUCTURE_CHUNK_TARGET,mini(bytes.size(),(index+1)*STRUCTURE_CHUNK_TARGET)))
	return true

## Bound each invention separately; eight valid live designs must not be
## rejected merely because their aggregate motion exceeds one transfer.
func _send_motion(peer: int,updates: Dictionary) -> void:
	var chunk: Dictionary={}
	var total_bytes:=0
	for key in updates:
		var row: Dictionary={key:updates[key]}
		var size:=var_to_bytes(row).size()
		if size>STRUCTURE_CHUNK_TARGET:
			_send_large(peer,"motion",row)
			continue
		if not chunk.is_empty() and total_bytes+size>STRUCTURE_CHUNK_TARGET:
			receive_motion.rpc_id(peer,chunk)
			chunk={};total_bytes=0
		chunk[key]=updates[key];total_bytes+=size
	if not chunk.is_empty():receive_motion.rpc_id(peer,chunk)

@rpc("authority","call_remote","reliable")
func receive_precision_chunk(sequence: int,index: int,count: int,bytes: PackedByteArray) -> void:
	if count<1 or count>64 or index<0 or index>=count or bytes.size()>STRUCTURE_CHUNK_TARGET:return
	var now:=Time.get_ticks_msec()
	for old in precision_transfers.keys():
		if now-int(precision_transfers[old].started)>10000:precision_transfers.erase(old)
	if not precision_transfers.has(sequence):
		if precision_transfers.size()>=16:return
		precision_transfers[sequence]={"started":now,"count":count,"chunks":{}}
	var transfer: Dictionary=precision_transfers[sequence]
	if int(transfer.count)!=count:return
	transfer.chunks[index]=bytes
	if transfer.chunks.size()!=count:return
	var complete:=PackedByteArray()
	for i in count:complete.append_array(transfer.chunks[i])
	precision_transfers.erase(sequence)
	var decoded: Variant=bytes_to_var(complete)
	if not decoded is Dictionary or not decoded.get("payload") is Dictionary:return
	if decoded.get("kind")=="structure":receive(decoded.payload,[],true)
	elif decoded.get("kind")=="motion":receive_motion(decoded.payload)

func _key(peer: int,id: String,slot: int) -> String:return "%d:%s:%d"%[peer,id,slot]

func _part_center(part: Dictionary) -> Vector3:
	if part.has("position"):return Precision.center(part)
	return Vector3(float(part.x),float(part.y),float(part.z))*.3+Vector3(0,.36,0)

func _part_size(kind: String) -> Vector3:
	if kind=="wheel":return Vector3(.09,.28,.28)
	if kind in ["pcb","battery","switch"]:return Vector3(.24,.12,.24)
	return Vector3(.28,.2,.28)

func _bounds(parts: Array) -> Dictionary:
	var low:=Vector3.INF
	var high:=-Vector3.INF
	for part in parts:
		if part.has("position"):
			var box:=Precision.world_bounds(part)
			low=low.min(box.position)
			high=high.max(box.end)
			continue
		var point:=_part_center(part)
		var extent:=_part_size(str(part.type))
		if int(part.get("turns",0))%2==1:extent=Vector3(extent.z,extent.y,extent.x)
		var half:=extent*.5
		low=low.min(point-half)
		high=high.max(point+half)
	return {"center":(low+high)*.5,"size":high-low}

func _clear_space(position: Vector3,bounds: Dictionary,exclude: Array[RID]=[]) -> bool:
	var query:=PhysicsShapeQueryParameters3D.new()
	var shape:=BoxShape3D.new();shape.size=bounds.size
	query.shape=shape;query.transform=Transform3D(Basis.IDENTITY,position+bounds.center);query.collision_mask=1
	query.exclude=exclude
	return get_world_3d().direct_space_state.intersect_shape(query,1).is_empty()

func _placement(pose: Vector3,peer: int,bounds: Dictionary) -> Vector3:
	if pose.y < -0.5 or pose.y>10:return Vector3.INF
	var yaw: float=game.player.rotation.y if peer==1 else float(game.session.poses.get(peer,{}).get("yaw",0.0))
	for offset in [Vector3(0,0,-1.4),Vector3(1.4,0,0),Vector3(-1.4,0,0),Vector3(0,0,1.4)]:
		var candidate: Vector3=pose+offset.rotated(Vector3.UP,yaw)
		var query:=PhysicsRayQueryParameters3D.create(candidate+Vector3.UP*.15,candidate-Vector3.UP*2.0,1)
		var ground:=get_world_3d().direct_space_state.intersect_ray(query)
		if ground.is_empty() or ground.normal.y<.95:continue
		var feet_y:=float(ground.position.y)
		candidate.y=feet_y-float(bounds.center.y)+float(bounds.size.y)*.5+.015
		var room_id: String=str(game.campus.registry.locate(candidate))
		if room_id in ["exterior","stairs","lobby"]:continue
		var near:=false
		var volume:=AABB(candidate+bounds.center-bounds.size*.5,bounds.size)
		for other in placed.values():
			var box: Dictionary=other.bounds
			if volume.intersects(AABB(other.position+box.center-box.size*.5,box.size)):near=true;break
		if near:continue
		if _clear_space(candidate,bounds):return candidate
	return Vector3.INF

func _sync() -> void:
	if not game.session.online or not multiplayer.is_server():return
	var peers: Array=game.session.connected_peers()
	for peer in sent_structure.keys():
		if peer not in peers:sent_structure.erase(peer);precision_motion_join_baselines.erase(peer)
	for peer in peers:
		var previous: Dictionary=sent_structure.get(peer,{})
		var pose: Vector3=_pose(peer)
		var keys: Dictionary={}
		for key in placed:
			var item: Dictionary=placed[key]
			var limit:=INTEREST_LEAVE_DISTANCE_SQUARED if previous.has(key) else INTEREST_ENTER_DISTANCE_SQUARED
			if int(item.owner)==peer or pow(_distance_to_item(pose,item),2)<=limit:keys[key]=true
		if previous==keys and sent_structure.has(peer):continue
		var removed: Array=[]
		for key in previous:
			if not keys.has(key):removed.append(key);_forget_precision_join(peer,key)
		var chunk: Dictionary={}
		var total_bytes:=0
		var failed: Array=[]
		for key in keys:
			if previous.has(key):continue
			var row:=_wire_item(placed[key],peer)
			var row_bytes: int=var_to_bytes({key:row}).size()
			if row_bytes>STRUCTURE_CHUNK_TARGET:
				if _send_large(peer,"structure",{key:row}):_remember_precision_join(peer,key,placed[key])
				else:failed.append(key)
				continue
			if not chunk.is_empty() and total_bytes+row_bytes>STRUCTURE_CHUNK_TARGET:
				receive.rpc_id(peer,chunk,removed,false)
				chunk={}
				removed=[]
				total_bytes=0
			chunk[key]=row
			total_bytes+=row_bytes
			_remember_precision_join(peer,key,placed[key])
		# An empty final packet also closes a first sync with no placed items.
		receive.rpc_id(peer,chunk,removed,true)
		for key in failed:keys.erase(key)
		sent_structure[peer]=keys

func _placement_result(peer: int,message: String) -> void:
	if peer==1:receive_placement(message)
	elif game.session.roster.has(peer):receive_placement.rpc_id(peer,message)

@rpc("authority","call_remote","reliable")
func receive_placement(message: String) -> void:
	var blueprint_id:=pending_blueprint
	pending_blueprint=""
	last_placement_result=message
	notice(message)
	placement_finished.emit(blueprint_id,message)

@rpc("authority","call_remote","reliable")
func notice(message: String) -> void:
	if is_instance_valid(game) and is_instance_valid(game.ui):game.ui.log_message(message.left(140))

@rpc("authority","call_remote","reliable")
func receive(additions: Dictionary,removals: Array,final: bool) -> void:
	if additions.size()>MAX_PLACEMENTS or removals.size()>MAX_PLACEMENTS or var_to_bytes(additions).size()>MAX_PRECISION_TRANSFER_BYTES:
		structural_additions.clear()
		structural_removals.clear()
		return
	for item in additions.values():
		if item.has("precision"):
			item.parts=item.precision.parts
			item.precision_inputs=item.get("precision_motion",{}).get("inputs",{})
	structural_additions.merge(additions,true)
	structural_removals.append_array(removals)
	if not final:return
	for key in structural_removals:placed.erase(key)
	placed.merge(structural_additions,true)
	structural_additions.clear()
	structural_removals.clear()

# Reliable updates share the structural channel, so an old update cannot
# affect a new invention reusing a retrieved copy's slot.
@rpc("authority","call_remote","reliable")
func receive_motion(updates: Dictionary) -> void:
	if updates.size()>MAX_PLACEMENTS or var_to_bytes(updates).size()>MAX_PRECISION_TRANSFER_BYTES:return
	for key in updates:
		if not placed.has(key) or not updates[key] is Dictionary:continue
		var update: Dictionary=updates[key].duplicate(false)
		if update.has("precision_motion"):
			if not update.precision_motion is Dictionary:continue
			var merged:=_merge_precision_motion(placed[key].get("precision_motion",{}),update.precision_motion)
			placed[key].precision_motion=merged
			placed[key].precision_inputs=merged.get("inputs",{})
			update.erase("precision_motion")
		placed[key].merge(update,true)

func _process(delta: float) -> void:
	if not is_instance_valid(game):return
	if is_instance_valid(precision_panel) and not placed.has(precision_panel.key):precision_panel._close()
	if is_instance_valid(pcb_panel) and not placed.has(pcb_panel.key):
		pcb_panel._close()
	if not precision_pointer_key.is_empty():
		var view: Node3D=visuals.get(precision_pointer_key)
		var pressed:=Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_physical_key_pressed(game.player.keys.interact)
		if not is_instance_valid(view) or not placed.has(precision_pointer_key) or not pressed or not game.player.enabled:_finish_precision_pointer()
		else:
			var camera: Camera3D=game.camera
			view.pointer_motion(camera.global_position,-camera.global_basis.z)
			precision_pointer_clock+=delta
			if precision_pointer_clock>=.2:precision_pointer_clock=0.0;view.renew_input()
	if not local_hold.is_empty():
		var pressed:=Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT if local_hold.right else MOUSE_BUTTON_LEFT) or Input.is_physical_key_pressed(game.player.keys.interact)
		if not pressed or not game.player.enabled:
			_request({"op":"control","key":local_hold.key,"control":local_hold.control,"pressed":false})
			local_hold.clear()
		else:
			send_clock+=delta
			if send_clock>.25:
				send_clock=0
				_request({"op":"control","key":local_hold.key,"control":local_hold.control,"pressed":true})
	for key in visuals.keys():
		if not placed.has(key):visuals[key].queue_free();visuals.erase(key)
	for key in placed:
		var item: Dictionary=placed[key]
		if not is_instance_valid(visuals.get(key)):visuals[key]=_create_view(key,item)
		var root: Node3D=visuals[key]
		if not is_instance_valid(root):
			visuals.erase(key)
			continue
		root.position=item.position if multiplayer.is_server() else root.position.lerp(item.position,1.0-exp(-delta*18.0))
		root.rotation.y=float(item.yaw)
		if item.has("precision"):
			root.update_state(item.get("precision_motion",{}))
			continue
		for control in ["A","B"]:
			# Every physical switch wired to a logical channel shows its state.
			for node in root.find_children("Control"+control+"*","",true,false):
				var button:=node as Node3D
				if is_instance_valid(button):button.position.y=.10 if item.state[control] else .14
		for shaft in root.get_meta("shafts",[]):
			if shaft.get_meta("kind")=="wheel" and item.effective.get(shaft.get_meta("control",""),false):shaft.rotation.x=float(item.angle)
		if not multiplayer.is_server():
			var joints: Array=root.get_meta("joints",[])
			var articulation_changed:=false
			for joint in joints:
				if joint.chain.is_empty():continue
				var angle: float=item.get("hinge_angles",{}).get(joint.index,0.0)
				var next:=move_toward(float(joint.angle),angle,Model.HINGE_SPEED*delta)
				articulation_changed=articulation_changed or not is_equal_approx(next,float(joint.angle))
				joint.angle=next
			if articulation_changed:_apply_hinges(joints)

func _apply_hinges(joints: Array) -> void:
	for joint in joints:
		var pose:=Model.hinge_pose(joints,joint.chain)
		for binding in joint.bindings:binding.node.transform=pose*binding.rest

# The physics query excludes our own rigid body, so explicitly test each
# rotating part against the stationary parts of that SAME assembly.
# Inventions rotate on the Y axis; four separating axes suffice for their boxes.
static func _box_overlap(a: Transform3D,a_size: Vector3,b: Transform3D,b_size: Vector3) -> bool:
	if absf(a.origin.y-b.origin.y)>=(a_size.y+b_size.y)*.5-0.002:return false
	var axes_a: Array[Vector2]=[Vector2(a.basis.x.x,a.basis.x.z).normalized(),Vector2(a.basis.z.x,a.basis.z.z).normalized()]
	var axes_b: Array[Vector2]=[Vector2(b.basis.x.x,b.basis.x.z).normalized(),Vector2(b.basis.z.x,b.basis.z.z).normalized()]
	var between:=Vector2(b.origin.x-a.origin.x,b.origin.z-a.origin.z)
	for axis in axes_a+axes_b:
		var extent_a:=absf(axis.dot(axes_a[0]))*a_size.x*.5+absf(axis.dot(axes_a[1]))*a_size.z*.5
		var extent_b:=absf(axis.dot(axes_b[0]))*b_size.x*.5+absf(axis.dot(axes_b[1]))*b_size.z*.5
		if absf(axis.dot(between))>=extent_a+extent_b-0.002:return false
	return true

static func _shape_extents(basis: Basis,half: Vector3) -> Vector3:
	return Vector3(absf(basis.x.x)*half.x+absf(basis.y.x)*half.y+absf(basis.z.x)*half.z,
		absf(basis.x.y)*half.x+absf(basis.y.y)*half.y+absf(basis.z.y)*half.z,
		absf(basis.x.z)*half.x+absf(basis.y.z)*half.y+absf(basis.z.z)*half.z)

func _live_bounds(solid: StaticBody3D) -> Dictionary:
	var low:=Vector3.INF
	var high:=-Vector3.INF
	for child in solid.get_children():
		if not child is CollisionShape3D or not child.shape is BoxShape3D:continue
		var half: Vector3=child.shape.size*.5
		var extent:=_shape_extents(child.transform.basis,half)
		low=low.min(child.position-extent)
		high=high.max(child.position+extent)
	return {"center":(low+high)*.5,"size":high-low}

func _hinge_clear(view: Node3D,joint: Dictionary,angle: float) -> bool:
	var solid: StaticBody3D=view.get_node("Solid")
	var query:=PhysicsShapeQueryParameters3D.new()
	query.collision_mask=1
	query.exclude=[solid.get_rid()]
	var space:=get_world_3d().direct_space_state
	var joints: Array=view.get_meta("joints",[])
	var moving: Dictionary={}
	for affected in joints:
		if joint.index not in affected.chain:continue
		var pose:=Model.hinge_pose(joints,affected.chain,joint.index,angle)
		for binding in affected.bindings:
			var collider:=binding.node as CollisionShape3D
			if collider==null or collider.get_parent()!=solid:continue
			var next_transform: Transform3D=pose*binding.rest
			moving[collider.get_instance_id()]={"transform":next_transform,"size":collider.shape.size}
			query.shape=collider.shape
			query.transform=solid.global_transform*next_transform
			if not space.intersect_shape(query,1).is_empty():return false
	# Hinge pivot boxes are intentionally articulation bearings. Their
	# adjacent moving arm would otherwise clip the pivot's square corners
	# after about ten degrees and lock every valid 65-degree hinge.
	var bearings: Dictionary={}
	for chain_index in joint.chain:
		var part_index: int=int(joints[chain_index].part_index)
		if part_index>=0 and part_index<solid.get_child_count():
			bearings[solid.get_child(part_index).get_instance_id()]=true
	for moving_part in moving.values():
		for other in solid.get_children():
			if not other is CollisionShape3D or not other.shape is BoxShape3D:continue
			if moving.has(other.get_instance_id()) or bearings.has(other.get_instance_id()):continue
			if _box_overlap(moving_part.transform,moving_part.size,other.transform,other.shape.size):return false
	return true

func _release_pcb(holder_key: String) -> void:
	var holder: Dictionary=pcb_holders[holder_key]
	if simulators.has(holder.key):
		var release: Dictionary=holder.get("command",{}).duplicate(true)
		if str(release.get("op","")) in ["touch","press"]:release={"op":"release"}
		elif release.has("pressed"):release.pressed=false
		simulators[holder.key].runtime.input(str(holder.id),false,false,release)
		if placed.has(holder.key) and simulators[holder.key].runtime.has_method("input_states"):
			var item: Dictionary=placed[holder.key]
			var current: Dictionary=simulators[holder.key].runtime.input_states()
			if item.get("pcb_controls",{})!=current:
				item.pcb_controls=current
				pending_motion[holder.key]=true
	pcb_holders.erase(holder_key)

## Save only changed consumable state, using the existing authenticated
## host profile transaction. Never trust a client-supplied inventory.
func _capture_fluid_settings(only_key: String="") -> void:
	if not multiplayer.is_server():return
	var keys: Array=[only_key] if not only_key.is_empty() else precision_simulators.keys()
	for key in keys:
		if not precision_simulators.has(key) or not placed.has(key) or not saved_fluid.has(key):continue
		var current: Dictionary=precision_simulators[key].fluid_inventory()
		if current==saved_fluid[key]:
			pending_passives.erase(key);continue
		var item: Dictionary=placed[key]
		pending_passives[key]={"peer":int(item.owner),"id":str(item.id),"slot":int(item.slot),"settings":current}

func checkpoint_passives(refresh_fluid: bool=true) -> void:
	if not is_instance_valid(game) or not multiplayer.is_server():return
	# Explicit world-save requests must include the latest inventory, even
	# when the periodic five-second capture has not elapsed yet.
	if refresh_fluid:_capture_fluid_settings()
	if pending_passives.is_empty():return
	var peers := {}
	for key in pending_passives:
		var entry: Dictionary=pending_passives[key]
		if not peers.has(entry.peer):peers[entry.peer]=[]
		peers[entry.peer].append(key)
	for peer in peers:
		var updates: Array=[]
		for key in peers[peer]:
			var entry: Dictionary=pending_passives[key]
			updates.append({"id":entry.id,"slot":entry.slot,"settings":entry.settings})
		var error: String=game.electronics_trade.authority.save_invention_passives(int(peer),updates)
		if error.is_empty():
			for key in peers[peer]:
				if saved_fluid.has(key):saved_fluid[key]=pending_passives[key].settings.duplicate(true)
				pending_passives.erase(key)
		else:notice(error)

func _physics_process(delta: float) -> void:
	if not is_instance_valid(game) or not multiplayer.is_server():return
	if not saved_fluid.is_empty():
		fluid_checkpoint_clock+=delta
		if fluid_checkpoint_clock>=5.0:
			fluid_checkpoint_clock=0.0;_capture_fluid_settings()
	if not pending_passives.is_empty():
		passive_clock+=delta
		if passive_clock>=1.0:
			passive_clock=0.0
			checkpoint_passives(false)
	var now:=Time.get_ticks_msec()
	for hold_id in precision_holders.keys():
		var hold: Dictionary=precision_holders[hold_id]
		if now>int(hold.expiry):
			if precision_simulators.has(hold.key):
				var release: Dictionary=hold["values"].duplicate(true)
				if release.has("grab_target"):release={"grab_release":true}
				elif release.has("torque"):release.torque=0.0
				elif release.get("op","") in ["touch","press","move"]:release={"op":"release"}
				else:release.pressed=false
				precision_simulators[hold.key].set_input(hold.id,release)
			precision_holders.erase(hold_id)
	for holder_key in pcb_holders.keys():
		var holder: Dictionary=pcb_holders[holder_key]
		if now>int(holder.expiry):_release_pcb(holder_key)
	for key in placed:
		var item: Dictionary=placed[key]
		var changed:=false
		if precision_simulators.has(key):
			var runtime: RefCounted=precision_simulators[key]
			runtime.advance(delta,maxi(500,6000/maxi(1,precision_simulators.size())))
			var snapshot: Dictionary=runtime.snapshot()
			item.precision_motion=_precision_motion(snapshot)
			item.bounds=_bounds(snapshot.parts)
			pending_motion[key]=true
			continue
		if simulators.has(key):
			var simulator: Dictionary=simulators[key]
			simulator.clock+=delta
			var steps:=0
			while float(simulator.clock)+0.000001>=PCB_STEP and steps<PCB_CATCHUP_LIMIT:
				var pcb_result: Dictionary=simulator.runtime.tick(PCB_STEP)
				simulator.clock=maxf(0.0,float(simulator.clock)-PCB_STEP)
				steps+=1
				var pcb_error: String=str(pcb_result.get("error","")) if not pcb_result.get("ok",false) else ""
				if pcb_error!=str(item.pcb_error):item.pcb_error=pcb_error;changed=true
				for control in ["A","B"]:
					var voltage: float=float(pcb_result.get(control,0.0)) if pcb_result.get("ok",false) else 0.0
					var previous: float=float(item.pcb_voltage[control])
					# A small change across the activation knee is significant
					# even when it falls below the 10 mV telemetry deadband.
					var crossed_threshold: bool=(voltage>=2.5)!=(previous>=2.5)
					if absf(voltage-previous)>.01 or crossed_threshold:
						item.pcb_voltage[control]=voltage
						changed=true
		for control in ["A","B"]:
			if item.controls[control]=="hold" and item.state[control] and now>int(item.expiry[control]):item.state[control]=false;item.holder[control]=0;changed=true
			var effective:=Model.energized(item.drive[control],item.state[control],item.pcb_voltage[control])
			if effective!=bool(item.effective[control]):item.effective[control]=effective;changed=true
		var hinge_view: Node3D=visuals.get(key)
		if is_instance_valid(hinge_view):
			var joints: Array=hinge_view.get_meta("joints",[])
			var articulation_changed:=false
			for joint in joints:
				if joint.chain.is_empty():continue
				var angle: float
				if joint.control=="":
					angle=move_toward(float(joint.angle),Model.HINGE_OPEN if joint.manual else 0.0,Model.HINGE_SPEED*delta)
				else:
					angle=Model.hinge_angle(joint.angle,joint.control,item.effective,item.features.battery,delta)
				if not is_equal_approx(angle,float(joint.angle)) and _hinge_clear(hinge_view,joint,angle):
					joint.angle=angle
					item.hinge_angles[joint.index]=angle
					articulation_changed=true
					changed=true
			if articulation_changed:
				_apply_hinges(joints)
				item.bounds=_live_bounds(hinge_view.get_node("Solid"))
		var drive_direction: Vector3=Model.wheel_drive(item.parts,item.effective,bool(item.features.battery))
		if drive_direction!=Vector3.ZERO:
			var view: StaticBody3D=visuals.get(key)
			var solid: StaticBody3D=view.get_node("Solid") if is_instance_valid(view) else null
			var next: Vector3=item.position+(drive_direction*delta*.5).rotated(Vector3.UP,float(item.yaw))
			if is_instance_valid(solid) and game.campus.registry.locate(next)==game.campus.registry.locate(item.position):
				# Moving geometry has a different envelope after a hinge swings.
				item.bounds=_live_bounds(solid)
				if _clear_space(next,item.bounds,[solid.get_rid()]):
					item.position=next
					view.position=next
					item.angle=wrapf(float(item.angle)+delta*.5/.14,0,TAU)
					changed=true
		if changed:pending_motion[key]=true
	sync_clock+=delta
	if sync_clock<.1:return
	sync_clock=fmod(sync_clock,.1)
	_sync()
	_broadcast_motion()

func _create_view(key: String,item: Dictionary) -> StaticBody3D:
	if item.has("precision"):
		var precision:=PrecisionWorldView.new();add_child(precision);precision.position=item.position;precision.build(key,item);precision.input_requested.connect(_precision_pointer_input.bind(key));return precision
	var root:=StaticBody3D.new();root.collision_layer=4;root.collision_mask=0
	root.set_meta("role","invention");root.set_meta("invention_key",key);root.set_meta("label",str(item.name)+" · retrieve")
	add_child(root)
	root.position=item.position
	var solid:=StaticBody3D.new()
	solid.name="Solid";solid.collision_layer=1;solid.collision_mask=0;root.add_child(solid)
	var shafts: Array=[]
	var bindings: Array=[]
	var switch_mounts: Dictionary={}
	for part in item.parts:
		var kind:=str(part.type)
		var pivot:=Node3D.new();pivot.position=_part_center(part);root.add_child(pivot)
		if kind=="structural_block":pivot.basis=Precision.orientation(part)
		else:pivot.rotation.y=float(part.get("turns",0))*PI*.5
		pivot.set_meta("assembly_kind",kind)
		if kind=="switch" and str(part.get("control","")) in ["A","B"]:
			var channel: String=str(part.control)
			if not switch_mounts.has(channel):switch_mounts[channel]=[]
			switch_mounts[channel].append(pivot)
		var part_hit:=CollisionShape3D.new()
		var part_box:=BoxShape3D.new();part_box.size=Precision.dimensions(part) if kind=="structural_block" else _part_size(kind);part_hit.shape=part_box;part_hit.transform=pivot.transform;solid.add_child(part_hit)
		var moving_nodes: Array=[{"node":pivot,"rest":pivot.transform},{"node":part_hit,"rest":part_hit.transform}]
		var interaction_shape:=CollisionShape3D.new()
		interaction_shape.shape=part_box
		interaction_shape.transform=part_hit.transform
		root.add_child(interaction_shape)
		moving_nodes.append({"node":interaction_shape,"rest":interaction_shape.transform})
		bindings.append(moving_nodes)
		var mesh:=MeshInstance3D.new()
		if kind=="wheel":
			var cylinder:=CylinderMesh.new();cylinder.top_radius=.14;cylinder.bottom_radius=.14;cylinder.height=.09;mesh.mesh=cylinder;mesh.rotation.z=PI/2
			# Roll on a child axis so a hinge can rotate the entire wheel mount.
			var shaft:=Node3D.new()
			shaft.set_meta("kind",kind)
			shaft.set_meta("control",part.get("motor_control",""))
			pivot.add_child(shaft)
			shaft.add_child(mesh)
			shafts.append(shaft)
		elif kind=="dc_motor":
			var cylinder:=CylinderMesh.new();cylinder.top_radius=.09;cylinder.bottom_radius=.09;cylinder.height=.20;mesh.mesh=cylinder;mesh.rotation.z=PI/2
			pivot.add_child(mesh)
		else:
			var box:=BoxMesh.new();box.size=Precision.dimensions(part) if kind=="structural_block" else _part_size(kind);mesh.mesh=box
			pivot.add_child(mesh)
		var material:=StandardMaterial3D.new();material.albedo_color=Color(str(Materials.info(part.material).color if kind=="structural_block" else Model.PARTS.get(kind,{}).get("color","777777")));mesh.material_override=material
		preload("res://scripts/campus/facilities/circuit_studio/assembly_part_art.gd").add_details(mesh,kind)
		if kind=="pcb" and part.has("pin_map") and (item.drive.A!="manual" or item.drive.B!="manual"):
			var pcb_target:=StaticBody3D.new();pcb_target.collision_layer=4;pcb_target.collision_mask=0;pcb_target.position=pivot.position+Vector3(0,.24,0);root.add_child(pcb_target)
			pcb_target.set_meta("role","invention_pcb");pcb_target.set_meta("invention_key",key);pcb_target.set_meta("label",str(item.name)+" · inspect live PCB")
			var pcb_hit:=CollisionShape3D.new();var pcb_shape:=BoxShape3D.new();pcb_shape.size=Vector3(.28,.16,.28);pcb_hit.shape=pcb_shape;pcb_target.add_child(pcb_hit)
			moving_nodes.append({"node":pcb_target,"rest":pcb_target.transform})
	root.set_meta("shafts",shafts)
	var joints:=Model.hinges(item.parts)
	for index in joints.size():
		var joint:=joints[index]
		joint.pivot.y+=.22 # The editor displays the same grid below the installed body.
		joint.index=index
		joint.angle=float(item.get("hinge_angles",{}).get(index,0.0))
		joint.manual=false
		joint.bindings=[]
		for part_index in joint.indices:joint.bindings.append_array(bindings[part_index])
		if joint.control=="" and not joint.chain.is_empty():
			var target:=StaticBody3D.new()
			target.collision_layer=4
			target.collision_mask=0
			target.position=joint.pivot
			root.add_child(target)
			target.set_meta("role","invention_hinge")
			target.set_meta("invention_key",key)
			target.set_meta("joint",index)
			target.set_meta("label",str(item.name)+" · swing hinge")
			var shape:=CollisionShape3D.new()
			var box:=BoxShape3D.new()
			box.size=Vector3(.3,.3,.3)
			shape.shape=box
			target.add_child(shape)
			bindings[joint.part_index].append({"node":target,"rest":target.transform})
	for joint in joints:
		if joint.chain.size()>1:joints[joint.chain[-2]].bindings.append_array(bindings[joint.part_index])
	root.set_meta("joints",joints)
	_apply_hinges(joints)
	for control in ["A","B"]:
		if not item.features.get("switch_"+control.to_lower(),false):continue
		var mounts: Array=switch_mounts.get(control,[])
		for switch_index in mounts.size():
			var mount: Node3D=mounts[switch_index]
			if not is_instance_valid(mount):continue
			# Each switch is genuinely interactive, including duplicated A/B
			# channels and switches inside moving nested subassemblies.
			var button:=StaticBody3D.new()
			button.name="Control"+control+(str(switch_index+1) if switch_index>0 else "")
			button.collision_layer=4;button.collision_mask=0;button.position=Vector3(0,.14,0);mount.add_child(button)
			button.set_meta("role","invention_control");button.set_meta("invention_key",key);button.set_meta("control",control);button.set_meta("label",str(item.name)+" · control "+control+" ("+str(item.controls[control])+")")
			var cap:=MeshInstance3D.new();var box:=BoxMesh.new();box.size=Vector3(.18,.1,.18);cap.mesh=box;button.add_child(cap)
			var color:=StandardMaterial3D.new();color.albedo_color=Color("e2ad65" if control=="A" else "83cae0");cap.material_override=color
			var button_hit:=CollisionShape3D.new();var button_shape:=BoxShape3D.new();button_shape.size=Vector3(.22,.13,.22);button_hit.shape=button_shape;button.add_child(button_hit)
	return root

func _clear_visuals() -> void:
	for view in visuals.values():if is_instance_valid(view):view.queue_free()
	visuals.clear()
