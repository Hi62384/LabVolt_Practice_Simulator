extends RefCounted
## Authored verification examples, never a fallback asset/lesson library.
## Hypothetical mechanisms are labeled; mathematical/electrical laws are
## explicit and independently checked by the native verification script.

static func instrument() -> Dictionary:
	return {
		"version":2,"title":"A hypothetical plucked-tine instrument","subtitle":"An original assembly; motion exaggerated to show the fixed pivots","duration":8.,
		"derived":{"swing":{"expression":"7*exp(-0.18*clampf(sim_t-1,0,7))*sin(tau*clampf(sim_t-1,0,7)/1.4)","unit":"deg"}},
		"construction":{
			"recipes":{"instrument":{"parameters":{"count":9,"span":220.},"parts":[
				{"id":"case","type":"round_rect","x":-150.,"y":-94.,"width":300.,"height":232.,"radius":30.,"fill":"244454","color":"82c8dc","stroke":4.},
				{"id":"inset","type":"round_rect","x":-137.,"y":-81.,"width":274.,"height":206.,"radius":22.,"fill":"183443","color":"55798b","stroke":2.},
				{"id":"hole","type":"circle","x":0.,"y":49.,"radius":55.,"fill":"071a28","color":"9b7951","stroke":8.},
				{"id":"inner","type":"circle","x":0.,"y":49.,"radius":48.,"color":"456273","stroke":2.},
				{"id":"bridge","type":"round_rect","x":-126.,"y":-66.,"width":252.,"height":24.,"radius":6.,"fill":"8c6942","color":"d3ac70","stroke":2.},
				{"id":"reeds","x":-110.,"y":-48.,"repeat":{"kind":"line","count":"$count","step":["=span/(count-1)",0.]},"parts":[
					{"id":"tine","type":"line","width":0.,"height":"=142-8*absf(i-4)","stroke":6.,"color":"ffc671","bindings":{"rotation":"swing*(1-0.05*absf(${i}-4))"}}
				]},
				{"id":"pins","x":-110.,"y":-48.,"repeat":{"kind":"line","count":"$count","step":["=span/(count-1)",0.]},"parts":[
					{"id":"head","type":"circle","radius":5.5,"fill":"d5ecf5","color":"6b8b9a","stroke":2.}
				]},
				{"id":"screws","x":-123.,"y":-76.,"repeat":{"kind":"grid","count":4,"columns":2,"step":[246.,187.]},"parts":[
					{"id":"head","type":"circle","radius":4.,"fill":"698998","color":"a5beca","stroke":1.},
					{"id":"slot","type":"line","x":-2.,"width":4.,"height":0.,"stroke":1.,"color":"132d3a"}
				]},
				{"id":"pick","type":"group","x":-16.,"y":132.,"children":[
					{"id":"handle","type":"round_rect","x":-12.,"y":0.,"width":24.,"height":62.,"radius":10.,"fill":"357d74","color":"46dfc1","stroke":3.},
					{"id":"tip","type":"polygon","points":[[-9.,2.],[9.,2.],[0.,-22.]],"fill":"9befe1","color":"46dfc1"}
				]}
			],"actions":[
				{"op":"move","target":"pick","at":0.1,"duration":0.9,"to":[0.,114.]},
				{"op":"move","target":"pick","at":1.,"duration":0.35,"to":[45.,143.]}
			]}},
			"parts":[{"id":"inst","use":"instrument"},{"id":"plot","type":"graph","width":430.,"height":365.,"x_min":0.,"x_max":8.,"y_min":-8.,"y_max":8.,"model":{"quantity":"swing","argument":"sim_t"},"x_label":"Time (s)","y_label":"Tine angle (deg)","color":"ffc671","marker":{"color":"ff8184","radius":6.,"guide":true}},
				{"id":"fixed","type":"text","text":"Fixed bridge","font":25.,"color":"e2edf4","label_background":"0b2030","label_padding":4.,"anchor":{"to":"inst_bridge","side":"top","offset":[-68.,-20.]}},
				{"id":"moving","type":"text","text":"Free tip","font":25.,"color":"ffc671","anchor":{"to":"inst_reeds_4_tine","side":"bottom","offset":[21.,20.]}}
			]
		},
		"composition":{"layout":"diagram_graph","ratio":0.48,"subjects":["inst","plot"],"annotations":["fixed","moving"],"stages":[
			{"at":0.,"focus":["inst_bridge"],"show":["inst"],"retire":["plot"]},
			{"at":1.5,"focus":["inst","plot"],"show":["plot"]},
			{"at":4.,"focus":["inst_reeds_4_tine"],"retire":["plot"],"view":"closeup"},
			{"at":6.,"focus":["inst","plot"],"show":["plot"],"view":"overview"}
		]}
	}

static func mathematics() -> Dictionary:
	return {
		"version":2,"title":"A linear transformation changes vectors and area","subtitle":"One shared matrix drives the grid, basis vectors and determinant","duration":8.,
		"derived":{
			"amount":{"expression":"0.5-0.5*cos(pi*clampf(sim_t,0,6)/6)"},
			"sx":{"expression":"1+0.6*amount"},"sy":{"expression":"1-0.6*amount"},"shear":{"expression":"0.55*amount"},
			"area":{"expression":"sx*sy","unit":"unit²"}
		},
		"construction":{
			"recipes":{"plane":{"parameters":{"spacing":40.},"parts":[
				{"id":"ghost","type":"grid","x":-120.,"y":-120.,"width":240.,"height":240.,"rows":6.,"columns":6.,"color":"365366","stroke":1.},
				{"id":"vertical","repeat":{"kind":"line","count":7,"step":[0.,0.]},"parts":[
					{"id":"line","type":"line","color":"82c8dc","stroke":2.,"bindings":{"x":"${spacing}*(sx*(${i}-3)-3*shear)","y":"${spacing}*3*sy","width":"${spacing}*6*shear","height":"-${spacing}*6*sy"}}
				]},
				{"id":"horizontal","repeat":{"kind":"line","count":7,"step":[0.,0.]},"parts":[
					{"id":"line","type":"line","color":"82c8dc","stroke":2.,"bindings":{"x":"${spacing}*(-3*sx+shear*(${i}-3))","y":"-${spacing}*sy*(${i}-3)","width":"${spacing}*6*sx"},"height":0.}
				]},
				{"id":"e1","type":"arrow","height":0.,"color":"ffc671","stroke":6.,"bindings":{"width":"${spacing}*sx"},"quantity":{"name":"sx","channel":"vector_x","scale":"$spacing"}},
				{"id":"e2","type":"arrow","color":"46dfc1","stroke":6.,"bindings":{"width":"${spacing}*shear","height":"-${spacing}*sy"},"quantity":{"name":"sy","channel":"vector_y","scale":"=-spacing"}},
				{"id":"edge1","type":"line","height":0.,"color":"ffc671","stroke":4.,"bindings":{"x":"${spacing}*shear","y":"-${spacing}*sy","width":"${spacing}*sx"}},
				{"id":"edge2","type":"line","color":"46dfc1","stroke":4.,"bindings":{"x":"${spacing}*sx","width":"${spacing}*shear","height":"-${spacing}*sy"}},
				{"id":"origin","type":"circle","radius":4.5,"fill":"e2edf4","color":"e2edf4"}
			]}},
			"parts":[{"id":"plane","use":"plane"},{"id":"plot","type":"graph","width":400.,"height":365.,"x_min":0.,"x_max":6.,"y_min":0.,"y_max":1.2,"model":{"quantity":"area","argument":"sim_t"},"x_label":"Time (s)","y_label":"Unit-cell area","color":"46dfc1","marker":{"color":"ff8184","radius":6.,"guide":true}},
				{"id":"reading","type":"value","x":125.,"y":459.,"font":28.,"unit":"unit²","precision":2,"bindings":{"value":"area"},"quantity":{"name":"area","channel":"value","unit":"unit²"},"color":"46dfc1"},
				{"id":"basis1","type":"text","text":"e₁","font":28.,"color":"ffc671","label_background":"0b2030","anchor":{"to":"plane_e1","side":"right","offset":[9.,24.]}},
				{"id":"basis2","type":"text","text":"e₂","font":28.,"color":"46dfc1","label_background":"0b2030","anchor":{"to":"plane_e2","side":"top","offset":[-8.,-12.]}}
			]
		},
		"composition":{"layout":"diagram_graph","ratio":0.49,"subjects":["plane","plot"],"annotations":["basis1","basis2"],"essential_labels":["reading"],"stages":[{"at":0.,"focus":["plane","plot"],"show":["plane","plot"]}]}
	}

static func circuit() -> Dictionary:
	return {
		"version":2,"title":"Series RLC: the whole circuit shares one current","subtitle":"40 Ω · 0.12 H · 50 µF · 50 Hz — display slowed 200×","duration":8.,
		"simulation":{"clock":"scene","rate":0.005,"unit":"s","label":"Physical 50 Hz shown at 200× slow motion"},
		"derived":{
			"omega":{"expression":"tau*50","unit":"rad/s"},"reactance":{"expression":"omega*0.12-1/(omega*0.00005)","unit":"ohm"},
			"impedance":{"expression":"sqrt(40*40+reactance*reactance)","unit":"ohm"},"phase":{"expression":"atan2(reactance,40)","unit":"rad"},
			"peak":{"expression":"120/impedance","unit":"A"},"current":{"expression":"peak*sin(omega*sim_t-phase)","unit":"A"},
			"supply":{"expression":"120*sin(omega*sim_t)","unit":"V"},"source_polarity":{"expression":"signf(supply)"},
			"vr":{"expression":"40*current","unit":"V"},"vl":{"expression":"omega*0.12*peak*cos(omega*sim_t-phase)","unit":"V"},
			"vc":{"expression":"-peak/(omega*0.00005)*cos(omega*sim_t-phase)","unit":"V"},"total":{"expression":"vr+vl+vc","unit":"V"}
		},
		"construction":{
			"recipes":{"rlc":{"parts":[
				{"id":"source","type":"component","symbol":"ac_source","x":-150.,"y":0.,"width":110.,"height":75.,"origin":"center","rotation":90.,"color":"e2edf4","stroke":3.,"bindings":{"polarity":"source_polarity"}},
				{"id":"r","type":"component","symbol":"resistor","x":-50.,"y":-110.,"width":100.,"height":44.,"origin":"center","color":"ffc671","stroke":3.},
				{"id":"l","type":"component","symbol":"inductor","x":90.,"y":-110.,"width":100.,"height":44.,"origin":"center","color":"b4adff","stroke":3.},
				{"id":"c","type":"component","symbol":"capacitor","x":180.,"y":0.,"width":110.,"height":55.,"origin":"center","rotation":90.,"color":"46dfc1","stroke":3.},
				{"id":"left","type":"path","color":"a0bbc9","stroke":3.,"connection":{"from":{"object":"source","socket":"terminal_a"},"to":{"object":"r","socket":"terminal_a"},"route":"horizontal_first"}},
				{"id":"top","type":"path","color":"a0bbc9","stroke":3.,"connection":{"from":{"object":"r","socket":"terminal_b"},"to":{"object":"l","socket":"terminal_a"}}},
				{"id":"right","type":"path","color":"a0bbc9","stroke":3.,"connection":{"from":{"object":"l","socket":"terminal_b"},"to":{"object":"c","socket":"terminal_a"},"route":"horizontal_first"}},
				{"id":"return","type":"path","color":"a0bbc9","stroke":4.,"connection":{"from":{"object":"c","socket":"terminal_b"},"to":{"object":"source","socket":"terminal_b"}}},
				{"id":"packets","repeat":{"kind":"line","count":8,"step":[0.,0.]},"parts":[
					{"id":"dot","type":"circle","radius":4.5,"fill":"46dfc1","color":"46dfc1","follow":{"path":"return","progress":"0.1+0.1*${i}-0.04*cos(omega*sim_t-phase)","mode":"distance"}}
				]},
				{"id":"arrow","type":"arrow","x":25.,"y":-163.,"height":0.,"stroke":5.,"color":"46dfc1","bindings":{"width":"34*current"},"quantity":{"name":"current","channel":"vector_x","scale":34.,"unit":"A"}}
			]}},
			"parts":[{"id":"loop","use":"rlc"},{"id":"plot","type":"graph","width":420.,"height":370.,"x_min":0.,"x_max":0.04,"y_min":-3.,"y_max":3.,"model":{"quantity":"current","argument":"sim_t"},"x_label":"Physical time (s)","y_label":"Current (A)","color":"46dfc1","marker":{"color":"ff8184","radius":6.,"guide":true}},
				{"id":"rlabel","type":"text","text":"R","font":26.,"color":"ffc671","anchor":{"to":"loop_r","side":"bottom","offset":[-8.,30.]}},
				{"id":"llabel","type":"text","text":"L","font":26.,"color":"b4adff","anchor":{"to":"loop_l","side":"bottom","offset":[-8.,30.]}},
				{"id":"clabel","type":"text","text":"C","font":26.,"color":"46dfc1","anchor":{"to":"loop_c","side":"right","offset":[15.,4.]}},
				{"id":"sum","type":"value","x":164.,"y":470.,"font":30.,"unit":"V","precision":1,"text":"VR + VL + VC","color":"e2edf4","bindings":{"value":"total"},"quantity":{"name":"total","channel":"value","unit":"V"}}
			]
		},
		"topology":{"closed":true,"components":["loop_source","loop_r","loop_l","loop_c"],"connections":["loop_left","loop_top","loop_right","loop_return"]},
		"relations":[{"id":"kvl","target":{"object":"sum","channel":"value"},"expected":"supply","tolerance":0.0001,"meaning":"The displayed sum of component voltages equals the source voltage."}],
		"composition":{"layout":"diagram_graph","ratio":0.48,"subjects":["loop","plot"],"annotations":["rlabel","llabel","clabel"],"essential_labels":["sum"],"stages":[{"at":0.,"focus":["loop","plot"],"show":["loop","plot"]}]}
	}

static func cases() -> Array:
	# Round-trip real JSON so provider-style floating numbers use the same path.
	var result: Array=[]
	for entry in [{"name":"instrument","scene":instrument(),"times":[0.,2.25,4.5,6.5]},{"name":"mathematics","scene":mathematics(),"times":[0.,2.,4.,6.]},{"name":"circuit","scene":circuit(),"times":[0.5,1.5,2.5,3.5]}]:
		var encoded: String=JSON.stringify(entry.scene)
		entry.scene=JSON.parse_string(encoded)
		result.append(entry)
	return result
