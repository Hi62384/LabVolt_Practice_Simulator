extends SceneTree
const Synth=preload("res://scripts/campus/academics/teacher_speech_synth.gd")
class Provider extends Node:
	var starts: Array=[]
	var cancellations: Array=[]
	var running:=0
	var peak:=0
	var attempts: Dictionary={}
	var held:=false
	func configured() -> bool:return true
	func cancel_speech_request(request_id: String) -> void:cancellations.append(request_id)
	func speak(text: String,_draft: Dictionary,voice: Variant,delivery: Dictionary) -> Dictionary:
		starts.append({"text":text,"voice":voice,"request_id":delivery.request_id,"delivery":delivery.duplicate(true)})
		running+=1;peak=maxi(peak,running)
		attempts[text]=int(attempts.get(text,0))+1
		await get_tree().process_frame
		await get_tree().process_frame
		while held:await get_tree().process_frame
		running-=1
		if text in ["retry","retry cancel"] and int(attempts[text])<2:return {"ok":false,"status":429,"retryable":true,"error":"rate limited"}
		if text=="Use V = IR.":return {"ok":false,"code":"speech_transcript_mismatch","error":"incorrect formula"}
		if text=="The next sentence has a transient mismatch." and int(attempts[text])==1:return {"ok":false,"code":"speech_transcript_mismatch","error":"transient mismatch"}
		if text=="The permanent mismatch remains.":return {"ok":false,"code":"speech_transcript_mismatch","error":"permanent mismatch"}
		if text=="invalid voice":return {"ok":false,"status":400,"error":"invalid custom voice","retryable":false}
		var wav:=AudioStreamWAV.new();wav.format=AudioStreamWAV.FORMAT_16_BITS;wav.mix_rate=16000;wav.data=PackedByteArray([0,0,100,0])
		return {"ok":true,"stream":wav}
var events: Array=[]
func _initialize() -> void:call_deferred("run")
func run() -> void:
	var provider:=Provider.new();root.add_child(provider)
	var synth:=Synth.new();root.add_child(synth);synth.configure_provider(provider)
	synth.completed.connect(func(channel,serial,key,stream,status):events.append({"channel":channel,"serial":serial,"key":key,"stream":stream,"status":status}))
	assert(synth.request("one",1,"bro","first","one",1,{"voice":"onyx","instructions":"Calm and reserved.","projection":"normal","profile_version":1,"delivery_key":"permanent-bro"})=="queued")
	assert(synth.request("two",1,"volts","second","two",1,{"voice":"cedar"})=="queued")
	assert(synth.request("three",1,"bird","third","three",1,{"voice":"sage"})=="queued")
	assert(synth.request("four",1,"stanley","fourth","four",1,{"voice":"echo"})=="queued")
	for frame in 12:await process_frame
	assert(events.size()==4 and provider.peak==3,"Speech runs concurrently without a global single busy failure.")
	assert(events.all(func(event):return event.status=="ok"))
	assert(provider.starts[0].voice=="onyx" and provider.starts[1].voice=="cedar")
	assert("PHRASE PERFORMANCE:" in provider.starts[0].delivery.instructions and provider.starts[0].delivery.phrase_texts==["first"],"The provider must receive finalized phrase guidance for the authoritative words.")
	assert(provider.starts[0].delivery.profile_version==1 and provider.starts[0].delivery.delivery_key!="permanent-bro" and not provider.starts[0].request_id.is_empty(),"Phrase guidance preserves identity and cancellation while contributing to delivery identity.")
	events.clear()
	assert(synth.request("owner",2,"bro","shared phrase","shared",1,{"voice":"onyx"})=="queued")
	assert(synth.request("listener",2,"bro","shared phrase","shared",1,{"voice":"onyx"})=="duplicate")
	synth.cancel("owner")
	for frame in 8:await process_frame
	assert(events.size()==2 and events[0].status=="cancelled" and events[1].channel=="listener" and events[1].status=="ok")
	assert(int(provider.attempts["shared phrase"])==1,"Deduplication preserves remaining listeners when one conversation leaves.")
	events.clear();provider.held=true
	assert(synth.request("same-room",10,"bro","shared turn","exact-listener",1,{"voice":"onyx"})=="queued")
	assert(synth.request("same-room",11,"bro","shared turn","exact-listener",1,{"voice":"onyx"})=="duplicate")
	await process_frame
	var previous_cancellations:=provider.cancellations.size()
	synth.cancel_utterance("same-room",10)
	assert(events.size()==1 and events[0].serial==10 and events[0].status=="cancelled" and provider.cancellations.size()==previous_cancellations,"Canceling one serial keeps another listener's shared request alive.")
	provider.held=false
	for frame in 8:await process_frame
	assert(events.size()==2 and events[1].serial==11 and events[1].status=="ok" and int(provider.attempts["shared turn"])==1)
	events.clear()
	assert(synth.request("retry",3,"bro","retry","retry",1,{"voice":"onyx"})=="queued")
	for frame in 5:await process_frame
	assert(synth.cloud_pending.size()==1 and events.is_empty())
	synth.cloud_pending[0].ready_at=0
	for frame in 8:await process_frame
	assert(events.size()==1 and events[0].status=="ok" and int(provider.attempts.retry)==2)
	var retried: Array=provider.starts.filter(func(start: Dictionary):return start.text=="retry")
	assert(retried[0].request_id==retried[0].delivery.correlation_id and retried[0].delivery.retry_count==0,"First provider attempt keeps the stable job ID and zero retry count.")
	assert(retried[1].request_id!=retried[0].request_id and retried[1].delivery.correlation_id==retried[0].request_id and retried[1].delivery.retry_count==1,"A safe retry has a distinct provider ID linked to the original job.")
	events.clear()
	assert(synth.request("retry-cancel",4,"bro","retry cancel","retry-cancel",1,{"voice":"onyx"})=="queued")
	for frame in 5:await process_frame
	assert(synth.cloud_pending.size()==1)
	provider.held=true;synth.cloud_pending[0].ready_at=0
	for frame in 4:await process_frame
	var active_retry: String=provider.starts[-1].request_id
	assert(provider.starts[-1].delivery.retry_count==1)
	synth.cancel("retry-cancel")
	assert(provider.cancellations[-1]==active_retry and active_retry!=provider.starts[-1].delivery.correlation_id,"Cancellation targets the current provider retry ID.")
	provider.held=false
	for frame in 8:await process_frame
	assert(events.size()==1 and events[0].status=="cancelled","A canceled retry cannot publish late audio.")
	assert(synth.request("bad",4,"bro","invalid voice","bad",1,{"voice":{"id":"voice_fixed"},"voice_type":"prompt"})=="queued")
	for frame in 8:await process_frame
	assert(events[-1].status=="http_400" and int(provider.attempts["invalid voice"])==1,"Permanent provider rejection retains its exact failure class and is not retried.")
	assert(synth.last_failure.code=="http_400" and synth.last_failure.error=="invalid custom voice" and not str(synth.last_failure.request_id).is_empty(),"Provider failure diagnostics lost the reason or request identity.")
	assert(synth.active.is_empty(),"A failed OpenAI request must never activate the legacy process path.")
	events.clear()
	assert(synth.request("math-repair",6,"bro","Use V = IR.","math-repair",2,{"voice":"onyx"})=="queued")
	for frame in 16:await process_frame
	assert(events.size()==1 and events[0].status=="ok" and int(provider.attempts.get("Use V = IR.",0))==1 and int(provider.attempts.get("Use voltage equals current times resistance.",0))==1,"A rejected formula may be retried once in equivalent spoken form.")
	events.clear();provider.held=true
	assert(synth.request("cancel",5,"bro","late","cancel",1,{"voice":"onyx"})=="queued")
	await process_frame;synth.cancel("cancel")
	assert(events.size()==1 and events[0].status=="cancelled" and not provider.cancellations.is_empty())
	provider.held=false
	for frame in 8:await process_frame
	assert(events.size()==1 and synth.cloud_active.is_empty() and synth.cloud_keys.is_empty(),"Late cancelled results cannot resurrect playback.")
	events.clear()
	var lookahead:={"ok":true,"voice":"onyx","instructions":"Explain clearly.","projection":"lecture"}
	synth.prefetch_sentence("lecture-lookahead",0,"Next explanation",lookahead,func():return true)
	for frame in 6:await process_frame
	lookahead.whole_prefetch=true;lookahead.prefetch_turn="lecture-lookahead"
	assert(synth.request("lecture",500,"bro","Next explanation","next-explanation",2,lookahead)=="queued")
	for frame in 12:await process_frame
	assert(int(provider.attempts.get("Next explanation",0))==1 and events.size()==1 and events[0].status=="ok","Unchanged lecture text claims look-ahead audio without a second synthesis.")
	events.clear()
	var parts: Array[Dictionary]=[]
	synth.segment_completed.connect(func(channel,serial,key,stream,status,index,total,line):parts.append({"channel":channel,"status":status,"index":index,"total":total,"line":line}))
	var lecture_line:="The meter reads 2.5 volts. The next sentence has a transient mismatch. The current remains steady."
	assert(synth.request("lecture",501,"bro",lecture_line,"lecture-parts",2,{"voice":"onyx","lecture_parts":true})=="queued")
	for frame in 32:await process_frame
	assert(events.size()==1 and events[0].status=="ok" and parts.size()==3,"Verified lecture sentences must arrive independently and complete once.")
	assert(parts[0].line=="The meter reads 2.5 volts." and parts[1].line=="The next sentence has a transient mismatch." and parts[2].line=="The current remains steady.","Decimal points must not break sentences or change narration.")
	assert(int(provider.attempts.get("The next sentence has a transient mismatch.",0))==2 and int(provider.attempts.get("The meter reads 2.5 volts.",0))==1,"Retry only the mismatched sentence, including already-normalized prose.")
	events.clear();parts.clear()
	assert(synth.request("lecture",502,"bro","An earlier thought. The permanent mismatch remains. The unspoken tail.","lecture-permanent-mismatch",2,{"voice":"onyx","lecture_parts":true})=="queued")
	for frame in 32:await process_frame
	assert(events.size()==1 and events[0].status=="segments_partial" and parts.size()==3 and parts[0].status=="ok" and parts[1].status=="speech_transcript_mismatch" and parts[2].status=="ok","A permanent mismatch must preserve its exact failure and both independently verified neighboring sentences.")
	assert(int(provider.attempts.get("The permanent mismatch remains.",0))==2 and int(provider.attempts.get("The unspoken tail.",0))==1,"Bounded transcript recovery must stop retrying the failed part and still generate the later valid sentence once.")
	var player=preload("res://scripts/campus/academics/teacher_speech_player.gd")
	assert(player._caption_text({"teacher":"Mr. Bro","audio_failed":true,"stream":null},"Read this.").contains("text only"))
	assert(player._caption_text({"teacher":"Mr. Bro","audio_failed":false,"stream":null},"Read this.")=="Mr. Bro: Read this.")
	events.clear()
	for index in Synth.MAX_CLOUD_JOBS:
		assert(synth.request("queued",index+10,"bro","Bounded queue","bounded-%d"%index,0,{"voice":"onyx"})=="queued")
	assert(synth.request("queued",100,"bro","overflow","overflow",0,{"voice":"onyx"})=="busy")
	synth.clear_session();assert(synth.cloud_pending.is_empty() and synth.cloud_keys.is_empty())
	synth.queue_free();provider.queue_free();await process_frame
	print("VOICE_SPEECH_SCHEDULER PASS (concurrency, deduplication, retry, identity, cancellation, bounds)")
	quit()
