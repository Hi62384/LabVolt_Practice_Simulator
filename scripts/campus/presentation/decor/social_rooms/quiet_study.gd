extends Node3D
var seat_anchors:={}
var mats:={}
const TABLE_SIZE := Vector3(1.30,.10,3.10)
const TABLE_CENTERS := [-2.2,2.2]
var game: Node
var tables: Array[StaticBody3D]=[]
var active_table: StaticBody3D
var panel_layer: CanvasLayer
var panel_body: Control
var close_button: Button
var desk_view: TextureRect
var desk_frame: Control
var table_caption: Label
var workspace: Control
const DeskWorkspace = preload("res://scripts/campus/study/study_desk_workspace.gd")
const DESK_ART := preload("res://assets/campus/decor/social_rooms/study_desk_overhead.svg")
func build(campus: Node3D) -> bool:
 var room: Dictionary=campus.registry.get_room("study")
 if room.is_empty():return false
 position=campus.registry.vector(room.center)
 # Durable tile and a restrained two-tone finish keep the room simple.
 var tiles: Array=[]
 for x in range(10):
  for z in range(8):tiles.append(Vector3(-4.5+x,.014,-3.5+z))
 preload("res://scripts/campus/performance/lit_tile_batches.gd").build(self,tiles,Vector3(.982,.012,.982),_material("8492a0"))
 for z in [-3.91,3.91]:
  _box(self,Vector3(0,.62,z),Vector3(9.8,1.20,.025),"4e697e")
  _box(self,Vector3(0,1.23,z),Vector3(9.8,.045,.04),"b6aa97")
  _box(self,Vector3(0,.08,z),Vector3(9.8,.15,.045),"314757")
 _box(self,Vector3(-4.91,.62,0),Vector3(.025,1.20,7.8),"4e697e")
 _box(self,Vector3(-4.91,1.23,0),Vector3(.04,.045,7.8),"b6aa97")
 _box(self,Vector3(-4.91,.08,0),Vector3(.045,.15,7.8),"314757")
 game=campus.get_parent()
 for index in TABLE_CENTERS.size():
  var at:=Vector3(TABLE_CENTERS[index],0,0)
  var table:=_body(at+Vector3(0,.73,0),TABLE_SIZE,"eef0ec","table")
  table.name="StudyTable_%02d" % (index+1)
  table.set_meta("label","Study Table")
  table.set_meta("study_table",true)
  tables.append(table)
  # Four inset metal legs and a subtle apron leave knee room on all sides.
  for x in [-.50,.50]:
   for z in [-1.38,1.38]:_box(table,Vector3(x,-.39,z),Vector3(.06,.68,.06),"677982")
  _box(table,Vector3(0,-.09,0),Vector3(.95,.08,2.72),"677982")
  # Three seats on each long side and one at either end. Keep the central
  # aisle and the approach to the existing whiteboard clear.
  var spots: Array[Vector3]=[]
  var yaws: Array[float]=[]
  for side in [-1,1]:
   for z in [-1.02,0.0,1.02]:
    spots.append(Vector3(side*1.13,0,z))
    yaws.append(-PI/2 if side<0 else PI/2)
  spots.append_array([Vector3(0,0,-1.99),Vector3(0,0,1.99)])
  yaws.append_array([PI,0.0])
  for n in spots.size():
   game._add_chair(position+at+spots[n],yaws[n])
   var chair: Node3D=game.chairs.back()
   chair.name="StudyRollingChair_%02d" % (index*spots.size()+n)
   chair.set_meta("study_table",table.name)
 game.session.leaving.connect(func():close_panel(false))
 game.session.restarted.connect(func():close_panel(false))
 if not campus.register_content("study",self):return false
 for child in get_children():
  if child is StaticBody3D:
   child.collision_layer=1 if visible else 0
   campus.zone_activation_changed.connect(func(id: String,active: bool):
    if id=="study" and is_instance_valid(child):child.collision_layer=1 if active else 0)
 return true

# Keep role=table so paper, laptop, kit and food placement still works.
# The desk is personal to the local player, independent of table placement.
func interact(target: StaticBody3D) -> bool:
 if not is_instance_valid(target) or not tables.has(target):return false
 if not is_instance_valid(game) or not game.front.in_game or not game.player.enabled:return true
 if not visible or target.collision_layer==0 or not game.campus.registry.room_contains("study",game.player.global_position):return true
 if game.player.global_position.distance_to(target.global_position)>4.5:return true
 if not is_instance_valid(panel_layer):_build_panel()
 active_table=target
 table_caption.text="Table %02d" % (tables.find(target)+1)
 game.release_mouse()
 panel_layer.show()
 workspace.open(str(game.school.local_identity))
 return true

func _build_panel() -> void:
 panel_layer=CanvasLayer.new()
 panel_layer.name="StudyTableUI"
 panel_layer.layer=27
 add_child(panel_layer)

 # An opaque 2D workspace, not a second camera or a live 3D render.
 var screen:=Control.new()
 screen.name="StudyWorkspace"
 screen.mouse_filter=Control.MOUSE_FILTER_STOP
 screen.theme=preload("res://scripts/ui/design_system/theme.gd").create()
 panel_layer.add_child(screen)
 screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 var backdrop:=ColorRect.new()
 backdrop.color=Color("17242b")
 backdrop.mouse_filter=Control.MOUSE_FILTER_IGNORE
 screen.add_child(backdrop)
 backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

 var margin:=MarginContainer.new()
 screen.add_child(margin)
 margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 for edge in ["left","right"]:margin.add_theme_constant_override("margin_"+edge,24)
 for edge in ["top","bottom"]:margin.add_theme_constant_override("margin_"+edge,14)
 var column:=VBoxContainer.new()
 column.add_theme_constant_override("separation",8)
 margin.add_child(column)

 var header:=HBoxContainer.new()
 header.custom_minimum_size.y=48
 column.add_child(header)
 var identity:=VBoxContainer.new()
 identity.add_theme_constant_override("separation",0)
 identity.size_flags_horizontal=Control.SIZE_EXPAND_FILL
 header.add_child(identity)
 var title:=Label.new()
 title.text="Study Table"
 title.add_theme_font_size_override("font_size",24)
 identity.add_child(title)
 table_caption=Label.new()
 table_caption.theme_type_variation="MutedLabel"
 identity.add_child(table_caption)
 close_button=Button.new()
 close_button.name="CloseStudyTable"
 close_button.text="Close"
 close_button.tooltip_text="Return to the study room (Esc)"
 close_button.custom_minimum_size=Vector2(104,40)
 close_button.size_flags_vertical=Control.SIZE_SHRINK_CENTER
 header.add_child(close_button)
 close_button.pressed.connect(close_panel)

 # A single aspect-fit frame keeps art and the reserved work area aligned
 # on wide, tall and resized viewports; the illustration is never stretched.
 var fit:=AspectRatioContainer.new()
 fit.name="DeskAspectFit"
 fit.ratio=2.0
 fit.stretch_mode=AspectRatioContainer.STRETCH_FIT
 fit.alignment_horizontal=AspectRatioContainer.ALIGNMENT_CENTER
 fit.alignment_vertical=AspectRatioContainer.ALIGNMENT_CENTER
 fit.size_flags_vertical=Control.SIZE_EXPAND_FILL
 column.add_child(fit)
 desk_frame=Control.new()
 desk_frame.name="DeskFrame"
 desk_frame.mouse_filter=Control.MOUSE_FILTER_IGNORE
 fit.add_child(desk_frame)
 desk_view=TextureRect.new()
 desk_view.name="DecoratedDesk"
 desk_view.texture=DESK_ART
 desk_view.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
 desk_view.stretch_mode=TextureRect.STRETCH_SCALE
 desk_view.mouse_filter=Control.MOUSE_FILTER_IGNORE
 desk_frame.add_child(desk_view)
 desk_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

 # Interactive objects are layered above the artwork and stay inside the desk.
 panel_body=Control.new()
 panel_body.name="StudyContent"
 panel_body.mouse_filter=Control.MOUSE_FILTER_IGNORE
 desk_frame.add_child(panel_body)
 panel_body.anchor_left=.035
 panel_body.anchor_top=.075
 panel_body.anchor_right=.965
 panel_body.anchor_bottom=.925
 panel_body.offset_left=0
 panel_body.offset_top=0
 panel_body.offset_right=0
 panel_body.offset_bottom=0
 workspace=DeskWorkspace.new()
 panel_body.add_child(workspace)
 workspace.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 # Put spawn and storage controls above the illustration.
 var toolbar:=VBoxContainer.new()
 column.add_child(toolbar)
 column.move_child(toolbar,1)
 workspace.build_toolbar(toolbar)
 panel_layer.hide()

func panel_open() -> bool:
 return is_instance_valid(panel_layer) and panel_layer.visible

func close_panel(resume: bool=true) -> void:
 if not panel_open():return
 workspace.close()
 panel_layer.hide()
 active_table=null
 if resume and is_instance_valid(game) and game.front.in_game and not game.front.leaving_game:game.capture()

func _material(color: String) -> StandardMaterial3D:
 if not mats.has(color):
  var mat:=StandardMaterial3D.new();mat.albedo_color=Color(color);mat.roughness=.58;mats[color]=mat
 return mats[color]
func _box(parent: Node3D,pos: Vector3,size: Vector3,color: String) -> void:
 var mesh:=BoxMesh.new();mesh.size=size
 var node:=MeshInstance3D.new();node.position=pos;node.mesh=mesh;node.material_override=_material(color);parent.add_child(node)
func _body(pos: Vector3,size: Vector3,color: String,role: String) -> StaticBody3D:
 var body:=StaticBody3D.new();body.position=pos;body.collision_mask=0;body.set_meta("role",role);add_child(body)
 var hit:=CollisionShape3D.new();var shape:=BoxShape3D.new();shape.size=size;hit.shape=shape;body.add_child(hit)
 _box(body,Vector3.ZERO,size,color)
 return body
