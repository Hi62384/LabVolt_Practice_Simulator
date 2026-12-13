extends SceneTree
const C=preload("res://scripts/campus/study/study_context.gd")
const D=preload("res://scripts/campus/items/printed_document_store.gd")
func _initialize() -> void:call_deferred("run")
func run() -> void:
	var uid:="0123456789abcdef0123456789abcdef"
	var browser_id:="abcdef0123456789abcdef0123456789"
	var identity:="context-regression"
	var item: Dictionary={"id":uid,"name":"Circuit notes.pdf","kind":"document","page_count":100,"page":0,"state":{"document_uid":uid},"document":{"pages":100,"mode":"layout"},"strokes":{"99":[{"points":[Vector2(.2,.5),Vector2(.8,.5)],"color":"c00000","width":8.0}]},"annotations":{"99":[{"text":"Final-page result: 42 V","kind":"text","position":Vector2(.25,.2)}]}}
	var browser: Dictionary={"id":browser_id,"name":"Browser","kind":"browser","page_count":1,"page":0,"state":{"urls":["https://hidden.example"]}}
	var manifest: Array=[C.manifest_entry(item),C.manifest_entry(browser)]
	assert(C.valid_manifest(manifest))
	var invalid: Array=manifest.duplicate(true);invalid[0].erase("authored")
	assert(not C.valid_manifest(invalid))
	var refs:=C.plan(manifest,"Explain pages 98–100 of Circuit notes.pdf")
	assert(refs.size()==3 and refs[2].page==100 and refs[2].id==uid)
	assert(C.plan(manifest,"Review Circuit notes.pdf").size()==100)
	assert(C.plan(manifest,"Review page 101 of Circuit notes.pdf").is_empty())
	assert(C.plan(manifest,"Review this page of Circuit notes.pdf").size()==1)
	assert(C.plan(manifest,"Review Circuit notes.pdf",false).size()==1)
	assert(C.valid_refs(refs,manifest) and not C.valid_refs([refs[0],refs[0]],manifest))
	assert(not C.valid_refs([{"id":uid,"page":101}],manifest))
	var folder:=D.folder("study-"+identity,uid)
	DirAccess.make_dir_recursive_absolute(folder)
	var image:=Image.create_empty(1000,1410,false,Image.FORMAT_RGBA8)
	image.fill(Color.WHITE);image.fill_rect(Rect2i(100,100,200,200),Color.BLUE)
	assert(image.save_png(folder+"/0099.png")==OK)
	var page:=C.read_page(item,refs[2],identity)
	assert(not page.missing and page.text.contains("42 V"))
	assert(page.image.size()>100 and page.image.size()<=C.MAX_IMAGE)
	var decoded:=Image.new()
	assert(decoded.load_jpg_from_buffer(page.image)==OK)
	assert(decoded.get_width()>=800 and decoded.get_height()>=1100)
	var blue:=decoded.get_pixel(roundi(decoded.get_width()*.2),roundi(decoded.get_height()*.14))
	assert(blue.b>blue.r+.4,"Actual imported page must be retained")
	var red:=decoded.get_pixel(roundi(decoded.get_width()*.5),roundi(decoded.get_height()*.5))
	assert(red.r>red.g+.3,"Ink on the non-current page is composited")
	assert(C.valid_batch([page],[refs[2]]))
	var forged:=page.duplicate(true);forged.page=99
	assert(not C.valid_batch([forged],[refs[2]]))
	assert(C.read_page(item,refs[0],identity).missing)
	var preview:=C.read_page(browser,{"id":browser_id,"page":1},identity)
	assert(preview.missing and preview.text.is_empty() and preview.image.is_empty(),"Hidden browser URLs must not be sent")
	DirAccess.remove_absolute(folder+"/0099.png")
	DirAccess.remove_absolute(folder)
	print("STUDY_CONTEXT PASS")
	quit(0)
