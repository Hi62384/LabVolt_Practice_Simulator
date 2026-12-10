extends RefCounted
## Reusable illustrative assets supplement, rather than replace, general
## procedural construction. No topic-specific lesson or physical claim is
## embedded in these parameterized geometry recipes.
const Spec=preload("res://scripts/procedural_animation/spatial_document.gd")
const TYPES:=["human","pulley","vessel","leaf","flower","insect","bottle"]
const SKIN:={"light":"d7a785","medium":"b67e58","dark":"79503b"}

static func _arr(v: Vector3) -> Array:
	return [v.x,v.y,v.z]

static func _node(id: String,parent: String,kind: String,position: Vector3,size: Vector3,color: String,material: String="solid") -> Dictionary:
	return {"id":id,"parent":parent,"type":kind,"position":_arr(position),"size":_arr(size),"color":color,"material":material}

static func _limb(id: String,parent: String,joint: Vector3,length: float,width: float,depth: float,color: String,angle: float=0.) -> Dictionary:
	var node:=_node(id,parent,"lathe",joint,Vector3(width,length,depth),color)
	node.profile=[[.32,-.5],[.46,-.38],[.50,.32],[.36,.5]]
	# Keep the shoulder/elbow/knee pivot at the near end of the limb. A
	# child placed at its distal face stays attached as the joint rotates.
	node.pivot=[0.,length*.5,0.]
	node.rotation=[0.,0.,angle]
	return node

static func _human(row: Dictionary,palette: Array) -> Dictionary:
	var size: Vector3=row.size
	var raw: Dictionary=row.raw
	if size.x<.5 or size.y<1. or size.z<.3:return {"ok":false,"error":"Human asset needs width >= .5, height >= 1 and depth >= .3."}
	if not SKIN.has(raw.get("skin","medium")):return {"ok":false,"error":"Skin style is light, medium or dark."}
	var prefix: String=row.id
	var skin: String=SKIN[raw.get("skin","medium")]
	var clothing: String=palette[0]
	var trousers:=Color(clothing).darkened(.38).to_html(false)
	var w:=size.x
	var h:=size.y
	var d:=size.z
	var nodes: Array=[]
	var aliases: Dictionary={}
	var torso:=_node(prefix+"_torso",prefix,"lathe",Vector3(0.,h*.12,0.),Vector3(w*.62,h*.37,d*.88),clothing)
	torso.profile=[[.38,-.5],[.42,-.40],[.47,.12],[.50,.34],[.43,.5]]
	nodes.append(torso);aliases["torso"]=torso
	var head:=_node(prefix+"_head",prefix,"sphere",Vector3(0.,h*.39,0.),Vector3(w*.47,h*.22,d*.84),skin,"tissue")
	nodes.append(head);aliases["head"]=head
	var neck:=_node(prefix+"_neck",prefix,"cylinder",Vector3(0.,h*.302,0.),Vector3(w*.19,h*.075,d*.35),skin,"tissue")
	nodes.append(neck)
	var hair:=_node(prefix+"_hair",head.id,"lathe",Vector3(0.,h*.078,-d*.025),Vector3(w*.49,h*.085,d*.85),"3c3028")
	hair.profile=[[.49,-.5],[.52,-.25],[.48,.20],[.28,.48],[.05,.5]]
	nodes.append(hair)
	var mouth:=_node(prefix+"_mouth",head.id,"box",Vector3(0.,-h*.035,d*.40),Vector3(w*.095,h*.012,d*.015),"784e43")
	nodes.append(mouth)
	for side in ["left","right"]:
		var sign_value: float=-1. if side=="left" else 1.
		var eye:=_node(prefix+"_"+side+"_eye",head.id,"lathe",Vector3(sign_value*w*.09,h*.026,d*.365),Vector3(w*.055,h*.025,d*.055),"182731")
		eye.profile=[[.25,-.5],[.50,-.15],[.50,.15],[.25,.5]]
		nodes.append(eye)
		var arm_length:=h*.18
		var forearm_length:=h*.17
		var arm:=_limb(prefix+"_"+side+"_arm",prefix,Vector3(sign_value*w*.40,h*.275,0.),arm_length,w*.19,d*.34,clothing,sign_value*10.)
		nodes.append(arm);aliases[side+"_arm"]=arm
		var forearm:=_limb(prefix+"_"+side+"_forearm",arm.id,Vector3(0.,-arm_length*.5,0.),forearm_length,w*.16,d*.29,skin)
		nodes.append(forearm);aliases[side+"_forearm"]=forearm
		var hand:=_node(prefix+"_"+side+"_hand",forearm.id,"sphere",Vector3(0.,-forearm_length*.5-h*.025,0.),Vector3(w*.17,h*.075,d*.29),skin,"tissue")
		nodes.append(hand);aliases[side+"_hand"]=hand
		var thigh_length:=h*.205
		var shin_length:=h*.195
		var leg:=_limb(prefix+"_"+side+"_leg",prefix,Vector3(sign_value*w*.16,-h*.045,0.),thigh_length,w*.24,d*.49,trousers)
		nodes.append(leg);aliases[side+"_leg"]=leg
		var shin:=_limb(prefix+"_"+side+"_shin",leg.id,Vector3(0.,-thigh_length*.5,0.),shin_length,w*.20,d*.42,trousers)
		nodes.append(shin);aliases[side+"_shin"]=shin
		var foot:=_node(prefix+"_"+side+"_foot",shin.id,"box",Vector3(0.,-shin_length*.5-h*.022,d*.10),Vector3(w*.24,h*.055,d*.60),"303d46")
		nodes.append(foot);aliases[side+"_foot"]=foot
	return {"ok":true,"nodes":nodes,"aliases":aliases,"recipe":"articulated_illustrative_human_v1"}

static func _flower(row: Dictionary,palette: Array) -> Dictionary:
	var size: Vector3=row.size
	if minf(size.x,minf(size.y,size.z))<.25:return {"ok":false,"error":"Flower dimensions need at least .25 units."}
	var count: Variant=row.raw.get("petals",5)
	if not Spec.number(count,3.,8.) or int(count)!=float(count):return {"ok":false,"error":"Use 3–8 petals."}
	var prefix: String=row.id
	var w:=size.x;var h:=size.y;var d:=size.z
	var stem:=_node(prefix+"_stem",prefix,"cylinder",Vector3(0.,-h*.13,0.),Vector3(w*.06,h*.72,d*.10),"609d68")
	var center:=_node(prefix+"_center",prefix,"sphere",Vector3(0.,h*.31,0.),Vector3(w*.32,h*.14,d*.32),"f5bd62")
	var nodes: Array=[stem,center]
	var aliases: Dictionary={"stem":stem,"center":center}
	for i in int(count):
		var angle:=TAU*float(i)/float(count)
		var petal:=_node(prefix+"_petal"+str(i+1),prefix,"sphere",Vector3(cos(angle)*w*.30,h*.30,sin(angle)*d*.30),Vector3(w*.40,h*.08,d*.22),str(palette[0]),"tissue")
		petal.rotation=[0.,-rad_to_deg(angle),0.]
		nodes.append(petal);aliases["petal"+str(i+1)]=petal
	return {"ok":true,"nodes":nodes,"aliases":aliases,"recipe":"illustrative_radial_flower_v1"}

static func _insect(row: Dictionary,palette: Array) -> Dictionary:
	var size: Vector3=row.size
	if minf(size.x,minf(size.y,size.z))<.25:return {"ok":false,"error":"Insect dimensions need at least .25 units."}
	var count: Variant=row.raw.get("wings",2)
	if not Spec.number(count,2.,4.) or int(count) not in [2,4] or float(count)!=int(count):return {"ok":false,"error":"Wing count must be two or four."}
	var prefix: String=row.id
	var w:=size.x;var h:=size.y;var d:=size.z
	var body_color: String=palette[0]
	var thorax:=_node(prefix+"_thorax",prefix,"sphere",Vector3.ZERO,Vector3(w*.28,h*.60,d*.30),body_color)
	var head:=_node(prefix+"_head",prefix,"sphere",Vector3(0.,0.,-d*.25),Vector3(w*.25,h*.48,d*.26),body_color)
	var abdomen:=_node(prefix+"_abdomen",prefix,"sphere",Vector3(0.,0.,d*.25),Vector3(w*.28,h*.60,d*.50),body_color)
	var nodes: Array=[thorax,head,abdomen]
	var aliases: Dictionary={"head":head,"thorax":thorax,"abdomen":abdomen}
	for side in ["left","right"]:
		var sign_value: float=-1. if side=="left" else 1.
		for index in range(2 if int(count)==4 else 1):
			var suffix: String=side+"_wing"+str(index+1)
			var wing:=_node(prefix+"_"+suffix,prefix,"extrusion",Vector3(sign_value*w*.11,h*.19,(float(index)-.25)*d*.19),Vector3(w*.39,d*.40,h*.05),"b0dbe5","glass")
			wing.outline=[[0.,-.20],[.32*sign_value,-.48],[.78*sign_value,-.38],[1.*sign_value,-.08],[.82*sign_value,.30],[.25*sign_value,.48],[0.,.18]]
			wing.rotation=[90.,0.,0.]
			nodes.append(wing);aliases[suffix]=wing
		for index in 3:
			var name: String=side+"_leg"+str(index+1)
			var leg:=_node(prefix+"_"+name,prefix,"tube",Vector3.ZERO,Vector3.ONE,"3b414c")
			var z: float=(float(index)-1.)*d*.14
			leg.path=[[sign_value*w*.10,-h*.10,z],[sign_value*w*.24,-h*.22,z],[sign_value*w*.32,-h*.38,z+d*.04]]
			leg.radius=maxf(.008,minf(w,h)*.022)
			nodes.append(leg);aliases[name]=leg
		var antenna:=_node(prefix+"_"+side+"_antenna",prefix,"tube",Vector3.ZERO,Vector3.ONE,"3b414c")
		antenna.path=[[sign_value*w*.07,h*.12,-d*.33],[sign_value*w*.12,h*.21,-d*.44],[sign_value*w*.19,h*.30,-d*.49]]
		antenna.radius=maxf(.008,minf(w,h)*.018)
		nodes.append(antenna);aliases[side+"_antenna"]=antenna
	return {"ok":true,"nodes":nodes,"aliases":aliases,"recipe":"illustrative_winged_insect_v1"}

static func build(row: Dictionary,palette: Array) -> Dictionary:
	var raw: Dictionary=row.raw
	var size: Vector3=row.size
	var prefix: String=row.id
	if raw.shape=="human":return _human(row,palette)
	if raw.shape=="flower":return _flower(row,palette)
	if raw.shape=="insect":return _insect(row,palette)
	var main:=_node(prefix+"_mesh",prefix,"lathe",Vector3.ZERO,size,str(palette[0]),str(palette[1]))
	match str(raw.shape):
		"bottle":
			main.profile=[[.36,-.5],[.47,-.45],[.47,.22],[.40,.32],[.18,.40],[.18,.50]]
			return {"ok":true,"nodes":[main],"aliases":{"body":main},"recipe":"illustrative_revolved_bottle_v1"}
		"pulley":
			main.profile=[[.50,-.50],[.50,-.32],[.43,-.19],[.39,-.08],[.39,.08],[.43,.19],[.50,.32],[.50,.50]]
			return {"ok":true,"nodes":[main],"aliases":{"wheel":main},"recipe":"grooved_revolved_wheel_v1"}
		"vessel":
			if not Spec.number(raw.get("wall",.10),.025,.35):return {"ok":false,"error":"Vessel wall fraction must be .025–.35."}
			var wall:=float(raw.get("wall",.10))
			main.type="shell";main.inner_radius=.5-wall;main.angle_span=360.;main.segments=40
			var bottom:=_node(prefix+"_base",prefix,"cylinder",Vector3(0.,-size.y*(.5-wall*.5),0.),Vector3(size.x,size.y*wall,size.z),str(palette[0]),str(palette[1]))
			return {"ok":true,"nodes":[main,bottom],"aliases":{"wall":main,"base":bottom},"recipe":"open_hollow_vessel_v1"}
		"leaf":
			main.type="extrusion";main.outline=[[0.,-.5],[-.19,-.36],[-.40,-.13],[-.50,.12],[-.38,.34],[-.15,.45],[0.,.50],[.15,.45],[.38,.34],[.50,.12],[.40,-.13],[.19,-.36]]
			return {"ok":true,"nodes":[main],"aliases":{"blade":main},"recipe":"generic_leaf_outline_v1"}
	return {"ok":false,"error":"Unknown reusable spatial asset."}
