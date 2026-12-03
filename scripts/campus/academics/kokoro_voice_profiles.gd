extends RefCounted
## Local identities are independent of approved cloud voice identities.
## The versioned table and scoped-ID selection are stable across sessions.
## These are candidate blends, not acoustically auditioned assignments.
const Design=preload("res://scripts/campus/academics/character_voice_design.gd")
const MODEL:="kokoro-v1.0-int8-onnx-0.6.1-labvolt2"
const VERSION:=1
const AUTHORED:={
	"mr_bro":["am_onyx","am_michael",.28],
	"dr_volts":["am_echo","am_puck",.32],
	"chad":["am_fenrir","am_michael",.24],
	"mr_stone":["am_onyx","am_fenrir",.15],
	"ms_bird_heart":["af_heart","af_sarah",.20],
	"bill_nye":["am_michael","am_echo",.37],
	"mr_apple":["am_michael","am_onyx",.42],
	"ms_clocks":["af_sarah","af_kore",.30],
	"mr_phillips":["am_echo","am_michael",.42],
	"mr_gusto":["am_puck","am_liam",.26],
	"mr_hamstrings":["am_fenrir","am_onyx",.32],
	"mr_allu":["am_liam","am_echo",.21],
	"bill":["am_michael","am_fenrir",.28],
	"brian":["am_eric","am_echo",.21],
	"stanley":["am_onyx","am_echo",.55],
	"ms_rivera":["af_bella","af_sarah",.36],
	"mr_blake":["am_puck","am_fenrir",.38],
	"josh_wildes":["am_liam","am_puck",.25],
	"bradley":["am_eric","am_michael",.34],
	"jeff":["am_onyx","am_eric",.27],
	"ms_lunch":["af_kore","af_heart",.34]
}
const FEMALE:=["af_heart","af_bella","af_sarah","af_kore","af_nova","af_aoede"]
const MALE:=["am_onyx","am_michael","am_echo","am_puck","am_fenrir","am_liam","am_eric"]

static func resolve(person: Dictionary) -> Dictionary:
	var id:=str(person.get("id",""))
	if id.is_empty() or person.get("identity_scope","")=="public":return {"ok":false,"error":"Local character identity unavailable."}
	var identity:=Design.draft(person)
	if identity.is_empty():return {"ok":false,"error":"Local character voice design unavailable."}
	var blend: Array=AUTHORED.get(id,[])
	if blend.is_empty():
		var digest: PackedByteArray=(str(person.get("voice_scope",""))+":"+id).sha256_buffer()
		var presentation:=str(identity.get("vocal_presentation","androgynous"))
		var pool: Array=FEMALE if presentation=="feminine" or (presentation=="androgynous" and int(digest[0])%2==0) else MALE
		var a:=int(digest[1])%pool.size()
		var b:=(a+1+int(digest[2])%(pool.size()-1))%pool.size()
		blend=[pool[a],pool[b],.15+float(int(digest[3])%36)*.01]
	return {"ok":true,"provider":"kokoro","model":MODEL,"voice":blend[0],"voice_type":"preset","character_id":id,"profile_version":VERSION,"identity":identity,
		"local_voice":{"base":blend[0],"secondary":blend[1],"mix":blend[2],"lang":"en-us","profile_version":VERSION}}
