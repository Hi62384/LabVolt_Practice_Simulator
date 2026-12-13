extends RefCounted
## A viewer hears streamed speech at a different instant from the host. Retain
## only already published cues and select them with that viewer's consumed PCM
## (or visible caption) position. Never extrapolate an unheard host clock.
const Playback=preload("res://scripts/procedural_animation/playback.gd")
const MAX_CUES:=64
const MAX_UTTERANCES:=32
var cues: Array[Dictionary]=[]
var samples: Dictionary={}
var latest: Dictionary={}
var selected: Dictionary={}
var selected_key:=""
var preferred_serial:=0
var players: Dictionary={}
var elapsed:=0.
var source_revision: Array=[]

func clear() -> void:
	cues.clear();samples.clear();latest={};selected={};selected_key="";preferred_serial=0;players.clear();elapsed=0.;source_revision=[]

static func _cue_key(slide: Dictionary) -> String:
	var sync: Dictionary=slide.get("audio_sync",{})
	return "%s:%s:%d:%d:%d"%[str(slide.get("_geometry_key",slide.get("id",""))),str(slide.get("document_revision",1)),int(sync.get("serial",0)),int(sync.get("part_index",-1)),int(sync.get("revision",0))]

func offer(slide: Dictionary) -> void:
	if slide.is_empty():return
	latest=slide
	if not slide.get("prepared_direct",false) or not slide.has("audio_sync"):return
	var key:=_cue_key(slide)
	for index in range(cues.size()-1,-1,-1):
		if _cue_key(cues[index])==key:
			# A later host snapshot may already have wrapped a looping scene
			# and discarded the preceding cycle's history. Keep the immutable
			# cue origin that this viewer has not necessarily heard yet.
			var refreshed:=slide.duplicate(false)
			refreshed.animation_states=cues[index].get("animation_states",{})
			refreshed.audio_sync=slide.audio_sync.duplicate(false)
			refreshed.audio_sync.origins=cues[index].audio_sync.get("origins",{})
			cues[index]=refreshed
			return
	cues.append(slide)
	while cues.size()>MAX_CUES:cues.pop_front()

func observe(sample: Dictionary,stage: String="") -> void:
	var serial:=int(sample.get("serial",0))
	if serial<=0:return
	var entry: Dictionary=samples.get_or_add(serial,{"parts":{},"completed":false,"cancelled":false})
	if stage in ["completed","cancelled"]:
		entry[stage]=true
		while samples.size()>MAX_UTTERANCES:samples.erase(samples.keys()[0])
		return
	var part:=int(sample.get("part_index",-1))
	if part<0:return
	var previous: Dictionary=entry.parts.get(part,{})
	var started: bool=sample.get("audible",false) or sample.get("mode","") in ["caption","virtual_audio"]
	var next:=sample.duplicate(false)
	next.started=started or bool(previous.get("started",false))
	# Waiting and mixer resets cannot erase already heard samples, including
	# the exact endpoint delivered by the native part_completed callback.
	next.part_seconds=maxf(float(previous.get("part_seconds",0.)),float(sample.get("part_seconds",0.)))
	entry.parts[part]=next
	if started and not sample.get("paused",false):preferred_serial=serial
	while samples.size()>MAX_UTTERANCES:samples.erase(samples.keys()[0])

func project(active_sample: Dictionary={}) -> Dictionary:
	observe(active_sample)
	if latest.is_empty() or not latest.get("prepared_direct",false):return latest
	var desired: Dictionary={}
	for index in range(cues.size()-1,-1,-1):
		var candidate: Dictionary=cues[index]
		var sync: Dictionary=candidate.audio_sync
		var serial:=int(sync.serial)
		var entry: Dictionary=samples.get(serial,{})
		var heard: Dictionary=entry.get("parts",{}).get(int(sync.part_index),{})
		if entry.get("cancelled",false) or not heard.get("started",false) or float(heard.get("part_seconds",0.))+.000001<float(sync.get("anchor_seconds",0.)):continue
		if serial==preferred_serial:desired=candidate;break
		if desired.is_empty():desired=candidate
	if desired.is_empty():
		# A new/late viewer may inspect a static snapshot. Before its own first
		# audible part, use the initial reveal state and the cue's true origin.
		var preview:=latest.duplicate(false)
		preview.visible_ids=latest.get("initial_visible_ids",[])
		preview.highlight_ids=[];preview.highlight_id="";preview.beat_index=-1
		preview.animation_states={}
		for id in latest.get("animation_states",{}):
			var state: Dictionary=latest.animation_states[id].duplicate(false)
			state.merge(latest.get("audio_sync",{}).get("origins",{}).get(id,{}),true)
			state.playing=false
			preview.animation_states[id]=state
		preview.local_audio_sync={"mode":"waiting_for_local_presentation","audible":false}
		return preview
	var sync: Dictionary=desired.audio_sync
	var heard: Dictionary=samples[int(sync.serial)].parts[int(sync.part_index)]
	var anchor:=float(sync.get("anchor_seconds",0.))
	var target:=maxf(0.,float(heard.get("part_seconds",0.))-anchor)
	var duration:=float(sync.get("part_duration_seconds",0.))
	# Streaming prefixes are not final durations. Actual consumed frames may
	# grow beyond an earlier packet's advertised buffer without any guessing.
	if heard.get("clock_source","")=="consumed_stream_frames":duration=0.
	if duration>0.:target=minf(target,maxf(0.,duration-anchor))
	var key:=_cue_key(desired)
	var revision: Array=[]
	for id in desired.get("animation_states",{}):
		var state: Dictionary=desired.animation_states[id]
		revision.append([id,state.get("scene_revision",state.get("revision",0))])
	if key!=selected_key or revision!=source_revision:
		selected_key=key;source_revision=revision;players.clear();elapsed=0.
		for id in desired.get("animation_states",{}):
			var state: Dictionary=desired.animation_states[id].duplicate(false)
			var origin: Dictionary=sync.get("origins",{}).get(id,{})
			# New receivers may first hear this cue after the host has looped.
			# The host's bounded origin history reconstructs that earlier state.
			state.merge(origin,true)
			state.time=float(origin.get("time",state.get("time",0.)))
			state.playing=bool(origin.get("playing",false));state.speed=float(origin.get("speed",state.get("speed",1.)))
			var player:=Playback.new()
			if player.restore_checkpoint(state):players[id]=player
	var delta:=maxf(0.,target-elapsed)
	selected=desired.duplicate(false)
	selected.animation_states={}
	for id in players:
		var player: RefCounted=players[id]
		if delta>0.:player.advance(delta)
		var snapshot: Dictionary=player.snapshot(false)
		snapshot.scene=player.scene
		for field in ["scene_revision","revision","seek_revision"]:
			if desired.animation_states[id].has(field):snapshot[field]=desired.animation_states[id][field]
		# Renderer seeking is driven every frame by actual local samples. Its
		# ordinary wall-clock interpolation must remain off even while audible.
		snapshot.playing=false
		selected.animation_states[id]=snapshot
	elapsed=maxf(elapsed,target)
	selected.local_audio_sync={"serial":int(sync.serial),"part_index":int(sync.part_index),"part_seconds":anchor+elapsed,"anchor_seconds":anchor,"mode":heard.get("mode","waiting"),"audible":heard.get("audible",false),"paused":heard.get("paused",false),"buffered_cues":cues.size()}
	return selected
