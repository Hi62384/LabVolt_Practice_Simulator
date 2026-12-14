extends SceneTree
const Store = preload("res://scripts/campus/items/printed_document_store.gd")
const Renderer = preload("res://scripts/campus/computers/CampusPrintRenderer.cs")
const Decor = preload("res://scripts/campus/presentation/decor/printer_room.gd")
const Registry = preload("res://scripts/campus/world/room_registry.gd")
var failures: Array[String]=[]
var checks := 0
var identity := "printer-test-"+Crypto.new().generate_random_bytes(8).hex_encode()
var output_root := "user://printer_test_"+Crypto.new().generate_random_bytes(8).hex_encode()

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool,message: String) -> void:
	checks+=1
	if not condition:
		failures.append(message)
		push_error(message)

func write(path: String,value: String) -> void:
	var file := FileAccess.open(path,FileAccess.WRITE)
	if file==null:
		check(false,"fixture creation")
		return
	file.store_string(value);file.close()

func pdf_stream(content: String) -> String:
	return "<< /Length %d >>\nstream\n%sendstream"%[content.length(),content]

func make_pdf() -> String:
	var objects: Array[String]=[
		"<< /Type /Catalog /Pages 2 0 R >>",
		"<< /Type /Pages /Kids [3 0 R 5 0 R] /Count 2 >>",
		"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 300 420] /Resources << /Font << /F1 7 0 R >> >> /Contents 4 0 R >>",
		pdf_stream("BT /F1 22 Tf 40 300 Td (PAGE ONE) Tj ET\n"),
		"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 420 300] /Resources << /Font << /F1 7 0 R >> >> /Contents 6 0 R >>",
		pdf_stream("BT /F1 22 Tf 40 200 Td (PAGE TWO) Tj ET\n"),
		"<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>"]
	var pdf := "%PDF-1.4\n"
	var offsets: Array[int]=[]
	for i in objects.size():
		offsets.append(pdf.length())
		pdf+="%d 0 obj\n%s\nendobj\n"%[i+1,objects[i]]
	var xref := pdf.length()
	pdf+="xref\n0 %d\n0000000000 65535 f \n"%[objects.size()+1]
	for offset in offsets:pdf+="%010d 00000 n \n"%offset
	pdf+="trailer\n<< /Size %d /Root 1 0 R >>\nstartxref\n%d\n%%%%EOF\n"%[objects.size()+1,xref]
	return pdf

func make_docx(path: String) -> void:
	var zip := ZIPPacker.new()
	check(zip.open(path)==OK,"create DOCX archive")
	var entries := {
		"[Content_Types].xml":'<?xml version="1.0"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/></Types>',
		"_rels/.rels":'<?xml version="1.0"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/></Relationships>',
		"word/document.xml":'<?xml version="1.0" encoding="UTF-8"?><w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:body><w:p><w:r><w:t>First document page</w:t><w:br w:type="page"/><w:t>Second document page</w:t></w:r></w:p><w:sectPr><w:pgSz w:w="12240" w:h="15840"/></w:sectPr></w:body></w:document>'}
	for path_name in entries:
		check(zip.start_file(path_name)==OK,"DOCX entry "+path_name)
		check(zip.write_file(str(entries[path_name]).to_utf8_buffer())==OK,"DOCX content")
		zip.close_file()
	zip.close()

func render(source: String,uid: String) -> Dictionary:
	var worker = Renderer.new()
	check(worker.Begin(ProjectSettings.globalize_path(source),ProjectSettings.globalize_path(Store.folder(identity,uid))),"worker accepts job")
	var deadline := Time.get_ticks_msec()+120000
	while Time.get_ticks_msec()<deadline:
		var result: Dictionary=worker.Poll()
		if result.get("done",false):return result
		await create_timer(.02).timeout
	worker.Cancel()
	check(false,"conversion timed out")
	return {"error":"timeout"}

func run() -> void:
	DirAccess.make_dir_recursive_absolute(output_root)
	var registry := Registry.new()
	check(registry.get_room("printer_room").number=="M214","registered room")
	check(registry.locate(Vector3(0,5,75))=="lecture_north_west","upper room is unchanged")
	check(Store.near_station(registry,Vector3(-5.7,5,103)),"local station valid")
	check(not Store.near_station(registry,Vector3(13,5,103)),"hallway requests invalid")
	check(not Store.near_station(registry,Vector3(-5.7,0,103)),"other floor requests invalid")
	check(not Store.valid_uid("../"+"a".repeat(29)),"path traversal rejected")
	check(not Store.valid_uid("+"+"a".repeat(31)),"signed identifier rejected")
	check(not Store.valid_metadata({"uid":"a".repeat(32),"pages":101}),"page limit enforced")
	check(not Store.valid_metadata({"uid":"a".repeat(32),"pages":"2"}),"wrong type rejected")
	var campus=preload("res://scenes/campus/Campus.tscn").instantiate()
	root.add_child(campus)
	var room := Decor.new();campus.add_child(room)
	check(room.build_geometry(campus),"printer models mounted")
	check(room.printers.size()==3,"three interactable printers")
	for printer in room.printers:
		check(printer.get_meta("role")=="campus_printer" and printer.get_child_count()>10,"detailed interactable model")
		check(Store.near_station(registry,printer.global_position),"model/authority positions agree")
	# Render a real multi-page PDF with a different orientation on its second page.
	var pdf_uid := "a".repeat(32)
	var pdf_path := output_root+"/multipage.pdf";write(pdf_path,make_pdf())
	var result := await render(pdf_path,pdf_uid)
	check(result.get("error","")=="","PDF conversion: "+str(result.get("error","")))
	check(result.get("pages",0)==2 and result.get("mode")=="layout","PDF produces two layout-preserving pages")
	check(Store.commit(identity,pdf_uid,"multipage.pdf",2,"layout"),"commit PDF archive")
	room._present_output(1,identity,Store.read(identity,pdf_uid))
	var printout: MeshInstance3D=room.outputs[1].mesh
	check(is_instance_valid(printout.get_node_or_null("PrintedPageSurface")),"physical output uses rendered document content")
	check(absf(printout.position.y-printout.mesh.size.y*.5-(.285+.035*.5))<.002,"physical output rests on its tray")
	await _capture_native(campus,room)
	var first := Image.load_from_file(Store.page_file(identity,pdf_uid,0))
	var second := Image.load_from_file(Store.page_file(identity,pdf_uid,1))
	check(first!=null and not first.is_empty() and first.get_width()<first.get_height(),"portrait PDF page rendered")
	check(second!=null and not second.is_empty() and second.get_width()>second.get_height(),"landscape PDF page rendered in order")
	check(Store.page_file(identity,pdf_uid,2)=="","page bounds")
	check(Store.read("another-player",pdf_uid).is_empty(),"profile privacy")
	check(not FileAccess.file_exists(Store.folder(identity,pdf_uid)+"/source.pdf"),"original copy not retained")
	var paper := {"printed":true,"guide":true,"document_uid":pdf_uid,"page":1,"strokes":{},"annotations":{}}
	check(Store.remember(identity,paper),"remember paper position")
	check(Store.annotations(identity,pdf_uid).get("page",-1)==1,"recover paper position")
	var viewer=preload("res://scripts/worksheet_page.gd").new()
	viewer.paper=paper;viewer.page=1;viewer.writable=true;viewer.print_profile=identity
	root.add_child(viewer)
	check(is_instance_valid(viewer.ink),"paper supports existing ink layer")
	var textures := 0
	for child in viewer.get_children():
		if child is TextureRect and child.texture!=null:textures+=1
	check(textures==1,"rendered PDF is mounted in paper UI")
	viewer.queue_free()
	var text_uid := "b".repeat(32)
	var text_path := output_root+"/notes.txt";write(text_path,"First section"+String.chr(12)+"Second section")
	result=await render(text_path,text_uid)
	check(result.get("error","")=="" and result.get("pages",0)==2,"text page breaks")
	check(Store.commit(identity,text_uid,"notes.txt",2,"text"),"commit text archive")
	check(FileAccess.get_file_as_string(Store.page_file(identity,text_uid,0)).contains("First section"),"text page 1")
	check(FileAccess.get_file_as_string(Store.page_file(identity,text_uid,1)).contains("Second section"),"text page 2")
	var doc_uid := "c".repeat(32)
	var doc_path := output_root+"/document.docx";make_docx(doc_path)
	result=await render(doc_path,doc_uid)
	check(result.get("error","")=="" and result.get("pages",0)==2,"DOCX two-page conversion: "+str(result.get("error","")))
	check(Store.commit(identity,doc_uid,"document.docx",2,str(result.get("mode",""))),"commit DOCX")
	if result.get("mode")=="text":
		check(FileAccess.get_file_as_string(Store.page_file(identity,doc_uid,0)).contains("First document page"),"DOCX first page text")
		check(FileAccess.get_file_as_string(Store.page_file(identity,doc_uid,1)).contains("Second document page"),"DOCX second page text")
	var bad_uid := "d".repeat(32)
	var bad_path := output_root+"/broken.pdf";write(bad_path,"not a PDF")
	result=await render(bad_path,bad_uid)
	check(not str(result.get("error","")).is_empty(),"broken PDF reports error")
	check(not DirAccess.dir_exists_absolute(Store.folder(identity,bad_uid)),"no partial printout committed")
	var unsupported := output_root+"/unknown.bin";write(unsupported,"not printable")
	result=await render(unsupported,"e".repeat(32))
	check(not str(result.get("error","")).is_empty(),"unsupported file reports error")
	check(Store.list_documents(identity).size()==3,"archive contains only successful jobs")
	campus.queue_free()
	print("PRINTER_TESTS checks=",checks," failures=",failures.size())
	await process_frame
	quit(0 if failures.is_empty() else 1)

func _capture_native(campus: Node3D,room: Node3D) -> void:
	var output:=OS.get_environment("COLLECTED_VISUAL_DIR")
	if output.is_empty() or DisplayServer.get_name()=="headless":return
	DirAccess.make_dir_recursive_absolute(output)
	var camera:=Camera3D.new()
	campus.add_child(camera)
	campus.set_viewer_position(room.global_position+Vector3(0,1.4,0))
	campus.request_room("printer_room")
	for i in 30:
		campus.streamer.advance(0)
		if room.visible:break
		await process_frame
	check(room.visible and room.printers[1].is_visible_in_tree(),"printer room streamed before capture")
	camera.global_position=room.global_position+Vector3(7.8,2.05,0.0)
	camera.look_at(room.global_position+Vector3(-5.5,1.35,0),Vector3.UP)
	camera.fov=76.0
	var environment:=Environment.new()
	environment.background_mode=Environment.BG_COLOR
	environment.background_color=Color("b8ccd8")
	environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color=Color.WHITE
	environment.ambient_light_energy=.8
	camera.environment=environment
	camera.make_current()
	for frame in 4:await process_frame
	await RenderingServer.frame_post_draw
	var image:=root.get_texture().get_image()
	check(image!=null and not image.is_empty() and image.save_png(output.path_join("printer-room.png"))==OK,"Native printer-room screenshot")
	var palette: Dictionary={}
	for y in range(0,image.get_height(),8):
		for x in range(0,image.get_width(),8):
			var color:=image.get_pixel(x,y)
			palette[Vector3i(int(color.r*31),int(color.g*31),int(color.b*31))]=true
	check(palette.size()>40,"Printer screenshot contains actual scene detail, not a blank shell")
	await create_timer(1.0).timeout
	var machine: Node3D=room.printers[1]
	camera.global_position=machine.global_position+Vector3(1.22,1.05,.32)
	camera.look_at(machine.global_position+Vector3(.37,.29,0),Vector3.UP)
	camera.fov=56.0
	for frame in 4:await process_frame
	await RenderingServer.frame_post_draw
	var closeup:=root.get_texture().get_image()
	check(closeup!=null and not closeup.is_empty() and closeup.save_png(output.path_join("printer-output.png"))==OK,"Native printed-document close-up")
	camera.queue_free()
