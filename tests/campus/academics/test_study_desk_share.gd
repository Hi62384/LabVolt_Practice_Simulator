extends SceneTree
const Share=preload("res://scripts/campus/study/study_desk_share.gd")
const Store=preload("res://scripts/campus/study/study_desk_store.gd")
func _initialize() -> void:call_deferred("run")
func stroke(at: float) -> Dictionary:
 return {"points":[Vector2(at,.2),Vector2(at,.4)],"color":"263743","width":2.0,"hardness":.8,"opacity":1.0}
func note(id: String,contents: String) -> Dictionary:
 return {"id":id,"kind":"text","text":contents,"position":Vector2(.2,.3),"angle":0.0,"font_size":18,"color":"263743","font":"Sans","opacity":1.0}
func test_annotation_merge() -> void:
 var model:=Store.new()
 var paper:=model.spawn("paper")
 var first:=note("11111111111111111111111111111111","Original")
 var second:=note("22222222222222222222222222222222","Independent")
 paper.annotations["0"]=[first]
 var base: Array=model.items.duplicate(true)
 var left: Array=base.duplicate(true)
 var right: Array=base.duplicate(true)
 left[0].annotations["0"][0].text="Edited"
 right[0].annotations["0"].append(second)
 var result:=Share.merge_items(base,left,right)
 assert(result.ok and result.conflicts.is_empty(),"Independent annotation changes merge")
 assert(result.items[0].annotations["0"].size()==2 and result.items[0].annotations["0"][0].text=="Edited")
 var invalid: Array=left.duplicate(true)
 invalid[0].annotations["0"].append(first.duplicate(true))
 assert(not Share.valid_items(invalid),"Duplicate annotation IDs cannot silently overwrite each other")
 result=Share.merge_items(base,invalid,right)
 assert(not result.ok and result.items==right,"Invalid draft must retain the remote state without destructive merging")
 invalid=left.duplicate(true)
 invalid[0].annotations["0"]=[{"text":"Missing annotation identity"}]
 assert(Store.valid(invalid) and not Share.valid_items(invalid),"Private draft validation alone does not establish transport validity")
 result=Share.merge_items(base,invalid,right)
 assert(not result.ok and result.items==right,"Malformed local draft never reaches annotation indexing")

func test_ui_keys() -> void:
 var model:=Store.new()
 var paper:=model.spawn("paper")
 paper.state.desk_scale=1.0
 var book:=model.spawn("notebook","hybrid",3)
 book.state[&"desk_scale"]=.88
 assert(Store.valid(model.items),"UI-created items must satisfy the store contract")
 assert(Share.valid_items(model.items),"Dot and explicit StringName keys must satisfy shared validation")
 assert(Share.valid_items(bytes_to_var(var_to_bytes(model.items))),"UI item keys survive network serialization")
 book.state[&"private_payload"]="not public"
 assert(not Share.valid_items(model.items),"StringName keys cannot bypass the state allowlist")
 book.state.erase(&"private_payload")
 book.state[&"desk_scale"]=INF
 assert(not Share.valid_items(model.items),"Nonfinite layout is rejected")
 book.state[&"desk_scale"]=.88
 book.state[1]="not a string key"
 assert(not Share.valid_items(model.items),"Nontext keys remain forbidden")

func run() -> void:
 test_ui_keys()
 test_annotation_merge()
 var owner: String="study-share-test-"+Crypto.new().generate_random_bytes(8).hex_encode()
 var host:=Share.new()
 host.configure(["StudyTable_01","StudyTable_02"],owner)
 assert(host.join(1,"StudyTable_01"))
 assert(host.join(2,"StudyTable_01"))
 assert(host.join(3,"StudyTable_02"))
 var desk:=Store.new()
 var paper:=desk.spawn("paper")
 paper.strokes["0"]=[stroke(.1)]
 var revision:=int(host.snapshot("StudyTable_01").revision)
 assert(not host.publish(3,"StudyTable_01",revision,desk.items),"Other table cannot mutate")
 assert(host.publish(1,"StudyTable_01",revision,desk.items))
 var shared:=host.snapshot("StudyTable_01")
 var left: Array=shared.items.duplicate(true)
 var right: Array=shared.items.duplicate(true)
 left[0].strokes["0"].append(stroke(.3))
 right[0].strokes["0"].append(stroke(.5))
 right[0].position=Vector2(.4,.5)
 assert(host.publish(1,"StudyTable_01",shared.revision,left))
 assert(host.publish(2,"StudyTable_01",shared.revision,right),"Concurrent writes use the common revision")
 var combined:=host.snapshot("StudyTable_01")
 assert(combined.items[0].strokes["0"].size()==3 and combined.items[0].position==Vector2(.4,.5))
 assert(host.snapshot("StudyTable_02").items.is_empty(),"Tables remain independent")
 left=combined.items.duplicate(true);right=combined.items.duplicate(true)
 left[0].name="Host name";right[0].name="Client name"
 assert(host.publish(1,"StudyTable_01",combined.revision,left))
 assert(host.publish(2,"StudyTable_01",combined.revision,right))
 var copies:=host.snapshot("StudyTable_01")
 assert(copies.items.size()==2 and copies.items[0].name=="Host name" and "Client name" in copies.items[1].name and copies.items[1].stored,"Conflicting rename preserves both versions in storage")
 assert(host.publish(2,"StudyTable_01",combined.revision,right))
 assert(host.snapshot("StudyTable_01").items==copies.items,"Retry cannot duplicate a conflict copy")
 var browser:=desk.spawn("browser")
 browser.state.urls=["https://example.com/private"]
 assert(not Share.valid_items(desk.items),"Private browsing never crosses shared transport")
 assert(host.leave(2,"StudyTable_01"))
 assert(not host.publish(2,"StudyTable_01",copies.revision,[]),"Disconnected peer cannot edit")
 var restarted:=Share.new()
 restarted.configure(["StudyTable_01","StudyTable_02"],owner)
 assert(restarted.snapshot("StudyTable_01").items==copies.items,"Host restart restores contents")
 assert(restarted.snapshot("StudyTable_01").members.is_empty(),"Membership is never persisted")
 assert(restarted.snapshot("StudyTable_02").items.is_empty())
 var other:=Share.new()
 other.configure(["StudyTable_01"],owner+"-other")
 assert(other.snapshot("StudyTable_01").items.is_empty(),"Host profiles isolated")
 var path:=Share.draft_path("student",owner.sha256_text(),"StudyTable_01")
 assert(Share.save_draft(path,combined.items,right))
 var journal:=Share.load_draft(path)
 assert(journal.base==combined.items and journal.items==right)
 var private_owner:=owner+"-private"
 var personal:=Store.new();personal.identity=private_owner
 var original:=personal.spawn("paper");assert(personal.save())
 assert(Share.recover_private(path,private_owner))
 assert(Share.recover_private(path,private_owner))
 personal.open(private_owner)
 assert(personal.items.size()==2 and not personal.find(original.id).is_empty(),"Private recovery retains original and adds one copy")
 assert(personal.items[1].stored and "Recovered" in personal.items[1].name)
 for suffix in ["",".bak",".tmp"]:DirAccess.remove_absolute(personal.path()+suffix)
 Share.clear_draft(path)
 assert(Share.load_draft(path).is_empty())
 for table in ["StudyTable_01","StudyTable_02"]:
  var store:=Store.new();store.identity=Share.storage_identity(owner,table)
  for suffix in ["",".bak",".tmp"]:DirAccess.remove_absolute(store.path()+suffix)
 print("STUDY_DESK_SHARE PASS")
 quit(0)
