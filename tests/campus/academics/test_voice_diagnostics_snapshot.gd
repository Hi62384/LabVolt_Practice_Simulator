extends SceneTree
const Diagnostics=preload("res://scripts/campus/voice/voice_diagnostics.gd")

func _initialize() -> void:run.call_deferred()

func run() -> void:
 root.size=Vector2i(1280,720)
 var window:=Diagnostics.new();root.add_child(window);window.configure(null)
 assert(not window.auto_refresh.button_pressed,"Diagnostics should default to a frozen snapshot.")
 var lines: Array[String]=[]
 for index in 80:lines.append("Line %d"%index)
 var snapshot:="\n".join(lines)
 window._set_snapshot(snapshot)
 window.readout.set_caret_line(35,false);window.readout.set_caret_column(3,false)
 window.readout.select(34,0,35,3)
 window.auto_refresh.button_pressed=true
 window._process(2.0)
 assert(window.readout.text==snapshot and window.readout.has_selection(),"Live refresh cannot interfere with selection.")
 window.readout.deselect()
 window._set_snapshot(snapshot+"\nLast")
 assert(window.readout.get_caret_line()==35 and window.readout.get_caret_column()==3)
 var clean:=Diagnostics.redact_report('{"error":"credential sk-proj-123456789012345678"}')
 assert("sk-proj-" not in clean and JSON.parse_string(clean) is Dictionary)
 var buttons:=window.find_children("*","Button",true,false)
 assert(buttons.any(func(button):return button.text=="Copy report"))
 assert(buttons.any(func(button):return button.text=="Save JSON"))
 window.queue_free();await process_frame
 print("VOICE_DIAGNOSTICS_SNAPSHOT PASS")
 quit()
