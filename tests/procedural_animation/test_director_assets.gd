extends SceneTree
## Engine-owned visual recipes are tested without a provider or fixture answer.
const Assets=preload("res://scripts/procedural_animation/director_assets.gd")
const Document=preload("res://scripts/procedural_animation/document.gd")
const Player=preload("res://scripts/procedural_animation/playback.gd")
var failures: Array[String]=[]
var checks:=0

func _initialize() -> void:call_deferred("run")
func check(value: bool,message: String) -> void:
	checks+=1
	if not value:failures.append(message);push_error(message)

func scene_for(recipe: Dictionary,extra: Dictionary={}) -> Dictionary:
	var scene: Dictionary={"version":2,"title":"Engine recipe verification","duration":12.,"loop":false,"objects":[{"id":"panel","type":"group","x":60.,"y":98.}]}
	scene.objects.append_array(recipe.objects)
	for field in ["derived","parameters","topology","measurements"]:
		if recipe.has(field) and not recipe[field].is_empty():scene[field]=recipe[field].duplicate(true)
	for field in extra:scene[field]=extra[field]
	return scene

func test_material_and_charge() -> void:
	var wire:=Assets.material_section("panel",{"material":"copper","carrier":"electron","lattice":true})
	check(wire.ok,"Material recipe succeeds")
	check(wire.features.has("cylindrical_material_shell"),"Cutaway retains a recognizable cylindrical subject")
	check(wire.cues.positive.size()==10 and wire.cues.electron.size()>0,"Ions and mobile electrons have separate cue identities")
	check(wire.cue_visibility.has(wire.roles.charge_unit),"Charge unit is available as a staged concept")
	var scene:=scene_for(wire)
	check(Document.compile(scene).ok,"Cylindrical cutaway remains a bounded production scene")
	var atom:=Assets.particle_structure("panel",{"positive":3,"negative":3})
	check(atom.ok and Document.compile(scene_for(atom)).ok,"Structured charge view uses admitted geometry")
	check(atom.cues.proton.size()==4 and atom.cues.electron.size()==4,"Atom cues identify exactly the requested charges and their keys")
	check(atom.objects.any(func(o):return o.get("text","").contains("not electron orbits")),"Illustrative charge positions do not claim orbital trajectories")

func test_quantity_contract() -> void:
	var wrong:=Assets.series_circuit("panel",{"voltage":3,"current":1,"resistance":6})
	check(not wrong.ok,"Inconsistent stated V/I/R is rejected")
	wrong=Assets.series_circuit("panel",{"voltage":3,"energy":5,"charge":1})
	check(not wrong.ok,"Inconsistent voltage and energy per charge is rejected")
	wrong=Assets.series_circuit("panel",{"voltage":3,"energy":3,"charge":0})
	check(not wrong.ok,"Zero charge cannot become a division or fabricated ratio")
	wrong=Assets.series_circuit("panel",{"voltage":"3 V"})
	check(not wrong.ok,"Recipe boundary still requires normalization of unit literals")
	var valid:=Assets.series_circuit("panel",{"voltage":3,"current":1,"resistance":3,"energy":3,"charge":1})
	check(valid.ok and Document.compile(scene_for(valid)).ok,"Stated coherent current and energy are accepted without dropping fields")
	check(valid.topology.closed and valid.topology.connections.size()==2,"Both device terminals have real return paths")

func test_continuous_measurement() -> void:
	var recipe:=Assets.flux_meter("panel",{"packets_per_interval":2,"packet_weight":1,"interval":1,"unit":"C","continuous":true},0.,12.)
	var player:=Player.new()
	check(recipe.ok and player.load_scene(scene_for(recipe)),"Continuous current demonstration uses the real crossing detector")
	for at in [1.,3.,8.,3.]:
		player.seek(float(at))
		check(absf(float(player.measurements.panel_q)-2.*float(at))<.0001,"Charge keeps accumulating through the whole spoken interval")
		check(absf(float(player.measurements.panel_time)-float(at))<.0001,"Elapsed time does not freeze after the first small animation")
		check(absf(float(player.measurements.panel_avg)-2.)<.0001,"Displayed current stays measured charge divided by elapsed time")
	check(recipe.cues.plane.has("panel_plane") and recipe.cues.current.has("panel_relation"),"Narration can independently point at measurement plane and current equation")

func test_qualitative_resistance() -> void:
	var recipe:=Assets.series_circuit("panel",{"qualitative":true})
	check(recipe.ok,"Conceptual circuit needs no invented voltage")
	check(recipe.operations.has("increase_resistance") and recipe.display_resistance_only,"Higher resistance has an explicitly noncalibrated engine control")
	check(not recipe.operations.has("measure_between"),"A conceptual circuit cannot expose a fabricated meter reading")
	check(not recipe.objects.any(func(o):return o.type=="value"),"No physical numeric readout is fabricated for qualitative input")
	var player:=Player.new()
	check(player.load_scene(scene_for(recipe)),"Qualitative circuit loads with its bounded display parameter")
	var flow: Dictionary=player.objects[recipe.roles.flow]
	check(absf(player.property(flow,"rate")-.22)<.0001,"Initial noncalibrated flow rate is bounded")
	player.seek(2.)
	check(player.set_live_parameters({recipe.resistance_parameter:2.}),"Higher display resistance updates the actual flow parameter")
	check(absf(player.property(flow,"rate")-.11)<.0001,"Illustrative flow slows while preserving the circuit")
	check(recipe.cues.resistance.has(recipe.roles.load),"Resistance narration points at the actual load")
	check(recipe.cues.energy.has(recipe.roles.energy),"Energy narration points at the fraction and emitted energy paths")

func test_shared_dc_ac_signal() -> void:
	var recipe:=Assets.ac_circuit("panel",{"qualitative":true,"mode":"dc","period":8.},0.)
	check(recipe.ok,"Qualitative DC/AC engine does not require made-up volts or ohms")
	var scene:=scene_for(recipe)
	# Switch modes on the same circuit; one shared phase still drives voltage,
	# current, the graph and electron velocity direction after switching.
	scene.derived[recipe.mode_name].expression="clampf((t-4)/0.002,0,1)"
	var player:=Player.new()
	check(player.load_scene(scene),"Shared DC-to-AC circuit loads")
	for at in [0.,2.,4.5,6.,8.,10.]:
		player.seek(float(at))
		var alternating: bool=at>4.
		var expected: float=cos(TAU*float(at)/8.) if alternating else 1.
		check(absf(player.property(player.objects.panel_current,"value")-expected)<.0001,"Current follows the active source mode at "+str(at))
		var point: Vector2=player.graph_cursor(player.objects.panel_graph)
		check(point.is_finite() and absf(point.y-expected)<.0001,"Graph uses the identical active signal at "+str(at))
		check(absf(float(player.object_pose(player.objects[recipe.roles.ac_flow]).alpha)-(1. if alternating else 0.))<.0001,"AC carrier group visibility matches mode")
		check(absf(float(player.object_pose(player.objects[recipe.roles.dc_flow]).alpha)-(0. if alternating else 1.))<.0001,"DC carriers disappear exactly when AC begins")
	check(recipe.cues.direction.has("panel_direction"),"Current direction has a real shared-model arrow")
	check(scene.objects.filter(func(o):return o.type=="value").all(func(o):return o.unit.begins_with("rel.")),"Normalized values remain explicitly relative")
	var quantitative:=Assets.ac_circuit("panel",{"peak_voltage":12.,"resistance":12.,"period":8.},0.)
	player=Player.new();check(player.load_scene(scene_for(quantitative)),"Quantitative AC remains supported")
	for at in [0.,2.,4.,6.,8.]:
		player.seek(float(at))
		check(absf(player.property(player.objects.panel_voltage,"value")-12.*cos(TAU*float(at)/8.))<.0001,"Physical voltage is preserved")
		check(absf(player.property(player.objects.panel_current,"value")-cos(TAU*float(at)/8.))<.0001,"Physical current remains V/R")

func run() -> void:
	test_material_and_charge();test_quantity_contract();test_continuous_measurement();test_qualitative_resistance();test_shared_dc_ac_signal()
	print("DIRECTOR_ASSETS "+("PASS" if failures.is_empty() else "FAIL")+" checks="+str(checks))
	quit(0 if failures.is_empty() else 1)
