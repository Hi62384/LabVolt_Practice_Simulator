extends RefCounted
## Semantic source is not renderer source. All renderer identities, coordinates,
## styling, keyframes and speech windows are assigned here. The canonical V2
## compiler and independent education review remain authoritative.
const Document=preload("res://scripts/procedural_animation/document.gd")
const Geometry=preload("res://scripts/procedural_animation/construction_geometry.gd")
const Player=preload("res://scripts/procedural_animation/playback.gd")
const SpatialSemantic=preload("res://scripts/procedural_animation/semantic_spatial.gd")
const SemanticLayout=preload("res://scripts/procedural_animation/semantic_layout.gd")
const SemanticRepair=preload("res://scripts/procedural_animation/semantic_repair.gd")
const Mechanical=preload("res://scripts/procedural_animation/semantic_mechanical.gd")
const Authoring=preload("res://scripts/procedural_animation/authoring_normalization.gd")
const Annotations=preload("res://scripts/procedural_animation/semantic_annotations.gd")
const Contract=preload("res://scripts/procedural_animation/semantic_authoring_contract.gd")
const Illustrations=preload("res://scripts/procedural_animation/semantic_illustrations.gd")
const Director=preload("res://scripts/procedural_animation/visual_director.gd")
const Pacing=preload("res://scripts/procedural_animation/semantic_pacing.gd")
const Progression=preload("res://scripts/procedural_animation/semantic_progression.gd")
const VERSION:=39
const MAX_OBJECTS:=24
const MAX_BEATS:=12
const MAX_BYTES:=24000
const BEAT_SECONDS:=4.
const UNIT:=80.
const INTENTS=Contract.INTENTS
const MATERIALS:={
	"metal":["849bab","d9e5ef","afc1cf"],"copper":["ae633b","ffcb8d","d79762"],
	"wood":["96704b","ebc49b","c4a079"],"glass":["284e6380","b5e8f5","b5e8f550"],
	"plastic":["287a92","a8e7f2","63a9bd"],"rubber":["293640","9babb7","495966"],
	"liquid":["286eaa","8ed8ff","53a8d9"],"tissue":["b85b77","ffc4d3","e18ca3"],
	"paper":["d4d8c6","f5f3df","eeeddb"],"fabric":["655599","d7c9ff","9180ba"],
	"ceramic":["9cbdc5","f0f4f4","d3e6e8"],"schematic":["163a4d","82c8dc","36869a"],
	"abstract":["226b70","75e3cb","3d9f9e"],"stone":["6c737c","e0dfd7","a8a79e"],
	"electron":["2476bc","83d9ff","4b9ee9"],"positive_charge":["c54b55","ffaaaa","e36b64"],
	"nucleus":["813f54","f4b1bb","c66476"],"atom_outline":["0e233c18","91c6ec","284d7440"]}
const SHAPES=Contract.SHAPES
static var cache: Dictionary={}
static var cache_order: Array[String]=[]

static func _fail(field: String,message: String) -> Dictionary:
	return {"ok":false,"error":field+": "+message,"field":field,"errors":[field+": "+message],"compiler_version":VERSION}

static func _pair(v: Variant,low: float,high: float) -> bool:
	return v is Array and v.size()==2 and Document._number(v[0],low,high) and Document._number(v[1],low,high)

static func _vec(v: Array) -> Vector2:
	return Vector2(float(v[0]),float(v[1]))

static func _valid_ids(value: Variant,records: Dictionary,limit: int=24) -> bool:
	if not value is Array or value.size()>limit:return false
	var seen: Dictionary={}
	for id in value:
		if not id is String or not records.has(id) or seen.has(id):return false
		seen[id]=true
	return true

static func _known(value: Dictionary,fields: Array) -> bool:
	return value.keys().all(func(key):return key in fields)

static func _text(value: Variant,maximum: int) -> bool:
	return value is String and not value.strip_edges().is_empty() and value.length()<=maximum and "\n" not in value

## This is a structural compilation cache only, never a semantic approval
## cache. No fresh provider generation is skipped. Clone on read/write.
static func compile(source: Variant,exact_narration: String="") -> Dictionary:
	if not source is Dictionary:return _fail("plan","Expected one semantic JSON object.")
	var serialized:=JSON.stringify(source)
	if serialized.to_utf8_buffer().size()>MAX_BYTES:return _fail("plan","Semantic source exceeds the bounded byte budget.")
	var key:=JSON.stringify([VERSION,serialized,exact_narration]).sha256_text()
	if cache.has(key):
		var reused: Dictionary=cache[key].duplicate(true)
		reused.receipt.cache_hit=true
		reused.receipt.compile_ms=0
		return reused
	var started:=Time.get_ticks_usec()
	var normalized:=SemanticRepair.normalize(source)
	var issues:=Contract.preflight(normalized.source)
	if not issues.is_empty():
		var first: Dictionary=issues[0]
		return _fail(str(first.field),str(first.message)).merged({"issues":issues,"source_normalizations":normalized.changes},true)
	var result:=_compile(normalized.source,exact_narration)
	if result.get("ok",false):
		result.receipt.compiler_version=VERSION
		result.semantic_source=normalized.source
		result.receipt.source_normalizations=normalized.changes
		if normalized.source.get("visual_story",false):
			result.receipt.visual_progression=Progression.audit(result.slide,normalized.source,result.receipt)
		result.receipt.source_bytes=serialized.to_utf8_buffer().size()
		result.receipt.expanded_bytes=JSON.stringify(result.slide).to_utf8_buffer().size()
		result.receipt.compile_ms=float(Time.get_ticks_usec()-started)/1000.
		result.receipt.cache_hit=false
		while cache_order.size()>=12:cache.erase(cache_order.pop_front())
		cache_order.append(key);cache[key]=result.duplicate(true)
	return result

## An unspecified phone attached to one person is an accessory held in
## their hand, not a separate floating object above their head. Explicit
## dimensions, attachment faces, and offsets always take precedence.
static func _default_held_phone(raw: Dictionary,target: Dictionary) -> bool:
	if target.is_empty() or raw.get("shape")!="phone" or target.raw.get("shape")!="human" or not raw.has("attach"):return false
	if int(raw.get("count",1))!=1 or int(target.raw.get("count",1))!=1:return false
	return not ["size","relative_size","side","clearance","rotation","pivot","bindings","quantity"].any(func(key):return raw.has(key))

static func _size(raw: Dictionary,target: Dictionary) -> Vector2:
	var shape:=str(raw.get("shape"))
	var default:=Vector2(160.,105.)
	match shape:
		"sphere","gear","pulley","atom":default=Vector2(120.,120.)
		"human":default=Vector2(80.,175.)
		"phone":default=Vector2(35.,60.)
		"valve":default=Vector2(72.,42.)
		"spring","line","arrow","path":default=Vector2(175.,40.)
		"particles":default=Vector2(120.,64.)
		"component":default=Vector2(130.,56.)
		"spatial":default=Vector2(280.,230.)
	if shape=="caption" and raw.get("label") is String:
		var needed:=ThemeDB.fallback_font.get_string_size(raw.label,HORIZONTAL_ALIGNMENT_LEFT,-1.,22).x+16.
		return Vector2(clampf(needed,100.,480.),50.)
	if raw.has("size"):return _vec(raw.size)*UNIT
	if shape in Illustrations.TYPES:default=Illustrations.default_size(shape)
	if not target.is_empty():
		var parent_size: Vector2=target.size
		var ratio:=float(raw.get("relative_size",.18 if _default_held_phone(raw,target) else .18 if raw.has("around") else .34 if raw.has("inside") else .55))
		if raw.has("around") and not raw.has("relative_size") and int(raw.get("count",1))>2:
			var spacing:=sin(PI/float(raw.count))
			ratio=minf(ratio,.76*spacing/(1.+spacing))
		var aspect:=default.x/default.y
		var width:=minf(parent_size.x*ratio,parent_size.y*ratio*aspect)
		return Vector2(width,width/aspect)
	return default

static func _resolve_records(raw_objects: Array) -> Dictionary:
	var records: Dictionary={}
	for index in raw_objects.size():
		var raw: Variant=raw_objects[index]
		var field:="objects[%d]"%index
		if not raw is Dictionary or not _known(raw,["id"]+Contract.OBJECT_FIELDS):return _fail(field,"Unknown object fields or non-object descriptor.")
		if not _text(raw.get("id"),80) or records.has(raw.id):return _fail(field+".id","Use a unique nonempty semantic name.")
		if raw.get("shape") not in SHAPES:return _fail(field+".shape","Choose a supported shape or custom geometry.")
		var relations: Array=[]
		for name in ["inside","around","attach","beside","above","below","left","right"]:
			if raw.has(name):relations.append(name)
		if relations.size()>1:return _fail(field,"Specify one placement relationship; use intermediate groups for assemblies.")
		var relation: String="" if relations.is_empty() else str(relations[0])
		if not relation.is_empty() and not _text(raw.get(relation),80):return _fail(field+"."+relation,"Placement needs a target name.")
		if raw.has("size") and not _pair(raw.size,.06,6.):return _fail(field+".size","Size is [width,height] in relative design units, 0.06–6.")
		if raw.has("relative_size") and (raw.has("size") or relation.is_empty() or not Document._number(raw.relative_size,.03,2.)):return _fail(field+".relative_size","Use a relative factor on one placement relation, not an explicit size as well.")
		if raw.has("material") and not MATERIALS.has(raw.material):return _fail(field+".material","Unknown material style.")
		if raw.has("label") and not _text(raw.label,64):return _fail(field+".label","Use a short single-line annotation.")
		if not Document._number(raw.get("rotation",0.),-360.,360.) or not Document._number(raw.get("clearance",.12),0.,2.):return _fail(field,"Rotation/clearance out of range.")
		if raw.get("pivot","center") not in ["top","bottom","left","right","center"]:return _fail(field+".pivot","Choose a semantic pivot face or center.")
		if raw.has("drive") and (not raw.drive is Dictionary or not _known(raw.drive,["source","ratio"]) or not _text(raw.drive.get("source"),80) or not Document._number(raw.drive.get("ratio"),-20.,20.) or absf(float(raw.drive.ratio))<.001):return _fail(field+".drive","Dependent rotation needs a source ID and finite nonzero ratio.")
		if raw.get("side","top") not in ["top","bottom","left","right","center"]:return _fail(field+".side","Choose top, bottom, left, right or center.")
		if raw.shape=="particles":
			if not Geometry.integer(raw.get("count",12),1,48):return _fail(field+".count","Particle count must be an integer from 1 to 48.")
			if raw.get("carrier","packet") not in Authoring.PARTICLE_CARRIERS:return _fail(field+".carrier","Invalid charge carrier for "+str(raw.id)+": use 'electron' for actual electrons, 'packet' for illustrative charge packets, or 'particle' for generic markers. Received "+JSON.stringify(raw.get("carrier")).left(120)+".")
			var motion: Variant=raw.get("motion","flow" if raw.has("route") else "thermal")
			if motion not in Authoring.PARTICLE_MOTIONS:return _fail(field+".motion","Particle motion must be flow, oscillate, or thermal.")
			if not Document._number(raw.get("rate",.22),-5000.,5000.):return _fail(field+".rate","Particle rate must be a finite number in cycles per second.")
			if raw.has("route") and (not _text(raw.route,80) or motion=="thermal"):return _fail(field+(".motion" if motion=="thermal" else ".route"),"A named route needs flow or oscillate motion and an existing path ID; thermal motion uses an enclosing region.")
		elif not Geometry.integer(raw.get("count",1),1,20) or raw.get("pattern","grid") not in ["grid","row","radial"]:return _fail(field+".count","Patterns need 1–20 copies and grid, row or radial layout.")
		if raw.shape in ["group","graph","spatial"] and int(raw.get("count",1))!=1:return _fail(field+".count","Repeat a primitive or procedural profile, not a whole panel or particle field.")
		if raw.shape=="graph" and not relation.is_empty():return _fail(field,"A graph is an independent supporting panel.")
		if (raw.has("overlay") or raw.has("legend")) and raw.shape!="graph":return _fail(field,"Overlay and legend belong to graph objects.")
		if raw.has("overlay") and not _text(raw.overlay,80):return _fail(field+".overlay","Overlay names another graph.")
		if raw.has("legend") and not _text(raw.legend,24):return _fail(field+".legend","Use a short curve name.")
		if raw.has("bindings") and not raw.bindings is Dictionary:return _fail(field+".bindings","Bindings must be safe numeric expressions.")
		if raw.has("overlap") and (not raw.overlap is Array or raw.overlap.size()>12 or not raw.overlap.all(func(id):return id is String)):return _fail(field+".overlap","List only named parts with intentional contact or layering.")
		if raw.has("quantity") and not raw.quantity is Dictionary:return _fail(field+".quantity","Quantity encoding must be an object.")
		if raw.shape in ["cylinder","group","graph"] and (raw.has("bindings") or raw.has("quantity")):return _fail(field,"Use beat actions or a supported primitive for this encoding.")
		records[raw.id]={"id":"o%d"%(index+1),"raw":raw,"field":field,"relation":relation,"target":str(raw.get(relation,"")),"done":false}
	for name in records:
		for target in records[name].raw.get("overlap",[]):
			if not records.has(target) or target==name:return _fail(records[name].field+".overlap","Unknown or self-referential intentional overlap.")
	var pending:=records.size()
	for iteration in records.size():
		var progress:=false
		for key in records:
			var record: Dictionary=records[key]
			if record.done:continue
			var target: Dictionary={}
			if not str(record.target).is_empty():
				if not records.has(record.target) or record.target==key:return _fail(record.field,"Unknown or self-referential placement target "+record.target+".")
				target=records[record.target]
				if not target.done:continue
				if target.raw.shape=="graph":return _fail(record.field,"A physical object cannot attach to a plot panel.")
			var raw: Dictionary=record.raw
			var size:=_size(raw,target)
			if raw.shape in ["sphere","gear","pulley","atom"] and not is_equal_approx(size.x,size.y):return _fail(record.field+".size","Sphere and gear diameters must be equal; use ellipse for an elongated body.")
			if raw.shape=="spatial" and (size.x<96. or size.y<96. or size.y>427.):return _fail(record.field+".size","Spatial panel needs at least 96 pixels in both dimensions; use larger relative units.")
			var relation: String=record.relation
			var center:=Vector2.ZERO
			var parent_key: String=""
			var root: String=str(key)
			if not target.is_empty():
				root=str(target.root)
				center=target.center
				var side: String=str(raw.get("side","right" if relation=="beside" else "top"))
				if relation in ["above","below","left","right"]:side={"above":"top","below":"bottom","left":"left","right":"right"}[relation]
				if relation in ["inside","around"]:side="center"
				record.placement_side=side
				var delta:=Vector2.ZERO
				var extent:=_extent(raw,size,deg_to_rad(float(raw.get("rotation",0.))))
				var target_angle:=deg_to_rad(float(target.get("world_angle",0.))) if relation not in ["inside","around","attach"] else 0.
				var half: Vector2=(_extent(target.raw,target.size,target_angle)+extent)*.5
				if relation in ["beside","above","below","left","right"]:
					half=(_placement_extent(target.raw,target.size,target_angle)+_placement_extent(raw,size,deg_to_rad(float(raw.get("rotation",0.)))))*.5
				var gap:=float(raw.get("clearance",0. if relation=="attach" else .12))*UNIT
				match side:
					"left":delta.x=-half.x-gap
					"right":delta.x=half.x+gap
					"top":delta.y=-half.y-gap
					"bottom":delta.y=half.y+gap
				if _default_held_phone(raw,target):
					var human_size: Vector2=target.size
					delta=Vector2(human_size.x*.17,-human_size.y*.035)
					target.held_phone=true
				if relation=="inside" and target.raw.shape!="group" and (extent.x>target.size.x+.001 or extent.y>target.size.y+.001):return _fail(record.field,"Contained part exceeds its container; preserve intended dimensions or correct the constraint.")
				# Physical attachments use the target's local axes and inherit its
				# rotation. Beside/above/below are initial presentation placement.
				if relation in ["inside","around","attach"]:
					parent_key=str(record.target)
					record.local=delta
					center+=delta.rotated(deg_to_rad(float(target.get("world_angle",0.))))
				else:center+=delta
			record.size=size;record.center=center;record.root=root;record.parent_key=parent_key
			record.world_angle=float(raw.get("rotation",0.))+(float(target.get("world_angle",0.)) if not parent_key.is_empty() else 0.)
			if parent_key.is_empty():record.local=center
			record.done=true;pending-=1;progress=true
		if pending==0:break
		if not progress:return _fail("objects","Placement relationships contain a cycle.")
	_space_siblings(records)
	return {"ok":true,"records":records}

static func _extent(raw: Dictionary,size: Vector2,angle: float) -> Vector2:
	if raw.shape in ["path","polygon","line","arrow","arch"] and raw.get("points") is Array:
		for point in raw.points:
			if _pair(point,-6.,6.):size=size.max(_vec(point).abs()*UNIT*2.)
	if raw.shape in ["sphere","gear","pulley","atom"]:return size
	if raw.shape=="ellipse":return Vector2(Vector2(cos(angle)*size.x,sin(angle)*size.y).length(),Vector2(sin(angle)*size.x,cos(angle)*size.y).length())
	return Vector2(absf(cos(angle))*size.x+absf(sin(angle))*size.y,absf(sin(angle))*size.x+absf(cos(angle))*size.y)

## Relative placement must reserve the whole repeated silhouette, not
## just one glyph at its center. Keep the exact per-part dimensions for
## containment, sockets, physical attachment and animation transforms.
static func _placement_extent(raw: Dictionary,size: Vector2,angle: float) -> Vector2:
	var base:=_extent(raw,size,angle)
	var count:=int(raw.get("count",1))
	if count<=1 or raw.shape=="particles" or raw.has("around"):return base
	var span:=Vector2.ZERO
	if raw.get("pattern","grid")=="radial":
		span=Vector2.ONE*maxf(size.x,size.y)*float(count)*.38
	else:
		var columns:=count if raw.get("pattern","grid")=="row" else ceili(sqrt(float(count)))
		var rows:=ceili(float(count)/float(columns))
		span=Vector2(float(columns-1)*(size.x+12.),float(rows-1)*(size.y+12.))
	return base+Vector2(absf(cos(angle))*span.x+absf(sin(angle))*span.y,absf(sin(angle))*span.x+absf(cos(angle))*span.y)

## Presentation siblings on the same side use disjoint tangential slots.
## Their physical descendants move with them; no attachment is changed.
static func _space_siblings(records: Dictionary) -> void:
	var buckets: Dictionary={}
	for name in records:
		var row: Dictionary=records[name]
		if row.relation not in ["beside","above","below","left","right"] or row.get("placement_side","center")=="center":continue
		var key:=JSON.stringify([row.target,row.placement_side])
		buckets.get_or_add(key,[]).append(name)
	var shifts: Dictionary={}
	for key in buckets:
		var names: Array=buckets[key]
		if names.size()<2:continue
		var horizontal: bool=records[names[0]].placement_side in ["top","bottom"]
		var extents: Array=[]
		var total:=0.
		for name in names:
			var row: Dictionary=records[name]
			var size:=_extent(row.raw,row.size,deg_to_rad(float(row.world_angle)))
			var span:=size.x if horizontal else size.y
			var center: Vector2=row.center
			var low: float=-span*.5
			var high: float=span*.5
			for child_name in records:
				var child: Dictionary=records[child_name]
				var ancestor:=str(child_name)
				while not ancestor.is_empty() and ancestor!=name:ancestor=str(records[ancestor].target)
				if ancestor!=name:continue
				var child_size:=_extent(child.raw,child.size,deg_to_rad(float(child.world_angle)))
				for offset in _offsets(child,records):
					var position: Vector2=child.center+offset.rotated(deg_to_rad(float(child.world_angle)))-center
					var coordinate:=position.x if horizontal else position.y
					var half:=child_size.x*.5 if horizontal else child_size.y*.5
					low=minf(low,coordinate-half);high=maxf(high,coordinate+half)
			extents.append([low,high]);total+=high-low
		var gap:=UNIT*.18
		total+=gap*float(names.size()-1)
		var cursor:=-total*.5
		for index in names.size():
			var offset:=cursor-float(extents[index][0])
			shifts[names[index]]=Vector2(offset,0.) if horizontal else Vector2(0.,offset)
			cursor+=float(extents[index][1])-float(extents[index][0])+gap
	for name in records:
		var row: Dictionary=records[name]
		var shift:=Vector2.ZERO
		var ancestor:=str(name)
		while not ancestor.is_empty():
			shift+=shifts.get(ancestor,Vector2.ZERO)
			ancestor=str(records[ancestor].target)
		row.center+=shift
		if str(row.parent_key).is_empty():row.local=row.center

static func _sockets(size: Vector2) -> Dictionary:
	return {"center":[0.,0.],"left":[-size.x*.5,0.],"right":[size.x*.5,0.],"top":[0.,-size.y*.5],"bottom":[0.,size.y*.5]}

static func _body(record: Dictionary,id: String,offset: Vector2,ordinal: int) -> Dictionary:
	var raw: Dictionary=record.raw
	var size: Vector2=record.size
	var palette: Array=MATERIALS[raw.get("material","abstract")]
	var body: Dictionary={"id":id,"type":"round_rect","parent":record.id,"x":offset.x-size.x*.5,"y":offset.y-size.y*.5,"width":size.x,"height":size.y,"radius":minf(18.,size.y*.15),"color":palette[1],"fill":palette[0],"stroke":2.5,"layer":mini(22,3+ordinal)}
	if raw.shape in Illustrations.TYPES:return Illustrations.build(record,id,offset,body,palette)
	match str(raw.shape):
		"group":return {"ok":true,"objects":[]}
		"rectangle":body.type="rectangle"
		"box":pass
		"sphere","ellipse","atom":
			body.type="ellipse";body.x=offset.x;body.y=offset.y
			if raw.shape=="atom":body.stroke=2.;body.fill="0e233c18"
			if raw.get("material") in ["electron","positive_charge"]:
				# Charge sign remains recognizable in monochrome and at small sizes.
				var bar: float=minf(size.x,size.y)*.24
				var stroke: float=clampf(bar*.26,1.,4.)
				var sign_parts: Array=[body,{"id":id+"_minus","type":"line","parent":record.id,"x":offset.x-bar,"y":offset.y,"width":bar*2.,"height":0.,"color":"eff7ff","stroke":stroke,"layer":body.layer+2}]
				if raw.material=="positive_charge":sign_parts.append({"id":id+"_plus","type":"line","parent":record.id,"x":offset.x,"y":offset.y-bar,"width":0.,"height":bar*2.,"color":"eff7ff","stroke":stroke,"layer":body.layer+2})
				return {"ok":true,"objects":sign_parts}
		"human":
			# A recognizable, readable silhouette built from body proportions,
			# not a generic primitive with a name. All pieces share one root.
			var w: float=size.x;var h: float=size.y
			var head: Dictionary={"id":id,"type":"ellipse","parent":record.id,"x":offset.x,"y":offset.y-h*.36,"width":w*.5,"height":h*.21,"fill":"d7a682","color":"f3cfaa","stroke":2.,"layer":body.layer+2}
			var torso: Dictionary={"id":id+"_torso","type":"round_rect","parent":record.id,"x":offset.x-w*.28,"y":offset.y-h*.23,"width":w*.56,"height":h*.42,"radius":w*.13,"fill":palette[2],"color":palette[1],"stroke":2.,"layer":body.layer+1}
			var pieces: Array=[head,torso]
			for side in [-1.,1.]:
				var suffix: String="l" if side<0. else "r"
				if side>0. and record.get("held_phone",false):
					# A bent right arm reaches the phone at the chest. Both
					# segments are part of the same moving assembly.
					var elbow: Vector2=offset+Vector2(w*.42,h*.09)
					var hand: Vector2=offset+Vector2(w*.17,-h*.035)
					pieces.append({"id":id+"_arm_"+suffix,"type":"line","parent":record.id,"x":offset.x+w*.24,"y":offset.y-h*.18,"width":w*.18,"height":h*.27,"stroke":maxf(3.,w*.13),"color":palette[1],"layer":body.layer})
					pieces.append({"id":id+"_forearm_r","type":"line","parent":record.id,"x":elbow.x,"y":elbow.y,"width":hand.x-elbow.x,"height":hand.y-elbow.y,"stroke":maxf(2.,w*.10),"color":"d7a682","layer":body.layer+2})
				else:
					pieces.append({"id":id+"_arm_"+suffix,"type":"line","parent":record.id,"x":offset.x+side*w*.24,"y":offset.y-h*.18,"width":side*w*.21,"height":h*.30,"stroke":maxf(3.,w*.13),"color":palette[1],"layer":body.layer})
				pieces.append({"id":id+"_leg_"+suffix,"type":"line","parent":record.id,"x":offset.x+side*w*.13,"y":offset.y+h*.13,"width":side*w*.10,"height":h*.34,"stroke":maxf(4.,w*.17),"color":"9caebe","layer":body.layer})
			return {"ok":true,"objects":pieces}
		"phone":
			body.fill="1c2a3b";body.color="d3dce8"
			var screen: Dictionary={"id":id+"_screen","type":"round_rect","parent":record.id,"x":offset.x-size.x*.36,"y":offset.y-size.y*.40,"width":size.x*.72,"height":size.y*.75,"radius":3.,"fill":"4b91bb","color":"9de0f5","stroke":1.,"layer":body.layer+1}
			return {"ok":true,"objects":[body,screen]}
		"valve":
			body.type="polygon";body.x=offset.x;body.y=offset.y;body.points=[[-size.x*.30,-size.y*.4],[-size.x*.30,size.y*.4],[size.x*.20,0.]];body.fill=palette[2]
			var seat: Dictionary={"id":id+"_seat","type":"line","parent":record.id,"x":offset.x+size.x*.25,"y":offset.y-size.y*.43,"width":0.,"height":size.y*.86,"stroke":3.,"color":palette[1],"layer":body.layer+1}
			return {"ok":true,"objects":[body,seat]}
		"cylinder":
			# A schematic axial cylinder: a body plus two elliptical end
			# faces. It is decorative depth, not additional physical parts.
			body.radius=minf(size.y*.25,14.)
			var cap_width:=minf(size.x*.20,size.y*.45)
			var left: Dictionary={"id":id+"_l","type":"ellipse","parent":record.id,"x":offset.x-size.x*.5+cap_width*.5,"y":offset.y,"width":cap_width,"height":size.y,"fill":palette[0],"color":palette[1],"stroke":2.,"layer":body.layer+1}
			var right:=left.duplicate(true)
			right.id=id+"_r";right.x=offset.x+size.x*.5-cap_width*.5;right.fill=palette[2]
			body.x=offset.x-size.x*.5+cap_width*.5;body.width=size.x-cap_width
			body.paint={"kind":"linear","color":palette[2],"angle":90.}
			return {"ok":true,"objects":[body,left,right]}
		"pulley":
			if raw.has("bindings") or raw.has("quantity"):return _fail(record.field,"A pulley is a fixed-size mechanical profile; use group actions.")
			body.type="ellipse";body.x=offset.x;body.y=offset.y;body.stroke=3.
			var hub: Dictionary={"id":id+"_hub","type":"ellipse","parent":record.id,"x":offset.x,"y":offset.y,"width":size.x*.28,"height":size.y*.28,"fill":palette[2],"color":palette[1],"stroke":2.,"layer":body.layer+1}
			var mark: Dictionary={"id":id+"_mark","type":"line","parent":record.id,"x":offset.x+size.x*.17,"y":offset.y,"width":size.x*.27,"height":0.,"stroke":3.,"color":palette[1],"layer":body.layer+1}
			return {"ok":true,"objects":[body,hub,mark]}
		"gear","spring":
			var profile: Dictionary
			if raw.shape=="gear":profile=Geometry.profile({"kind":"gear","radius":size.x*.5,"teeth":raw.get("teeth",12)})
			else:profile=Geometry.profile({"kind":"spring","length":size.x,"amplitude":size.y*.5,"turns":raw.get("turns",6),"samples":57})
			if not profile.ok:return _fail(record.field,profile.error)
			body.type=profile.type;body.points=profile.points;body.x=offset.x-(size.x*.5 if raw.shape=="spring" else 0.);body.y=offset.y
			if raw.shape=="spring":body.erase("fill");body.stroke=4.
		"line","arrow":
			body.type=raw.shape;body.x=offset.x-size.x*.5;body.y=offset.y;body.height=0.;body.stroke=4.;body.erase("fill")
			if raw.has("points"):
				if not raw.points is Array or raw.points.size()!=2 or not raw.points.all(func(p):return _pair(p,-6.,6.)):return _fail(record.field+".points","A line or arrow needs exactly two local endpoints.")
				var a:=_vec(raw.points[0])*UNIT;var b:=_vec(raw.points[1])*UNIT
				body.x=offset.x+a.x;body.y=offset.y+a.y;body.width=b.x-a.x;body.height=b.y-a.y
		"polygon","path":
			if not raw.get("points") is Array or raw.points.size()<2 or raw.points.size()>64 or not raw.points.all(func(p):return _pair(p,-6.,6.)):return _fail(record.field+".points","Use 2–64 local design-unit points.")
			body.type=raw.shape;body.points=raw.points.map(func(p):return [float(p[0])*UNIT,float(p[1])*UNIT]);body.x=offset.x;body.y=offset.y
			if raw.shape=="path":body.erase("fill");body.stroke=4.
		"component":
			body.type="component";body.symbol=raw.get("symbol","");body.erase("fill")
		"particles":
			body.type="particles";body.count=raw.get("count",12);body.motion=raw.get("motion","flow" if raw.has("route") else "thermal");body.carrier=raw.get("carrier","packet");body.radius=5.;body.rate=raw.get("rate",.22);body.erase("fill")
			if body.motion!="thermal" and not raw.has("route"):
				body.x=offset.x-size.x*.5;body.y=offset.y;body.points=[[0.,0.],[size.x,0.]]
		"spatial":
			body.type="spatial";body.spatial=raw.get("geometry",{});body.erase("fill")
		"custom":
			var custom: Variant=raw.get("geometry")
			if not custom is Dictionary or custom.get("type") in ["group","camera","text","value","equation","graph"] or ["id","parent","anchor","follow","connection","route","start","end"].any(func(f):return custom.has(f)):return _fail(record.field+".geometry","Custom geometry is a bounded V2 primitive, not an independent scene, label or executable.")
			if not Document._number(custom.get("x",0.),-1920.,1920.) or not Document._number(custom.get("y",0.),-1920.,1920.):return _fail(record.field+".geometry","Custom offsets must be finite.")
			body=custom.duplicate(true);body.id=id;body.parent=record.id
			body.x=float(body.get("x",0.))+offset.x;body.y=float(body.get("y",0.))+offset.y
		_:
			return _fail(record.field,"Unsupported physical primitive.")
	if raw.shape in ["box","rectangle","sphere","ellipse","gear","polygon"] and not raw.get("material","abstract") in ["schematic","abstract","rubber"]:
		body.paint={"kind":"linear","color":palette[2],"angle":-45.}
	if raw.has("quantity"):body.quantity=raw.quantity.duplicate(true) if raw.quantity is Dictionary else raw.quantity
	if raw.has("bindings"):body.bindings=raw.bindings.duplicate(true)
	return {"ok":true,"objects":[body]}

static func _offsets(record: Dictionary,records: Dictionary) -> Array[Vector2]:
	var raw: Dictionary=record.raw
	var count:=1 if raw.shape=="particles" else int(raw.get("count",1))
	var result: Array[Vector2]=[]
	if record.relation=="around" and raw.shape=="path":
		result.append(Vector2.ZERO)
		return result
	if record.relation=="around":
		var target: Dictionary=records[record.target]
		var parent_size: Vector2=target.size
		var size: Vector2=record.size
		for index in count:
			var a:=TAU*float(index)/float(count)-PI*.5
			result.append(Vector2(cos(a)*maxf(0.,parent_size.x*.43-size.x*.5),sin(a)*maxf(0.,parent_size.y*.43-size.y*.5)))
	elif raw.get("pattern","grid")=="radial" and count>1:
		for index in count:result.append(Vector2.from_angle(TAU*float(index)/float(count))*maxf(record.size.x,record.size.y)*float(count)*.19)
	else:
		var cols:=count if raw.get("pattern")=="row" else ceili(sqrt(float(count)))
		var rows:=ceili(float(count)/float(cols))
		for index in count:result.append(Vector2((float(index%cols)-float(cols-1)*.5)*(record.size.x+12.),(floor(float(index)/float(cols))-float(rows-1)*.5)*(record.size.y+12.)))
	return result

static func _key(object: Dictionary,channel: String,at: float,value: float) -> void:
	var tracks: Dictionary=object.get_or_add("tracks",{})
	var keys: Array=tracks.get_or_add(channel,[])
	if not keys.is_empty() and is_equal_approx(float(keys[-1][0]),at):keys[-1]=[at,value]
	else:keys.append([at,value])

static func _current(object: Dictionary,channel: String) -> float:
	var keys: Array=object.get("tracks",{}).get(channel,[])
	return float(keys[-1][1]) if not keys.is_empty() else float(object.get(channel,1. if channel in ["alpha","scale"] else 0.))

static func _animate(object: Dictionary,channel: String,start: float,end: float,value: float) -> bool:
	if object.get("bindings",{}).has(channel):return false
	var old:=_current(object,channel)
	var keys: Array=object.get("tracks",{}).get(channel,[])
	if not keys.is_empty() and (float(keys[-1][0])>start+.00001 or keys.size()>=22):return false
	if keys.is_empty() and start>0.:_key(object,channel,0.,old)
	_key(object,channel,start,old);_key(object,channel,end,value)
	return true

static func _visibility(object: Dictionary,at: float,show: bool) -> void:
	if at==0.:object.alpha=1. if show else 0.
	else:
		# Visibility is a narration event, not an animation that starts after
		# the first spoken words. A millisecond transition avoids an invalid
		# duplicate timestamp while ensuring the next beat starts visibly.
		_animate(object,"alpha",maxf(0.,at-.001),at,1. if show else 0.)

static func _fit_font(text: String,width: float) -> int:
	for size in range(29,21,-1):
		if ThemeDB.fallback_font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1.,size).x<=width-8.:return size
	return 0

static func _graph(record: Dictionary,region: Rect2) -> Dictionary:
	var raw: Dictionary=record.raw
	if not _pair(raw.get("range"),-5000.,5000.) or float(raw.range[1])<=float(raw.range[0]):return _fail(record.field+".range","Graph requires an increasing domain.")
	if not _text(raw.get("x_label"),36) or not _text(raw.get("y_label"),36):return _fail(record.field,"Graph axes need quantity names and units.")
	var graph: Dictionary={"id":record.id,"type":"graph","x":region.position.x,"y":region.position.y,"width":region.size.x,"height":region.size.y,"x_min":raw.range[0],"x_max":raw.range[1],"x_label":raw.x_label,"y_label":raw.y_label,"stroke":4.,"color":"46dfc1"}
	if raw.has("model"):
		if raw.has("function") or raw.has("points") or raw.has("y_range") or not raw.model is String or not raw.get("argument") is String:return _fail(record.field,"A shared-model graph needs quantity and argument names; display bounds are derived.")
		graph.model={"quantity":raw.model,"argument":raw.argument,"auto_y":true}
	elif raw.has("function"):
		if not raw.function is String or not _pair(raw.get("y_range"),-5000.,5000.) or float(raw.y_range[1])<=float(raw.y_range[0]):return _fail(record.field,"A standalone formula graph needs a safe expression and increasing y_range. Prefer a shared model.")
		graph.function=raw.function;graph.y_min=raw.y_range[0];graph.y_max=raw.y_range[1]
	elif raw.has("points"):
		if not Document._valid_points(raw.points) or not _pair(raw.get("y_range"),-5000.,5000.) or float(raw.y_range[1])<=float(raw.y_range[0]):return _fail(record.field,"Empirical plots need valid measurements and display range.")
		graph.points=raw.points.duplicate(true);graph.y_min=raw.y_range[0];graph.y_max=raw.y_range[1]
	else:return _fail(record.field,"Graph requires a shared model, a formula or empirical data.")
	return {"ok":true,"object":graph}

static func _model_unit(model: Dictionary,name: String) -> String:
	var definitions: Variant=model.get("derived",{})
	if not definitions is Dictionary:return ""
	var definition: Variant=definitions.get(name,{})
	return str(definition.get("unit","")) if definition is Dictionary else ""

## A shared plot plane must have a single meaning for both axes.
static func _graph_planes(graphs: Array,records: Dictionary,model: Dictionary) -> Dictionary:
	var planes: Dictionary={}
	var groups: Dictionary={}
	if graphs.size()>4:return _fail("objects","At most four graph traces per semantic scene.")
	for name in graphs:
		var raw: Dictionary=records[name].raw
		var base: String=str(raw.get("overlay",name))
		if base not in graphs or (raw.has("overlay") and (base==name or records[base].raw.has("overlay"))):return _fail(records[name].field+".overlay","Name a primary graph; chained or cyclic overlays are unsupported.")
		planes[records[name].id]=records[base].id
		groups.get_or_add(base,[]).append(name)
	for base in groups:
		var members: Array=groups[base]
		if members.size()==1:continue
		var primary: Dictionary=records[base].raw
		if not primary.get("model") is String:return _fail(records[base].field,"Shared overlays require model-derived quantities.")
		var expected_unit:=_model_unit(model,primary.model)
		var names: Array=[]
		for name in members:
			var raw: Dictionary=records[name].raw
			if not raw.get("model") is String or raw.get("argument")!=primary.get("argument") or raw.get("range")!=primary.get("range") or raw.get("x_label")!=primary.get("x_label") or raw.get("y_label")!=primary.get("y_label"):return _fail(records[name].field,"Overlay curves need the same model argument, domain and axis meanings.")
			if _model_unit(model,raw.model)!=expected_unit:return _fail(records[name].field,"Overlay quantities use different units; use independent panels.")
			var legend: String=str(raw.get("legend",raw.get("label",raw.model)))
			if not _text(legend,24) or legend in names:return _fail(records[name].field+".legend","Overlay curves need unique names of at most 24 characters.")
			names.append(legend)
	return {"ok":true,"planes":planes,"groups":groups}

## Union actual model-derived display ranges after beat sweeps exist.
static func _shared_graph_ranges(scene: Dictionary,groups: Dictionary,records: Dictionary,by_id: Dictionary) -> Dictionary:
	if not groups.values().any(func(members):return members.size()>1):return {"ok":true}
	var normalized:=Document.normalize_authoring_scene(scene)
	if not normalized.ok:return normalized
	var compiled: Dictionary={}
	for object in normalized.scene.objects:
		if object.type=="graph":compiled[object.id]=object
	for members in groups.values():
		if members.size()<2:continue
		var low:=INF
		var high:=-INF
		for name in members:
			var item: Dictionary=compiled[records[name].id]
			low=minf(low,float(item.y_min));high=maxf(high,float(item.y_max))
		for name in members:
			var item: Dictionary=by_id[records[name].id]
			item.y_min=low;item.y_max=high;item.model.erase("auto_y")
	return {"ok":true}

static func _fit_art(scene: Dictionary,art: Dictionary,region: Rect2) -> Dictionary:
	# Sample the real geometry evaluator at event edges and midpoints. This is
	# conservative sampled evidence, not a proof for arbitrary formulas.
	var player:=Player.new()
	if not player.load_scene(scene):return _fail("geometry",str(Document.compile(scene).get("error","Scene could not be compiled.")))
	var times:=Document.layout_sample_times(player.scene)
	var base:=times.duplicate()
	for i in range(1,base.size()):times.append((base[i-1]+base[i])*.5)
	times.sort()
	var bounds:=Rect2()
	var found:=false
	for at in times:
		player.seek(at)
		for item: Dictionary in player.ordered:
			if item.type in ["group","camera","graph","text","value","equation"]:continue
			var pose: Dictionary=player.object_pose(item)
			if float(pose.alpha)<.01:continue
			var transform: Transform2D=pose.transform
			var visual: Rect2=transform*(player.visual_bounds(item) as Rect2)
			visual=visual.grow(maxf(3.,player.property(item,"stroke")*transform.x.length()))
			if not visual.position.is_finite() or not visual.size.is_finite():return _fail("layout","Nonfinite visible geometry.")
			bounds=visual if not found else bounds.merge(visual);found=true
	if not found or not bounds.has_area():return _fail("layout","No visible physical geometry to frame.")
	bounds=bounds.grow(12.)
	var gain:=minf(4.,minf(region.size.x/bounds.size.x,region.size.y/bounds.size.y))
	if gain<.12:return _fail("layout","Assembly is too dense to frame. Split distinct relationships into successive views.")
	var offset:=region.get_center()-bounds.get_center()*gain
	art.x=offset.x;art.y=offset.y;art.scale=gain
	return {"ok":true,"samples":times.size(),"gain":gain,"bounds":[bounds.position.x,bounds.position.y,bounds.size.x,bounds.size.y],"region":[region.position.x,region.position.y,region.size.x,region.size.y],"coverage":"sampled event boundaries and interval midpoints; arbitrary continuous extrema are not guaranteed"}

static func _compile(source: Dictionary,exact_narration: String) -> Dictionary:
	if not _known(source,["title","objects","beats","links","model","circuit","raw_scene","director","visual_story"]):return _fail("plan","Unknown root field. Use title, objects, beats, optional links/model/circuit.")
	if not source.get("visual_story",false) is bool:return _fail("visual_story","Visual story mode must be boolean.")
	if not _text(source.get("title"),80):return _fail("title","A readable title is required.")
	var beats: Variant=source.get("beats")
	if not beats is Array or beats.is_empty() or beats.size()>MAX_BEATS:return _fail("beats","Use 1–12 teaching beats.")
	var narration: Array[String]=[]
	for i in beats.size():
		var beat: Variant=beats[i]
		if not beat is Dictionary or not _known(beat,["say"]+Contract.BEAT_FIELDS):return _fail("beats[%d]"%i,"Unknown beat field or malformed beat.")
		for field in ["focus","show","hide","actions","annotations"]:
			if not beat.get(field,[]) is Array:return _fail("beats[%d].%s"%[i,field],"Expected an array.")
		if not _text(beat.get("say"),900):return _fail("beats[%d].say"%i,"A short complete spoken clause is required.")
		if beat.get("intent","process" if not beat.get("actions",[]).is_empty() else "static_relationship") not in INTENTS:return _fail("beats[%d].intent"%i,"Unknown teaching intent.")
		if beat.get("view","auto") not in ["auto","overview","closeup"]:return _fail("beats[%d].view"%i,"View is auto, overview or closeup.")
		if beat.has("shot") and (not source.has("director") or beat.shot not in ["front","side","top","isometric"]):return _fail("beats[%d].shot"%i,"Native director shot is front, side, top or isometric.")
		narration.append(beat.say)
	var script: String=" ".join(narration)
	var spaces:=RegEx.create_from_string("\\s+")
	if script.length()<20 or script.length()>6000:return _fail("beats","Complete narration must contain 20–6000 characters.")
	if not exact_narration.is_empty() and spaces.sub(script," ",true).strip_edges()!=spaces.sub(exact_narration," ",true).strip_edges():return _fail("beats.say","Exact narration mode must preserve every submitted word in order.")
	var paced:=Pacing.expand(source)
	if not paced.ok:return paced
	var result:=_compile_staged(paced.source,script,paced.receipt)
	if result.get("ok",false):result.receipt.pacing=paced.receipt
	else:result=Pacing.remap_failure(result,paced.receipt)
	return result

static func _compile_staged(source: Dictionary,script: String,pacing: Dictionary) -> Dictionary:
	var beats: Array=source.beats
	if source.get("director") is Dictionary and not source.director.is_empty():
		var directed:=Director.compile(source,pacing)
		if not directed.ok:return directed
		return _slide(source.title,script,directed.beats,directed.scene,directed.records,directed.receipt)
	if source.has("raw_scene"):
		if source.has("objects") or source.has("links") or source.has("model") or source.has("circuit"):return _fail("raw_scene","Choose semantic objects or one explicitly custom V2 scene.")
		var raw_scene: Variant=source.raw_scene
		if not raw_scene is Dictionary or raw_scene.get("version")!=2:return _fail("raw_scene","Custom scene must use the existing bounded V2 renderer.")
		var checked:=Document.normalize_authoring_scene(raw_scene)
		if not checked.ok:return _fail("raw_scene",checked.error)
		var admitted:=Document.compile(checked.scene)
		if not admitted.ok:return _fail("raw_scene",admitted.error)
		var empty_records: Dictionary={}
		for item: Dictionary in checked.scene.objects:empty_records[item.id]={"id":item.id,"body_id":item.id}
		for beat: Dictionary in beats:
			if not _valid_ids(beat.get("focus",[]),empty_records) or not beat.get("actions",[]).is_empty() or not beat.get("show",[]).is_empty() or not beat.get("hide",[]).is_empty() or not beat.get("annotations",[]).is_empty():return _fail("raw_scene.beats","Custom escape hatch supplies its own geometry and choreography; only narration, focus and intent belong in beats.")
		return _slide(source.title,script,beats,checked.scene,empty_records,{"escape_hatch":true,"object_count":checked.scene.objects.size(),"pacing":pacing})
	var raw_objects: Variant=source.get("objects")
	if not raw_objects is Array or raw_objects.is_empty() or raw_objects.size()>MAX_OBJECTS:return _fail("objects","Use 1–24 semantic objects; repeated details are expanded locally.")
	# Compile compact spatial subassemblies before ordinary planar layout.
	# Qualified part IDs remain semantic identities; runtime focus resolves
	# to the native panel, while actions and visibility affect exact nodes.
	var spatial_aliases: Dictionary={}
	var spatial_receipts: Dictionary={}
	var expanded_objects: Array=raw_objects.duplicate(true)
	for raw in expanded_objects:
		if not raw is Dictionary or not raw.get("shape") is String or raw.shape!="spatial" or not raw.get("geometry") is Dictionary or not raw.geometry.has("parts"):continue
		if not _text(raw.get("id"),80) or "/" in raw.id:return _fail("objects.spatial","Spatial panel name cannot contain /.")
		var expanded:=SpatialSemantic.compile(raw.geometry,raw.id,beats,BEAT_SECONDS)
		if not expanded.ok:return expanded
		raw.geometry=expanded.geometry;spatial_aliases.merge(expanded.aliases);spatial_receipts[raw.id]=expanded.receipt
	var resolved:=_resolve_records(expanded_objects)
	if not resolved.ok:return resolved
	var records: Dictionary=resolved.records
	var duration:=float(beats.size())*BEAT_SECONDS
	var model: Variant=source.get("model",{})
	if not model is Dictionary or not _known(model,["parameters","derived","simulation"]):return _fail("model","Use bounded parameters, derived expressions and optional simulation clock.")
	for field in model:
		if not model[field] is Dictionary:return _fail("model."+field,"Expected a dictionary.")
	var annotation_errors:=Annotations.preflight(beats,model)
	if not annotation_errors.is_empty():
		var first: Dictionary=annotation_errors[0]
		return _fail(str(first.field),str(first.message)).merged({"issues":annotation_errors},true)
	var scene: Dictionary={"version":2,"title":source.title,"duration":duration,"loop":false,"objects":[]}
	for field in model:scene[field]=model[field].duplicate(true)
	var art: Dictionary={"id":"art","type":"group","presentation_group":true}
	var physical: Array=[]
	var graphs: Array=[]
	for name in records:
		if records[name].raw.shape=="graph":graphs.append(name)
		else:physical.append(name)
	var graph_plan:=_graph_planes(graphs,records,model)
	if not graph_plan.ok:return graph_plan
	var graph_planes: Dictionary=graph_plan.planes
	var graph_groups: Dictionary=graph_plan.groups
	if graph_groups.size()>2 or (not physical.is_empty() and graph_groups.size()>1):return _fail("objects","Use one plot plane beside artwork or two independent plot planes.")
	beats=beats.duplicate(true)
	var automatic_labels:=_automatic_annotations(beats,records,spatial_aliases)
	var has_annotations: bool=beats.any(func(b):return not b.get("annotations",[]).is_empty() or b.get("focus",[]).any(func(id):return records.has(id) and records[id].raw.has("label")))
	var bottom:=SemanticLayout.ANNOTATION_ART_BOTTOM if has_annotations else 480.
	var art_region:=Rect2(30.,98.,900.,bottom-98.)
	if not physical.is_empty() and not graphs.is_empty():art_region.size.x=438.
	# A standalone native region is a presentation viewport, not a physical
	# model dimension. Give its camera the full allocated aspect ratio.
	if physical.size()==1 and spatial_receipts.has(physical[0]):
		var panel: Dictionary=records[physical[0]]
		if panel.relation.is_empty() and not panel.raw.has("bindings"):
			panel.size=art_region.size-Vector2(36.,36.)
	if not physical.is_empty():scene.objects.append(art)
	var by_id: Dictionary={"art":art}
	var roots: Array=[]
	var bounds: Dictionary={}
	for name in physical:
		var record: Dictionary=records[name]
		var root: String=record.root
		if root not in roots:roots.append(root)
		var offsets:=_offsets(record,records)
		if record.relation=="around" and beats.any(func(beat):return beat.get("actions",[]).any(func(action):return action is Dictionary and action.get("op") is String and action.op=="follow" and action.get("target") is String and action.target==name)):
			offsets=[Vector2.ZERO]
		record.offsets=offsets
		var radius: float=(record.size as Vector2).length()*.5
		for shift in offsets:
			var center: Vector2=record.center+shift.rotated(deg_to_rad(record.world_angle))
			var rect:=Rect2(center-Vector2.ONE*radius,Vector2.ONE*radius*2.)
			bounds[root]=rect if not bounds.has(root) else (bounds[root] as Rect2).merge(rect)
	# Pack independent assemblies; maintain common units and every local
	# physical relation. No per-object nonuniform scaling.
	var positions: Dictionary={}
	var columns:=mini(3,maxi(1,ceili(sqrt(float(roots.size())*1.3))))
	var y:=0.
	for row in ceili(float(roots.size())/float(columns)):
		var x:=0.;var row_height:=0.
		for column in columns:
			var index:=row*columns+column
			if index>=roots.size():break
			var root: String=roots[index]
			var rect: Rect2=bounds[root]
			positions[root]=Vector2(x,y)-rect.position
			x+=rect.size.x+40.;row_height=maxf(row_height,rect.size.y)
		y+=row_height+36.
	for name in physical:
		var record: Dictionary=records[name]
		var parent_key: String=record.parent_key
		var pos: Vector2=record.local if not parent_key.is_empty() else record.center+positions[record.root]
		record.initial_position=pos
		record.absolute_center=record.center+positions[record.root]
		var group: Dictionary={"id":record.id,"type":"group","parent":"art" if parent_key.is_empty() else records[parent_key].id,"x":pos.x,"y":pos.y,"rotation":record.raw.get("rotation",0.),"sockets":_sockets(record.size)}
		if record.raw.get("pivot","center")!="center":
			var local_pivot:=_vec(group.sockets[record.raw.pivot])
			var anchor_position:=pos+local_pivot.rotated(deg_to_rad(float(group.rotation)))
			group.pivot=[local_pivot.x,local_pivot.y]
			group.x=anchor_position.x;group.y=anchor_position.y
		scene.objects.append(group);by_id[group.id]=group
		var ordinal:=0
		var ancestor:=parent_key
		while not ancestor.is_empty():ordinal+=2;ancestor=records[ancestor].parent_key
		for index in record.offsets.size():
			var body_id: String=record.id+"_b"+str(index+1)
			var generated:=_body(record,body_id,record.offsets[index],ordinal)
			if not generated.ok:return generated
			if index==0:record.body_id=body_id if not generated.objects.is_empty() else record.id
			for body: Dictionary in generated.objects:
				scene.objects.append(body);by_id[body.id]=body
	for index in graphs.size():
		var record: Dictionary=records[graphs[index]]
		var region:=Rect2(30.,98.,900.,bottom-98.)
		if not physical.is_empty():region=Rect2(490.,98.,440.,bottom-98.)
		elif graph_groups.size()==2:region=Rect2(30.+float(graph_groups.keys().find(record.raw.get("overlay",graphs[index])))*460.,98.,440.,bottom-98.)
		var graph:=_graph(record,region)
		if not graph.ok:return graph
		record.body_id=record.id
		var members: Array=graph_groups[record.raw.get("overlay",graphs[index])]
		if members.size()>1:
			graph.object.legend=str(record.raw.get("legend",record.raw.get("label",record.raw.model)))
			graph.object.color=["46dfc1","ffc671","c4a2ff","86b6ff"][members.find(graphs[index])]
		elif record.raw.has("legend"):graph.object.legend=record.raw.legend
		scene.objects.append(graph.object);by_id[record.id]=graph.object
	var links: Variant=source.get("links",[])
	if not links is Array or links.size()>18:return _fail("links","Use at most eighteen connected paths.")
	var components: Array=[]
	var connections: Array=[]
	var belts: Array=[]
	for name in physical:
		var record: Dictionary=records[name]
		if record.raw.shape=="component":components.append(record.body_id)
	for index in links.size():
		var link: Variant=links[index]
		if not link is Dictionary or not _known(link,Contract.LINK_FIELDS) or not records.has(link.get("from")) or not records.has(link.get("to")) or link.from==link.to:return _fail("links[%d]"%index,"Connected path needs two distinct declared objects.")
		var link_id: String="link%d"%(index+1)
		if link.get("route","straight")=="belt":
			if source.get("circuit",false) or link.has("from_socket") or link.has("to_socket"):return _fail("links","A mechanical belt cannot be an electrical terminal connection.")
			var built:=Mechanical.belt(records[link.from],records[link.to],link_id)
			if not built.ok:return built
			built.from=link.from;built.to=link.to
			belts.append(built);scene.objects.append(built.object);by_id[link_id]=built.object
			if link.has("id"):
				if not _text(link.id,80) or records.has(link.id):return _fail("links.id","Link names must be unique.")
				records[link.id]={"id":link_id,"body_id":link_id,"raw":{"shape":"path"}.merged({"label":link.label} if link.get("label") is String and not str(link.label).is_empty() else {}),"field":"links[%d]"%index}
			continue
		var endpoints: Dictionary={}
		for field in ["from","to"]:
			var target: Dictionary=records[link[field]]
			if target.raw.shape=="graph":return _fail("links","A physical connection cannot terminate at a graph.")
			var socket: String=str(link.get(field+"_socket","right" if field=="from" else "left"))
			var endpoint_id: String=target.id
			if socket in ["terminal_a","terminal_b"]:
				if target.raw.shape!="component":return _fail("links","Electrical terminals belong to component symbols.")
				endpoint_id=target.body_id
			endpoints[field]={"object":endpoint_id,"socket":socket}
		var line: Dictionary={"id":link_id,"type":"path","parent":"art","color":"b9d8e6","stroke":4.,"layer":1,"connection":{"from":endpoints.from,"to":endpoints.to,"route":link.get("route","straight")}}
		scene.objects.append(line);by_id[link_id]=line;connections.append(link_id)
		if link.has("id"):
			if not _text(link.id,80) or records.has(link.id):return _fail("links.id","Link names must be unique.")
			records[link.id]={"id":link_id,"body_id":link_id,"raw":{"shape":"path"}.merged({"label":link.label} if link.get("label") is String and not str(link.label).is_empty() else {}),"field":"links[%d]"%index}
	if not source.get("circuit",false) is bool:return _fail("circuit","Circuit flag must be boolean.")
	if source.get("circuit",false):scene.topology={"closed":true,"components":components,"connections":connections}
	for name in physical:
		var record: Dictionary=records[name]
		if record.raw.shape=="particles" and record.raw.has("route"):
			var route: Variant=record.raw.route
			if not records.has(route) or records[route].raw.shape!="path":return _fail(record.field+".route","Particles must follow an existing path or named connection.")
			var particle: Dictionary=by_id[record.body_id]
			particle.erase("parent");particle.erase("points");particle.erase("x");particle.erase("y");particle.route=records[route].body_id
			record.id=record.body_id
	# Register subpart aliases only after planar packing and wire construction.
	for alias in spatial_aliases:
		var panel: String=str(alias).get_slice("/",0)
		if records.has(alias) or not records.has(panel):return _fail("spatial.alias","Conflicting qualified part name.")
		var panel_record: Dictionary=records[panel]
		records[alias]={"id":panel_record.id,"body_id":panel_record.body_id,"raw":{"shape":"spatial","material":panel_record.raw.get("material","abstract")},"spatial_part":spatial_aliases[alias]}
	# Visibility and action compilation use beat indices, never guessed audio
	# durations. Every supported transition is deterministic on seek/replay.
	var deferred: Dictionary={}
	for i in beats.size():
		var beat: Dictionary=beats[i]
		for field in ["focus","show","hide"]:
			if not _valid_ids(beat.get(field,[]),records):return _fail("beats[%d].%s"%[i,field],"Unknown semantic reference or too many targets.")
		for id in beat.get("show",[]):
			if not records[id].has("spatial_part") and not deferred.has(id):deferred[id]=i
	for name in deferred:
		if int(deferred[name])>0:by_id[records[name].id].alpha=0.
	var sweeps: Dictionary={}
	var followers: Dictionary={}
	var annotation_count:=0
	var annotation_targets: Array=[]
	for i in beats.size():
		var beat: Dictionary=beats[i]
		var at:=float(i)*BEAT_SECONDS
		for id in beat.get("show",[]):
			if id in beat.get("hide",[]):return _fail("beats[%d]"%i,"Cannot show and hide the same part together.")
			if not records[id].has("spatial_part"):_visibility(by_id[records[id].id],at,true)
		for id in beat.get("hide",[]):
			if not records[id].has("spatial_part"):_visibility(by_id[records[id].id],at,false)
		var actions: Variant=beat.get("actions",[])
		if not actions is Array or actions.size()>8:return _fail("beats[%d].actions"%i,"Use at most eight coordinated actions per beat.")
		for action in actions:
			if action is Dictionary and action.get("target") is String and spatial_aliases.has(action.target):continue
			if not action is Dictionary or not _known(action,["op","target","by","factor","to","direction","distance","quantity","path","from","orient","points"]):return _fail("beats[%d].actions"%i,"Unknown action fields.")
			var op: String=str(action.get("op",""))
			if op=="sweep":
				var quantity: String=str(action.get("quantity",""))
				var params: Dictionary=scene.get("parameters",{})
				if not params.has(quantity) or not params[quantity] is Array or params[quantity].size()!=3 or not params[quantity].all(func(v):return Document._number(v,-5000.,5000.)) or not Document._number(action.get("to"),float(params[quantity][1]),float(params[quantity][2])):return _fail("beats[%d].sweep"%i,"Sweep must target a declared bounded parameter.")
				var list: Array=sweeps.get_or_add(quantity,[])
				if not list.is_empty() and is_equal_approx(float(list[-1].at),at):
					if not is_equal_approx(float(list[-1].to),float(action.to)):return _fail("beats[%d].sweep"%i,"Conflicting changes to a shared parameter.")
				else:list.append({"at":at,"to":float(action.to)})
				continue
			var target: Variant=action.get("target")
			if not target is String or not records.has(target):return _fail("beats[%d].actions"%i,"Action requires an existing semantic object.")
			var record: Dictionary=records[target]
			var object: Dictionary=by_id[record.id]
			var end:=at+BEAT_SECONDS*.92
			for span in pacing.get("motion_spans",[]):
				if int(span.compiled_index)==i and span.operation==op and span.target==target:
					end=at+BEAT_SECONDS*(float(span.span_beats)-.08)
					break
			match op:
				"flow":
					if record.raw.shape!="particles" or object.get("type")!="particles" or not object.has("route") or not action.get("path") is String or not records.has(action.path) or object.route!=records[action.path].body_id:return _fail("beats[%d].actions"%i,"Flow activates particles on their existing declared route; use separate fields for separate routes.")
					_visibility(object,at,true)
				"follow":
					if object.type!="group" or object.has("pivot") or not record.has("initial_position") or not action.get("path") is String or not records.has(action.path) or not Document._number(action.get("to"),0.,1.) or not Document._number(action.get("from",0.),0.,1.) or not action.get("orient",false) is bool:return _fail("beats[%d].follow"%i,"Follow needs an independent assembly, an existing path and progress in 0..1.")
					var path: Dictionary=records[action.path]
					if not str(record.parent_key).is_empty() and (record.relation!="around" or path.get("parent_key","")!=record.parent_key):return _fail("beats[%d].follow"%i,"Attached followers need a shared orbit parent; detach a mechanically fixed part explicitly.")
					if target==action.path or not by_id.has(path.body_id) or by_id[path.body_id].type!="path" or object.get("tracks",{}).has("x") or object.get("tracks",{}).has("y"):return _fail("beats[%d].follow"%i,"Follow cannot target itself, a non-path or an independently translated object.")
					if followers.has(target):
						var previous: Dictionary=followers[target]
						if previous.path!=path.body_id or previous.orient!=action.get("orient",false) or (action.has("from") and not is_equal_approx(float(action.from),float(previous.events[-1].to))):return _fail("beats[%d].follow"%i,"Keep the same route and continuous progress between beats.")
					else:followers[target]={"path":path.body_id,"orient":action.get("orient",false),"initial":float(action.get("from",0.)),"events":[]}
					followers[target].events.append({"at":at,"to":float(action.to),"duration":end-at})
					if action.has("quantity"):
						var quantity: Variant=action.quantity
						var params: Dictionary=scene.get("parameters",{})
						if not quantity is String or not params.has(quantity) or not params[quantity] is Array or params[quantity].size()!=3 or not params[quantity].all(func(v):return Document._number(v,-5000.,5000.)) or not is_equal_approx(float(params[quantity][1]),0.) or not is_equal_approx(float(params[quantity][2]),1.):return _fail("beats[%d].follow"%i,"Shared path progress must name a parameter with range 0..1.")
						var linked: Array=sweeps.get_or_add(quantity,[])
						if not linked.is_empty() and is_equal_approx(float(linked[-1].at),at):
							if not is_equal_approx(float(linked[-1].to),float(action.to)) or not is_equal_approx(float(linked[-1].get("duration",BEAT_SECONDS*.92)),end-at):return _fail("beats[%d].follow"%i,"Path and shared model disagree about progress or timing.")
						else:linked.append({"at":at,"to":float(action.to),"duration":end-at})
				"rotate","hinge":
					if object.type!="group" or not Document._number(action.get("by"),-1440.,1440.) or not _animate(object,"rotation",at,end,_current(object,"rotation")+float(action.by)):return _fail("beats[%d].rotate"%i,"Rotate a physical assembly by finite degrees, once per beat.")
				"expand","compress","scale":
					if object.type!="group" or not Document._number(action.get("factor"),.1,4.) or not _animate(object,"scale",at,end,_current(object,"scale")*float(action.factor)):return _fail("beats[%d].scale"%i,"Scale a physical assembly by a bounded factor; no competing channels.")
				"move","approach":
					if object.type!="group" or not record.has("initial_position") or followers.has(target):return _fail("beats[%d].move"%i,"Move a physical assembly without conflicting route motion.")
					var delta:=Vector2.ZERO
					if action.has("to"):
						if object.has("pivot") or not records.has(action.to) or not records[action.to].has("absolute_center") or not str(record.parent_key).is_empty():return _fail("beats[%d].move"%i,"Move-to needs a root part and an existing fixed physical target.")
						var destination: Dictionary=records[action.to]
						var dest_object: Dictionary=by_id[destination.id]
						if not str(destination.parent_key).is_empty() or dest_object.has("follow") or dest_object.has("anchor") or ["x","y","scale","rotation"].any(func(channel):return dest_object.get("tracks",{}).has(channel) or dest_object.get("bindings",{}).has(channel)) or actions.any(func(other):return other is Dictionary and str(other.get("target",""))==str(action.to) and other.get("op") in ["move","approach","rotate","hinge","follow","scale","expand","compress"]):return _fail("beats[%d].move"%i,"A moving/attached destination requires an explicit dependent motion model.")
						var origin:=Vector2(_current(object,"x"),_current(object,"y"))
						var endpoint: Vector2=destination.absolute_center
						if op=="approach":
							var separation:=origin-endpoint
							if separation.length_squared()<.01:separation=Vector2.LEFT
							var margin: float=(record.size as Vector2).length()*.5+(destination.size as Vector2).length()*.5+UNIT*.12
							endpoint+=separation.normalized()*margin
						delta=endpoint-origin
					else:
						if action.get("direction") not in ["left","right","up","down"] or not Document._number(action.get("distance",1.),.01,6.):return _fail("beats[%d].move"%i,"Give left/right/up/down and distance in design units.")
						var direction: Vector2={"left":Vector2.LEFT,"right":Vector2.RIGHT,"up":Vector2.UP,"down":Vector2.DOWN}[action.direction]
						delta=direction*float(action.get("distance",1.))*UNIT
					if not _animate(object,"x",at,end,_current(object,"x")+delta.x) or not _animate(object,"y",at,end,_current(object,"y")+delta.y):return _fail("beats[%d].move"%i,"Conflicting movement channels.")
				"morph","bend":
					var body: Dictionary=by_id[record.body_id]
					var points: Variant=action.get("points")
					if body.type not in ["path","polygon"] or not body.get("points") is Array or not points is Array or points.size()<(3 if body.type=="polygon" else 2) or points.size()>64 or not points.all(func(point):return _pair(point,-6.,6.)):return _fail("beats[%d].morph"%i,"Morph requires bounded local outline or path points.")
					var tracks: Dictionary=body.get_or_add("tracks",{})
					var frames: Array=tracks.get_or_add("points",[])
					if frames.size()>=10 or (not frames.is_empty() and float(frames[-1][0])>at):return _fail("beats[%d].morph"%i,"Conflicting or too many outline transitions.")
					if frames.is_empty() and at>0.:frames.append([0.,body.points.duplicate(true)])
					var prior: Array=body.points.duplicate(true) if frames.is_empty() else frames[-1][1].duplicate(true)
					frames.append([at,prior]);frames.append([end,points.map(func(point):return [float(point[0])*UNIT,float(point[1])*UNIT])])
				"draw":
					var body: Dictionary=by_id[record.body_id]
					if body.type not in ["path","line","arrow","graph","polygon"]:return _fail("beats[%d].draw"%i,"Trace a line, path, graph or polygon.")
					if not body.get("tracks",{}).has("progress"):
						body.progress=0.
						if at>0. and beats.slice(0,i).any(func(prior):return target in prior.get("focus",[])):
							body.progress=1.;_key(body,"progress",0.,1.);_key(body,"progress",at-.002,1.);_key(body,"progress",at,0.)
					if not _animate(body,"progress",at,end,1.):return _fail("beats[%d].draw"%i,"Conflicting trace action.")
				_:
					return _fail("beats[%d].actions"%i,"Unsupported action "+op+". Use move, follow, rotate, scale, expand, compress, draw or sweep; describe unusual motion with bounded bindings.")
		var annotations: Variant=beat.get("annotations",[])
		if not annotations is Array or annotations.size()>3:return _fail("beats[%d].annotations"%i,"Use at most three essential short callouts at a time.")
		var labels: Array=annotations.duplicate(true)
		if labels.is_empty():
			for id in beat.get("focus",[]):
				if records[id].raw.get("label") is String and not str(records[id].raw.label).is_empty() and labels.size()<3:labels.append({"target":id,"text":records[id].raw.label})
		var widths: Array=[]
		var required_width:=0.
		for label in labels:
			if not label is Dictionary or not _text(label.get("text"),64):return _fail("beats[%d].annotations"%i,"Callout needs short single-line text.")
			var minimum:=maxf(100.,ThemeDB.fallback_font.get_string_size(label.text,HORIZONTAL_ALIGNMENT_LEFT,-1.,22).x+24.)
			var unit_caption:=Annotations.unit_caption(label)
			if not unit_caption.is_empty():minimum=maxf(minimum,ThemeDB.fallback_font.get_string_size(unit_caption,HORIZONTAL_ALIGNMENT_LEFT,-1.,22).x+24.)
			widths.append(minimum);required_width+=minimum
		if required_width>900.:return _fail("beats[%d].annotations"%i,"Essential callouts cannot fit at readable size. Use shorter technical labels or successive beats.")
		var slot_x:=30.
		for j in labels.size():
			var width: float=float(widths[j])+(900.-required_width)/float(maxi(1,labels.size()))
			var label: Variant=labels[j]
			if not label is Dictionary or not _known(label,["target","text","quantity","unit"]) or not records.has(label.get("target")) or not _text(label.get("text"),64):return _fail("beats[%d].annotations"%i,"Callout needs a target and short text.")
			var size:=_fit_font(label.text,width-16.)
			if size==0:return _fail("beats[%d].annotations"%i,"Callout is too wide for its reserved slot. Use a shorter label or successive beats.")
			var color: Array=MATERIALS[records[label.target].raw.get("material","abstract")]
			var x:=slot_x
			var ink_width:=ThemeDB.fallback_font.get_string_size(label.text,HORIZONTAL_ALIGNMENT_LEFT,-1.,size).x
			var baseline_x:=x+maxf(8.,(width-ink_width)*.5)
			var stop:=duration if i==beats.size()-1 else at+BEAT_SECONDS-.002
			# Reserve both rows using the actual font metrics. The old fixed
			# 30px baseline separation let the primary and unit labels overlap.
			var font: Font=ThemeDB.fallback_font
			var secondary_baseline:=491.
			var primary_baseline:=minf(453.,secondary_baseline-font.get_ascent(24)-font.get_descent(size)-10.)
			var leader_y:=minf(SemanticLayout.ANNOTATION_ART_BOTTOM+4.,primary_baseline-font.get_ascent(size)-5.)
			var entry: Dictionary={"id":"label%d"%annotation_count,"type":"text","text":label.text,"x":baseline_x,"y":primary_baseline,"width":x+width-8.-baseline_x,"font":size,"color":color[1],"start":at,"end":stop,"layer":30,"label_orientation":"screen"}
			scene.objects.append(entry);annotation_count+=1
			annotation_targets.append({"target":label.target,"start":at,"end":stop,"endpoint":Vector2(baseline_x+ink_width*.5,leader_y),"color":color[1]})
			if label.has("quantity"):
				if not label.quantity is String or not label.get("unit","") is String:return _fail("beats[%d].annotations"%i,"Readout needs a declared model quantity and unit.")
				var readout: Dictionary={"id":"label%d"%annotation_count,"type":"value","x":x+8.,"y":secondary_baseline,"width":width-16.,"font":24.,"unit":label.get("unit",""),"color":"e2edf4","start":at,"end":stop,"layer":30,"quantity":{"name":label.quantity,"channel":"value","unit":label.get("unit",""),"drive":true}}
				scene.objects.append(readout);annotation_count+=1
			else:
				var caption:=Annotations.unit_caption(label)
				if not caption.is_empty():
					var unit_size:=mini(24,_fit_font(caption,width-16.))
					if unit_size==0:return _fail("beats[%d].annotations[%d].unit"%[i,j],"Unit caption does not fit its callout slot.")
					var unit_width:=ThemeDB.fallback_font.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1.,unit_size).x
					var unit_x:=x+maxf(8.,(width-unit_width)*.5)
					scene.objects.append({"id":"label%d"%annotation_count,"type":"text","text":caption,"x":unit_x,"y":secondary_baseline,"width":x+width-8.-unit_x,"font":unit_size,"color":"e2edf4","start":at,"end":stop,"layer":30,"label_orientation":"screen"})
					annotation_count+=1
			slot_x+=width
	# A single safe numeric expression drives the original path evaluator.
	# All beat intervals and intermediate states remain seekable.
	for name in followers:
		var follower: Dictionary=followers[name]
		var prior:=float(follower.initial)
		var expression:=str(prior)
		var last:=-1.
		for event: Dictionary in follower.events:
			if event.at==last:return _fail("follow."+str(name),"Only one route action per beat.")
			last=event.at
			expression+="+("+str(float(event.to)-prior)+")*clampf((t-"+str(event.at)+")/"+str(float(event.get("duration",BEAT_SECONDS*.92)))+",0,1)"
			prior=float(event.to)
		var object: Dictionary=by_id[records[name].id]
		object.x=0.;object.y=0.
		object.follow={"path":follower.path,"progress":expression,"rotate":follower.orient}
	var transmissions:=Mechanical.driven_belts(belts,records,by_id)
	if not transmissions.ok:return transmissions
	scene.objects.append_array(transmissions.markers)
	# One declared rotation ratio drives related parts with exactly the same
	# source timing and easing. Never invent a physical transmission ratio.
	var pending_drives: Dictionary={}
	for name in physical:
		if records[name].raw.has("drive"):pending_drives[name]=true
	while not pending_drives.is_empty():
		var progressed:=false
		for name in pending_drives.keys():
			var record: Dictionary=records[name]
			var drive: Dictionary=record.raw.drive
			if drive.source==name or not records.has(drive.source) or not physical.has(drive.source):return _fail(record.field+".drive","Rotation source must be a different physical assembly.")
			if pending_drives.has(drive.source):continue
			var object: Dictionary=by_id[record.id]
			var driver: Dictionary=by_id[records[drive.source].id]
			var keys: Array=driver.get("tracks",{}).get("rotation",[])
			if object.type!="group" or driver.type!="group" or keys.is_empty() or object.get("tracks",{}).has("rotation") or object.get("bindings",{}).has("rotation"):return _fail(record.field+".drive","Driven rotation needs a changing source and no competing rotation.")
			var initial:=float(driver.get("rotation",0.))
			var angle:=float(object.get("rotation",0.))
			var ratio:=float(drive.ratio)
			var mapped: Array=[]
			for key in keys:mapped.append([key[0],angle+(float(key[1])-initial)*ratio])
			object.get_or_add("tracks",{})["rotation"]=mapped
			object.get_or_add("track_easing",{})["rotation"]=driver.get("track_easing",{}).get("rotation",driver.get("easing","smooth"))
			pending_drives.erase(name);progressed=true
		if not progressed:return _fail("objects.drive","Dependent rotations contain a cycle.")
	for name in sweeps:
		var parameter: Array=scene.parameters[name]
		var previous:=float(parameter[0])
		var formula:=str(previous)
		var last:=-1.
		for event: Dictionary in sweeps[name]:
			if event.at==last:return _fail("model."+name,"Only one sweep of a quantity per beat.")
			last=event.at
			formula+="+("+str(float(event.to)-previous)+")*clampf((t-"+str(event.at)+")/"+str(float(event.get("duration",BEAT_SECONDS*.92)))+",0,1)"
			previous=float(event.to)
		var derived: Dictionary=scene.get_or_add("derived",{})
		if derived.has(name):return _fail("model."+name,"Parameter and derived names cannot conflict.")
		derived[name]={"expression":formula,"min":float(parameter[1]),"max":float(parameter[2])}
		scene.parameters.erase(name)
	if scene.objects.size()>Document.OBJECTS_V2:return _fail("objects","Expansion exceeds the existing bounded runtime object budget; reduce repeated decorative detail.")
	var shared_ranges:=_shared_graph_ranges(scene,graph_groups,records,by_id)
	if not shared_ranges.ok:return _fail("graphs",str(shared_ranges.get("error","Shared plot range failed.")))
	var graph_ids: Array=graphs.map(func(name):return records[name].id)
	var framing:=SemanticLayout.frame(scene,art,graph_ids,beats,records,has_annotations,BEAT_SECONDS,spatial_receipts.keys().map(func(name):return records[name].body_id),spatial_receipts.keys().filter(func(name):return spatial_receipts[name].get("auto_view",false)).map(func(name):return records[name].body_id),graph_planes)
	if not framing.ok:return _source_compile_error(framing,records)
	var callouts:=SemanticLayout.route_callouts(scene,annotation_targets,records)
	var normalized:=Document.normalize_authoring_scene(scene)
	if not normalized.ok:return _source_compile_error(normalized,records)
	var checked:=Document.compile(normalized.scene)
	if not checked.ok:return _source_compile_error(checked,records)
	var layout_check:=SemanticLayout.verify(normalized.scene,records,beats,BEAT_SECONDS,framing)
	return _slide(source.title,script,beats,normalized.scene,records,{"object_count":normalized.scene.objects.size(),"semantic_objects":raw_objects.size(),"generated_annotations":annotation_count,"automatic_annotations":automatic_labels,"mechanical_transmissions":transmissions.receipts,"framing":framing,"layout_check":layout_check,"callouts":callouts,"normalized_repairs":normalized.get("repairs",[]),"spatial":spatial_receipts,"view_policy":"Beat-local motion envelopes; stable framing across identical visibility states and explicit safe closeup crops."})

## Renderer validation can fail before layout has anything to sample.
## Translate structured object errors back to their authored field so the
## next bounded repair request changes that field rather than redrawing
## unrelated objects. Do not guess a source field for generated-only data.
static func _source_compile_error(failure: Dictionary,records: Dictionary) -> Dictionary:
	var issues: Array=failure.get("issues",[])
	for issue in issues:
		if not issue is Dictionary:continue
		var runtime_id: String=str(issue.get("object_id",""))
		var property: String=str(issue.get("property",issue.get("field",""))).get_slice(".",0)
		if property=="type":property="shape"
		for name in records:
			var record: Dictionary=records[name]
			if not record.has("field") or not record.get("raw") is Dictionary or runtime_id.is_empty():continue
			if runtime_id!=record.get("id") and runtime_id!=record.get("body_id"):continue
			var authored: Dictionary=record.raw
			if authored.get("shape")=="custom" and authored.get("geometry") is Dictionary and authored.geometry.has(property):property="geometry"
			if property not in SemanticRepair.OBJECT_FIELDS or not authored.has(property):continue
			var result:=_fail(str(record.field)+"."+property,str(issue.get("message",failure.get("error","Invalid object field."))))
			result.issues=issues.duplicate(true)
			return result
	var result:=failure.duplicate(true)
	if not result.has("field"):result.field="scene" if not issues.is_empty() else "layout"
	return result

## Infer short part names only when the plan explicitly names/inspects
## selected parts. Do not turn arbitrary IDs, graphs, comparisons or a whole
## single-object overview into unnecessary text. Explicit callouts win.
static func _automatic_annotations(beats: Array,records: Dictionary,aliases: Dictionary) -> Array:
	var generated: Array=[]
	var word_pattern:=RegEx.create_from_string("^[A-Za-z][A-Za-z _-]{2,39}$")
	for index in beats.size():
		var beat: Dictionary=beats[index]
		if not beat.get("annotations",[]).is_empty() or beat.get("intent") not in ["name_parts","inspect","introduce"]:continue
		var focus: Array=beat.get("focus",[])
		if focus.is_empty():continue
		var labels: Array=[]
		for id in focus:
			if not id is String:continue
			var text: String=""
			if records.has(id):
				var raw: Dictionary=records[id].raw
				if raw.has("label"):text=raw.label
				elif records.size()>1 and raw.shape not in ["group","graph","path","line","spatial"] and (raw.has("inside") or raw.has("around")):
					text=str(id).replace("_"," ").replace("-"," ")
			elif aliases.has(id):
				text=str(id).get_slice("/",1).get_slice(".",str(id).get_slice("/",1).get_slice_count(".")-1).replace("_"," ").replace("-"," ")
			if text.is_empty() or "\n" in text:continue
			# Explicit authored labels can include units, digits and charge signs.
			# Inferred IDs still pass the limited word grammar above.
			if records.has(id) and not records[id].raw.has("label") and word_pattern.search(text)==null:continue
			if not records.has(id) or not records[id].raw.has("label"):text=text.capitalize()
			if text.length()<=40 and labels.size()<3:
				labels.append({"target":id,"text":text});generated.append({"beat":index+1,"target":id,"text":text})
		if not labels.is_empty():beat.annotations=labels
	return generated

static func _slide(title: String,script: String,beats: Array,scene: Dictionary,records: Dictionary,receipt: Dictionary) -> Dictionary:
	var compiled_beats: Array=[]
	var duration:=float(scene.duration)
	for index in beats.size():
		var beat: Dictionary=beats[index]
		var focus: Array=[]
		for id in beat.get("focus",[]):
			if records.has(id):
				var reference: String="visual."+str(records[id].get("body_id",records[id].id))
				if reference not in focus:focus.append(reference)
		var directed_focus: Array=receipt.get("focus_by_beat",[])
		if index<directed_focus.size() and not directed_focus[index].is_empty():focus=directed_focus[index].map(func(id):return "visual."+str(id))
		if focus.is_empty():focus=["visual"]
		var intent: String=str(beat.get("intent","process" if not beat.get("actions",[]).is_empty() else "static_relationship"))
		var compiled: Dictionary={"id":"beat%d"%(index+1),"narration":beat.say,"stage":0,"intent":intent,"focus_ids":focus,"reveal_ids":["visual"] if index==0 else [],"animation_windows":{"visual":[duration*float(index)/float(beats.size()),duration*float(index+1)/float(beats.size())]}}
		# An authored raw scene owns the original time intervals. Split its
		# spoken cue without moving another beat's operation or restarting it.
		if receipt.get("escape_hatch",false) and index<receipt.get("pacing",{}).get("segments",[]).size():
			var segment: Dictionary=receipt.pacing.segments[index]
			var siblings: Array=receipt.pacing.segments.filter(func(row):return row.source_index==segment.source_index)
			var words:=maxi(1,int(siblings[-1].word_end))
			var span:=duration/float(receipt.pacing.source_beat_count)
			compiled.animation_windows.visual=[span*(float(segment.source_index)+float(segment.word_start)/float(words)),span*(float(segment.source_index)+float(segment.word_end)/float(words))]
		if index==0:compiled.animation_commands=[{"target":"visual","command":{"op":"play"}}]
		if intent in ["introduce","name_parts","static_relationship","inspect","result"]:compiled.observation_reason=str(beat.get("observation_reason","Inspect the named visual relationship."))
		compiled_beats.append(compiled)
	var slide: Dictionary={"title":title,"layout":"auto","elements":[{"id":"visual","kind":"animation","stage":0,"persistent":true,"scene":scene}],"beats":compiled_beats}
	var id_map: Dictionary={}
	for name in records:
		id_map[name]={"group":records[name].id,"body":records[name].get("body_id",records[name].id)}
		if records[name].has("spatial_part"):id_map[name].spatial_part=records[name].spatial_part
	receipt.identities=id_map
	# "identities" is intentionally a protected field in shared diagnostics.
	# Preserve this strictly renderer-specific mapping separately, as a list
	# with semantic names in values (a part named "account" or "identity"
	# is not an account record). String redaction still applies to every
	# value; no privacy filter exemption or arbitrary metadata is needed.
	var source_map: Array=[]
	for name in id_map:
		var entry: Dictionary={"semantic_name":str(name),"element_id":"visual","group":id_map[name].group,"body":id_map[name].body}
		if id_map[name].has("spatial_part"):entry.spatial_part=id_map[name].spatial_part
		source_map.append(entry)
	receipt.object_source_map=source_map
	receipt.narration_mapping="Each authored beat window maps to measured audible beat progress in Animation World playback."
	return {"ok":true,"slide":slide,"narration":script,"receipt":receipt}
