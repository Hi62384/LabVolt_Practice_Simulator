extends "res://scripts/campus/academics/classroom_events/demonstration_round.gd"
## A deliberately incorrect worked current, checked against the solver result.
func prepare(host: bool,id: String,course: String,week: int,difficulty: int,seed_value: int,ends_at: float,identities: Array,recent_indices: Array=[]) -> bool:
 if not super.prepare(host,id,course,week,difficulty,seed_value,ends_at,identities,recent_indices):return false
 var wrong: String=""
 for i in public_question.options.size():
  if i!=correct_option:
   wrong=str(public_question.options[i]);break
 var setting:=str(public_question.prompt).get_slice("Predict",0).replace("Teacher demonstration:","Find the mistake:").strip_edges()
 public_question.prompt=setting+" The teacher writes ‘new source current = %s’. Which value corrects the worked example?"%wrong
 mode="mistake"
 return true
