extends SceneTree
const Budget=preload("res://scripts/campus/ai/api_session_budget.gd")
const Context=preload("res://scripts/campus/ai/classroom_ai_context.gd")

func _initialize() -> void:
	var b=Budget.new()
	b.limit_nano=1000
	assert(b.admit("first",600,"speech").ok)
	assert(not b.admit("duplicate",401,"teaching").ok)
	assert(not b.admit("first",1,"speech").ok)
	assert(b.admit("free",0,"moderation",true).ok)
	b.settle("free",-1)
	b.settle("first",200)
	assert(b.reserved_nano()==0 and b.known_nano==200)
	assert(b.admit("second",800,"teaching").ok)
	b.settle("second",-1,0,true)
	assert(b.uncertain_nano==800 and b.groups.teaching.canceled==1)
	assert(not b.admit("third",1,"speech").ok)
	b.limit_nano=0
	assert(b.admit("unknown",-1,"voice").ok)
	b.settle("unknown",-1)
	assert(b.unknown_requests==1)
	b.limit_nano=10000
	assert(not b.admit("fourth",1,"speech").ok)
	assert(b.admit("catalog",0,"catalog",true).ok)
	b.settle("catalog",-1)
	assert(b.unknown_requests==1)
	assert(Budget.estimate("gpt-4.1-mini","text",{"input":"Hello","max_output_tokens":100})>0)
	assert(Budget.estimate("tts-1","tts",{"input":"Hello"})==75000)
	assert(Budget.estimate("gpt-4.1-mini","image",{})==-1)
	assert(Budget.estimate("gpt-4.1-mini","moderation",{})==0)
	var context:={"character":{"name":"Test"},"emotional_state":{"mood":"happy"},"relationship":{"trust":0.5},"prior_turns":["a","b","c"],"life_history":["old facts"],"memories":["m1","m2"],"knowledge_restrictions":["no exam answers"]}
	var compact:=Context.budget("",context,"Hello")
	assert(compact.ok and not compact.context.has("life_history"))
	assert(compact.context.prior_turns==["b","c"] and compact.context.memories==["m1"])
	assert(compact.context.knowledge_restrictions==["no exam answers"])
	var lesson:=context.duplicate(true);lesson.classroom={"title":"AC"}
	assert(Context.budget("",lesson,"Hello").context.has("life_history"))
	assert(Context.budget("",context,"Explain voltage.").context.has("life_history"))
	print("PASS session spending admission, reservation, unknown-cost guard and greeting context")
	quit()
