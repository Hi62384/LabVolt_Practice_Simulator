extends RefCounted
## Engine-owned educational illustration recipes. All positions are in a
## common 840x350 local panel. No provider coordinates or executable code.
## Each result exposes real drawable identities and explicit control roles.
const Geometry=preload("res://scripts/procedural_animation/construction_geometry.gd")
const COLORS={"metal":"7f9aab","copper":"b87343","wood":"a47a4e","glass":"6ac1d2","plastic":"507eaa","rubber":"647888","liquid":"419fc2","tissue":"b76d8b","stone":"9ba6af","ceramic":"b8c9ce"}
const INK="dceef5"
const CYAN="59e3d0"
const GOLD="ffd285"
const BLUE="87baff"
const MUTED="92b7cb"
const DARK="19374a"
## Focused art maps 427 logical pixels into 288 pixels in the production
## 800×350 review frame. A 27px label remains above 18 actual pixels there.
const MINIMUM_LABEL_FONT:=27

static func rect(id: String,parent: String,x: float,y: float,w: float,h: float,fill: String,color: String=INK,layer: int=2,radius: float=9.) -> Dictionary:
	return {"id":id,"type":"round_rect","parent":parent,"x":x,"y":y,"width":w,"height":h,"radius":radius,"fill":fill,"color":color,"stroke":1.8,"layer":layer}
static func disc(id: String,parent: String,x: float,y: float,r: float,fill: String,color: String=INK,layer: int=4) -> Dictionary:
	return {"id":id,"type":"circle","parent":parent,"x":x,"y":y,"radius":r,"fill":fill,"color":color,"stroke":1.8,"layer":layer}
static func oval(id: String,parent: String,x: float,y: float,w: float,h: float,fill: String,color: String=INK,layer: int=2) -> Dictionary:
	return {"id":id,"type":"ellipse","parent":parent,"x":x,"y":y,"width":w,"height":h,"fill":fill,"color":color,"stroke":1.8,"layer":layer}
static func line(id: String,parent: String,x1: float,y1: float,x2: float,y2: float,color: String=INK,stroke: float=3.,layer: int=4) -> Dictionary:
	return {"id":id,"type":"line","parent":parent,"x":x1,"y":y1,"width":x2-x1,"height":y2-y1,"color":color,"stroke":stroke,"layer":layer}
static func label(id: String,parent: String,text: String,x: float,y: float,size: int=28,color: String=INK) -> Dictionary:
	return {"id":id,"type":"text","parent":parent,"text":text,"x":x,"y":y,"font":maxi(MINIMUM_LABEL_FONT,size),"width":780.,"color":color,"layer":24,"label_orientation":"screen"}
static func value(id: String,parent: String,x: float,y: float,expression: String,unit: String="",size: int=35,color: String=CYAN,precision: int=2) -> Dictionary:
	return {"id":id,"type":"value","parent":parent,"x":x,"y":y,"font":size,"width":220.,"color":color,"unit":unit,"precision":precision,"bindings":{"value":expression},"layer":25,"label_orientation":"screen"}
static func group(id: String,parent: String,x: float=0.,y: float=0.) -> Dictionary:
	return {"id":id,"type":"group","parent":parent,"x":x,"y":y}
static func route(id: String,parent: String,points: Array,color: String=INK,stroke: float=3.,closed: bool=false) -> Dictionary:
	return {"id":id,"type":"path","parent":parent,"points":points,"color":color,"stroke":stroke,"closed":closed,"layer":3}
static func particles(id: String,parent: String,path: String,count: int,rate: float,carrier: String="particle",color: String=CYAN) -> Dictionary:
	# The renderer samples the exact same route used for crossing measurements.
	return {"id":id,"type":"particles","route":path,"count":count,"rate":rate,"phase":.071,"motion":"flow","carrier":carrier,"radius":8.,"color":color,"fill":color,"layer":12}

static func _fail(message: String) -> Dictionary:return {"ok":false,"error":message}
static func _known(value: Dictionary,keys: Array) -> bool:return value.keys().all(func(k):return k in keys)
static func _number(v: Variant,lo: float,hi: float) -> bool:return (v is float or v is int) and is_finite(float(v)) and float(v)>=lo and float(v)<=hi
static func _short(v: Variant,n: int) -> bool:return v is String and not v.is_empty() and v.length()<=n and not "\n" in v
static func _name(v: Variant) -> bool:return v is String and RegEx.create_from_string("^[a-z][a-z0-9_]{0,63}$").search(v)!=null
static func _quantity(v: Variant) -> bool:return _name(v) or _number(v,-10000.,10000.)

## A cross-section and material lattice. The outer sleeve is a real occluding
## cover, not a new unrelated picture. Ion dots are illustrative, not atomic
## counts; electron markers move on an interior lane when revealed.
static func material_section(root: String,opt: Dictionary) -> Dictionary:
	if not _known(opt,["material","carrier","lattice","label"]) or opt.get("material","copper") not in COLORS or opt.get("carrier","electron") not in ["electron","particle","packet"] or not opt.get("lattice",true) is bool:return _fail("Material section needs a material, carrier and optional lattice.")
	var material: String=opt.get("material","copper")
	var label_text: String=str(opt.get("label","Material cross-section"))
	if not _short(label_text,44):return _fail("Use a short material-section label.")
	# The two rims and softly shaded body keep the same cylindrical subject
	# recognizable before, during and after the cut. There is no new slide.
	var objects: Array=[rect(root+"_base",root,48,89,744,194,"4c3328",GOLD,1,55.),rect(root+"_inside",root,70,108,700,157,"102c3a","c59666",2,35.)]
	objects[0].paint={"kind":"linear","color":"b87343" if material=="copper" else COLORS[material],"angle":90.}
	objects.append(oval(root+"_rim",root,761,186,58,188,COLORS[material],GOLD,3))
	objects[-1].paint={"kind":"linear","color":"f1be92" if material=="copper" else "b8d0dc","angle":0.}
	objects.append(oval(root+"_cutface",root,761,186,38,151,"112e3b","c59666",4))
	var internal:=root+"_interior";objects.append(group(internal,root))
	var ions: Array=[]
	if opt.get("lattice",true):
		for row in 2:
			for column in 5:
				var x:=127.+float(column)*139.;var y:=143.+float(row)*84.
				var id:=root+"_ion"+str(row*5+column)
				ions.append(id)
				objects.append(disc(id,internal,x,y,21.,"78503c",GOLD,4))
				objects[-1].paint={"kind":"linear","color":"e5b387","angle":45.}
	var path:=root+"_route"
	objects.append(route(path,internal,[[84,185],[735,185]],"48778a",2.))
	var flow:=root+"_flow"
	objects.append(particles(flow,internal,path,8,.22,str(opt.get("carrier","electron")),CYAN))
	objects[-1].radius=6.5
	var cover:=root+"_cover"
	objects.append(rect(cover,root,48,89,744,194,COLORS[material],GOLD,15,55.))
	objects[-1].paint={"kind":"linear","color":"f1be92" if material=="copper" else "b8d0dc","angle":90.}
	objects.append(label(root+"_title",root,label_text,55,53,33))
	objects.append(label(root+"_key",internal,"Fixed positive ions (+)",55,320,25,GOLD))
	objects.append(label(root+"_mobile",internal,"Mobile electrons" if opt.get("carrier","electron")=="electron" else "Moving carriers",480,320,25,CYAN))
	# Charge is a unit/quantity, never the literal count of illustrative dots.
	var unit_group:=root+"_charge_unit";objects.append(group(unit_group,root))
	objects[-1].alpha=0.
	objects.append(label(root+"_unit",unit_group,"Electric charge  Q  •  unit: coulomb (C)",55,367,25,INK))
	var outline:=root+"_outline";var section_mark:=root+"_section_mark";var section_label:=root+"_section_label"
	objects.append(route(outline,root,[[76,89],[764,89],[786,107],[792,130],[792,242],[786,265],[764,283],[76,283],[54,265],[48,242],[48,130],[54,107]],GOLD,3.,true));objects[-1].alpha=0.;objects[-1].layer=17
	objects.append(line(section_mark,root,706,78,706,296,GOLD,2.5,18));objects[-1].dash=true;objects[-1].alpha=0.
	objects.append(label(section_label,root,"Section to inspect",548,340,23,GOLD));objects[-1].alpha=0.

	return {"ok":true,"objects":objects,"roles":{"interior":internal,"cover":cover,"flow":flow,"charge_unit":unit_group},"intro_stages":[{"ids":[outline],"channel":"progress"},{"ids":[root+"_base",root+"_inside",root+"_rim",root+"_cutface",cover],"channel":"alpha"},{"ids":[section_mark,section_label],"channel":"alpha"}],"intro_hidden":[internal],"intro_cleanup":[outline,section_mark,section_label],"main":root+"_base","features":["cylindrical_material_shell","cross_section","repeated_lattice","mobile_carriers","charge_unit"],"operations":["reveal_interior","demonstrate_flow"],"cue_visibility":[unit_group],"cues":{"wire":[root+"_base"],"material":[root+"_base"],"inside":[root+"_inside"],"lattice":ions,"ion":ions,"positive":ions,"electron":[flow,root+"_mobile"],"negative":[flow],"flow":[path,flow],"charge":[unit_group],"coulomb":[unit_group],"unit":[unit_group]}}

## A genuinely structured microscopic illustration. Shells, nucleus and
## charges have different geometry and palette, not floating callout arrows.
static func particle_structure(root: String,opt: Dictionary) -> Dictionary:
	if not _known(opt,["positive","negative","label"]) or not _number(opt.get("positive",3),1.,6.) or not _number(opt.get("negative",3),1.,8.):return _fail("Particle structure requires bounded illustrative charge counts.")
	if int(opt.get("positive",3))!=float(opt.get("positive",3)) or int(opt.get("negative",3))!=float(opt.get("negative",3)):return _fail("Charge counts are integers.")
	var title: String=str(opt.get("label","Simplified atomic structure"))
	if not _short(title,44):return _fail("Use a short structure label.")
	var center:=Vector2(273,184)
	var objects: Array=[label(root+"_title",root,title,45,45,32),disc(root+"_shell1",root,center.x,center.y,129.,"19374a55","547e99",1),disc(root+"_shell2",root,center.x,center.y,95.,"19374a00","6b9db6",2),disc(root+"_nucleus",root,center.x,center.y,55.,"a7735722","b18f7044",3)]
	var protons: Array=[];var electrons: Array=[]
	for i in int(opt.get("positive",3)):
		var v:=center+Vector2.from_angle(TAU*float(i)/float(opt.get("positive",3)))*21.
		var id:=root+"_p"+str(i);protons.append(id)
		objects.append(disc(id,root,v.x,v.y,19.,"ac5a45","ffd0ad",5))
		objects[-1].paint={"kind":"linear","color":"f3bb9d","angle":45.}
		objects.append(line(id+"_h",root,v.x-6.,v.y,v.x+6.,v.y,INK,2.3,6))
		objects.append(line(id+"_v",root,v.x,v.y-6.,v.x,v.y+6.,INK,2.3,6))
	for i in int(opt.get("negative",3)):
		var v:=center+Vector2.from_angle(TAU*float(i)/float(opt.get("negative",3))-.7)*111.
		var id:=root+"_e"+str(i);electrons.append(id)
		objects.append(disc(id,root,v.x,v.y,15.,"217987",CYAN,5))
		objects[-1].paint={"kind":"linear","color":"8cf5e9","angle":45.}
		objects.append(line(id+"_h",root,v.x-6.,v.y,v.x+6.,v.y,INK,2.3,6))
	objects.append(line(root+"_nucleus_lead",root,318,184,462,184,GOLD,2.,3))
	objects.append(label(root+"_positive",root,"Protons: positive (+)",484,192,27,GOLD))
	objects.append(label(root+"_negative",root,"Electrons: negative (−)",484,275,27,CYAN))
	objects.append(line(root+"_electron_lead",root,394,261,462,261,CYAN,2.,3))
	objects.append(label(root+"_nucleus_name",root,"Nucleus",484,148,26,INK))
	objects.append(label(root+"_note",root,"Schematic positions • not electron orbits",45,350,24,MUTED))
	return {"ok":true,"objects":objects,"main":root+"_nucleus","roles":{},"features":["shaded_nucleus","shells","signed_carriers","visual_key"],"operations":[],"cues":{"atom":[root+"_shell1"],"nucleus":protons+[root+"_nucleus_name"],"proton":protons+[root+"_positive"],"positive":protons+[root+"_positive"],"electron":electrons+[root+"_negative"],"negative":electrons+[root+"_negative"],"charge":[root+"_positive",root+"_negative"]}}

## Closed series circuit with exact named endpoint topology. The rendered
## carrier route passes through both device terminals; probes switch polarity
## without rotating the instrument. Quantities are supplied by the author.
static func series_circuit(root: String,opt: Dictionary,symbolic_probes: bool=false,visual_story: bool=false) -> Dictionary:
	if not _known(opt,["voltage","current","resistance","energy","charge","qualitative","label","flow_rate","load","diagram","replacement"]) or opt.get("load","resistor") not in ["resistor","led","motor"] or not opt.get("qualitative",false) is bool or not _number(opt.get("flow_rate",.22),.03,2.):return _fail("Circuit needs supported load and bounded flow rate.")
	var qualitative: bool=opt.get("qualitative",false)
	if not qualitative and not _quantity(opt.get("voltage")):return _fail("Circuit voltage must be a stated number or declared quantity; use qualitative:true for a conceptual circuit.")
	for field in ["voltage","current","resistance","energy","charge"]:
		if opt.has(field) and not _quantity(opt[field]):return _fail("Circuit "+field+" must be a stated number or declared quantity.")
	if opt.has("energy")!=opt.has("charge"):return _fail("Energy and charge readouts must be declared together.")
	for field in ["resistance","charge"]:
		if opt.has(field) and not opt[field] is String and float(opt[field])<=0.:return _fail("Circuit "+field+" must be positive.")
	if opt.has("voltage") and opt.has("current") and opt.has("resistance") and [opt.voltage,opt.current,opt.resistance].all(func(v):return v is float or v is int):
		if absf(float(opt.voltage)-float(opt.current)*float(opt.resistance))>maxf(.0001,absf(float(opt.voltage))*.0001):return _fail("Stated voltage, current and resistance must agree with V = I × R.")
	if opt.has("voltage") and opt.has("energy") and opt.has("charge") and [opt.voltage,opt.energy,opt.charge].all(func(v):return v is float or v is int):
		if absf(float(opt.voltage)-float(opt.energy)/float(opt.charge))>maxf(.0001,absf(float(opt.voltage))*.0001):return _fail("Stated energy per charge must agree with the voltage.")
	if not opt.get("diagram",false) is bool:return _fail("Circuit diagram option must be boolean.")
	if not opt.get("replacement",false) is bool:return _fail("Replacement must be a boolean.")
	if opt.get("replacement",false) and opt.get("load","resistor")!="resistor":return _fail("Resistor replacement requires a resistor load.")
	if opt.get("diagram",false):return series_diagram(root,opt)
	var voltage:=str(opt.get("voltage",1.))
	var title: String=str(opt.get("label","Closed circuit"))
	if not _short(title,42):return _fail("Use a short circuit label.")
	var battery:=root+"_battery";var load:=root+"_load"
	var objects: Array=[label(root+"_title",root,title,42,43,32),{"id":battery,"type":"component","symbol":"battery","parent":root,"x":135.,"y":160.,"width":140.,"height":72.,"rotation":90.,"pivot":[70.,36.],"color":GOLD,"stroke":4.,"layer":8,"polarity":1.,"alpha":0.},{"id":load,"type":"component","symbol":opt.get("load","resistor"),"parent":root,"x":455.,"y":160.,"width":140.,"height":72.,"rotation":90.,"pivot":[70.,36.],"color":INK,"stroke":4.,"layer":8}]
	objects.append(rect(root+"_battery_case",root,101,108,68,104,"36576c",GOLD,8,8.))
	objects[-1].paint={"kind":"linear","color":"608ca4","angle":0.}
	objects.append(rect(root+"_battery_cap",root,101,108,68,26,"b87343",GOLD,9,5.))
	objects.append(rect(root+"_battery_tip",root,123,95,24,14,"b87343",GOLD,9,3.))
	objects.append(line(root+"_battery_top",root,135,90,135,95,GOLD,5.,8))
	objects.append(line(root+"_battery_bottom",root,135,212,135,230,INK,5.,8))
	objects.append(label(root+"_battery_plus",root,"+",181,140,24,GOLD))
	objects.append(label(root+"_battery_minus",root,"−",181,204,24,BLUE))
	var load_body:=load
	if opt.get("load","resistor")=="resistor":
		load_body=root+"_resistor_body"
		objects[2].alpha=0.
		objects.append(rect(load_body,root,427,119,56,82,"ae9170",INK,8,15.))
		objects[-1].paint={"kind":"linear","color":"e2c9aa","angle":0.}
		for j in 3:objects.append(rect(root+"_resistor_ring"+str(j),root,427,130.+float(j)*22.,56,8,"566879",MUTED,9,2.))
		objects.append(line(root+"_resistor_top",root,455,90,455,119,INK,5.,8))
		objects.append(line(root+"_resistor_bottom",root,455,201,455,230,INK,5.,8))
	var first:=root+"_w1";var second:=root+"_w2"
	for pair in [[first,"terminal_a"],[second,"terminal_b"]]:
		objects.append({"id":pair[0],"type":"path","parent":root,"connection":{"from":{"object":battery,"socket":pair[1]},"to":{"object":load,"socket":pair[1]},"route":"straight"},"color":"a6c9d8","stroke":6.,"layer":2})
	var path:=root+"_loop"
	objects.append(route(path,root,[[135,90],[455,90],[455,230],[135,230]],"a6c9d800",1.,true))
	var display_resistance:=root+"_r_display"
	var generated_parameters: Dictionary={}
	if qualitative and not opt.has("resistance"):generated_parameters[display_resistance]=[1.,1.,2.]
	var flow:=root+"_flow"
	objects.append(particles(flow,root,path,10,float(opt.get("flow_rate",.22)),"packet",CYAN))
	objects[-1].radius=6.5
	# A declared R parameter can alter relative flow without inventing amps.
	# Measured/derived physical current remains separately labelled below.
	if opt.get("resistance") is String:objects[-1].bindings={"rate":"clampf("+str(float(opt.get("flow_rate",.22)))+"/maxf(absf("+str(opt.resistance)+"),0.01),0.03,2.0)"}
	elif not generated_parameters.is_empty():objects[-1].bindings={"rate":str(float(opt.get("flow_rate",.22)))+"/"+display_resistance}
	objects.append(label(root+"_battery_label",root,"Source",88,269,27,GOLD))
	objects.append(label(root+"_load_label",root,"Resistor" if opt.get("load","resistor")=="resistor" else str(opt.load).capitalize(),405,269,27))
	objects.append(label(root+"_note",root,"Illustrative charge packets • closed loop",48,366,23,MUTED))
	var circuit_group:=root+"_circuit"
	for item in objects:
		if item.get("parent","")==root and item.id not in [root+"_title",root+"_note"]:item.parent=circuit_group
	if opt.get("replacement",false):
		# Actual resistor art leaves the terminals before its replacement enters.
		var old_art:=group(root+"_old_load",circuit_group)
		var new_art:=group(root+"_new_load",circuit_group,105.);new_art.alpha=0.
		var copies: Array=[]
		for item in objects:
			if not str(item.id).begins_with(root+"_resistor_"):continue
			item.parent=old_art.id
			var copy: Dictionary=item.duplicate(true)
			copy.id=root+"_new_"+str(item.id).trim_prefix(root+"_resistor_")
			copy.parent=new_art.id
			if item.id==load_body:
				copy.fill="779eaf";copy.paint={"kind":"linear","color":"c6dce5","angle":0.}
			copies.append(copy)
		objects.append(old_art);objects.append(new_art);objects.append_array(copies)
	var circuit_body:=group(circuit_group,root,128.)
	circuit_body.presentation_group=true;objects.insert(1,circuit_body)
	var probe_group:=root+"_probes";var forward:=root+"_forward";var reverse:=root+"_reverse";var reading:=root+"_reading"
	var has_probes:=not qualitative or symbolic_probes
	if has_probes:
		objects.append(group(probe_group,root));objects.append(group(forward,probe_group));objects.append(group(reverse,probe_group))
		for pair in [[forward,90.,230.],[reverse,230.,90.]]:
			var owner: String=pair[0]
			objects.append(route(owner+"_red",owner,[[135,pair[1]],[25,pair[1]],[25,285],[599,285],[599,240]],"ff967d",3.))
			objects.append(route(owner+"_blue",owner,[[135,pair[2]],[51,pair[2]],[51,305],[688,305],[688,240]],BLUE,3.))
			objects.append(disc(owner+"_a",owner,135,float(pair[1]),5.,"ff967d","ff967d",11))
			objects.append(disc(owner+"_b",owner,135,float(pair[2]),5.,BLUE,BLUE,11))
		objects.append(rect(root+"_meter",probe_group,550,95,248,145,"28485d",MUTED,10,16.))
		objects.append(rect(root+"_screen",probe_group,566,116,216,74,"122c3a",CYAN,11,6.))
		objects.append(label(root+"_meter_label",probe_group,"Voltmeter",573,87,25))
		if qualitative:
			objects.append(group(reading,probe_group))
			objects.append(label(root+"_sign_pos",reading,"+ V",605,169,42,CYAN))
			objects.append(label(root+"_sign_neg",reading,"− V",605,169,42,BLUE));objects[-1].alpha=0.
		else:objects.append(value(reading,probe_group,580,169,voltage,"V",42,CYAN))
	var energy_group:=root+"_energy";objects.append(group(energy_group,root))
	objects.append(rect(root+"_card",energy_group,538,78,274,207,"29465b",MUTED,12,12.))
	objects.append(label(root+"_energy_lbl",energy_group,"Energy per charge",553,110,24,GOLD))
	if opt.has("energy") and not qualitative:
		objects.append(value(root+"_energy_v",energy_group,552,160,str(opt.energy),"J",29,GOLD))
		objects.append(label(root+"_divide",energy_group,"÷",662,158,27,INK))
		objects.append(value(root+"_charge_v",energy_group,699,160,str(opt.charge),"C",29,CYAN))
		objects.append(line(root+"_fraction_rule",energy_group,553,179,798,179,MUTED,1.5,13))
		objects.append(value(root+"_energy_result",energy_group,558,234,voltage,"V",40,CYAN))
	else:
		objects.append(label(root+"_energy_relation",energy_group,"V = E / Q",559,169,33,CYAN))
		objects.append(label(root+"_energy_units",energy_group,"1 V = 1 J / C",551,224,27,INK))
		objects.append(label(root+"_energy_caption",energy_group,"Energy transferred",551,265,27,GOLD))
	var energy_tiles: Array=[]
	if visual_story and not qualitative and _number(opt.get("energy"),1.,6.) and _number(opt.get("charge"),1.,6.) and float(opt.energy)==floorf(float(opt.energy)) and float(opt.charge)==floorf(float(opt.charge)):
		for item in objects:
			if item.id==root+"_card":item.height=232.
			elif item.id==root+"_energy_result":item.y=254.
		for row in [[int(opt.energy),555.,GOLD,"j"],[int(opt.charge),700.,CYAN,"c"]]:
			for j in int(row[0]):
				var tile_id:=root+"_tile_"+str(row[3])+str(j)
				var tile:=rect(tile_id,energy_group,float(row[1])+float(j)*15.,188.,11.,12.,str(row[2]),str(row[2]),14,2.)
				tile.alpha=0.
				objects.append(tile);energy_tiles.append(tile_id)
	# Heat is spatially tied to the load. The emerging warm halo and
	# moving energy marks use one bounded illustrative transfer cycle.
	# They are not a calibrated temperature measurement.
	var heat_group:=root+"_heat";objects.append(group(heat_group,energy_group))
	if opt.get("load","resistor")=="resistor":
		var halo:=oval(root+"_heat_field",heat_group,455,160,104,132,"e9a24a24","ffc67144",1)
		halo.bindings={"alpha":"0.25+0.2*sin(t*3.0)*sin(t*3.0)","width":"104+12*sin(t*2.0)*sin(t*2.0)","height":"132+12*sin(t*2.0)*sin(t*2.0)"}
		objects.append(halo)
	for j in 3:
		var heat_id:=root+"_heat"+str(j)
		var x:=391.+float(j)*37.
		objects.append(route(heat_id,heat_group,[[x,97],[x-7,83],[x+7,69],[x,55]],GOLD,2.5))
		objects[-1].bindings={"progress":"fmod(maxf(0,t*0.55+"+str(float(j)/3.)+"),1.0)"}
		objects[-1].arrowhead=true
	var state_group:=root+"_state";objects.append(group(state_group,root));objects[-1].alpha=0.
	objects.append(rect(root+"_state_card",state_group,538,78,274,207,"243e53",MUTED,10,12.))
	var definitions: Dictionary={}
	var current: String=str(opt.get("current",""))
	if current.is_empty() and opt.has("resistance") and opt.has("voltage"):
		current=root+"_current_model";definitions[current]={"expression":voltage+"/("+str(opt.resistance)+")","unit":"A"}
	objects.append(label(root+"_state_title",state_group,"Relative change" if qualitative else "Electrical values",550,111,27,INK))
	if not qualitative and not current.is_empty():
		objects.append(label(root+"_current_label",state_group,"Current",551,153,23,CYAN))
		objects.append(value(root+"_current_value",state_group,551,196,current,"A",35,CYAN))
	else:
		objects.append(label(root+"_current_label",state_group,"Charge flow",550,157,27,CYAN))
	if not qualitative and opt.has("resistance"):
		objects.append(value(root+"_resistance_value",state_group,551,253,str(opt.resistance),"Ω",30,GOLD))
	else:
		objects.append(label(root+"_resistance_label",state_group,"Resistance",550,224,27,GOLD))
		objects.append(label(root+"_resistance_note",state_group,"Same voltage",550,277 if qualitative else 265,27,MUTED))
	var relative_flow: String=root+"_flow_relative" if qualitative else ""
	var relative_resistance: String=root+"_r_relative" if qualitative else ""
	if qualitative:
		# Widths are bound by the director to the same positive R model as
		# the carriers. These are explicitly relative displays, not meters.
		for row in [[relative_flow,174.,CYAN],[relative_resistance,235.,GOLD]]:
			objects.append(rect(str(row[0])+"_bg",state_group,550,float(row[1]),246,10,"132b3a",MUTED,11,4.))
			objects.append(rect(str(row[0]),state_group,550,float(row[1]),246,10,row[2],row[2],12,4.))
	var units_group:=root+"_units";objects.append(group(units_group,root));objects[-1].alpha=0.
	objects.append(rect(root+"_units_card",units_group,538,78,274,207,"243e53",MUTED,10,12.))
	objects.append(label(root+"_units_title",units_group,"Quantity → unit",551,111,27,INK))
	objects.append(label(root+"_voltage_unit",units_group,"V: volt (V)",551,159,27,GOLD));objects[-1].alpha=0.
	objects.append(label(root+"_current_unit",units_group,"I: ampere (A)",551,203,27,CYAN));objects[-1].alpha=0.
	objects.append(label(root+"_resistance_unit",units_group,"R: ohm (Ω)",551,247,27,INK));objects[-1].alpha=0.
	var operations: Array=["demonstrate_flow","transfer_energy"]
	if not generated_parameters.is_empty():operations.append("increase_resistance")
	if has_probes:operations.append_array(["measure_between","reverse_probes"])
	if opt.get("replacement",false):operations.append("replace_load")
	return {"ok":true,"objects":objects,"main":root+"_battery_case","roles":{"circuit":circuit_group,"flow":flow,"source":root+"_battery_case","load":load_body,"resistance":load_body,"wire":first,"top_wire":first,"bottom_wire":second,"old_load":root+"_old_load" if opt.get("replacement",false) else "","new_load":root+"_new_load" if opt.get("replacement",false) else "","probes":probe_group if has_probes else "","forward":forward if has_probes else "","reverse":reverse if has_probes else "","reading":reading if has_probes else "","energy":energy_group,"state":state_group,"units":units_group,"relative_resistance":relative_resistance,"relative_flow":relative_flow},"features":["physical_source_housing","connected_source","connected_load","closed_route","energy_transfer","derived_current"],"operations":operations,"topology":{"closed":true,"components":[battery,load],"connections":[first,second]},"voltage":voltage,"derived":definitions,"parameters":generated_parameters,"resistance_parameter":display_resistance if not generated_parameters.is_empty() else "","display_resistance_only":not generated_parameters.is_empty(),"energy_tiles":energy_tiles,"qualitative":qualitative,"relative_bar_width":246.,"cue_visibility":[state_group,units_group],"cue_reveals":[root+"_voltage_unit",root+"_current_unit",root+"_resistance_unit"],"cues":{"source":[root+"_battery_case",root+"_battery_label"],"battery":[root+"_battery_case",root+"_battery_label"],"load":[load_body,root+"_load_label"],"resistor":[load_body,state_group,root+"_load_label"],"resistance":[load_body,state_group,root+"_resistance_unit"]+([relative_resistance] if qualitative else []),"flow":[flow],"current":[flow,state_group,root+"_current_unit"]+([relative_flow] if qualitative else []),"charge":[flow],"energy":[energy_group,load_body],"heat":[energy_group,heat_group],"voltage":[root+"_battery_case",root+"_voltage_unit"],"units":[units_group],"quantities":[units_group],"volt":[units_group,root+"_voltage_unit"],"ampere":[units_group,root+"_current_unit"],"amp":[units_group,root+"_current_unit"],"ohm":[units_group,root+"_resistance_unit"],"joule":[energy_group],"coulomb":[energy_group],"closed":[first,second],"wire":[first,second],"circuit":[first,second]}}

## Composable ideal-circuit view. Components retain identity and both
## terminal connections; every wire and tracer is evaluated from live sockets.
## Geometric dimensions are illustrative drawing coordinates, not resistance.
static func series_diagram(root: String,opt: Dictionary) -> Dictionary:
	var circuit:=root+"_circuit"
	var source:=root+"_battery"
	var load:=root+"_load"
	var top:=root+"_w1"
	var bottom:=root+"_w2"
	var route_id:=root+"_loop"
	var flow:=root+"_flow"
	var trace_a:=root+"_node_a"
	var trace_b:=root+"_node_b"
	var objects: Array=[group(circuit,root)]
	objects.append({"id":source,"type":"component","symbol":"battery","parent":circuit,"x":215.,"y":183.,"width":126.,"height":56.,"rotation":90.,"pivot":[63.,28.],"color":GOLD,"stroke":5.,"layer":8,"polarity":1.})
	objects.append({"id":load,"type":"component","symbol":opt.get("load","resistor"),"parent":circuit,"x":620.,"y":183.,"width":126.,"height":56.,"rotation":90.,"pivot":[63.,28.],"color":INK,"stroke":5.,"layer":8})
	for row in [[top,trace_a,"terminal_a",CYAN],[bottom,trace_b,"terminal_b",BLUE]]:
		var connection: Dictionary={"from":{"object":source,"socket":row[2]},"to":{"object":load,"socket":row[2]},"route":"offset"}
		objects.append({"id":row[0],"type":"path","parent":circuit,"connection":connection,"height":0.,"color":"a6c9d8","stroke":5.,"layer":2})
		objects.append({"id":row[1],"type":"path","parent":circuit,"connection":connection.duplicate(true),"height":0.,"color":row[3],"stroke":9.,"alpha":0.,"layer":3})
		for j in 2:
			var marker:=disc(str(row[1])+str(j),circuit,0.,0.,7.,row[3],row[3],10)
			marker.alpha=0.
			marker.anchor={"to":source if j==0 else load,"socket":row[2]}
			objects.append(marker)
	objects.append({"id":route_id,"type":"path","parent":circuit,"connection_chain":[{"id":top},{"id":bottom,"reverse":true}],"closed":true,"color":"00000000","stroke":1.,"layer":1})
	objects.append(particles(flow,root,route_id,12,float(opt.get("flow_rate",.22)),"packet",CYAN))
	objects[-1].alpha=0.
	var title:=label(root+"_title",root,str(opt.get("label","Circuit connections")),42,43,32)
	objects.append(title)
	return {"ok":true,"objects":objects,"main":source,"roles":{"circuit":circuit,"source":source,"battery":source,"source terminals":source,"load":load,"resistor":load,"resistor terminals":load,"wire":top,"top_wire":top,"bottom_wire":bottom,"flow":flow,"node":trace_a,"node_a":trace_a,"node_b":trace_b},"features":["connected_source","connected_load","dynamic_connected_geometry","node_trace","closed_route"],"operations":["demonstrate_flow","bend_wire","stretch_wire","move_load","trace_node","compare_nodes"],"topology":{"closed":true,"components":[source,load],"connections":[top,bottom]},"diagram":true,"wire_traces":{top:trace_a,bottom:trace_b},"cues":{"source":[source],"battery":[source],"resistor":[load],"load":[load],"wire":[top,bottom],"node":[top,bottom],"connection":[top,bottom],"terminal":[source,load]}}

## A measurement section is driven by the actual particle crossing detector.
## Each explicit rate is one fixed experiment; changing experiment means
## showing a second independently measured panel, not silently resetting Q.
static func flux_meter(root: String,opt: Dictionary,at: float,duration: float) -> Dictionary:
	if not _known(opt,["packets_per_interval","packet_weight","interval","unit","label","continuous"]) or not _number(opt.get("packets_per_interval"),1.,12.) or not _number(opt.get("packet_weight"),.000001,100.) or not _number(opt.get("interval",1.),.25,4.) or opt.get("unit","C") not in ["C","L","g","items"] or not opt.get("continuous",false) is bool:return _fail("Flow measurement needs stated packet count, weight, interval and unit.")
	var n:=int(opt.packets_per_interval)
	if float(n)!=float(opt.packets_per_interval):return _fail("Packet count per interval is integral.")
	var interval:=float(opt.get("interval",1.))
	var unit: String=opt.get("unit","C")
	var title: String=str(opt.get("label","Measure flow through a section"))
	if not _short(title,45):return _fail("Use a short flow title.")
	var count:=maxi(4,n*2)
	var rate:=float(n)/float(count)/interval
	var path:=root+"_path";var flow:=root+"_flow"
	var q:=root+"_q";var elapsed:=root+"_time";var average:=root+"_avg"
	var finish:=minf(duration,at+interval)
	var measured_end: float=duration if opt.get("continuous",false) else finish
	var objects: Array=[label(root+"_title",root,title,44,46,32),rect(root+"_tube",root,43,79,754,124,"416577","9bc8d8",1,25.),rect(root+"_inside",root,57,94,726,94,"133649","6b9aaf",2,18.),route(path,root,[[66,140],[774,140]],"5d889b",3.),particles(flow,root,path,count,rate,"packet" if unit=="C" else "particle",CYAN)]
	objects.append(rect(root+"_plane",root,410,66,20,150,"ffce7733",GOLD,13,5.))
	objects.append(label(root+"_plane_label",root,"Measurement plane",450,122,24,GOLD))
	for index in 3:objects.append(rect(root+"_card"+str(index),root,43.+float(index)*252.,232,237,94,"243e53","678b9d",2,10.))
	objects.append(label(root+"_q_label",root,"Passed amount",55,259,24))
	objects.append(label(root+"_t_label",root,"Elapsed time",308,259,24))
	objects.append(label(root+"_avg_label",root,"Average rate",560,259,24))
	objects.append(value(root+"_q_value",root,55,310,q,unit,38,CYAN))
	objects.append(value(root+"_t_value",root,308,310,elapsed,"s",38,INK))
	objects.append(value(root+"_avg_value",root,560,310,average,"A" if unit=="C" else unit+"/s",38,GOLD))
	objects.append(label(root+"_relation",root,"I = Q / Δt" if unit=="C" else "Average rate = amount / time",44,367,27,CYAN))
	var timer_bar:=rect(root+"_timerbar",root,308,320,210,4,CYAN,CYAN,4,2.)
	timer_bar.bindings={"width":"210*clampf((t-"+str(at)+")/"+str(maxf(.001,measured_end-at))+",0,1)"};objects.append(timer_bar)
	var measures: Array=[{"id":q,"type":"crossings","source":flow,"at":.5,"start":at,"end":measured_end,"direction":"forward","weight":float(opt.packet_weight),"unit":unit},{"id":elapsed,"type":"elapsed","start":at,"end":measured_end,"unit":"s"},{"id":average,"type":"derived","expression":q+"/maxf("+elapsed+",0.000001)","unit":"A" if unit=="C" else unit+"/s"}]
	return {"ok":true,"objects":objects,"main":root+"_tube","roles":{"flow":flow},"features":["channel_cross_section","moving_packets","measurement_plane","elapsed_timer","measured_amount","derived_rate"],"operations":["demonstrate_flow"],"measurements":measures,"expected":{"at":finish,"amount":float(n)*float(opt.packet_weight)*(finish-at)/interval,"measurement":q,"elapsed":elapsed,"average":average},"cues":{"flow":[flow],"plane":[root+"_plane",root+"_plane_label"],"section":[root+"_plane"],"charge":[root+"_q_value"],"amount":[root+"_q_value"],"quantity":[root+"_q_value"],"time":[root+"_t_value",root+"_timerbar"],"second":[root+"_t_value"],"current":[root+"_avg_value",root+"_relation"],"average":[root+"_avg_value",root+"_relation"],"ampere":[root+"_avg_value"],"value":[root+"_q_value",root+"_t_value",root+"_avg_value"],"equation":[root+"_relation"]}}

## A generic shared-model ratio view: two physical quantities and the result.
## No assumed measurement values, units or formulas.
static func ratio(root: String,opt: Dictionary) -> Dictionary:
	if not _known(opt,["numerator","denominator","result","labels","units"]) or not _quantity(opt.get("numerator")) or not _quantity(opt.get("denominator")) or not _quantity(opt.get("result")):return _fail("Ratio requires numerator, denominator and result quantities.")
	var labels: Variant=opt.get("labels",["Amount","Interval","Ratio"])
	var units: Variant=opt.get("units",["","",""])
	if not labels is Array or labels.size()!=3 or not labels.all(func(s):return _short(s,22)) or not units is Array or units.size()!=3 or not units.all(func(s):return s is String and s.length()<=12):return _fail("Ratio needs three short quantity labels and units.")
	var objects: Array=[]
	for i in 3:
		var x:=24.+float(i)*278.
		objects.append(rect(root+"_card"+str(i),root,x,70,244,212,"29475c","81a6ba",2,18.))
		objects.append(label(root+"_label"+str(i),root,labels[i],x+13,120,29))
		objects.append(value(root+"_val"+str(i),root,x+13,210,str(opt[["numerator","denominator","result"][i]]),str(units[i]),43,[CYAN,GOLD,INK][i]))
	objects.append(label(root+"_divide",root,"÷",276,183,35,INK))
	objects.append(label(root+"_equals",root,"=",554,183,35,INK))
	return {"ok":true,"objects":objects,"main":root+"_card0","roles":{},"features":["shared_model_readouts","ratio_comparison"],"operations":[],"cues":{"numerator":[root+"_val0",root+"_label0"],"denominator":[root+"_val1",root+"_label1"],"amount":[root+"_val0"],"charge":[root+"_val0"],"quantity":[root+"_val0"],"time":[root+"_val1"],"current":[root+"_val2"],"rate":[root+"_val2"],"result":[root+"_val2",root+"_label2"],"divide":[root+"_divide"],"ratio":[root+"_divide",root+"_equals"],"equation":[root+"_val0",root+"_val1",root+"_val2"],"value":[root+"_val0",root+"_val1",root+"_val2"]}}

## Fixed-center rotary transmission. Radii are the authored ratio; the
## tangent path, pulley profile and follower rotation all share that ratio.
static func transmission(root: String,opt: Dictionary) -> Dictionary:
	if not _known(opt,["driver_radius","driven_radius","label"]) or not _number(opt.get("driver_radius"),.5,2.) or not _number(opt.get("driven_radius"),.5,2.):return _fail("Transmission needs two stated relative radii in .5–2.")
	var ra:=float(opt.driver_radius);var rb:=float(opt.driven_radius)
	var scale_factor:=96./maxf(ra,rb);ra*=scale_factor;rb*=scale_factor
	var a:=Vector2(218,176);var b:=Vector2(615,176)
	var axis: Vector2=(b-a).normalized()
	var angle:=acos(clampf((ra-rb)/a.distance_to(b),-1.,1.))
	var points: Array=[]
	for i in 25:
		var p:=b+axis.rotated(lerpf(angle,-angle,float(i)/24.))*rb
		points.append([p.x,p.y])
	for i in 25:
		var p:=a+axis.rotated(lerpf(-angle,angle-TAU,float(i)/24.))*ra
		points.append([p.x,p.y])
	var title: String=str(opt.get("label","Fixed-centre transmission"))
	if not _short(title,44):return _fail("Use a short transmission label.")
	var path:=root+"_belt"
	var objects: Array=[label(root+"_title",root,title,45,43,32),route(path,root,points,"9fbfcb",8.,true)]
	for row in [[root+"_driver",a,ra],[root+"_driven",b,rb]]:
		var id: String=row[0];var center: Vector2=row[1];var radius: float=row[2]
		objects.append(group(id,root,center.x,center.y))
		objects.append(disc(id+"_rim",id,0,0,radius,"456173",GOLD if id.ends_with("_driver") else CYAN,5))
		objects.append(disc(id+"_hub",id,0,0,radius*.19,"a9bdc7",INK,7))
		for spoke in 5:
			var p:=Vector2.from_angle(TAU*float(spoke)/5.)*radius*.82
			objects.append(line(id+"_s"+str(spoke),id,p.x*.23,p.y*.23,p.x,p.y,"b7d0dc",8.,6))
		objects.append(disc(id+"_mark",id,radius*.67,0,radius*.10,GOLD,GOLD,9))
	objects.append(label(root+"_inlabel",root,"Driver",174,326,28,GOLD))
	objects.append(label(root+"_outlabel",root,"Driven",570,326,28,CYAN))
	# A marker traverses the same belt arc-length as the wheels. The
	# director installs the phase expression from the driver track.
	var marker:=root+"_marker"
	objects.append({"id":marker,"type":"point","parent":root,"radius":7.,"color":GOLD,"layer":12,"follow":{"path":path,"progress":"0"}})
	var math: Script=load("res://scripts/procedural_animation/motion_math.gd")
	var length: float=float(math.compile_path(points,true).length)
	return {"ok":true,"objects":objects,"main":root+"_driver_rim","roles":{"driver":root+"_driver","driven":root+"_driven","marker":marker},"features":["two_rotating_wheels","tangent_belt","no_slip_ratio","belt_marker"],"operations":["operate"],"ratio":ra/rb,"radius":ra,"path_length":length,"cues":{"driver":[root+"_driver_rim",root+"_inlabel"],"driven":[root+"_driven_rim",root+"_outlabel"],"input":[root+"_driver_rim"],"output":[root+"_driven_rim"],"belt":[path,marker],"ratio":[root+"_driver_mark",root+"_driven_mark"],"rotation":[root+"_driver",root+"_driven"]}}

## An axial piston-cylinder mechanism with rigid rod and handle, a
## transparent section and visible chamber compression/expansion. This
## does not claim a pressure law unless a model is supplied separately.
static func piston(root: String,opt: Dictionary) -> Dictionary:
	if not _known(opt,["label","material","fluid"]) or opt.get("material","metal") not in COLORS or opt.get("fluid","gas") not in ["gas","liquid"]:return _fail("Piston needs material and gas/liquid chamber.")
	var title: String=str(opt.get("label","Piston and cylinder cutaway"))
	if not _short(title,45):return _fail("Use a short mechanism label.")
	var piston_id:=root+"_piston";var fill:=root+"_fluid"
	var objects: Array=[label(root+"_title",root,title,44,44,32),rect(root+"_housing",root,165,95,590,170,COLORS[opt.get("material","metal")],INK,2,18.),rect(root+"_chamber",root,182,111,556,138,"153747","91b6c7",3,10.),rect(fill,root,410,119,319,122,"4ca3b055",CYAN,4,8.),group(piston_id,root,410,180)]
	objects.append(rect(piston_id+"_seal",piston_id,-20,-63,40,126,"6c8190",INK,10,7.))
	objects.append(rect(piston_id+"_rod",piston_id,-230,-12,215,24,"acbfc9",INK,8,5.))
	objects.append(rect(piston_id+"_handle",piston_id,-245,-52,24,104,"c0a178",GOLD,9,7.))
	objects.append(label(root+"_rodlabel",root,"Rigid rod and seal",45,318,27))
	objects.append(label(root+"_fluidlabel",root,"Variable chamber",529,318,27,CYAN))
	objects.append(rect(root+"_port",root,738,158,47,44,"6d8c9a",INK,7,4.))
	return {"ok":true,"objects":objects,"main":root+"_housing","roles":{"piston":piston_id,"fluid":fill},"features":["cutaway_housing","piston_seal","rigid_rod","variable_chamber"],"operations":["operate"],"fluid":str(opt.get("fluid","gas")),"cues":{"piston":[piston_id+"_seal"],"seal":[piston_id+"_seal"],"rod":[piston_id+"_rod"],"chamber":[fill],"volume":[fill],"gas":[fill],"fluid":[fill],"port":[root+"_port"]}}

## A comparative quantitative illustration. Both bars and readouts use
## the identical declared quantities and domain; no assumed measurements.
static func comparison(root: String,opt: Dictionary) -> Dictionary:
	if not _known(opt,["values","labels","maximum","unit","label"]) or not opt.get("values") is Array or opt.values.size()!=2 or not opt.values.all(_quantity) or not opt.get("labels") is Array or opt.labels.size()!=2 or not opt.labels.all(func(s):return _short(s,27)) or not _number(opt.get("maximum"),.000001,10000.):return _fail("Comparison needs two named quantities and a stated common positive maximum.")
	var title: String=str(opt.get("label","Compare on the same scale"))
	var unit: String=str(opt.get("unit",""))
	if not _short(title,45) or unit.length()>12:return _fail("Use short labels and units.")
	var objects: Array=[label(root+"_title",root,title,43,49,32)]
	for i in 2:
		var y:=100.+float(i)*117.
		objects.append(label(root+"_name"+str(i),root,opt.labels[i],46,y,25))
		objects.append(rect(root+"_track"+str(i),root,46,y+15,570,43,"1a3546",MUTED,2,7.))
		var bar:=rect(root+"_bar"+str(i),root,46,y+15,570,43,[CYAN,GOLD][i],[CYAN,GOLD][i],4,7.)
		bar.bindings={"width":"maxf(0.0,570.0*clampf(("+str(opt.values[i])+")/"+str(opt.maximum)+",0.0,1.0))"}
		objects.append(bar)
		objects.append(value(root+"_number"+str(i),root,636,y+46,str(opt.values[i]),unit,31,[CYAN,GOLD][i]))
	objects.append(label(root+"_scale",root,"Common scale",46,340,23,MUTED))
	return {"ok":true,"objects":objects,"main":root+"_track0","roles":{},"features":["shared_quantity_comparison","common_scale","bound_geometry","live_values"],"operations":[],"bounds":opt.values.map(func(q):return {"expression":str(q),"minimum":0.,"maximum":float(opt.maximum)}),"cues":{"first":[root+"_bar0",root+"_number0"],"second":[root+"_bar1",root+"_number1"],"compare":[root+"_bar0",root+"_bar1"],"quantity":[root+"_number0",root+"_number1"],"scale":[root+"_scale"],"value":[root+"_number0",root+"_number1"]}}

## Idealized small-deflection cantilever under an end force. The shape is
## the normalized Euler–Bernoulli tip-load deflection, not a freehand bend.
## The author provides the maximum display deflection relative to span;
## a dimensionless operating fraction varies this illustrative load.
static func cantilever(root: String,opt: Dictionary) -> Dictionary:
	if not _known(opt,["material","deflection_fraction","label"]) or opt.get("material","metal") not in COLORS or not _number(opt.get("deflection_fraction"),.005,.12):return _fail("Cantilever needs a material and a small illustrative tip-deflection/span ratio.")
	var title: String=str(opt.get("label","Fixed beam under end load"))
	if not _short(title,45):return _fail("Use a short beam title.")
	var objects: Array=[label(root+"_title",root,title,43,49,32)]
	objects.append(rect(root+"_support",root,58,81,112,242,"526675",MUTED,1,5.))
	for j in 7:objects.append(line(root+"_hatch"+str(j),root,64,88.+float(j)*33.,163,110.+float(j)*33.,MUTED,2.,2))
	objects.append(route(root+"_baseline",root,[[170,158],[750,158]],"92b7cb66",2.))
	var body:=route(root+"_beam",root,[[170,158],[750,158]],COLORS[opt.get("material","metal")],22.)
	body.layer=5
	objects.append(body)
	var tip:=rect(root+"_tip",root,726,114,48,36,"be9160",GOLD,8,5.)
	objects.append(tip)
	objects.append(label(root+"_fixed",root,"Fixed support",50,344,23))
	objects.append(label(root+"_note",root,"Illustrative deformation",478,344,24,MUTED))
	return {"ok":true,"objects":objects,"main":root+"_beam","roles":{"beam":body.id,"load":tip.id},"features":["fixed_support","deforming_beam","coupled_tip_load","normalized_elastic_shape"],"operations":["operate"],"tip_deflection":580.*float(opt.deflection_fraction),"cues":{"support":[root+"_support"],"fixed":[root+"_support"],"beam":[body.id],"bend":[body.id],"load":[tip.id],"force":[tip.id],"tip":[tip.id]}}

## A traveling phase is not transport of the medium. Every marker has a
## fixed equilibrium position and oscillates about it; the highlighted
## marker stays the same physical identity for the entire scene.
static func wave(root: String,opt: Dictionary,at: float) -> Dictionary:
	if not _known(opt,["mode","cycles_per_second","wavelength_fraction","amplitude_fraction","label"]) or opt.get("mode","transverse") not in ["transverse","longitudinal"] or not _number(opt.get("cycles_per_second",.5),.15,1.) or not _number(opt.get("wavelength_fraction",1.),.5,2.):return _fail("Wave needs a bounded mode, display frequency and wavelength relative to the span.")
	var transverse: bool=opt.get("mode","transverse")=="transverse"
	var amplitude: Variant=opt.get("amplitude_fraction",.12 if transverse else .32)
	if not _number(amplitude,.04 if transverse else .05,.2 if transverse else .4):return _fail("Wave amplitude is a fraction of span (transverse) or equilibrium spacing (longitudinal).")
	var title: String=str(opt.get("label","Transverse traveling wave" if transverse else "Longitudinal traveling wave"))
	if not _short(title,44):return _fail("Use a short wave label.")
	var span:=624.
	var spacing:=span/12.
	# Limit vertical travel to the drawing region while preserving the
	# stated normalized amplitude: the span is the horizontal baseline.
	var pixels: float=float(amplitude)*(span if transverse else spacing)
	var omega: float=TAU*float(opt.get("cycles_per_second",.5))
	var wavelength: float=float(opt.get("wavelength_fraction",1.))
	var center:=183.
	var objects: Array=[label(root+"_title",root,title,42,43,32),line(root+"_axis",root,70,center,770,center,MUTED,2.,1)]
	objects[-1].dash=true
	var prior: String=""
	for j in 13:
		var x:=108.+spacing*float(j)
		var id:=root+"_mass"+str(j)
		var angle: float=TAU*float(j)/12./wavelength
		var shift: String=str(pixels)+"*sin("+str(omega)+"*(t-"+str(at)+")-"+str(angle)+")"
		# Equilibrium positions are visible even while the medium oscillates.
		objects.append(disc(root+"_rest"+str(j),root,x,center,3.5,"68899a","68899a",2))
		var bead:=disc(id,root,x,center,8. if j!=6 else 12.,CYAN if j!=6 else GOLD,INK,6)
		bead.sockets={"center":[0.,0.]}
		if transverse:bead.bindings={"y":str(center)+"+("+shift+")"}
		else:bead.bindings={"x":str(x)+"+("+shift+")"}
		objects.append(bead)
		if transverse and not prior.is_empty():
			objects.append({"id":root+"_link"+str(j),"type":"path","parent":root,"connection":{"from":{"object":prior,"socket":"center"},"to":{"object":id,"socket":"center"},"route":"straight"},"color":"9bc7d6","stroke":3.,"layer":3})
		prior=id
	objects.append(label(root+"_key",root,"Gold marker: one oscillating particle",42,337,24,GOLD))
	objects.append(label(root+"_motion",root,"Up/down motion" if transverse else "Back/forth motion",548,337,24,CYAN))
	return {"ok":true,"objects":objects,"main":root+"_mass6","roles":{},"features":["fixed_equilibrium_positions","persistent_particle_identity","traveling_phase","transverse_motion" if transverse else "longitudinal_motion"],"operations":[],"cues":{"particle":[root+"_mass6"],"tracer":[root+"_mass6"],"gold":[root+"_mass6"],"equilibrium":[root+"_axis",root+"_rest6"],"wave":[root+"_mass3",root+"_mass6",root+"_mass9"],"motion":[root+"_motion"]}}

## Small-angle pendulum or ideal spring-mass oscillator. Both are
## illustrative harmonic models, not inferred masses, lengths or stiffness.
static func oscillator(root: String,opt: Dictionary,at: float) -> Dictionary:
	if not _known(opt,["mode","cycles_per_second","amplitude","label"]) or opt.get("mode","pendulum") not in ["pendulum","spring_mass"] or not _number(opt.get("cycles_per_second",.5),.15,1.):return _fail("Oscillator needs a mode and bounded illustrative display frequency.")
	var pendulum: bool=opt.get("mode","pendulum")=="pendulum"
	var amplitude: Variant=opt.get("amplitude",12. if pendulum else .2)
	if not _number(amplitude,3. if pendulum else .05,15. if pendulum else .25):return _fail("Pendulum amplitude is degrees (3..15); spring amplitude is a fraction of equilibrium length (.05.. .25).")
	var title: String=str(opt.get("label","Small-angle pendulum" if pendulum else "Ideal spring–mass oscillator"))
	if not _short(title,44):return _fail("Use a short oscillator label.")
	var phase: String="cos("+str(TAU*float(opt.get("cycles_per_second",.5)))+"*(t-"+str(at)+"))"
	var objects: Array=[label(root+"_title",root,title,42,43,32)]
	if pendulum:
		var arm:=root+"_arm"
		objects.append(rect(root+"_support",root,324,65,192,25,"577284",INK,2,4.))
		objects.append(line(root+"_rest",root,420,95,420,295,MUTED,2.,1))
		objects[-1].dash=true
		var pivot:=group(arm,root,420,95)
		pivot.bindings={"rotation":str(float(amplitude))+"*"+phase}
		objects.append(pivot)
		objects.append(line(root+"_rod",arm,0,0,0,174,INK,7.,5))
		objects.append(disc(root+"_bob",arm,0,174,25.,GOLD,INK,7))
		objects[-1].paint={"kind":"linear","color":"ffe2a3","angle":45.}
		objects.append(disc(root+"_pivot",root,420,95,10.,INK,GOLD,9))
		objects.append(label(root+"_fixed",root,"Fixed pivot",555,109,26))
		objects.append(label(root+"_length",root,"Rigid length",50,216,26,CYAN))
		objects.append(label(root+"_note",root,"Illustrative small-angle motion",42,337,24,MUTED))
		return {"ok":true,"objects":objects,"main":root+"_bob","roles":{},"features":["fixed_pivot","rigid_length","harmonic_motion","coupled_bob"],"operations":[],"cues":{"pivot":[root+"_pivot"],"fixed":[root+"_support"],"rod":[root+"_rod"],"length":[root+"_rod"],"mass":[root+"_bob"],"bob":[root+"_bob"],"equilibrium":[root+"_rest"]}}
	var length_expression: String="285+"+str(285.*float(amplitude))+"*"+phase
	objects.append(rect(root+"_support",root,65,91,60,178,"577284",INK,2,4.))
	for j in 5:objects.append(line(root+"_hatch"+str(j),root,72,105.+float(j)*31.,118,122.+float(j)*31.,MUTED,2.,3))
	objects.append(line(root+"_mount",root,125,195,147,195,INK,5.,5))
	objects.append(line(root+"_rail",root,140,237,743,237,MUTED,4.,2))
	objects.append(line(root+"_rest",root,484.5,90,484.5,280,MUTED,2.,1))
	objects[-1].dash=true
	objects.append({"id":root+"_coil","type":"coil","parent":root,"x":147.,"y":155.,"width":285.,"height":40.,"turns":12,"color":CYAN,"stroke":4.,"layer":5,"bindings":{"width":length_expression}})
	var mass:=rect(root+"_mass",root,432,155,105,80,"ad8752",GOLD,7,9.)
	mass.bindings={"x":"147+("+length_expression+")"}
	mass.paint={"kind":"linear","color":"e9bb77","angle":90.}
	objects.append(mass)
	objects.append(label(root+"_elastic",root,"Elastic spring",155,111,26,CYAN))
	objects.append(label(root+"_fixed",root,"Fixed support",43,315,24))
	objects.append(label(root+"_note",root,"Illustrative harmonic motion",447,337,24,MUTED))
	return {"ok":true,"objects":objects,"main":root+"_mass","roles":{},"features":["fixed_support","deforming_spring","coupled_mass","harmonic_motion"],"operations":[],"cues":{"spring":[root+"_coil"],"mass":[root+"_mass"],"fixed":[root+"_support"],"support":[root+"_support"],"equilibrium":[root+"_rest"],"stretch":[root+"_coil"]}}

## Reference-class AC lesson from compact parameters, not copied narration.
## The source terminal polarity, current graph and both readouts use a
## single phase/voltage/current model; electron displacement is its
## opposite-direction integral up to an illustrative display factor.
static func ac_circuit(root: String,opt: Dictionary,at: float,teach_rms: bool=false,story_signs: Array=[],visual_story: bool=false,story_details: Array=[]) -> Dictionary:
	if not _known(opt,["peak_voltage","resistance","period","label","qualitative","mode","rms_current"]) or not opt.get("qualitative",false) is bool or opt.get("mode","ac") not in ["ac","dc"] or not _number(opt.get("period",8.),2.,8.):return _fail("Circuit needs ac/dc mode and a 2–8 second display cycle.")
	var qualitative: bool=opt.get("qualitative",false)
	if not qualitative and (not _number(opt.get("peak_voltage"),.1,240.) or not _number(opt.get("resistance"),1.,10000.)):return _fail("Resistive AC needs stated positive peak voltage and resistance; use qualitative:true for a normalized conceptual signal.")
	for key in ["peak_voltage","resistance"]:
		if opt.has(key) and not _number(opt[key],.1 if key=="peak_voltage" else 1.,240. if key=="peak_voltage" else 10000.):return _fail("Circuit "+key+" is outside the stated numeric range.")
	var mode: String=opt.get("mode","ac")
	var title: String=str(opt.get("label","Alternating current" if mode=="ac" else "Direct current"))
	if not _short(title,44):return _fail("Use a short circuit label.")
	var period: float=float(opt.get("period",8.))
	# These are unitless reference amplitudes only in qualitative mode.
	# Physical V/A labels are never attached to the normalized model.
	var peak: float=1. if qualitative else float(opt.peak_voltage)
	var resistance: float=1. if qualitative else float(opt.resistance)
	if opt.has("rms_current") and (not teach_rms or not _number(opt.rms_current,.01,100.) or (not qualitative and not is_equal_approx(float(opt.rms_current),peak/resistance/sqrt(2.)))):return _fail("RMS current must be stated for a sinusoidal RMS lesson and agree with any supplied circuit values.")
	var numeric_current: bool=not qualitative or opt.has("rms_current")
	var current_peak: float=float(opt.rms_current)*sqrt(2.) if qualitative and opt.has("rms_current") else peak/resistance
	var mode_name:=root+"_mode"
	var phase:=root+"_ac_phase";var voltage:=root+"_ac_v";var current:=root+"_ac_i"
	var definitions: Dictionary={}
	definitions[mode_name]={"expression":"1" if mode=="ac" else "0","meaning":"Display state: 0 direct, 1 alternating"}
	definitions[phase]={"expression":"fmod(maxf(0,t-"+str(at)+"),"+str(period)+")","unit":"s","meaning":"Illustrative cycle time"}
	var dc_level:=root+"_dc_level"
	if teach_rms:definitions[dc_level]={"expression":"1","unit":"relative"}
	definitions[voltage]={"expression":str(peak)+"*((1-"+mode_name+")"+("*"+dc_level if teach_rms else "")+"+"+mode_name+"*cos(tau*"+phase+"/"+str(period)+"))","unit":"relative" if qualitative else "V"}
	definitions[current]={"expression":voltage+"*"+str(current_peak/peak),"unit":"A" if numeric_current else "relative"}
	var circuit:=root+"_circuit";var plot_group:=root+"_waveform";var source:=root+"_source";var load:=root+"_load"
	var objects: Array=[label(root+"_title",root,title,42,43,32),group(circuit,root),group(plot_group,root)]
	objects[1].presentation_group=true
	objects.append({"id":source,"type":"component","symbol":"ac_source","parent":circuit,"x":98.,"y":178.,"width":122.,"height":64.,"rotation":90.,"pivot":[61.,32.],"color":GOLD,"font":MINIMUM_LABEL_FONT,"stroke":4.,"layer":8,"bindings":{"polarity":voltage+"/"+str(peak),"alpha":mode_name}})
	var dc_source: Dictionary=objects[-1].duplicate(true);dc_source.id=root+"_dc_source";dc_source.symbol="battery";dc_source.bindings={"polarity":"1","alpha":"1-"+mode_name};objects.append(dc_source)
	objects.append({"id":load,"type":"component","symbol":"resistor","parent":circuit,"x":300.,"y":178.,"width":122.,"height":64.,"rotation":90.,"pivot":[61.,32.],"color":INK,"stroke":4.,"layer":8,"alpha":0.})
	objects.append(rect(root+"_resistor_body",circuit,278,146,44,64,"ae9170",INK,8,12.))
	objects[-1].paint={"kind":"linear","color":"ead0b0","angle":0.}
	for j in 3:objects.append(rect(root+"_resistor_ring"+str(j),circuit,278,156.+float(j)*16.,44,6,"566879",MUTED,9,1.))
	objects.append(line(root+"_load_top",circuit,300,117,300,146,INK,4.,8))
	objects.append(line(root+"_load_bottom",circuit,300,210,300,239,INK,4.,8))
	var wires: Array=[]
	for j in 2:
		var id:=root+"_wire"+str(j);var terminal: String="terminal_a" if j==0 else "terminal_b";wires.append(id)
		objects.append({"id":id,"type":"path","parent":circuit,"connection":{"from":{"object":source,"socket":terminal},"to":{"object":load,"socket":terminal},"route":"straight"},"color":"9cbacb","stroke":5.,"layer":2})
	var flow_group:=root+"_flows";var ac_flow:=root+"_ac_flow";var dc_flow:=root+"_dc_flow"
	objects.append(group(flow_group,circuit));objects.append(group(ac_flow,flow_group));objects[-1].bindings={"alpha":mode_name}
	objects.append(group(dc_flow,flow_group));objects[-1].bindings={"alpha":"1-"+mode_name}
	var path:=root+"_loop";objects.append(route(path,ac_flow,[[98,117],[300,117],[300,239],[98,239]],"a6c9d800",1.,true))
	var dc_path:=root+"_dc_loop";objects.append(route(dc_path,dc_flow,[[98,117],[300,117],[300,239],[98,239]],"a6c9d800",1.,true))
	var flow:=root+"_electrons"
	var carriers:=particles(flow,ac_flow,path,10,-1./period,"electron",CYAN)
	carriers.motion="oscillate";carriers.amplitude=.04;carriers.start=at;carriers.radius=5.5
	objects.append(carriers)
	var dc_carriers:=particles(root+"_dc_electrons",dc_flow,dc_path,10,-1./period,"electron",CYAN);dc_carriers.start=at;dc_carriers.radius=5.5;objects.append(dc_carriers)

	objects.append(label(root+"_source_label",circuit,"AC source",45,307,25,GOLD));objects[-1].bindings={"alpha":mode_name}
	objects.append(label(root+"_dc_source_label",circuit,"DC source",45,307,25,GOLD));objects[-1].bindings={"alpha":"1-"+mode_name}
	objects.append(label(root+"_load_label",circuit,"Resistor",246,307,25,INK))
	objects.append(value(root+"_voltage",circuit,45,352,voltage,"rel. V" if qualitative else "V",27,GOLD));objects[-1].zero_tolerance=peak*1e-12
	objects.append(value(root+"_current",circuit,220,352,current,"A" if numeric_current else "rel. I",27,CYAN));objects[-1].zero_tolerance=current_peak*1e-12
	var arrow: Dictionary=line(root+"_direction",circuit,170,102,225,102,GOLD,3.,6);arrow.type="arrow";arrow.bindings={"width":"55*("+voltage+")/"+str(peak)}
	objects.append(arrow)
	objects.append(label(root+"_direction_label",circuit,"Conventional current",142,82,22,GOLD))
	objects.append({"id":root+"_graph","type":"graph","parent":plot_group,"x":390.,"y":50.,"width":430./1.5,"height":320./1.5,"scale":1.5,"model":{"quantity":current,"argument":phase,"auto_y":true},"x_min":0.,"x_max":period,"x_label":"Cycle (s)","y_label":"Current (A)" if numeric_current else "Relative current","color":CYAN,"stroke":4./1.5})
	var signed_views: Dictionary={}
	if not story_signs.is_empty():
		var base_graph: Dictionary=objects[-1]
		base_graph.model.erase("auto_y")
		base_graph.y_min=-current_peak*1.15;base_graph.y_max=current_peak*1.15
		for sign_name in story_signs:
			if sign_name not in ["positive","negative","mean"] or signed_views.has(sign_name):continue
			var quantity:=root+"_i_"+str(sign_name)
			var expression: String=("maxf(" if sign_name=="positive" else "minf(")+current+",0.)"
			if sign_name=="mean":expression=str(current_peak)+"*(1-"+mode_name+")"+("*"+dc_level if teach_rms else "")
			definitions[quantity]={"expression":expression,"unit":"A" if numeric_current else "relative"}
			var trace: Dictionary=base_graph.duplicate(true)
			trace.id=root+"_sign_"+str(sign_name)
			trace.model.quantity=quantity
			trace.color=INK if sign_name=="mean" else (CYAN if sign_name=="positive" else GOLD)
			if sign_name!="mean":trace.shade={"between":"0","color":"59e3d050" if sign_name=="positive" else "ffd28550"}
			else:trace.stroke=3.4
			trace.marker={"color":"00000000","guide":false}
			trace.alpha=0.;trace.layer=2 if sign_name=="mean" else 1
			objects.append(trace);signed_views[sign_name]=trace.id
	var heat:=root+"_heat";objects.append(group(heat,circuit));objects[-1].alpha=0.
	var power:=root+"_power"
	definitions[power]={"expression":current+"*"+current+"*"+str(1./(current_peak*current_peak) if qualitative else resistance),"unit":"relative" if qualitative else "W","meaning":"Instantaneous resistive power, I squared times R"}
	var detail_views: Dictionary={}
	if "coupled" in story_details:
		var detail:=root+"_coupled_view"
		objects.append(group(detail,root));objects[-1].alpha=0.
		objects.append(label(root+"_coupled_title",detail,"Fraction of peak",402,90,30,INK))
		for j in 2:
			var y:=172.+float(j)*128.
			var prefix: String=root+("_v_level" if j==0 else "_i_level")
			var color: String=GOLD if j==0 else CYAN
			var quantity: String=voltage if j==0 else current
			var maximum: float=peak if j==0 else current_peak
			objects.append(label(prefix+"_name",detail,"Voltage" if j==0 else "Current",407,y-38.,28,color))
			objects.append(line(prefix+"_axis",detail,420.,y,780.,y,MUTED,2.,2))
			objects.append(line(prefix+"_zero",detail,600.,y-12.,600.,y+12.,INK,2.,3))
			var meter:=line(prefix+"_arrow",detail,600.,y,760.,y,color,9.,6)
			meter.type="arrow";meter.bindings={"width":"160*("+quantity+")/"+str(maximum)}
			objects.append(meter)
		detail_views.coupled=detail
	if "power" in story_details:
		var detail:=root+"_power_view"
		objects.append(group(detail,root));objects[-1].alpha=0.
		objects.append({"id":root+"_power_graph","type":"graph","parent":detail,"x":390.,"y":50.,"width":430./1.5,"height":320./1.5,"scale":1.5,"model":{"quantity":power,"argument":phase,"auto_y":false},"x_min":0.,"x_max":period,"y_min":0.,"y_max":1.15*(1. if qualitative else current_peak*current_peak*resistance),"x_label":"Cycle (s)","y_label":"Relative power" if qualitative else "Power (W)","color":GOLD,"stroke":4./1.5,"shade":{"between":"0","color":"ffd28550"}})
		detail_views.power=detail
	for j in 3:
		var hx:=286.+float(j)*15.
		var ray:=route(root+"_heat_ray"+str(j),heat,[[hx,143.],[hx-5.,133.],[hx+5.,123.],[hx,113.]],GOLD,2.2)
		ray.layer=10
		ray.bindings={"alpha":"clampf("+power+"/"+str(peak*peak/resistance)+",0,1)","progress":"fmod(maxf(0,t*0.7+"+str(float(j)/3.)+"),1.0)"}
		objects.append(ray)
	objects.append(label(root+"_note",root,"Normalized signals • not measurements" if qualitative else "Illustrative cycle • resistive load",43,389,27,MUTED))
	var rms: Dictionary={}
	if teach_rms:rms=_rms_views(root,objects,definitions,phase,period,current_peak,1.,not numeric_current,visual_story)
	return {"ok":true,"objects":objects,"rms":rms,"signed_views":signed_views,"detail_views":detail_views,"dc_level_name":dc_level if teach_rms else "","main":source,"roles":{"waveform":plot_group,"circuit":circuit,"source":source,"dc_source":root+"_dc_source","ac_source":source,"dc_flow":dc_flow,"ac_flow":ac_flow,"load":root+"_resistor_body","flow":flow_group,"heat":heat},"features":["connected_ac_circuit" if mode=="ac" else "connected_dc_circuit","alternating_terminal_polarity" if mode=="ac" else "fixed_terminal_polarity","oscillating_electrons" if mode=="ac" else "directed_electrons","shared_voltage_current","synchronized_graph_cursor","staged_waveform","current_direction"],"operations":["show_waveform","demonstrate_flow","set_mode"],"mode_name":mode_name,"derived":definitions,"topology":{"closed":true,"components":[source,load],"connections":wires},"qualitative":qualitative,"cues":{"source":[source,root+"_dc_source",root+"_source_label",root+"_dc_source_label"],"polarity":[source,root+"_dc_source"],"voltage":[source,root+"_voltage"],"load":[root+"_resistor_body"],"resistor":[root+"_resistor_body"],"resistance":[root+"_resistor_body"],"electron":[flow,root+"_dc_electrons"],"flow":[flow,root+"_dc_electrons"],"direction":[root+"_direction",root+"_direction_label"],"conventional_current":[root+"_direction",root+"_direction_label"],"current":[root+"_direction",root+"_current"],"waveform":[root+"_graph"],"wave":[root+"_graph"],"graph":[root+"_graph"],"heat":[root+"_resistor_body",heat],"heating":[root+"_resistor_body",heat],"energy":[root+"_resistor_body",heat],"power":[root+"_resistor_body",heat]}}

## Actual sinusoidal RMS: retain signed current, square the same phase,
## calculate its mean over a full cycle and take the square root.
## All stage artwork is in the same plot slot; only one stage is visible.
static func _rms_views(root: String,objects: Array,definitions: Dictionary,phase: String,period: float,peak: float,resistance: float,qualitative: bool,visual_story: bool=false) -> Dictionary:
	var current_peak:=peak/resistance
	var reference:=root+"_rms_ref"
	var squared:=root+"_rms_sq"
	var mean:=root+"_rms_mean"
	var rms:=root+"_rms_val"
	definitions[reference]={"expression":str(current_peak)+"*cos(tau*"+phase+"/"+str(period)+")"}
	definitions[squared]={"expression":reference+"*"+reference}
	definitions[mean]={"expression":str(current_peak*current_peak)+"/2"}
	definitions[rms]={"expression":"sqrt("+mean+")"}
	var stages: Array=[]
	for stage in ["square","mean","root","equal"]:
		var id:=root+"_rms_"+str(stage)
		stages.append(id)
		objects.append(group(id,root));objects[-1].alpha=0.
	var square_group: String=stages[0]
	objects.append({"id":root+"_sq_plot","type":"graph","parent":square_group,"x":390.,"y":50.,"width":430./1.5,"height":320./1.5,"scale":1.5,"model":{"quantity":squared,"argument":phase,"auto_y":true},"x_min":0.,"x_max":period,"x_label":"Cycle (s)","y_label":"Relative i²" if qualitative else "i² (A²)","color":GOLD,"stroke":4./1.5})
	if visual_story:objects[-1].shade={"between":"0","color":"ffd28550"}
	var mean_group: String=stages[1]
	objects.append(label(root+"_m_title",mean_group,"Average over a full cycle",398,110,27,GOLD))
	objects.append(rect(root+"_m_bar",mean_group,406,151,365,24,"344e61",MUTED,3,6.))
	var bar:=rect(root+"_m_fill",mean_group,406,151,182.5,24,GOLD,GOLD,4,6.)
	bar.bindings={"width":"365*"+mean+"/"+str(current_peak*current_peak)}
	objects.append(bar)
	objects.append(label(root+"_m_eq",mean_group,"Mean i² = Iₚ² / 2",406,237,33,INK))
	var root_group: String=stages[2]
	objects.append(label(root+"_r_title",root_group,"Take the square root",406,76 if visual_story else 110,29,GOLD))
	# Area of the filled square is mean(i^2)/I_peak^2 = 1/2;
	# its side is I_RMS/I_peak = 1/sqrt(2). It is normalized geometry.
	var square_id: String=""
	var square_fill: String=""
	if visual_story:
		var side:=84./sqrt(2.)
		objects.append(rect(root+"_r_reference",root_group,554.,94.,84.,84.,"19374a",MUTED,2,2.))
		square_fill=root+"_r_area"
		objects.append(rect(square_fill,root_group,554.,178.-side,side,side,"337e80",CYAN,3,2.));objects[-1].alpha=0.
		square_id=root+"_r_side"
		objects.append(route(square_id,root_group,[[554.,178.],[554.+side,178.],[554.+side,178.-side],[554.,178.-side]],CYAN,3.,true))
	objects.append(label(root+"_r_eq",root_group,"I RMS = √(mean i²)",406,236 if visual_story else 185,29 if visual_story else 32,INK))
	objects.append(label(root+"_r_answer",root_group,"I RMS = Iₚ / √2",406,298 if visual_story else 247,29 if visual_story else 33,CYAN))
	if not qualitative:objects.append(value(root+"_r_value",root_group,406,360 if visual_story else 309,rms,"A",30 if visual_story else 32,CYAN))
	var equal_group: String=stages[3]
	objects.append(label(root+"_e_title",equal_group,"Equal average heating",406,105,28,GOLD))
	for j in 2:
		var y:=144.+float(j)*89.
		objects.append(label(root+"_e_label"+str(j),equal_group,"AC (RMS)" if j==0 else "Equivalent DC",406,y,27,CYAN if j==0 else GOLD))
		if not qualitative:objects.append(value(root+"_e_value"+str(j),equal_group,690,y,rms,"A",27,CYAN if j==0 else GOLD))
		var track:=rect(root+"_e_bar"+str(j),equal_group,406,y+12.,365,18,"344e61",MUTED,3,5.)
		objects.append(track)
		var fill:=rect(root+"_e_fill"+str(j),equal_group,406,y+12.,182.5,18,CYAN if j==0 else GOLD,CYAN if j==0 else GOLD,4,5.)
		fill.bindings={"width":"365*"+mean+"/"+str(current_peak*current_peak) if j==0 else "365*"+rms+"*"+rms+"/"+str(current_peak*current_peak)}
		objects.append(fill)
	return {"groups":stages,"square_graph":root+"_sq_plot","mean":mean,"rms":rms,"reference":reference,"root_outline":square_id,"root_fill":square_fill}
