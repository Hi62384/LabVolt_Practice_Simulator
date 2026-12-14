extends Node
## Render the same canonical sheet used on the desk, not a screenshot of the
## scaled UI. Each page is rendered individually in an isolated viewport.
const Page = preload("res://scripts/campus/study/study_desk_page.gd")
const Store = preload("res://scripts/campus/study/study_desk_store.gd")
const Documents = preload("res://scripts/campus/items/printed_document_store.gd")
const Writer = preload("res://scripts/campus/study/study_pdf_writer.gd")
var active := false
var _cancelled := false
var _writer := Writer.new()
var _viewport: SubViewport

func export_pdf(item: Dictionary, identity: String, destination: String) -> String:
	if active:
		return "Another export is in progress."
	if DisplayServer.get_name()=="headless":
		return "PDF export requires a rendered game window."
	if identity.is_empty() or not Store.valid([item]) or item.kind not in ["paper","notebook","document"]:
		return "No valid study document selected."
	var snapshot := item.duplicate(true)
	var folder := ""
	var extension := ""
	if snapshot.kind=="document":
		var uid := str(snapshot.state.document_uid)
		var metadata := Documents.read("study-"+identity,uid)
		if metadata.is_empty() or int(metadata.pages)!=int(snapshot.page_count):
			return "Imported source pages are missing."
		folder=Documents.folder("study-"+identity,uid)
		extension=".txt" if metadata.mode=="text" else ".png"
	if not _writer.begin(destination,int(snapshot.page_count)):
		_writer.abort()
		return "Could not open the PDF destination."
	active=true
	_cancelled=false
	_viewport=SubViewport.new()
	_viewport.size=Vector2i(Page.DIMENSIONS)
	_viewport.disable_3d=true
	_viewport.gui_disable_input=true
	_viewport.render_target_update_mode=SubViewport.UPDATE_DISABLED
	add_child(_viewport)
	var sheet := Page.new()
	_viewport.add_child(sheet)
	sheet.set_tool("answer",Color.BLACK,2.0)
	for index in range(int(snapshot.page_count)):
		if _cancelled:
			return _end("Export cancelled.")
		var key := str(index)
		var ruling := str(snapshot.page_rulings.get(key,"lined")) if snapshot.ruling=="hybrid" else str(snapshot.ruling)
		sheet.load_page(ruling,snapshot.strokes.get(key,[]),snapshot.annotations.get(key,[]))
		if not folder.is_empty():
			var source := folder+"/%04d"%index+extension
			if not FileAccess.file_exists(source):
				return _end("An imported source page is missing.")
			sheet.load_document(source)
			if extension==".png" and sheet.document_image==null:
				return _end("An imported source image could not be decoded.")
		_viewport.render_target_update_mode=SubViewport.UPDATE_ONCE
		await get_tree().process_frame
		if _cancelled:
			return _end("Export cancelled.")
		await RenderingServer.frame_post_draw
		if _cancelled:
			return _end("Export cancelled.")
		var image := _viewport.get_texture().get_image()
		if image==null or image.is_empty() or image.get_size()!=Vector2i(Page.DIMENSIONS):
			return _end("Could not render a study page.")
		if not _writer.append_page(image):
			return _end("Could not write a study page.")
	if not _writer.finish():
		return _end("Could not save the PDF. Check the destination and permissions.")
	return _end("")

func cancel() -> void:
	if active:
		_cancelled=true
		_writer.abort()

func _end(error: String) -> String:
	_writer.abort()
	if is_instance_valid(_viewport):
		_viewport.queue_free()
	_viewport=null
	active=false
	return error

func _exit_tree() -> void:
	cancel()
