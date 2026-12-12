extends StaticBody3D
const FlexibleArt=preload("res://scripts/campus/facilities/circuit_studio/precision_flexible_art.gd")
var flexible_nodes: Dictionary={}
## Host and clients share the same persistent rendering objects. Simulation
## messages update poses and observations, never rebuild the invention scene.
const P=preload("res://scripts/campus/facilities/circuit_studio/precision_model.gd")
const Deform=preload("res://scripts/campus/facilities/circuit_studio/precision_deformation.gd")
const M=preload("res://scripts/campus/facilities/circuit_studio/precision_materials.gd")
const E=preload("res://scripts/campus/facilities/circuit_studio/precision_electrical.gd")
const EArt=preload("res://scripts/campus/facilities/circuit_studio/precision_component_art.gd")
const Art=preload("res://scripts/campus/facilities/circuit_studio/precision_mechanical_geometry.gd")
const JoinedArt=preload("res://scripts/campus/facilities/circuit_studio/precision_joined_geometry.gd")
const Sound=preload("res://scripts/circuit_audio.gd")
signal input_requested(id: String,values: Dictionary)
var blueprint: Dictionary={}
var nodes: Dictionary={}
var shapes: Dictionary={}
var targets: Dictionary={}
var moving_shapes: Dictionary={}
static var _shape_cache: Dictionary={}
static var _shape_order: Array=[]
var routes: Dictionary={}
var parts: Dictionary={}
var solid: StaticBody3D
var sound: Node3D
var wire_points: Dictionary={}
var wire_health: Dictionary={}
var fracture_geometry: Dictionary={}
var last_motion: Dictionary={}
var liquid_view=preload("res://scripts/campus/facilities/circuit_studio/precision_liquid_view.gd").new()
var wire_mesh_cache: Dictionary={}
var pointer_active:=false
var physical_grab: Dictionary={}
var active_surface: Node3D
var active_surface_point:=Vector3.ZERO
var held_commands: Dictionary={}

func build(key: String,item: Dictionary) -> void:
	blueprint=item.precision.duplicate(true)
	collision_layer=4;collision_mask=0
	set_meta("role","invention_precision")
	set_meta("invention_key",key)
	set_meta("label",str(item.name)+" · inspect / operate")
	solid=StaticBody3D.new();solid.name="Solid";solid.collision_layer=1;solid.collision_mask=0;add_child(solid)
	sound=Sound.new();add_child(sound)
	var joined: Dictionary={}
	for group in blueprint.get("groups",[]):
		if group.kind!="rigid":continue
		var ids:=P.leaves(blueprint,[group.id])
		var members: Array=blueprint.parts.filter(func(part):return part.id in ids)
		for id in ids:joined[id]=members
	for part in blueprint.parts:
		var art: Node3D
		if part.type=="structural_block":
			var mesh:=MeshInstance3D.new()
			if joined.has(part.id):mesh.mesh=JoinedArt.mesh(part,joined[part.id])
			else:
				var box:=BoxMesh.new();box.size=P.dimensions(part);mesh.mesh=box
			mesh.material_override=M.surface(str(part.material));art=mesh
		elif part.type=="electrical":art=EArt.create(part,blueprint.get("definitions",{}))
		else:art=Art.build(part)
		add_child(art);art.transform=P.pose(part);nodes[part.id]=art
		if part.type=="structural_block":art.set_meta("rest_mesh",art.mesh)
		if art.has_signal("input_requested"):art.connect("input_requested",_physical_command.bind(str(part.id)))
		var geometry: Shape3D
		if part.type in ["structural_block","physical_input"]:
			var box:=BoxShape3D.new();box.size=P.dimensions(part);geometry=box
		else:geometry=_cached_collision(part,art,"base",blueprint.get("definitions",{}))
		var shape:=CollisionShape3D.new();shape.shape=geometry;shape.transform=art.transform;solid.add_child(shape);shapes[part.id]=shape
		var target:=CollisionShape3D.new();target.shape=geometry;target.transform=art.transform;add_child(target);targets[part.id]=target
		if part.type=="physical_input":
			shape.disabled=true;target.disabled=true
		else:
			var movers: Array=[]
			for child_name in ["Rotor","Plunger"]:
				var mover:=art.get_node_or_null(child_name) as Node3D
				if mover==null:continue
				var local_shape:=_cached_collision(part,mover,child_name,blueprint.get("definitions",{}))
				if local_shape==null:continue
				var moving:=CollisionShape3D.new();moving.shape=local_shape;moving.transform=art.transform*mover.transform;solid.add_child(moving)
				var moving_target:=CollisionShape3D.new();moving_target.shape=local_shape;moving_target.transform=moving.transform;add_child(moving_target)
				movers.append({"node":mover,"solid":moving,"target":moving_target})
			if not movers.is_empty():moving_shapes[part.id]=movers
		parts[part.id]=part.duplicate(true)
	for wire in blueprint.get("wires",[]):
		var route:=Node3D.new();route.name="Wire";add_child(route);routes[wire.id]=route
		var material:=StandardMaterial3D.new();material.albedo_color=Color(str(wire.color));material.roughness=.55
		route.set_meta("wire_material",material)
		for _segment in wire.points.size()+1:_append_wire_segment(route,float(wire.thickness))
	_update_wires()
	FlexibleArt.sync(self,flexible_nodes,parts.values(),blueprint.get("joints",[]))
	update_state(item.get("precision_motion",{}))

## Concave collision is appropriate here: the campus invention is a static
## body moved by the authoritative custom physics solver. Reuse immutable
## meshes per geometry; only child transforms change while a motor turns.
static func _collect_faces(root: Node3D,transform: Transform3D,faces: PackedVector3Array,base: bool) -> void:
	if root.name=="OpticalHalo":return
	if root is MeshInstance3D and root.mesh!=null:
		for vertex in root.mesh.get_faces():faces.append(transform*vertex)
	for child in root.get_children():
		if not child is Node3D:continue
		if base and str(child.name) in ["Rotor","Plunger"]:continue
		_collect_faces(child,transform*child.transform,faces,base)

static func _cached_collision(part: Dictionary,art: Node3D,role: String,definitions: Dictionary) -> Shape3D:
	var geometry: Dictionary={}
	var parameters: Dictionary=part.get("parameters",{})
	for key in ["catalog_id","teeth","module","face_width","height","radius","length","bore","pressure_angle","cone_angle","helix_angle","handedness","shaft_radius","shaft_length","pitch_diameter","starts","segments"]:
		if parameters.has(key):geometry[key]=parameters[key]
	var signature:=str([part.type,part.dimensions,geometry,part.has("submaterials"),role])
	if str(parameters.get("catalog_id","")).begins_with("ic:"):signature+=str(hash(definitions))
	if _shape_cache.has(signature):return _shape_cache[signature]
	var faces:=PackedVector3Array()
	_collect_faces(art,Transform3D.IDENTITY,faces,role=="base")
	var result: Shape3D
	if faces.size()>=3:
		var concave:=ConcavePolygonShape3D.new()
		concave.set_faces(faces)
		concave.backface_collision=true
		result=concave
	_shape_cache[signature]=result;_shape_order.append(signature)
	if _shape_order.size()>128:_shape_cache.erase(_shape_order.pop_front())
	return result

func _append_wire_segment(route: Node3D,diameter: float) -> void:
	if not wire_mesh_cache.has(diameter):
		var tube:=CylinderMesh.new()
		tube.top_radius=diameter*.5;tube.bottom_radius=tube.top_radius;tube.radial_segments=8;tube.height=1.0
		wire_mesh_cache[diameter]=tube
	var segment:=MeshInstance3D.new()
	segment.mesh=wire_mesh_cache[diameter];segment.material_override=route.get_meta("wire_material")
	route.add_child(segment)

func _sync_fracture_geometry(next: Dictionary) -> void:
	if next==fracture_geometry:return
	var original: Dictionary={}
	for part in blueprint.parts:original[part.id]=part
	for id in fracture_geometry:
		if next.has(id):continue
		if original.has(id):
			var part: Dictionary=original[id]
			var box:=BoxMesh.new();box.size=P.dimensions(part)
			nodes[id].mesh=box;nodes[id].set_meta("rest_mesh",box)
			var collision:=BoxShape3D.new();collision.size=box.size
			shapes[id].shape=collision;targets[id].shape=collision;parts[id]=part.duplicate(true)
		else:
			for collection in [nodes,shapes,targets]:
				if collection.has(id):
					var node: Node=collection[id]
					node.get_parent().remove_child(node);node.queue_free();collection.erase(id)
			parts.erase(id)
	for id in next:
		var part: Dictionary=next[id]
		if part.get("type","")!="structural_block":continue
		var dimensions:=P.dimensions(part)
		if not nodes.has(id):
			var art:=MeshInstance3D.new();art.material_override=M.surface(str(part.material));add_child(art);nodes[id]=art
			var collision_node:=CollisionShape3D.new();solid.add_child(collision_node);shapes[id]=collision_node
			var target:=CollisionShape3D.new();add_child(target);targets[id]=target
		var box:=BoxMesh.new();box.size=dimensions
		nodes[id].mesh=box;nodes[id].set_meta("rest_mesh",box)
		var collision:=BoxShape3D.new();collision.size=dimensions
		shapes[id].shape=collision;targets[id].shape=collision
		parts[id]=part.duplicate(true)
		var transform:=P.pose(part)
		nodes[id].transform=transform;shapes[id].transform=transform;targets[id].transform=transform
	fracture_geometry=next.duplicate(true)

func update_state(state: Dictionary) -> void:
	if is_same(last_motion,state):return
	last_motion=state
	liquid_view.update(self,state.get("liquid_particles",{}))
	wire_points=state.get("wire_points",{})
	wire_health=state.get("wire_measurements",{})
	if state.has("fracture_geometry"):_sync_fracture_geometry(state.fracture_geometry)
	for id in state.get("poses",{}):
		if not parts.has(id):continue
		var values: Array=state.poses[id]
		if values.size()!=2:continue
		parts[id].position=values[0].duplicate();parts[id].rotation=values[1].duplicate()
		var transform:=P.pose(parts[id])
		nodes[id].transform=transform;shapes[id].transform=transform;targets[id].transform=transform
	for id in state.get("measurements",{}):
		if not nodes.has(id):continue
		var part: Dictionary=parts[id]
		var readings: Dictionary=state.measurements[id]
		if part.type=="servo":part.actuator_angle=float(readings.get("angle",0.0))-deg_to_rad(float(part.parameters.initial_angle))
		elif part.type=="solenoid" or part.type in ["piston","hydraulic_cylinder","pneumatic_cylinder"]:part.actuator_displacement=float(readings.get("displacement",0.0))
		if part.type=="structural_block":
			var mesh_node:=nodes[id] as MeshInstance3D
			var deformation: Dictionary=readings.get("deformation",{})
			if mesh_node.get_meta("deform_signature",{})!=deformation:
				mesh_node.set_meta("deform_signature",deformation.duplicate(true))
				if deformation.is_empty():
					mesh_node.mesh=mesh_node.get_meta("rest_mesh")
					var box:=BoxShape3D.new();box.size=P.dimensions(part)
					shapes[id].shape=box;targets[id].shape=box
					part.erase("deformation")
				else:
					mesh_node.mesh=Deform.mesh(P.dimensions(part),deformation)
					var collision:=mesh_node.mesh.create_trimesh_shape()
					shapes[id].shape=collision;targets[id].shape=collision
					part.deformation=deformation.duplicate(true)
		var rotor:=nodes[id].get_node_or_null("Rotor") as Node3D
		if rotor!=null and part.type in ["dc_motor","servo","hinge","bearing","commutator","generator","fluid_turbine"]:rotor.rotation.y=float(readings.get("angle",0.0))-deg_to_rad(float(part.get("parameters",{}).get("initial_angle",0.0)))
		var plunger:=nodes[id].get_node_or_null("Plunger") as Node3D
		if plunger!=null:
			if not plunger.has_meta("rest"):plunger.set_meta("rest",plunger.position)
			plunger.position=plunger.get_meta("rest")+Vector3.UP*float(readings.get("displacement",0.0))
		if part.type=="electrical":EArt.update_state(nodes[id],readings,state.get("inputs",{}).get(id,{}).get("state",{}))
	for id in moving_shapes:
		for entry in moving_shapes[id]:
			var transform: Transform3D=nodes[id].transform*entry.node.transform
			entry.solid.transform=transform;entry.target.transform=transform
	var audio: Dictionary=state.get("audio",{})
	if not audio.is_empty():
		sound.update_circuit(audio.get("board",{}),audio.get("result",{}))
		for voice_id in sound.voices:
			var owner_id: String=str(audio.get("owners",{}).get(voice_id,""))
			if parts.has(owner_id):sound.voices[voice_id].position=P.center(parts[owner_id])
	elif not sound.voices.is_empty():sound.update_circuit({},{})
	_update_wires()
	FlexibleArt.sync(self,flexible_nodes,parts.values(),blueprint.get("joints",[]),state.get("measurements",{}))

func _update_wires() -> void:
	for wire in blueprint.get("wires",[]):
		if not parts.has(wire.a.part) or not parts.has(wire.b.part):continue
		var points: Array=[E.terminal_position(parts[wire.a.part],wire.a.pin,blueprint.get("definitions",{}))]
		for point in wire_points.get(wire.id,wire.points):points.append(P.vector(point))
		points.append(E.terminal_position(parts[wire.b.part],wire.b.pin,blueprint.get("definitions",{})))
		var route: Node3D=routes[wire.id]
		var health: Dictionary=wire_health.get(wire.id,{})
		var failed:=bool(health.get("failed",false))
		var wear:=clampf(1.0-float(health.get("health",1.0)),0.0,1.0)
		var signature: Array=[points,failed,wear]
		if route.get_meta("route_signature",[])==signature:continue
		route.set_meta("route_signature",signature)
		var material: StandardMaterial3D=route.get_meta("wire_material")
		material.albedo_color=Color(str(wire.color)).lerp(Color("442923"),wear)
		while route.get_child_count()<points.size()-1:_append_wire_segment(route,float(wire.thickness))
		for index in range(points.size()-1,route.get_child_count()):route.get_child(index).visible=false
		for i in points.size()-1:
			var segment:=route.get_child(i) as MeshInstance3D
			var delta: Vector3=points[i+1]-points[i]
			var length:=delta.length()
			segment.visible=length>0.000001
			if not segment.visible:continue
			var direction:=delta/length
			var right:=direction.cross(Vector3.FORWARD if absf(direction.z)<.9 else Vector3.RIGHT).normalized()
			var visible_length:=length*.82 if failed and i==int((points.size()-2)/2) else length
			segment.transform=Transform3D(Basis(right,direction,right.cross(direction)).scaled(Vector3(1,visible_length,1)),(points[i]+points[i+1])*.5)

## The campus caller supplies the player's world ray and owns input permission.
## The nearest physical component occludes controls behind it. Nested controls
## keep the same full identity used by the live panel and host reducer.
func begin_input(origin: Vector3,direction: Vector3) -> bool:
	end_input()
	if direction.length_squared()<1e-12:return false
	var hit:=P.ray_hit(to_local(origin),global_basis.inverse()*direction,parts.values())
	if hit.is_empty():return false
	if parts[hit.id].type=="physical_input":
		var normal: Vector3=(global_basis.inverse()*direction).normalized()
		var point: Vector3=hit.point
		var center:=P.center(parts[hit.id])
		physical_grab={"id":hit.id,"plane":Plane(normal,normal.dot(point)),"offset":center-point}
		pointer_active=true
		_publish_input(hit.id,{"grab_target":P.encode(center)})
		return true
	var art: Node3D=nodes.get(hit.id)
	if not is_instance_valid(art):return false
	var control:=EArt.hit_input(art,origin,direction)
	var kind:=str(control.get("kind",""))
	if kind not in ["button","toggle","io_keypad","xpt2046"]:return false
	var id:=str(hit.id)
	if not str(control.get("device_path","")).is_empty():id+="/"+str(control.device_path)
	if kind=="toggle":_publish_input(id,{"toggle":true});return true
	if kind=="button":
		pointer_active=true
		_publish_input(id,{"pressed":true})
		return true
	var surface: Node3D=control.get("surface")
	if not is_instance_valid(surface):return false
	active_surface=surface;pointer_active=true
	active_surface_point=surface.to_local(control.point)
	surface.set_interact(true)
	surface.pointer_event(active_surface_point,true)
	return true

func pointer_motion(origin: Vector3,direction: Vector3) -> void:
	if not pointer_active:return
	if not physical_grab.is_empty():
		var plane: Plane=physical_grab.plane
		var point: Variant=plane.intersects_ray(to_local(origin),global_basis.inverse()*direction)
		if point!=null:_publish_input(physical_grab.id,{"grab_target":P.encode(Vector3(point)+Vector3(physical_grab.offset))})
		return
	if not is_instance_valid(active_surface):return
	var plane:=Plane(active_surface.global_basis.y,active_surface.global_basis.y.dot(active_surface.global_position))
	var point: Variant=plane.intersects_ray(origin,direction)
	if point==null:return
	active_surface_point=active_surface.to_local(point)
	active_surface.pointer_motion(active_surface_point,Vector2.ZERO)

func end_input() -> void:
	var releasing:=held_commands.values().duplicate(true)
	pointer_active=false
	physical_grab.clear()
	if is_instance_valid(active_surface) and active_surface.is_inside_tree():
		active_surface.pointer_event(active_surface_point,false)
		active_surface.release_capture()
		# An input window may close before a network acknowledgment arrives.
		# Cancel locally queued drag samples and send the releases below now;
		# an obsolete queued move must not re-press a released touchscreen.
		active_surface.surface.pending.clear()
		active_surface.surface.awaiting_revision=-1
		active_surface.set_interact(false)
	active_surface=null
	for hold in releasing:
		var release: Dictionary=hold["values"].duplicate(true)
		if release.has("grab_target"):release={"grab_release":true}
		elif release.get("op","") in ["touch","press"]:release={"op":"release"}
		else:release.pressed=false
		input_requested.emit(hold.id,release)
	held_commands.clear()

func renew_input() -> void:
	if not pointer_active:return
	for hold in held_commands.values():input_requested.emit(hold.id,hold["values"].duplicate(true))

func _physical_command(command: Dictionary,id: String) -> void:
	var values:=command.duplicate(true)
	if values.has("device_path"):
		id+="/"+str(values.device_path);values.erase("device_path")
	values.erase("revision")
	_publish_input(id,values)

func _publish_input(id: String,values: Dictionary) -> void:
	var token:=id+":"+str(values.get("key",""))
	if values.get("op","")=="release":
		for previous in held_commands.keys():
			if held_commands[previous].id==id:held_commands.erase(previous)
	elif values.get("pressed",false)==true or values.has("grab_target"):held_commands[token]={"id":id,"values":values.duplicate(true)}
	else:held_commands.erase(token)
	input_requested.emit(id,values)

func _exit_tree() -> void:
	end_input()
