extends SceneTree
## Pure deterministic contract tests. No provider calls or acoustic-quality claims.
const Narration=preload("res://scripts/campus/academics/animation_narration.gd")
const Speech=preload("res://scripts/campus/academics/character_speech.gd")
var checks:=0
var failures: Array[String]=[]

func _initialize() -> void:call_deferred("run")
func check(value: bool,message: String) -> void:
	checks+=1
	if not value:failures.append(message);push_error(message)

func run() -> void:
	var parts: Array=["Watch the wheel turn.","The axle turns with it.","Both complete one turn together."]
	var text:=" ".join(parts)
	var plan:=Narration.plan(parts,[0,0,0],text)
	check(plan.size()==1 and plan[0].text==text and plan[0].parts==[0,1,2],"Three visual cues retain exact text in one continuous utterance")
	var independent:=Narration.plan(parts,[0,0,0],text,true)
	check(independent.size()==parts.size() and independent.map(func(value):return value.text)==parts and independent.map(func(value):return value.parts)==[[0],[1],[2]],"Exact imported speech preserves each cue without inserting pauses")
	var held:=Narration.plan(parts,[800,0,0],text)
	check(held.size()==2 and held[0].parts==[0] and held[1].parts==[1,2],"Only an explicit inspection pause creates a speech boundary")
	check(Narration.plan(parts,[0,0,0],text+" Extra words.").is_empty(),"Mismatched narration cannot be silently truncated")
	check(Narration.plan(parts,[0,-1,0],text).is_empty(),"Invalid pause durations are rejected")
	var long_parts: Array=[]
	for index in 12:long_parts.append("Section %d. "%index+"A detailed sentence describes the moving object and its visible result. ".repeat(3).strip_edges())
	var pauses: Array=[];pauses.resize(long_parts.size());pauses.fill(0)
	var long_plan:=Narration.plan(long_parts,pauses," ".join(long_parts))
	check(long_plan.size()>1 and long_plan.size()<long_parts.size(),"Long scenes group multiple cues into bounded utterances")
	check(long_plan.all(func(value):return str(value.text).length()<=Speech.MAX_PART_TEXT) and " ".join(long_plan.map(func(value):return value.text))==" ".join(long_parts),"Long grouping preserves complete text and the existing provider limit")
	var estimated:=Narration.align(parts,12.)
	check(estimated.alignment_source=="measured_utterance_estimated_cues" and not estimated.alignment_measured,"Text estimates are never mislabeled as measured cue timestamps")
	check(is_equal_approx(float(estimated.durations.reduce(func(a,b):return a+b,0.)),12.) and estimated.durations.all(func(value):return value>0.),"Estimated cues partition the measured audio exactly without gaps")
	var first:=str(parts[0]).length()+1
	var second:=first+str(parts[1]).length()+1
	var metadata:={"kind":"character_offsets","text":text,"points":[{"offset":0,"seconds":0.},{"offset":first,"seconds":3.},{"offset":second,"seconds":8.},{"offset":text.length(),"seconds":12.}]}
	var measured:=Narration.align(parts,12.,metadata)
	check(measured.starts==[0.,3.,8.] and measured.durations==[3.,5.,4.] and measured.alignment_measured,"Provider cue timestamps take precedence over proportional estimates")
	var wrong:=metadata.duplicate(true);wrong.text="Different spoken words."
	check(not Narration.align(parts,12.,wrong).alignment_measured,"A timestamp map for different narration cannot claim exact alignment")
	wrong=metadata.duplicate(true);wrong.points[2].seconds=2.
	check(not Narration.align(parts,12.,wrong).alignment_measured,"Nonmonotonic provider timestamps are rejected")
	wrong=metadata.duplicate(true);wrong.points.pop_at(1)
	check(not Narration.align(parts,12.,wrong).alignment_measured,"Incomplete provider mapping is reported as an estimate")
	wrong=metadata.duplicate(true);wrong.points[-1].seconds=20.
	check(not Narration.align(parts,12.,wrong).alignment_measured,"Provider timestamps beyond actual PCM duration are rejected")
	check(Narration.align(parts,NAN).is_empty() and Narration.align(parts,-2.).is_empty(),"Nonfinite and negative audio duration cannot create a timeline")
	var script:="Voltage is 12.5 V, current is -0.25 A, and charge is 30 μC. ".repeat(8).strip_edges()
	var pages:=Narration.subtitle_pages(script,140)
	check(pages.size()>1 and " ".join(pages.map(func(value):return value.text))==script,"Bounded subtitles preserve all mathematical values, units and words")
	check(pages.all(func(value):return str(value.text).length()<=140),"Subtitle chunks stay readable rather than displaying the whole narration")
	check(Narration.subtitle_at(pages,0.,20.)==pages[0].text and Narration.subtitle_at(pages,20.,20.)==pages[-1].text,"Initial and endpoint subtitles match the current audio interval")
	for page in pages:
		check(Narration.subtitle_at(pages,(float(page.start)+float(page.end))*.5*20.,20.)==page.text,"Each subtitle page follows the same source clock")
	print("ANIMATION_WORLD_NARRATION ","PASS" if failures.is_empty() else "FAIL"," checks=",checks)
	quit(0 if failures.is_empty() else 1)
