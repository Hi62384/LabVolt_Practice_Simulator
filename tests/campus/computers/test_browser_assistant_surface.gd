extends SceneTree
class FakeAssistant extends Node:
 signal reply_received(request_id: int,result: Dictionary)
 var payload: Dictionary={}
 func ask(value: Dictionary) -> void:payload=value
class FakeGame extends Node:
 var browser_assistant: Node
var failures: Array[String]=[]
func _initialize() -> void:call_deferred("_run")
func _run() -> void:
 var game:=FakeGame.new();root.add_child(game)
 game.browser_assistant=FakeAssistant.new();game.add_child(game.browser_assistant)
 var surface:=preload("res://scripts/campus/computers/browser_surface.gd").new();surface.game=game;root.add_child(surface)
 surface.size=Vector2(900,650)
 surface.configure("computer","fixture","lease",[])
 if not surface.renderer_available():failures.append("Browser renderer unavailable");_finish(surface);return
 var browser: Variant=surface._browser()
 browser.load_data_uri("<html><head><title>Assistant Fixture</title></head><body><h1>Visible lesson</h1><input type='text' aria-label='Search topic'><script>document.querySelector('input').addEventListener('input',()=>document.title='filled:'+document.querySelector('input').value)</script></body></html>","text/html")
 var deadline:=Time.get_ticks_msec()+8000
 while browser.get_title()!="Assistant Fixture" and Time.get_ticks_msec()<deadline:await process_frame
 if browser.get_title()!="Assistant Fixture":failures.append("Fixture did not load");_finish(surface);return
 for i in 20:await process_frame
 surface._assistant_set_open(true)
 if not surface.assistant_panel.visible or surface.assistant_panel.get_parent()!=surface.assistant_split:failures.append("Assistant is not in the right-hand split")
 surface._assistant_request_page("What is visible?",PackedByteArray())
 deadline=Time.get_ticks_msec()+5000
 while game.browser_assistant.payload.is_empty() and Time.get_ticks_msec()<deadline:await process_frame
 var payload: Dictionary=game.browser_assistant.payload
 if payload.is_empty():failures.append("Page bridge did not report context")
 else:
  var view: Dictionary=payload.get("page",{})
  if not str(view.get("text","")).contains("Visible lesson") or view.get("targets",[]).size()!=1:failures.append("Visible page context or safe target missing")
  surface._assistant_reply(int(payload.request_id),{"answer":"This page has a lesson.","action":{"kind":"fill","index":0,"value":"voltage"},"files":[{"name":"lesson.txt","text":"Voltage"}]})
  if not surface.assistant_action_button.visible:failures.append("Suggested page action was not offered for confirmation")
  else:
   surface._assistant_apply_action()
   deadline=Time.get_ticks_msec()+3000
   while browser.get_title()!="filled:voltage" and Time.get_ticks_msec()<deadline:await process_frame
   if browser.get_title()!="filled:voltage":failures.append("Confirmed form fill did not reach the page")
  var chat_id: String=surface.assistant_chat_id
  var messages: Array=surface.assistant_chats.chats[chat_id].messages
  if messages.size()!=2 or messages[1].get("files",[]).size()!=1:failures.append("Chat turns or generated file were not retained")
  var download_buttons: Array=surface.assistant_messages.find_children("*","Button",true,false)
  if not download_buttons.any(func(button):return str(button.tooltip_text)=="Download lesson.txt"):failures.append("Generated attachment has no inline download control")
  surface.assistant_page_context.button_pressed=false
  game.browser_assistant.payload.clear()
  surface._assistant_request_page("What was my question?",PackedByteArray())
  var previous: Array=game.browser_assistant.payload.get("history",[])
  if previous.size()!=2 or not str(previous[0].text).contains("What is visible?"):failures.append("Follow-up omitted history")
  surface._assistant_reply(int(game.browser_assistant.payload.get("request_id",0)),{"answer":"You asked what is visible."})
  surface._assistant_new_chat()
  if surface.assistant_chat_id==chat_id or not surface.assistant_chats.chats[surface.assistant_chat_id].messages.is_empty():failures.append("New chat inherited another chat")
  surface._assistant_set_open(false)
  if surface.assistant_panel.visible:failures.append("Assistant drawer did not close")
 _finish(surface)
func _finish(surface: Node) -> void:
 surface.close_session()
 for failure in failures:push_error(failure)
 print("BROWSER_ASSISTANT_SURFACE ","PASS" if failures.is_empty() else "FAIL (%d)"%failures.size())
 quit(0 if failures.is_empty() else 1)
