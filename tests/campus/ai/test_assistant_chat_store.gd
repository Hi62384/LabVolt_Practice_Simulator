extends SceneTree
const Chats=preload("res://scripts/campus/ai/assistant_chat_store.gd")
const Policy=preload("res://scripts/campus/ai/browser_assistant_policy.gd")
func _initialize() -> void:
	var owner: String="a".repeat(48)
	var phone: String="b".repeat(32)
	var one: String="c".repeat(32)
	var two: String="d".repeat(32)
	var first:=Chats.empty(owner)
	first.chats[one]={"title":"Voltage","updated":1,"messages":[{"role":"user","text":"Explain voltage","files":[],"attachments":[]}]}
	var second:=Chats.empty(owner)
	second.chats[two]={"title":"Math","updated":2,"messages":[{"role":"assistant","text":"A file","files":[{"name":"notes.txt","text":"abc"}],"attachments":[]}]}
	var combined:=Chats.merge(first,second,owner)
	assert(combined.chats.size()==2)
	assert(Chats.clean(combined,"e".repeat(48)).is_empty())
	assert(Chats.save_phone(owner,phone,combined))
	assert(Chats.read_phone(owner,phone)==combined)
	second.chats[one]={"title":"Voltage","updated":3,"deleted":true,"messages":[]}
	var deleted:=Chats.merge(combined,second,owner)
	assert(deleted.chats[one].deleted and deleted.chats[one].messages.is_empty())
	assert(Chats.merge(deleted,first,owner).chats[one].deleted)
	assert(Chats.clean_files([{"name":"../bad.txt","text":"a"},{"name":"good.txt","text":"b"},{"name":"fake.pdf","text":"c"}]).size()==1)
	var response:=Policy.result(JSON.stringify({"answer":"Created a file","files":[{"name":"notes.md","text":"# notes"}]}),[])
	assert(response.files.size()==1)
	assert(Policy.prompt("What did I ask?",{}, "",first.chats[one].messages).contains("Explain voltage"))
	DirAccess.remove_absolute(Chats.phone_path(owner,phone))
	print("ASSISTANT_CHAT_STORE PASS");quit()
