extends RefCounted
## Permanent teaching choices. These weights select possibilities, never a sequence.
const VERSION := 1
const BASE_ACTIONS := {
	"explain":30.,"write_board":15.,"draw_board":13.,"erase_board":2.,
	"check":8.,"directed_question":7.,"work_example":12.,"prediction":5.,
	"analogy":7.,"personal_story":3.,"static_slide":6.,"comparison":5.,
	"misconception":5.,"physical_demo":3.,"teacher_example":4.
}
const BASE_EVENTS := {
	"practice":12.,"quiz":5.,"board":6.,"group":7.,"demonstration":5.,
	"mistake":5.,"teacher":4.,"mystery":3.,"duel":3.,"pass":4.,"race":4.,
	"pop_quiz":3.,"rapid_fire":3.,"memory":3.,"discussion":4.,"presentation":3.,
	"peer_tutoring":4.,"prediction":4.,"trivia":2.,"break":2.,"practical":3.,"entrepreneur":1.,"laps":1.
}
## Every established instructor has an authored profile, grounded in character_personas.
## Each row: action multipliers, event multipliers, event-frequency factor, specialty.
const TEACHERS := {
	"bill_nye":[{"draw_board":1.8,"prediction":2.5,"physical_demo":2.8,"personal_story":.5},{"demonstration":2.4,"prediction":2.6,"trivia":1.6},1.15,"test a scientific prediction against evidence"],
	"mr_apple":[{"personal_story":3.,"explain":1.4,"analogy":1.5,"directed_question":.6},{"discussion":2.5,"presentation":1.8,"race":.3},.8,"use a local-history example supported by the dossier"],
	"ms_clocks":[{"write_board":1.9,"work_example":1.7,"misconception":1.3,"personal_story":.3},{"practice":1.8,"memory":1.4,"teacher":1.4},.7,"check timing, units and measurement precision"],
	"mr_phillips":[{"work_example":1.8,"physical_demo":1.8,"directed_question":1.5},{"practical":2.,"demonstration":1.8,"board":1.4},.85,"diagnose the instrument or connection before changing it"],
	"mr_gusto":[{"analogy":1.7,"prediction":1.8,"physical_demo":2.,"personal_story":1.3},{"mystery":2.3,"prediction":2.,"discussion":1.5},1.2,"use an unexpected but scientifically accurate demonstration"],
	"mr_hamstrings":[{"analogy":1.8,"personal_story":1.7,"check":1.4},{"laps":3.,"race":1.6,"practice":1.4},1.15,"connect repeated practice to distance running"],
	"mr_allu":[{"write_board":2.,"work_example":2.,"draw_board":1.6,"directed_question":.45},{"practice":2.2,"board":1.5,"discussion":.4},.55,"work through a radio-repair example quietly and precisely"],
	"bill":[{"work_example":2.2,"write_board":1.7,"directed_question":1.7,"analogy":.5},{"teacher":2.,"board":1.7,"pop_quiz":1.7,"break":.3},.85,"justify every step as carefully as a workshop measurement"],
	"chad":[{"teacher_example":2.5,"analogy":1.7,"comparison":1.7,"personal_story":1.4},{"entrepreneur":4.,"duel":2.,"race":1.8,"peer_tutoring":.4},1.1,"evaluate a commercial application without replacing the lesson with hustle advice"],
	"brian":[{"directed_question":2.7,"misconception":2.5,"work_example":1.7,"personal_story":.3},{"rapid_fire":4.,"mistake":2.8,"practice":1.8,"discussion":.3},1.1,"find the common calculation error and fix it directly"],
	"ms_bird_heart":[{"check":2.,"analogy":1.8,"explain":1.4,"directed_question":.75},{"peer_tutoring":4.,"group":2.2,"discussion":1.8,"duel":.3},1.2,"help a hesitant learner reason through one manageable step"],
	"dr_volts":[{"physical_demo":3.4,"draw_board":2.3,"prediction":2.5,"teacher_example":2.},{"demonstration":3.2,"prediction":3.2,"trivia":1.8},1.3,"explain an interesting scientific phenomenon using observable evidence"],
	"stanley":[{"explain":1.7,"personal_story":2.,"write_board":1.5,"physical_demo":.2,"prediction":.4},{"break":4.,"practice":2.,"race":.1,"duel":.1,"quiz":.35},.5,"connect the method to historical mathematics or equipment"],
	"ms_rivera":[{"work_example":1.5,"static_slide":1.6,"comparison":1.4,"directed_question":.4},{"practice":2.4,"group":1.2,"discussion":.4},.55,"use a practical design decision and clear independent instructions"],
	"mr_blake":[{"physical_demo":2.6,"prediction":1.8,"analogy":1.7},{"demonstration":2.7,"prediction":2.,"mystery":1.8,"race":1.4},1.25,"get a safe electronic instrument working and explain the result"],
	"mr_stone":[{"work_example":2.3,"write_board":1.8,"directed_question":2.,"personal_story":.35},{"pop_quiz":3.5,"teacher":2.2,"board":1.8,"break":.2},1.1,"verify a calculation using professional engineering procedure"],
	"josh_wildes":[{"misconception":2.6,"comparison":2.,"directed_question":1.6},{"mistake":2.7,"mystery":2.,"discussion":1.5,"teacher":1.7},1.05,"test the hidden assumption in a logic argument"],
	"bradley":[{"draw_board":1.7,"write_board":1.6,"work_example":1.7,"personal_story":.7},{"board":1.8,"practice":1.8,"memory":1.5},.75,"document the connections and troubleshoot one change at a time"],
	"jeff":[{"work_example":2.,"directed_question":1.8,"misconception":1.6,"physical_demo":1.5},{"practice":2.,"teacher":1.8,"pop_quiz":1.5},.8,"apply a safe maintenance method to a realistic repair"],
	"mr_bro":[{"analogy":2.3,"check":1.7,"directed_question":1.8,"teacher_example":1.8},{"laps":4.,"race":2.,"duel":1.6,"group":1.4},1.25,"connect the concept to gym equipment or improved training technique"],
	"ms_lunch":[{"explain":1.5,"analogy":1.5,"work_example":1.3},{"practice":1.5,"discussion":1.5},.6,"explain a practical food-service process"]
}
static var derived_profiles: Dictionary = {}

static func for_character(character: Dictionary) -> Dictionary:
	var id := str(character.get("id",""))
	if derived_profiles.has(id) and not id.is_empty():return derived_profiles[id].duplicate(true)
	var actions := BASE_ACTIONS.duplicate()
	var events := BASE_EVENTS.duplicate()
	var factor := 1.
	var lens := "apply the concept to a familiar real situation"
	if TEACHERS.has(id):
		var row: Array = TEACHERS[id]
		for key in row[0]:actions[key] = float(actions.get(key,1.))*float(row[0][key])
		for key in row[1]:events[key] = float(events.get(key,1.))*float(row[1][key])
		factor = float(row[2]);lens = str(row[3])
	else:
		# Generated identities already persist their traits. Derive once, without AI.
		var traits: Dictionary = character.get("traits",{})
		var demonstrations := clampf(float(traits.get("demonstrations",.5)),0.,1.)
		var patience := clampf(float(traits.get("patience",.5)),0.,1.)
		var energy := clampf(float(traits.get("energy",.5)),0.,1.)
		var sociability := clampf(float(traits.get("sociability",.5)),0.,1.)
		actions.draw_board *= .5+demonstrations*1.5
		actions.physical_demo *= .3+demonstrations*2.
		actions.analogy *= .5+float(traits.get("creativity",.5))
		actions.directed_question *= .6+sociability
		actions.check *= .6+patience
		events.group *= .5+sociability
		events.peer_tutoring *= .4+patience*1.4
		events.race *= .3+energy*1.5
		events.break *= 1.7-energy
		factor = .55+.6*energy
		lens = str(character.get("interest",lens))
	var chances: Array[float] = []
	for chance in [.10,.20,.35,.50,.65]:chances.append(clampf(chance*factor,.03,.82))
	var custom := {"mr_bro":"laps","mr_hamstrings":"laps","chad":"entrepreneur","dr_volts":"prediction","stanley":"break","brian":"rapid_fire","mr_stone":"pop_quiz","ms_bird_heart":"peer_tutoring"}
	var result := {"version":VERSION,"actions":actions,"events":events,"event_chance":chances,
		"lens":lens,"custom_minisegment":"teacher_example","custom_event":custom.get(id,""),
		"custom_segment":lens,"repetition_penalty":.25}
	if not id.is_empty():derived_profiles[id] = result.duplicate(true)
	return result

static func event_probability(character: Dictionary,segments_since_event: int) -> float:
	var profile := for_character(character)
	return float(profile.event_chance[clampi(segments_since_event-1,0,4)])
