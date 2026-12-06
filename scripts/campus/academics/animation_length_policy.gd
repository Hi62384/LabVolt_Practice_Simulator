extends RefCounted
## Authoring targets, never playback truncation or a fixed-duration promise.
## Shared by the standalone workbench and every narrated lecture animation.
const DEFAULT_MODE := "brief"
const MODES := ["brief", "standard", "detailed"]
const DEFAULT_VOICE_SPEED := .85

static func normalize(value: Variant) -> String:
	return str(value) if value is String and value in MODES else DEFAULT_MODE

static func profile(mode: Variant, voice_speed: float = DEFAULT_VOICE_SPEED) -> Dictionary:
	var key := normalize(mode)
	var result: Dictionary
	match key:
		"standard":
			result = {"mode":key, "label":"Standard · about 30–50 seconds", "min_seconds":30, "max_seconds":50, "min_words":65, "target_words_min":65, "target_words_max":105, "max_words":125, "max_scenes":2}
		"detailed":
			result = {"mode":key, "label":"Detailed · about 50–90 seconds", "min_seconds":50, "max_seconds":90, "min_words":110, "target_words_min":110, "target_words_max":190, "max_words":210, "max_scenes":3}
		_:
			result = {"mode":key, "label":"Brief · about 15–30 seconds", "min_seconds":15, "max_seconds":30, "min_words":35, "target_words_min":35, "target_words_max":60, "max_words":75, "max_scenes":1}
	# Slower speech needs fewer words, not faster or prematurely cut playback.
	var factor := clampf(voice_speed, .65, 1.2) / DEFAULT_VOICE_SPEED
	for field in ["min_words", "target_words_min", "target_words_max", "max_words"]:
		result[field] = maxi(20, int(round(float(result[field]) * factor)))
	result.max_chars = mini(3200, int(result.max_words) * 12)
	result.voice_speed = clampf(voice_speed, .65, 1.2)
	return result

static func word_count(narration: String) -> int:
	# Count whitespace-separated words consistently, including pasted newlines.
	return RegEx.create_from_string("\\S+").search_all(narration).size()

static func accepts_narration(narration: String, mode: Variant, voice_speed: float = DEFAULT_VOICE_SPEED) -> bool:
	var limits := profile(mode, voice_speed)
	return word_count(narration) <= int(limits.max_words) and narration.length() <= int(limits.max_chars)

static func prompt_guidance(mode: Variant, exact_script: bool = false, voice_speed: float = DEFAULT_VOICE_SPEED) -> String:
	var limits := profile(mode, voice_speed)
	if exact_script:
		return "Preserve the supplied narration exactly. Its length overrides the approximate animation-length preference; never truncate words or speed up playback to meet a target.\n"
	return "Animation length: %s, approximately %d–%d seconds per narrated animation, not the whole lesson. Aim for %d–%d spoken words; maximum %d words and %d characters. Cover the requested cause, change and result with concise connected sentences, preserving necessary scientific conditions and technical names. Do not pad a shorter complete explanation, repeat introductions, or add a separate scene just to define a part. Use at most %d purposeful scene(s); synchronized views can share one scene with successive narration beats. Actual speech and inspection pauses determine playback length; these are authoring targets, not exact timestamps.\n" % [str(limits.mode), int(limits.min_seconds), int(limits.max_seconds), int(limits.target_words_min), int(limits.target_words_max), int(limits.max_words), int(limits.max_chars), int(limits.max_scenes)]

static func clarity_guidance() -> String:
	return "Use the correct technical name and a brief plain-language meaning together on first use. Do not replace a necessary term with an unnamed part or a vague metaphor; an analogy may support a definition but must not replace it. Identify each referenced visual by its label and, when helpful, its color or location. Distinguish a plotted curve from a similar physical symbol. Make each named object visible and readable by the start of its first referencing beat, with a focus or highlight that makes the reference unambiguous; do not delay its reveal while already describing it. An explicitly explained disappearance, such as a zero-current arrow, is valid. Explain only the prerequisites needed for the requested result.\n"
