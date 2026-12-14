extends SceneTree
const Workspace=preload("res://scripts/campus/study/study_desk_workspace.gd")
const Documents=preload("res://scripts/campus/items/printed_document_store.gd")
const Writer=preload("res://scripts/campus/study/study_pdf_writer.gd")

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> bool:
	if not ok:
		push_error("STUDY_PDF FAIL: "+message)
		quit(1)
	return ok

func run() -> void:
	var output := OS.get_environment("STUDY_PDF_OUTPUT")
	if not check(not output.is_empty(),"isolated output directory"):return
	DirAccess.make_dir_recursive_absolute(output)
	var notebook_pdf := output.path_join("notebook.pdf")
	var document_pdf := output.path_join("document.pdf")
	var guarded_pdf := output.path_join("guarded.pdf")
	var writer := Writer.new()
	var original := FileAccess.open(guarded_pdf,FileAccess.WRITE)
	original.store_string("original")
	original.close()
	if not check(writer.begin(guarded_pdf,2),"open writer"):return
	var tiny := Image.create(20,30,false,Image.FORMAT_RGB8)
	tiny.fill(Color.RED)
	if not check(writer.append_page(tiny) and not writer.finish() and FileAccess.get_file_as_string(guarded_pdf)=="original","partial document does not replace destination"):return
	if not check(writer.begin(guarded_pdf,1) and writer.append_page(tiny) and writer.finish(),"complete document replaces existing destination"):return
	var completed := FileAccess.open(guarded_pdf,FileAccess.READ)
	if not check(completed!=null,"open completed PDF"):return
	var header := completed.get_buffer(8).get_string_from_ascii()
	completed.close()
	if not check(header=="%PDF-1.4","PDF header"):return
	if DisplayServer.get_name()=="headless":
		print("STUDY_PDF_WRITER PASS")
		quit()
		return
	var workspace := Workspace.new()
	root.add_child(workspace)
	workspace.size=Vector2(1000,600)
	var toolbar := VBoxContainer.new()
	root.add_child(toolbar)
	workspace.build_toolbar(toolbar)
	var identity := "study-pdf-"+Crypto.new().generate_random_bytes(8).hex_encode()
	workspace.open(identity)
	var book := workspace.spawn_item("notebook","hybrid",2)
	var sheet: Control=workspace.cards[book.id].page
	sheet.ink.pencil_color=Color.RED
	sheet.ink.pencil_width=24.0
	sheet.ink.current=[Vector2(.15,.2),Vector2(.85,.2)]
	sheet.ink.finish()
	sheet.annotations.items=[{"id":"text","kind":"text","text":"STUDY PDF","position":Vector2(.2,.42),"angle":0.0,"font_size":64,"font":"Sans","color":"141414","box_width":480.0},{"id":"math","kind":"equation","text":"1/2","position":Vector2(.22,.63),"angle":0.0,"font_size":52,"font":"Sans","color":"141414"}]
	if not check(workspace.turn_page(book.id,1),"flush first notebook page"):return
	if not check(workspace.model.set_page_ruling(book.id,"grid"),"hybrid second page ruling"):return
	sheet.ink.pencil_color=Color.BLUE
	sheet.ink.pencil_width=22.0
	sheet.ink.current=[Vector2(.2,.7),Vector2(.8,.7)]
	# This active stroke must be finished by export without navigating away.
	workspace._refresh_export_menu()
	if not check(workspace.export_ids.has(book.id),"export menu includes notebook"):return
	workspace.pending_export=book.id
	await workspace._begin_export(notebook_pdf)
	if not check(FileAccess.file_exists(notebook_pdf) and book.page==1 and book.strokes["1"].size()==1,"export current ink and preserve page selection"):return
	var uid := Crypto.new().generate_random_bytes(16).hex_encode()
	var folder := Documents.folder("study-"+identity,uid)
	DirAccess.make_dir_recursive_absolute(folder)
	var source := Image.create(780,1100,false,Image.FORMAT_RGB8)
	source.fill(Color("f0da67"))
	if not check(source.save_png(folder+"/0000.png")==OK and Documents.commit("study-"+identity,uid,"Source",1,"layout"),"prepare imported page"):return
	var doc := workspace.spawn_item("document","blank",1,{"document_uid":uid})
	workspace._load_page(workspace.cards[doc.id])
	var doc_sheet: Control=workspace.cards[doc.id].page
	doc_sheet.ink.pencil_color=Color.GREEN
	doc_sheet.ink.pencil_width=26.0
	doc_sheet.ink.current=[Vector2(.1,.5),Vector2(.9,.5)]
	doc_sheet.ink.finish()
	if not check(workspace.store_item(doc.id),"store imported document"):return
	workspace._refresh_export_menu()
	if not check(workspace.export_ids.has(doc.id),"stored document is exportable"):return
	workspace.pending_export=doc.id
	await workspace._begin_export(document_pdf)
	if not check(FileAccess.file_exists(document_pdf) and doc.stored,"export stored source and notes without restoring"):return
	var cancel_path := output.path_join("cancelled.pdf")
	workspace.exporter.export_pdf(book,identity,cancel_path)
	workspace.exporter.cancel()
	while workspace.exporter.active:
		await process_frame
	if not check(not FileAccess.file_exists(cancel_path),"cancel discards partial output"):return
	for name in DirAccess.get_files_at(output):
		if not check(not name.ends_with(".tmp"),"no abandoned temporary output"):return
	workspace.close()
	workspace.queue_free()
	toolbar.queue_free()
	await process_frame
	await process_frame
	print("STUDY_PDF PASS")
	quit()
