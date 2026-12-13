extends Control
var answer_controls := {}
signal answer_changed(key: String,value: String)
signal stroke_added(stroke: Dictionary)
var paper: Dictionary
var page := 0
var writable := false
var print_profile := ""
var ink: Control
var body: VBoxContainer
var ruling_background: Panel
var page_ruling := "blank"
var ruling_spacing := 24
const PAPER_SIZE := Vector2(780,1100)
const INK := Color("263743")
const Equipment = preload("res://scripts/campus/items/equipment_configuration.gd")

func sync_notebook_ruling(source: Dictionary) -> void:
	if not source.get("notebook",false) or not is_instance_valid(ruling_background):return
	var next_ruling := Equipment.notebook_page_ruling(source,page)
	if next_ruling==page_ruling:return
	page_ruling=next_ruling
	ruling_background.queue_redraw()

func _draw_notebook_ruling() -> void:
	if page_ruling!="blank":_draw_ruling(ruling_background,page_ruling,ruling_spacing)

func _draw_ruling(canvas: Control, ruling: String, spacing: int) -> void:
	var tint := Color("a2b6bf")
	var area := Rect2(46,146,canvas.size.x-92,canvas.size.y-206)
	var end := area.end
	for y in range(int(area.position.y),int(end.y),spacing):
		if ruling=="dotted":
			for x in range(int(area.position.x),int(end.x),spacing):
				canvas.draw_circle(Vector2(x,y),1.3,tint)
		else:
			canvas.draw_line(Vector2(area.position.x,y),Vector2(end.x,y),tint)
	if ruling=="grid":
		for x in range(int(area.position.x),int(end.x),spacing):
			canvas.draw_line(Vector2(x,area.position.y),Vector2(x,end.y),tint)

static func fit_printed_content(content: MarginContainer, column: VBoxContainer, sheet_height: float) -> void:
	var required := column.get_combined_minimum_size().y + content.get_theme_constant("margin_top") + content.get_theme_constant("margin_bottom")
	content.pivot_offset = Vector2(content.size.x * .5, 0.0)
	content.scale = Vector2.ONE * minf(1.0, sheet_height / maxf(1.0, required))

func _fit_body(sheet_height: float) -> void:
	if not is_instance_valid(body) or not is_inside_tree():return
	fit_printed_content(body.get_parent() as MarginContainer,body,sheet_height)

func _ready() -> void:
	if paper.get("printed",false):
		_build_printed_page()
		return
	var configuration: Dictionary=paper.get("notebook_configuration",{})
	var sheet_size: Vector2=Equipment.value(Equipment.NOTEBOOK,configuration,"hardware","size",PAPER_SIZE)
	if Equipment.value(Equipment.NOTEBOOK,configuration,"hardware","orientation",false):
		sheet_size=Vector2(sheet_size.y,sheet_size.x)
	custom_minimum_size=sheet_size;size=sheet_size
	var paper_theme := Theme.new();paper_theme.default_font_size=18
	for type in ["Label","LineEdit","TextEdit","OptionButton","Button"]:paper_theme.set_color("font_color",type,INK)
	for type in ["LineEdit","TextEdit","OptionButton"]:
		for state in ["normal","focus","hover","pressed","disabled","read_only"]:
			var box := StyleBoxFlat.new()
			box.bg_color=Color("e3e9e7") if state in ["disabled","read_only"] else Color("eef3f4")
			box.border_color=Color("29746e") if state=="focus" else Color("899ba5")
			box.set_border_width_all(2 if state=="focus" else 1)
			box.set_corner_radius_all(4)
			box.set_content_margin_all(8)
			paper_theme.set_stylebox(state,type,box)
		paper_theme.set_color("font_disabled_color",type,Color("52636a"));paper_theme.set_color("font_uneditable_color",type,INK)
	for control_type in ["LineEdit","TextEdit","OptionButton","Button"]:
		for state in ["font_color","font_hover_color","font_pressed_color","font_focus_color","font_hover_pressed_color","font_selected_color","font_uneditable_color"]:paper_theme.set_color(state,control_type,INK)
		paper_theme.set_color("font_placeholder_color",control_type,Color("566773"))
		paper_theme.set_color("font_disabled_color",control_type,Color("52636a"))
	theme=paper_theme
	var background := Panel.new();background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);background.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new();style.bg_color=Color(Equipment.value(Equipment.NOTEBOOK,configuration,"hardware","paper","fcfaf2"));style.shadow_color=Color(0,0,0,.35);style.shadow_size=10;style.shadow_offset=Vector2(3,5);background.add_theme_stylebox_override("panel",style);add_child(background)
	if paper.get("notebook",false):
		ruling_background=background
		ruling_spacing=Equipment.value(Equipment.NOTEBOOK,configuration,"hardware","spacing",24)
		background.draw.connect(_draw_notebook_ruling)
		sync_notebook_ruling(paper)
	var margin := MarginContainer.new();margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for edge in ["left","right"]:margin.add_theme_constant_override("margin_"+edge,46)
	for edge in ["top","bottom"]:margin.add_theme_constant_override("margin_"+edge,35)
	add_child(margin)
	body=VBoxContainer.new();body.add_theme_constant_override("separation",13);margin.add_child(body)
	var fit := _fit_body.bind(sheet_size.y)
	body.minimum_size_changed.connect(fit,CONNECT_DEFERRED)
	fit.call_deferred()
	var lesson: bool=paper.lesson
	var p: Dictionary=paper.project
	var authored: bool=p.get("engine","")=="lecture.authored.v2"
	var course_id := str(p.get("course_id","ELM253"))
	var course_title := "DIGITAL ELECTRONICS" if course_id=="DGS266" else ("BASIC DC ELECTRICITY" if course_id=="ETY155" else "AC ELECTRICAL SYSTEMS")
	var notebook := bool(paper.get("notebook",false))
	if notebook:
		text(p.title,26)
		text(str(paper.owner_name),15)
	else:
		text(course_id+"     /     "+course_title,14)
		text("EQUIPMENT GUIDE" if paper.get("guide",false) else "GUIDED LESSON" if lesson else "LECTURE ASSESSMENT" if authored else "LABORATORY ASSIGNMENT",13,Color("547c82"))
		text(p.title,28)
		text("Name: "+str(paper.owner_name)+"     •     "+["Beginner","Easy","Normal","Hard","Expert"][clampi(int(p.difficulty),0,4)],15)
	var rule := HSeparator.new();body.add_child(rule)
	var teaching: Dictionary=p.get("teaching",{})
	if teaching.is_empty():
		teaching={"equipment":p.get("equipment_text",p.get("procedure","")),"worked":p.get("worked_example",p.get("theory",""))} if p.has("course_id") else preload("res://scripts/lesson_content.gd").teaching(int(p.topic))
	var instruction_pages: Array = p.get("practice_instruction_pages",[])
	if paper.get("guide",false):
		var entry: Dictionary=p.guide_pages[page]
		if not notebook:
			text(entry.title,24);text(entry.text,18)
	elif page>0 and page<=instruction_pages.size():
		text("EQUIPMENT & PROCEDURE  ·  %d / %d" % [page,instruction_pages.size()],20)
		text(str(instruction_pages[page-1]),17)
	else:
		var section := page-instruction_pages.size() if page>0 else page
		if authored and page>=2:section=2 if page<p.questions.size()+2 else 3
		match section:
			0:
				if authored:
					text("01  /  ASSESSMENT INSTRUCTIONS",20)
					text(str(p.get("data","Answer each question using the material taught in class.")),19)
					text("%d questions · approximately %d minutes"%[p.questions.size(),int(p.get("assessment_policy",{}).get("default_seconds",1200))/60],19)
					text("Answer the questions beginning on page 3, one question per page. You may submit early when you have checked your work. Your remaining time is shown by the classroom assessment timer.",18)
					text("Your score and partial credit can be returned when marking finishes. Detailed solutions are available after the assessment closes.",18)
					_finish_page(p,lesson,notebook,p.questions.size()+3);return
				text("01  /  "+("UNDERSTAND THE CIRCUIT" if lesson else "OBJECTIVE & GIVEN DATA"),20)
				text(p.theory if lesson else "Use the circuit and the given quantities below. Show your method, then record your answers on page 3.")
				var diagram := preload("res://scripts/worksheet_diagram.gd").new();diagram.topic=int(p.get("topic",0));diagram.course_id=course_id;diagram.descriptor=p.get("diagram",{});body.add_child(diagram)
				text("Figure 1. Concept diagram — use the specified values and connections.",13,Color("66716f"))
				text("HOW TO USE THE EQUIPMENT" if lesson else "GIVEN QUANTITIES",17)
				text(("Turn to the following pages for the equipment and wiring instructions." if not instruction_pages.is_empty() else teaching.equipment) if lesson else p.data,17)
			1:
				if authored:
					text("02  /  REASONING AND CHECKS",20)
					text(str(p.get("assessment_focus","Use the taught ideas and check your calculations.")),19)
					text("For calculations, identify the given quantities and the unknown. Choose the relevant relationship, keep compatible units, and check the sign and size of your result.",18)
					text("An answer may be a number with a compatible unit, or a numerical expression. Follow the angle convention stated in the question. Round only at the end.",18)
					text("For explanations and diagrams, answer every part of the prompt in your own words. Each relevant idea can earn partial credit.",18)
					_finish_page(p,lesson,notebook,p.questions.size()+3);return
				text("02  /  "+("WORKED EXAMPLE" if lesson else "METHOD & OBSERVATIONS"),20)
				if lesson:
					text("Follow each substitution before trying the practice questions. These example values are separate from your practice data.",16)
					text(teaching.worked,20)
					text("TRY IT AT THE BENCH",18)
					text("Follow the equipment and procedure pages, then record the readings on your practice page." if not instruction_pages.is_empty() else p.procedure,17)
					text("CHECK YOUR METHOD",18)
					text("Write the equation first. Convert units before substituting. Keep the sign of reactive quantities. Round only at the end, and compare the result with the meter range or expected physical value.",17)
				else:
					text(teaching.equipment,18)
					text("CALCULATIONS",18)
					text(p.procedure,18)
					text("RELATIONSHIPS",18);text(p.theory,18)
			2:
				text("QUESTION %d OF %d"%[page-1,p.questions.size()] if authored else "03  /  "+("YOUR TURN — PRACTICE" if lesson else "RESULTS & CALCULATIONS"),20)
				if lesson:text(p.data,15)
				var indices: Array=[page-2] if authored else range(p.questions.size())
				for i in indices:
					var q: Dictionary=p.questions[i];var key := str(i)
					text("%d. %s"%[i+1,q.prompt]+("  ["+q.unit+"]" if q.unit!="" else ""),18)
					if q.get("diagram") is Dictionary and not q.diagram.is_empty():
						preload("res://scripts/campus/academics/assessment_diagram.gd").mount(body,q.diagram,course_id)
					if q.options.is_empty():
						if q.get("answer_type","")=="explanation":
							var input:=TextEdit.new()
							input.custom_minimum_size.y=110
							input.wrap_mode=TextEdit.LINE_WRAPPING_BOUNDARY
							input.text=str(paper.answers.get(key,""))
							input.editable=writable
							input.text_changed.connect(func():
								if input.text.length()>2000:
									var line:=input.get_caret_line()
									var column:=input.get_caret_column()
									input.text=input.text.left(2000)
									input.set_caret_line(mini(line,input.get_line_count()-1))
									input.set_caret_column(mini(column,input.get_line(input.get_caret_line()).length()))
								answer_changed.emit(key,input.text))
							body.add_child(input)
							answer_controls[key]=input
						else:
							var input := LineEdit.new();input.text=str(paper.answers.get(key,""));input.placeholder_text="Your answer";input.max_length=160;input.editable=writable;input.text_changed.connect(func(value):answer_changed.emit(key,value));body.add_child(input)
							answer_controls[key]=input
					else:
						var options := OptionButton.new();options.add_item("Select one answer")
						for option in q.options:options.add_item(option)
						var popup := options.get_popup()
						popup.add_theme_color_override("font_color",Color("f5f7fa"));popup.add_theme_color_override("font_hover_color",Color("ffffff"))
						options.select(clampi(int(paper.answers[key])+1,0,q.options.size()) if paper.answers.has(key) else 0);options.disabled=not writable;options.item_selected.connect(func(index):answer_changed.emit(key,str(index-1)));body.add_child(options)
						answer_controls[key]=options
					if authored and paper.mark.get("feedback",[]).size()>i:
						var feedback: Dictionary=paper.mark.feedback[i]
						text("Credit: %d%%"%roundi(float(feedback.get("fraction",1. if feedback.get("correct",false) else 0.))*100.),18)
						text(str(feedback.get("reason","")),17)
						if feedback.has("expected"):text("Expected: "+str(feedback.expected),17)
						if feedback.has("explanation") and feedback.get("explanation")!=feedback.get("reason"):text(str(feedback.explanation),17)
				text("Working space — use the pencil to show equations and calculations.",14,Color("66716f"))
			3:
				text("04  /  "+("PRACTICE FEEDBACK" if lesson else "MARKED WORK"),20)
				if paper.mark.is_empty():
					text("Use Check practice to see corrections. Your result will not affect your profile average." if lesson else "Take your sheet to the teacher and hand it in. Your marked answers will appear on this page.",20)
				else:
					text("%.1f%%"%paper.mark.score,36,Color("28715c"))
					text("Practice only — excluded from your average." if lesson else paper.mark.get("reason","Marked by your instructor."),16)
					if authored:
						text("Return to each question page to review your answer and the credit awarded. Detailed solutions are released after the assessment closes.",19)
						_finish_page(p,lesson,notebook,p.questions.size()+3);return
					for i in paper.mark.feedback.size():
						var feedback: Dictionary=paper.mark.feedback[i]
						text("%d. %s"%[i+1,"Correct" if feedback.correct else "Review this answer"],18,Color("28715c") if feedback.correct else Color("ad4741"))
						text("Your answer: "+str(paper.answers.get(str(i),"—"))+"\nExpected: "+str(feedback.get("expected","Available after this assessment closes."))+"\n"+str(feedback.get("explanation",feedback.get("reason",""))),17)
	var total: int=int(p.get("guide_pages",[]).size()) if paper.get("guide",false) else p.questions.size()+3 if authored else 4+instruction_pages.size()
	_finish_page(p,lesson,notebook,total)

func _finish_page(p: Dictionary,lesson: bool,notebook: bool,total: int) -> void:
	var space := Control.new();space.size_flags_vertical=Control.SIZE_EXPAND_FILL;space.custom_minimum_size.y=70;body.add_child(space)
	var source_text := str(p.get("source","Completed class curriculum"))
	if p.get("source") is Dictionary:source_text=str(p.source.get("document","Course reference"))+" · pages "+str(p.source.get("pages",""))
	if notebook:text("Page %d of %d"%[page+1,total],12,Color("78817e"))
	else:
		text("Reference: "+source_text,12,Color("78817e"))
		text("LAB / VOLT     •     "+("Practice — does not affect your average" if lesson else "Use each question's stated units and tolerance.")+"     •     %d / %d"%[page+1,total],12,Color("78817e"))
	_mount_ink()

func _mount_ink() -> void:
	ink=preload("res://scripts/paper_ink.gd").new();ink.background=false;ink.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);ink.editable=writable;ink.strokes=paper.strokes.get(str(page),[]).duplicate(true);ink.stroke_finished.connect(func(stroke):stroke_added.emit(stroke));add_child(ink);set_drawing(false)
func _build_printed_page() -> void:
	custom_minimum_size=PAPER_SIZE;size=PAPER_SIZE
	var background := ColorRect.new()
	background.color=Color.WHITE;background.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(background);background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var store=preload("res://scripts/campus/items/printed_document_store.gd")
	var path: String=store.page_file(print_profile,str(paper.get("document_uid","")),page) if not print_profile.is_empty() else ""
	if path.ends_with(".png"):
		var image := Image.load_from_file(path)
		if image!=null and not image.is_empty():
			var picture := TextureRect.new()
			picture.texture=ImageTexture.create_from_image(image)
			picture.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
			picture.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			picture.mouse_filter=Control.MOUSE_FILTER_IGNORE
			add_child(picture);picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			_mount_ink()
			return
	var label := Label.new()
	label.mouse_filter=Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override("font_color",INK)
	var font := SystemFont.new()
	font.font_names=PackedStringArray(["Consolas","Liberation Mono","DejaVu Sans Mono"])
	label.add_theme_font_override("font",font)
	label.add_theme_font_size_override("font_size",17)
	label.add_theme_constant_override("line_spacing",1)
	label.clip_text=true
	label.text=FileAccess.get_file_as_string(path) if path.ends_with(".txt") else "Printed content is stored on its owner's computer."
	add_child(label);label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label.offset_left=40;label.offset_top=36;label.offset_right=-40;label.offset_bottom=-36
	_mount_ink()

func text(value: String,font_size := 18,color := INK) -> Label:
	var label := Label.new();label.text=value;label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;label.add_theme_font_size_override("font_size",font_size);label.add_theme_color_override("font_color",color);body.add_child(label);return label
func set_drawing(enabled: bool) -> void:
	if ink==null:return
	ink.mouse_filter=Control.MOUSE_FILTER_STOP if enabled and ink.editable else Control.MOUSE_FILTER_IGNORE

func sync_answers(answers: Dictionary, pending: Dictionary) -> void:
	for key in answer_controls:
		if pending.has(key):continue
		var control: Control=answer_controls[key]
		if control is LineEdit and not control.has_focus():
			control.text=str(answers.get(key,""))
		elif control is TextEdit and not control.has_focus():
			control.text=str(answers.get(key,""))
		elif control is OptionButton:
			control.select(clampi(int(answers[key])+1,0,control.item_count-1) if answers.has(key) else 0)
