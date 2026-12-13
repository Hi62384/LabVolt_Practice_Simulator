extends RefCounted
## Editable teaching drafts. Opening an example never spends inventory or
## modifies an existing saved or fabricated revision.
const P=preload("res://scripts/campus/facilities/circuit_studio/precision_model.gd")
const M=preload("res://scripts/campus/facilities/circuit_studio/precision_mechanics.gd")
const E=preload("res://scripts/campus/facilities/circuit_studio/precision_electrical.gd")
const Board=preload("res://scripts/breadboard_model.gd")

static func entries() -> Array:
	return [
		{"id":"wired_motor","name":"Wired DC motor","description":"Close the physical switch and inspect winding current, speed and back EMF."},
		{"id":"reduction","name":"2:1 gear reduction","description":"A 12-tooth motor gear drives a 24-tooth output through real shaft connections."},
		{"id":"gearbox","name":"Multistage gearbox","description":"Two reductions on three supported shafts give a 4:1 output ratio."},
		{"id":"servo","name":"PWM servo arm","description":"A controller produces a 1.5 ms pulse; the servo positions its attached arm."},
		{"id":"pcb","name":"PCB-controlled motor","description":"An immutable custom PCB supplies a timed electrical output to a motor."},
		{"id":"precision","name":"Precision construction","description":"Millimetre details, rotated blocks, a joined fixture and separate materials."},
		{"id":"solenoid","name":"Solenoid and return spring","description":"Hold the pushbutton to energize a winding and pull the plunger."},
		{"id":"custom_motor","name":"Player-assembled DC motor","description":"A winding, magnet, supported shaft and split-ring commutator form a motor."},
		{"id":"rolling_vehicle","name":"Wired rolling chassis","description":"A connected chassis moves on player-built rubber rotors through motor torque and ground traction."},
	]

static func _base(title: String) -> Dictionary:
	var design:=P.empty(title)
	design.parts=[P.block("aluminum",Vector3(0,.01,0),Vector3(.6,.02,.4))]
	design.parts[0].name="Aluminum mounting plate"
	design.wires=[];design.joints=[];design.definitions={};design.simulation={"fixed":true,"gravity":9.81}
	return design

static func _electric(design: Dictionary,id: String,x: float,z: float) -> Dictionary:
	var part:=E.make_part(id,Vector3.ZERO,design.definitions)
	part.position=[x,.02+float(part.dimensions[1])*.5,z]
	design.parts.append(part)
	return part

static func _mechanical(design: Dictionary,type: String,at: Vector3,parameters: Dictionary={}) -> Dictionary:
	var part:=M.component(type,at)
	part.parameters.merge(parameters,true)
	part=M.normalize(part)
	design.parts.append(part)
	return part

static func _wire(design: Dictionary,a: Dictionary,pa: int,b: Dictionary,pb: int,color: String="49cdb8") -> void:
	var start:=E.terminal_position(a,"p%d"%pa,design.definitions)
	var end:=E.terminal_position(b,"p%d"%pb,design.definitions)
	var height:=maxf(start.y,end.y)+.018
	design.wires.append(E.new_wire({"part":a.id,"pin":"p%d"%pa},{"part":b.id,"pin":"p%d"%pb},[[start.x,height,start.z],[end.x,height,end.z]],color,.0015))

static func _supply(design: Dictionary,actuator: Dictionary,button: bool=false) -> Dictionary:
	var battery:=_electric(design,"battery",-.21,.10)
	var control:=_electric(design,"button" if button else "toggle",-.09,.10)
	_wire(design,battery,0,control,0,"e77970")
	_wire(design,control,1,actuator,0,"e77970")
	_wire(design,actuator,1,battery,1,"324957")
	return {"battery":battery,"control":control}

static func make(id: String) -> Dictionary:
	if id=="rolling_vehicle":return _rolling_vehicle()
	if id=="precision":return P.demonstration()
	var design:=_base("Wired DC motor")
	match id:
		"wired_motor":
			var motor:=_mechanical(design,"dc_motor",Vector3(.10,.06,0))
			_supply(design,motor)
		"reduction","gearbox":
			design.name="2 to 1 gear reduction" if id=="reduction" else "Multistage gearbox"
			var motor:=_mechanical(design,"dc_motor",Vector3(0,.06,0))
			_supply(design,motor)
			var a:=_mechanical(design,"spur_gear",Vector3(0,.106,0),{"teeth":12})
			var b:=_mechanical(design,"spur_gear",Vector3(.036,.106,0),{"teeth":24})
			a.name="12 tooth input";b.name="24 tooth reduction"
			_mechanical(design,"shaft",Vector3(.036,.10 if id=="gearbox" else .06,0),{"length":.16 if id=="gearbox" else .08})
			_mechanical(design,"bearing",Vector3(.036,.03,0))
			if id=="gearbox":
				_mechanical(design,"spur_gear",Vector3(.036,.17,0),{"teeth":12})
				_mechanical(design,"spur_gear",Vector3(.072,.17,0),{"teeth":24})
				_mechanical(design,"shaft",Vector3(.072,.092,0),{"length":.144})
				_mechanical(design,"bearing",Vector3(.072,.03,0))
		"servo":
			design.name="PWM servo mechanism"
			var servo:=_mechanical(design,"servo",Vector3(.10,.046,0),{"initial_angle":0.0})
			var battery:=_electric(design,"battery",-.20,.10)
			var controller:=_electric(design,"lv_mcu",-.06,0)
			controller.parameters.firmware="mode PWM out\npwm PWM 0.075\nwait 1000\ngoto 3"
			_wire(design,battery,0,servo,0,"e77970");_wire(design,battery,1,servo,1,"324957")
			_wire(design,battery,0,controller,0,"e77970");_wire(design,battery,1,controller,1,"324957")
			_wire(design,controller,5,servo,2,"e9c76f")
			var arm:=P.block("nylon",Vector3(.17,.075,0),Vector3(.16,.006,.015));arm.name="Rotating servo arm";design.parts.append(arm)
			design.joints.append({"a":servo.id,"b":arm.id,"kind":"rotor"})
		"pcb":
			design.name="PCB-controlled invention"
			var source:=Board.empty()
			source.parts=[{"id":"cpu","type":"lv_mcu","a":"A1","b":"F1","pins":["A1","F1","A2","F2","A3","F3"],"firmware":"mode D0 out\nwrite D0 1\nwait 1000\nwrite D0 0\nwait 1000\ngoto 2"}]
			var pcb:=Board.blueprint(source,"Timed motor controller")
			pcb.package="PCB";pcb.footprint={"width":8,"height":8,"color":"24775b"};pcb.layout={"rows":30,"parts":source.parts.duplicate(true),"wires":[]}
			pcb.pins=[{"name":"5V","node":"L1"},{"name":"GND","node":"R1"},{"name":"OUT","node":"L2"}]
			design.definitions={"ic:precision_demo_controller":pcb}
			var controller:=_electric(design,"ic:precision_demo_controller",-.04,0)
			var battery:=_electric(design,"battery",-.20,.10)
			var motor:=_mechanical(design,"dc_motor",Vector3(.13,.06,0))
			_wire(design,battery,0,controller,0,"e77970");_wire(design,battery,1,controller,1,"324957")
			_wire(design,controller,2,motor,0);_wire(design,motor,1,battery,1,"324957")
		"solenoid":
			design.name="Solenoid and return spring"
			var solenoid:=_mechanical(design,"solenoid",Vector3(.08,.04,0),{"gap":.001,"spring":8.0})
			_supply(design,solenoid,true)
		"custom_motor":
			design.name="Player-assembled DC motor"
			_mechanical(design,"shaft",Vector3(0,.10,0),{"length":.16})
			_mechanical(design,"bearing",Vector3(0,.03,0))
			var coil:=_mechanical(design,"coil",Vector3(0,.12,0),{"initial_angle":90.0,"inertia":.00002})
			var cam:=_mechanical(design,"commutator",Vector3(0,.16,0))
			var magnet:=_mechanical(design,"magnet",Vector3(.045,.12,0))
			var post:=P.block("nylon",Vector3(.045,.06375,0),Vector3(.02,.0875,.02));post.name="Magnet mount";design.parts.append(post)
			design.joints=[{"a":coil.id,"b":magnet.id,"kind":"magnetic"},{"a":coil.id,"b":cam.id,"kind":"commutator"}]
			var supply:=_supply(design,cam)
			_wire(design,cam,2,coil,0);_wire(design,cam,3,coil,1,"e9c76f")
			supply.control.name="Commutated winding supply"
		_:return {}
	design=P.with_contacts(design)
	var members: Array=design.parts.filter(func(part):return part.type!="structural_block").map(func(part):return part.id)
	if members.size()>1:
		var grouped:=P.grouped(design,members,"assembly","Functional assembly")
		if not grouped.is_empty():design=grouped
	return design

static func _rolling_vehicle() -> Dictionary:
	var design:=P.empty("Wired rolling chassis")
	design.parts=[P.block("abs",Vector3(0,.08,0),Vector3(.12,.02,.12))]
	design.parts[0].name="Connected chassis"
	design.wires=[];design.joints=[];design.simulation={"fixed":false,"gravity":9.81}
	var motor:=M.component("dc_motor",Vector3(0,.054,-.035))
	motor.parameters.radius=.016;motor=M.normalize(motor);motor.rotation=[0,0,-90]
	var drive_shaft:=M.component("shaft",Vector3(.06,.054,-.035))
	drive_shaft.parameters.radius=.004;drive_shaft.parameters.length=.06;drive_shaft=M.normalize(drive_shaft);drive_shaft.rotation=[0,0,-90]
	var drive_wheel:=M.component("rotor",Vector3(.08,.054,-.035))
	drive_wheel.parameters.radius=.054;drive_wheel=M.normalize(drive_wheel);drive_wheel.rotation=[0,0,-90];drive_wheel.material="rubber";drive_wheel.name="Driven rubber rotor"
	var bearing:=M.component("bearing",Vector3(-.04,.054,.035));bearing.rotation=[0,0,-90]
	var idle_shaft:=M.component("shaft",Vector3(-.065,.054,.035))
	idle_shaft.parameters.radius=.004;idle_shaft.parameters.length=.05;idle_shaft=M.normalize(idle_shaft);idle_shaft.rotation=[0,0,-90]
	var idle_wheel:=M.component("rotor",Vector3(-.08,.054,.035))
	idle_wheel.parameters.radius=.054;idle_wheel=M.normalize(idle_wheel);idle_wheel.rotation=[0,0,-90];idle_wheel.material="rubber";idle_wheel.name="Passive rubber rotor"
	var battery:=E.make_part("battery",Vector3(0,.1125,.03))
	var control:=E.make_part("toggle",Vector3(0,.10,-.035))
	design.parts.append_array([motor,drive_shaft,drive_wheel,bearing,idle_shaft,idle_wheel,battery,control])
	for connection in [[battery,0,control,0],[control,1,motor,0],[motor,1,battery,1]]:
		design.wires.append(E.new_wire({"part":connection[0].id,"pin":"p"+str(connection[1])},{"part":connection[2].id,"pin":"p"+str(connection[3])},[[0,.15,0]],"49cdb8",.001))
	return P.with_contacts(design)
