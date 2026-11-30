extends SceneTree
const Plan=preload("res://scripts/campus/academics/class_lesson_plan.gd")

func _initialize() -> void:
	var board:={"index":0,"class_objective":"concept","steps":["One","Two","Three","Four","Five","Six"],"formulas":"V = IR"}
	var quiet:={"activities":{"board":.05},"traits":{"creativity":.5,"demonstrations":.5}}
	var visual:={"activities":{"board":.95},"traits":{"creativity":.5,"demonstrations":.5}}
	var totals:=[{"write":0,"all":0},{"write":0,"all":0}]
	var starts:={}
	var lengths:={}
	for seed_value in 500:
		for teacher_index in 2:
			var state:={"_lecture_rng_seed":seed_value}
			var count:=0
			while not state.has("lecture_completed_segment") and count<30:
				var action:=Plan.next_action(board,state,quiet if teacher_index==0 else visual,"steady")
				if count==0:starts[action.type]=true
				if action.type=="write_board":totals[teacher_index].write+=1
				totals[teacher_index].all+=1
				count+=1
				Plan.complete_action(state,0,action)
			assert(state.get("lecture_completed_segment",-1)==0)
			assert(state.lecture_covered_facts==6)
			lengths[count]=true
	var quiet_rate: float=float(totals[0].write)/float(totals[0].all)
	var visual_rate: float=float(totals[1].write)/float(totals[1].all)
	assert(starts.size()>=5 and lengths.size()>=3)
	assert(visual_rate>quiet_rate*1.5)
	print("LECTURE_RANDOMNESS PASS starts=",starts.size()," lengths=",lengths.size()," board_rates=",quiet_rate,",",visual_rate)
	quit()
