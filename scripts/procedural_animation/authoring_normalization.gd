extends RefCounted
## Lossless, bounded aliases for inexpensive declarative authors. This module
## does not validate formulas or guess scientific intent. The strict compiler
## always validates its result, including every expanded child and channel.
const NUMERIC_FIELDS:=["x","y","width","height","rotation","scale","alpha","stroke","progress","font","radius","x_min","x_max","y_min","y_max","u_min","u_max","rate","phase","amplitude","value","angle_start","angle_end","turns","secondary_turns","rows","columns","jitter","closed_state","cursor","polarity","layer","start","end","precision","count","outline_width","label_padding"]
const PIXEL_FIELDS:=["x","y","width","height","stroke","font","radius","outline_width","label_padding"]
const GRAPH_FIELDS:=["function","x_function","x_min","x_max","y_min","y_max","u_min","u_max","x_label","y_label","legend","marker","cursor","cursor_mode","equal_axes","plot_style","data_series","shade","model"]

## One contract shared by semantic source, direct V2 source and manual
## imports. Only normalize unambiguous names; an ion, proton or unspecified
## negative charge must never silently become an electron.
const PARTICLE_CARRIERS:=["particle","packet","electron"]
const PARTICLE_MOTIONS:=["flow","oscillate","thermal"]

static func particle_alias(field: String,value: Variant) -> Variant:
	if not value is String:return value
	var key:=str(value).strip_edges().to_lower().replace("_"," ").replace("-"," ")
	key=RegEx.create_from_string("\\s+").sub(key," ",true)
	if field=="carrier":
		match key:
			"electron","electrons","free electron","free electrons","conduction electron","conduction electrons":return "electron"
			"packet","packets","charge packet","charge packets","illustrative charge packet","illustrative charge packets":return "packet"
			"particle","particles","dot","dots","marker","markers":return "particle"
	elif field=="motion":
		match key:
			"flow","flowing":return "flow"
			"oscillate","oscillating","oscillation","back and forth","back and forth motion":return "oscillate"
			"thermal","thermal motion","random thermal motion":return "thermal"
	return value

static func failure(field: String,message: String,id: String="") -> Dictionary:
	return {"ok":false,"error":message,"issues":[{"category":"structural","code":"ambiguous_authoring","object_id":id,"field":field,"message":message,"repair_scope":[field]}]}

static func literal(value: Variant,pixels: bool=false) -> Variant:
	if not value is String:return value
	var clean:=str(value).strip_edges()
	if pixels:clean=clean.trim_suffix("px").strip_edges()
	if not clean.is_valid_float():return value
	var number:=float(clean)
	return number if is_finite(number) else value

static func change(repairs: Array,id: String,field: String,before: Variant,after: Variant,code: String) -> void:
	repairs.append({"code":code,"object_id":id,"field":field,"before":before,"after":after,"reason":"Unambiguous syntax normalization; identity, geometry and model meaning are preserved."})

static func numeric_fields(owner: Dictionary,fields: Array,repairs: Array,id: String,path: String="",pixels: bool=true) -> void:
	for field in fields:
		if not owner.has(field) or not owner[field] is String:continue
		var converted: Variant=literal(owner[field],pixels and field in PIXEL_FIELDS)
		if converted is String:continue
		change(repairs,id,path+field,owner[field],converted,"numeric_literal")
		owner[field]=converted

static func tracks(owner: Dictionary,repairs: Array,id: String,path: String="") -> Dictionary:
	if not owner.get("tracks",{}) is Dictionary:return {"ok":true}
	var easing: Variant=owner.get("track_easing",{})
	if not easing is Dictionary:return failure(path+"track_easing","Per-channel easing must be an object.",id)
	for channel in owner.get("tracks",{}):
		var frames: Variant=owner.tracks[channel]
		if frames is Dictionary:
			if frames.keys().any(func(key):return key not in ["values","easing"]) or not frames.get("values") is Array:return failure(path+"tracks."+str(channel),"Wrapped keyframes require values and optional easing only.",id)
			if frames.has("easing"):
				if frames.easing not in ["linear","smooth"] or easing.has(channel) and easing[channel]!=frames.easing:return failure(path+"tracks."+str(channel),"Conflicting or unsupported channel easing cannot be discarded.",id)
				easing[channel]=frames.easing
			owner.tracks[channel]=frames.values
			change(repairs,id,path+"tracks."+str(channel),frames,frames.values,"wrapped_keyframes")
			frames=frames.values
		if not frames is Array:continue
		for index in frames.size():
			if not frames[index] is Array or frames[index].size()!=2:continue
			for axis in 2:
				var before: Variant=frames[index][axis]
				var after: Variant=literal(before,axis==1 and channel in PIXEL_FIELDS)
				if before is String and not after is String:
					frames[index][axis]=after
					change(repairs,id,path+"tracks."+str(channel)+"."+str(index)+"."+str(axis),before,after,"numeric_keyframe")
	if not easing.is_empty():owner.track_easing=easing
	return {"ok":true}

static func flatten(values: Variant,limit: int,repairs: Array,spatial: bool=false,parent: String="",depth: int=0,output: Array=[]) -> Dictionary:
	if not values is Array:return failure("children","Children must be an array.",parent)
	if depth>4:return failure("children","Nested assemblies exceed the four-level hierarchy limit.",parent)
	for value in values:
		if not value is Dictionary:return failure("children","Each assembly member must be an object.",parent)
		if output.size()>=limit:return failure("objects","Expanded assembly exceeds its object budget.",parent)
		var object: Dictionary=value.duplicate(true)
		var id:=str(object.get("id","?"))
		if not parent.is_empty():
			if object.has("parent") and object.parent!=parent:return failure("parent","A nested child declares a conflicting parent.",id)
			object.parent=parent
		var children: Variant=object.get("children",[])
		if object.has("children"):
			if object.get("type")!="group":return failure("children","Only a group may contain nested children.",id)
			object.erase("children")
			change(repairs,id,"children",{"count":children.size() if children is Array else 0},"flat objects with parent references","nested_assembly")
		if not spatial and object.has("graph"):
			var graph: Variant=object.graph
			if object.get("type")!="graph" or not graph is Dictionary or graph.keys().any(func(key):return key not in GRAPH_FIELDS):return failure("graph","A nested graph must contain only documented graph fields.",id)
			for field in graph:
				if object.has(field) and object[field]!=graph[field]:return failure("graph."+str(field),"Nested and outer graph definitions conflict.",id)
				object[field]=graph[field]
			object.erase("graph")
			change(repairs,id,"graph",graph,"canonical graph fields","nested_graph")
		if not spatial:
			# Stroke colors have their own conflict-aware normalization. Leave
			# hex strings to that stage rather than mistaking six digits for ink width.
			numeric_fields(object,NUMERIC_FIELDS.filter(func(field):return field!="stroke"),repairs,id)
			if object.get("type")=="particles":
				for field in ["carrier","motion"]:
					if not object.has(field):continue
					var before: Variant=object[field]
					var canonical: Variant=particle_alias(field,before)
					if canonical!=before:
						object[field]=canonical
						change(repairs,id,field,before,canonical,"particle_vocabulary_alias")
			if object.get("type")=="graph" and object.get("legend") is Array and object.legend.size()==1 and object.legend[0] is String:
				var old: Array=object.legend
				object.legend=old[0]
				change(repairs,id,"legend",old,object.legend,"single_legend")
		var track_check:=tracks(object,repairs,id)
		if not track_check.ok:return track_check
		if object.get("spatial") is Dictionary:
			var space: Dictionary=object.spatial
			var node_check:=flatten(space.get("nodes",[]),48,repairs,true,"",0,[])
			if not node_check.ok:return node_check
			space.nodes=node_check.objects
			if space.get("camera") is Dictionary:
				var camera_check:=tracks(space.camera,repairs,id,"spatial.camera.")
				if not camera_check.ok:return camera_check
		output.append(object)
		if not children is Array or not children.is_empty():
			var nested:=flatten(children,limit,repairs,spatial,id,depth+1,output)
			if not nested.ok:return nested
	return {"ok":true,"objects":output}

static func normalize(source: Dictionary) -> Dictionary:
	var scene:=source.duplicate(true)
	var repairs: Array=[]
	numeric_fields(scene,["duration"],repairs,"","",false)
	if scene.get("objects") is Array:
		var expanded:=flatten(scene.objects,96,repairs,false,"",0,[])
		if not expanded.ok:return expanded
		scene.objects=expanded.objects
	return {"ok":true,"scene":scene,"repairs":repairs}
