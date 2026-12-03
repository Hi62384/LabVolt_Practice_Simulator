extends RefCounted
## Source-matched circuit models for switching and mathematical deactivation.
## Coordinates and motion use the existing bounded declarative renderer.

static func _line(id: String,x: float,y: float,w: float,h: float=0.,color: String="82c8dc",arrow: bool=false) -> Dictionary:
	return {"id":id,"type":"arrow" if arrow else "line","x":x,"y":y,"width":w,"height":h,"stroke":4.,"color":color}

static func _label(id: String,text: String,x: float,y: float,size: int=32) -> Dictionary:
	return {"id":id,"type":"text","text":text,"x":x,"y":y,"font":size,"width":850.,"color":"e2edf4"}

static func _circle(id: String,x: float,y: float,radius: float) -> Dictionary:
	return {"id":id,"type":"circle","x":x,"y":y,"radius":radius,"stroke":4.,"color":"82c8dc"}

static func deactivation() -> Dictionary:
	var objects: Array=[
		_label("voltage_label","Ideal independent V = 0",95,115),
		_line("voltage_left",95,180,110),_circle("voltage_source",250,180,45),
		_line("voltage_right",295,180,65),_label("voltage_signs","+    −",211,192,30),
		_line("voltage_replace",410,180,110,0.,"ffc671",true),
		_line("short",605,180,250,0.,"46dfc1"),
		_label("short_label","Short: same potential",575,245,30),
		_label("current_label","Ideal independent I = 0",95,320),
		_line("current_left",95,380,110),_circle("current_source",250,380,45),
		_line("current_right",295,380,65),_line("source_arrow",225,380,50,0.,"82c8dc",true),
		_line("current_replace",410,380,110,0.,"ffc671",true),
		_line("open_left",605,380,90,0.,"46dfc1"),_circle("open_a",695,380,5),
		_line("open_right",755,380,100,0.,"46dfc1"),_circle("open_b",755,380,5),
		_label("open_label","Open: no current",595,440,30),
		_label("retained","Keep resistances and dependent sources",125,488,30)]
	return {"version":1,"title":"Zero sources have different circuit replacements","duration":8.,"loop":false,"objects":objects}

static func bridge() -> Dictionary:
	var objects: Array=[
		_line("rail_plus",140,110,600),_line("rail_minus",140,410,600),
		_line("source_top",140,110,0,108),_circle("source",140,260,42),
		_line("source_bottom",140,302,0,108),_label("source_plus","+",125,248,30),
		_label("source_minus","−",125,285,30),_label("source_name","Vdc",25,270,30),
		_line("left_top",310,110,0,60),_line("left_mid",310,230,0,60),
		_line("left_bottom",310,350,0,60),_line("right_top",650,110,0,60),
		_line("right_mid",650,230,0,60),_line("right_bottom",650,350,0,60),
		_line("load_left",310,260,80),_line("load_right",570,260,80),
		{"id":"load","type":"path","points":[[390,260],[415,242],[445,278],[475,242],[505,278],[535,242],[570,260]],"color":"e2edf4","stroke":4.},
		_label("node_a","A",335,240,30),_label("node_b","B",610,240,30),
		_label("load_label","Resistive load",375,210,30),
		_label("s1_label","S1",240,200,28),_label("s2_label","S2",690,200,28),
		_label("s3_label","S3",240,330,28),_label("s4_label","S4",690,330,28),
		_label("model","Ideal example: diagonal pairs reverse polarity",90,490,30)]
	for choice in [["s1",310.,170.,true],["s2",650.,170.,false],["s3",310.,290.,false],["s4",650.,290.,true]]:
		var positive: bool=choice[3]
		# Renderer rotations are degrees; a real gap must remain plainly visible.
		var closed:=0. if positive else -30.
		var open:=-30. if positive else 0.
		var item:=_line(choice[0],choice[1],choice[2],0.,60.,"46dfc1" if positive else "ffc671")
		item.tracks={"rotation":[[0.,closed],[2.9,closed],[3.,open],[5.9,open],[6.,closed]]}
		item.easing="linear"
		objects.append(item)
	var forward:=_line("current_forward",410,325,125,0.,"46dfc1",true)
	forward.end=2.9;objects.append(forward)
	var reverse:=_line("current_reverse",535,325,-125,0.,"ffc671",true)
	reverse.start=3.;reverse.end=5.9;objects.append(reverse)
	var positive_label:=_label("positive_voltage","S1 + S4: VAB = +Vdc",305,455,30)
	positive_label.end=2.9;objects.append(positive_label)
	var negative_label:=_label("negative_voltage","S2 + S3: VAB = −Vdc",305,455,30)
	negative_label.start=3.;negative_label.end=5.9;objects.append(negative_label)
	return {"version":1,"title":"Opposite bridge diagonals reverse load polarity","duration":6.,"loop":true,"objects":objects}

static func build(fact: Dictionary) -> Dictionary:
	var title:=str(fact.get("title","")).to_lower()
	var text:=(title+" "+str(fact.get("text",""))).to_lower()
	if "source deactivation" in text or "sources deactivated" in text or "ideal independent" in text and ("to zero" in text or "zero makes" in text) or title in ["zero voltage source","zero current source"]:
		return deactivation()
	if "opposite diagonal" in text or "diagonal conducting path" in text or "inverter reverses" in text or title in ["bridge states","dc link and polarity","bipolar square wave"]:
		return bridge()
	return {}
