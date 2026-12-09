extends RefCounted
## Shared graph sampling. An axis may be a time clock, a parameter, or a
## derived independent quantity (frequency, angle, concentration, etc.).
## Overriding a derived axis skips only its own definition; every dependent
## quantity is recalculated in the same validated dependency order.
const Formula=preload("res://scripts/procedural_animation/formula.gd")

static func evaluate(program: Expression,inputs: Array,names: PackedStringArray,order: Array,programs: Dictionary,argument: String,axis_value: float) -> float:
	var index:=names.find(argument)
	if index<0:return NAN
	var sampled:=inputs.duplicate()
	sampled[1]=axis_value
	sampled[index]=axis_value
	for name in order:
		if name!=argument:sampled[names.find(name)]=Formula.value(programs[name],sampled,NAN)
	return Formula.value(program,sampled,NAN)

## Auto bounds are display bounds, not physical invariants. Sample the
## whole x-domain and independent parameter extrema. Report failures rather
## than clamping the law; narrow unsampled peaks still require review.
static func display_range(program: Expression,model: Dictionary,params: Dictionary,derived: Dictionary,scene: Dictionary,lower: float,upper: float) -> Dictionary:
	var names: PackedStringArray=derived.names
	var initial: Array=[0.,0.,PI,TAU,0.]
	for name in names.slice(5):initial.append(float(params.get(name,[0.])[0]))
	var cases: Array=[{"inputs":initial,"samples":97}]
	var clock: Dictionary=scene.get("simulation",{})
	for fraction in [.5,1.]:
		var values:=initial.duplicate()
		values[0]=float(scene.duration)*fraction
		values[4]=values[0]*float(clock.get("rate",1.))+float(clock.get("offset",0.))
		if float(clock.get("period",0.))>0.:values[4]=fposmod(values[4],float(clock.period))
		cases.append({"inputs":values,"samples":49})
	for name in params:
		if name==model.get("argument","sim_t"):continue
		for extreme in [params[name][1],params[name][2]]:
			if float(extreme)==float(params[name][0]):continue
			var values:=initial.duplicate()
			values[names.find(name)]=float(extreme)
			cases.append({"inputs":values,"samples":33})
	var minimum:=INF
	var maximum:=-INF
	var count:=0
	for test: Dictionary in cases:
		for index in int(test.samples):
			var x:=lerpf(lower,upper,float(index)/float(int(test.samples)-1))
			var y:=evaluate(program,test.inputs,names,derived.order,derived.programs,str(model.get("argument","sim_t")),x)
			if not is_finite(y):return {"ok":false,"error":"Auto graph range encountered a nonfinite model value at "+str(x)+"; use a valid domain and formula."}
			minimum=minf(minimum,y);maximum=maxf(maximum,y);count+=1
	var padding:=maxf((maximum-minimum)*.08,maxf(absf(minimum),absf(maximum))*.015)
	padding=maxf(padding,.00000001)
	var low:=minimum-padding
	var high:=maximum+padding
	if low< -5000. or high>5000.:return {"ok":false,"error":"Auto graph range exceeds the renderer's numeric domain; choose appropriate units."}
	return {"ok":true,"min":low,"max":high,"samples":count,"observed_min":minimum,"observed_max":maximum}
