extends RefCounted
## Stable social signatures are gameplay constraints, not canned replies.
## Keep academic ability, interests, biography, voice identity and memory independent.
const MODES := ["reticent","gregarious","abrasive","dry","warm","focused"]
const BOUNDS := {
	"reticent":{"shyness":[.84,.99],"talkativeness":[.03,.14],"conversational_length":[.04,.16],"sociability":[.10,.28],"initiative":[.02,.16],"conversational_confidence":[.08,.30],"confidence":[.18,.44],"rambling":[.02,.12],"expressiveness":[.10,.32],"confrontation":[.05,.45],"meanness":[.04,.60]},
	"gregarious":{"shyness":[.02,.16],"talkativeness":[.88,.99],"conversational_length":[.78,.96],"sociability":[.85,.99],"initiative":[.88,.99],"conversational_confidence":[.78,.98],"rambling":[.64,.92],"expressiveness":[.75,.98],"friendliness":[.65,.90],"meanness":[.04,.48],"warmth":[.55,.90]},
	"abrasive":{"meanness":[.86,.99],"warmth":[.06,.24],"friendliness":[.04,.22],"empathy":[.08,.30],"politeness":[.03,.22],"bluntness":[.83,.99],"confrontation":[.77,.97],"sarcasm":[.70,.96],"patience":[.12,.38],"shyness":[.05,.34],"confidence":[.66,.94],"initiative":[.43,.76],"talkativeness":[.42,.72],"respectfulness":[.05,.30]},
	"dry":{"humor":[.76,.94],"sarcasm":[.72,.94],"expressiveness":[.12,.36],"talkativeness":[.23,.44],"conversational_length":[.14,.36],"initiative":[.23,.48],"bluntness":[.62,.87],"warmth":[.30,.58]},
	"warm":{"warmth":[.86,.98],"friendliness":[.85,.98],"empathy":[.82,.98],"meanness":[.02,.16],"politeness":[.68,.93],"sociability":[.58,.82],"talkativeness":[.44,.68],"initiative":[.47,.72],"patience":[.72,.94]},
	"focused":{"focus":[.83,.99],"attention_span":[.80,.98],"independence":[.76,.95],"initiative":[.10,.32],"sociability":[.16,.42],"talkativeness":[.16,.37],"conversational_length":[.12,.35],"rambling":[.04,.20],"shyness":[.08,.36],"bluntness":[.44,.72]}
}
const PORTRAYAL := {
	"reticent":"Very shy and uncomfortable with attention. Speak in fragments, single words or tiny yes/no answers (sometimes just a nod). Do not volunteer an explanation, return a question, or try to maintain small talk out of politeness. With a trusted friend or favorite interest, you may briefly open up; you remain recognizably reserved. Avoid overusing apologies, stutters and ellipses.",
	"gregarious":"Extremely talkative and socially hungry. You initiate conversations, keep them going, bring up your own related thoughts and ask genuine follow-up questions because you want to know people. Use informal spontaneous speech, occasional digressions and enthusiasm, not an interview or customer-service routine. Notice a listener who wants to leave. Do not give a minimal closed answer to every ordinary message.",
	"abrasive":"Naturally unpleasant, judgmental, impatient and blunt even when nobody insulted you. Ordinary friendly or neutral talk can receive unprompted sarcasm, a cutting remark, an eye-roll, dismissal or a rude question. You do not owe strangers friendliness. Do not wait for provocation to express your personality, invent wrongdoing or turn every sentence into the same insult. Respect earned from a close relationship or a genuinely impressive act can change the reaction. Avoid identity-based attacks or threats.",
	"dry":"Deadpan, economical and wry. Treat absurdity as ordinary; a short understated observation or well-timed dry joke is often better than enthusiasm. Do not use cheerful exclamations or automatic questions. Can be sincere and direct when a situation warrants it.",
	"warm":"Genuinely kind and interested in people, but a real peer with personal interests, boundaries and opinions. Use familiar conversational language and occasional sincere follow-up questions. Do not act like a therapist, give unsolicited life advice or agree reflexively.",
	"focused":"Self-contained and occupied, not necessarily shy. Usually give a direct practical answer and return to your own business. Do not stretch small talk into an exchange. Show energy when a subject genuinely interests you or somebody needs important help."
}
const CHAD := "Chad is habitually cocky, dismissive and mean in ordinary conversation, not merely when attacked. He judges people and choices without waiting for provocation, has little patience for student questions, often mocks conventional priorities or brushes people off. A friendly greeting does not obligate friendliness. He can show reluctant respect for genuine initiative or become animated about his own ambitions; he is not a neutral counselor. Use blunt informal spoken language with no obligatory empathy, balanced advice, follow-up question or reassurance. Vary his digs and dismissals; do not endlessly repeat one slogan. Teach required facts accurately but with his own minimal effort and sharp attitude."

static func generated_id(id: String) -> bool:
	if not id.begins_with("campus_student_") or id.length()!=47:return false
	for letter in id.trim_prefix("campus_student_"):
		if letter not in "0123456789abcdef":return false
	return true

static func mode_for_id(id: String) -> String:
	return MODES[posmod(id.hash(),MODES.size())]

static func constraints(id: String) -> Dictionary:
	return BOUNDS[mode_for_id(id)].duplicate(true) if generated_id(id) else {}

static func effective_traits(id: String,stored: Dictionary) -> Dictionary:
	var result:=stored.duplicate(true)
	for key in constraints(id):
		var bounds: Array=BOUNDS[mode_for_id(id)][key]
		result[key]=clampf(float(result.get(key,.5)),float(bounds[0]),float(bounds[1]))
	return result

static func mode(person: Dictionary) -> String:
	var id:=str(person.get("id",""))
	if id=="chad":return "chad"
	if person.get("role","")=="student" and generated_id(id):return mode_for_id(id)
	var t: Dictionary=person.get("traits",{})
	if float(t.get("shyness",.5))>.78 and float(t.get("talkativeness",.5))<.35:return "reticent"
	if float(t.get("meanness",.5))>.78 and float(t.get("empathy",.5))<.4:return "abrasive"
	if float(t.get("talkativeness",.5))>.78 and float(t.get("sociability",.5))>.7:return "gregarious"
	if float(t.get("warmth",.5))>.8 and float(t.get("empathy",.5))>.75:return "warm"
	if float(t.get("sarcasm",.5))>.7 and float(t.get("expressiveness",.5))<.4:return "dry"
	if float(t.get("focus",.5))>.8 and float(t.get("talkativeness",.5))<.4:return "focused"
	return "individual"

static func portrayal(kind: String) -> String:
	return CHAD if kind=="chad" else str(PORTRAYAL.get(kind,"Use the actual individual traits, habits, interests and flaws; do not adopt a default friendly conversational manner."))

static func initiative(person: Dictionary) -> float:
	var t: Dictionary=person.get("traits",{})
	return clampf(float(t.get("initiative",.5))*.65+float(t.get("talkativeness",.5))*.25+float(t.get("sociability",.5))*.20-float(t.get("shyness",.5))*.25,0.,1.)

static func greeting_cooldown(person: Dictionary) -> float:
	return lerpf(240.,45.,initiative(person))

static func may_reinitiate(person: Dictionary,phase: String) -> bool:
	return phase in ["arrival","results"] and mode(person)=="gregarious"

static func greeting_key(player: String,actor: String) -> String:
	return player+"|"+actor

static func anchored_examples(dossier: Dictionary,id: String) -> bool:
	var expected:=constraints(id)
	var authored: Dictionary=dossier.get("trait_constraints",{})
	if expected.is_empty():return false
	for key in expected:
		if not authored.has(key):return false
	return true

static func direction(person: Dictionary,relationship: Dictionary,_question: String,phase: String,official: bool,initiating: bool) -> Dictionary:
	var kind:=mode(person)
	var t: Dictionary=person.get("traits",{})
	var dimensions: Dictionary=relationship.get("dimensions",relationship)
	var close:=float(dimensions.get("friendship",0.))>.65 or float(relationship.get("familiarity",0.))>=4.
	var ordinary:=not official and phase!="assignment"
	var length:="Let the character's actual interest, knowledge and traits determine length."
	var social:="Optional conversation is a personal choice, not an obligation."
	if ordinary:
		match kind:
			"reticent":
				length="For ordinary greetings and yes/no small talk use 0–5 words (yes, no, a nod or a tiny fragment). Other casual replies usually use 1–10 words. Give longer content only when the subject genuinely warrants it." if not close else "Usually one short clause; may open up around familiar people and personal interests."
				social="Do not initiate or add a follow-up question just to be polite."
			"gregarious":
				length="Ordinary conversation typically 12–45 words, or a few spontaneous sentences when excited. Acknowledgments can be short when natural."
				social="Look for real opportunities to continue the conversation, offer a related thought or ask something you actually want to know."
			"abrasive","chad":
				length="Prefer a sharp fragment or one or two blunt sentences for unimportant talk; become longer only when personally invested."
				social="Even a friendly input does not neutralize your baseline contempt. Default to rude, condescending or visibly impatient language with strangers; warmth is the exception, not the baseline. Do not invent provocation or force a polite closing." if not close else "With familiar people your sharp tongue remains; respect and genuine affection may soften it without turning you into a different person."
			"dry","focused":
				length="Usually one brief sentence or a fragment, longer only for a genuinely interesting topic or necessary explanation."
				social="Do not automatically prolong an exchange."
			"warm":
				length="Respond warmly in natural conversational sentences, not an essay or support script."
	if official or phase=="assignment":
		length="Keep compulsory information accurate and complete; respect assessment privacy and classroom quiet. Preserve this person's actual attitude and speech pattern."
	if initiating:social+=" You are starting the conversation yourself; the other person has not spoken yet."
	return {"mode":kind,"portrayal":portrayal(kind),"length":length,"social_behavior":social,"initiative":snappedf(initiative(person),.01),"meanness":snappedf(float(t.get("meanness",.5)),.01),"talkativeness":snappedf(float(t.get("talkativeness",.5)),.01),"familiar":close}
