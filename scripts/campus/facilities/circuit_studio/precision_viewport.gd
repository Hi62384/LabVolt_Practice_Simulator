extends Control
const Fluid=preload("res://scripts/campus/facilities/circuit_studio/precision_fluid.gd")
var fluid_mode:=false
var fluid_start: Dictionary={}
const RopeRoute=preload("res://scripts/campus/facilities/circuit_studio/precision_rope_route.gd")
var rope_origin:=""
var rope_guides: Array[String]=[]
const FlexibleArt=preload("res://scripts/campus/facilities/circuit_studio/precision_flexible_art.gd")
var flexible_nodes: Dictionary={}
## One persistent camera, render target and scene per open editor. Geometry
## previews are transient; only a confirmed valid proposal changes a blueprint.
const P=preload("res://scripts/campus/facilities/circuit_studio/precision_model.gd")
const Deform=preload("res://scripts/campus/facilities/circuit_studio/precision_deformation.gd")
const M=preload("res://scripts/campus/facilities/circuit_studio/precision_materials.gd")
const Electrical=preload("res://scripts/campus/facilities/circuit_studio/precision_electrical.gd")
const ElectricalArt=preload("res://scripts/campus/facilities/circuit_studio/precision_component_art.gd")
const Mechanics=preload("res://scripts/campus/facilities/circuit_studio/precision_mechanics.gd")
const MechanicalArt=preload("res://scripts/campus/facilities/circuit_studio/precision_mechanical_geometry.gd")
const JoinedArt=preload("res://scripts/campus/facilities/circuit_studio/precision_joined_geometry.gd")
const TransformTools=preload("res://scripts/campus/facilities/circuit_studio/precision_transform.gd")
signal selection_changed(ids: Array)
signal committed(candidate: Dictionary)
signal feedback(message: String)
signal wire_selected(id: String)
signal input_requested(id: String,values: Dictionary)
signal probe_requested(endpoint: Dictionary)
var probe_mode:=false
var probe_points: Array=[]
var custom_library: Dictionary={}
var prototype: Dictionary={}
var workspace:="build"
var selected_wire:=""
var wire_start: Dictionary={}
var wire_points: Array=[]
var wire_hover:=Vector2.ZERO
var wire_color:="49cdb8"
var wire_thickness:=.002
var wire_nodes: Dictionary={}
var wire_drag: Dictionary={}
var simulation_parts: Array=[]
var simulation_measurements: Dictionary={}
var simulation_inputs: Dictionary={}
var simulation_wire_points: Dictionary={}
var simulation_wire_health: Dictionary={}
var simulation_input_id:=""
var simulation_release: Dictionary={}
var physical_grab: Dictionary={}
var hovered_terminal: Dictionary={}
var hovered_handle: Dictionary={}
var live_input: Node3D
var live_input_point:=Vector3.ZERO
var circuit_audio: Node3D
var audio_playing:=false
var audio_last_times: Dictionary={}
var blueprint: Dictionary={}
var selection: Array=[]
var drag_offset:=Vector3.ZERO
var thumbnail_mode:=false
var inspection_only:=false
var auto_fit:=true
var tool:="select"
var material_id:="softwood"
var snap_enabled:=true
var surface_center_snap:=false
var marquee_active:=false
var marquee_origin:=Vector2.ZERO
var marquee_end:=Vector2.ZERO
var marquee_base: Array=[]
var obstruct_enabled:=true
var placement_multiplier:=1.0
var ghost_art: Node3D
var ghost_signature: Array=[]
var subpart_focus:=""
var preview_pointer:=Vector2.ZERO
var preview_position_known:=false
var _placement_cache: Array=[]
var transform_warning:=""
var placement_warning:=""
var proposal_overlap:=""
var overlap_warnings: Dictionary={}
var drag_camera_basis:=Basis.IDENTITY
var drag_trackball_center:=Vector2.ZERO
var drag_trackball_radius:=80.0
var snap_step:=.01
var angle_step:=0.0
var local_axes:=true
var locked:=false
var viewport: SubViewport
var camera: Camera3D
var scene: Node3D
var liquid_view=preload("res://scripts/campus/facilities/circuit_studio/precision_liquid_view.gd").new()
var overlay: Control
var grid_node: MeshInstance3D
var nodes: Dictionary={}
var focus:=Vector3(0,.15,0)
var distance:=1.4
var yaw:=.7
var pitch:=.55
var orthographic:=false
var grid_signature:=[]
var orbiting:=false
var panning:=false
var pressed:=false
var dragging:=false
var press_at:=Vector2.ZERO
var drag_requested_delta:=Vector3.ZERO
var drag_unsnapped: Dictionary={}
var move_reference: Dictionary={}
var move_pointer:=Vector2.ZERO
var move_mode:=-1
var move_surface_offset:=Vector3.ZERO
var scale_reference: Dictionary={}
var scale_pointer:=Vector2.ZERO
var scale_shift:=false
var handle: Dictionary={}
var start: Dictionary={}
var proposed: Dictionary={}
var display_proposed: Dictionary={}
var proposal_error:=""
var ghost: Dictionary={}
var duplicate_template: Dictionary={}
var duplicate_candidate: Dictionary={}
var duplicate_pivot:=Vector3.ZERO
var duplicate_preview_ids: Array=[]
var disconnected: Array=[]
var proposal_dirty:=false
# Ctrl-click edits leaf components; ordinary clicks retain assembly selection.
var individual_selection := false

func _ready() -> void:
	clip_contents=true
	mouse_filter=MOUSE_FILTER_IGNORE if thumbnail_mode else MOUSE_FILTER_STOP
	focus_mode=FOCUS_NONE if thumbnail_mode else FOCUS_ALL
	var holder:=SubViewportContainer.new()
	holder.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	holder.mouse_filter=MOUSE_FILTER_IGNORE
	holder.stretch=true
	add_child(holder)
	viewport=SubViewport.new()
	viewport.own_world_3d=true
	viewport.render_target_update_mode=SubViewport.UPDATE_ONCE if thumbnail_mode else SubViewport.UPDATE_WHEN_VISIBLE
	if thumbnail_mode:holder.resized.connect(func():viewport.render_target_update_mode=SubViewport.UPDATE_ONCE)
	holder.add_child(viewport)
	scene=Node3D.new()
	viewport.add_child(scene)
	var environment:=WorldEnvironment.new()
	environment.environment=Environment.new()
	environment.environment.background_mode=Environment.BG_COLOR
	environment.environment.background_color=Color("172b38")
	environment.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color=Color("c5deed")
	environment.environment.ambient_light_energy=.7
	if not thumbnail_mode:
		environment.environment.glow_enabled=true
	scene.add_child(environment)
	var light:=DirectionalLight3D.new()
	light.rotation_degrees=Vector3(-55,-35,0)
	light.light_energy=1.15
	scene.add_child(light)
	camera=Camera3D.new()
	camera.near=.00005
	camera.far=400.0
	scene.add_child(camera)
	camera.make_current()
	grid_node=MeshInstance3D.new()
	scene.add_child(grid_node)
	grid_node.visible=not thumbnail_mode
	overlay=Control.new()
	overlay.mouse_filter=MOUSE_FILTER_IGNORE
	overlay.clip_contents=true
	overlay.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(overlay)
	overlay.draw.connect(_draw_overlay)
	resized.connect(func():overlay.queue_redraw())
	mouse_exited.connect(func():
		if not pressed:
			preview_position_known=false
			_clear_ghost()
			overlay.queue_redraw())
	disconnected=P.unanchored(blueprint) if not blueprint.get("parts",[]).is_empty() else []
	overlap_warnings=P.overlap_warnings(blueprint.get("parts",[]))
	_sync_nodes(blueprint.get("parts",[]))
	if auto_fit:fit_view()
	else:_camera_update()
	if thumbnail_mode:viewport.set_deferred("render_target_update_mode",SubViewport.UPDATE_ONCE)

func set_blueprint(value: Dictionary) -> void:
	_placement_cache.clear()
	blueprint=value.duplicate(true)
	overlap_warnings=P.overlap_warnings(blueprint.get("parts",[]))
	disconnected=P.unanchored(blueprint) if not blueprint.get("parts",[]).is_empty() else []
	selection=selection.filter(func(id):return _part(id)!=null)
	if is_instance_valid(scene):
		_sync_nodes(blueprint.get("parts",[]))
		overlay.queue_redraw()

func set_selection(ids: Array) -> void:
	if selection!=ids:focus_subpart("")
	selection=ids.duplicate()
	if is_instance_valid(overlay):overlay.queue_redraw()

## Refresh on tool-state changes, not just the next viewport mouse motion.
func set_tool(value: String) -> void:
	if not duplicate_template.is_empty():cancel_action()
	tool=value
	rope_origin="";rope_guides.clear()
	fluid_start.clear()
	hovered_handle.clear()
	if is_instance_valid(overlay):overlay.queue_redraw()
	if value=="place":refresh_placement_preview()

func focus_subpart(role: String) -> void:
	subpart_focus=role
	for id in nodes:
		MechanicalArt.isolate_subpart(nodes[id],role if id in selection and workspace!="simulate" else "")

func _part(id: String,source: Dictionary={}) -> Variant:
	var data:=blueprint if source.is_empty() else source
	for part in data.get("parts",[]):
		if part.id==id:return part
	return null

func _sync_nodes(parts: Array) -> void:
	var crank_rest: Dictionary={}
	if workspace!="simulate":
		var lookup: Dictionary={}
		for part in parts:lookup[part.id]=part
		for joint in blueprint.get("joints",[]):
			if joint.kind=="crank" and lookup.has(joint.a):
				var p: Dictionary=lookup[joint.a].parameters
				crank_rest[joint.b]=Mechanics.crank_kinematics(deg_to_rad(float(p.get("crank_phase",0.0))),float(p.crank_throw),float(p.rod_length)).x
	var retained: Dictionary={}
	var rigid: Dictionary={}
	var geometry_parts: Array=blueprint.parts if workspace=="simulate" else parts
	for group in blueprint.get("groups",[]):
		if group.kind!="rigid":continue
		var members:=P.leaves(blueprint,[group.id])
		var bodies: Array=geometry_parts.filter(func(part):return part.id in members)
		if workspace=="simulate" and members.any(func(id):return simulation_measurements.get(id,{}).has("deformation") or simulation_measurements.get(id,{}).get("structural_failed",false)):continue
		for member in members:rigid[member]=bodies
	for part in parts:
		var id: String=part.id
		retained[id]=true
		var node: Node3D=nodes.get(id)
		var structural: bool=part.get("type")=="structural_block"
		var signature: Array=[part.get("type"),part.get("dimensions"),part.get("material"),part.get("parameters",{}),part.get("submaterials",null)]
		if is_instance_valid(node) and not structural and node.get_meta("art_signature",[])!=signature:
			scene.remove_child(node)
			node.queue_free()
			node=null
		if not is_instance_valid(node):
			if structural:
				var solid:=MeshInstance3D.new()
				solid.mesh=BoxMesh.new()
				solid.material_override=StandardMaterial3D.new()
				node=solid
			elif part.get("type")=="electrical":node=ElectricalArt.create(part,_definitions())
			else:
				node=MechanicalArt.build(part)
				_add_actuator_terminals(node,part)
			node.set_meta("art_signature",signature.duplicate(true))
			scene.add_child(node)
			nodes[id]=node
			if node.has_signal("input_requested"):
				node.connect("input_requested",func(command):input_requested.emit(id,command))
		if structural:
			var solid:=node as MeshInstance3D
			var dimensions:=P.dimensions(part)
			var deformation: Dictionary=simulation_measurements.get(id,{}).get("deformation",{}) if workspace=="simulate" else {}
			if not deformation.is_empty():
				if node.get_meta("deform_signature",{})!=deformation:
					solid.mesh=Deform.mesh(dimensions,deformation)
					node.set_meta("deform_signature",deformation.duplicate(true));node.remove_meta("joined_signature")
			elif rigid.has(id):
				var bodies: Array=rigid[id]
				var shape: Dictionary=part
				for body in bodies:
					if body.id==id:shape=body;break
				var joined_signature: Array=bodies.map(func(body):return [body.id,body.position,body.rotation,body.dimensions])
				if node.get_meta("joined_signature",[])!=joined_signature:
					solid.mesh=JoinedArt.mesh(shape,bodies)
					node.set_meta("joined_signature",joined_signature.duplicate(true))
			else:
				if not solid.mesh is BoxMesh:solid.mesh=BoxMesh.new();node.remove_meta("joined_signature")
				node.remove_meta("deform_signature")
				var mesh:=solid.mesh as BoxMesh
				if mesh.size!=dimensions:mesh.size=dimensions
			solid.material_override=M.surface(str(part.material))
		if part.has("submaterials"):MechanicalArt.isolate_subpart(node,subpart_focus if id in selection and workspace!="simulate" else "")
		var pose:=P.pose(part)
		if node.transform!=pose:node.transform=pose
		if part.type=="physical_input":node.visible=workspace!="simulate"
		if workspace!="simulate" and part.get("type")=="electrical":ElectricalArt.update_state(node,{},part.get("parameters",{}))
		# Whole shafts, gears and coils already arrive with their moving pose.
		# Only mechanisms with a stationary housing rotate a child spindle.
		var rotor:=node.get_node_or_null("Rotor") as Node3D
		if rotor!=null and str(part.get("type","")) in ["dc_motor","generator","servo","hinge","bearing","commutator","fluid_turbine"]:
			rotor.rotation.y=float(simulation_measurements.get(id,{}).get("angle",0.0))-deg_to_rad(float(part.get("parameters",{}).get("initial_angle",0.0))) if workspace=="simulate" else 0.0
		var plunger:=node.get_node_or_null("Plunger") as Node3D
		if plunger!=null:
			if not plunger.has_meta("initial_position"):plunger.set_meta("initial_position",plunger.position)
			plunger.position=plunger.get_meta("initial_position")+Vector3.UP*(float(simulation_measurements.get(id,{}).get("displacement",0.0)) if workspace=="simulate" else float(crank_rest.get(id,0.0)))
		if workspace=="simulate":
			if part.get("type")=="electrical":ElectricalArt.update_state(node,simulation_measurements.get(id,{}),simulation_inputs.get(id,{}).get("state",{}))
	for id in nodes.keys():
		if not retained.has(id):
			var node: Node3D=nodes[id]
			scene.remove_child(node)
			node.queue_free()
			nodes.erase(id)
	_sync_wires(parts)
	FlexibleArt.sync(scene,flexible_nodes,parts,blueprint.get("joints",[]),simulation_measurements if workspace=="simulate" else {})

func fit_view(only_selection:=false) -> void:
	var first:=true
	var bounds:=AABB(Vector3(-.15,0,-.15),Vector3(.3,.3,.3))
	for part in _display_parts():
		if only_selection and part.id not in selection:continue
		var box:=P.world_bounds(part)
		bounds=box if first else bounds.merge(box)
		first=false
	if not only_selection:
		for wire in blueprint.get("wires",[]):
			for point in simulation_wire_points.get(wire.id,wire.get("points",[])) if workspace=="simulate" else wire.get("points",[]):bounds=bounds.expand(P.vector(point))
	focus=bounds.get_center()
	var direction:=Vector3(cos(pitch)*sin(yaw),sin(pitch),cos(pitch)*cos(yaw))
	var camera_basis:=Basis.looking_at(-direction,Vector3.UP)
	var projected:=Vector3(camera_basis.x.abs().dot(bounds.size),camera_basis.y.abs().dot(bounds.size),camera_basis.z.abs().dot(bounds.size))
	var aspect:=maxf(size.x/maxf(size.y,1.0),.25)
	var half_fov:=tan(deg_to_rad(camera.fov)*.5)
	distance=clampf((maxf(projected.x/(2.0*half_fov*aspect),projected.y/(2.0*half_fov))+projected.z*.5)*1.25,.003,180.0)
	if orthographic:distance=clampf(maxf(projected.x/aspect,projected.y)*1.25,.003,180.0)
	_camera_update()

func _camera_update() -> void:
	if not is_instance_valid(camera):return
	camera.position=focus+Vector3(cos(pitch)*sin(yaw),sin(pitch),cos(pitch)*cos(yaw))*distance
	camera.look_at(focus)
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL if orthographic else Camera3D.PROJECTION_PERSPECTIVE
	if orthographic:camera.size=distance
	_update_grid()
	hovered_handle.clear()
	overlay.queue_redraw()

func _update_grid() -> void:
	if thumbnail_mode:return
	var step:=snap_step if snap_enabled else .1
	step=maxf(step,.0001)
	while step<distance/22.0:step*=5.0
	var origin:=Vector3(snappedf(focus.x,step),0,snappedf(focus.z,step))
	var signature: Array=[step,origin]
	if grid_signature==signature:return
	grid_signature=signature
	var mesh:=ImmediateMesh.new()
	for major in [false,true]:
		var material:=StandardMaterial3D.new()
		material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color=Color("3f5966") if major else Color("2b414d")
		mesh.surface_begin(Mesh.PRIMITIVE_LINES,material)
		for i in range(-25,26):
			if (i%5==0)!=major:continue
			var mark:=float(i)*step
			mesh.surface_add_vertex(origin+Vector3(mark,-.00002,-25.0*step))
			mesh.surface_add_vertex(origin+Vector3(mark,-.00002,25.0*step))
			mesh.surface_add_vertex(origin+Vector3(-25.0*step,-.00002,mark))
			mesh.surface_add_vertex(origin+Vector3(25.0*step,-.00002,mark))
		mesh.surface_end()
	grid_node.mesh=mesh

func update_grid() -> void:
	if is_instance_valid(camera):_update_grid()

func _pivot(source: Dictionary={}) -> Vector3:
	var result:=Vector3.ZERO
	var count:=0
	for id in selection:
		var part: Variant=_part(id,source)
		if part==null:continue
		result+=P.center(part)
		count+=1
	return result/float(maxi(1,count))

func _axes(source: Dictionary={}) -> Basis:
	if local_axes and selection.size()==1:
		var part: Variant=_part(selection[0],source)
		if part!=null:return P.orientation(part)
	return Basis.IDENTITY

func _ring_radius() -> float:
	var radius:=maxf(distance*.11,.0004)
	for id in selection:
		var part: Variant=_part(id)
		if part!=null:radius=maxf(radius,P.center(part).distance_to(_pivot())+P.dimensions(part).length()*.65)
	return radius

func _ring_points(axis: int) -> PackedVector2Array:
	var result:=PackedVector2Array()
	var basis:=_axes()
	var pivot:=_pivot()
	var radius:=_ring_radius()
	for i in range(65):
		var angle:=TAU*float(i)/64.0
		var world:=pivot+radius*(cos(angle)*basis[(axis+1)%3]+sin(angle)*basis[(axis+2)%3])
		if camera.is_position_behind(world):return PackedVector2Array()
		result.append(camera.unproject_position(world))
	return result

func _axis_screen(axis: Vector3,pivot: Vector3) -> Vector2:
	var projected:=camera.unproject_position(pivot+axis*maxf(distance*.1,.0001))-camera.unproject_position(pivot)
	return projected

func _screen_direction(axis: int,basis: Basis,pivot: Vector3) -> Vector2:
	var projected:=_axis_screen(basis[axis],pivot)
	if projected.length()<1.0:return Vector2.from_angle(TAU*float(axis)/3.0-.5)
	return projected.normalized()

func _scale_handles() -> Array:
	var result: Array=[]
	if selection.is_empty():return result
	var frame:=TransformTools.group_frame(blueprint.parts,selection)
	if frame.is_empty():return result
	var pivot: Vector3=frame.center
	var basis: Basis=frame.basis
	var bounds: AABB=frame.bounds
	var center_screen:=camera.unproject_position(pivot)
	for axis in 3:
		var direction:=_screen_direction(axis,basis,pivot)
		for sign_value in [-1,1]:
			var world:=pivot+basis[axis]*bounds.size[axis]*.5*float(sign_value)
			if camera.is_position_behind(world):continue
			var offset:=camera.unproject_position(world)-center_screen
			var radius:=maxf(absf(offset.dot(direction)),65.0 if tool=="select" else 23.0)
			var at:=center_screen+direction*radius*float(sign_value)
			# Stable face identity: separate crowded projections without
			# moving the physical drag origin or crossing the opposite face.
			for _attempt in 8:
				if not result.any(func(item):return at.distance_to(item.at)<17.0):break
				radius+=17.0
				at=center_screen+direction*radius*float(sign_value)
			result.append({"kind":"scale","axis":axis,"positive":sign_value>0,"at":at,"world":world})
	return result

func _world_for_pixels(pivot: Vector3,pixels: float) -> float:
	var sample:=maxf(distance*.1,.0001)
	var projected:=camera.unproject_position(pivot+camera.global_basis.y*sample).distance_to(camera.unproject_position(pivot))
	return sample*pixels/maxf(1.0,projected)

## Actual projected quadrilateral on a fixed object-space plane. No screen
## direction averages, sign flipping, or arbitrary position fallback.
func _plane_handle(kind: String,axis: int,pivot: Vector3,basis: Basis,low: Vector2,high: Vector2) -> Dictionary:
	var normal:=basis[axis]
	var sight: Vector3=camera.global_basis.z if orthographic else (camera.global_position-pivot).normalized()
	if absf(normal.dot(sight))<.16:return {}
	var u:=basis[(axis+1)%3]
	var w:=basis[(axis+2)%3]
	var points:=PackedVector2Array()
	for corner: Vector2 in [Vector2(low.x,low.y),Vector2(high.x,low.y),Vector2(high.x,high.y),Vector2(low.x,high.y)]:
		var world: Vector3=pivot+u*corner.x+w*corner.y
		if camera.is_position_behind(world):return {}
		points.append(camera.unproject_position(world))
	var area:=absf((points[1]-points[0]).cross(points[3]-points[0]))
	if area<24.0:return {}
	var center:=(points[0]+points[1]+points[2]+points[3])*.25
	return {"kind":kind,"axis":axis,"at":center,"polygon":points}

func _move_handles() -> Array:
	var result: Array=[]
	var pivot:=_pivot()
	var at:=camera.unproject_position(pivot)
	var basis:=_axes()
	for axis in 3:
		var direction:=_screen_direction(axis,basis,pivot)
		result.append({"kind":"axis_move","axis":axis,"at":at+direction*54.0,"origin":at})
	if tool=="move":
		var unit:=_world_for_pixels(pivot,1.0)
		for axis in 3:
			var plane:=_plane_handle("plane_move",axis,pivot,basis,Vector2.ONE*unit*15.0,Vector2.ONE*unit*32.0)
			if not plane.is_empty():result.append(plane)
	return result

func _extra_scale_handles() -> Array:
	var result: Array=[]
	if tool!="scale" or selection.is_empty():return result
	var frame:=TransformTools.group_frame(blueprint.parts,selection)
	if frame.is_empty():return result
	var pivot: Vector3=frame.center
	var basis: Basis=frame.basis
	var bounds: AABB=frame.bounds
	var dims:=bounds.size
	var unit:=_world_for_pixels(pivot,1.0)
	for axis in 3:
		var low:=Vector2(maxf(dims[(axis+1)%3]*.28,unit*30.0),maxf(dims[(axis+2)%3]*.28,unit*30.0))
		var plane:=_plane_handle("plane_scale",axis,pivot,basis,low,low+Vector2.ONE*unit*14.0)
		if not plane.is_empty():result.append(plane)
	return result

func _arrow_polygon(item: Dictionary) -> PackedVector2Array:
	var direction: Vector2=(item.at-item.origin).normalized()
	return PackedVector2Array([item.at+direction*5.0,item.at-direction*7.0+direction.orthogonal()*5.0,item.at-direction*7.0-direction.orthogonal()*5.0])

func _handle_hover(item: Dictionary) -> bool:
	return not hovered_handle.is_empty() and item.kind==hovered_handle.get("kind") and item.axis==hovered_handle.get("axis") and item.get("positive",false)==hovered_handle.get("positive",false)

func _draw_plane(item: Dictionary,color: Color) -> void:
	var points: PackedVector2Array=item.polygon
	var active:=_handle_hover(item)
	var fill:=Color(color,0.48 if active else 0.20)
	overlay.draw_colored_polygon(points,fill)
	var border:=points.duplicate()
	border.append(points[0])
	overlay.draw_polyline(border,Color.WHITE if active else color,2.0 if active else 1.5,true)

func _draw_box(part: Dictionary,color: Color) -> void:
	var points: Array[Vector2]=[]
	var t:=P.pose(part)
	var half:=P.dimensions(part)*.5
	for i in 8:
		var world:=t*Vector3(half.x if (i&1)!=0 else -half.x,half.y if (i&2)!=0 else -half.y,half.z if (i&4)!=0 else -half.z)
		if camera.is_position_behind(world):return
		points.append(camera.unproject_position(world))
	for i in 8:
		for bit in [1,2,4]:
			if (i&bit)==0:overlay.draw_line(points[i],points[i|bit],color,2.0,true)

func _draw_overlay() -> void:
	if thumbnail_mode or inspection_only or not is_instance_valid(camera):return
	_draw_wire_overlay()
	_draw_fluid_overlay()
	_draw_rope_overlay()
	if marquee_active:
		var box:=Rect2(marquee_origin,marquee_end-marquee_origin).abs()
		overlay.draw_rect(box,Color(.30,.85,.78,.16))
		overlay.draw_rect(box,Color("61e0d1"),false,1.5)
	if workspace=="simulate":
		var font:=ThemeDB.fallback_font
		for part in _display_parts():
			if part.type!="physical_input" or camera.is_position_behind(P.center(part)):continue
			var point:=camera.unproject_position(P.center(part))
			var active: bool=physical_grab.get("id","")==part.id
			var hot:=point.distance_to(get_local_mouse_position())<=20.0
			if active or hot:_draw_box(part,Color("61e0d1"))
			overlay.draw_circle(point,11.0,Color(.08,.24,.29,.85))
			overlay.draw_arc(point,11.0,0.0,TAU,24,Color("61e0d1"),2.0,true)
			overlay.draw_string(font,point+Vector2(-6,5),"✋",HORIZONTAL_ALIGNMENT_LEFT,-1,13,Color.WHITE)
			if hot or active:overlay.draw_string(font,point+Vector2(15,-8),"Drag to apply force",HORIZONTAL_ALIGNMENT_LEFT,-1,13,Color.WHITE)
		for id in selection:
			var simulated:=_display_part(id)
			if not simulated.is_empty() and simulated.type!="physical_input":_draw_box(simulated,Color("61e0d1"))
		return
	if not dragging:
		for id in disconnected:
			if id not in selection and not overlap_warnings.has(id):
				var floating: Variant=_part(id)
				if floating!=null:_draw_box(floating,Color("d9a65d"))
		for id in overlap_warnings:
			if id not in selection:
				var overlapping: Variant=_part(id)
				if overlapping!=null:_draw_box(overlapping,Color("ef6b63"))
	var source:=display_proposed if dragging and not display_proposed.is_empty() else blueprint
	for id in selection:
		var part: Variant=_part(id,source)
		if part!=null:_draw_box(part,Color("fa6b65") if (dragging and (not proposal_error.is_empty() or not proposal_overlap.is_empty())) or (not dragging and overlap_warnings.has(id)) else Color("61e0d1"))
	if not duplicate_template.is_empty():
		for piece in duplicate_candidate.get("parts",[]):
			if piece.id in duplicate_preview_ids:_draw_box(piece,Color("63e4d2") if proposal_error.is_empty() else Color("ef6b63"))
		return
	if not ghost.is_empty():_draw_box(ghost,Color("ef6b63") if not proposal_error.is_empty() or not placement_warning.is_empty() else Color("63e4d2"))
	if tool not in ["select","move","scale","rotate"] or selection.is_empty() or dragging:return
	var colors: Array[Color]=[Color("f16d72"),Color("78d884"),Color("77aaff")]
	if tool in ["select","rotate"]:
		for axis in 3:
			var points:=_ring_points(axis)
			var active:=_handle_hover({"kind":"rotate","axis":axis})
			if points.size()>1:overlay.draw_polyline(points,Color.WHITE if active else colors[axis],3.0 if active else 2.0,true)
	if tool in ["select","move"]:
		var movement:=_move_handles()
		for item in movement:
			if item.kind=="plane_move":_draw_plane(item,colors[int(item.axis)])
		for item in movement:
			if item.kind!="axis_move":continue
			var color: Color=Color.WHITE if _handle_hover(item) else colors[int(item.axis)]
			overlay.draw_line(item.origin,item.at,color,3.0 if _handle_hover(item) else 2.0,true)
			overlay.draw_colored_polygon(_arrow_polygon(item),color)
	if tool in ["select","scale"]:
		for item in _extra_scale_handles():_draw_plane(item,colors[int(item.axis)])
		for item in _scale_handles():
			overlay.draw_rect(Rect2(item.at-Vector2(6,6),Vector2(12,12)),Color("192b38"))
			overlay.draw_rect(Rect2(item.at-Vector2(4,4),Vector2(8,8)),Color.WHITE if _handle_hover(item) else colors[int(item.axis)])
	var axis_origin:=Vector2(35,size.y-35)
	for i in 3:
		var projected:=Vector2(camera.basis.x.dot(P.AXES[i]),-camera.basis.y.dot(P.AXES[i]))
		overlay.draw_line(axis_origin,axis_origin+projected*24.0,colors[i],2.0,true)

func _handle_at(at: Vector2) -> Dictionary:
	if selection.is_empty() or tool not in ["select","move","scale","rotate"] or not Rect2(Vector2.ZERO,size).has_point(at):return {}
	var closest:=9.0
	var result: Dictionary={}
	# Face handles use the actual drawn square; visible axis arrows always
	# outrank plane handles, including the full shaft of the arrow.
	if tool in ["select","scale"]:
		for item in _scale_handles():
			var gap: float=at.distance_to(item.at)
			if Rect2(item.at-Vector2(7,7),Vector2(14,14)).has_point(at) and gap<closest:result=item;closest=gap
	if not result.is_empty():return result
	var movement: Array=_move_handles() if tool in ["select","move"] else []
	closest=4.5
	for item in movement:
		if item.kind!="axis_move":continue
		var direction: Vector2=(item.at-item.origin).normalized()
		var origin: Vector2=item.origin+direction*7.0
		var point:=Geometry2D.get_closest_point_to_segment(at,origin,item.at)
		var gap:=at.distance_to(point)
		if Geometry2D.is_point_in_polygon(at,_arrow_polygon(item)):gap=0.0
		if gap<closest:result=item;closest=gap
	if not result.is_empty():return result
	var planes: Array=[]
	if tool=="move":planes=movement.filter(func(item):return item.kind=="plane_move")
	elif tool=="scale":planes=_extra_scale_handles()
	closest=INF
	for item in planes:
		if Geometry2D.is_point_in_polygon(at,item.polygon):
			var gap: float=at.distance_to(item.at)
			if gap<closest:result=item;closest=gap
	if not result.is_empty() or tool not in ["select","rotate"]:return result
	closest=6.0
	for axis in 3:
		var points:=_ring_points(axis)
		for i in range(1,points.size()):
			var segment:=Geometry2D.get_closest_point_to_segment(at,points[i-1],points[i])
			var gap:=at.distance_to(segment)
			if gap<closest:
				closest=gap
				result={"kind":"rotate","axis":axis}
	return result

func _ray(at: Vector2) -> Array:
	return [camera.project_ray_origin(at),camera.project_ray_normal(at)]

func _placement(at: Vector2,prototype: Dictionary,excluded: Array=[],align:=true) -> Dictionary:
	var ray:=_ray(at)
	return P.placement(ray[0],ray[1],prototype,blueprint.parts,snap_step if snap_enabled else 0.0,excluded,align,obstruct_enabled,Input.is_key_pressed(KEY_CTRL))

## Keep a real material override on ghost meshes that already use one.
## Clearing it after adding surface overrides leaves a material-less shared
## mesh in the renderer's deferred instance updates, especially on teardown.
## Never mutate the cached solid material or its shared geometry.
func _ghost_material(original: Material) -> Material:
	if original!=null and not original is BaseMaterial3D:return original
	var preview:=original.duplicate() as BaseMaterial3D if original is BaseMaterial3D else StandardMaterial3D.new()
	preview.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	var color:=preview.albedo_color;color.a=minf(color.a,.48);preview.albedo_color=color
	return preview

func _preview_materials(node: Node) -> void:
	if node is MeshInstance3D:
		var mesh_node:=node as MeshInstance3D
		mesh_node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mesh_node.mesh!=null:
			if mesh_node.material_override!=null:
				mesh_node.material_override=_ghost_material(mesh_node.material_override)
			else:
				for surface in mesh_node.mesh.get_surface_count():
					mesh_node.set_surface_override_material(surface,_ghost_material(mesh_node.get_active_material(surface)))
	for child in node.get_children():_preview_materials(child)

func _clear_ghost() -> void:
	_placement_free_active=false
	_placement_cache.clear()
	ghost.clear()
	placement_warning=""
	if is_instance_valid(ghost_art):ghost_art.hide()

func _update_ghost_art() -> void:
	if ghost.is_empty():_clear_ghost();return
	var signature: Array=[ghost.type,ghost.material,ghost.dimensions,ghost.get("parameters",{}),ghost.get("submaterials",null)]
	if not is_instance_valid(ghost_art) or ghost_signature!=signature:
		if is_instance_valid(ghost_art):scene.remove_child(ghost_art);ghost_art.queue_free()
		if ghost.type=="structural_block":
			var solid:=MeshInstance3D.new()
			var mesh:=BoxMesh.new();mesh.size=P.dimensions(ghost);solid.mesh=mesh
			solid.material_override=M.surface(str(ghost.material));ghost_art=solid
		elif ghost.type=="electrical":ghost_art=ElectricalArt.create(ghost,_definitions())
		else:
			ghost_art=MechanicalArt.build(ghost)
			_add_actuator_terminals(ghost_art,ghost)
		ghost_signature=signature.duplicate(true)
		_preview_materials(ghost_art)
		scene.add_child(ghost_art)
	ghost_art.transform=P.pose(ghost)
	ghost_art.show()

func _add_actuator_terminals(node: Node3D,part: Dictionary) -> void:
	var dimensions:=P.dimensions(part)
	var radius:=minf(dimensions.x,minf(dimensions.y,dimensions.z))*.025
	for terminal in Electrical.visible_terminals(part,blueprint,_definitions()):
		var at: Vector3=terminal.position
		var pad:=ElectricalArt.sphere(node,radius*1.45,Color("d5bb85"),at)
		pad.name="Terminal_"+str(terminal.id)
		pad.set_meta("pin",terminal.id)

func refresh_placement_preview() -> void:
	if tool=="place" and preview_position_known:_placement_preview(preview_pointer)

func _pointed_carriage(part: Dictionary,at: Vector2,parts: Array,excluded: Array=[]) -> Dictionary:
	if part.get("type","")!="linear_carriage":return {}
	var ray:=_ray(at)
	var hit:=P.ray_hit(ray[0],ray[1],parts,excluded)
	if hit.is_empty():return {}
	for rail in parts:
		if rail.id!=hit.id or rail.type!="linear_rail":continue
		var requested:=part.duplicate(true)
		requested.position=P.encode(hit.point)
		var fitted:=Mechanics.snap_to(requested,rail)
		if not Mechanics.guide_pair(rail,fitted).is_empty():return fitted
	return {}

var placement_free_active:=false
var placement_free_anchor:=Vector3.ZERO
var placement_free_rotation: Array=[]

func _placement_preview(at: Vector2) -> void:
	preview_pointer=at
	preview_position_known=true
	var cache_key: Array=[at,camera.global_transform,camera.projection,camera.size,viewport.size,prototype,material_id,placement_multiplier,snap_enabled,snap_step,obstruct_enabled,Input.is_key_pressed(KEY_CTRL),Input.is_key_pressed(KEY_SHIFT)]
	if cache_key==_placement_cache and not ghost.is_empty():return
	_placement_cache=cache_key.duplicate(true)
	var draft:=prototype.duplicate(true) if not prototype.is_empty() else P.block(material_id,Vector3.ZERO,Vector3(.3,.3,.3))
	draft=P.scaled_part(draft,placement_multiplier)
	draft.id="part:000000000000000000000000"
	var mechanical_preview: bool=draft.type in Mechanics.GEARS and snap_enabled and not Input.is_key_pressed(KEY_CTRL)
	var surface_marker: bool=draft.type in ["attachment_hook","physical_input"]
	var free_mode: bool=Input.is_key_pressed(KEY_SHIFT) and not Input.is_key_pressed(KEY_CTRL) and not surface_marker
	if free_mode and not placement_free_active and not ghost.is_empty():
		placement_free_anchor=P.center(ghost);placement_free_rotation=ghost.rotation.duplicate()
	elif free_mode and not placement_free_active:
		placement_free_anchor=P.center(draft);placement_free_rotation=draft.rotation.duplicate()
	placement_free_active=free_mode
	if surface_marker:
		var ray:=_ray(at)
		var surfaces: Array=blueprint.parts.filter(func(part):return part.type not in ["attachment_hook","physical_input"])
		ghost=P.placement(ray[0],ray[1],draft,surfaces,0.0,[],true,false,Input.is_key_pressed(KEY_CTRL))
	elif mechanical_preview:
		var ray:=_ray(at)
		ghost=P.placement(ray[0],ray[1],draft,blueprint.parts,snap_step,[],true,false,false)
	else:ghost=_placement(at,draft)
	var snapped_mechanism:=false
	if free_mode:
		var free_ray:=_ray(at)
		var normal:=camera.global_basis.z
		var free_point: Variant=Plane(normal,normal.dot(placement_free_anchor)).intersects_ray(free_ray[0],free_ray[1])
		if free_point!=null:
			ghost=draft.duplicate(true);ghost.position=P.encode(free_point);ghost.rotation=placement_free_rotation.duplicate()
	elif snap_enabled and not Input.is_key_pressed(KEY_CTRL) and draft.type=="linear_carriage":
		var pointed:=_pointed_carriage(draft,at,blueprint.parts)
		if not pointed.is_empty():
			var trial: Array=blueprint.parts.duplicate();trial.append(pointed)
			if P.geometry_error(trial,[pointed.id],_definitions(),not obstruct_enabled).is_empty():ghost=pointed;snapped_mechanism=true
	if not snapped_mechanism and not free_mode and not ghost.is_empty() and snap_enabled and not Input.is_key_pressed(KEY_CTRL) and not surface_marker and Mechanics.CATALOG.has(str(ghost.get("type"))):
		var best:=INF
		var snapped: Dictionary={}
		var attraction:=maxf(.003,minf(.08,P.dimensions(ghost).length()*.4))
		var pointer_ray:=_ray(at)
		for target in blueprint.parts:
			if not Mechanics.CATALOG.has(str(target.get("type"))) or target.type in ["physical_input","attachment_hook"] or ghost.type in ["physical_input","attachment_hook"]:continue
			var pointed_gear: bool=target.type in Mechanics.GEARS and ghost.type in Mechanics.GEARS
			if P.world_bounds(target).grow(attraction).intersects(P.world_bounds(ghost)) or pointed_gear:
				var requested:=ghost
				var limit:=attraction
				# When the cursor is on a gear rim, aim within its pitch plane
				# instead of using the unrelated surface-aligned ghost height.
				if pointed_gear and target.type in ["spur_gear","helical_gear","internal_gear"] and ghost.type in ["spur_gear","helical_gear","internal_gear"]:
					var axis:=Mechanics.axis(target)
					var plane:=Plane(axis,axis.dot(P.center(target)))
					var point: Variant=plane.intersects_ray(pointer_ray[0],pointer_ray[1])
					if point!=null:
						var radial: Vector3=point-P.center(target)
						var pitch:=Mechanics.pitch_radius(target)
						var module:=float(target.parameters.module)
						if absf(radial.length()-pitch)<=maxf(Mechanics.pitch_radius(ghost),module*3.0) and radial.length()>=maxf(module,pitch*.55):
							requested=ghost.duplicate(true)
							requested.rotation=target.rotation.duplicate()
							requested.position=P.encode(point)
							limit=maxf(attraction,Mechanics.pitch_radius(ghost)+module*2.0)
				var candidate:=Mechanics.snap_to(requested,target)
				if candidate.is_empty() or (Mechanics.engagement(candidate,target).is_empty() if ghost.type in Mechanics.GEARS and target.type in Mechanics.GEARS else not Mechanics.allowed_overlap(candidate,target)):continue
				var gap:=P.center(candidate).distance_to(P.center(requested))
				if gap>limit or gap>=best:continue
				if obstruct_enabled:
					var preview_parts: Array=blueprint.parts.duplicate()
					preview_parts.append(candidate)
					if not P.geometry_error(preview_parts,[candidate.id],_definitions()).is_empty():continue
				snapped=candidate;best=gap
		if not snapped.is_empty():ghost=snapped;snapped_mechanism=true
	if mechanical_preview and not free_mode and not snapped_mechanism and obstruct_enabled and not ghost.is_empty():ghost=_placement(at,draft)
	if ghost.is_empty():_clear_ghost();proposal_error="No construction surface";overlay.queue_redraw();return
	var parts: Array=blueprint.parts.duplicate()
	parts.append(ghost)
	proposal_error="" if snapped_mechanism and obstruct_enabled else P.geometry_error(parts,[ghost.id],_definitions(),not obstruct_enabled)
	placement_warning=P.geometry_error(parts,[ghost.id],_definitions()) if not obstruct_enabled else ""
	_update_ghost_art()
	feedback.emit(("Place "+str(ghost.get("name","component"))+(" · Mechanical engagement" if snapped_mechanism else "")+(" · ⚠ "+placement_warning+" (placement allowed)" if not placement_warning.is_empty() else "")) if proposal_error.is_empty() else proposal_error)
	overlay.queue_redraw()

func _replace(source: Dictionary,changed: Dictionary) -> void:
	for i in source.parts.size():
		if source.parts[i].id==changed.id:
			source.parts[i]=changed
			return

func _axis_travel(at: Vector2,pivot: Vector3,direction: Vector3,origin: Vector2=Vector2.INF,fallback: Vector2=Vector2.UP) -> float:
	var origin_pointer:=press_at if origin==Vector2.INF else origin
	var reference:=maxf(distance*.1,.0001)
	var projected:=_axis_screen(direction,pivot)
	var pixels_per_reference:=reference/maxf(_world_for_pixels(pivot,1.0),1e-9)
	if projected.length()<maxf(1.0,pixels_per_reference*.12):return (at-origin_pointer).dot(fallback)*_world_for_pixels(pivot,1.0)
	return (at-origin_pointer).dot(projected.normalized())*reference/maxf(projected.length(),pixels_per_reference*.24)

func _plane_delta(at: Vector2,pivot: Vector3,normal: Vector3,origin: Vector2=Vector2.INF) -> Vector3:
	var origin_pointer:=press_at if origin==Vector2.INF else origin
	var ray0:=_ray(origin_pointer)
	var ray1:=_ray(at)
	var plane:=Plane(normal,normal.dot(pivot))
	var a: Variant=plane.intersects_ray(ray0[0],ray0[1])
	var b: Variant=plane.intersects_ray(ray1[0],ray1[1])
	if a!=null and b!=null:return b-a
	var delta: Vector3=(camera.basis.x*(at.x-origin_pointer.x)-camera.basis.y*(at.y-origin_pointer.y))*distance/maxf(size.y,1.0)
	return delta-normal*delta.dot(normal)

func _support_normal() -> Vector3:
	for id in selection:
		var part: Dictionary=_part(id,start)
		if P.world_bounds(part).position.y<=P.EPS:return Vector3.UP
	for contact in start.get("attachments",[]):
		if contact.a in selection and contact.b not in selection:
			var part: Dictionary=_part(contact.a,start)
			return P.orientation(part)[int(contact.a_face)/2]
		if contact.b in selection and contact.a not in selection:
			var part: Dictionary=_part(contact.b,start)
			return P.orientation(part)[int(contact.b_face)/2]
	return camera.basis.z

func _moved(delta: Vector3,source: Dictionary={}) -> Dictionary:
	var reference:=start if source.is_empty() else source
	var candidate:=reference.duplicate(true)
	for id in selection:
		var part: Dictionary=_part(id,reference).duplicate(true)
		part.position=P.encode(P.center(part)+delta)
		_replace(candidate,part)
	return candidate

func _rotated(pivot: Vector3,normal: Vector3,angle: float,fraction: float) -> Dictionary:
	var candidate:=start.duplicate(true)
	var rotation:=Basis(Quaternion(normal.normalized(),angle*fraction))
	for id in selection:
		var part: Dictionary=_part(id,start).duplicate(true)
		part.position=P.encode(pivot+rotation*(P.center(part)-pivot))
		part.rotation=P.encode((rotation*P.orientation(part)).get_euler()*180.0/PI)
		_replace(candidate,part)
	return candidate

func _scaled(pivot: Vector3,kind: String,axis: int,travel: float,shift: bool,fraction: float,planar: Vector3=Vector3.ZERO) -> Dictionary:
	var candidate:=start.duplicate(true)
	if kind=="scale":
		var part: Dictionary=_part(selection[0],start)
		_replace(candidate,P.face_resize(part,axis,bool(handle.positive),travel*fraction,shift))
	elif kind=="plane_scale":
		var part: Dictionary=_part(selection[0],start)
		var dimensions:=P.dimensions(part)
		for i in 3:
			if i!=axis:dimensions[i]=clampf(dimensions[i]+2.0*planar[i]*fraction,P.MIN_DIMENSION,P.MAX_DIMENSION)
		_replace(candidate,P.normalize_dimensions(part,dimensions))
	else:
		var factor:=maxf(.001,1.0+travel*fraction)
		for id in selection:
			var part: Dictionary=_part(id,start)
			var scaled:=P.scaled_part(part,factor)
			scaled.position=P.encode(pivot+(P.center(part)-pivot)*factor)
			_replace(candidate,scaled)
	return candidate

## Virtual trackball in the camera frame captured at mouse-down. The
## quaternion derives from two sphere points, not an arbitrary screen axis.
func _ball_point(at: Vector2) -> Vector3:
	var q: Vector2=(at-drag_trackball_center)/maxf(drag_trackball_radius,1.0)
	q.y=-q.y
	var r2:=q.length_squared()
	var z:=sqrt(1.0-r2) if r2<=.5 else .5/sqrt(r2)
	return Vector3(q.x,q.y,z).normalized()

func _free_rotation(at: Vector2) -> Quaternion:
	return Quaternion(_ball_point(press_at),_ball_point(at)).normalized()

func _drag_proposal(at: Vector2,shift: bool,ctrl: bool=false) -> void:
	if selection.is_empty():return
	var pivot:=_pivot(start)
	var axis:=int(handle.get("axis",0))
	var kind:=str(handle.get("kind","move"))
	var candidate:=start.duplicate(true)
	transform_warning=""
	proposal_overlap=""
	if kind in ["scale","plane_scale","uniform_scale"]:
		if scale_reference.is_empty():
			scale_reference=start.duplicate(true);scale_pointer=press_at;scale_shift=shift
		elif scale_shift!=shift and kind!="uniform_scale":
			scale_reference=(proposed if not proposed.is_empty() else start).duplicate(true)
			scale_pointer=at;scale_shift=shift
		var frame:=TransformTools.group_frame(scale_reference.parts,selection)
		if frame.is_empty():return
		var scale_basis: Basis=frame.basis
		var scale_bounds: AABB=frame.bounds
		var scale_center: Vector3=frame.center
		var travel:=0.0
		var planar:=Vector3.ZERO
		if kind=="scale":
			var direction:=scale_basis[axis]*(1.0 if handle.positive else -1.0)
			var fallback:=_screen_direction(axis,scale_basis,scale_center)*(1.0 if handle.positive else -1.0)
			travel=_axis_travel(at,scale_center,direction,scale_pointer,fallback)
			if snap_enabled:travel=snappedf(travel,snap_step)
		elif kind=="plane_scale":
			planar=scale_basis.inverse()*_plane_delta(at,scale_center,scale_basis[axis],scale_pointer)
			planar[axis]=0.0
			if snap_enabled:planar=P.snap_point(planar,snap_step)
		else:
			travel=exp(clampf((at.x-press_at.x+press_at.y-at.y)/150.0,-5.0,4.0))-1.0
			if snap_enabled:
				var width:=maxf(_ring_radius(),P.MIN_DIMENSION)
				travel=snappedf(travel*width,snap_step)/width
		var make:=func(fraction):
			var result:=_scaled(pivot,kind,axis,travel,shift,fraction,planar)
			return TransformTools.reflow_mesh(start,result,str(selection[0]),true) if selection.size()==1 else result
		var single: Dictionary=_part(selection[0],scale_reference)
		if kind in ["scale","plane_scale"]:
			var requests: Array=[]
			if kind=="scale":
				requests.append({"axis":axis,"positive":bool(handle.positive),"travel":travel})
				if shift:requests.append({"axis":axis,"positive":not bool(handle.positive),"travel":travel})
			else:
				var dims:=scale_bounds.size
				if shift:
					var u:=(axis+1)%3
					var z:=(axis+2)%3
					var factor:=planar[u]/dims[u] if absf(planar[u]/dims[u])>=absf(planar[z]/dims[z]) else planar[z]/dims[z]
					planar[u]=dims[u]*factor;planar[z]=dims[z]*factor
				var radial_pair: bool=selection.size()==1 and single.type not in ["structural_block","electrical","rack"] and axis==1
				var radial_axis:=0 if absf(planar.x)>=absf(planar.z) else 2
				for i in 3:
					if i==axis or (radial_pair and i!=radial_axis):continue
					requests.append({"axis":i,"positive":true,"travel":planar[i],"symmetric":true})
			var resized: Dictionary
			if selection.size()==1:
				resized=TransformTools.resize_faces(scale_reference,str(single.id),requests,_definitions(),obstruct_enabled)
			else:
				if not frame.stretchable and kind=="plane_scale":
					var primary: int=(axis+1)%3 if absf(planar[(axis+1)%3]/scale_bounds.size[(axis+1)%3])>=absf(planar[(axis+2)%3]/scale_bounds.size[(axis+2)%3]) else (axis+2)%3
					requests=requests.filter(func(request):return int(request.axis)==primary)
				resized=TransformTools.resize_group_faces(scale_reference,selection,requests,_definitions(),obstruct_enabled)
			candidate=resized.design;transform_warning=resized.warning
		else:
			candidate=make.call(1.0)
		if obstruct_enabled and kind=="uniform_scale":
			var motion:=planar.length()*2.0 if kind=="plane_scale" else absf(travel)*(2.0 if shift else 1.0)*(1.0 if kind=="scale" else _ring_radius()*3.0)
			if selection.size()==1 and _part(selection[0],start).type in Mechanics.GEARS:
				var issue:=P.transition_error(start.parts,candidate.parts,[],_definitions())
				if not issue.is_empty():candidate=start;transform_warning=issue
			else:
				var swept:=TransformTools.sweep(start,selection,make,motion,_definitions())
				candidate=swept.design;transform_warning=swept.warning
	elif kind in ["rotate","trackball"]:
		var normal:=_axes(start)[axis]
		var angle: float=(at.x-press_at.x)*.012
		if kind=="trackball":
			var rotation:=_free_rotation(at)
			angle=rotation.get_angle()
			if angle>1e-7:normal=drag_camera_basis*rotation.get_axis()
			else:angle=0.0
		else:
			var ray0:=_ray(press_at)
			var ray1:=_ray(at)
			var plane:=Plane(normal,normal.dot(pivot))
			var hit0: Variant=plane.intersects_ray(ray0[0],ray0[1])
			var hit1: Variant=plane.intersects_ray(ray1[0],ray1[1])
			if hit0!=null and hit1!=null:
				var u: Vector3=(hit0-pivot).normalized()
				var v: Vector3=(hit1-pivot).normalized()
				if u.length_squared()>.5 and v.length_squared()>.5:angle=atan2(normal.dot(u.cross(v)),u.dot(v))
		if angle_step>0:angle=snappedf(angle,deg_to_rad(angle_step))
		var make:=func(fraction):return _rotated(pivot,normal,angle,fraction)
		candidate=make.call(1.0)
		if obstruct_enabled:
			var swept:=TransformTools.sweep(start,selection,make,absf(angle)*_ring_radius(),_definitions())
			candidate=swept.design;transform_warning=swept.warning
	else:
		var reference:=start
		var pointer:=press_at
		var changed_mode:=false
		if kind=="move":
			var next_mode:=2 if ctrl else 1 if shift else 0
			if move_reference.is_empty():
				move_reference=start.duplicate(true);move_pointer=press_at;move_mode=next_mode
				move_surface_offset=_surface_grab_offset(move_pointer,move_reference)
			elif move_mode!=next_mode:
				# Rebase at the accepted pose, not mouse-down. Releasing Ctrl
				# or Shift must never return a part to its old free-drag plane.
				var accepted:=proposed if not proposed.is_empty() and proposal_error.is_empty() else start
				move_reference=accepted.duplicate(true);move_pointer=at;move_mode=next_mode
				move_surface_offset=_surface_grab_offset(at,move_reference)
				drag_requested_delta=Vector3.ZERO;drag_unsnapped=move_reference.duplicate(true)
				changed_mode=true
			reference=move_reference;pointer=move_pointer
		var motion_pivot:=_pivot(reference)
		var basis:=_axes(reference)
		var delta:=Vector3.ZERO
		var unquantized:=Vector3.ZERO
		var motion_plane:=Vector3.ZERO
		if kind=="axis_move":
			var travel:=_axis_travel(at,pivot,basis[axis])
			if snap_enabled:travel=snappedf(travel,snap_step)
			delta=basis[axis]*travel
		else:
			var normal:=basis[axis] if kind=="plane_move" else drag_camera_basis.z
			motion_plane=normal
			delta=_plane_delta(at,motion_pivot,normal,pointer)
			unquantized=delta
			if snap_enabled:
				var local:=basis.inverse()*delta
				local=P.snap_point(local,snap_step)
				delta=basis*local
				delta-=normal*delta.dot(normal)
		var early_mesh: Dictionary={}
		if selection.size()==1 and kind!="axis_move" and snap_enabled and not shift and not ctrl and not changed_mode and _part(selection[0],reference).type in Mechanics.GEARS:
			var raw_mesh:=_moved(unquantized,reference)
			var aligned:=_mechanical_move_snap(raw_mesh)
			if aligned!=raw_mesh:early_mesh=aligned
		if not early_mesh.is_empty():
			candidate=early_mesh;drag_unsnapped=candidate.duplicate(true);drag_requested_delta=delta;transform_warning="Mechanical engagement"
		elif obstruct_enabled:
			var working: Dictionary=drag_unsnapped if not drag_unsnapped.is_empty() else reference
			var incremental:=delta-drag_requested_delta
			if selection.size()==1 and kind!="axis_move":
				var original: Dictionary=_part(selection[0],reference)
				if original.get("type","") in Mechanics.GEARS:
					var previous: Dictionary=_part(selection[0],working)
					incremental=P.center(original)+delta-P.center(previous)
			var slide:=TransformTools.translation_slide(working.parts,selection,incremental,motion_plane,_definitions(),kind!="axis_move")
			drag_requested_delta=delta
			candidate=working.duplicate(true)
			candidate.parts=slide.parts
			drag_unsnapped=candidate.duplicate(true)
			if not str(slide.warning).is_empty():transform_warning="Obstructed by "+str(slide.warning)
		else:candidate=_moved(delta,reference)
		if (shift or ctrl) and kind=="move":
			var raw:=_moved(delta,reference)
			var centered:=_center_move_snap(at,raw,ctrl)
			if centered!=raw:candidate=centered
		elif early_mesh.is_empty() and selection.size()==1 and kind!="axis_move" and snap_enabled and not changed_mode:
			# Evaluate attraction from the mouse's requested pose, not from
			# the previous snapped or obstruction-constrained pose.
			var unsnapped_pose:=_moved(unquantized,reference)
			var aligned:=_mechanical_move_snap(unsnapped_pose)
			if aligned!=unsnapped_pose:candidate=aligned;transform_warning="Mechanical engagement"
		if selection.size()==1 and kind in ["move","axis_move","plane_move"]:
			var original: Dictionary=_part(selection[0],reference)
			if original.type=="linear_carriage" and snap_enabled and not ctrl and not shift:
				var raw:=_moved(delta if kind=="axis_move" else unquantized,reference)
				var requested: Dictionary=_part(selection[0],raw)
				var aligned: Dictionary={}
				var engaged:=false
				for rail in reference.parts:
					if rail.type!="linear_rail" or Mechanics.guide_pair(rail,original).is_empty():continue
					engaged=true
					var fit:=Mechanics.snap_to(requested,rail)
					if not Mechanics.guide_pair(rail,fit).is_empty():aligned=fit
					break
				if not engaged:aligned=_pointed_carriage(requested,at,reference.parts,selection)
				if aligned.is_empty():aligned=requested
				# Keep rigidly mounted payloads with the carriage, but never the rail.
				var payload: Array=[original.id]
				var edges: Array=reference.get("attachments",[]).duplicate()
				for joint in reference.get("joints",[]):
					if joint.kind=="fixed":edges.append(joint)
				var cursor:=0
				while cursor<payload.size():
					var member: String=payload[cursor]
					cursor+=1
					for edge in edges:
						var other: String=str(edge.b) if str(edge.a)==member else (str(edge.a) if str(edge.b)==member else "")
						if other.is_empty() or other in payload:continue
						var attached: Dictionary=_part(other,reference)
						if attached.is_empty() or attached.type in ["linear_rail","linear_carriage"]:continue
						payload.append(other)
				var motion: Basis=P.orientation(aligned)*P.orientation(original).inverse()
				for i in raw.parts.size():
					var piece: Dictionary=raw.parts[i]
					if piece.id==original.id:raw.parts[i]=aligned
					elif piece.id in payload:
						var previous: Dictionary=_part(piece.id,reference)
						piece.position=P.encode(P.center(aligned)+motion*(P.center(previous)-P.center(original)))
						piece.rotation=P.encode((motion*P.orientation(previous)).get_euler()*180.0/PI)
				candidate=raw
			elif original.type in ["physical_input","attachment_hook"] and kind=="move":
				var ray:=_ray(at)
				var surfaces: Array=reference.parts.filter(func(piece):return piece.type not in ["physical_input","attachment_hook"])
				var hit:=P.ray_hit(ray[0],ray[1],surfaces)
				if not hit.is_empty():
					var fitted:=P.placement(ray[0],ray[1],original,surfaces,0.0,[],true,false,ctrl)
					if not fitted.is_empty():
						candidate=reference.duplicate(true)
						for i in candidate.parts.size():
							if candidate.parts[i].id==original.id:candidate.parts[i]=fitted;break
						candidate.joints=candidate.get("joints",[]).filter(func(j):return not (j.b==original.id and j.kind in ["fixed","rotor","hinge","slider"]))
						candidate.joints.append({"a":hit.id,"b":original.id,"kind":Mechanics.marker_mount_kind(_part(hit.id,reference),hit.point)})
	# Reflowed neighbours, supports and surface-mounted markers are also
	# part of the proposed edit, not just the selected gear or block.
	var preview:=P.move_routes(start,candidate)
	var old_parts: Dictionary={}
	for part in start.parts:old_parts[part.id]=part
	var affected: Array=[]
	for part in preview.parts:
		if old_parts.get(part.id,{})!=part:affected.append(part.id)
	proposal_error=P.transition_error(start.parts,preview.parts,affected,_definitions()) if obstruct_enabled else P.geometry_error(preview.parts,affected,_definitions(),true)
	proposed=candidate
	display_proposed=preview
	proposal_dirty=preview!=start
	var persistent:=blueprint
	blueprint=preview
	_sync_nodes(preview.parts)
	blueprint=persistent
	var warning:=transform_warning
	if not obstruct_enabled:
		proposal_overlap=P.geometry_error(preview.parts,affected,_definitions())
		warning=proposal_overlap
	feedback.emit(("Release to confirm · "+("Right click to cancel" if warning.is_empty() else warning)) if proposal_error.is_empty() else proposal_error)
	overlay.queue_redraw()

func _surface_grab_offset(at: Vector2,reference: Dictionary) -> Vector3:
	var ray:=_ray(at)
	var hit:=P.ray_hit(ray[0],ray[1],reference.parts,selection)
	var point: Variant=hit.get("point") if not hit.is_empty() else Plane(Vector3.UP,0.0).intersects_ray(ray[0],ray[1])
	if point==null:return Vector3.ZERO
	return _pivot(reference)-Vector3(point)

func _center_move_snap(at: Vector2,candidate: Dictionary,centered: bool=true) -> Dictionary:
	var ray:=_ray(at)
	var hit:=P.ray_hit(ray[0],ray[1],candidate.parts,selection)
	var point: Variant=hit.get("point") if not hit.is_empty() else Plane(Vector3.UP,0.0).intersects_ray(ray[0],ray[1])
	if point==null:return candidate
	var n: Vector3=hit.get("normal",Vector3.UP)
	var contact: Vector3=point
	if centered and not hit.is_empty():
		var target: Dictionary=_part(hit.id,candidate)
		contact=P.center(target)+n*(contact-P.center(target)).dot(n)
	elif not centered:
		contact+=move_surface_offset-n*move_surface_offset.dot(n)
	var pivot:=_pivot(candidate)
	var extent: float=-INF
	for id in selection:
		var part: Dictionary=_part(id,candidate)
		extent=maxf(extent,(pivot-P.center(part)).dot(n)+P.support(P.orientation(part),P.dimensions(part)*.5,n))
	var trial:=candidate.duplicate(true)
	var offset:=contact+n*extent-pivot
	var members: Array=[]
	for id in selection:
		var part: Dictionary=_part(id,trial).duplicate(true)
		part.position=P.encode(P.center(part)+offset)
		_replace(trial,part);members.append(part)
	if obstruct_enabled:
		var obstacles: Array=candidate.parts.filter(func(part):return part.id not in selection)
		var correction:=P.constrained_group_offset(members,obstacles,n)
		for part in members:
			part.position=P.encode(P.center(part)+correction)
			_replace(trial,part)
	if not P.geometry_error(trial.parts,selection,_definitions(),not obstruct_enabled).is_empty():return candidate
	return trial

func _mechanical_move_snap(candidate: Dictionary) -> Dictionary:
	var moved: Dictionary=_part(selection[0],candidate)
	if moved.is_empty() or moved.type in ["physical_input","attachment_hook"] or not Mechanics.CATALOG.has(str(moved.type)):return candidate
	var attraction:=maxf(.002,minf(.035,P.dimensions(moved).length()*.22))
	var best:=attraction
	var result:=candidate
	var moved_bounds:=P.world_bounds(moved)
	for target in candidate.parts:
		if target.id==moved.id or not Mechanics.CATALOG.has(str(target.type)):continue
		if not P.world_bounds(target).grow(attraction).intersects(moved_bounds):continue
		var aligned:=Mechanics.snap_to(moved,target)
		if moved.type in Mechanics.GEARS and target.type in Mechanics.GEARS:
			if Mechanics.engagement(aligned,target).is_empty():continue
		elif target.type in ["physical_input","attachment_hook"] or not Mechanics.allowed_overlap(aligned,target):continue
		var gap:=P.center(aligned).distance_to(P.center(moved))
		if gap>best:continue
		var trial:=candidate.duplicate(true)
		for i in trial.parts.size():
			if trial.parts[i].id==moved.id:trial.parts[i]=aligned;break
		if not P.geometry_error(trial.parts,selection,_definitions(),not obstruct_enabled).is_empty():continue
		best=gap;result=trial
	return result

func begin_duplicate(snapshot: Dictionary) -> void:
	cancel_action()
	duplicate_template=snapshot.duplicate(true)
	duplicate_preview_ids=snapshot.parts.map(func(part):return part.id)
	var bounds:=P.world_bounds(snapshot.parts[0])
	for part in snapshot.parts:bounds=bounds.merge(P.world_bounds(part))
	duplicate_pivot=bounds.get_center()
	_duplicate_preview(get_local_mouse_position())

func _duplicate_preview(at: Vector2) -> void:
	if duplicate_template.is_empty():return
	var ray:=_ray(at)
	var hit:=P.ray_hit(ray[0],ray[1],blueprint.parts)
	var point: Variant=hit.get("point") if not hit.is_empty() else Plane(Vector3.UP,0.0).intersects_ray(ray[0],ray[1])
	if point==null:return
	var normal: Vector3=hit.get("normal",Vector3.UP)
	var extent:=0.0
	for part in duplicate_template.parts:
		extent=maxf(extent,(duplicate_pivot-P.center(part)).dot(normal)+P.support(P.orientation(part),P.dimensions(part)*.5,normal))
	var offset: Vector3=point+normal*extent-duplicate_pivot
	if snap_enabled:offset=P.snap_point(offset,snap_step)-normal*(P.snap_point(offset,snap_step)-offset).dot(normal)
	var copies: Dictionary=duplicate_template.duplicate(true)
	var low:=INF
	for part in copies.parts:
		part.position=P.encode(P.center(part)+offset)
		low=minf(low,P.world_bounds(part).position.y)
	if low<0.0:
		offset.y-=low
		for part in copies.parts:part.position=P.encode(P.center(part)-Vector3.UP*low)
	if obstruct_enabled:
		var correction:=P.constrained_group_offset(copies.parts,blueprint.parts,normal)
		offset+=correction
		for part in copies.parts:part.position=P.encode(P.center(part)+correction)
	for wire in copies.wires:wire.points=wire.get("points",[]).map(func(p):return P.encode(P.vector(p)+offset))
	var candidate:=blueprint.duplicate(true)
	candidate.parts.append_array(copies.parts)
	for key in ["groups","wires","joints"]:
		if not candidate.has(key):candidate[key]=[]
		candidate[key].append_array(copies.get(key,[]))
	duplicate_candidate=candidate
	proposal_error=P.geometry_error(candidate.parts,duplicate_preview_ids,_definitions(),not obstruct_enabled)
	var saved:=blueprint
	blueprint=candidate
	_sync_nodes(candidate.parts)
	blueprint=saved
	feedback.emit("Click to place duplicate · Esc cancels" if proposal_error.is_empty() else proposal_error)
	overlay.queue_redraw()

func cancel_action() -> bool:
	if not rope_origin.is_empty():
		rope_origin="";rope_guides.clear();overlay.queue_redraw();return true
	if not fluid_start.is_empty():
		fluid_start.clear()
		if is_instance_valid(overlay):overlay.queue_redraw()
		return true
	if not duplicate_template.is_empty():
		duplicate_template.clear();duplicate_candidate.clear();duplicate_preview_ids.clear()
		proposal_error=""
		_sync_nodes(blueprint.parts);overlay.queue_redraw()
		return true
	if marquee_active:
		marquee_active=false;overlay.queue_redraw();return true
	var had_wire:=not wire_start.is_empty() or not wire_drag.is_empty()
	var had_edit:=dragging or not ghost.is_empty() or had_wire
	wire_start.clear()
	wire_points.clear()
	wire_drag.clear()
	if not pressed and not dragging and ghost.is_empty() and not had_wire:return false
	pressed=false
	dragging=false
	proposal_dirty=false
	start.clear()
	scale_reference.clear();move_reference.clear();move_mode=-1
	proposed.clear()
	display_proposed.clear()
	drag_unsnapped.clear()
	handle.clear()
	_clear_ghost()
	proposal_error=""
	proposal_overlap=""
	hovered_handle.clear()
	_sync_nodes(blueprint.parts)
	overlay.queue_redraw()
	if had_edit:feedback.emit("Canceled")
	return true

func _finish_marquee(at: Vector2,add: bool,toggle: bool) -> void:
	individual_selection=false
	var rect:=Rect2(marquee_origin,at-marquee_origin).abs()
	var hits: Array=[]
	if marquee_origin.distance_to(at)>4.0:
		for part in blueprint.parts:
			var center:=P.center(part)
			if camera.is_position_behind(center):continue
			var bounds:=P.world_bounds(part)
			var projected:=Rect2(camera.unproject_position(center),Vector2.ZERO)
			for i in 8:
				var corner:=bounds.get_endpoint(i)
				if not camera.is_position_behind(corner):projected=projected.expand(camera.unproject_position(corner))
			if rect.intersects(projected,true):hits.append(part.id)
	selection=marquee_base.duplicate() if add or toggle else []
	for id in P.expand_rigid(blueprint,hits.map(func(id):return P.assembly_root(blueprint,id))):
		if toggle and id in marquee_base:selection.erase(id)
		elif id not in selection:selection.append(id)
	selection=P.expand_rigid(blueprint,selection)
	selection_changed.emit(selection.duplicate())
	overlay.queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if thumbnail_mode or locked:return
	if event is InputEventMouseButton:
		match event.button_index:
			MOUSE_BUTTON_RIGHT:
				if event.pressed and (not rope_origin.is_empty() or not duplicate_template.is_empty() or marquee_active or pressed or dragging or not wire_start.is_empty() or not wire_drag.is_empty() or not fluid_start.is_empty()) and cancel_action():accept_event();return
				if event.pressed:_clear_ghost();overlay.queue_redraw()
				orbiting=event.pressed
			MOUSE_BUTTON_MIDDLE:panning=event.pressed
			MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN:
				if event.pressed:
					if workspace=="simulate" and _adjust_source_at(event.position,event.button_index==MOUSE_BUTTON_WHEEL_UP):accept_event();return
					distance=clampf(distance*(.88 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.14),.003,180.0)
					_camera_update()
			MOUSE_BUTTON_LEFT:
				if inspection_only:accept_event();return
				if workspace=="simulate":
					_simulation_click(event)
					accept_event();return
				if fluid_mode and tool=="select" and event.pressed and _fluid_click(event.position):accept_event();return
				if tool=="rope":
					if event.pressed:_rope_click(event.position)
					accept_event();return
				if tool=="wire":
					_wire_click(event)
					accept_event();return
				if event.pressed:
					grab_focus()
					if not duplicate_template.is_empty():
						_duplicate_preview(event.position)
						if proposal_error.is_empty() and not duplicate_candidate.is_empty():
							var candidate:=P.with_contacts(duplicate_candidate)
							var ids:=duplicate_preview_ids.duplicate()
							cancel_action();committed.emit(candidate);selection_changed.emit(ids)
						accept_event();return
					if tool=="place":
						_placement_preview(event.position)
						if not ghost.is_empty() and proposal_error.is_empty():
							var candidate:=blueprint.duplicate(true)
							var part:=ghost.duplicate(true)
							part.id=P.new_id()
							if part.type in ["physical_input","attachment_hook"]:
								var ray:=_ray(event.position)
								var surfaces: Array=blueprint.parts.filter(func(piece):return piece.type not in ["physical_input","attachment_hook"])
								var hit:=P.ray_hit(ray[0],ray[1],surfaces)
								if not hit.is_empty():
									var parent: Dictionary=_part(hit.id)
									var joint_kind:=Mechanics.marker_mount_kind(parent,hit.point)
									if not candidate.has("joints"):candidate.joints=[]
									candidate.joints.append({"a":hit.id,"b":part.id,"kind":joint_kind})
							candidate.parts.append(part)
							_clear_ghost()
							committed.emit(P.with_contacts(candidate))
						accept_event();return
					handle=_handle_at(event.position)
					if handle.is_empty():
						var ray:=_ray(event.position)
						var hit:=P.ray_hit(ray[0],ray[1],blueprint.parts)
						var picked: String=str(hit.get("id",""))
						if not picked.is_empty() and not event.double_click and not event.ctrl_pressed:picked=P.assembly_root(blueprint,picked)
						var picked_ids: Array=P.leaves(blueprint,[picked]) if not picked.is_empty() else []
						if hit.is_empty() and tool=="select":
							var rope:=_rope_at(event.position)
							if not rope.is_empty():
								individual_selection=true;selection=[rope];selection_changed.emit(selection.duplicate());overlay.queue_redraw();accept_event();return
							marquee_active=true;marquee_origin=event.position;marquee_end=event.position
							marquee_base=selection.duplicate()
							overlay.queue_redraw();accept_event();return
						if event.ctrl_pressed and not hit.is_empty():
							if not event.shift_pressed or not individual_selection:selection=picked_ids.duplicate()
							else:
								for id in picked_ids:
									if id in selection:selection.erase(id)
									else:selection.append(id)
							individual_selection=true
						elif hit.is_empty():
							individual_selection=false
							selection.clear()
						elif event.shift_pressed:
							var whole_selected: bool=picked_ids.all(func(id):return id in selection)
							if whole_selected and event.ctrl_pressed and tool!="move":
								var remove:=P.expand_rigid(blueprint,picked_ids)
								selection=selection.filter(func(id):return id not in remove)
							else:
								for id in picked_ids:
									if id not in selection:selection.append(id)
						elif event.double_click or not picked_ids.all(func(id):return id in selection):selection=picked_ids
						if not event.ctrl_pressed:
							individual_selection=false
							selection=P.expand_rigid(blueprint,selection)
						selection_changed.emit([picked] if not picked.is_empty() and not event.shift_pressed and not event.ctrl_pressed else selection.duplicate())
						if not hit.is_empty() and not selection.is_empty() and hit.id in selection:
							drag_offset=hit.point-P.center(_part(selection[0]))
							if tool=="scale":handle={"kind":"uniform_scale","axis":0}
							elif tool=="rotate":handle={"kind":"trackball","axis":0}
						else:drag_offset=Vector3.ZERO
					overlay.queue_redraw()
					if selection.is_empty():accept_event();return
					if handle.is_empty() and tool in ["rotate","scale"]:accept_event();return
					pressed=true
					press_at=event.position
					start=blueprint.duplicate(true)
					drag_requested_delta=Vector3.ZERO
					drag_unsnapped.clear();move_reference.clear();move_mode=-1
					scale_reference.clear();scale_pointer=press_at;scale_shift=event.shift_pressed
					drag_camera_basis=camera.global_basis
					drag_trackball_center=camera.unproject_position(_pivot(start))
					drag_trackball_radius=clampf(_ring_radius()/_world_for_pixels(_pivot(start),1.0),55.0,240.0)
				elif marquee_active:
					marquee_active=false
					_finish_marquee(event.position,event.shift_pressed,event.ctrl_pressed)
				elif pressed:
					var commit: Dictionary={}
					if dragging and proposal_dirty and proposal_error.is_empty():commit=P.with_contacts(proposed)
					cancel_action()
					if not commit.is_empty():committed.emit(commit)
			_:return
		accept_event()
	elif event is InputEventMouseMotion:
		if (fluid_mode and not fluid_start.is_empty()) or tool=="rope":overlay.queue_redraw()
		if orbiting:
			yaw-=event.relative.x*.009
			pitch=clampf(pitch+event.relative.y*.009,-1.45,1.45)
			_camera_update()
		elif panning:
			focus-=camera.basis.x*event.relative.x*distance*.002
			focus+=camera.basis.y*event.relative.y*distance*.002
			_camera_update()
		elif workspace=="simulate" and not physical_grab.is_empty():
			var ray:=_ray(event.position)
			var plane: Plane=physical_grab.plane
			var point: Variant=plane.intersects_ray(ray[0],ray[1])
			if point!=null:input_requested.emit(physical_grab.id,{"grab_target":P.encode(Vector3(point)+Vector3(physical_grab.offset))})
		elif workspace=="simulate" and is_instance_valid(live_input):
			var ray:=_ray(event.position)
			var plane:=Plane(live_input.global_basis.y,live_input.global_basis.y.dot(live_input.global_position))
			var point: Variant=plane.intersects_ray(ray[0],ray[1])
			if point!=null:
				live_input_point=live_input.to_local(point)
				live_input.pointer_motion(live_input_point,event.relative)
		elif tool=="wire" and workspace!="simulate":
			wire_hover=event.position
			hovered_terminal=_terminal_at(event.position)
			if not wire_drag.is_empty():_move_wire_bend(event.position)
			overlay.queue_redraw()
		elif not duplicate_template.is_empty():_duplicate_preview(event.position)
		elif marquee_active:
			marquee_end=event.position;overlay.queue_redraw()
		elif pressed:
			if dragging or press_at.distance_to(event.position)>5.0:
				dragging=true
				_drag_proposal(event.position,event.shift_pressed,event.ctrl_pressed)
		elif tool=="place" and not inspection_only:_placement_preview(event.position)
		elif workspace=="build":
			hovered_handle=_handle_at(event.position)
			overlay.queue_redraw()
		elif workspace=="simulate" and probe_mode:
			hovered_terminal=_terminal_at(event.position)
			overlay.queue_redraw()
		elif workspace=="simulate":
			mouse_default_cursor_shape=Control.CURSOR_ARROW
			for part in _display_parts():
				if part.type=="physical_input" and not camera.is_position_behind(P.center(part)) and camera.unproject_position(P.center(part)).distance_to(event.position)<=20.0:
					mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND;break
			overlay.queue_redraw()
		accept_event()


func _definitions() -> Dictionary:
	var result:=custom_library.duplicate(true)
	result.merge(blueprint.get("definitions",{}),true)
	return result

func set_workspace(value: String) -> void:
	if value!="simulate":reset_audio()
	_release_simulation_input()
	cancel_action()
	workspace=value
	if value!="simulate":
		simulation_parts.clear()
		simulation_measurements.clear()
		simulation_wire_points.clear()
		simulation_wire_health.clear()
		liquid_view.update(scene,{})
		_sync_nodes(blueprint.parts)
	overlay.queue_redraw()

func set_simulation(snapshot: Dictionary) -> void:
	simulation_parts=snapshot.get("parts",blueprint.parts)
	simulation_measurements=snapshot.get("measurements",{})
	simulation_inputs=snapshot.get("inputs",{})
	simulation_wire_points=snapshot.get("wire_points",{}).duplicate(true)
	simulation_wire_health=snapshot.get("wire_measurements",{})
	for wire in snapshot.get("wires",[]):simulation_wire_points[wire.id]=wire.points
	_sync_nodes(simulation_parts)
	liquid_view.update(scene,snapshot.get("liquid_particles",{}))
	overlay.queue_redraw()

func _display_parts() -> Array:
	return simulation_parts if workspace=="simulate" and not simulation_parts.is_empty() else blueprint.parts

func _display_part(id: String) -> Dictionary:
	for part in _display_parts():
		if part.id==id:return part
	return {}

func _wire_route(wire: Dictionary,parts: Array=[],cached_lookup: Dictionary={},cached_definitions: Variant=null) -> Array[Vector3]:
	var lookup:=cached_lookup
	if lookup.is_empty():
		lookup={}
		for part in (parts if not parts.is_empty() else _display_parts()):lookup[part.id]=part
	var definitions: Dictionary=_definitions() if cached_definitions==null else cached_definitions
	if not lookup.has(wire.a.part) or not lookup.has(wire.b.part):return []
	var route: Array[Vector3]=[Electrical.terminal_position(lookup[wire.a.part],wire.a.pin,definitions)]
	for point in simulation_wire_points.get(wire.id,wire.get("points",[])) if workspace=="simulate" else wire.get("points",[]):route.append(P.vector(point))
	route.append(Electrical.terminal_position(lookup[wire.b.part],wire.b.pin,definitions))
	return route

func _sync_wires(parts: Array) -> void:
	if not is_instance_valid(scene):return
	var retained: Dictionary={}
	var lookup: Dictionary={}
	for part in parts:lookup[part.id]=part
	var definitions:=_definitions()
	for wire in blueprint.get("wires",[]):
		var route:=_wire_route(wire,parts,lookup,definitions)
		if route.size()<2:continue
		retained[wire.id]=true
		var holder: Node3D=wire_nodes.get(wire.id)
		if not is_instance_valid(holder):
			holder=Node3D.new()
			scene.add_child(holder)
			wire_nodes[wire.id]=holder
		var reading: Dictionary=simulation_wire_health.get(wire.id,{}) if workspace=="simulate" else {}
		var signature: Array=[route,wire.get("thickness",.002),wire.get("color","49cdb8"),float(reading.get("health",1.0)),bool(reading.get("failed",false)),wire.id==selected_wire]
		if holder.get_meta("wire_signature",[])==signature:continue
		holder.set_meta("wire_signature",signature)
		while holder.get_child_count()>route.size()-1:
			var child:=holder.get_child(holder.get_child_count()-1)
			holder.remove_child(child);child.queue_free()
		while holder.get_child_count()<route.size()-1:
			var segment:=MeshInstance3D.new()
			var cylinder:=CylinderMesh.new()
			cylinder.top_radius=1.0;cylinder.bottom_radius=1.0;cylinder.height=1.0;cylinder.radial_segments=8
			segment.mesh=cylinder
			var material:=StandardMaterial3D.new()
			material.roughness=.65
			segment.material_override=material
			holder.add_child(segment)
		for i in range(route.size()-1):
			var segment:=holder.get_child(i) as MeshInstance3D
			var delta:=route[i+1]-route[i]
			segment.visible=delta.length()>.000001
			if not segment.visible:continue
			var axis:=delta.normalized()
			var side:=axis.cross(Vector3.FORWARD if absf(axis.dot(Vector3.FORWARD))<.95 else Vector3.RIGHT).normalized()
			var radius:=maxf(float(wire.get("thickness",.002))*.5,.000025)
			segment.transform=Transform3D(Basis(side*radius,axis*delta.length(),side.cross(axis)*radius),(route[i+1]+route[i])*.5)
			var material:=segment.material_override as StandardMaterial3D
			var wear:=1.0-clampf(float(reading.get("health",1.0)),0.0,1.0)
			var color:=Color(str(wire.get("color","49cdb8"))).lerp(Color("281d1b"),wear)
			if bool(reading.get("failed",false)):
				color=Color("442923")
				# Visible break at the middle of the failed route.
				if i==int((route.size()-2)/2):
					segment.scale.y*=.82
			material.albedo_color=Color.WHITE if wire.id==selected_wire else color
	for id in wire_nodes.keys():
		if not retained.has(id):
			var holder: Node3D=wire_nodes[id]
			scene.remove_child(holder);holder.queue_free();wire_nodes.erase(id)

func set_fluid_mode(enabled: bool) -> void:
	fluid_mode=enabled;fluid_start.clear()
	if is_instance_valid(overlay):overlay.queue_redraw()

func _fluid_ports() -> Array:
	var result: Array=[]
	for part in blueprint.get("parts",[]):
		if part.type not in Mechanics.FLUID_TYPES:continue
		for outlet in [false,true]:
			if part.type in ["fluid_vent","liquid_outlet"] and outlet:continue
			if part.type=="liquid_collector" and not outlet:continue
			var point:=Fluid.port_position(part,outlet)
			if camera.is_position_behind(point):continue
			result.append({"id":part.id,"outlet":outlet,"world":point,"screen":camera.unproject_position(point)})
	return result

func _draw_fluid_overlay() -> void:
	if not fluid_mode or tool!="select" or workspace=="simulate":return
	var font:=get_theme_default_font()
	for port in _fluid_ports():
		var point: Vector2=port.screen
		var color:=Color("f0b65a") if port.outlet else Color("62b9ef")
		overlay.draw_circle(point,7.0,color)
		overlay.draw_arc(point,8.0,0.0,TAU,20,Color.WHITE,1.0,true)
		overlay.draw_string(font,point+Vector2(10,4),"OUT" if port.outlet else "IN",HORIZONTAL_ALIGNMENT_LEFT,-1,11,color)
	if not fluid_start.is_empty():
		var part: Variant=_part(str(fluid_start.id))
		if part!=null:
			var point:=Fluid.port_position(part,true)
			if not camera.is_position_behind(point):overlay.draw_line(camera.unproject_position(point),get_local_mouse_position(),Color("f0b65a"),2.0,true)

func _fluid_click(at: Vector2) -> bool:
	var picked: Dictionary={}
	var closest:=12.0
	for port in _fluid_ports():
		var distance: float=Vector2(port.screen).distance_to(at)
		if distance<closest:
			picked=port;closest=distance
	if picked.is_empty():
		if not fluid_start.is_empty():fluid_start.clear();overlay.queue_redraw();return true
		return false
	if picked.outlet:
		fluid_start={"id":picked.id};feedback.emit("Choose the receiving IN port.");overlay.queue_redraw();return true
	if fluid_start.is_empty():
		feedback.emit("Choose an OUT port first.");return true
	if picked.id==fluid_start.id:return true
	var source: Dictionary=_part(str(fluid_start.id))
	var target: Dictionary=_part(str(picked.id))
	var kind: String="turbine_out" if source.type=="fluid_turbine" else "fuel_feed" if source.type=="fuel_injector" and int(target.parameters.medium)==0 else "fluid"
	var candidate:=blueprint.duplicate(true)
	if not candidate.has("joints"):candidate.joints=[]
	candidate.joints.append({"a":source.id,"b":target.id,"kind":kind})
	var issue:=Mechanics.joint_error(candidate)
	if not issue.is_empty():feedback.emit(issue);return true
	fluid_start.clear()
	committed.emit(P.with_contacts(candidate))
	overlay.queue_redraw();return true

func _terminal_at(at: Vector2) -> Dictionary:
	var result: Dictionary={}
	var closest:=13.0
	for part in _display_parts():
		for terminal in Electrical.visible_terminals(part,blueprint,_definitions()):
			var world: Vector3=P.pose(part)*terminal.position
			if camera.is_position_behind(world):continue
			var screen:=camera.unproject_position(world)
			var gap:=screen.distance_to(at)
			if gap<closest:
				var ray:=_ray(screen)
				var hit:=P.ray_hit(ray[0],ray[1],_display_parts(),[part.id])
				if not hit.is_empty() and camera.global_position.distance_to(hit.point)+.0001<camera.global_position.distance_to(world):continue
				closest=gap
				result={"part":part.id,"pin":str(terminal.id),"label":str(terminal.label),"world":world}
	return result

func _wire_at(at: Vector2) -> Dictionary:
	var result: Dictionary={}
	var closest:=9.0
	for wire in blueprint.get("wires",[]):
		var route:=_wire_route(wire)
		for i in range(route.size()-1):
			if camera.is_position_behind(route[i]) or camera.is_position_behind(route[i+1]):continue
			var a:=camera.unproject_position(route[i])
			var b:=camera.unproject_position(route[i+1])
			var hit:=Geometry2D.get_closest_point_to_segment(at,a,b)
			var gap:=hit.distance_to(at)
			if gap<closest:
				closest=gap
				result={"id":wire.id,"segment":i,"world":route[i].lerp(route[i+1],clampf(a.distance_to(hit)/maxf(a.distance_to(b),.001),0.0,1.0))}
	return result

func _draw_wire_overlay() -> void:
	if workspace!="wire" and tool!="wire" and not (workspace=="simulate" and probe_mode):return
	var font:=get_theme_default_font()
	for part in _display_parts():
		for terminal in Electrical.visible_terminals(part,blueprint,_definitions()):
			var world: Vector3=P.pose(part)*terminal.position
			if camera.is_position_behind(world):continue
			var at:=camera.unproject_position(world)
			var hot: bool=hovered_terminal.get("part")==part.id and hovered_terminal.get("pin")==terminal.id
			var active: bool=wire_start.get("part")==part.id and wire_start.get("pin")==terminal.id
			for endpoint in probe_points:
				if endpoint.part==part.id and endpoint.pin==terminal.id:active=true
			overlay.draw_circle(at,7.0 if hot or active else 5.0,Color("ffda82") if active else Color("75e8d6"))
			overlay.draw_circle(at,2.0,Color("172b38"))
			if hot or active or part.id in selection:overlay.draw_string(font,at+Vector2(9,-7),str(terminal.label),HORIZONTAL_ALIGNMENT_LEFT,-1,12,Color.WHITE)
	for wire in blueprint.get("wires",[]):
		if wire.id!=selected_wire:continue
		for point in wire.get("points",[]):
			var world:=P.vector(point)
			if camera.is_position_behind(world):continue
			var at:=camera.unproject_position(world)
			overlay.draw_rect(Rect2(at-Vector2(5,5),Vector2(10,10)),Color("ffda82"))
	if not wire_start.is_empty():
		var part:=_display_part(wire_start.part)
		if part.is_empty():return
		var at:=camera.unproject_position(Electrical.terminal_position(part,wire_start.pin,_definitions()))
		for point in wire_points:
			var next:=camera.unproject_position(P.vector(point))
			overlay.draw_line(at,next,Color(wire_color),2.0,true)
			at=next
		overlay.draw_line(at,wire_hover,Color(wire_color),2.0,true)

func _wire_click(event: InputEventMouseButton) -> void:
	if not event.pressed:
		if not wire_drag.is_empty():
			var candidate: Dictionary=wire_drag.get("candidate",{}).duplicate(true)
			wire_drag.clear()
			if not candidate.is_empty() and candidate!=blueprint:committed.emit(candidate)
		return
	grab_focus()
	wire_hover=event.position
	if event.double_click and wire_start.is_empty():
		var bend_hit:=_wire_at(event.position)
		if not bend_hit.is_empty():
			selected_wire=bend_hit.id
			wire_selected.emit(selected_wire)
			var bend_candidate:=blueprint.duplicate(true)
			for wire in bend_candidate.wires:
				if wire.id==bend_hit.id:wire.points.insert(int(bend_hit.segment),P.encode(bend_hit.world))
			committed.emit(bend_candidate)
			_sync_wires(_display_parts());overlay.queue_redraw()
			return
	if wire_start.is_empty() and not selected_wire.is_empty():
		for wire in blueprint.get("wires",[]):
			if wire.id!=selected_wire:continue
			for i in wire.get("points",[]).size():
				var world:=P.vector(wire.points[i])
				if not camera.is_position_behind(world) and camera.unproject_position(world).distance_to(event.position)<10:
					wire_drag={"id":wire.id,"index":i,"origin":world,"candidate":blueprint.duplicate(true)}
					return
	var terminal:=_terminal_at(event.position)
	if not terminal.is_empty():
		if wire_start.is_empty():
			wire_start={"part":terminal.part,"pin":terminal.pin}
			wire_points.clear()
			feedback.emit("Route cable with empty-space clicks; select a terminal to connect. Escape cancels.")
		elif wire_start!={"part":terminal.part,"pin":terminal.pin}:
			var candidate:=blueprint.duplicate(true)
			if not candidate.has("wires"):candidate.wires=[]
			candidate.wires.append({"id":"wire:"+Crypto.new().generate_random_bytes(12).hex_encode(),"a":wire_start.duplicate(),"b":{"part":terminal.part,"pin":terminal.pin},"points":wire_points.duplicate(true),"color":wire_color,"thickness":wire_thickness})
			wire_start.clear();wire_points.clear()
			committed.emit(candidate)
		overlay.queue_redraw()
		return
	if not wire_start.is_empty():
		var part:=_display_part(wire_start.part)
		var depth:=Electrical.terminal_position(part,wire_start.pin,_definitions())
		if not wire_points.is_empty():depth=P.vector(wire_points[-1])
		var point:=_routing_point(event.position,depth)
		wire_points.append(P.encode(point))
		overlay.queue_redraw()
		return
	for wire in blueprint.get("wires",[]):
		if wire.id!=selected_wire:continue
		for i in wire.get("points",[]).size():
			var world:=P.vector(wire.points[i])
			if not camera.is_position_behind(world) and camera.unproject_position(world).distance_to(event.position)<10:
				wire_drag={"id":wire.id,"index":i,"origin":world,"candidate":blueprint.duplicate(true)}
				return
	var hit:=_wire_at(event.position)
	selected_wire=str(hit.get("id",""))
	wire_selected.emit(selected_wire)
	if event.double_click and not hit.is_empty():
		var candidate:=blueprint.duplicate(true)
		for wire in candidate.wires:
			if wire.id==hit.id:wire.points.insert(int(hit.segment),P.encode(hit.world))
		committed.emit(candidate)
	_sync_wires(_display_parts())
	overlay.queue_redraw()

func _routing_point(at: Vector2,depth: Vector3) -> Vector3:
	var ray:=_ray(at)
	var plane:=Plane(camera.basis.z,camera.basis.z.dot(depth))
	var hit: Variant=plane.intersects_ray(ray[0],ray[1])
	if hit==null:return depth
	return P.snap_point(hit,snap_step if snap_enabled else 0.0)

func _move_wire_bend(at: Vector2) -> void:
	var point:=_routing_point(at,wire_drag.origin)
	var candidate: Dictionary=wire_drag.candidate
	for wire in candidate.wires:
		if wire.id==wire_drag.id:wire.points[int(wire_drag.index)]=P.encode(point)
	# Only preview the route; do not mutate the persistent source while dragging.
	var original:=blueprint
	blueprint=candidate
	_sync_wires(_display_parts())
	blueprint=original

func _adjust_source_at(at: Vector2,increase: bool) -> bool:
	var ray:=_ray(at)
	var hit:=P.ray_hit(ray[0],ray[1],_display_parts())
	if hit.is_empty():return false
	var part:=_display_part(hit.id)
	if part.is_empty() or part.type!="electrical":return false
	if not Electrical.input_schema(part,_definitions()).has("voltage"):return false
	input_requested.emit(hit.id,{"source_adjust":"voltage","reverse":not increase})
	return true

func _simulation_click(event: InputEventMouseButton) -> void:
	if not event.pressed:
		_release_simulation_input()
		return
	if probe_mode:
		var terminal:=_terminal_at(event.position)
		if not terminal.is_empty():probe_requested.emit({"part":terminal.part,"pin":terminal.pin})
		return
	var ray:=_ray(event.position)
	var hit:=P.ray_hit(ray[0],ray[1],_display_parts())
	# The visible interaction marker is a screen-space target, even when
	# its non-solid volume is partly embedded in the mounted component.
	var nearest:=20.0
	for input in _display_parts():
		if input.type!="physical_input" or camera.is_position_behind(P.center(input)):continue
		var distance_to_marker:=camera.unproject_position(P.center(input)).distance_to(event.position)
		if distance_to_marker<nearest:
			nearest=distance_to_marker
			hit={"id":input.id,"point":P.center(input)}
	if not hit.is_empty():
		var part:=_display_part(hit.id)
		if part.type=="physical_input":
			var normal:=camera.global_basis.z
			physical_grab={"id":hit.id,"plane":Plane(normal,normal.dot(hit.point)),"offset":P.center(part)-Vector3(hit.point)}
			input_requested.emit(hit.id,{"grab_target":P.encode(P.center(part))})
			mouse_default_cursor_shape=Control.CURSOR_DRAG
			overlay.queue_redraw()
			return
	if hit.is_empty():
		var cable:=_wire_at(event.position)
		if not cable.is_empty():wire_selected.emit(str(cable.id));return
		selection=[];selection_changed.emit([]);return
	selection=[hit.id]
	selection_changed.emit(selection.duplicate())
	var node: Node3D=nodes.get(hit.id)
	var control:=ElectricalArt.hit_input(node,ray[0],ray[1]) if is_instance_valid(node) else {}
	var surface: Node3D=control.get("surface")
	if surface!=null:
		surface.set_interact(true)
		live_input=surface
		live_input_point=surface.to_local(control.point)
		surface.pointer_event(live_input_point,true)
		return
	var kind:=str(control.get("kind",""))
	var command: Dictionary={}
	if not str(control.get("device_path","")).is_empty():command.device_path=control.device_path
	if kind=="button":
		simulation_input_id=hit.id
		command.pressed=true
		simulation_release=command.duplicate(true);simulation_release.pressed=false
		input_requested.emit(hit.id,command)
	elif kind=="toggle":
		command.toggle=true
		input_requested.emit(hit.id,command)
	overlay.queue_redraw()


func _release_simulation_input() -> void:
	if not physical_grab.is_empty():input_requested.emit(physical_grab.id,{"grab_release":true});physical_grab.clear()
	mouse_default_cursor_shape=Control.CURSOR_ARROW
	if is_instance_valid(overlay):overlay.queue_redraw()
	if is_instance_valid(live_input):
		live_input.pointer_event(live_input_point,false)
		live_input.release_capture()
		live_input=null
	if not simulation_input_id.is_empty():input_requested.emit(simulation_input_id,simulation_release)
	simulation_input_id=""
	simulation_release={}

func _exit_tree() -> void:
	_release_simulation_input()


func reset_audio() -> void:
	update_audio({},false)
	audio_last_times.clear()


func update_audio(data: Dictionary,playing: bool) -> void:
	if not is_instance_valid(scene):return
	var active: bool=playing and not data.is_empty() and workspace=="simulate"
	if not active:
		if audio_playing and is_instance_valid(circuit_audio):circuit_audio.update_circuit({},{})
		audio_playing=false
		viewport.audio_listener_enable_3d=false
		return
	if not is_instance_valid(circuit_audio):
		circuit_audio=preload("res://scripts/circuit_audio.gd").new()
		scene.add_child(circuit_audio)
	viewport.audio_listener_enable_3d=true
	var result: Dictionary=data.get("result",{}).duplicate(true)
	for id in result.get("audio",{}):
		var samples: Array=result.audio[id]
		if samples.is_empty():continue
		var last: float=float(audio_last_times.get(id,-1.0))
		# Pause destroys the audio player, but already heard circuit history
		# remains consumed. A reset/backward clock starts a fresh waveform.
		if float(samples[-1][0])<last:last=-1.0
		result.audio[id]=samples.filter(func(sample):return float(sample[0])>last)
		audio_last_times[id]=float(samples[-1][0])
	circuit_audio.update_circuit(data.get("board",{}),result)
	var owners: Dictionary=data.get("owners",{})
	for id in circuit_audio.voices:
		var part:=_display_part(str(owners.get(id,str(id).trim_prefix("board/"))))
		if not part.is_empty():circuit_audio.voices[id].position=P.center(part)
	audio_playing=true

func _rope_at(at: Vector2) -> String:
	var closest:=9.0
	var result:=""
	for joint in blueprint.get("joints",[]):
		if joint.kind!="rope":continue
		var route:=RopeRoute.blueprint_route(blueprint,str(joint.a),str(joint.b))
		if route.is_empty():continue
		var source: Variant=_part(joint.a)
		var points:=RopeRoute.slack_points(route.points,float(source.parameters.get("link_length",0.0)))
		for i in range(points.size()-1):
			if camera.is_position_behind(points[i]) or camera.is_position_behind(points[i+1]):continue
			var hit:=Geometry2D.get_closest_point_to_segment(at,camera.unproject_position(points[i]),camera.unproject_position(points[i+1]))
			var gap:=at.distance_to(hit)
			if gap<closest:closest=gap;result=str(joint.a)
	return result

signal rope_selected(id: String)

func _rope_click(at: Vector2) -> void:
	var ray:=_ray(at)
	var hit:=P.ray_hit(ray[0],ray[1],blueprint.parts)
	if hit.is_empty():
		var id:=_rope_at(at)
		if not id.is_empty():
			individual_selection=true;selection=[id];rope_selected.emit(id)
		return
	var part: Variant=_part(hit.id)
	if rope_origin.is_empty():
		if part.type!="attachment_hook":feedback.emit("Start by clicking an attachment hook.");return
		rope_origin=str(part.id);rope_guides.clear();feedback.emit("Click pulleys to route the rope, then click its final hook.")
	elif part.type=="pulley":
		if part.id not in rope_guides and rope_guides.size()<RopeRoute.MAX_GUIDES:rope_guides.append(str(part.id))
	elif part.type=="attachment_hook" and part.id!=rope_origin:
		var candidate:=blueprint.duplicate(true)
		if not candidate.has("joints"):candidate.joints=[]
		if candidate.joints.any(func(j):return j.a==rope_origin and j.kind=="rope"):
			feedback.emit("This origin already has a rope. Choose another hook.");return
		candidate.joints.append({"a":rope_origin,"b":part.id,"kind":"rope"})
		for id in rope_guides:candidate.joints.append({"a":rope_origin,"b":id,"kind":"rope_guide"})
		var route:=RopeRoute.blueprint_route(candidate,rope_origin,str(part.id))
		if route.is_empty():feedback.emit("These pulleys cannot form a valid rope route.");return
		for p in candidate.parts:
			if p.id==rope_origin:p.parameters.link_length=maxf(float(p.parameters.link_length),float(route.length))
		var error:=Mechanics.joint_error(candidate)
		if not error.is_empty():feedback.emit(error);return
		var origin:=rope_origin
		rope_origin="";rope_guides.clear()
		committed.emit(candidate)
		individual_selection=true;selection=[origin];rope_selected.emit(origin)
		feedback.emit("Rope attached. Select its span to edit length.")
	overlay.queue_redraw()

func _draw_rope_overlay() -> void:
	if tool!="rope" or workspace=="simulate":return
	for part in blueprint.parts:
		if part.type not in ["attachment_hook","pulley"] or camera.is_position_behind(P.center(part)):continue
		if rope_origin.is_empty() and part.type!="attachment_hook":continue
		var point:=camera.unproject_position(P.center(part))
		overlay.draw_arc(point,9.0,0.0,TAU,20,Color("e0b77d"),2.0,true)
	var last:=Vector2.ZERO
	var started:=false
	for id in [rope_origin]+rope_guides:
		var part: Variant=_part(id)
		if part==null or camera.is_position_behind(P.center(part)):continue
		var pos:=camera.unproject_position(P.center(part))
		if started:overlay.draw_line(last,pos,Color("d9bd8c"),2.0,true)
		overlay.draw_circle(pos,6.0,Color("d9bd8c"))
		last=pos;started=true
	if started:overlay.draw_line(last,get_local_mouse_position(),Color("d9bd8c"),2.0,true)
