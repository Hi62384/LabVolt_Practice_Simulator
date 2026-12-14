extends SceneTree
const Workspace=preload("res://scripts/campus/study/study_desk_workspace.gd")
const Documents=preload("res://scripts/campus/items/printed_document_store.gd")
const Writer=preload("res://scripts/campus/study/study_pdf_writer.gd")
const Store=preload("res://scripts/campus/study/study_desk_store.gd")

func _initialize() -> void:call_deferred("run")
func check(ok: bool,message: String) -> bool:
 if not ok:push_error("STUDY_DESK_IMPORT FAIL: "+message);quit(1)
 return ok

func import_file(workspace: Control,path: String) -> bool:
 workspace._begin_document(ProjectSettings.globalize_path(path))
 if workspace.import_job.is_empty():return false
 var deadline:=Time.get_ticks_msec()+30000
 while not workspace.import_job.is_empty() and Time.get_ticks_msec()<deadline:
  await create_timer(.02).timeout
 return workspace.import_job.is_empty()

func run() -> void:
 var workspace:=Workspace.new()
 root.add_child(workspace)
 workspace.size=Vector2(1000,600)
 var toolbar:=VBoxContainer.new()
 root.add_child(toolbar)
 workspace.build_toolbar(toolbar)
 var identity: String="study-import-"+Crypto.new().generate_random_bytes(8).hex_encode()
 workspace.open(identity)
 var txt: String="user://study-fixture.txt"
 var pdf: String=ProjectSettings.globalize_path("user://study-fixture.pdf")
 var file:=FileAccess.open(txt,FileAccess.WRITE)
 file.store_string("First section"+String.chr(12)+"Second section")
 file.close()
 if not check(await import_file(workspace,txt),"text import completed"):return
 if not check(workspace.model.items.size()==1,"text creates document card"):return
 var doc: Dictionary=workspace.model.items[0]
 var id: String=doc.id
 var uid: String=doc.state.document_uid
 if not check(doc.page_count==2 and workspace.cards[id].page.document_text=="First section","first text page rendered"):return
 if not check(workspace.turn_page(id,1) and workspace.cards[id].page.document_text=="Second section" and not workspace.turn_page(id,1),"second page and bounds"):return
 var writer:=Writer.new()
 var red:=Image.create(80,100,false,Image.FORMAT_RGB8)
 red.fill(Color.RED)
 var blue:=Image.create(100,80,false,Image.FORMAT_RGB8)
 blue.fill(Color.BLUE)
 if not check(writer.begin(pdf,2) and writer.append_page(red) and writer.append_page(blue) and writer.finish(),"real two-page PDF fixture"):return
 if not check(await import_file(workspace,pdf),"PDF import completed"):return
 if not check(workspace.model.items.size()==2,"PDF creates second document"):return
 var pdf_doc: Dictionary=workspace.model.items[1]
 var pdf_id: String=pdf_doc.id
 if not check(pdf_doc.page_count==2 and workspace.cards[pdf_id].page.document_image!=null,"PDF source decoded"):return
 var page: Image=workspace.cards[pdf_id].page.document_image.get_image()
 if not check(page.get_pixel(page.get_width()/2,page.get_height()/2).r>.9,"first PDF page red"):return
 if not check(workspace.turn_page(pdf_id,1),"second PDF page"):return
 page=workspace.cards[pdf_id].page.document_image.get_image()
 if not check(page.get_pixel(page.get_width()/2,page.get_height()/2).b>.9,"second PDF page blue"):return
 if not check(workspace.store_item(id),"store document"):return
 workspace.close()
 workspace.model.identity=""
 workspace.open(identity)
 if not check(workspace.model.find(id).stored and workspace.restore_item(id) and workspace.cards[id].page.document_text=="Second section","document persistence and page restore"):return
 if not check(Documents.read("study-"+identity,uid).pages==2 and Documents.read("study-other",uid).is_empty(),"import source isolated by profile"):return
 var bad: String="user://study-bad.pdf"
 file=FileAccess.open(bad,FileAccess.WRITE)
 file.store_string("Not a PDF")
 file.close()
 if not check(await import_file(workspace,bad) and workspace.model.items.size()==2,"damaged PDF does not create a card"):return
 while workspace.model.active_count()<Store.MAX_ACTIVE:
  workspace.spawn_item("paper")
 if not check(await import_file(workspace,txt) and workspace.model.items.back().stored and workspace.model.items.back().kind=="document","full desk imports into storage"):return
 workspace.close()
 workspace.queue_free()
 toolbar.queue_free()
 await process_frame
 await process_frame
 print("STUDY_DESK_IMPORT PASS")
 quit()
