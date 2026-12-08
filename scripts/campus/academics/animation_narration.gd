extends RefCounted
## Visual cues and speech utterances are different contracts. A short scene is
## spoken continuously; only a deliberate inspection hold or the provider's
## bounded input limit creates a new utterance. No words are rewritten here.
const Speech=preload("res://scripts/campus/academics/character_speech.gd")
const MAX_ALIGNMENT_POINTS:=2048
const DEFAULT_SUBTITLE_CHARACTERS:=160

## Independent cue audio is opt-in for exact workbench playback. No synthetic
## inspection pauses are added, and the original narration is unchanged.
static func plan(parts: Array,pauses: Array,text: String,independent_cues: bool=false) -> Array[Dictionary]:
	var result: Array[Dictionary]=[]
	if not Speech.valid_presentation_parts(parts,text) or pauses.size()!=parts.size():return result
	var words: Array[String]=[]
	var indices: Array[int]=[]
	for index in parts.size():
		var value:=str(parts[index])
		var pause: Variant=pauses[index]
		if not (pause is int or pause is float) or not is_finite(float(pause)) or float(pause)<0. or float(pause)>5000.:return []
		if not words.is_empty() and " ".join(words).length()+1+value.length()>Speech.MAX_PART_TEXT:
			result.append({"text":" ".join(words),"parts":indices.duplicate()})
			words.clear();indices.clear()
		words.append(value);indices.append(index)
		if independent_cues or float(pause)>0.:
			result.append({"text":" ".join(words),"parts":indices.duplicate()})
			words.clear();indices.clear()
	if not words.is_empty():result.append({"text":" ".join(words),"parts":indices.duplicate()})
	if not Speech.valid_presentation_parts(result.map(func(value):return value.text),text):return []
	return result

## Audio duration is measured. Internal cue boundaries are explicitly estimates
## unless the provider supplies a complete, monotonic character-offset mapping
## for this exact utterance. Never label proportional text timing as word timing.
static func align(parts: Array,duration: float,metadata: Dictionary={}) -> Dictionary:
	if parts.is_empty() or parts.size()>Speech.MAX_SEGMENTS or not is_finite(duration) or duration<=0.:return {}
	var text:=" ".join(parts)
	if not Speech.valid_presentation_parts(parts,text):return {}
	var starts: Array[float]=[0.]
	var source:="measured_utterance_estimated_cues"
	var reason:="The speech provider supplied no exact cue timestamps."
	var measured:=_measured_starts(parts,duration,metadata)
	if not measured.is_empty():
		starts=measured
		source="provider_character_timestamps"
		reason=""
	else:
		if not metadata.is_empty():reason="Provider cue timestamps did not cover the exact narration safely; estimated cue timing is used."
		var total:=0.
		var weights: Array[float]=[]
		for part in parts:
			var weight:=_weight(str(part))
			weights.append(weight);total+=weight
		var elapsed:=0.
		for index in parts.size()-1:
			elapsed+=weights[index]
			starts.append(duration*elapsed/total)
	var durations: Array[float]=[]
	for index in starts.size():
		var end:=starts[index+1] if index+1<starts.size() else duration
		durations.append(end-starts[index])
	return {"starts":starts,"durations":durations,"duration":duration,"alignment_source":source,"alignment_measured":not measured.is_empty(),"alignment_limitations":reason}

static func _measured_starts(parts: Array,duration: float,metadata: Dictionary) -> Array[float]:
	var result: Array[float]=[]
	var text:=" ".join(parts)
	if metadata.get("kind","")!="character_offsets" or str(metadata.get("text",""))!=text:return result
	var points: Variant=metadata.get("points",[])
	if not points is Array or points.size()<2 or points.size()>MAX_ALIGNMENT_POINTS:return result
	var by_offset: Dictionary={}
	var previous_offset:=-1
	var previous_time:=-1.
	for value in points:
		if not value is Dictionary:return []
		var raw_offset: Variant=value.get("offset")
		var raw_time: Variant=value.get("seconds")
		if not (raw_offset is int or raw_offset is float) or not (raw_time is int or raw_time is float):return []
		if not is_finite(float(raw_offset)) or not is_finite(float(raw_time)):return []
		var offset:=int(raw_offset)
		var seconds:=float(raw_time)
		if float(offset)!=float(raw_offset):return []
		if offset<=previous_offset or offset<0 or offset>text.length() or seconds<0. or seconds>duration+.001 or seconds<previous_time:return []
		by_offset[offset]=minf(seconds,duration)
		previous_offset=offset;previous_time=seconds
	if not by_offset.has(0) or not by_offset.has(text.length()) or absf(float(by_offset[0]))>.001 or absf(float(by_offset[text.length()])-duration)>.02:return []
	var offset:=0
	for part in parts:
		if not by_offset.has(offset):return []
		var at:=float(by_offset[offset])
		if not result.is_empty() and at<=result.back():return []
		result.append(at)
		offset+=str(part).length()+1
	if result.back()>=duration:return []
	return result

## Subtitle pages retain every number, unit and symbol; the final page remains
## visible at the cue endpoint. Page timing has the same honest estimate label
## as visual cue timing, and does not claim transcript verification.
static func subtitle_pages(text: String,limit: int=DEFAULT_SUBTITLE_CHARACTERS) -> Array[Dictionary]:
	var result: Array[Dictionary]=[]
	var pages:=Speech.pages(text,clampi(limit,80,220))
	var total:=0.
	for page in pages:total+=_weight(page)
	var elapsed:=0.
	for page in pages:
		var start:=elapsed/maxf(total,1.)
		elapsed+=_weight(page)
		result.append({"text":page,"start":start,"end":elapsed/maxf(total,1.)})
	return result

static func subtitle_at(pages: Array,seconds: float,duration: float) -> String:
	if pages.is_empty():return ""
	var fraction:=clampf(seconds/maxf(duration,.001),0.,1.)
	for page: Dictionary in pages:
		if fraction<float(page.end):return str(page.text)
	return str(pages.back().text)

static func _weight(text: String) -> float:
	# Text length is an alignment estimate, not an assertion about phonemes or
	# exact word timing. Punctuation has a small allowance for natural pauses.
	return maxf(1.,float(text.length())+5.*float(text.count(".")+text.count("!")+text.count("?"))+2.*float(text.count(",")+text.count(";")))
