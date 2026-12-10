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
# The panel is local presentation only; no shared or saved study state yet.
func interact(target: StaticBody3D) -> bool:
 if not is_instance_valid(target) or not tables.has(target):return false
 if not is_instance_valid(game) or not game.front.in_game or not game.player.enabled:return true
 if not visible or target.collision_layer==0 or not game.campus.registry.room_contains("study",game.player.global_position):return true
 if game.player.global_position.distance_to(target.global_position)>4.5:return true
 if not is_instance_valid(panel_layer):_build_panel()
 active_table=target
 game.release_mouse()
 panel_layer.show()
 return true

func _build_panel() -> void:
 panel_layer=CanvasLayer.new()
 panel_layer.name="StudyTableUI"
 panel_layer.layer=27
 add_child(panel_layer)
 var center:=CenterContainer.new()
 center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 center.mouse_filter=Control.MOUSE_FILTER_STOP
 panel_layer.add_child(center)
 var panel:=PanelContainer.new()
 panel.custom_minimum_size=Vector2(480,300)
 center.add_child(panel)
 var margin:=MarginContainer.new()
 for edge in ["left","right","top","bottom"]:margin.add_theme_constant_override("margin_"+edge,16)
 panel.add_child(margin)
 var column:=VBoxContainer.new()
 column.add_theme_constant_override("separation",12)
 margin.add_child(column)
 var header:=HBoxContainer.new()
 column.add_child(header)
 var title:=Label.new()
 title.text="Study Table"
 title.add_theme_font_size_override("font_size",22)
 title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
 header.add_child(title)
 close_button=Button.new()
 close_button.text="Close"
 header.add_child(close_button)
 close_button.pressed.connect(close_panel)
 # Future study features belong in this intentionally empty content area.
 panel_body=Control.new()
 panel_body.name="StudyContent"
 panel_body.size_flags_vertical=Control.SIZE_EXPAND_FILL
 column.add_child(panel_body)
 panel_layer.hide()

func panel_open() -> bool:
 return is_instance_valid(panel_layer) and panel_layer.visible

func close_panel(resume: bool=true) -> void:
 if not panel_open():return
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
