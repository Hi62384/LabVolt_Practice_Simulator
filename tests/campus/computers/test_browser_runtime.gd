extends SceneTree

var failures: Array[String]=[]
var loaded:=false

func _initialize() -> void:
 call_deferred("_run")

func _run() -> void:
 var surface:=preload("res://scripts/campus/computers/browser_surface.gd").new()
 root.add_child(surface)
 surface.size=Vector2(900,600)
 surface.configure("computer","fixture","lease",[{"kind":"virtual_file","name":"notes.txt","bytes":5}])
 surface.attachment_loader=func(_kind,_id,_lease,_item):return "hello".to_utf8_buffer()
 if not surface.renderer_available():
  var cef_classes: Array=[]
  for name in ClassDB.get_class_list():
   if str(name).to_lower().contains("cef"):cef_classes.append(name)
  print("BROWSER_DIAGNOSTIC classes=",cef_classes," status=",surface.status.text)
  failures.append("gdCEF renderer did not initialize or create a tab")
  _finish(surface)
  return
 var browser: Variant=surface.tabs[0].browser
 browser.connect("on_page_loaded",func(_view,_http_code):loaded=true)
 browser.load_data_uri("<html><head><title>LabVolt Browser Fixture</title></head><body><input id='key-test' autofocus style='position:absolute;left:10px;top:10px;width:300px;height:30px'><h1 style='margin-top:60px'>Browser paint</h1><input type='file'></body></html>","text/html")
 var deadline:=Time.get_ticks_msec()+12000
 while (not loaded or browser.get_title()!="LabVolt Browser Fixture") and Time.get_ticks_msec()<deadline:await process_frame
 if browser.get_title()!="LabVolt Browser Fixture":failures.append("Local HTML title did not load")
 if browser.get_texture()==null:failures.append("Browser texture was not created")
 if loaded:
  await create_timer(.3).timeout
  await _check_context_inspector(surface,browser)
  var click:=InputEventMouseButton.new()
  click.position=Vector2(40,22)
  click.button_index=MOUSE_BUTTON_LEFT
  click.pressed=true
  surface._forward(browser,surface.tabs[0].surface,click)
  click.pressed=false
  surface._forward(browser,surface.tabs[0].surface,click)
  browser.execute_javascript("document.querySelector('#key-test').focus();")
  await create_timer(.2).timeout
  for glyph in "hello world! É":
   var key:=InputEventKey.new()
   key.unicode=glyph.unicode_at(0)
   key.keycode=glyph.to_upper().unicode_at(0)
   key.shift_pressed=glyph in ["!","É"]
   key.pressed=true
   surface._forward(browser,surface.tabs[0].surface,key)
   var release:=key.duplicate() as InputEventKey
   release.pressed=false
   surface._forward(browser,surface.tabs[0].surface,release)
  await create_timer(.3).timeout
  browser.execute_javascript("document.title='typed:'+document.activeElement.id+':'+document.hasFocus()+':'+document.querySelector('#key-test').value;")
  if not await _wait_title(browser,"typed:key-test:true:hello world! É",5000):failures.append("Chromium typed an incorrect case, character or symbol: "+str(browser.get_title()))
 if loaded:
  for i in 10:await process_frame
  browser.execute_javascript("document.querySelector('input[type=file]').click();")
  if not await _select_upload(surface):failures.append("Website file selection did not open the in-game picker")
  browser.execute_javascript("document.title='upload:'+document.querySelector('input[type=file]').files[0]?.name+':'+document.querySelector('input[type=file]').files[0]?.size;")
  var upload_deadline:=Time.get_ticks_msec()+5000
  while not str(browser.get_title()).begins_with("upload:") and Time.get_ticks_msec()<upload_deadline:await process_frame
  if browser.get_title()!="upload:notes.txt:5":failures.append("Virtual document was not attached to the HTML file input")
 await _check_context_save_and_scroll(surface,browser)
 if OS.get_environment("LABVOLT_BROWSER_TEST_HTTPS")=="1":
  browser.load_url("https://example.com/")
  if not await _wait_title(browser,"Example Domain",12000):failures.append("Public HTTPS page did not load")
 var base:=OS.get_environment("LABVOLT_BROWSER_FIXTURE_URL")
 if not base.is_empty():
  var virtual_downloads:={}
  surface.virtual_download_save=func(filename: String,contents: PackedByteArray):virtual_downloads[filename]=contents
  for fixture in ["/notes.txt","/manual.pdf","/invalid.png"]:
   surface.address.text=base+fixture
   surface._download_address()
   var download_deadline:=Time.get_ticks_msec()+5000
   while is_instance_valid(surface.download_request) and Time.get_ticks_msec()<download_deadline:await process_frame
   if is_instance_valid(surface.download_dialog):
    surface.download_dialog.confirmed.emit()
    await process_frame
  if virtual_downloads.size()!=2 or virtual_downloads.get("notes.txt",PackedByteArray()).get_string_from_utf8()!="Campus lab notes" or not virtual_downloads.has("manual.pdf"):
   failures.append("Browser did not save validated virtual downloads or reject invalid images")
  surface.address.text=base+"/login"
  surface._navigate()
  if not await _wait_title(browser,"LOGIN",8000):failures.append("HTTP login page did not load")
  else:
   if OS.get_environment("LABVOLT_BROWSER_TEST_HTTPS")=="1":
    if not await _wait_history(browser,-1,3000):failures.append("Back navigation was unavailable")
    else:
     surface._history(-1)
     if not await _wait_title(browser,"Example Domain",8000):failures.append("Back navigation did not restore the HTTPS page")
     if not await _wait_history(browser,1,3000):failures.append("Forward navigation was unavailable")
     surface._history(1)
     if not await _wait_title(browser,"LOGIN",8000):failures.append("Forward navigation did not restore the login page")
   for i in 20:await process_frame
   var down:=InputEventMouseButton.new();down.position=Vector2(50,40);down.button_index=MOUSE_BUTTON_LEFT;down.pressed=true
   var up:=InputEventMouseButton.new();up.position=down.position;up.button_index=MOUSE_BUTTON_LEFT;up.pressed=false
   surface._forward(browser,surface.tabs[0].surface,down)
   surface._forward(browser,surface.tabs[0].surface,up)
   if not await _wait_title(browser,"SIGNED_IN",8000):failures.append("Form login and session cookie failed")
   else:
    await create_timer(.2).timeout
    surface._forward(browser,surface.tabs[0].surface,down)
    surface._forward(browser,surface.tabs[0].surface,up)
    var page_deadline:=Time.get_ticks_msec()+10000
    while not is_instance_valid(surface.download_dialog) and Time.get_ticks_msec()<page_deadline:await process_frame
    if not is_instance_valid(surface.download_dialog) or virtual_downloads.has("lecture.pdf"):
     failures.append("Authenticated website download did not request explicit virtual save approval")
    else:
     surface.download_dialog.confirmed.emit()
     if virtual_downloads.get("lecture.pdf",PackedByteArray()).size()!=16509:
      failures.append("Chunked website download failed to preserve the file bytes")
  surface._add_tab()
  var second: Variant=surface._browser()
  second.load_url(base+"/private")
  if not await _wait_title(second,"SIGNED_IN",8000):failures.append("Tabs on one device did not share login")
  surface._close_tab()
 surface.close_session()
 await create_timer(.3).timeout
 surface.configure("phone","phone-fixture","phone-lease",[{"kind":"virtual_file","name":"reject.txt","bytes":3},{"kind":"photo","name":"image.jpg","bytes":3}])
 if surface.candidates.size()!=1 or str(surface.candidates[0].get("kind",""))!="photo":failures.append("Phone chooser accepted a non-photo attachment")
 if not surface.renderer_available():failures.append("Browser did not reopen after closing a device session")
 var photo_browser: Variant=surface._browser()
 photo_browser.load_data_uri("<html><title>PHOTO</title><input type='file' accept='image/*'></html>","text/html")
 if not await _wait_title(photo_browser,"PHOTO",8000):failures.append("Phone browser did not load an upload page")
 else:
  for i in 20:await process_frame
  surface.attachment_loader=func(_kind,_id,_lease,_item):return PackedByteArray([1,2,3])
  photo_browser.execute_javascript("document.querySelector('input').click();")
  if not await _select_upload(surface):failures.append("Website photo selection did not open the in-game picker")
  photo_browser.execute_javascript("document.title='photo:'+document.querySelector('input').files[0]?.name+':'+document.querySelector('input').files[0]?.type;")
  if not await _wait_title(photo_browser,"photo:image.jpg:image/jpeg",5000):failures.append("Phone photo was not attached with an image MIME type")
 photo_browser.load_data_uri("<html><title>IFRAME</title><iframe style='position:absolute;left:0;top:0;border:0;width:200px;height:100px' srcdoc=\"<input type='file' style='position:absolute;left:0;top:0;width:180px;height:80px'>\"></iframe></html>","text/html")
 if not await _wait_title(photo_browser,"IFRAME",8000):failures.append("Embedded file-input page did not load")
 else:
  for i in 20:await process_frame
  var blocked_before: int=photo_browser.blocked_file_dialogs()
  var iframe_down:=InputEventMouseButton.new();iframe_down.position=Vector2(50,40);iframe_down.button_index=MOUSE_BUTTON_LEFT;iframe_down.pressed=true
  var iframe_up:=InputEventMouseButton.new();iframe_up.position=iframe_down.position;iframe_up.button_index=MOUSE_BUTTON_LEFT;iframe_up.pressed=false
  surface._forward(photo_browser,surface.tabs[0].surface,iframe_down)
  surface._forward(photo_browser,surface.tabs[0].surface,iframe_up)
  var dialog_deadline:=Time.get_ticks_msec()+3000
  while photo_browser.blocked_file_dialogs()==blocked_before and Time.get_ticks_msec()<dialog_deadline:await process_frame
  if photo_browser.blocked_file_dialogs()==blocked_before:failures.append("An iframe file input did not reach the native host-picker guard")
 if not base.is_empty():
  var phone_browser: Variant=surface._browser()
  phone_browser.load_url(base+"/private")
  if not await _wait_title(phone_browser,"SIGNED_OUT",8000):failures.append("A new device inherited the previous device's login cookie")
 await _check_study_browser(surface)
 _finish(surface)

func _check_study_browser(surface: Control) -> void:
 surface.close_session()
 surface.position=Vector2(44,37)
 surface.scale=Vector2(.74,.74)
 surface.configure("study","study-fixture","",[])
 if not surface.renderer_available():
  failures.append("Study browser did not mount")
  return
 var browser: Variant=surface._browser()
 browser.load_data_uri("<html><title>Study Input</title><input id='question' style='position:absolute;left:10px;top:10px;width:210px;height:25px'><input id='upload' type='file' style='position:absolute;left:10px;top:65px;width:210px;height:25px'></html>","text/html")
 if not await _wait_title(browser,"Study Input",8000):
  failures.append("Study browser page did not load")
  return
 await create_timer(.2).timeout
 var page: TextureRect=surface.tabs[0].surface
 _push_study_click(page,Vector2(44,20))
 var key:=InputEventKey.new()
 key.keycode=KEY_V;key.physical_keycode=KEY_V;key.unicode=118;key.pressed=true
 root.push_input(key,true)
 key.pressed=false
 root.push_input(key,true)
 await create_timer(.25).timeout
 browser.execute_javascript("document.title='study-key:'+document.getElementById('question').value")
 if not await _wait_title(browser,"study-key:v",4000):
  failures.append("Scaled study browser did not receive root viewport click and keyboard input: "+str(browser.get_title()))
 surface.set_process(false)
 _push_study_click(page,Vector2(50,76))
 var token: String=surface.tabs[0].get("upload_token","")
 var prefix:="__LVUP__"+token+"|"
 var until:=Time.get_ticks_msec()+4000
 while not str(browser.get_title()).begins_with(prefix) and Time.get_ticks_msec()<until:
  await process_frame
 var fields:=str(browser.get_title()).trim_prefix(prefix).split("|",true,1)
 if token.is_empty() or fields.size()!=2 or not fields[0].is_valid_int():
  failures.append("Study browser file input did not request a local selection")
 else:
  var path:="user://study-browser-upload.txt"
  var file:=FileAccess.open(path,FileAccess.WRITE)
  file.store_string("study fixture")
  file.close()
  var context:={"session":surface.session_key,"url":str(browser.get_url()),"document":surface.tabs[0].upload_document,"ticket":fields[0]}
  surface._supply_local_upload(browser,context,PackedStringArray([ProjectSettings.globalize_path(path)]))
  await create_timer(.2).timeout
  browser.execute_javascript("document.title='study-upload:'+document.getElementById('upload').files[0]?.name+':'+document.getElementById('upload').files[0]?.size")
  if not await _wait_title(browser,"study-upload:study-browser-upload.txt:13",4000):
   failures.append("Study browser did not attach the selected local file")
  DirAccess.remove_absolute(path)
 surface.set_process(true)

func _push_study_click(page: TextureRect,local: Vector2) -> void:
 var point:=page.get_global_transform_with_canvas()*local
 var motion:=InputEventMouseMotion.new()
 motion.position=point;motion.global_position=point
 root.push_input(motion,true)
 var event:=InputEventMouseButton.new()
 event.position=point;event.global_position=point
 event.button_index=MOUSE_BUTTON_LEFT;event.pressed=true
 root.push_input(event,true)
 var release:=event.duplicate() as InputEventMouseButton
 release.pressed=false
 root.push_input(release,true)

func _select_upload(surface: Control) -> bool:
 var deadline:=Time.get_ticks_msec()+5000
 while not is_instance_valid(surface.upload_picker) and Time.get_ticks_msec()<deadline:await process_frame
 if not is_instance_valid(surface.upload_picker):return false
 var list:=surface.upload_picker.find_children("*","ItemList",true,false)[0] as ItemList
 if list.item_count<1:return false
 list.select(0)
 surface.upload_picker.confirmed.emit()
 await create_timer(.2).timeout
 return true

func _check_context_inspector(surface: Control,browser: Variant) -> void:
 var click:=InputEventMouseButton.new()
 click.position=Vector2(40,22)
 click.button_index=MOUSE_BUTTON_RIGHT
 surface._forward(browser,surface.tabs[0].surface,click)
 var menu: PopupMenu
 var menu_deadline:=Time.get_ticks_msec()+2500
 while menu==null and Time.get_ticks_msec()<menu_deadline:
  for child in surface.get_children():
   if child is PopupMenu and child.visible:menu=child
  if menu==null:await process_frame
 if menu==null:
  failures.append("Right-click did not open the browser menu")
  return
 menu.id_pressed.emit(4)
 menu.hide()
 var deadline:=Time.get_ticks_msec()+3500
 while Time.get_ticks_msec()<deadline:
  if surface.inspector.visible and surface.element_details.text.contains("<input"):
   surface.inspector.hide()
   return
  await process_frame
 failures.append("Inspect element did not report the clicked input")

func _check_context_save_and_scroll(surface: Control,browser: Variant) -> void:
 browser.load_data_uri("<html><head><title>Save fixture</title></head><body style='min-height:2500px'><img style='position:fixed;left:0;top:0;width:160px;height:140px' src='data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+aX1sAAAAASUVORK5CYII='></body></html>","text/html")
 if not await _wait_title(browser,"Save fixture",4000):
  failures.append("Save fixture did not load")
  return
 await create_timer(.3).timeout
 var saved:={}
 surface.virtual_download_save=func(name: String,data: PackedByteArray):saved[name]=data
 var click:=InputEventMouseButton.new()
 click.position=Vector2(40,22)
 click.button_index=MOUSE_BUTTON_RIGHT
 surface._forward(browser,surface.tabs[0].surface,click)
 var menu: PopupMenu
 var deadline:=Time.get_ticks_msec()+2500
 while menu==null and Time.get_ticks_msec()<deadline:
  for child in surface.get_children():
   if child is PopupMenu and child.visible:menu=child
  if menu==null:await process_frame
 if menu==null or menu.get_item_index(9)<0:
  failures.append("Image right-click did not expose Save image as")
 else:
  menu.id_pressed.emit(9)
  menu.hide()
  if not is_instance_valid(surface.download_dialog):
   failures.append("Save image as did not open the filename dialog")
  else:
   for child in surface.download_dialog.find_children("*","LineEdit",true,false):child.text="test_image.png"
   surface.download_dialog.confirmed.emit()
   if not saved.has("test_image.png"):failures.append("Image did not save under the chosen name")
 await process_frame
 surface._save_page_pdf(browser)
 deadline=Time.get_ticks_msec()+7000
 while not is_instance_valid(surface.download_dialog) and Time.get_ticks_msec()<deadline:await process_frame
 if not is_instance_valid(surface.download_dialog):
  failures.append("Page PDF did not reach Save As")
 else:
  for child in surface.download_dialog.find_children("*","LineEdit",true,false):child.text="test_page.pdf"
  surface.download_dialog.confirmed.emit()
  if not saved.get("test_page.pdf",PackedByteArray()).slice(0,5)=="%PDF-".to_ascii_buffer():
   failures.append("Page PDF did not save as a valid PDF")
 await process_frame
 var wheel:=InputEventMouseButton.new()
 wheel.button_index=MOUSE_BUTTON_WHEEL_DOWN
 wheel.position=Vector2(200,110)
 wheel.factor=1.0
 wheel.pressed=true
 surface._forward(browser,surface.tabs[0].surface,wheel)
 await create_timer(.3).timeout
 browser.execute_javascript("document.title=scrollY >= 40 ? 'wheel-ok' : 'wheel-slow'; window.scrollTo(0,0);")
 if not await _wait_title(browser,"wheel-ok",2000):failures.append("One wheel step scrolled fewer than 40 browser pixels")
 surface.virtual_download_save=Callable()

func _wait_title(browser: Variant,title: String,timeout_ms: int) -> bool:
 var deadline:=Time.get_ticks_msec()+timeout_ms
 while is_instance_valid(browser) and browser.get_title()!=title and Time.get_ticks_msec()<deadline:await process_frame
 return is_instance_valid(browser) and browser.get_title()==title

func _wait_history(browser: Variant,direction: int,timeout_ms: int) -> bool:
 var deadline:=Time.get_ticks_msec()+timeout_ms
 while is_instance_valid(browser) and not (browser.has_previous_page() if direction<0 else browser.has_next_page()) and Time.get_ticks_msec()<deadline:await process_frame
 return is_instance_valid(browser) and (browser.has_previous_page() if direction<0 else browser.has_next_page())

func _finish(surface: Node) -> void:
 surface.close_session()
 for failure in failures:push_error(failure)
 print("BROWSER_RUNTIME ","PASS" if failures.is_empty() else "FAIL (%d)"%failures.size())
 quit(0 if failures.is_empty() else 1)
