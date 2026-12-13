extends SceneTree
const Rewards = preload("res://scripts/economy/lecture_rewards.gd")
func _init() -> void:
	var record := {"score":80.0,"kind":"lecture","lesson":false}
	assert(Rewards.eligible(record))
	record.practice=true
	assert(not Rewards.eligible(record))
	record.erase("practice")
	record.pending_assessment_version=1
	assert(not Rewards.eligible(record))
	assert(Rewards.amount(0.0,4,2.0)==0)
	assert(Rewards.amount(100.0,0,1.0)==60)
	assert(Rewards.amount(50.0,4,1.5)==225)
	assert(Rewards.topic_factor("ELM253",6)>Rewards.topic_factor("ELM253",1))
	assert(Rewards.topic_factor("new-course",99)==1.0)
	print("PASS lecture reward policy")
	quit()
