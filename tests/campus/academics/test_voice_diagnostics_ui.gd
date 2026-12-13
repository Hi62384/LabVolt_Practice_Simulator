extends SceneTree
## Actual diagnostics Window/TextEdit, pointer input and native clipboard.
## Controlled diagnostic values change while the inspected UI stays stable.
const Diagnostics=preload("res://scripts/campus/voice/voice_diagnostics.gd")
class Client extends Node:
	var tts_model:="gpt-realtime-2.1-mini"
	var stt_model:="gpt-4o-mini-transcribe"
	var revision:=0
	func request_diagnostics() -> Dictionary:
		var rows: Array=[]
		for index in 45:rows.append({"request":"fixture-%02d"%index,"state":"ready","duration_ms":index*31,"note":"Controlled diagnostic fixture: a long line exercises horizontal scrolling while the report changes."})
		return {"revision":revision,"evidence":"controlled UI fixture; no provider requests","authorization":"Bearer fixture-not-a-real-credential","recent":rows}
class Game extends Node:
	var host_openai:=Client.new()
	var faculty: Node
var failures: Array[String]=[]
var checks:=0

func _initialize() -> void:run.call_deferred()
func check(value: bool,message: String) -> void:
	checks+=1
	if not value:failures.append(message);push_error(message)
func wait_ms(duration: int) -> void:
	var deadline:=Time.get_ticks_msec()+duration
	while Time.get_ticks_msec()<deadline:await process_frame
func click(panel: Window,control: Button) -> void:
	# The popup is embedded in the root viewport: route real pointer input
	# through the parent, including the popup's client-area translation.
	var point:=Vector2(panel.position)+control.get_global_rect().get_center()
	var motion:=InputEventMouseMotion.new();motion.position=point;motion.global_position=point;root.push_input(motion,true)
	for down in [true,false]:
		var event:=InputEventMouseButton.new();event.position=point;event.global_position=point;event.button_index=MOUSE_BUTTON_LEFT;event.pressed=down
		root.push_input(event,true)
		await process_frame
func capture(name: String) -> void:
	var destination:=OS.get_environment("LABVOLT_STARTUP_CAPTURE")
	if destination.is_empty():return
	await RenderingServer.frame_post_draw
	var picture:=root.get_texture().get_image()
	check(picture!=null and not picture.is_empty() and picture.save_png(destination.path_join(name+".png"))==OK,"The native diagnostics framebuffer can be captured.")

func run() -> void:
	if DisplayServer.get_name()=="headless":
		print("VOICE_DIAGNOSTICS_UI SKIP native display required for clipboard and pointer checks");quit(2);return
	create_timer(15.).timeout.connect(func():push_error("VOICE_DIAGNOSTICS_UI timeout");quit(1))
	root.size=Vector2i(1280,720);root.gui_embed_subwindows=true
	var game:=Game.new();game.add_child(game.host_openai);root.add_child(game)
	var panel:=Diagnostics.new();root.add_child(panel);panel.configure(game)
	for frame in 4:await process_frame
	check(not panel.readout.editable and panel.readout.get_line_count()>100,"The actual read-only diagnostic report has enough rows to scroll.")
	check(not "fixture-not-a-real-credential" in panel.readout.text and not "authorization" in panel.readout.text,"Sensitive fields are removed from the displayed and copied report.")
	panel.readout.grab_focus();panel.readout.set_caret_line(45);panel.readout.set_caret_column(4)
	panel.readout.select(43,4,45,9);panel.readout.scroll_vertical=35.;panel.readout.scroll_horizontal=55
	await process_frame
	var shown:=panel.readout.text
	var selected:=panel.readout.get_selected_text()
	var scroll:=Vector2(panel.readout.scroll_horizontal,panel.readout.scroll_vertical)
	check(not selected.is_empty() and scroll.y>0. and scroll.x>0.,"The real TextEdit has an active selection and nonzero horizontal/vertical scroll.")
	game.host_openai.revision=1
	await wait_ms(650)
	check(panel.readout.text==shown and panel.readout.get_selected_text()==selected,"Automatic refresh cannot replace selected diagnostic text.")
	check(Vector2(panel.readout.scroll_horizontal,panel.readout.scroll_vertical)==scroll,"Selection remains at the same scroll position across automatic refresh ticks.")
	panel.readout.deselect();game.host_openai.revision=2
	await wait_ms(650)
	check(panel.readout.has_focus() and panel.readout.text==shown,"Focused inspection remains stable even without an active selection.")
	panel.readout.release_focus()
	await wait_ms(650)
	var refreshed: Variant=JSON.parse_string(panel.readout.text)
	check(refreshed is Dictionary and refreshed.ai_requests.revision==2,"Automatic refresh resumes after inspection focus is released.")
	check(Vector2(panel.readout.scroll_horizontal,panel.readout.scroll_vertical)==scroll,"An automatic content update preserves both scroll axes.")
	var copied:=panel.readout.text
	panel.readout.select(43,4,45,9)
	await click(panel,panel.copy_button)
	check(DisplayServer.clipboard_get()==copied,"The actual Copy report button writes the entire visible snapshot to the native clipboard.")
	check(not panel.auto_refresh.button_pressed and panel.copy_button.text=="Copied report","Copy visibly freezes the inspected snapshot.")
	game.host_openai.revision=3
	await wait_ms(650)
	check(panel.readout.text==copied and DisplayServer.clipboard_get()==copied,"Later diagnostic updates cannot change the copied report or frozen view.")
	await capture("voice-diagnostics-copied")
	var refresh: Button
	for candidate in panel.find_children("*","Button",true,false):
		if candidate.text=="Refresh now":refresh=candidate;break
	check(is_instance_valid(refresh),"An explicit refresh control is available.")
	if is_instance_valid(refresh):await click(panel,refresh)
	refreshed=JSON.parse_string(panel.readout.text)
	check(refreshed is Dictionary and refreshed.ai_requests.revision==3,"Refresh now updates the report even while automatic refresh is frozen.")
	check(DisplayServer.clipboard_get()==copied,"Refreshing the view never replaces the previously copied report.")
	panel.size=Vector2i(540,400)
	for frame in 3:await process_frame
	var toolbar: Control=panel.copy_button.get_parent()
	for child: Control in toolbar.get_children():check(child.position.x>=0. and child.position.x+child.size.x<=toolbar.size.x+.5,"Diagnostic controls remain accessible at the minimum window width.")
	check(panel.readout.size.y>300. and panel.readout.size.x<=540.,"The minimum window still has a readable, scrollable report area.")
	await capture("voice-diagnostics-minimum")
	var destination:=OS.get_environment("LABVOLT_STARTUP_CAPTURE")
	if not destination.is_empty():
		var file:=FileAccess.open(destination.path_join("voice-diagnostics-ui.json"),FileAccess.WRITE)
		if file!=null:file.store_string(JSON.stringify({"passed":failures.is_empty(),"checks":checks,"display":DisplayServer.get_name(),"source":"actual UI and native clipboard with controlled report values; no live provider","scroll_before":scroll,"copied_characters":copied.length(),"selection_characters":selected.length(),"failures":failures},"  "));file.close()
	panel.queue_free();game.queue_free();await process_frame;await process_frame
	print("VOICE_DIAGNOSTICS_UI ","PASS" if failures.is_empty() else "FAIL")
	quit(0 if failures.is_empty() else 1)
