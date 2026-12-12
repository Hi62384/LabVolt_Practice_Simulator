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

static func rect(id: String,parent: String,x: float,y: float,w: float,h: float,fill: String,color: String=INK,layer: int=2,radius: float=9.) -> Dictionary:
	return {"id":id,"type":"round_rect","parent":parent,"x":x,"y":y,"width":w,"height":h,"radius":radius,"fill":fill,"color":color,"stroke":1.8,"layer":layer}
static func disc(id: String,parent: String,x: float,y: float,r: float,fill: String,color: String=INK,layer: int=4) -> Dictionary:
	return {"id":id,"type":"circle","parent":parent,"x":x,"y":y,"radius":r,"fill":fill,"color":color,"stroke":1.8,"layer":layer}
static func line(id: String,parent: String,x1: float,y1: float,x2: float,y2: float,color: String=INK,stroke: float=3.,layer: int=4) -> Dictionary:
	return {"id":id,"type":"line","parent":parent,"x":x1,"y":y1,"width":x2-x1,"height":y2-y1,"color":color,"stroke":stroke,"layer":layer}
static func label(id: String,parent: String,text: String,x: float,y: float,size: int=28,color: String=INK) -> Dictionary:
	return {"id":id,"type":"text","parent":parent,"text":text,"x":x,"y":y,"font":size,"width":780.,"color":color,"layer":24,"label_orientation":"screen"}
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
	var objects: Array=[rect(root+"_base",root,48,89,744,194,"294858",INK,1,30.),rect(root+"_inside",root,66,107,708,158,"123346","96bccc",2,18.)]
	var internal:=root+"_interior";objects.append(group(internal,root))
	if opt.get("lattice",true):
		for row in 2:
			for column in 5:
				var x:=132.+float(column)*144.;var y:=143.+float(row)*84.
				var id:=root+"_ion"+str(row*5+column)
				objects.append(disc(id,internal,x,y,21.,COLORS[material],GOLD,4))
				objects.append(line(id+"_h",internal,x-6.,y,x+6.,y,GOLD,2.4,5))
				objects.append(line(id+"_v",internal,x,y-6.,x,y+6.,GOLD,2.4,5))
	var path:=root+"_route"
	objects.append(route(path,internal,[[78,185],[762,185]],"48778a",2.))
	var flow:=root+"_flow"
	objects.append(particles(flow,internal,path,7,.22,str(opt.get("carrier","electron")),CYAN))
	var cover:=root+"_cover"
	objects.append(rect(cover,root,48,89,744,194,COLORS[material],GOLD,15,30.))
	objects[-1].paint={"kind":"linear","color":"f1be92" if material=="copper" else "b8d0dc","angle":90.}
	objects.append(label(root+"_title",root,label_text,55,53,33))
	objects.append(label(root+"_key",internal,"Illustrative structure • not to scale",55,326,26,MUTED))
	return {"ok":true,"objects":objects,"roles":{"interior":internal,"cover":cover,"flow":flow},"main":root+"_base","features":["material_shell","cross_section","repeated_lattice","mobile_carriers"],"operations":["reveal_interior","demonstrate_flow"]}

## A genuinely structured microscopic illustration. Shells, nucleus and
## charges have different geometry and palette, not floating callout arrows.
static func particle_structure(root: String,opt: Dictionary) -> Dictionary:
	if not _known(opt,["positive","negative","label"]) or not _number(opt.get("positive",3),1.,6.) or not _number(opt.get("negative",3),1.,8.):return _fail("Particle structure requires bounded illustrative charge counts.")
	if int(opt.get("positive",3))!=float(opt.get("positive",3)) or int(opt.get("negative",3))!=float(opt.get("negative",3)):return _fail("Charge counts are integers.")
	var title: String=str(opt.get("label","Simplified atomic structure"))
	if not _short(title,44):return _fail("Use a short structure label.")
	var center:=Vector2(300,180)
	var objects: Array=[label(root+"_title",root,title,45,45,32),disc(root+"_shell1",root,center.x,center.y,129.,"19374a55","547e99",1),disc(root+"_shell2",root,center.x,center.y,95.,"19374a00","6b9db6",2),disc(root+"_nucleus",root,center.x,center.y,55.,"a7735766",GOLD,3)]
	for i in int(opt.get("positive",3)):
		var v:=center+Vector2.from_angle(TAU*float(i)/float(opt.get("positive",3)))*26.
		var id:=root+"_p"+str(i)
		objects.append(disc(id,root,v.x,v.y,14.,"bf7958",GOLD,5))
		objects.append(line(id+"_h",root,v.x-5.,v.y,v.x+5.,v.y,INK,2.3,6))
		objects.append(line(id+"_v",root,v.x,v.y-5.,v.x,v.y+5.,INK,2.3,6))
	for i in int(opt.get("negative",3)):
		var v:=center+Vector2.from_angle(TAU*float(i)/float(opt.get("negative",3))-.7)*111.
		var id:=root+"_e"+str(i)
		objects.append(disc(id,root,v.x,v.y,15.,"217987",CYAN,5))
		objects.append(line(id+"_h",root,v.x-6.,v.y,v.x+6.,v.y,INK,2.3,6))
	objects.append(disc(root+"_poskey",root,530,125,15.,"bf7958",GOLD,5))
	objects.append(line(root+"_plus_h",root,525,125,535,125,INK,2.4))
	objects.append(line(root+"_plus_v",root,530,120,530,130,INK,2.4))
	objects.append(label(root+"_positive",root,"Positive charge",558,135,28,GOLD))
	objects.append(disc(root+"_negkey",root,530,205,15.,"217987",CYAN,5))
	objects.append(line(root+"_minus_h",root,525,205,535,205,INK,2.4))
	objects.append(label(root+"_negative",root,"Negative charge",558,215,28,CYAN))
	objects.append(label(root+"_note",root,"Schematic • not a scale model",45,338,25,MUTED))
	return {"ok":true,"objects":objects,"main":root+"_nucleus","roles":{},"features":["nucleus","shells","signed_carriers","visual_key"],"operations":[]}

## Closed series circuit with exact named endpoint topology. The rendered
## carrier route passes through both device terminals; probes switch polarity
## without rotating the instrument. Quantities are supplied by the author.
static func series_circuit(root: String,opt: Dictionary) -> Dictionary:
	if not _known(opt,["voltage","energy","charge","label","flow_rate","load"]) or opt.get("load","resistor") not in ["resistor","led","motor"] or not _quantity(opt.get("voltage")) or not _number(opt.get("flow_rate",.22),.03,2.):return _fail("Circuit needs a voltage quantity or stated value, a bounded flow rate and supported load.")
	if opt.has("energy")!=opt.has("charge") or (opt.has("energy") and (not _quantity(opt.energy) or not _quantity(opt.charge))):return _fail("Energy and charge readouts must be declared together.")
	var voltage:=str(opt.voltage)
	var title: String=str(opt.get("label","Series circuit"))
	if not _short(title,42):return _fail("Use a short circuit label.")
	var battery:=root+"_battery";var load:=root+"_load"
	var objects: Array=[label(root+"_title",root,title,42,43,32),{"id":battery,"type":"component","symbol":"battery","parent":root,"x":135.,"y":160.,"width":140.,"height":72.,"rotation":90.,"pivot":[70.,36.],"color":GOLD,"stroke":4.,"layer":8,"polarity":1.,"alpha":0.},{"id":load,"type":"component","symbol":opt.get("load","resistor"),"parent":root,"x":455.,"y":160.,"width":140.,"height":72.,"rotation":90.,"pivot":[70.,36.],"color":INK,"stroke":4.,"layer":8}]
	# Pivot means the actual terminals are center ±70 along the rotated axis.
	# Wires connect by sockets rather than relying on illustrative coordinates.
	# The validated terminal-bearing symbol remains the electrical endpoint.
	# Its visual housing uses the same center and terminal coordinates.
	objects.append(rect(root+"_battery_case",root,101,108,68,104,"36576c",GOLD,8,8.))
	objects[-1].paint={"kind":"linear","color":"608ca4","angle":0.}
	objects.append(rect(root+"_battery_cap",root,101,108,68,26,"b87343",GOLD,9,5.))
	objects.append(rect(root+"_battery_tip",root,123,95,24,14,"b87343",GOLD,9,3.))
	objects.append(line(root+"_battery_top",root,135,90,135,95,GOLD,5.,8))
	objects.append(line(root+"_battery_bottom",root,135,212,135,230,INK,5.,8))
	objects.append(label(root+"_battery_plus",root,"+",181,140,24,GOLD))
	objects.append(label(root+"_battery_minus",root,"−",181,204,24,BLUE))
	if opt.get("load","resistor")=="resistor":
		objects[2].alpha=0.
		objects.append(rect(root+"_resistor_body",root,427,119,56,82,"ae9170",INK,8,15.))
		objects[-1].paint={"kind":"linear","color":"e2c9aa","angle":0.}
		for j in 3:objects.append(rect(root+"_resistor_ring"+str(j),root,427,130.+float(j)*22.,56,8,"566879",MUTED,9,2.))
		objects.append(line(root+"_resistor_top",root,455,90,455,119,INK,5.,8))
		objects.append(line(root+"_resistor_bottom",root,455,201,455,230,INK,5.,8))
	var first:=root+"_w1";var second:=root+"_w2"
	for pair in [[first,"terminal_a"],[second,"terminal_b"]]:
		objects.append({"id":pair[0],"type":"path","parent":root,"connection":{"from":{"object":battery,"socket":pair[1]},"to":{"object":load,"socket":pair[1]},"route":"straight"},"color":"a6c9d8","stroke":6.,"layer":2})
	var path:=root+"_loop"
	objects.append(route(path,root,[[135,90],[455,90],[455,230],[135,230]],"a6c9d800",1.,true))
	# Use the actual terminal coordinates; the closed carrier track has the
	# same geometry as both wires and both schematic device lead axes.
	var flow:=root+"_flow"
	objects.append(particles(flow,root,path,8,float(opt.get("flow_rate",.22)),"packet",CYAN))
	objects.append(label(root+"_battery_label",root,"Source",88,269,27,GOLD))
	objects.append(label(root+"_load_label",root,"Load",415,269,27))
	var probe_group:=root+"_probes";objects.append(group(probe_group,root))
	# Each probe pair is independently colored and wired to the actual nodes.
	var forward:=root+"_forward";var reverse:=root+"_reverse"
	objects.append(group(forward,probe_group));objects.append(group(reverse,probe_group))
	for pair in [[forward,90.,230.],[reverse,230.,90.]]:
		var owner: String=pair[0]
		objects.append(route(owner+"_red",owner,[[135,pair[1]],[25,pair[1]],[25,285],[599,285],[599,240]],"ff967d",3.))
		objects.append(route(owner+"_blue",owner,[[135,pair[2]],[51,pair[2]],[51,305],[688,305],[688,240]],BLUE,3.))
		objects.append(disc(owner+"_a",owner,135,float(pair[1]),5.,"ff967d","ff967d",11))
		objects.append(disc(owner+"_b",owner,135,float(pair[2]),5.,BLUE,BLUE,11))
	objects.append(rect(root+"_meter",probe_group,550,95,248,145,"28485d",MUTED,10,16.))
	objects.append(rect(root+"_screen",probe_group,566,116,216,74,"122c3a",CYAN,11,6.))
	objects.append(label(root+"_meter_label",probe_group,"Voltmeter",573,87,25))
	var reading:=value(root+"_reading",probe_group,580,169,voltage,"V",42,CYAN)
	objects.append(reading)
	objects.append(label(root+"_note",root,"Illustrative charge packets",48,334,25,MUTED))
	var energy_group:=root+"_energy"
	if opt.has("energy"):
		objects.append(group(energy_group,root))
		objects.append(rect(root+"_card",energy_group,538,78,274,192,"29465b",MUTED,12,12.))
		objects.append(label(root+"_energy_lbl",energy_group,"Energy per charge",553,110,24,GOLD))
		objects.append(value(root+"_energy_v",energy_group,552,160,str(opt.energy),"J",29,GOLD))
		objects.append(label(root+"_divide",energy_group,"÷",662,158,27,INK))
		objects.append(value(root+"_charge_v",energy_group,699,160,str(opt.charge),"C",29,CYAN))
		objects.append(line(root+"_fraction_rule",energy_group,553,179,798,179,MUTED,1.5,13))
		objects.append(value(root+"_energy_result",energy_group,558,234,voltage,"V",40,CYAN))
	return {"ok":true,"objects":objects,"main":root+"_battery_case","roles":{"flow":flow,"probes":probe_group,"forward":forward,"reverse":reverse,"reading":reading.id,"energy":energy_group if opt.has("energy") else ""},"features":["physical_source_housing","connected_source","connected_load","closed_route","instrument","measurement_probes"],"operations":["demonstrate_flow","measure_between","reverse_probes","transfer_energy"],"topology":{"closed":true,"components":[battery,load],"connections":[first,second]},"voltage":voltage}

## A measurement section is driven by the actual particle crossing detector.
## Each explicit rate is one fixed experiment; changing experiment means
## showing a second independently measured panel, not silently resetting Q.
static func flux_meter(root: String,opt: Dictionary,at: float,duration: float) -> Dictionary:
	if not _known(opt,["packets_per_interval","packet_weight","interval","unit","label"]) or not _number(opt.get("packets_per_interval"),1.,12.) or not _number(opt.get("packet_weight"),.000001,100.) or not _number(opt.get("interval",1.),.25,4.) or opt.get("unit","C") not in ["C","L","g","items"]:return _fail("Flow measurement needs stated packet count, weight, interval and unit.")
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
	var objects: Array=[label(root+"_title",root,title,44,46,32),rect(root+"_tube",root,43,79,754,124,"416577","9bc8d8",1,25.),rect(root+"_inside",root,57,94,726,94,"133649","6b9aaf",2,18.),route(path,root,[[66,140],[774,140]],"5d889b",3.),particles(flow,root,path,count,rate,"packet" if unit=="C" else "particle",CYAN)]
	objects.append(rect(root+"_plane",root,410,66,20,150,"ffce7733",GOLD,13,5.))
	objects.append(label(root+"_plane_label",root,"Measurement plane",450,76,24,GOLD))
	for index in 3:objects.append(rect(root+"_card"+str(index),root,43.+float(index)*252.,232,237,94,"243e53","678b9d",2,10.))
	objects.append(label(root+"_q_label",root,"Passed amount",55,259,24))
	objects.append(label(root+"_t_label",root,"Elapsed time",308,259,24))
	objects.append(label(root+"_avg_label",root,"Average rate",560,259,24))
	objects.append(value(root+"_q_value",root,55,310,q,unit,38,CYAN))
	objects.append(value(root+"_t_value",root,308,310,elapsed,"s",38,INK))
	objects.append(value(root+"_avg_value",root,560,310,average,"A" if unit=="C" else unit+"/s",38,GOLD))
	var measures: Array=[{"id":q,"type":"crossings","source":flow,"at":.5,"start":at,"end":finish,"direction":"forward","weight":float(opt.packet_weight),"unit":unit},{"id":elapsed,"type":"elapsed","start":at,"end":finish,"unit":"s"},{"id":average,"type":"derived","expression":q+"/maxf("+elapsed+",0.000001)","unit":"A" if unit=="C" else unit+"/s"}]
	return {"ok":true,"objects":objects,"main":root+"_tube","roles":{"flow":flow},"features":["channel_cross_section","moving_packets","measurement_plane","elapsed_timer","measured_amount","derived_rate"],"operations":["demonstrate_flow"],"measurements":measures,"expected":{"at":finish,"amount":float(n)*float(opt.packet_weight)*(finish-at)/interval,"measurement":q,"elapsed":elapsed,"average":average}}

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
	return {"ok":true,"objects":objects,"main":root+"_card0","roles":{},"features":["shared_model_readouts","ratio_comparison"],"operations":[]}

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
	return {"ok":true,"objects":objects,"main":root+"_driver_rim","roles":{"driver":root+"_driver","driven":root+"_driven","marker":marker},"features":["two_rotating_wheels","tangent_belt","no_slip_ratio","belt_marker"],"operations":["operate"],"ratio":ra/rb,"radius":ra,"path_length":length}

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
	return {"ok":true,"objects":objects,"main":root+"_housing","roles":{"piston":piston_id,"fluid":fill},"features":["cutaway_housing","piston_seal","rigid_rod","variable_chamber"],"operations":["operate"],"fluid":str(opt.get("fluid","gas"))}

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
	return {"ok":true,"objects":objects,"main":root+"_track0","roles":{},"features":["shared_quantity_comparison","common_scale","bound_geometry","live_values"],"operations":[],"bounds":opt.values.map(func(q):return {"expression":str(q),"minimum":0.,"maximum":float(opt.maximum)})}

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
	return {"ok":true,"objects":objects,"main":root+"_beam","roles":{"beam":body.id,"load":tip.id},"features":["fixed_support","deforming_beam","coupled_tip_load","normalized_elastic_shape"],"operations":["operate"],"tip_deflection":580.*float(opt.deflection_fraction)}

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
	return {"ok":true,"objects":objects,"main":root+"_mass6","roles":{},"features":["fixed_equilibrium_positions","persistent_particle_identity","traveling_phase","transverse_motion" if transverse else "longitudinal_motion"],"operations":[]}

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
		return {"ok":true,"objects":objects,"main":root+"_bob","roles":{},"features":["fixed_pivot","rigid_length","harmonic_motion","coupled_bob"],"operations":[]}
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
	return {"ok":true,"objects":objects,"main":root+"_mass","roles":{},"features":["fixed_support","deforming_spring","coupled_mass","harmonic_motion"],"operations":[]}

## Reference-class AC lesson from compact parameters, not copied narration.
## The source terminal polarity, current graph and both readouts use a
## single phase/voltage/current model; electron displacement is its
## opposite-direction integral up to an illustrative display factor.
static func ac_circuit(root: String,opt: Dictionary,at: float) -> Dictionary:
	if not _known(opt,["peak_voltage","resistance","period","label"]) or not _number(opt.get("peak_voltage"),.1,240.) or not _number(opt.get("resistance"),1.,10000.) or not _number(opt.get("period",8.),2.,8.):return _fail("Resistive AC needs stated positive peak voltage and resistance, plus a 2–8 second display cycle.")
	var title: String=str(opt.get("label","Resistive AC circuit"))
	if not _short(title,44):return _fail("Use a short AC circuit label.")
	var period: float=float(opt.get("period",8.))
	var peak: float=float(opt.peak_voltage)
	var resistance: float=float(opt.resistance)
	var phase:=root+"_ac_phase"
	var voltage:=root+"_ac_v"
	var current:=root+"_ac_i"
	var definitions: Dictionary={}
	definitions[phase]={"expression":"fmod(maxf(0,t-"+str(at)+"),"+str(period)+")","unit":"s","meaning":"Illustrative cycle time"}
	definitions[voltage]={"expression":str(peak)+"*cos(tau*"+phase+"/"+str(period)+")","unit":"V"}
	definitions[current]={"expression":voltage+"/"+str(resistance),"unit":"A"}
	var circuit:=root+"_circuit"
	var plot_group:=root+"_waveform"
	var source:=root+"_source"
	var load:=root+"_load"
	var objects: Array=[label(root+"_title",root,title,42,43,32),group(circuit,root),group(plot_group,root)]
	objects[1].presentation_group=true
	objects.append({"id":source,"type":"component","symbol":"ac_source","parent":circuit,"x":98.,"y":178.,"width":122.,"height":64.,"rotation":90.,"pivot":[61.,32.],"color":GOLD,"stroke":4.,"layer":8,"bindings":{"polarity":voltage+"/"+str(peak)}})
	objects.append({"id":load,"type":"component","symbol":"resistor","parent":circuit,"x":300.,"y":178.,"width":122.,"height":64.,"rotation":90.,"pivot":[61.,32.],"color":INK,"stroke":4.,"layer":8})
	var wires: Array=[]
	for j in 2:
		var id:=root+"_wire"+str(j)
		var terminal: String="terminal_a" if j==0 else "terminal_b"
		wires.append(id)
		objects.append({"id":id,"type":"path","parent":circuit,"connection":{"from":{"object":source,"socket":terminal},"to":{"object":load,"socket":terminal},"route":"straight"},"color":"9cbacb","stroke":5.,"layer":2})
	var path:=root+"_loop"
	objects.append(route(path,circuit,[[98,117],[300,117],[300,239],[98,239]],"a6c9d800",1.,true))
	var flow:=root+"_electrons"
	var carriers:=particles(flow,circuit,path,10,-1./period,"electron",CYAN)
	carriers.motion="oscillate"
	carriers.amplitude=.04
	carriers.start=at
	objects.append(carriers)
	objects.append(label(root+"_source_label",circuit,"AC source",45,290,25,GOLD))
	objects.append(label(root+"_load_label",circuit,"Resistor",246,290,25,INK))
	objects.append(label(root+"_note",circuit,"Illustrative electron drift",45,316,22,MUTED))
	objects.append(value(root+"_voltage",circuit,45,352,voltage,"V",27,GOLD))
	objects.append(value(root+"_current",circuit,220,352,current,"A",27,CYAN))
	objects.append({"id":root+"_graph","type":"graph","parent":plot_group,"x":390.,"y":68.,"width":430.,"height":280.,"model":{"quantity":current,"argument":phase,"auto_y":true},"x_min":0.,"x_max":period,"x_label":"Cycle time (s)","y_label":"Current (A)","color":CYAN,"stroke":4.})
	return {"ok":true,"objects":objects,"main":source,"roles":{"waveform":plot_group,"circuit":circuit},"features":["connected_ac_circuit","alternating_terminal_polarity","oscillating_electrons","shared_voltage_current","synchronized_graph_cursor","staged_waveform"],"operations":["show_waveform"],"derived":definitions,"topology":{"closed":true,"components":[source,load],"connections":wires}}
