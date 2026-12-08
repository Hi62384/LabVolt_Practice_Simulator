extends Control
## One persistent camera, render target and scene per open editor. Geometry
## previews are transient; only a confirmed valid proposal changes a blueprint.
const P=preload("res://scripts/campus/facilities/circuit_studio/precision_model.gd")
const M=preload("res://scripts/campus/facilities/circuit_studio/precision_materials.gd")
signal selection_changed(ids: Array)
signal committed(candidate: Dictionary)
signal feedback(message: String)
var blueprint: Dictionary={}
var selection: Array=[]
var drag_offset:=Vector3.ZERO
var thumbnail_mode:=false
var inspection_only:=false
var auto_fit:=true
var tool:="select"
var material_id:="softwood"
var snap_enabled:=true
var snap_step:=.01
var angle_step:=0.0
var local_axes:=true
var locked:=false
var viewport: SubViewport
var camera: Camera3D
var scene: Node3D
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
var handle: Dictionary={}
var start: Dictionary={}
var proposed: Dictionary={}
var proposal_error:=""
var ghost: Dictionary={}
var disconnected: Array=[]
var proposal_dirty:=false

func _ready() -> void:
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
	overlay.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(overlay)
	overlay.draw.connect(_draw_overlay)
	resized.connect(func():overlay.queue_redraw())
	mouse_exited.connect(func():
		if not pressed:
			ghost.clear()
			overlay.queue_redraw())
	disconnected=P.unanchored(blueprint) if not blueprint.get("parts",[]).is_empty() else []
	_sync_nodes(blueprint.get("parts",[]))
	if auto_fit:fit_view()
	else:_camera_update()
	if thumbnail_mode:viewport.set_deferred("render_target_update_mode",SubViewport.UPDATE_ONCE)

func set_blueprint(value: Dictionary) -> void:
	blueprint=value.duplicate(true)
	disconnected=P.unanchored(blueprint) if not blueprint.get("parts",[]).is_empty() else []
	selection=selection.filter(func(id):return _part(id)!=null)
	if is_instance_valid(scene):
		_sync_nodes(blueprint.get("parts",[]))
		overlay.queue_redraw()

func set_selection(ids: Array) -> void:
	selection=ids.duplicate()
	if is_instance_valid(overlay):overlay.queue_redraw()

func _part(id: String,source: Dictionary={}) -> Variant:
	var data:=blueprint if source.is_empty() else source
	for part in data.get("parts",[]):
		if part.id==id:return part
	return null

func _sync_nodes(parts: Array) -> void:
	var retained: Dictionary={}
	for part in parts:
		var id: String=part.id
		retained[id]=true
		var node: MeshInstance3D=nodes.get(id)
		if not is_instance_valid(node):
			node=MeshInstance3D.new()
			node.mesh=BoxMesh.new()
			node.material_override=StandardMaterial3D.new()
			scene.add_child(node)
			nodes[id]=node
		var mesh:=node.mesh as BoxMesh
		var dimensions:=P.dimensions(part)
		if mesh.size!=dimensions:mesh.size=dimensions
		var pose:=P.pose(part)
		if node.transform!=pose:node.transform=pose
		var surface:=node.material_override as StandardMaterial3D
		var info:=M.info(part.material)
		var color:=Color(str(info.color))
		if surface.albedo_color!=color:surface.albedo_color=color
		surface.metallic=.65 if info.category=="Metals" else .0
		surface.roughness=.45 if info.category=="Metals" else .85
	for id in nodes.keys():
		if not retained.has(id):
			var node: Node3D=nodes[id]
			scene.remove_child(node)
			node.queue_free()
			nodes.erase(id)

func fit_view(only_selection:=false) -> void:
	var first:=true
	var bounds:=AABB(Vector3(-.15,0,-.15),Vector3(.3,.3,.3))
	for part in blueprint.get("parts",[]):
		if only_selection and part.id not in selection:continue
		var box:=P.world_bounds(part)
		bounds=box if first else bounds.merge(box)
		first=false
	focus=bounds.get_center()
	distance=clampf(bounds.size.length()*1.85,.003,180.0)
	_camera_update()

func _camera_update() -> void:
	if not is_instance_valid(camera):return
	camera.position=focus+Vector3(cos(pitch)*sin(yaw),sin(pitch),cos(pitch)*cos(yaw))*distance
	camera.look_at(focus)
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL if orthographic else Camera3D.PROJECTION_PERSPECTIVE
	if orthographic:camera.size=distance
	_update_grid()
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

func _scale_handles() -> Array:
	var result: Array=[]
	if selection.size()!=1:return result
	var part: Variant=_part(selection[0])
	if part==null:return result
	var pivot:=P.center(part)
	var basis:=P.orientation(part)
	for axis in 3:
		for sign_value in [-1,1]:
			var world:=pivot+basis[axis]*P.dimensions(part)[axis]*.5*float(sign_value)
			if camera.is_position_behind(world):continue
			var at:=camera.unproject_position(world)
			# Keep opposing handles accessible even in nearly axial views.
			var center_screen:=camera.unproject_position(pivot)
			if at.distance_to(center_screen)<12.0:at=center_screen+Vector2(10.0+axis*7.0,12.0*sign_value)
			result.append({"kind":"scale","axis":axis,"positive":sign_value>0,"at":at,"world":world})
	return result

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
	if not dragging:
		for id in disconnected:
			if id not in selection:
				var floating: Variant=_part(id)
				if floating!=null:_draw_box(floating,Color("d9a65d"))
	var source:=proposed if dragging and not proposed.is_empty() else blueprint
	for id in selection:
		var part: Variant=_part(id,source)
		if part!=null:_draw_box(part,Color("fa6b65") if dragging and not proposal_error.is_empty() else Color("61e0d1"))
	if not ghost.is_empty():_draw_box(ghost,Color("ef6b63") if not proposal_error.is_empty() else Color("63e4d2"))
	if tool!="select" or selection.is_empty() or dragging:return
	var colors: Array[Color]=[Color("f16d72"),Color("78d884"),Color("77aaff")]
	for axis in 3:
		var points:=_ring_points(axis)
		if points.size()>1:overlay.draw_polyline(points,colors[axis],2.0,true)
	for item in _scale_handles():
		overlay.draw_rect(Rect2(item.at-Vector2(5,5),Vector2(10,10)),Color("192b38"))
		overlay.draw_rect(Rect2(item.at-Vector2(4,4),Vector2(8,8)),colors[int(item.axis)])
	# Small world-axis indicator, independent of object visibility.
	var axis_origin:=Vector2(35,size.y-35)
	for i in 3:
		var projected:=Vector2(camera.basis.x.dot(P.AXES[i]),-camera.basis.y.dot(P.AXES[i]))
		overlay.draw_line(axis_origin,axis_origin+projected*24.0,colors[i],2.0,true)

func _handle_at(at: Vector2) -> Dictionary:
	if selection.is_empty() or tool!="select":return {}
	var closest:=9.0
	var result: Dictionary={}
	for item in _scale_handles():
		var gap: float=at.distance_to(item.at)
		if gap<closest:result=item;closest=gap
	if not result.is_empty():return result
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
	return P.placement(ray[0],ray[1],prototype,blueprint.parts,snap_step if snap_enabled else 0.0,excluded,align)

func _placement_preview(at: Vector2) -> void:
	# The temporary ID is not written to disk; the final click gets a fresh ID.
	var prototype:=P.block(material_id,Vector3.ZERO,Vector3(.3,.3,.3),"part:000000000000000000000000")
	ghost=_placement(at,prototype)
	if ghost.is_empty():proposal_error="No construction surface";overlay.queue_redraw();return
	var parts: Array=blueprint.parts.duplicate()
	parts.append(ghost)
	proposal_error=P.geometry_error(parts,[ghost.id])
	feedback.emit("Place block" if proposal_error.is_empty() else proposal_error)
	overlay.queue_redraw()

func _replace(source: Dictionary,changed: Dictionary) -> void:
	for i in source.parts.size():
		if source.parts[i].id==changed.id:
			source.parts[i]=changed
			return

func _drag_proposal(at: Vector2,shift: bool) -> void:
	if selection.is_empty():return
	var candidate:=start.duplicate(true)
	var pivot:=_pivot(start)
	var axis:=int(handle.get("axis",0))
	var kind:=str(handle.get("kind","move"))
	if kind=="scale":
		var part: Variant=_part(selection[0],start)
		var direction:=P.orientation(part)[axis]*(1.0 if handle.positive else -1.0)
		var reference:=maxf(distance*.1,.0001)
		var projected:=camera.unproject_position(pivot+direction*reference)-camera.unproject_position(pivot)
		var travel:=0.0
		if projected.length()>1.0:travel=(at-press_at).dot(projected.normalized())*reference/projected.length()
		else:travel=(press_at.y-at.y)*distance/maxf(size.y,1.0)
		if snap_enabled:travel=snappedf(travel,snap_step)
		_replace(candidate,P.face_resize(part,axis,bool(handle.positive),travel,shift))
	elif kind=="rotate":
		var normal:=_axes(start)[axis]
		var ray0:=_ray(press_at)
		var ray1:=_ray(at)
		var plane:=Plane(normal,normal.dot(pivot))
		var hit0: Variant=plane.intersects_ray(ray0[0],ray0[1])
		var hit1: Variant=plane.intersects_ray(ray1[0],ray1[1])
		var angle: float=(at.x-press_at.x)*.012
		if hit0!=null and hit1!=null:
			var u: Vector3=(hit0-pivot).normalized()
			var v: Vector3=(hit1-pivot).normalized()
			if u.length_squared()>.5 and v.length_squared()>.5:angle=atan2(normal.dot(u.cross(v)),u.dot(v))
		if angle_step>0:angle=snappedf(angle,deg_to_rad(angle_step))
		var rotation:=Basis(normal,angle)
		for id in selection:
			var part: Dictionary=_part(id,start).duplicate(true)
			part.position=P.encode(pivot+rotation*(P.center(part)-pivot))
			part.rotation=P.encode((rotation*P.orientation(part)).get_euler()*180.0/PI)
			_replace(candidate,part)
	else:
		var anchor: Dictionary=_part(selection[0],start)
		var ray:=_ray(at)
		var hit:=P.ray_hit(ray[0],ray[1],start.parts,selection)
		var normal:=Vector3.UP
		var point:=Vector3.ZERO
		if hit.is_empty():
			var on_floor: Variant=Plane(Vector3.UP,0.0).intersects_ray(ray[0],ray[1])
			if on_floor==null:return
			point=P.snap_point(on_floor,snap_step if snap_enabled else 0.0)
			point.y=0.0
		else:
			point=hit.point
			normal=hit.normal
		# Support the entire group, not merely the clicked member.
		var support:=0.0
		for id in selection:
			var part: Dictionary=_part(id,start)
			support=maxf(support,P.support(P.orientation(part),P.dimensions(part)*.5,normal)-(P.center(part)-P.center(anchor)).dot(normal))
		var tangent:=drag_offset-normal*drag_offset.dot(normal)
		var target:=point-tangent
		if hit.is_empty():target=P.snap_point(target,snap_step if snap_enabled else 0.0);target.y=0.0
		var delta:=target+normal*support-P.center(anchor)
		for id in selection:
			var part: Dictionary=_part(id,start).duplicate(true)
			part.position=P.encode(P.center(part)+delta)
			_replace(candidate,part)
	proposal_error=P.geometry_error(candidate.parts,selection)
	proposed=candidate
	proposal_dirty=proposed!=start
	_sync_nodes(proposed.parts)
	feedback.emit("Release to confirm · Right click to cancel" if proposal_error.is_empty() else proposal_error)
	overlay.queue_redraw()

func cancel_action() -> bool:
	if not pressed and not dragging and ghost.is_empty():return false
	pressed=false
	dragging=false
	proposal_dirty=false
	start.clear()
	proposed.clear()
	handle.clear()
	ghost.clear()
	proposal_error=""
	_sync_nodes(blueprint.parts)
	overlay.queue_redraw()
	feedback.emit("Canceled")
	return true

func _gui_input(event: InputEvent) -> void:
	if thumbnail_mode or locked:return
	if event is InputEventMouseButton:
		match event.button_index:
			MOUSE_BUTTON_RIGHT:
				if event.pressed and (pressed or dragging) and cancel_action():accept_event();return
				if event.pressed:ghost.clear();overlay.queue_redraw()
				orbiting=event.pressed
			MOUSE_BUTTON_MIDDLE:panning=event.pressed
			MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN:
				if event.pressed:
					distance=clampf(distance*(.88 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.14),.003,180.0)
					_camera_update()
			MOUSE_BUTTON_LEFT:
				if inspection_only:accept_event();return
				if event.pressed:
					grab_focus()
					if tool=="place":
						_placement_preview(event.position)
						if not ghost.is_empty() and proposal_error.is_empty():
							var candidate:=blueprint.duplicate(true)
							var part:=ghost.duplicate(true)
							part.id=P.new_id()
							candidate.parts.append(part)
							ghost.clear()
							committed.emit(P.with_contacts(candidate))
						accept_event();return
					handle=_handle_at(event.position)
					if handle.is_empty():
						var ray:=_ray(event.position)
						var hit:=P.ray_hit(ray[0],ray[1],blueprint.parts)
						if hit.is_empty():selection.clear()
						elif event.shift_pressed:
							if hit.id in selection:
								var remove:=P.expand_rigid(blueprint,[hit.id])
								selection=selection.filter(func(id):return id not in remove)
							else:selection.append(hit.id)
						elif hit.id not in selection:selection=[hit.id]
						selection=P.expand_rigid(blueprint,selection)
						selection_changed.emit(selection.duplicate())
						if not hit.is_empty() and not selection.is_empty():drag_offset=hit.point-P.center(_part(selection[0]))
						else:drag_offset=Vector3.ZERO
					overlay.queue_redraw()
					if selection.is_empty():accept_event();return
					pressed=true
					press_at=event.position
					start=blueprint.duplicate(true)
				elif pressed:
					var commit: Dictionary={}
					if dragging and proposal_dirty and proposal_error.is_empty():commit=P.with_contacts(proposed)
					cancel_action()
					if not commit.is_empty():committed.emit(commit)
			_:return
		accept_event()
	elif event is InputEventMouseMotion:
		if orbiting:
			yaw-=event.relative.x*.009
			pitch=clampf(pitch+event.relative.y*.009,-1.45,1.45)
			_camera_update()
		elif panning:
			focus-=camera.basis.x*event.relative.x*distance*.002
			focus+=camera.basis.y*event.relative.y*distance*.002
			_camera_update()
		elif pressed:
			if dragging or press_at.distance_to(event.position)>5.0:
				dragging=true
				_drag_proposal(event.position,event.shift_pressed)
		elif tool=="place" and not inspection_only:_placement_preview(event.position)
		accept_event()
