extends RefCounted
## Session-only admission ledger. Reservations are deliberately conservative
## estimates, not a provider-enforced billing limit. No API keys or text retained.
const Pricing=preload("res://scripts/campus/ai/model_pricing.gd")
const MAX_LIMIT_NANO:=1000000000000
var limit_nano:int=0
var reservations:Dictionary={}
var known_nano:int=0
var uncertain_nano:int=0
var unknown_requests:int=0
var blocked_requests:int=0
var groups:Dictionary={}

static func estimate(model: String,purpose: String,payload: Dictionary={},seconds: float=-1.,tier: String="standard") -> int:
	# UTF-8 bytes plus envelope allowance overestimate normal text token counts.
	# Vision/image generation and custom voice creation have no reliable bound
	# in this transport; a configured limit rejects those unpriced operations.
	if purpose in ["moderation","model_catalog","connection_check"]:return 0
	if purpose in ["image","image_generation","voice_creation"]:return -1
	var bytes:=JSON.stringify(payload).to_utf8_buffer().size()+512
	var output:=int(payload.get("max_output_tokens",payload.get("max_completion_tokens",0)))
	var rate:=Pricing.pricing(model,purpose,tier,bytes)
	match str(rate.get("basis","")):
		"tokens":
			if output<=0:return -1
			var input_rate:=maxf(float(rate.input),maxf(float(rate.get("write_30m",0.)),float(rate.get("write_12h",0.))))
			return ceili((bytes*input_rate+output*float(rate.output))*1000.)
		"characters":
			return ceili(float(str(payload.get("input","")).length())*float(rate.rate)*1000.)
		"minute","minute_estimate":
			var duration:=seconds if purpose=="stt" else 180.
			if duration<0.:return -1
			return ceili(duration*float(rate.rate)*1000000000./60.)
		"audio_tokens":
			# A policy allowance, not a documented provider maximum.
			return ceili((bytes*float(rate.text_input)+16000.*float(rate.text_output)+18000.*(float(rate.audio_input)+float(rate.audio_output)))*1000.)
	return -1

func reserved_nano() -> int:
	var total:=0
	for row: Dictionary in reservations.values():total+=maxi(0,int(row.estimate))
	return total

func admit(id: String,amount: int,subsystem: String,free: bool=false) -> Dictionary:
	if id.is_empty() or reservations.has(id):return {"ok":false,"code":"duplicate_request","error":"A request with this ID is already active.","retryable":false}
	var unknown_pending:=false
	for row: Dictionary in reservations.values():
		if not row.free and int(row.estimate)<0:unknown_pending=true;break
	if limit_nano>0 and not free:
		var unavailable:=amount<0 or unknown_requests>0 or unknown_pending
		if unavailable or known_nano+uncertain_nano+reserved_nano()+amount>limit_nano:
			blocked_requests+=1
			return {"ok":false,"code":"session_budget_unpriced" if unavailable else "session_budget_reached","error":"The session has unpriced usage or this request cannot be estimated safely. Review the spending limit in AI settings." if unavailable else "The estimated session API spending limit would be exceeded. Review the limit in AI settings.","retryable":false}
	reservations[id]={"estimate":amount,"subsystem":subsystem.left(80),"free":free}
	return {"ok":true}

func settle(id: String,cost: int,status: int=0,canceled: bool=false,retries: int=0) -> void:
	if not reservations.has(id):return
	var row: Dictionary=reservations[id]
	reservations.erase(id)
	var group: Dictionary=groups.get_or_add(row.subsystem,{"requests":0,"priced_nano":0,"uncertain_nano":0,"unknown":0,"canceled":0,"retries":0})
	group.requests+=1
	group.canceled+=int(canceled)
	group.retries+=maxi(0,retries)
	if row.free:return
	if cost>=0:
		known_nano+=cost;group.priced_nano+=cost
	elif status in [400,401,403,404,429]:
		return
	elif int(row.estimate)>=0:
		uncertain_nano+=int(row.estimate);group.uncertain_nano+=int(row.estimate)
	else:
		unknown_requests+=1;group.unknown+=1

func diagnostics() -> Dictionary:
	return {"limit_nano":limit_nano,"priced_nano":known_nano,"uncertain_nano":uncertain_nano,"reserved_nano":reserved_nano(),"unpriced_requests":unknown_requests,"blocked_requests":blocked_requests,"by_subsystem":groups.duplicate(true),"note":"Local estimated admission guard, not a provider invoice or guaranteed hard dollar cap. Unknown-price operations are blocked when enabled. Actual prices, usage and charges outside this process can differ."}
