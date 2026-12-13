extends SceneTree
const Store = preload("res://scripts/campus/study/study_desk_store.gd")
func _initialize():call_deferred("run")
func check(ok: bool, message: String) -> bool:
	if not ok:push_error("STUDY_DESK_STORE FAIL: "+message);quit(1)
	return ok
func run():
	var store := Store.new()
	var identity := "desk-test-"+Crypto.new().generate_random_bytes(8).hex_encode()
	store.open(identity)
	var paper := store.spawn("paper","grid")
	var book := store.spawn("notebook","hybrid",4)
	var pencil := store.spawn("pencil_case")
	var calculator := store.spawn("calculator")
	var browser := store.spawn("browser")
	if not check(store.active_count()==5 and not paper.is_empty() and not pencil.is_empty(),"all five item kinds spawn"):return
	if not check(store.spawn("paper","hybrid").is_empty(),"hybrid is only for notebooks"):return
	book.strokes["0"]=[{"points":[Vector2(.1,.2),Vector2(.5,.7)],"color":"263743","width":3.0}]
	if not check(store.turn_page(book.id,1) and store.set_page_ruling(book.id,"dotted") and store.page_ruling(book)=="dotted","hybrid per-page ruling"):return
	if not check(store.turn_page(book.id,-1) and store.page_ruling(book)=="lined" and book.strokes["0"].size()==1,"independent notebook pages"):return
	if not check(store.turn_page(paper.id,1) and paper.page_count==2 and paper.page==1,"paper creates its next page"):return
	paper.annotations["1"]=[{"text":"next page"}]
	if not check(store.turn_page(paper.id,-1) and store.delete_page(paper.id) and paper.annotations["0"][0].text=="next page","delete page retains and reindexes following pages"):return
	calculator.state={"text":"2+3","answer":5.0}
	browser.state={"urls":["https://example.com/"],"active":0}
	if not check(store.store(book.id) and store.store(browser.id) and store.active_count()==3,"backlog transitions"):return
	if not check(store.save(),"save desk"):return
	var reopened := Store.new()
	reopened.open(identity)
	if not check(reopened.items.size()==5 and reopened.find(book.id).stored and reopened.find(book.id).strokes==book.strokes,"reload notebook content"):return
	if not check(reopened.restore(book.id) and reopened.restore(browser.id) and reopened.find(browser.id).state==browser.state,"restore items and browser state"):return
	if not check(reopened.find(calculator.id).state==calculator.state and reopened.remove(paper.id) and reopened.find(paper.id).is_empty(),"calculator state and delete"):return
	if not check(reopened.save(),"persist restored/deleted items"):return
	var other := Store.new()
	other.open(identity+"-other")
	if not check(other.items.is_empty(),"profile isolation"):return
	while reopened.active_count()<Store.MAX_ACTIVE:reopened.spawn("paper","blank")
	if not check(reopened.spawn("paper").is_empty(),"active cap"):return
	for file in [reopened.path(),reopened.path()+".bak",reopened.path()+".tmp"]:
		if FileAccess.file_exists(file):DirAccess.remove_absolute(file)
	print("STUDY_DESK_STORE PASS")
	quit()
