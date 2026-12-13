extends RefCounted
## Authored playtest topic multipliers, independent of the selected test setting.
## Unknown / newly added curricula use a neutral factor, never a week-number bonus.
const Record = preload("res://scripts/campus/academics/record_metadata.gd")
const TOPIC_FACTORS := {
	"ELM253": [1.0,1.15,1.2,1.3,1.45,1.65,1.55,1.6,1.4,1.6,1.2],
	"ETY155": [1.0,1.0,1.1,1.15,1.2,1.4,1.25,1.55,1.65,1.65,1.5,1.8],
	"DGS266": [1.0,1.1,1.15,1.4,1.5,1.5,1.65,1.8],
	"MTH147": [1.0,1.2,1.3,1.55,1.4,1.5,1.55,1.65,1.6],
	"MTH255": [1.15,1.55,1.2,1.45,1.6,1.8,1.4,1.5,1.25,1.65],
}
static func topic_factor(course: String,week: int) -> float:
	var factors: Array=TOPIC_FACTORS.get(course,[])
	return float(factors[week-1]) if week>0 and week<=factors.size() else 1.0

static func eligible(record: Dictionary) -> bool:
	return Record.is_official_result(record) and str(record.get("kind","lecture"))=="lecture"

static func amount(mark: float,difficulty: int,topic: float=1.0,lesson: bool=false) -> int:
	if not is_finite(mark) or not is_finite(topic):return 0
	return roundi((10.0 if lesson else 60.0)*clampf(mark,0.0,100.0)/100.0*float(clampi(difficulty,0,4)+1)*clampf(topic,1.0,3.0))
