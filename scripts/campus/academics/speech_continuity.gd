extends RefCounted
## Bounded transport metadata links existing visual-cue receipts back to one
## continuous PCM utterance. The reliable per-cue protocol remains compatible;
## new receivers prepare the complete group before starting its single source.
const Speech=preload("res://scripts/campus/academics/character_speech.gd")
const Narration=preload("res://scripts/campus/academics/animation_narration.gd")
const META:="speech_continuity"
const PARENT:="speech_continuous_source"
const OFFSET:="speech_continuous_offset"
const MAX_BYTES:=16_000_000

static func split(stream: AudioStreamWAV,texts: Array,first: int,total: int) -> Dictionary:
	if stream==null or texts.is_empty() or first<0 or first+texts.size()>total or total>Speech.MAX_SEGMENTS:return {}
	var frame_bytes:=4 if stream.stereo else 2
	var frames:=stream.data.size()/frame_bytes
	if stream.data.size()>MAX_BYTES or frames<texts.size() or stream.mix_rate<8000 or stream.mix_rate>48000:return {}
	var metadata: Dictionary=stream.get_meta("speech_alignment",{}) if stream.get_meta("speech_alignment",{}) is Dictionary else {}
	var alignment:=Narration.align(texts,stream.get_length(),metadata)
	if alignment.is_empty():return {}
	var sizes: Array[int]=[]
	var previous:=0
	for index in texts.size():
		var end:=frames if index+1==texts.size() else clampi(roundi(float(alignment.starts[index+1])*stream.mix_rate),previous+1,frames-(texts.size()-index-1))
		sizes.append((end-previous)*frame_bytes);previous=end
	var hash:=HashingContext.new();hash.start(HashingContext.HASH_SHA256);hash.update(stream.data)
	var group:={"version":1,"id":hash.finish().hex_encode(),"first":first,"count":texts.size(),"total":total,"byte_sizes":sizes,"alignment_source":alignment.alignment_source,"transcript_verification":"verified_by_provider" if stream.get_meta("speech_transcript_verified",false) else "unavailable"}
	var result: Dictionary={}
	var offset:=0
	for index in texts.size():
		var piece:=stream.duplicate() as AudioStreamWAV
		piece.remove_meta("speech_parts")
		piece.data=stream.data.slice(offset,offset+sizes[index])
		piece.set_meta(META,group.duplicate(true))
		piece.set_meta(PARENT,stream)
		piece.set_meta(OFFSET,float(offset)/(frame_bytes*stream.mix_rate))
		result[first+index]={"stream":piece,"text":str(texts[index])}
		offset+=sizes[index]
	return result

static func group_valid(value: Variant,index: int,total: int,bytes: int,frame_bytes: int) -> bool:
	if not value is Dictionary or not value.get("version") is int or value.version!=1:return false
	if value.size()!=8:return false
	for field in value:
		if field not in ["version","id","first","count","total","byte_sizes","alignment_source","transcript_verification"]:return false
	for field in ["first","count","total"]:
		if not value.get(field) is int:return false
	var first:=int(value.first)
	var count:=int(value.count)
	if total<2 or total>Speech.MAX_SEGMENTS or int(value.total)!=total or first<0 or count<1 or count>Speech.MAX_SEGMENTS or first+count>total or index<first or index>=first+count:return false
	if not value.get("id") is String or not value.get("alignment_source") is String or not value.get("transcript_verification") is String:return false
	var id:=str(value.id)
	if id.length()!=64 or not id.is_valid_hex_number():return false
	var sizes: Variant=value.get("byte_sizes")
	if not sizes is Array or sizes.size()!=count or frame_bytes not in [2,4]:return false
	var sum:=0
	for size in sizes:
		if not size is int or size<=0 or size%frame_bytes!=0:return false
		sum+=size
		if sum>MAX_BYTES:return false
	if int(sizes[index-first])!=bytes:return false
	return str(value.get("alignment_source","")) in ["provider_character_timestamps","measured_utterance_estimated_cues"] and str(value.get("transcript_verification","")) in ["verified_by_provider","unavailable"]

## Returns false while any member is missing or inconsistent. No partial group
## can begin playback then run out of audio between two visual cues.
static func prepare_group(segments: Dictionary,index: int,total: int) -> bool:
	var stream: AudioStreamWAV=segments.get(index,{}).get("stream")
	if stream==null:return false
	if not stream.has_meta(META):return true
	var group: Variant=stream.get_meta(META)
	var frame_bytes:=4 if stream.stereo else 2
	if not group_valid(group,index,total,stream.data.size(),frame_bytes):return false
	var first:=int(group.first)
	var count:=int(group.count)
	var pieces: Array[AudioStreamWAV]=[]
	for at in range(first,first+count):
		var part: AudioStreamWAV=segments.get(at,{}).get("stream")
		if part==null or part.mix_rate!=stream.mix_rate or part.stereo!=stream.stereo or part.get_meta(META,{})!=group or not group_valid(group,at,total,part.data.size(),frame_bytes):return false
		pieces.append(part)
	var parent: AudioStreamWAV=stream.get_meta(PARENT) if stream.has_meta(PARENT) and stream.get_meta(PARENT) is AudioStreamWAV else null
	if parent==null or not pieces.all(func(part):return part.has_meta(PARENT) and part.get_meta(PARENT)==parent):
		var data:=PackedByteArray()
		for part in pieces:data.append_array(part.data)
		var hash:=HashingContext.new();hash.start(HashingContext.HASH_SHA256);hash.update(data)
		if hash.finish().hex_encode()!=str(group.id):return false
		parent=stream.duplicate() as AudioStreamWAV
		parent.remove_meta(META);parent.remove_meta(PARENT);parent.remove_meta(OFFSET);parent.remove_meta("speech_parts")
		parent.data=data
	var offset:=0
	for part in pieces:
		part.set_meta(PARENT,parent)
		part.set_meta(OFFSET,float(offset)/(frame_bytes*part.mix_rate))
		offset+=part.data.size()
	return true

static func decorate_cached(segments: Dictionary,groups: Variant,total: int) -> bool:
	if not groups is Array or groups.size()>Speech.MAX_SEGMENTS:return false
	var seen: Dictionary={}
	for group in groups:
		if not group is Dictionary or not group.get("first") is int or not group.get("count") is int:return false
		var first:=int(group.first)
		var count:=int(group.count)
		if count<1 or count>Speech.MAX_SEGMENTS or first<0 or first+count>total:return false
		for index in range(first,first+count):
			var part: AudioStreamWAV=segments.get(index,{}).get("stream")
			if seen.has(index) or part==null or not group_valid(group,index,total,part.data.size(),4 if part.stereo else 2):return false
			seen[index]=true
			part.set_meta(META,group.duplicate(true))
		if not prepare_group(segments,first,total):return false
	return true

static func source(stream: AudioStreamWAV) -> AudioStreamWAV:
	if stream!=null and stream.has_meta(PARENT) and stream.get_meta(PARENT) is AudioStreamWAV:return stream.get_meta(PARENT) as AudioStreamWAV
	return stream

static func offset(stream: AudioStreamWAV) -> float:
	return float(stream.get_meta(OFFSET,0.)) if stream!=null and stream.has_meta(PARENT) and stream.get_meta(PARENT) is AudioStreamWAV else 0.
