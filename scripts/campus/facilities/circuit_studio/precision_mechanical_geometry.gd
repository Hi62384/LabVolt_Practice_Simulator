extends RefCounted
## Cached, dimensionally coherent mechanical meshes. Local Y is the shaft axis.
## Bodies and moving shafts are separate nodes so a motor housing never spins.
const Mechanics=preload("res://scripts/campus/facilities/circuit_studio/precision_mechanics.gd")
const Materials=preload("res://scripts/campus/facilities/circuit_studio/precision_materials.gd")
const Subparts=preload("res://scripts/campus/facilities/circuit_studio/precision_subparts.gd")
static var _cache: Dictionary={}
static var _cache_order: Array=[]
const CACHE_LIMIT:=256

static func _mat(color: Color,metallic: float=0.6) -> StandardMaterial3D:
	var material:=StandardMaterial3D.new()
	material.albedo_color=color
	material.metallic=metallic
	material.roughness=0.45 if metallic>0.0 else 0.75
	return material

static func _body_material(part: Dictionary) -> StandardMaterial3D:
	return Materials.surface(str(part.get("material","steel")))

static func _add(parent: Node3D,geometry: Mesh,material: Material,at: Vector3=Vector3.ZERO,label: String="Body") -> MeshInstance3D:
	var node:=MeshInstance3D.new()
	node.name=label
	node.mesh=geometry
	node.material_override=material
	node.position=at
	parent.add_child(node)
	return node

static func _cylinder(radius: float,length: float,top_radius: float=-1.0) -> CylinderMesh:
	var cylinder:=CylinderMesh.new()
	cylinder.top_radius=radius if top_radius<0.0 else top_radius
	cylinder.bottom_radius=radius
	cylinder.height=length
	cylinder.radial_segments=32
	return cylinder

static func _box(size: Vector3) -> BoxMesh:
	var box:=BoxMesh.new()
	box.size=size
	return box

static func _triangle(surface: SurfaceTool,a: Vector3,b: Vector3,c: Vector3) -> void:
	if (b-a).cross(c-a).length_squared()<=1e-30:return
	surface.add_vertex(a);surface.add_vertex(b);surface.add_vertex(c)

static func _quad(surface: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,d: Vector3) -> void:
	_triangle(surface,a,b,c);_triangle(surface,a,c,d)

static func _point(radius: float,angle: float,y: float) -> Vector3:
	return Vector3(cos(angle)*radius,y,sin(angle)*radius)

static func _profile(part: Dictionary) -> Array:
	var p: Dictionary=part.parameters
	var teeth:=int(p.teeth)
	var radius:=Mechanics.pitch_radius(part)
	var module:=float(p.module)
	var pressure:=deg_to_rad(float(p.pressure_angle))
	var base_radius:=radius*cos(pressure)
	var internal: bool=part.type=="internal_gear"
	var root:=radius+1.25*module if internal else maxf(float(p.bore)+module*0.2,radius-1.25*module)
	var tip:=radius-module if internal else radius+module
	var angular_pitch:=TAU/float(teeth)
	var half_tooth:=PI/(2.0*float(teeth))
	var involute_pitch:=tan(pressure)-pressure
	var result: Array=[]
	for tooth in teeth:
		var center:=float(tooth)*angular_pitch
		result.append(Vector2(root,center-angular_pitch*0.5))
		if internal:
			# Internal teeth have inverse flank slope and point into the bore.
			result.append(Vector2(root,center-half_tooth*1.4))
			result.append(Vector2(tip,center-half_tooth*0.65))
			result.append(Vector2(tip,center+half_tooth*0.65))
			result.append(Vector2(root,center+half_tooth*1.4))
		else:
			var flank: Array=[]
			for fraction in [0.0,0.35,0.7,1.0]:
				var distance:=lerpf(maxf(root,base_radius),tip,float(fraction))
				var alpha:=acos(clampf(base_radius/distance,0.0,1.0))
				var angle:=half_tooth+involute_pitch-(tan(alpha)-alpha)
				flank.append(Vector2(distance,maxf(0.001,angle)))
			result.append(Vector2(root,center-float(flank[0].y)))
			for pair in flank:result.append(Vector2(pair.x,center-pair.y))
			for j in range(flank.size()-1,-1,-1):result.append(Vector2(flank[j].x,center+flank[j].y))
			result.append(Vector2(root,center+float(flank[0].y)))
	return result

static func _gear_mesh(part: Dictionary) -> ArrayMesh:
	var p: Dictionary=part.parameters
	var internal: bool=part.type=="internal_gear"
	var profile:=_profile(part)
	var half:=float(p.face_width)*0.5
	var twist:=0.0
	if part.type=="helical_gear":twist=tan(deg_to_rad(float(p.helix_angle)))*float(p.face_width)/Mechanics.pitch_radius(part)*float(p.handedness)
	var taper:=1.0
	if part.type=="bevel_gear":
		var cone_distance:=Mechanics.pitch_radius(part)/sin(deg_to_rad(float(p.cone_angle)))
		taper=maxf(0.2,1.0-float(p.face_width)/cone_distance)
	var bore:=float(p.bore)
	var outer:=Mechanics.pitch_radius(part)+2.5*float(p.module)
	var surface:=SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_smooth_group(-1)
	for i in profile.size():
		var j: int=(i+1)%profile.size()
		var current: Vector2=profile[i]
		var following: Vector2=profile[j]
		var a:=_point(current.x,current.y-twist*0.5,-half)
		var b:=_point(following.x,following.y-twist*0.5,-half)
		var c:=_point(following.x*taper,following.y+twist*0.5,half)
		var d:=_point(current.x*taper,current.y+twist*0.5,half)
		var ai:=_point(outer if internal else bore,current.y-twist*0.5,-half)
		var bi:=_point(outer if internal else bore,following.y-twist*0.5,-half)
		var ci:=_point(outer if internal else bore,following.y+twist*0.5,half)
		var di:=_point(outer if internal else bore,current.y+twist*0.5,half)
		if internal:
			_quad(surface,d,c,b,a)
			_quad(surface,ai,bi,ci,di)
			_quad(surface,a,b,bi,ai)
			_quad(surface,di,ci,c,d)
		else:
			_quad(surface,a,b,c,d)
			_quad(surface,di,ci,bi,ai)
			_quad(surface,ai,bi,b,a)
			_quad(surface,d,c,ci,di)
	surface.generate_normals()
	return surface.commit()

static func _ring_mesh(radius: float,bore: float,length: float) -> ArrayMesh:
	var surface:=SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half:=length*0.5
	for i in 64:
		var angle:=TAU*float(i)/64.0
		var next:=TAU*float(i+1)/64.0
		var a:=_point(radius,angle,-half)
		var b:=_point(radius,next,-half)
		var c:=_point(radius,next,half)
		var d:=_point(radius,angle,half)
		var ai:=_point(bore,angle,-half)
		var bi:=_point(bore,next,-half)
		var ci:=_point(bore,next,half)
		var di:=_point(bore,angle,half)
		_quad(surface,a,b,c,d)
		_quad(surface,di,ci,bi,ai)
		_quad(surface,ai,bi,b,a)
		_quad(surface,d,c,ci,di)
	surface.generate_normals()
	return surface.commit()

static func _worm_mesh(part: Dictionary) -> ArrayMesh:
	var p: Dictionary=part.parameters
	var surface:=SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var root:=float(p.pitch_diameter)*0.5-float(p.module)
	var tip:=float(p.pitch_diameter)*0.5+float(p.module)
	var lead:=PI*float(p.module)*float(p.starts)
	var turns:=float(p.length)/lead
	var steps:=clampi(ceili(turns*48.0),48,1024)
	var half:=float(p.length)*0.5
	var flank:=PI*float(p.module)*0.23
	for start in int(p.starts):
		for i in steps:
			var fraction:=float(i)/float(steps)
			var next:=float(i+1)/float(steps)
			var a:=fraction*turns*TAU*float(p.handedness)+TAU*float(start)/float(p.starts)
			var b:=next*turns*TAU*float(p.handedness)+TAU*float(start)/float(p.starts)
			var y:=lerpf(-half,half,fraction)
			var z:=lerpf(-half,half,next)
			_quad(surface,_point(root,a,maxf(-half,y-flank)),_point(root,b,maxf(-half,z-flank)),_point(tip,b,z),_point(tip,a,y))
			_quad(surface,_point(tip,a,y),_point(tip,b,z),_point(root,b,minf(half,z+flank)),_point(root,a,minf(half,y+flank)))
	surface.generate_normals()
	return surface.commit()

static func _rack_mesh(part: Dictionary) -> ArrayMesh:
	var p: Dictionary=part.parameters
	var pitch:=PI*float(p.module)
	var length:=pitch*float(p.teeth)
	var half_z:=float(p.face_width)*0.5
	var bottom:=-(float(p.height)+2.0*float(p.module))*0.5
	var root:=bottom+float(p.height)
	var tip:=root+2.0*float(p.module)
	var surface:=SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Extrude one rectangular backing and each convex tooth independently.
	# Linear in the tooth count; no non-convex polygon triangulation.
	_rack_prism(surface,[Vector2(-length*.5,bottom),Vector2(-length*.5,root),Vector2(length*.5,root),Vector2(length*.5,bottom)],half_z)
	for i in int(p.teeth):
		var x:=-length*.5+float(i)*pitch
		_rack_prism(surface,[Vector2(x+pitch*.15,root),Vector2(x+pitch*.38,tip),Vector2(x+pitch*.62,tip),Vector2(x+pitch*.85,root)],half_z)
	surface.generate_normals()
	return surface.commit()

static func _rack_prism(surface: SurfaceTool,profile: Array,half_z: float) -> void:
	for i in 4:
		var a: Vector2=profile[i]
		var b: Vector2=profile[(i+1)%4]
		_quad(surface,Vector3(a.x,a.y,-half_z),Vector3(b.x,b.y,-half_z),Vector3(b.x,b.y,half_z),Vector3(a.x,a.y,half_z))
	for i in [1,2]:
		var a: Vector2=profile[0]
		var b: Vector2=profile[i]
		var c: Vector2=profile[i+1]
		_triangle(surface,Vector3(a.x,a.y,-half_z),Vector3(c.x,c.y,-half_z),Vector3(b.x,b.y,-half_z))
		_triangle(surface,Vector3(a.x,a.y,half_z),Vector3(b.x,b.y,half_z),Vector3(c.x,c.y,half_z))

## Face teeth project axially from a circular backing ring. The pitch
## track lies half-way through the tooth height, in the disc plane.
static func _face_gear_mesh(part: Dictionary) -> ArrayMesh:
	var p: Dictionary=part.parameters
	var radius:=Mechanics.pitch_radius(part)
	var module:=float(p.module)
	var half:=float(p.face_width)*.5+module
	var inner:=maxf(float(p.bore)+module*.1,radius-module*1.5)
	var outer:=radius+module
	var root_y:=half-2.0*module
	var tip_y:=half
	var surface:=SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_smooth_group(-1)
	var slices:=maxi(48,int(p.teeth)*4)
	for i in slices:
		var angle:=TAU*float(i)/float(slices)
		var next:=TAU*float(i+1)/float(slices)
		var a:=_point(outer,angle,-half);var b:=_point(outer,next,-half)
		var c:=_point(outer,next,root_y);var d:=_point(outer,angle,root_y)
		var ai:=_point(float(p.bore),angle,-half);var bi:=_point(float(p.bore),next,-half)
		var ci:=_point(float(p.bore),next,root_y);var di:=_point(float(p.bore),angle,root_y)
		_quad(surface,a,b,c,d);_quad(surface,di,ci,bi,ai)
		_quad(surface,ai,bi,b,a);_quad(surface,d,c,ci,di)
	for tooth in int(p.teeth):
		var angle:=TAU*float(tooth)/float(p.teeth)
		var width:=PI/float(p.teeth)
		var a:=_point(inner,angle-width*.66,root_y);var b:=_point(outer,angle-width*.66,root_y)
		var c:=_point(outer,angle+width*.66,root_y);var d:=_point(inner,angle+width*.66,root_y)
		var at:=_point(inner,angle-width*.32,tip_y);var bt:=_point(outer,angle-width*.32,tip_y)
		var ct:=_point(outer,angle+width*.32,tip_y);var dt:=_point(inner,angle+width*.32,tip_y)
		_quad(surface,a,b,bt,at);_quad(surface,b,c,ct,bt)
		_quad(surface,c,d,dt,ct);_quad(surface,d,a,at,dt)
		_quad(surface,at,bt,ct,dt)
	surface.generate_normals()
	return surface.commit()

static func mesh(part: Dictionary) -> Mesh:
	var geometry: Dictionary={}
	for field in ["width","height","depth","module","teeth","face_width","pressure_angle","helix_angle","handedness","cone_angle","bore","radius","length","starts","pitch_diameter"]:
		if part.parameters.has(field):geometry[field]=part.parameters[field]
	var key:=str(part.type)+JSON.stringify(geometry)
	if _cache.has(key):return _cache[key]
	var p: Dictionary=part.parameters
	var generated: Mesh
	match str(part.type):
		"physical_input":
			var box:=BoxMesh.new();box.size=Vector3(float(p.width),float(p.height),float(p.depth));generated=box
		"spur_gear","helical_gear","bevel_gear","worm_wheel","internal_gear":generated=_gear_mesh(part)
		"rack":generated=_rack_mesh(part)
		"face_gear":generated=_face_gear_mesh(part)
		"worm":generated=_worm_mesh(part)
		_:generated=_ring_mesh(float(p.get("radius",0.01)),float(p.get("bore",0.0)),float(p.get("length",0.03)))
	_cache[key]=generated
	_cache_order.append(key)
	if _cache_order.size()>CACHE_LIMIT:_cache.erase(_cache_order.pop_front())
	return generated

static func art(part: Dictionary) -> Node3D:
	return build(part)

static func build(part: Dictionary) -> Node3D:
	if Subparts.enabled(part):return _build_subparts(part)
	var root:=Node3D.new()
	root.name="Mechanism"
	var p: Dictionary=part.parameters
	var metal:=_body_material(part)
	var steel:=_mat(Color("c9d4da"),0.85)
	var dark:=_mat(Color("304855"),0.4)
	var copper:=_mat(Color("c87946"),0.75)
	var kind:=str(part.type)
	var rotor:=Node3D.new()
	rotor.name="Rotor"
	root.add_child(rotor)
	match kind:
		"physical_input":
			var marker:=_mat(Color(.15,.85,.85,.30),0.0)
			marker.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
			marker.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
			_add(root,mesh(part),marker,Vector3.ZERO,"Manual grab volume")
		"attachment_hook":
			# Tubular bail with a real opening and mounting feet.
			var r:=float(p.radius)
			var l:=float(p.length)
			var tube:=maxf(.0005,minf(r*.18,l*.13))
			var half_span:=maxf(tube,r-tube)
			var center_y:=-l*.5+tube
			var rise:=maxf(tube,l-2.0*tube)
			var curve:=SurfaceTool.new()
			curve.begin(Mesh.PRIMITIVE_TRIANGLES)
			for i in 24:
				var a:=PI*float(i)/24.0
				var b:=PI*float(i+1)/24.0
				var ca:=Vector3(cos(a)*half_span,center_y+sin(a)*rise,0)
				var cb:=Vector3(cos(b)*half_span,center_y+sin(b)*rise,0)
				var na:=Vector3(cos(a)/half_span,sin(a)/rise,0).normalized()
				var nb:=Vector3(cos(b)/half_span,sin(b)/rise,0).normalized()
				for j in 12:
					var u:=TAU*float(j)/12.0
					var v:=TAU*float(j+1)/12.0
					_quad(curve,ca+tube*(na*cos(u)+Vector3.BACK*sin(u)),ca+tube*(na*cos(v)+Vector3.BACK*sin(v)),cb+tube*(nb*cos(v)+Vector3.BACK*sin(v)),cb+tube*(nb*cos(u)+Vector3.BACK*sin(u)))
			curve.generate_normals()
			_add(root,curve.commit(),steel,Vector3.ZERO,"Hook arch")
			for side in [-1.0,1.0]:
				_add(root,_ring_mesh(tube*1.4,0,tube*.65),steel,Vector3(side*half_span,-l*.5+tube*.325,0),"Mount foot")
		"crankshaft":
			var radius:=float(p.radius);var length:=float(p.length)
			_add(root,_ring_mesh(radius,float(p.bore),length*.6),metal,Vector3(0,-length*.2,0),"Crank web")
			_add(root,_cylinder(radius*.13,length*.4),steel,Basis(Vector3.UP,deg_to_rad(float(p.get("crank_phase",0.0))))*Vector3(float(p.crank_throw),length*.30,0),"Eccentric pin")
		"pulley":
			var radius:=float(p.radius);var length:=float(p.length)
			_add(root,_ring_mesh(radius*.84,float(p.bore),length*.64),metal)
			for sign_value in [-1.0,1.0]:
				_add(root,_ring_mesh(radius,float(p.bore),length*.18),steel,Vector3(0,sign_value*length*.41,0),"Flange")
		"sprocket":
			var radius:=float(p.radius);var length:=float(p.length);var teeth:=int(p.teeth)
			_add(root,_ring_mesh(radius*.94,float(p.bore),length),metal)
			for i in teeth:
				var angle:=TAU*float(i)/teeth
				var tooth:=_add(root,_box(Vector3(radius*.18,length*.7,radius*.9*TAU/teeth*.42)),steel,_point(radius*.91,angle,0),"Tooth")
				tooth.rotation.y=-angle
		"fluid_turbine":
			var radius:=float(p.radius);var length:=float(p.length);var shaft_length:=float(p.shaft_length)
			var center:=-shaft_length*.5
			_add(root,_cylinder(radius,length),metal,Vector3(0,center,0),"Pressure casing")
			_add(root,_cylinder(radius,length*.12),dark,Vector3(0,center+length*.44,0),"End cover")
			_add(rotor,_cylinder(float(p.shaft_radius),shaft_length),steel,Vector3(0,length*.5,0),"Output shaft")
			for i in 8:
				var angle:=TAU*float(i)/8.0
				var fin:=_add(rotor,_box(Vector3(radius*.48,length*.05,radius*.09)),steel,_point(radius*.46,angle,center+length*.5),"Impeller")
				fin.rotation.y=-angle
			for side in [-1.0,1.0]:
				var port:=_add(root,_cylinder(radius*.22,radius*.12),dark,Vector3(side*radius*.94,center,0),"Flow port")
				port.rotation.z=PI*.5
		"dc_motor","generator":
			var center:=-float(p.shaft_length)*0.5
			_add(root,_cylinder(float(p.radius),float(p.length)),metal,Vector3(0,center,0))
			_add(root,_cylinder(float(p.radius),float(p.length)*0.1),dark,Vector3(0,center-float(p.length)*0.45,0),"EndCap")
			_add(root,_cylinder(float(p.radius)*.96,float(p.length)*.07),steel,Vector3(0,center+float(p.length)*.455,0),"FrontCap")
			_add(root,_cylinder(minf(float(p.radius)*.4,float(p.shaft_radius)*2.0),float(p.length)*.04),dark,Vector3(0,center+float(p.length)*.48,0),"BearingHousing")
			_add(rotor,_cylinder(float(p.shaft_radius),float(p.shaft_length)),steel,Vector3(0,float(p.length)*0.5,0),"OutputShaft")
			_add(rotor,_box(Vector3(float(p.shaft_radius)*0.8,float(p.shaft_length)*0.65,float(p.shaft_radius)*0.4)),dark,Vector3(float(p.shaft_radius)*0.58,float(p.length)*0.5,0),"ShaftKey")
		"servo":
			_add(root,_box(Vector3(float(p.radius)*2.0,float(p.length),float(p.radius)*1.5)),_mat(Color("366d90"),0.05),Vector3(0,-float(p.shaft_length)*0.5,0))
			for side in [-1.0,1.0]:
				_add(root,_box(Vector3(float(p.radius)*.18,float(p.length)*.84,float(p.radius)*1.35)),dark,Vector3(side*float(p.radius)*.84,-float(p.shaft_length)*.5,0),"HousingSeam")
			_add(rotor,_cylinder(float(p.shaft_radius),float(p.shaft_length)),steel,Vector3(0,float(p.length)*0.5,0),"OutputShaft")
			_add(rotor,_box(Vector3(float(p.radius)*1.8,float(p.shaft_length)*0.25,float(p.radius)*0.3)),_mat(Color("e4ecee"),0.05),Vector3(0,float(p.length)*0.5,0),"ServoHorn")
		"hinge":
			_add(root,_ring_mesh(float(p.radius),float(p.radius)*0.56,float(p.length)*0.25),dark,Vector3(0,-float(p.length)*0.375,0),"MountLower")
			_add(root,_ring_mesh(float(p.radius),float(p.radius)*0.56,float(p.length)*0.13),dark,Vector3(0,float(p.length)*0.315,0),"MountUpper")
			_add(rotor,_cylinder(float(p.radius)*0.55,float(p.length)),steel,Vector3.ZERO,"Spindle")
			_add(rotor,_ring_mesh(float(p.radius),float(p.radius)*0.55,float(p.length)*0.46),metal,Vector3.ZERO,"MovingSleeve")
		"linear_rail":
			_add(root,_cylinder(float(p.radius),float(p.length)),steel)
		"linear_carriage":
			_add(root,_ring_mesh(float(p.radius),float(p.bore),float(p.length)),metal)
			for side in [-1.0,1.0]:
				_add(root,_ring_mesh(float(p.radius)*1.0,float(p.bore),float(p.length)*.07),dark,Vector3(0,side*float(p.length)*.465,0),"End seal")
		"bearing":
			_add(root,mesh(part),dark)
			_add(rotor,_ring_mesh(minf(float(p.radius),float(p.bore)*1.22),float(p.bore),float(p.length)),steel,Vector3.ZERO,"InnerRace")
			for i in 10:
				var sphere:=SphereMesh.new()
				sphere.radius=minf((float(p.radius)-float(p.bore))*0.22,float(p.length)*.45)
				sphere.height=sphere.radius*2.0
				_add(root,sphere,steel,_point(lerpf(float(p.bore),float(p.radius),0.6),float(i)*TAU/10.0,0))
		"piston","hydraulic_cylinder","pneumatic_cylinder":
			var radius:=float(p.radius);var length:=float(p.length)
			_add(root,_ring_mesh(radius,radius*.4,length*.7),metal,Vector3(0,-length*.15,0),"Cylinder housing")
			_add(root,_ring_mesh(radius,radius*.4,length*.08),dark,Vector3(0,-length*.46,0),"End cap")
			var plunger:=Node3D.new();plunger.name="Plunger";root.add_child(plunger)
			_add(plunger,_cylinder(radius*.35,length*.9),steel,Vector3(0,length*.05,0),"Piston rod")
		"liquid_collector":
			var radius:=float(p.radius);var length:=float(p.length)
			_add(root,_ring_mesh(radius,radius*.86,length),metal)
			_add(root,_cylinder(radius,length*.09),dark,Vector3(0,-length*.455,0),"Collector base")
		"liquid_outlet":
			var radius:=float(p.radius)
			_add(root,_ring_mesh(radius,radius*.45,float(p.length)),metal)
		"fluid_tank","air_reservoir","fuel_tank","fluid_chamber","combustion_chamber","fluid_pipe","fluid_hose","fluid_valve","fluid_pump","fluid_vent","fuel_injector":
			var radius:=float(p.radius);var length:=float(p.length)
			var accent:=_mat(Color("cf9d46") if int(p.medium)==3 else Color("55b3df") if int(p.medium)==0 else Color("5985a0"),.35)
			_add(root,_cylinder(radius*.96,length),metal)
			for sign_value in [-1.0,1.0]:_add(root,_cylinder(radius,length*.10),dark,Vector3(0,sign_value*length*.45,0),"Port collar")
			_add(root,_cylinder(radius,length*.12),accent,Vector3.ZERO,"Medium identification band")
		"coil","solenoid":
			_add(root,_ring_mesh(float(p.radius)*0.85,float(p.get("bore",float(p.radius)*0.4)),float(p.length)*(0.7 if kind=="solenoid" else 1.0)),dark,Vector3(0,-float(p.length)*0.15 if kind=="solenoid" else 0.0,0))
			for i in 12:
				_add(rotor if kind=="coil" else root,_ring_mesh(float(p.radius),float(p.radius)*0.84,float(p.length)*0.055),copper,Vector3(0,(float(i)/11.0-0.5)*float(p.length)*(0.6 if kind=="solenoid" else 0.9)-float(p.length)*(0.15 if kind=="solenoid" else 0.0),0),"Winding"+str(i))
			if kind=="solenoid":
				var plunger:=Node3D.new()
				plunger.name="Plunger"
				root.add_child(plunger)
				_add(plunger,_cylinder(float(p.radius)*0.35,float(p.length)*0.9),steel,Vector3(0,float(p.length)*0.05,0))
		"magnet":
			_add(root,_cylinder(float(p.radius),float(p.length)*0.5),_mat(Color("bc5a5b"),0.5),Vector3(0,float(p.length)*0.25,0),"North")
			_add(root,_cylinder(float(p.radius),float(p.length)*0.5),_mat(Color("4c80bc"),0.5),Vector3(0,-float(p.length)*0.25,0),"South")
		"commutator":
			_add(rotor,mesh(part),copper)
			for i in int(p.segments):
				var marker:=_add(rotor,_box(Vector3(float(p.radius)*0.07,float(p.length)*1.01,float(p.radius)*0.15)),dark,_point(float(p.radius)*0.99,TAU*float(i)/float(p.segments),0),"Gap"+str(i))
				marker.rotation.y=-TAU*float(i)/float(p.segments)
		"contact":
			_add(root,_box(Vector3(float(p.radius)*2.0,float(p.length)*0.4,float(p.radius))),dark,Vector3(0,-float(p.length)*0.3,0))
			_add(root,_box(Vector3(float(p.radius)*1.8,float(p.length)*0.1,float(p.radius)*0.5)),copper,Vector3(0,float(p.length)*0.2,0),"ContactLeaf")
		"worm":
			_add(root,_ring_mesh(maxf(float(p.bore)+float(p.module)*.1,float(p.pitch_diameter)*.5-float(p.module)),float(p.bore),float(p.length)),metal)
			_add(root,mesh(part),metal,Vector3.ZERO,"Thread")
		_:_add(root,mesh(part),metal)
	return root

## Renderer uses the exact same primitive descriptors as mass and cost.
static func _build_subparts(part: Dictionary) -> Node3D:
	var root:=Node3D.new()
	root.name="Mechanism"
	var rotor:=Node3D.new();rotor.name="Rotor";root.add_child(rotor)
	var slider:=Node3D.new();slider.name="Plunger"
	if part.type=="solenoid":root.add_child(slider)
	else:slider.free()
	for spec in Subparts.specs(part):
		var parent:=rotor if spec.motion=="rotor" else slider if spec.motion=="slider" else root
		var geometry: Mesh
		if spec.shape=="box":geometry=_box(spec.size)
		elif float(spec.bore)>0.0:geometry=_ring_mesh(float(spec.radius),float(spec.bore),float(spec.length))
		else:geometry=_cylinder(float(spec.radius),float(spec.length))
		var id:=Subparts.material(part,str(spec.role),str(spec.default))
		var node:=_add(parent,geometry,Materials.surface(id),spec.position,str(spec.role).capitalize().replace(" ",""))
		node.set_meta("subpart_role",str(spec.role))
	return root

static func isolate_subpart(root: Node3D,role: String) -> void:
	for node in root.find_children("*","MeshInstance3D",true,false):
		if node.has_meta("subpart_role"):node.visible=role.is_empty() or node.get_meta("subpart_role")==role
