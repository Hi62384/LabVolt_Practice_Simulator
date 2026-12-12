extends RefCounted
## Composable, bounded schematic silhouettes. No measurements or motion are
## invented. The compiler owns their size, placement, labels and transforms.
const TYPES:=["bench","sign","bus_sign","caption","building","gauge","ring","arch","planet","lit_disc"]
static func default_size(kind: String) -> Vector2:
	match kind:
		"bench":return Vector2(150.,85.)
		"sign","bus_sign":return Vector2(55.,140.)
		"caption":return Vector2(200.,46.)
		"building":return Vector2(185.,155.)
		"gauge","ring","planet","lit_disc":return Vector2(110.,110.)
		"arch":return Vector2(160.,80.)
	return Vector2(120.,100.)

static func _rect(id: String,parent: String,center: Vector2,size: Vector2,fill: String,color: String,layer: int) -> Dictionary:
	return {"id":id,"type":"round_rect","parent":parent,"x":center.x-size.x*.5,"y":center.y-size.y*.5,"width":size.x,"height":size.y,"radius":minf(5.,minf(size.x,size.y)*.12),"fill":fill,"color":color,"stroke":1.5,"layer":layer}

static func _ellipse(id: String,parent: String,center: Vector2,size: Vector2,fill: String,color: String,layer: int) -> Dictionary:
	return {"id":id,"type":"ellipse","parent":parent,"x":center.x,"y":center.y,"width":size.x,"height":size.y,"fill":fill,"color":color,"stroke":1.8,"layer":layer}

static func _line(id: String,parent: String,a: Vector2,b: Vector2,color: String,width: float,layer: int) -> Dictionary:
	return {"id":id,"type":"line","parent":parent,"x":a.x,"y":a.y,"width":b.x-a.x,"height":b.y-a.y,"color":color,"stroke":width,"layer":layer}

static func build(record: Dictionary,id: String,offset: Vector2,body: Dictionary,palette: Array) -> Dictionary:
	var raw: Dictionary=record.raw
	var size: Vector2=record.size
	var w:=size.x;var h:=size.y
	var parent: String=record.id
	var layer: int=int(body.layer)
	var result: Array=[]
	match str(raw.shape):
		"bench":
			result=[_rect(id,parent,offset+Vector2(0.,h*.06),Vector2(w*.94,h*.16),"947050","dfbc91",layer+1),_rect(id+"_back",parent,offset+Vector2(0.,-h*.27),Vector2(w*.94,h*.28),"947050","dfbc91",layer+1)]
			for side in [-1.,1.]:
				var suffix: String="l" if side<0. else "r"
				result.append(_line(id+"_leg_"+suffix,parent,offset+Vector2(side*w*.33,h*.13),offset+Vector2(side*w*.35,h*.43),"a8b5c1",maxf(2.,w*.035),layer))
				result.append(_line(id+"_post_"+suffix,parent,offset+Vector2(side*w*.40,-h*.33),offset+Vector2(side*w*.40,h*.06),"a8b5c1",maxf(2.,w*.025),layer))
		"caption":
			# A neutral caption plate carries the actual requested text; it
			# never spawns a road sign icon as a substitute for a concept.
			result=[_rect(id,parent,offset,Vector2(w,h),"25475c","7194a8",layer)]
			var caption: String=str(raw.get("label","")).left(48)
			var font_size:=clampi(roundi(h*.45),13,30)
			var width:=ThemeDB.fallback_font.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1.,font_size).x
			if not caption.is_empty() and width<=w-6.:
				result.append({"id":id+"_text","type":"text","parent":parent,"x":offset.x-width*.5,"y":offset.y+float(font_size)*.3,"font":font_size,"width":w-6.,"text":caption,"color":"e4f0f5","layer":layer+1})
		"sign","bus_sign":
			result=[_rect(id,parent,offset+Vector2(0.,-h*.31),Vector2(w*.88,h*.32),"3178a7","b5dbee",layer+1),_line(id+"_pole",parent,offset+Vector2(0.,-h*.15),offset+Vector2(0.,h*.47),"a1b0bd",maxf(2.,w*.09),layer)]
			# Bus pictogram (body, windscreen and two wheels) rather than a plain sign.
			var center:=offset+Vector2(0.,-h*.31)
			result.append(_rect(id+"_bus",parent,center,Vector2(w*.62,h*.18),"e4f1f4","e4f1f4",layer+2))
			result.append(_rect(id+"_glass",parent,center+Vector2(0.,-h*.035),Vector2(w*.46,h*.065),"3178a7","3178a7",layer+3))
			for side in [-1.,1.]:result.append(_ellipse(id+("_wl" if side<0. else "_wr"),parent,center+Vector2(side*w*.2,h*.09),Vector2.ONE*w*.14,"263949","e4f1f4",layer+3))
		"building":
			result=[_rect(id,parent,offset+Vector2(0.,h*.03),Vector2(w*.95,h*.9),"42566c","bfd3df",layer),_rect(id+"_door",parent,offset+Vector2(0.,h*.27),Vector2(w*.27,h*.38),"1b3549","a9d5ec",layer+1)]
			for side in [-1.,1.]:result.append(_rect(id+("_window_l" if side<0. else "_window_r"),parent,offset+Vector2(side*w*.27,-h*.16),Vector2(w*.28,h*.28),"6cb0c9","c5eaf1",layer+1))
			result.append(_rect(id+"_awning",parent,offset+Vector2(0.,-h*.37),Vector2(w,h*.13),"718b9e","c5d7e2",layer+2))
		"gauge":
			result=[_ellipse(id,parent,offset,size,"dce8ed","a4b7c5",layer),_ellipse(id+"_rim",parent,offset,size*.88,"243949","dce8ed",layer+1)]
			# Unnumbered scale: no invented calibration.
			for index in 7:
				var angle:=deg_to_rad(150.+float(index)*40.)
				var a:=offset+Vector2(cos(angle)*w*.36,sin(angle)*h*.36)
				var b:=offset+Vector2(cos(angle)*w*.28,sin(angle)*h*.28)
				result.append(_line(id+"_t"+str(index),parent,a,b,"e2edf4",2.,layer+2))
			result.append(_ellipse(id+"_hub",parent,offset,size*.09,"e2edf4","708b9c",layer+2))
		"ring":
			var back:=maxi(0,layer-4)
			var points: Array=[]
			for index in 49:
				var angle:=TAU*float(index)/48.
				points.append([cos(angle)*w*.43,sin(angle)*h*.43])
			result=[{"id":id,"type":"path","parent":parent,"x":offset.x,"y":offset.y,"points":points,"stroke":clampf(minf(w,h)*.12,3.,40.),"color":"65717c","layer":back}]
			for index in 4:
				var angle:=TAU*float(index)/4.
				result.append(_line(id+"_spoke"+str(index),parent,offset,offset+Vector2(cos(angle)*w*.40,sin(angle)*h*.40),"8da2b1",2.,back+1))
		"planet":
			result=[_ellipse(id,parent,offset,size,"1b609c","9cd9fa",layer)]
			# Stylized continent silhouettes, not a map or geographic claim.
			for index in 3:
				var shift: Vector2=[Vector2(-.18,-.15),Vector2(.15,.05),Vector2(-.1,.23)][index]
				var points: Array=[]
				for q in [Vector2(-.10,-.08),Vector2(.04,-.13),Vector2(.12,-.02),Vector2(.04,.10),Vector2(-.10,.06)]:points.append([q.x*w,q.y*h])
				result.append({"id":id+"_land"+str(index),"type":"polygon","parent":parent,"x":offset.x+shift.x*w,"y":offset.y+shift.y*h,"points":points,"fill":"589b74","color":"75b995","stroke":1.,"layer":layer+1})
		"lit_disc":
			result=[_ellipse(id,parent,offset,size,"25323e","b8c7d4",layer)]
			var points: Array=[]
			for index in 25:
				var angle:=PI*.5+PI*float(index)/24.
				points.append([cos(angle)*w*.49,sin(angle)*h*.49])
			result.append({"id":id+"_light","type":"polygon","parent":parent,"x":offset.x,"y":offset.y,"points":points,"fill":"d9e1e4","color":"d9e1e4","stroke":1.,"layer":layer+1})
		"arch":
			var points: Variant=raw.get("points")
			if not points is Array or points.size()<2 or points.size()>64:return {"ok":false,"error":record.field+".points: Provide an arch profile.","field":record.field+".points"}
			var path: Array=[]
			for point in points:
				if not point is Array or point.size()!=2 or not (point[0] is int or point[0] is float) or not (point[1] is int or point[1] is float) or absf(float(point[0]))>6. or absf(float(point[1]))>6.:return {"ok":false,"error":record.field+".points: Invalid arch profile.","field":record.field+".points"}
				path.append([float(point[0])*80.,float(point[1])*80.])
			# Thick rib along the exact authored profile. Do not change its thrust geometry.
			result=[{"id":id,"type":"path","parent":parent,"x":offset.x,"y":offset.y,"points":path,"color":"ada99f","stroke":clampf(h*.18,5.,28.),"layer":layer}]
	return {"ok":not result.is_empty(),"objects":result}

