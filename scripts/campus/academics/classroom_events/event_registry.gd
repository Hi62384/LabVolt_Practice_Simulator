extends RefCounted
## Reusable gameplay executors with separately configured classroom activities.
## A label alone is not an implementation: variants configure turns, scoring,
## sharing, preview windows, time limits or a physical action in the executor.
const EVENTS := {
	"practice":{"executor":"practice","title":"Individual challenge","seconds":45.,"minimum":1},
	"quiz":{"executor":"quiz","title":"Classroom quiz","seconds":30.,"rounds":3,"minimum":2,"limit":1},
	"pop_quiz":{"executor":"quiz","title":"Pop quiz","seconds":35.,"rounds":1,"minimum":1,"limit":2},
	"rapid_fire":{"executor":"quiz","title":"Rapid-fire questions","seconds":15.,"rounds":3,"minimum":1,"limit":2},
	"trivia":{"executor":"quiz","title":"Scientific trivia","seconds":25.,"rounds":2,"minimum":1},
	"board":{"executor":"board","title":"Whiteboard problem","seconds":55.,"minimum":1,"board":true},
	"group":{"executor":"group","title":"Group assignment","seconds":65.,"minimum":2},
	"peer_tutoring":{"executor":"group","title":"Peer tutoring","seconds":70.,"minimum":2,"require_explanation":true},
	"entrepreneur":{"executor":"group","title":"Product design challenge","seconds":70.,"minimum":2,"require_explanation":true},
	"demonstration":{"executor":"demonstration","title":"Practical challenge","seconds":40.,"minimum":1,"board":true,"equipment":true},
	"practical":{"executor":"demonstration","title":"Practical challenge","seconds":40.,"minimum":1,"board":true,"equipment":true},
	"prediction":{"executor":"demonstration","title":"Prediction competition","seconds":35.,"minimum":1,"board":true,"equipment":true,"competitive":true},
	"mistake":{"executor":"mistake","title":"Find the mistake","seconds":40.,"minimum":1,"board":true},
	"teacher":{"executor":"teacher","title":"Beat the teacher","seconds":25.,"minimum":1,"board":true},
	"mystery":{"executor":"mystery","title":"Mystery circuit","seconds":45.,"minimum":1,"board":true},
	"duel":{"executor":"duel","title":"Whiteboard competition","seconds":50.,"minimum":2,"board":true},
	"pass":{"executor":"pass","title":"Pass the solution","seconds":50.,"minimum":1,"board":true},
	"race":{"executor":"race","title":"Classroom speed race","seconds":40.,"minimum":2,"board":true},
	"memory":{"executor":"memory","title":"Memory challenge","seconds":40.,"preview_seconds":7.,"minimum":1},
	"discussion":{"executor":"discussion","title":"Class discussion","seconds":60.,"minimum":1},
	"presentation":{"executor":"discussion","title":"Student explanations","seconds":65.,"minimum":1,"turns":true},
	"break":{"executor":"break","title":"Short break","seconds":20.,"minimum":1,"limit":2},
	"laps":{"executor":"laps","title":"Ten classroom laps","seconds":150.,"minimum":1,"limit":1}
}
static var additions: Dictionary={}

static func get_event(id: String) -> Dictionary:
	return EVENTS.get(id,additions.get(id,{})).duplicate(true)

static func ids() -> Array:
	return EVENTS.keys()+additions.keys()

static func register(id: String,configuration: Dictionary) -> bool:
	if id.is_empty() or id.length()>48 or EVENTS.has(id) or additions.size()>=24:return false
	var executor:=str(configuration.get("executor",""))
	if executor not in ["practice","quiz","board","group","demonstration","mistake","teacher","mystery","duel","pass","race","memory","discussion","break","laps"]:return false
	var seconds: Variant=configuration.get("seconds")
	if not (seconds is float or seconds is int) or not is_finite(float(seconds)) or float(seconds)<10. or float(seconds)>150.:return false
	if int(configuration.get("minimum",1)) not in range(1,33):return false
	additions[id]=configuration.duplicate(true)
	return true

static func permitted(id: String,participants: int,has_board: bool,counts: Dictionary,teacher: String="") -> bool:
	var item:=get_event(id)
	if item.is_empty() or participants<int(item.get("minimum",1)):return false
	if item.get("board",false) and not has_board:return false
	if item.has("limit") and int(counts.get(id,0))>=int(item.limit):return false
	if id=="laps" and teacher not in ["mr_bro","mr_hamstrings"]:return false
	if id=="entrepreneur" and teacher!="chad":return false
	return true
