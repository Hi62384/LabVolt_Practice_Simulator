extends Node3D

const LISTENING := "listening"
const THINKING := "thinking"
const LOCAL_LISTEN := "local_listen"
const EAR_PATH := "<path d='M23 34v-5a11 11 0 1 1 20 6c-3 4-7 5-7 10a6 6 0 0 1-12 0m4-15a6 6 0 1 1 10 4c-4 3-6 5-6 8'/>"
const BRAIN_PATH := "<path d='M32 19c-2-5-10-5-12 1-5 1-7 7-4 11-3 5 1 11 6 11 2 6 10 5 10 0m0-23c2-5 10-5 12 1 5 1 7 7 4 11 3 5-1 11-6 11-2 6-10 5-10 0m0-23v23m-12-22c0 4 2 6 6 6m-10 5c4-1 7 1 8 4m20-15c0 4-2 6-6 6m10 5c-4-1-7 1-8 4'/>"

var game: Node
var faculty: Node
var states := {}
var badges := {}
var textures := {}
var serial := 0
var visibility_at := 0

func build(owner: Node, characters: Node) -> void:
	game=owner
	faculty=characters
	visible=game.client_preferences.values.get("npc_activity_icons",true)
	game.session.leaving.connect(clear)
	game.session.restarted.connect(clear)
	set_process(false)

func begin(target: Dictionary, state: String, valid: Variant = null) -> Callable:
	if not multiplayer.is_server() or str(target.get("id","")).is_empty():return Callable()
	serial+=1
	var key:=str(serial)
	_set_state(key,target,state)
	states[key].guard=valid
	_publish(key,states[key].target,state)
	return _end.bind(key)

func _end(key: String) -> void:
	if not states.has(key):return
	_set_state(key,{},"")
	_publish(key,{},"")

func _publish(key: String,target: Dictionary,state: String) -> void:
	if not game.session.online:return
	for peer in game.session.connected_peers():
		_receive.rpc_id(int(peer),key,target,state)

@rpc("authority","call_remote","reliable")
func _receive(key: String,target: Dictionary,state: String) -> void:
	if key.is_valid_int() and state in ["",LISTENING,THINKING]:_set_state(key,target,state)

func listen_local(target: Dictionary) -> void:
	_set_state(LOCAL_LISTEN,target,LISTENING if not target.is_empty() else "")

func _set_state(key: String,target: Dictionary,state: String) -> void:
	if state.is_empty():
		states.erase(key)
	else:
		var selector:={"id":str(target.get("id","")),"room":str(target.get("room","")),
			"class_id":str(target.get("class_id","")),"student":str(target.get("student",""))}
		states[key]={"target":selector,"state":state,"until":Time.get_ticks_msec()+(185000 if state==LISTENING else 180000)}
	set_process(true)

func _process(_delta: float) -> void:
	var now:=Time.get_ticks_msec()
	var visible_targets: Dictionary={}
	var enabled: bool=game.front.in_game and game.client_preferences.values.get("npc_activity_icons",true)
	var check_visibility:=now>=visibility_at
	if check_visibility:visibility_at=now+200
	for key in states.keys():
		var entry: Dictionary=states[key]
		var valid: Variant=entry.get("guard")
		if now>=int(entry.until) or (check_visibility and valid is Callable and (not valid.is_valid() or not valid.call())):
			if key!=LOCAL_LISTEN and multiplayer.is_server():_end(key)
			else:states.erase(key)
			continue
		if not enabled:continue
		var anchor: Node3D=faculty._voice_model(entry.target)
		if not is_instance_valid(anchor) or not anchor.is_visible_in_tree():continue
		if faculty._voice_head(anchor).distance_squared_to(game.player.eyes.global_position)>324.:continue
		if not visible_targets.has(anchor) or entry.state==LISTENING:visible_targets[anchor]=entry.state
	for anchor in badges.keys():
		if visible_targets.has(anchor):continue
		badges[anchor].queue_free()
		badges.erase(anchor)
	for anchor in visible_targets:
		var state: String=visible_targets[anchor]
		var badge: Sprite3D=badges.get(anchor)
		var added:=not is_instance_valid(badge)
		if added:
			badge=Sprite3D.new()
			badge.name="NpcActivityBadge"
			badge.billboard=BaseMaterial3D.BILLBOARD_ENABLED
			badge.pixel_size=.0055
			add_child(badge)
			badges[anchor]=badge
		var point: Vector3=faculty._voice_head(anchor)+Vector3.UP*.47
		var nameplate:=anchor.get_node_or_null("StudentName") as Label3D
		if nameplate==null:nameplate=anchor.get_node_or_null("FacultyName") as Label3D
		if nameplate!=null:point.y=maxf(point.y,nameplate.global_position.y+.30)
		badge.global_position=point
		var thinking:=state==THINKING
		if badge.get_meta("activity","")!=state:
			badge.texture=_texture(state)
			badge.hframes=3 if thinking else 1
			badge.set_meta("activity",state)
		var frame:=int(now/230)%3 if thinking and not game.client_preferences.values.get("reduced_motion",false) else 0
		if badge.frame!=frame:badge.frame=frame
		if check_visibility or added:badge.visible=faculty._voice_visible(multiplayer.get_unique_id(),anchor)
	if states.is_empty():set_process(false)

func _texture(state: String) -> Texture2D:
	if textures.has(state):return textures[state]
	var thinking:=state==THINKING
	var frames:=3 if thinking else 1
	var atlas:=Image.create_empty(64*frames,64,false,Image.FORMAT_RGBA8)
	for frame in frames:
		var color:="#dfccff" if thinking else "#9cf2dc"
		var svg:="<svg xmlns='http://www.w3.org/2000/svg' width='64' height='64' viewBox='0 0 64 64'>"
		svg+="<rect x='3' y='3' width='58' height='58' rx='18' fill='#122631' stroke='%s' stroke-width='2'/>" % color
		svg+="<g transform='%s' fill='none' stroke='%s' stroke-width='3' stroke-linecap='round' stroke-linejoin='round'>%s</g>" % ["translate(0,-3)" if thinking else "translate(-2,-2)",color,BRAIN_PATH if thinking else EAR_PATH]
		if thinking:
			for index in 3:
				svg+="<circle cx='%d' cy='51' r='2.7' fill='%s'/>" % [23+9*index,color if index==frame else "#766995"]
		var image:=Image.new()
		if image.load_svg_from_string(svg+"</svg>")==OK:
			image.convert(Image.FORMAT_RGBA8)
			atlas.blit_rect(image,Rect2i(0,0,64,64),Vector2i(frame*64,0))
	textures[state]=ImageTexture.create_from_image(atlas)
	return textures[state]

func clear() -> void:
	states.clear()
	for badge in badges.values():
		badge.hide()
		badge.queue_free()
	badges.clear()
	set_process(false)
