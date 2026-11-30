extends SceneTree
## Actual director -> structured board transition. Local seeded selection,
## no Main, narration, hardware animation, provider or network assertions.
const Plan=preload("res://scripts/campus/academics/class_lesson_plan.gd")
const State=preload("res://scripts/campus/academics/lesson_board_state.gd")
const Profiles=preload("res://scripts/campus/academics/teaching_profiles.gd")
var checks:=0
var failed:=false

func check(value: bool,message: String) -> void:
	checks+=1
	if not value:failed=true;push_error("LECTURE_ERASE_SELECTION: "+message)

func _initialize() -> void:
	var weights:=Profiles.BASE_ACTIONS.duplicate()
	for key in weights:weights[key]=0.
	weights.erase_board=100.
	check(Profiles.register("erase_fixture",{"actions":weights}),"Fixture profile registration failed")
	var teacher:={"id":"erase_fixture","traits":{}}
	var first:=State.prepare_note({},"needed-equation",0,{"type":"write_board","fact":"I = V / R","expected_fact_id":"needed"},0.)
	var both:=State.prepare_note(first,"old-definition",1,{"type":"write_board","fact":"A complete old definition.","expected_fact_id":"old"},0.)
	check(State.settled_objects(both).size()==2 and both.objects[0].fact_id=="needed","Writing did not retain source identity with its stable board object")
	var board:={"index":3,"steps":["The next verified fact is complete."],"required_fact_ids":["next"],"prerequisites":["needed"],"has_board":true,"participant_count":1}
	var modes:={}
	for seed_value in 160:
		var state:={"lecture_board_note":both.duplicate(true),"_lecture_rng_seed":seed_value+17}
		var action:=Plan.next_action(board,state,teacher,"steady")
		check(action.type=="erase_board","Eligible completed material was not selected for erasing")
		check(not action.get("erase_all",false),"Whole-board clear removed a still-needed equation")
		var cleared:=State.prepare_note(both,"erase-"+str(seed_value),3,action,10.)
		check(cleared.get("target_ids",[])==["board:old-definition"],"Target or region included the prerequisite equation")
		var retained:=State.settled_objects(cleared)
		check(retained.size()==1 and retained[0].id=="board:needed-equation","Erasure did not preserve the relevant equation")
		modes[action.get("erase_mode","")]=true
	check(modes.has("object") and modes.has("region"),"Production selection never reached both selective and region erasure")
	board.prerequisites=[];modes.clear()
	for seed_value in 240:
		var state:={"lecture_board_note":both.duplicate(true),"_lecture_rng_seed":seed_value*7919+29}
		var action:=Plan.next_action(board,state,teacher,"steady")
		var cleared:=State.prepare_note(both,"clear-"+str(seed_value),3,action,10.)
		var mode:=str(action.get("erase_mode",""));modes[mode]=int(modes.get(mode,0))+1
		check(cleared.get("target_ids",[]).size()==(2 if mode=="all" else 1),"Selected erase mode did not reach the board executor")
		action.delivery_validated=true;action.covered_fact_ids=[]
		Plan.complete_action(state,3,action)
		check(state.get("lecture_taught_facts",{}).is_empty() and int(state.get("lecture_covered_facts",0))==0,"Clearing a board granted new curriculum coverage")
	check(modes.has("object") and modes.has("region") and modes.has("all"),"Production erase selection cannot reach all required clearing modes")
	board.prerequisites=["needed","old"]
	var protected_state:={"lecture_board_note":both,"_lecture_rng_seed":17}
	for index in 30:
		var action:=Plan.next_action(board,protected_state,teacher,"steady")
		check(action.type!="erase_board","A fully relevant board remained eligible for erasure")
	# Replacement must choose the unrelated object, even when a prerequisite is
	# older; if both slots remain relevant, the faculty uses its complete slide.
	weights.erase_board=0.;weights.write_board=100.
	Profiles.register("write_fixture",{"actions":weights});teacher.id="write_fixture"
	board.prerequisites=["needed"]
	var write:=Plan.next_action(board,protected_state,teacher,"steady")
	var replaced:=State.prepare_note(both,"next",3,write,20.)
	check(replaced.get("replaced_id","")=="board:old-definition","Automatic replacement erased the older prerequisite equation")
	board.prerequisites=["needed","old"]
	write=Plan.next_action(board,protected_state,teacher,"steady")
	check(State.prepare_note(both,"blocked",3,write,20.).is_empty(),"Writing overwrote a fully relevant board instead of requesting the visual fallback")
	board.prerequisites=[];board.index=1
	var current:=Plan._protected_board_objects(board,State.settled_objects(both))
	check(current==["board:old-definition"],"Current-topic writing was not protected")
	# Overlapping imported objects must never turn a safe object selection into
	# a region that removes nearby relevant work.
	var overlap:=State.settled_objects(both)
	overlap[1].position=overlap[0].position
	var rng:=RandomNumberGenerator.new()
	for seed_value in 40:
		rng.seed=seed_value
		var action:=Plan._select_board_erase(overlap,[overlap[1]],rng)
		check(action.get("object_ids",[])==["board:old-definition"] and not action.has("region"),"A region crossed into protected overlapping content")
	print("LECTURE_ERASE_SELECTION ","FAIL" if failed else "PASS"," checks=",checks," seeded_choices=400 modes=",JSON.stringify(modes))
	quit(1 if failed else 0)
