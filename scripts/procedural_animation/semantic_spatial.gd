extends RefCounted
## Compact spatial assemblies compile into the same bounded native mesh
## vocabulary as manually authored animations. All positions and identities
## are local compiler decisions; arbitrary geometry is still declarative.
const Spec=preload("res://scripts/procedural_animation/spatial_document.gd")
const NativeGeometry=preload("res://scripts/procedural_animation/spatial_geometry.gd")
const Geometry=preload("res://scripts/procedural_animation/construction_geometry.gd")
const Assets=preload("res://scripts/procedural_animation/semantic_assets.gd")
const MAX_PARTS:=18
const TRANSFORM_CHANNELS:=["x","y","z","rx","ry","rz","sx","sy","sz"]
const FRAME_CHANNELS:=["x","y","z","rx","ry","rz","sx","sy","sz","alpha"]
const TYPES:=["group","box","sphere","cylinder","cone","torus","shell","spring","tube","lathe","extrusion","gear","surface","mesh","vector","particles","human","pulley","vessel","leaf","flower","insect","bottle","cell","tree","arch_bridge","lever","hinged_door"]
const AXES:={"x":Vector3.RIGHT,"y":Vector3.UP,"z":Vector3.BACK}
const SIDES:={"left":Vector3.LEFT,"right":Vector3.RIGHT,"above":Vector3.UP,"below":Vector3.DOWN,"front":Vector3.FORWARD,"behind":Vector3.BACK,"center":Vector3.ZERO}
const MATERIALS:={"abstract":["46dfc1","solid"],"schematic":["82c8dc","solid"],"metal":["9cadbc","metal"],"copper":["d79762","metal"],"wood":["b58a60","solid"],"glass":["b5e8f5","glass"],"plastic":["63a9bd","solid"],"rubber":["495966","solid"],"liquid":["53a8d9","water"],"tissue":["e18ca3","tissue"],"paper":["eeeddb","solid"],"fabric":["9180ba","solid"],"ceramic":["d3e6e8","solid"],"stone":["b0b0a8","solid"]}

static func fail(field: String,message: String) -> Dictionary:
	return {"ok":false,"error":"spatial."+field+": "+message}

static func arr(v: Vector3) -> Array:
	return [v.x,v.y,v.z]

static func _name(value: Variant) -> bool:
	return value is String and not value.is_empty() and value.length()<=64 and "/" not in value

static func _default_size(raw: Dictionary) -> Vector3:
	match str(raw.shape):
		"gear":return Vector3(2.,2.,.35)
		"human":return Vector3(1.4,3.2,.85)
		"pulley":return Vector3(2.,.6,2.)
		"vessel":return Vector3(1.6,2.,1.6)
		"leaf":return Vector3(1.5,2.5,.12)
		"flower":return Vector3(1.7,2.2,1.7)
		"insect":return Vector3(2.,.9,1.8)
		"bottle":return Vector3(1.,2.4,1.)
		"cell":return Vector3(2.8,2.,1.45)
		"tree":return Vector3(2.4,3.6,2.4)
		"arch_bridge":return Vector3(5.,2.4,1.8)
		"lever":return Vector3(3.2,1.3,1.)
		"hinged_door":return Vector3(1.6,2.5,.42)
		"cylinder","cone","shell","spring":return Vector3(1.,2.,1.)
		"vector":return Vector3(.5,1.5,.5)
		_:return Vector3.ONE

# Resolve the actual native content frame, including all ancestor pivots.
# Only an explicit attachment to an existing named solid part or joint is
# inferred; unknown names, unsupported curved paths and remote snaps fail.
static func _asset_anchor(owner: Dictionary,suffix: String) -> Dictionary:
	var raw: Dictionary=owner.raw
	if raw.shape not in Assets.TYPES:return {}
	var made:=Assets.build(owner,MATERIALS[raw.get("material","abstract")])
	if not made.ok or not made.aliases.has(suffix):return {}
	var anchor: Dictionary=made.aliases[suffix]
	if anchor.type not in ["group","box","sphere","cylinder","cone","lathe"]:return {}
	var indexed: Dictionary={}
	for node in made.nodes:indexed[node.id]=node
	var frame:=Transform3D.IDENTITY
	var reach:=0.
	var id: String=anchor.id
	var visited: Array=[]
	while id!=owner.id:
		if id in visited or not indexed.has(id):return {}
		visited.append(id)
		var node: Dictionary=indexed[id]
		var pos:=Spec.v3(node.get("position",[0,0,0]))
		var pivot:=Spec.v3(node.get("pivot",[0,0,0]))
		var basis:=Basis.from_euler(Spec.v3(node.get("rotation",[0,0,0]))*PI/180.)
		frame=Transform3D(basis,pos)*Transform3D(Basis.IDENTITY,-pivot)*frame
		reach+=pos.length()+pivot.length()
		id=str(node.get("parent",""))
	var owner_basis: Basis=owner.world_basis
	var owner_pos: Vector3=owner.world_position
	return {"id":anchor.id,"size":Spec.v3(anchor.get("size",[1,1,1])),"world_basis":owner_basis*frame.basis,"world_position":owner_pos+owner_basis*frame.origin,"cluster":owner.cluster,"alias_owner":owner.id,"alias_reach":reach,"is_joint":anchor.type=="group"}

static func _resolve(parts: Array) -> Dictionary:
	var records: Dictionary={}
	for index in parts.size():
		var raw: Variant=parts[index]
		var field:="parts[%d]"%index
		if not raw is Dictionary or not Spec.known(raw,["id","shape","size","relative_size","inside","attach","beside","side","clearance","rotation","material","color","taper","count","axis","radius","profile","outline","points","turns","teeth","wall","opening","surface","vertices","triangles","morph_vertices","morph_surface","bindings","cut","skin","petals","wings","offset","pivot","path_spec","morph_path","morph_path_spec","flow_rate","flow_count","flow_radius"]):return fail(field,"Unknown part field.")
		if not _name(raw.get("id")) or records.has(raw.id) or raw.get("shape") not in TYPES:return fail(field,"Use a unique part name and supported shape.")
		var relation:=""
		for key in ["inside","attach","beside"]:
			if not raw.has(key):continue
			if not relation.is_empty() or not _name(raw[key]):return fail(field,"Use one valid placement relation.")
			relation=key
		if raw.has("size") and not Spec.vector(raw.size,3,.01,12.):return fail(field+".size","Use three finite dimensions in .01–12.")
		if raw.has("offset") and not Spec.vector(raw.offset,3,-25.,25.) or raw.has("pivot") and not Spec.vector(raw.pivot,3,-12.,12.):return fail(field,"Offset and pivot are finite local 3D vectors.")
		if raw.has("relative_size") and (relation.is_empty() or raw.has("size") or not Spec.number(raw.relative_size,.05,2.)):return fail(field+".relative_size","Relative size requires one target and no explicit size.")
		if not Spec.vector(raw.get("rotation",[0,0,0]),3,-360.,360.) or not Spec.number(raw.get("clearance",0.),0.,4.) or raw.get("side","center" if relation=="inside" else "right") not in SIDES or not MATERIALS.has(raw.get("material","abstract")):return fail(field,"Invalid rotation, clearance, side or material.")
		if not Spec.number(raw.get("count",1),1.,16.) or float(raw.get("count",1))!=float(int(raw.get("count",1))) or not AXES.has(raw.get("axis","y")) or not Spec.number(raw.get("radius",.65),.02,10.):return fail(field,"Invalid repeat count, axis or radial dimension.")
		if (raw.shape=="group" or raw.shape in Assets.TYPES) and int(raw.get("count",1))!=1:return fail(field,"A group or reusable assembly is not a repeated leaf.")
		if raw.has("skin") and raw.shape!="human":return fail(field,"Skin style belongs to a human asset.")
		if (raw.has("petals") and raw.shape!="flower") or (raw.has("wings") and raw.shape!="insect"):return fail(field,"Petal and wing counts belong to matching assets.")
		if raw.has("color") and not Spec.color_valid(raw.color):return fail(field+".color","Use RGB/RGBA hex for the declared visual material.")
		if raw.has("taper") and (raw.shape not in ["gear","extrusion"] or not Spec.number(raw.taper,.2,1.)):return fail(field+".taper","Taper .2..1 applies to gears and extrusions.")
		if raw.has("bindings") and not raw.bindings is Dictionary:return fail(field,"Bindings must be safe numeric channels.")
		records[raw.id]={"id":"p%d"%(index+1),"raw":raw,"field":field,"relation":relation,"target":str(raw.get(relation,"")),"resolved":false}
	var remaining:=records.size()
	var roots: Array=[]
	for iteration in records.size():
		var progress:=false
		for name in records:
			var row: Dictionary=records[name]
			if row.resolved:continue
			var raw: Dictionary=row.raw
			var target: Dictionary={}
			if not str(row.target).is_empty():
				if row.target==name:return fail(row.field+"."+row.relation,"A part cannot target itself.")
				if records.has(row.target):
					target=records[row.target]
					if not target.resolved:continue
				elif row.relation=="attach" and "." in str(row.target):
					var owner_name: String=str(row.target).get_slice(".",0)
					var suffix: String=str(row.target).substr(owner_name.length()+1)
					if owner_name==name or not records.has(owner_name):return fail(row.field+".attach","Unknown reusable asset owner.")
					var owner: Dictionary=records[owner_name]
					if not owner.resolved:continue
					target=_asset_anchor(owner,suffix)
					if target.is_empty():return fail(row.field+".attach","Unknown or unsupported named asset part; attach to an existing solid part or joint.")
					if target.is_joint and (raw.get("side")!="center" or not raw.has("size")):return fail(row.field+".attach","A named joint attachment needs side:center and explicit size.")
					if not target.is_joint and raw.get("side","right")=="center":return fail(row.field+".side","Use a surface side for a solid named part, not its center.")
				else:return fail(row.field+"."+row.relation,"Unknown placement target.")
			var size:=_default_size(raw)
			if raw.has("size"):size=Spec.v3(raw.size)
			elif raw.has("relative_size"):
				var parent_size: Vector3=target.size
				size*=parent_size[ parent_size.min_axis_index() ]*float(raw.relative_size)/size[size.max_axis_index()]
			var position:=Vector3.ZERO
			var parent:=""
			var rotation:=Basis.from_euler(Spec.v3(raw.get("rotation",[0,0,0]))*PI/180.)
			var cluster: String=name
			if target.is_empty():
				roots.append(name)
			else:
				# A group parent has no mesh scale, only a transform. Attached
				# parts therefore maintain their physical dimensions and joint.
				parent=str(target.id)
				cluster=target.cluster
				var direction: Vector3=SIDES[raw.get("side","center" if row.relation=="inside" else "right")]
				if row.relation=="inside":
					if direction!=Vector3.ZERO:return fail(row.field,"Containment uses a centered local frame.")
					var parent_size: Vector3=target.size
					var rotated_size:=rotation.x.abs()*size.x+rotation.y.abs()*size.y+rotation.z.abs()*size.z
					if rotated_size.x>parent_size.x+.001 or rotated_size.y>parent_size.y+.001 or rotated_size.z>parent_size.z+.001:return fail(row.field,"Contained geometry exceeds the target dimensions.")
				else:
					var parent_size: Vector3=target.size
					var child_basis:=Basis.from_euler(Spec.v3(raw.get("rotation",[0,0,0]))*PI/180.)
					var child_extent:=child_basis.x.abs()*size.x+child_basis.y.abs()*size.y+child_basis.z.abs()*size.z
					var extents: Vector3=(parent_size+child_extent)*.5
					position=direction*(extents+Vector3.ONE*float(raw.get("clearance",.12 if row.relation=="beside" else 0.)))
			if raw.has("offset"):position=Spec.v3(raw.offset)
			var world_basis:=rotation
			var world_position:=position
			if not target.is_empty():
				var target_basis: Basis=target.world_basis
				var target_position: Vector3=target.world_position
				if row.relation=="beside":
					# A neighboring subject is not a mechanical child. Place it
					# once in world coordinates, without inheriting motion.
					var direction: Vector3=SIDES[raw.get("side","right")]
					var target_extent: Vector3=target_basis.x.abs()*target.size.x+target_basis.y.abs()*target.size.y+target_basis.z.abs()*target.size.z
					var own_extent:=rotation.x.abs()*size.x+rotation.y.abs()*size.y+rotation.z.abs()*size.z
					position=target_position+Spec.v3(raw.offset) if raw.has("offset") else target_position+direction*((target_extent+own_extent)*.5+Vector3.ONE*float(raw.get("clearance",.12)))
					world_position=position
					parent=""
				else:
					world_position=target_position+target_basis*position
					world_basis=target_basis*rotation
			if target.has("alias_owner"):
				row.alias_owner=target.alias_owner;row.alias_reach=target.alias_reach
			row.size=size;row.position=position;row.parent=parent;row.resolved=true
			row.cluster=cluster;row.world_position=world_position;row.world_basis=world_basis
			remaining-=1;progress=true
		if remaining==0:break
		if not progress:return fail("parts","Placement relationships contain a cycle.")
	# Separate independent assemblies using their full conservative reach,
	# including descendants. No individual mesh is resized or distorted.
	var cursor:=0.
	var shifts: Dictionary={}
	for root_name in roots:
		var low:=INF
		var high:=-INF
		for name in records:
			var row: Dictionary=records[name]
			if row.cluster!=root_name:continue
			var center: Vector3=row.world_position
			var radius: float=(row.size as Vector3).length()*.5
			low=minf(low,center.x-radius);high=maxf(high,center.x+radius)
		shifts[root_name]=cursor-low
		cursor+=high-low+.4
	for name in records:
		var row: Dictionary=records[name]
		if not str(row.parent).is_empty():continue
		var pos: Vector3=row.position
		if not roots.any(func(root):return records[root].raw.has("offset")):pos.x+=float(shifts[row.cluster])-cursor*.5
		row.position=pos
	return {"ok":true,"records":records}

static func _mesh(row: Dictionary) -> Dictionary:
	var raw: Dictionary=row.raw
	var dims: Vector3=row.size
	var palette: Array=MATERIALS[raw.get("material","abstract")].duplicate()
	if raw.has("color"):palette[0]=raw.color
	if raw.shape in Assets.TYPES:
		if raw.has("bindings") or raw.has("cut"):return fail(row.field,"Apply beat actions to named asset joints or use custom geometry for formula-bound meshes.")
		var asset:=Assets.build(row,palette)
		return asset if asset.ok else fail(row.field,str(asset.error))
	var node: Dictionary={"id":row.id+"_mesh","type":raw.shape,"parent":row.id,"size":arr(dims),"color":palette[0],"material":palette[1]}
	match str(raw.shape):
		"group":return {"ok":true,"nodes":[]}
		"gear":
			if not is_equal_approx(dims.x,dims.y):return fail(row.field,"Gear width and height must agree.")
			var profile:=Geometry.profile({"kind":"gear","radius":.5,"teeth":raw.get("teeth",10)})
			if not profile.ok:return fail(row.field,str(profile.error))
			# Existing triangulator supports 48 profile points. Preserve the
			# requested number of teeth instead of silently deleting teeth.
			if profile.points.size()>48:return fail(row.field,"A spatial gear supports 3–12 teeth.")
			node.type="extrusion";node.outline=profile.points
		"spring":
			var turns: Variant=raw.get("turns",5)
			if not Spec.number(turns,1.,12.):return fail(row.field,"Spring turns must be in 1–12.")
			if not is_equal_approx(dims.x,dims.z):return fail(row.field,"Spring diameter must agree in X/Z.")
			node.type="tube";node.size=[1.,1.,1.]
			var wire:=float(raw.get("radius",.05))
			if wire>=dims.x*.5:return fail(row.field,"Spring wire is thicker than its coil.")
			node.radius=wire
			node.path_spec={"kind":"helix","radius":dims.x*.5-wire,"height":dims.y-2.*wire,"turns":turns}
		"shell":
			if not Spec.number(raw.get("wall",.12),.02,1.) or not Spec.number(raw.get("opening",90.),0.,359.):return fail(row.field,"Wall fraction must be .02–1; opening is 0–359 degrees.")
			node.inner_radius=.5*(1.-float(raw.get("wall",.12)))
			node.angle_span=360.-float(raw.get("opening",90.))
			node.angle_start=float(raw.get("opening",90.))*.5
		"tube","particles":
			if raw.has("points") and raw.has("path_spec"):return fail(row.field,"Choose points or a procedural path, not both.")
			var path: Variant=Spec.procedural_path(raw.path_spec) if raw.has("path_spec") else raw.get("points")
			if not Spec.path_valid(path):return fail(row.field+".path_spec","Tube/particles need 2–64 points or line/arc/spline/polyline path_spec.")
			if raw.has("path_spec"):node.path_spec=raw.path_spec.duplicate(true)
			else:node.path=path.duplicate(true)
			node.radius=raw.get("radius",.08);node.size=[1.,1.,1.]
			if raw.has("morph_path") or raw.has("morph_path_spec"):
				if raw.has("morph_path") and raw.has("morph_path_spec"):return fail(row.field,"Choose a single morph destination.")
				var target: Variant=Spec.procedural_path(raw.morph_path_spec) if raw.has("morph_path_spec") else raw.morph_path
				if not Spec.path_valid(target) or target.size()!=path.size():return fail(row.field+".morph_path","Morph destination must have the same sampled point count.")
				if raw.has("morph_path_spec"):node.morph_path_spec=raw.morph_path_spec.duplicate(true)
				else:node.morph_path=target.duplicate(true)
			if raw.shape=="particles":node.count=raw.get("count",8)
		"lathe":
			var profile: Variant=raw.get("profile")
			if not profile is Array or profile.size()<2 or profile.size()>64 or not profile.all(func(p):return Spec.vector(p,2)):return fail(row.field,"Lathe needs 2–64 finite profile pairs.")
			node.profile=profile.duplicate(true)
		"extrusion":
			var outline: Variant=raw.get("outline")
			if not outline is Array or outline.size()<3 or outline.size()>48 or not outline.all(func(p):return Spec.vector(p,2)):return fail(row.field,"Extrusion needs 3–48 finite outline pairs.")
			node.outline=outline.duplicate(true)
		"surface":
			node.surface=raw.get("surface",{})
			if raw.has("morph_surface"):node.morph_surface=raw.morph_surface.duplicate(true) if raw.morph_surface is Dictionary else raw.morph_surface
		"mesh":
			node.vertices=raw.get("vertices",[]);node.triangles=raw.get("triangles",[])
			if raw.has("morph_vertices"):node.morph_vertices=raw.morph_vertices.duplicate(true)
	if raw.has("taper"):node.taper=raw.taper
	if raw.has("cut"):
		if raw.cut not in ["x","y","z"]:return fail(row.field,"Cut plane names x, y or z.")
		var direction: Vector3=AXES[raw.cut]
		node.cut=[direction.x,direction.y,direction.z,0.]
	if raw.has("bindings"):node.bindings=raw.bindings.duplicate(true)
	if int(raw.get("count",1))>1 and raw.shape!="particles":
		node.repeat={"count":raw.count,"axis":raw.get("axis","y"),"radius":raw.get("radius",.65),"orient":true}
	return {"ok":true,"nodes":[node]}

static func _base(node: Dictionary,channel: String) -> float:
	var tracks: Array=node.get("tracks",{}).get(channel,[])
	if not tracks.is_empty():return float(tracks[-1][1])
	var index: int=["x","y","z"].find(channel.right(1))
	if channel in ["x","y","z"]:return float(node.get("position",[0,0,0])[index])
	if channel in ["rx","ry","rz"]:return float(node.get("rotation",[0,0,0])[index])
	if channel in ["sx","sy","sz"]:return float(node.get("scale",[1,1,1])[index])
	return float(node.get(channel,1. if channel=="alpha" else 0.))

static func _track(node: Dictionary,channel: String,at: float,end: float,value: float) -> bool:
	if node.get("bindings",{}).has(channel) or not is_finite(value):return false
	var current:=_base(node,channel)
	var tracks: Dictionary=node.get_or_add("tracks",{})
	var keys: Array=tracks.get_or_add(channel,[])
	if not keys.is_empty() and float(keys[-1][0])>at:return false
	if keys.is_empty() and at>0.:keys.append([0.,current])
	if keys.is_empty() or float(keys[-1][0])<at:keys.append([at,current])
	if end<=at or keys.size()>=24:return false
	keys.append([end,value])
	return true

## Sustained cycles retain their cadence while related narration continues.
## Attention cues and operations on independent parts must not stop them.
## A competing physical command or explicit hide takes precedence.
static func _sustain_last(beats: Array,index: int,owner: String,target: String) -> int:
	var last:=index
	for following in range(index+1,beats.size()):
		var beat: Dictionary=beats[following]
		if beat.get("intent")!="continuous" or not beat.get("focus",[]).any(func(focus):return focus==owner or str(focus).begins_with(owner+"/")):break
		var conflict:=false
		for hidden in beat.get("hide",[]):
			if hidden==owner or hidden==target or target.begins_with(str(hidden)+"."):conflict=true
		for action in beat.get("actions",[]):
			if not action is Dictionary:continue
			var other:=str(action.get("target",""))
			var op:=str(action.get("op",""))
			if op in ["show","highlight","label","sweep"]:continue
			if other==owner or other==target or other.begins_with(target+".") or target.begins_with(other+"."):conflict=true
			if op in ["explode","reassemble"] and other.begins_with(owner+"/"):conflict=true
		if conflict:break
		last=following
	return last

static func _repeat_template(node: Dictionary,channel: String,begin: float,template_end: float,finish: float,rest: float) -> bool:
	if is_equal_approx(template_end,finish):return true
	if not _track(node,channel,template_end,finish,rest):return false
	node.get_or_add("track_repeats",{}).get_or_add(channel,[]).append([begin,template_end,finish])
	return true

static func _visibility(node: Dictionary,at: float,value: float) -> bool:
	if at<=0.:node.alpha=value;return true
	return _track(node,"alpha",at-.001,at,value)

## Bound physical track extents conservatively using recursive reach. For
## arbitrary formula-bound positions the renderer still emits sampled
## evidence; no finite sampling can certify an arbitrary continuous law.
static func _camera(records: Dictionary,groups: Dictionary,view: String) -> Dictionary:
	var indexed: Dictionary={}
	for name in records:indexed[records[name].id]=records[name]
	var min_x:=INF
	var max_x:=-INF
	var reach_y:=0.
	var reach_z:=0.
	for name in records:
		var row: Dictionary=records[name]
		var local_radius: float=(row.size as Vector3).length()*.5
		if row.raw.shape=="human":local_radius=maxf(local_radius,float(row.size.y)*.78+float(row.size.x)*.20)
		if row.raw.shape in ["tube","particles"]:
			var path: Array=Spec.procedural_path(row.raw.path_spec) if row.raw.has("path_spec") else row.raw.get("points",[])
			path=path.duplicate();path.append_array(Spec.procedural_path(row.raw.morph_path_spec) if row.raw.has("morph_path_spec") else row.raw.get("morph_path",[]))
			for p in path:local_radius=maxf(local_radius,Spec.v3(p).length()+float(row.raw.get("radius",.08)))
		if row.raw.shape=="lathe":
			for p in row.raw.get("profile",[]):
				if Spec.vector(p,2):local_radius=maxf(local_radius,Spec.v2(p).length()*maxf(row.size.x,maxf(row.size.y,row.size.z)))
		if int(row.raw.get("count",1))>1 and row.raw.shape!="particles":local_radius+=float(row.raw.get("radius",.65))
		var cursor: Dictionary=row
		while true:
			var node: Dictionary=groups[cursor.id]
			var position:=Spec.v3(node.position)
			var max_pos:=position.abs()
			var max_scale:=1.
			for axis in 3:
				var suffix: String=["x","y","z"][axis]
				for key in node.get("tracks",{}).get(suffix,[]):max_pos[axis]=maxf(max_pos[axis],absf(float(key[1])))
				for key in node.get("tracks",{}).get("s"+suffix,[]):max_scale=maxf(max_scale,absf(float(key[1])))
			local_radius*=max_scale
			if str(cursor.parent).is_empty():
				var x_low:=position.x
				var x_high:=position.x
				for key in node.get("tracks",{}).get("x",[]):x_low=minf(x_low,float(key[1]));x_high=maxf(x_high,float(key[1]))
				min_x=minf(min_x,x_low-local_radius);max_x=maxf(max_x,x_high+local_radius)
				reach_y=maxf(reach_y,max_pos.y+local_radius);reach_z=maxf(reach_z,max_pos.z+local_radius)
				break
			local_radius+=max_pos.length()
			if cursor.has("alias_owner"):
				local_radius+=float(cursor.alias_reach)
				cursor=indexed[cursor.alias_owner]
			else:cursor=indexed[cursor.parent]
	if not is_finite(min_x) or max_x-min_x>150. or reach_y>75. or reach_z>75.:return {}
	var center:=Vector3((min_x+max_x)*.5,0.,0.)
	var radius:=Vector3((max_x-min_x)*.5,reach_y,reach_z).length()
	var direction: Vector3={"front":Vector3(0,0,1),"top":Vector3(0,1,.001),"side":Vector3(1,0,0),"isometric":Vector3(1,.72,1)}[view]
	var eye:=center+direction.normalized()*maxf(12.,radius*1.3+2.)
	if maxf(absf(eye.x),maxf(absf(eye.y),absf(eye.z)))>99.:return {}
	return {"position":arr(eye),"target":arr(center),"projection":"orthographic","size":clampf(radius*2.4,.5,200.)}

static func compile(raw: Dictionary,owner: String,beats: Array,beat_seconds: float) -> Dictionary:
	if not Spec.known(raw,["parts","view"]) or raw.get("view","auto") not in ["auto","front","side","top","isometric"]:return fail(owner,"Use parts and an optional front/side/top/isometric view.")
	var parts: Variant=raw.get("parts")
	if not parts is Array or parts.is_empty() or parts.size()>MAX_PARTS:return fail(owner,"Use 1–18 semantic spatial parts.")
	var resolved:=_resolve(parts)
	if not resolved.ok:return resolved
	var records: Dictionary=resolved.records
	var groups: Dictionary={}
	var meshes: Dictionary={}
	var targets: Dictionary={}
	var recipes: Dictionary={}
	var model_frames: Dictionary={}
	var physical_parents: Dictionary={}
	var nodes: Array=[]
	for name in records:
		var row: Dictionary=records[name]
		var group: Dictionary={"id":row.id,"type":"group","position":arr(row.position),"rotation":row.raw.get("rotation",[0,0,0])}
		if not str(row.parent).is_empty():group.parent=row.parent
		if row.raw.has("pivot"):group.pivot=row.raw.pivot.duplicate(true)
		groups[row.id]=group;targets[name]=group;nodes.append(group)
		var made:=_mesh(row)
		if not made.ok:return made
		var frame_bindings: Dictionary={}
		for channel in row.raw.get("bindings",{}):
			if channel in FRAME_CHANNELS:frame_bindings[channel]=row.raw.bindings[channel]
			elif row.raw.shape=="group":return fail(row.field,"A group binds transforms or opacity; geometry channels belong to a physical part.")
		if not frame_bindings.is_empty():
			# A primitive's formulas used to affect only its leaf mesh. Keep
			# exactly that local transform after placement and authored actions,
			# while making attached physical children inherit it as well.
			var repeated: bool=int(row.raw.get("count",1))>1 and row.raw.shape!="particles"
			var has_children: bool=records.values().any(func(child):return child.parent==row.id)
			if repeated:
				# Each repeated leaf has its own orientation/offset; retaining
				# those formulas preserves its established local-array semantics.
				if has_children:return fail(row.field,"Attach to a named physical part instead of a formula-driven repeated template.")
			elif has_children or row.raw.shape=="group":
				# A standalone leaf already owns the correct local transform.
				# Preserve its two-node representation and native scene budget.
				var frame: Dictionary={"id":row.id+"_model","type":"group","parent":row.id,"bindings":frame_bindings}
				model_frames[name]=frame;physical_parents[row.id]=frame.id;nodes.append(frame)
		for node: Dictionary in made.nodes:
			if model_frames.has(name):
				if node.get("parent","")==row.id:node.parent=model_frames[name].id
				for channel in frame_bindings:node.get("bindings",{}).erase(channel)
				if node.has("bindings") and node.bindings.is_empty():node.erase("bindings")
			meshes[name]=node;nodes.append(node)
		if made.has("recipe"):recipes[name]=made.recipe
		for alias in made.get("aliases",{}):
			var qualified:=str(name)+"."+str(alias)
			if records.has(qualified) or targets.has(qualified):return fail(owner,"Duplicate generated asset joint "+qualified)
			targets[qualified]=made.aliases[alias];meshes[qualified]=made.aliases[alias]
	# Resolve after every frame exists, including forward part references.
	for name in records:
		var group: Dictionary=groups[records[name].id]
		if physical_parents.has(group.get("parent","")):group.parent=physical_parents[group.parent]
	var prefix:=owner+"/"
	var grip_events: Array=[]
	var exploded: Dictionary={}
	var flows: Dictionary={}
	var flow_started: Dictionary={}
	var spin_started: Dictionary={}
	# Flow on a tube constructs moving tracers on exactly its own route.
	# The path and any deformation are shared; no invented fluid solver.
	for beat in beats:
		for action in beat.get("actions",[]):
			if not action is Dictionary or action.get("op")!="flow" or not str(action.get("target","")).begins_with(prefix):continue
			var name: String=str(action.target).trim_prefix(prefix)
			if flows.has(name) or not meshes.has(name) or meshes[name].type!="tube":continue
			var raw_part: Dictionary=records[name].raw
			if not Spec.number(raw_part.get("flow_count",8),1.,16.) or int(raw_part.get("flow_count",8))!=float(raw_part.get("flow_count",8)) or not Spec.number(raw_part.get("flow_radius",.045),.005,.4):return fail(owner,"Tube tracer count/radius must be bounded.")
			var mesh: Dictionary=meshes[name]
			var tracer: Dictionary={"id":str(records[name].id)+"_flow","type":"particles","parent":mesh.parent,"radius":raw_part.get("flow_radius",.045),"count":raw_part.get("flow_count",8),"color":"e3fbff","material":"emissive","alpha":0.}
			for field in ["path","path_spec","morph_path","morph_path_spec"]:
				if mesh.has(field):tracer[field]=mesh[field].duplicate(true)
			nodes.append(tracer);flows[name]=tracer
	var first_shows: Dictionary={}
	for index in beats.size():
		var shown: Array=beats[index].get("show",[]).duplicate()
		for action in beats[index].get("actions",[]):
			if action is Dictionary and action.get("op")=="show":shown.append(action.get("target"))
		for id in shown:
			if id is String and id.begins_with(prefix):
				var part: String=id.trim_prefix(prefix)
				if not targets.has(part):return fail(owner,"Unknown show target "+id)
				if not first_shows.has(part):first_shows[part]=index
	for name in first_shows:
		if int(first_shows[name])>0:targets[name].alpha=0.
	for index in beats.size():
		var beat: Dictionary=beats[index]
		var at:=float(index)*beat_seconds
		var end:=at+beat_seconds*.92
		for field in ["show","hide"]:
			for target in beat.get(field,[]):
				if not target is String or not target.begins_with(prefix):continue
				var part: String=target.trim_prefix(prefix)
				if not targets.has(part) or not _visibility(targets[part],at,1. if field=="show" else 0.):return fail(owner,"Conflicting or unknown visibility event.")
		for action in beat.get("actions",[]):
			if not action is Dictionary or not action.get("target") is String or not action.target.begins_with(prefix):continue
			var name: String=action.target.trim_prefix(prefix)
			if not targets.has(name) or not Spec.known(action,["op","target","axis","by","factor","direction","distance","to","carrier","surface","cycles","sustain","turns","rate","text","path","from","orient","hide_tracers"]):return fail(owner,"Invalid spatial action.")
			var node: Dictionary=targets[name]
			var axis: String=str(action.get("axis","y"))
			if axis not in AXES:return fail(owner,"Action axis is x, y or z.")
			match str(action.get("op","")):
				"show","hide":
					if not _visibility(node,at,1. if action.op=="show" else 0.):return fail(owner,"Conflicting spatial visibility.")
				"highlight","label":
					pass # Presentation only, resolved by named focus.
				"spin":
					var rate: Variant=action.get("rate",90.)
					if not Spec.number(rate,-720.,720.) or absf(float(rate))<.01 or not action.get("sustain",true) is bool:return fail(owner,"Spin needs a nonzero illustrative degrees/second rate and optional sustain.")
					var channel: String="r"+axis
					var stop:=end
					if action.get("sustain",true):
						stop=float(beats.size())*beat_seconds
						for following in range(index+1,beats.size()):
							if beats[following].get("actions",[]).any(func(next):return next is Dictionary and next.get("target")==action.target and next.get("op") in ["spin","stop_spin","rotate","hinge","oscillate"] and next.get("axis","y")==axis):
								stop=float(following)*beat_seconds;break
					if not _track(node,channel,at,stop,_base(node,channel)+float(rate)*(stop-at)):return fail(owner,"Spin conflicts with an existing rotation channel.")
					node.get_or_add("track_easing",{})[channel]="linear"
					spin_started[name+":"+channel]=true
				"stop_spin":
					if not spin_started.has(name+":r"+axis):return fail(owner,"Stop spin requires a previously started rotation on this axis.")
					# The preceding sustained track already ends at this exact
					# cue; the terminal angle remains the next operation's base.
					spin_started.erase(name+":r"+axis)
				"follow":
					if not records.has(name) or node.has("parent") or node.type!="group" or node.has("pivot") or not action.get("path") is String or not action.path.begins_with(prefix):return fail(owner,"Follow needs an independent object and a named tube in the same assembly.")
					var path_name: String=action.path.trim_prefix(prefix)
					if path_name==name or not records.has(path_name) or not meshes.has(path_name) or meshes[path_name].type!="tube" or int(records[path_name].raw.get("count",1))!=1:return fail(owner,"Follow needs one actual tube route, not a repeated or missing path.")
					if not Spec.number(action.get("to"),0.,1.) or not Spec.number(action.get("from",_base(node,"progress")),0.,1.) or not action.get("orient",false) is bool:return fail(owner,"Follow uses normalized path progress and optional tangent orientation.")
					if not node.has("follow_path"):
						node.follow_path={"id":meshes[path_name].id,"orient":action.get("orient",false)}
						node.progress=float(action.get("from",0.))
					elif node.follow_path.id!=meshes[path_name].id or action.get("orient",node.follow_path.orient)!=node.follow_path.orient or not is_equal_approx(float(action.get("from",_base(node,"progress"))),_base(node,"progress")):return fail(owner,"A continued follow action must preserve its route, orientation policy and starting progress.")
					if not _track(node,"progress",at,end,float(action.to)):return fail(owner,"Conflicting native route progress.")
					node.get_or_add("track_easing",{})["progress"]="linear"
				"grab","release":
					if not records.has(name) or node.has("parent") or node.type!="group":return fail(owner,"Timed rigid grip targets an independent spatial object.")
					var event: Dictionary={"op":action.op,"target":name,"at":at}
					if action.op=="grab":
						if not action.get("carrier") is String or not action.carrier.begins_with(prefix):return fail(owner,"Grab names a carrier in the same spatial region.")
						var carrier: String=action.carrier.trim_prefix(prefix)
						if not targets.has(carrier) or carrier==name:return fail(owner,"Unknown or identical grip carrier.")
						event.carrier=carrier
					grip_events.append(event)
				"explode","reassemble":
					if not records.has(name):return fail(owner,"Exploded inspection needs a physical assembly.")
					if action.op=="explode" and (exploded.has(name) or not Spec.number(action.get("factor",1.7),1.1,3.)):return fail(owner,"Explosion factor is 1.1–3 and the assembly must be assembled.")
					if action.op=="reassemble" and not exploded.has(name):return fail(owner,"Reassembly needs a previous exploded view.")
					var children: Array=[]
					for child_name in records:
						if records[child_name].parent==node.id:children.append(child_name)
					if children.is_empty():return fail(owner,"No directly attached physical parts to separate.")
					for child_name in children:
						var child: Dictionary=targets[child_name]
						var original: Vector3=records[child_name].position
						var current:=Vector3(_base(child,"x"),_base(child,"y"),_base(child,"z"))
						if action.op=="explode" and not current.is_equal_approx(original):return fail(owner,"Exploded inspection requires an assembled starting pose.")
						if action.op=="explode" and original.length_squared()<.00001:return fail(owner,"A centered part has no unique separation direction. Specify its actual slide/translation instead.")
						var next: Vector3=original*float(action.get("factor",1.7)) if action.op=="explode" else original
						for n in 3:
							var channel: String=["x","y","z"][n]
							if not is_equal_approx(current[n],next[n]) and not _track(child,channel,at,end,next[n]):return fail(owner,"Conflicting assembly separation.")
					if action.op=="explode":exploded[name]=true
					else:exploded.erase(name)
				"surface_slide":
					if not records.has(name) or not action.get("surface") is String or not action.surface.begins_with(prefix):return fail(owner,"Surface slide needs an attached object and its declared planar support.")
					var surface_name: String=action.surface.trim_prefix(prefix)
					if not records.has(surface_name) or records[name].relation!="attach" or records[name].target!=surface_name or records[surface_name].raw.shape!="box":return fail(owner,"Surface slide needs attachment to a planar box face.")
					var raw_part: Dictionary=records[name].raw
					if raw_part.get("bindings",{}).keys().any(func(channel):return channel in TRANSFORM_CHANNELS):return fail(owner,"A contact-constrained slider cannot also have an independent formula-driven transform.")
					var normal: Vector3=SIDES[raw_part.get("side","right")]
					var direction: Variant=SIDES.get(action.get("direction","right"))
					if not direction is Vector3 or direction==Vector3.ZERO or normal==Vector3.ZERO or absf(normal.dot(direction))>.0001 or not Spec.number(action.get("distance",1.),.01,12.) or float(raw_part.get("clearance",0.))>.0001:return fail(owner,"Slide direction must be tangential to a touching support face.")
					var support_size: Vector3=records[surface_name].size
					var child_size: Vector3=records[name].size
					var basis:=Basis.from_euler(Spec.v3(raw_part.get("rotation",[0,0,0]))*PI/180.)
					var extent:=basis.x.abs()*child_size.x+basis.y.abs()*child_size.y+basis.z.abs()*child_size.z
					if node.get("tracks",{}).keys().any(func(channel):return channel in ["rx","ry","rz","sx","sy","sz"]):return fail(owner,"Changing the slider's orientation or scale would break planar contact.")
					var previous:=Vector3(_base(node,"x"),_base(node,"y"),_base(node,"z"))
					var next: Vector3=previous+direction*float(action.get("distance",1.))
					for n in 3:
						if absf(normal[n])<.001 and absf(next[n])+extent[n]*.5>support_size[n]*.5+.001:return fail(owner,"The slide would leave the support face.")
						var channel: String=["x","y","z"][n]
						if not is_equal_approx(previous[n],next[n]) and not _track(node,channel,at,end,next[n]):return fail(owner,"Conflicting surface motion.")
				"flap":
					if recipes.get(name)!="illustrative_winged_insect_v1":return fail(owner,"Flap targets a winged insect assembly.")
					var angle: Variant=action.get("by",30.)
					if not Spec.number(angle,5.,65.) or not action.get("sustain",false) is bool:return fail(owner,"Illustrative wing excursion is 5–65 degrees and sustain is optional.")
					var stop_index:=_sustain_last(beats,index,owner,str(action.target)) if action.get("sustain",false) else index
					var finish: float=(float(stop_index)+.92)*beat_seconds
					var template_end: float=at+(finish-at)/float(stop_index-index+1)
					for joint_name in targets:
						if not str(joint_name).begins_with(name+".") or not "_wing" in str(joint_name):continue
						var wing: Dictionary=targets[joint_name]
						var sign_value: float=-1. if ".left_" in str(joint_name) else 1.
						var initial:=_base(wing,"rz")
						var last:=at
						for stroke_index in range(6):
							var next_time: float=lerpf(at,template_end,float(stroke_index+1)/6.)
							var wing_angle: float=initial+sign_value*float(angle) if stroke_index%2==0 else initial
							if not _track(wing,"rz",last,next_time,wing_angle):return fail(owner,"Conflicting wing motion.")
							last=next_time
						if not _repeat_template(wing,"rz",at,template_end,finish,initial):return fail(owner,"Conflicting sustained wing motion.")
				"wave":
					if not (name.ends_with(".left_arm") or name.ends_with(".right_arm")):return fail(owner,"Wave targets a reusable human's left_arm or right_arm.")
					var actor:=name.get_slice(".",0)
					var forearm_name:=name.trim_suffix("_arm")+"_forearm"
					if not targets.has(forearm_name) or recipes.get(actor)!="articulated_illustrative_human_v1":return fail(owner,"Wave needs an articulated human arm.")
					var forearm: Dictionary=targets[forearm_name]
					var sign_value: float=-1. if name.ends_with(".left_arm") else 1.
					var arm_start:=_base(node,"rz")
					var elbow_start:=_base(forearm,"rz")
					if not _track(node,"rz",at,at+beat_seconds*.22,sign_value*145.) or not _track(node,"rz",at+beat_seconds*.80,end,arm_start):return fail(owner,"Conflicting arm gesture.")
					var stamps: Array=[.22,.36,.50,.64,.80,.92]
					var angles: Array=[elbow_start+sign_value*18.,elbow_start-sign_value*22.,elbow_start+sign_value*18.,elbow_start-sign_value*22.,elbow_start+sign_value*18.,elbow_start]
					var last:=at
					for k in stamps.size():
						var finish:=at+beat_seconds*float(stamps[k])
						if not _track(forearm,"rz",last,finish,float(angles[k])):return fail(owner,"Conflicting forearm gesture.")
						last=finish
				"oscillate","reciprocate":
					# Reusable cyclic joint/translation choreography. A sustained
					# action spans successive continuous cues for the same panel;
					# never duplicate a one-shot action or override a later command.
					var angular: bool=action.op=="oscillate"
					var amplitude: Variant=action.get("by") if angular else action.get("distance")
					var cycles: Variant=action.get("cycles",2)
					if not Spec.number(amplitude,.01,180. if angular else 4.) or not Spec.number(cycles,1.,4.) or float(int(cycles))!=float(cycles) or not action.get("sustain",false) is bool:return fail(owner,"Oscillation requires a bounded amplitude, 1–4 cycles, and optional sustain.")
					var stop_index:=_sustain_last(beats,index,owner,str(action.target)) if action.get("sustain",false) else index
					var finish: float=(float(stop_index)+.92)*beat_seconds
					var channel: String=("r" if angular else "")+axis
					var rest: float=_base(node,channel)
					var last: float=at
					# cycles specifies the cadence of one normal cue, not the
					# total number of swings over an arbitrarily long explanation.
					# Reuse a single closed period when sustaining several cues.
					var template_cycles: int=int(cycles) if stop_index==index else 1
					var template_end: float=finish if stop_index==index else at+(finish-at)/float(int(cycles)*(stop_index-index+1))
					for step in range(1,template_cycles*4+1):
						var next_time: float=lerpf(at,template_end,float(step)/float(template_cycles*4))
						var next_value: float=rest+float(amplitude)*[0.,1.,0.,-1.][step%4]
						if not _track(node,channel,last,next_time,next_value):return fail(owner,"Cyclic motion conflicts with a physical channel or exceeds its track budget.")
						last=next_time
					if not _repeat_template(node,channel,at,template_end,finish,rest):return fail(owner,"Sustained cycle exceeds its track budget.")
				"rotate","hinge":
					if not Spec.number(action.get("by"),-1440.,1440.) or not _track(node,"r"+axis,at,end,_base(node,"r"+axis)+float(action.by)):return fail(owner,"Invalid or conflicting spatial rotation.")
				"move","slide":
					var direction: Variant=SIDES.get(action.get("direction","right"))
					if not direction is Vector3 or direction==Vector3.ZERO or not Spec.number(action.get("distance",1.),.01,12.):return fail(owner,"Move uses left/right/above/below/front/behind and a finite distance.")
					for n in 3:
						var channel: String=["x","y","z"][n]
						if not is_zero_approx(direction[n]) and not _track(node,channel,at,end,_base(node,channel)+direction[n]*float(action.get("distance",1.))):return fail(owner,"Conflicting spatial translation.")
				"expand","compress","scale":
					if not Spec.number(action.get("factor"),.1,4.):return fail(owner,"Scale factor must be .1–4.")
					var channels: Array=["s"+axis] if action.has("axis") else ["sx","sy","sz"]
					for channel in channels:
						if not _track(node,channel,at,end,_base(node,channel)*float(action.factor)):return fail(owner,"Conflicting spatial scale.")
				"stop_flow":
					var mesh: Dictionary=flows.get(name,meshes.get(name,{}))
					if mesh.get("type")!="particles" or not flow_started.has(name) or not action.get("hide_tracers",false) is bool:return fail(owner,"Stop flow requires a previously started particle stream.")
					if action.get("hide_tracers",false) and not _visibility(mesh,at,0.):return fail(owner,"Conflicting tracer visibility.")
					flow_started.erase(name)
				"flow","deform","section":
					var mesh: Dictionary=meshes.get(name,{})
					var op: String=action.op
					if op=="flow":
						if flows.has(name):mesh=flows[name]
						if mesh.get("type")!="particles" or not action.get("sustain",true) is bool:return fail(owner,"Flow requires particle or tube geometry and optional sustain.")
						if not _visibility(mesh,at,1.):return fail(owner,"Conflicting flow visibility.")
						flow_started[name]=true
					var channel: String={"flow":"progress","deform":"deform","section":"cut_offset"}[op]
					var value: Variant=action.get("to")
					var finish:=end
					if op=="flow" and value==null:
						var rate: Variant=action.get("rate",records.get(name,{}).get("raw",{}).get("flow_rate",.4))
						if not Spec.number(rate,-4.,4.) or absf(float(rate))<.001:return fail(owner,"Flow rate must be nonzero and bounded.")
						finish=float(beats.size())*beat_seconds if action.get("sustain",true) else end
						for following in range(index+1,beats.size()):
							if beats[following].get("actions",[]).any(func(next):return next is Dictionary and next.get("target")==action.target and next.get("op") in ["flow","stop_flow"]):
								finish=minf(finish,float(following)*beat_seconds);break
						value=_base(mesh,"progress")+float(rate)*(finish-at)
					if mesh.is_empty() or (op=="flow" and mesh.type!="particles") or (op=="deform" and not mesh.has("morph_vertices") and not mesh.has("morph_path") and not mesh.has("morph_path_spec") and not mesh.has("morph_surface")) or (op=="section" and not mesh.has("cut")) or not Spec.number(value,-10000. if op=="flow" else (-10. if op=="section" else 0.),10000. if op=="flow" else (10. if op=="section" else 1.)) or not _track(mesh,channel,at,finish,float(value)):return fail(owner,"This action needs compatible particle, morph or cutaway geometry.")
					if op=="flow":mesh.get_or_add("track_easing",{})[channel]="linear"
					if op=="deform" and flows.has(name) and not _track(flows[name],channel,at,finish,float(value)):return fail(owner,"Tracer deformation conflicts with the shared route.")
				_:return fail(owner,"Unsupported spatial action "+str(action.get("op","")))
	var grip_receipt:=_build_grips(grip_events,records,targets,nodes,float(beats.size())*beat_seconds)
	if not grip_receipt.ok:return grip_receipt
	var view: String=str(raw.get("view","auto"))
	var camera:=_camera(records,groups,"isometric" if view=="auto" else view)
	if camera.is_empty():return fail(owner,"Assembly motion exceeds the bounded spatial camera extent.")
	var aliases: Dictionary={}
	for name in targets:aliases[prefix+str(name)]=model_frames[name].id if model_frames.has(name) else targets[name].id
	return {"ok":true,"geometry":{"nodes":nodes,"camera":camera,"background":"0b2030"},"aliases":aliases,"receipt":{"semantic_parts":parts.size(),"native_nodes":nodes.size(),"asset_recipes":recipes,"timed_grips":grip_receipt.get("windows",[]),"named_attachments":records.values().filter(func(row):return row.has("alias_owner")).map(func(row):return {"part":row.id,"anchor":row.parent}),"auto_view":view=="auto","camera_policy":"conservative tracked assembly envelope; formula motion requires sampled verification"}}


## Compile a grip from an already established contact pose. Preserve the
## exact relative transform throughout carrier movement, including rotation.
## Release is a deterministic endpoint, not an integration-dependent event.
static func _build_grips(events: Array,records: Dictionary,targets: Dictionary,nodes: Array,duration: float) -> Dictionary:
	if events.is_empty():return {"ok":true,"windows":[]}
	if events.size()>24:return fail("grips","At most 12 grab/release windows.")
	var indexed: Dictionary={}
	var programs: Dictionary={}
	for node in nodes:indexed[node.id]=node;programs[node.id]={}
	var pending: Dictionary={}
	var windows: Array=[]
	var target_names: Array=[]
	for event in events:
		if event.target not in target_names:target_names.append(event.target)
	for name in target_names:
		var target: Dictionary=targets[name]
		if target.has("follow_path"):return fail("grips","A route follower cannot also be grabbed.")
		for channel in TRANSFORM_CHANNELS:
			if target.get("tracks",{}).has(channel) or target.get("bindings",{}).has(channel):return fail("grips","A held object cannot have competing independent transform actions.")
			if records.get(name,{}).get("raw",{}).get("bindings",{}).has(channel):return fail("grips","A held object cannot have competing independent transform formulas.")
	# Pair exact authored beat events; an unreleased grip remains attached
	# until scene end. The carrier cannot itself be a timed held object.
	for event in events:
		var name: String=event.target
		if event.op=="grab":
			if pending.has(name):return fail("grips","Release the existing grasp before grabbing again.")
			var carrier: Dictionary=targets[event.carrier]
			if records.get(event.carrier,{}).get("raw",{}).get("bindings",{}).keys().any(func(channel):return channel in TRANSFORM_CHANNELS):return fail("grips","Carrier must be track-driven; formula-driven transforms cannot define historical contact.")
			var id: String=carrier.id
			while not id.is_empty():
				var ancestor: Dictionary=indexed[id]
				if target_names.any(func(target_name):return targets[target_name].id==id) or ancestor.has("follow_path") or ["x","y","z","rx","ry","rz","sx","sy","sz"].any(func(channel):return ancestor.get("bindings",{}).has(channel)):return fail("grips","Carrier must be a track-driven part outside all held-object subtrees.")
				id=str(ancestor.get("parent",""))
			pending[name]=event
		else:
			if not pending.has(name) or float(event.at)<=float(pending[name].at):return fail("grips","Release must follow a grab in a later beat.")
			windows.append({"target":name,"carrier":pending[name].carrier,"start":pending[name].at,"end":event.at})
			pending.erase(name)
	for name in pending:windows.append({"target":name,"carrier":pending[name].carrier,"start":pending[name].at,"end":duration})
	windows.sort_custom(func(a,b):return float(a.start)<float(b.start))
	var receipts: Array=[]
	for window in windows:
		var arranged:=Spec.order_nodes(nodes,indexed)
		if not arranged.ok:return arranged
		var compiled: Dictionary={"order":arranged.order,"indexed":indexed,"programs":programs}
		var target: Dictionary=targets[window.target]
		var carrier: Dictionary=targets[window.carrier]
		if target.get("grips",[]).size()>=4:return fail("grips","One held object supports at most four rigid grasps.")
		var states:=Spec.world_states(compiled,[],float(window.start))
		var held_pose: Transform3D=states[target.id].transform
		var carrier_pose: Transform3D=states[carrier.id].transform
		var target_size: Vector3=records[window.target].size
		var carrier_size: Vector3=records[window.carrier].size if records.has(window.carrier) else Spec.v3(carrier.get("size",[1,1,1]))
		# Refuse remote grabs. This conservative bounding reach is not a
		# contact-physics solver; actual depicted contact is independently reviewed.
		var reach: float=(target_size.length()*held_pose.basis.get_scale().length()/sqrt(3.)+carrier_size.length()*carrier_pose.basis.get_scale().length()/sqrt(3.))*.5+.08
		if held_pose.origin.distance_to(carrier_pose.origin)>reach:return fail("grips","Establish physical contact before grabbing; remote attachment is not inferred.")
		var orientation:=carrier_pose.basis.orthonormalized()
		var relative:=orientation.transposed()*held_pose.basis.orthonormalized()
		var offset:=orientation.transposed()*(held_pose.origin-carrier_pose.origin)
		var grip: Dictionary={"start":window.start,"end":window.end,"carrier":carrier.id,"offset":arr(offset),"rotation":arr(relative.get_euler()*180./PI)}
		var end_states:=Spec.world_states(compiled,[],float(window.end))
		var release:=Spec.active_grip_transform(grip,end_states[carrier.id].transform,Spec.v3(target.get("scale",[1,1,1])))
		grip.release_position=arr(release.origin);grip.release_rotation=arr(release.basis.orthonormalized().get_euler()*180./PI)
		target.get_or_add("grips",[]).append(grip)
		receipts.append({"target":window.target,"carrier":window.carrier,"start":window.start,"end":window.end,"release_position":grip.release_position,"mode":"rigid illustrative grasp; track-driven carrier, no remote snap"})
	return {"ok":true,"windows":receipts}
