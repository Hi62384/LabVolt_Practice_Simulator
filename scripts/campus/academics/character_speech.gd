extends RefCounted
## Preserve whole sentences; subtitle pages never remove spoken content.
const MAX_TEXT := 16000 # matches the bounded provider text response
const MAX_PART_TEXT := 1600 # one provider speech render
const MAX_SEGMENTS := 48 # Cue count, not provider calls: animation_narration batches adjacent cues.
const MAX_SENTENCE_PARTS := 6

static func complete(text: String, limit := MAX_TEXT) -> String:
	var clean := text.strip_edges().replace("\r", " ").replace("\n", " ")
	if clean.length() <= limit: return clean
	var end := -1
	for index in range(mini(limit, clean.length())):
		if clean[index] in ".!?" and (index + 1 == clean.length() or clean[index + 1] in " \n\t\"”'"):
			end = index + 1
	if end > 0:return clean.substr(0,end).strip_edges()
	# Unpunctuated replies still contain valid spoken words. Keep a bounded
	# prefix rather than silently discarding the entire conversation.
	var boundary:=maxi(clean.rfind(" ",limit-1),clean.rfind("\t",limit-1))
	return clean.left(boundary if boundary>limit/2 else limit).strip_edges()

# A streaming boundary must have lookahead: a period at the end of the
# current delta could still become a decimal, abbreviation or ellipsis.
# Long replies retain the first five sentence boundaries and coalesce the
# remainder to bound voice-session startup costs and memory.
static func sentence_parts(text: String, complete_field: bool=true, limit: int=MAX_SENTENCE_PARTS) -> Array[String]:
	var parts: Array[String]=[]
	var clean:=text.replace("\r"," ").replace("\n"," ")
	var start:=0
	var i:=0
	while i<clean.length() and parts.size()<maxi(1,limit)-1:
		if clean[i] not in ".!?":
			i+=1;continue
		var end:=i+1
		while end<clean.length() and clean[end] in ".!?\"”'’)]":end+=1
		if end==clean.length() and not complete_field:break
		if end<clean.length() and clean[end] not in " \t":
			i=end;continue
		if clean[i]==".":
			var before:=clean.substr(start,i-start+1).strip_edges()
			var token:=before.get_slice(" ",before.get_slice_count(" ")-1).to_lower()
			if token in ["mr.","mrs.","ms.","dr.","prof.","st.","vs.","etc.","e.g.","i.e.","a.m.","p.m.","a.c.","d.c."] or _name_initial(before,clean.substr(end)):
				i=end;continue
			# Do not divide a dotted initialism, e.g. U.S. or Ph.D.
			if token.count(".")>1 and not token.ends_with("...") and RegEx.create_from_string("^[a-z.]+$").search(token)!=null:
				i=end;continue
		var sentence:=clean.substr(start,end-start).strip_edges()
		if not sentence.is_empty():parts.append(sentence)
		start=end;i=end
	if complete_field:
		var remainder:=clean.substr(start).strip_edges()
		if not remainder.is_empty():parts.append(remainder)
	return parts

## A prepared presentation owns its cue boundaries. Ordinary dialogue retains
## the six-part default above; a presentation may use up to forty-eight bounded
## cues. Adjacent cues may share one voice render but retain distinct visuals.
static func presentation_text(text: String) -> String:
	return RegEx.create_from_string("\\s+").sub(text," ",true).strip_edges()

static func valid_presentation_parts(parts: Variant,text: String) -> bool:
	if not parts is Array or parts.is_empty() or parts.size()>MAX_SEGMENTS or text.length()>MAX_TEXT:return false
	for part in parts:
		if not part is String or part.is_empty() or part!=part.strip_edges() or part.length()>MAX_PART_TEXT:return false
	return presentation_text(" ".join(parts))==presentation_text(text)

static func presentation_parts(text: String,beat_texts: Array=[]) -> Array[String]:
	var result: Array[String]=[]
	var clean:=presentation_text(text)
	if clean.is_empty() or text.length()>MAX_TEXT:return result
	var groups: Array[String]=[]
	if beat_texts.is_empty():groups.append(clean)
	else:
		if beat_texts.size()>MAX_SEGMENTS:return result
		for beat in beat_texts:
			if not beat is String:return result
			var group:=presentation_text(beat)
			if group.is_empty():return result
			groups.append(group)
		if " ".join(groups)!=clean:return result
	var chunks: Array[Dictionary]=[]
	for group_index in groups.size():
		for sentence in sentence_parts(groups[group_index],true,MAX_SEGMENTS+1):
			for chunk in bounded_parts(sentence):chunks.append({"text":chunk,"group":group_index})
	# Prefer sentence boundaries where they fit. If a valid many-beat document
	# has more sentences than provider slots, coalesce only within a beat.
	while chunks.size()>MAX_SEGMENTS:
		var merge_at:=-1
		var shortest:=MAX_PART_TEXT+1
		for index in chunks.size()-1:
			if chunks[index].group!=chunks[index+1].group:continue
			var length:=str(chunks[index].text).length()+1+str(chunks[index+1].text).length()
			if length<shortest:shortest=length;merge_at=index
		if merge_at<0:return result
		chunks[merge_at].text+=" "+str(chunks[merge_at+1].text)
		chunks.remove_at(merge_at+1)
	for chunk: Dictionary in chunks:result.append(str(chunk.text))
	# A hard split inside an unbroken token cannot preserve exact spoken text.
	# Reject that contract instead of silently inserting a new word boundary.
	if not valid_presentation_parts(result,clean):result.clear()
	return result

static func _name_initial(before: String,after: String) -> bool:
	# A mathematical variable or unit at a sentence end is not a person's
	# initial: "four j. Now...", "12 V. Compare...", "the value of A. Then...".
	# Preserve initials only in a plausible capitalized name/title sequence.
	var words:=before.split(" ",false)
	if words.is_empty():return false
	var token:=str(words[-1])
	if token.length()!=2 or token[1]!="." or token[0].to_upper()!=token[0] or token[0].to_lower()==token[0]:return false
	var following:=after.strip_edges().get_slice(" ",0)
	if following.is_empty() or following[0].to_upper()!=following[0] or following[0].to_lower()==following[0]:return false
	if words.size()==1:return true
	var previous:=str(words[-2])
	return previous.to_lower() in ["mr.","mrs.","ms.","dr.","prof.","professor","doctor"] or (previous[0].to_upper()==previous[0] and previous[0].to_lower()!=previous[0])

# Preserve the complete authoritative line; only provider renders are split.
# Prefer a nearby sentence boundary, then whitespace, then a hard character
# boundary for unusually long unbroken tokens. Each part is independently valid.
static func bounded_parts(text: String) -> Array[String]:
	var result: Array[String]=[]
	var remaining:=text.strip_edges().replace("\r"," ").replace("\n"," ")
	while remaining.length()>MAX_PART_TEXT:
		var minimum:=MAX_PART_TEXT-400
		var cut:=-1
		for i in range(minimum,MAX_PART_TEXT):
			if remaining[i] in ".!?" and remaining[i+1] in " \t":cut=i+1
		if cut<minimum:cut=maxi(remaining.rfind(" ",MAX_PART_TEXT-1),remaining.rfind("\t",MAX_PART_TEXT-1))
		if cut<minimum:cut=MAX_PART_TEXT
		result.append(remaining.left(cut).strip_edges())
		remaining=remaining.substr(cut).strip_edges()
	if not remaining.is_empty():result.append(remaining)
	return result

static func pages(text: String, target := 260) -> Array[String]:
	var output: Array[String] = []
	var remaining := text.strip_edges()
	while remaining.length() > target:
		var cut := -1
		for i in range(mini(target, remaining.length())):
			if remaining[i] in ".!?" and (i + 1 == remaining.length() or remaining[i + 1] == " "): cut = i + 1
		if cut < target / 3:
			cut = remaining.rfind(" ", target)
		if cut <= 0: cut = target
		output.append(remaining.substr(0, cut).strip_edges())
		remaining = remaining.substr(cut).strip_edges()
	if not remaining.is_empty(): output.append(remaining)
	return output

static func speech_progress(raw: String) -> Dictionary:
	var tail:=raw.strip_edges(true,false)
	if tail.is_empty() or tail in ["`","``"]:return {}
	# Never preview a structured-response fence or its metadata.
	if tail.begins_with("```"):
		var header_end:=tail.find("\n")
		if header_end<0:return {}
		tail=tail.substr(header_end+1).strip_edges(true,false)
		if tail.is_empty() or not tail.begins_with("{"):return {}
	# Plain provider text is also an accepted response; it has no JSON
	# metadata that can accidentally become on-screen speech.
	if tail.begins_with("["):return {}
	if not tail.begins_with("{"):return {"text":tail,"complete":false,"plain":true}
	var field:=_speech_field_start(tail)
	if field<0:return {}
	tail=tail.substr(field).strip_edges(true,false)
	if not tail.begins_with("\"speech\""):return {}
	tail=tail.substr(8).strip_edges(true,false)
	if not tail.begins_with(":"):return {}
	tail=tail.substr(1).strip_edges(true,false)
	if not tail.begins_with("\""):return {}
	var cursor:=1
	var safe_end:=1
	var complete_field:=false
	while cursor<tail.length():
		var ch:=tail[cursor]
		if ch=="\"":
			safe_end=cursor+1;complete_field=true;break
		if ch=="\\":
			if cursor+1>=tail.length():break
			var escape:=tail[cursor+1]
			if escape=="u":
				if cursor+6>tail.length():break
				var digits:=tail.substr(cursor+2,4)
				if not digits.is_valid_hex_number(false):return {}
				var code:=digits.hex_to_int()
				if code>=0xd800 and code<=0xdbff:
					if cursor+12>tail.length():break
					if tail.substr(cursor+6,2)!="\\u":return {}
					var low:=tail.substr(cursor+8,4)
					if not low.is_valid_hex_number(false) or low.hex_to_int()<0xdc00 or low.hex_to_int()>0xdfff:return {}
					cursor+=12
				elif code>=0xdc00 and code<=0xdfff:return {}
				else:cursor+=6
			elif escape in ["\"","\\","/","b","f","n","r","t"]:cursor+=2
			else:return {}
		else:
			if tail.unicode_at(cursor)<32:return {}
			cursor+=1
		safe_end=cursor
	var encoded:=tail.substr(0,safe_end)
	if not complete_field:encoded+="\""
	var parser:=JSON.new()
	if parser.parse(encoded)!=OK or not parser.data is String:return {}
	return {"text":parser.data,"complete":complete_field}

static func _speech_field_start(raw: String) -> int:
	# Find a speech key only at the outer object level. Other JSON strings,
	# including interpretation, delivery and nested metadata, never display.
	var depth:=0
	var quoted:=false
	var escaped:=false
	var start:=-1
	for index in raw.length():
		var ch:=raw[index]
		if quoted:
			if escaped:escaped=false;continue
			if ch=="\\":escaped=true;continue
			if ch=="\"":
				quoted=false
				if depth!=1 or start<0:continue
				var candidate:=raw.substr(start,index-start+1)
				if candidate!="\"speech\"":continue
				var previous:=start-1
				while previous>=0 and raw[previous] in [" ","\t","\r","\n"]:previous-=1
				if previous<0 or raw[previous] not in ["{",","]:continue
				var next:=index+1
				while next<raw.length() and raw[next] in [" ","\t","\r","\n"]:next+=1
				if next>=raw.length() or raw[next]!=":":continue
				next+=1
				while next<raw.length() and raw[next] in [" ","\t","\r","\n"]:next+=1
				if next<raw.length() and raw[next]=="\"":return start
			continue
		if ch=="\"":
			quoted=true;start=index
		elif ch in ["{","["]:depth+=1
		elif ch in ["}","]"]:depth=maxi(0,depth-1)
	return -1

static func leading_speech(raw: String) -> Variant:
	var progress:=speech_progress(raw)
	return progress.get("text") if progress.get("complete",false) else null
