class_name VoicePick
extends RefCounted

## Pure TTS voice picking (ported from the web voice logic):
## gender is guessed from voice-name markers (female checked
## before male, short names only as whole words so "Samantha"
## is not a "Sam" and "Alexander" is not an "Alexa"), quality
## markers raise/lower the score, voices are filtered by
## language prefix, and a gender match dominates quality.
## No DisplayServer calls here — AudioDirector feeds it the
## platform voice list, tests feed it fixtures.
##
## Web-export honesty: on the web build DisplayServer TTS maps
## to the browser's speechSynthesis voices, which differ per
## browser/OS and may expose no gendered or enhanced voices at
## all; the pick then degrades to best-quality same-language
## voice plus pitch compensation, and the procedural blip /
## user://audio recordings remain the fallback.

const FEMALE_MARKERS := [
	"female", "woman", "girl",
	"milena", "katya", "ekaterina", "catherine", "katerina", "elena",
	"anna", "maria", "olga", "tatiana", "tatyana", "irina", "natalia",
	"natalya", "svetlana", "yulia", "julia", "alena", "viktoria",
	"victoria", "daria", "anastasia", "oksana", "larisa", "galina",
	"valentina", "nina", "vera", "lyudmila", "marina", "oksana",
	"samantha", "karen", "moira", "fiona", "tessa", "veena", "zira",
	"aria", "jenny", "michelle", "susan", "linda", "heather", "zira",
	"alice", "amelie", "audrey", "aurelie", "carmit", "damayanti",
	"ellen", "ioana", "joana", "kanya", "kyoko", "lana", "laura",
	"lekha", "luciana", "magda", "mariska", "mei-jia", "melina",
	"monica", "nora", "paulina", "sara", "sarah", "satu", "sin-ji", "soledad",
	"tina", "yelda", "yuna", "zosia", "zuzana",
	"eva", "mia", "zoe", "amy", "sue", "kim", "ira", "anya", "masha",
	"liza", "sonya", "ksenia", "polina", "varvara", "sofia", "sophia",
]
const MALE_MARKERS := [
	"male", "man", "boy",
	"yuri", "pavel", "dmitri", "dmitry", "ivan", "alexander",
	"mikhail", "sergey", "sergei", "andrei", "andrey", "nikolai",
	"nikolay", "boris", "vladimir", "alexey", "alexei", "igor",
	"oleg", "victor", "viktor", "anton", "artem", "maxim", "egor",
	"grigory", "vasily", "fedor", "fyodor", "stepan", "timofey",
	"daniel", "david", "james", "john", "michael", "christopher",
	"george", "richard", "thomas", "mark", "paul", "steven",
	"brian", "kevin", "ryan", "aaron", "arthur", "fred", "gordon",
	"jorge", "juan", "luca", "magnus", "mateusz", "oskar", "rishi",
	"sinan", "stefan", "markus", "tarik", "xander", "yannick",
	"guy", "tom", "sam", "tim", "bob", "ben", "max", "leo", "ian",
	"oleg", "lev", "gleb", "sasha", "misha", "vanya", "kolya",
]

## Markers this short (or in this set) only count as whole words.
const SHORT_MARKER_MAX := 4

const QUALITY_BONUS := {
	"premium": 40, "enhanced": 35, "siri": 30, "neural": 30,
	"natural": 25, "google": 15, "microsoft": 10,
}
const QUALITY_PENALTY := {
	"compact": -30, "eloquence": -25, "espeak": -40, "novelty": -20,
}

## Per-hero voice profiles: Bram low male; the women varied.
## pitch/rate are TTS multipliers around 1.0.
const PROFILES := {
	"hero_lyra": {"gender": "female", "pitch": 1.08, "rate": 1.0},
	"hero_bram": {"gender": "male", "pitch": 0.72, "rate": 0.92},
	"hero_nyx": {"gender": "female", "pitch": 0.94, "rate": 0.96},
	"hero_sella": {"gender": "female", "pitch": 1.14, "rate": 1.04},
	"hero_mira": {"gender": "female", "pitch": 1.2, "rate": 0.98},
}

static func _tokens(name: String) -> Array[String]:
	var result: Array[String] = []
	var current := ""
	for i in range(name.length()):
		var ch := name.substr(i, 1).to_lower()
		if (ch >= "a" and ch <= "z") or ch == "-":
			current += ch
		else:
			if not current.is_empty():
				result.append(current)
			current = ""
	if not current.is_empty():
		result.append(current)
	return result

static func _marker_matches(marker: String, lowered: String, tokens: Array[String]) -> bool:
	if marker.length() <= SHORT_MARKER_MAX:
		return tokens.has(marker)
	return lowered.contains(marker)

## "female" / "male" / "" (unknown). Female is checked first:
## several female names contain male-looking substrings.
static func gender_of_name(name: String) -> String:
	var lowered := name.to_lower()
	var tokens := _tokens(name)
	for marker in FEMALE_MARKERS:
		if _marker_matches(str(marker), lowered, tokens):
			return "female"
	for marker in MALE_MARKERS:
		if _marker_matches(str(marker), lowered, tokens):
			return "male"
	return ""

static func quality_score(name: String) -> int:
	var lowered := name.to_lower()
	var score := 0
	for marker in QUALITY_BONUS.keys():
		if lowered.contains(str(marker)):
			score += int(QUALITY_BONUS[marker])
	for marker in QUALITY_PENALTY.keys():
		if lowered.contains(str(marker)):
			score += int(QUALITY_PENALTY[marker])
	return score

static func _language_matches(voice_language: String, wanted_language: String) -> bool:
	if wanted_language.is_empty():
		return true
	var voice_lang := voice_language.to_lower().replace("_", "-")
	var wanted := wanted_language.to_lower().replace("_", "-")
	if voice_lang.is_empty():
		return false
	return voice_lang == wanted or voice_lang.begins_with(wanted + "-") \
		or wanted.begins_with(voice_lang + "-") \
		or voice_lang.substr(0, 2) == wanted.substr(0, 2)

## Pick the best voice for a language + wanted gender.
## voices: [{id, name, language}]. Gender match dominates
## (+1000), unknown gender beats a mismatch (+100), then
## quality, then exact-locale prefix. Returns {} when no
## voice speaks the language at all.
static func pick(voices: Array, language: String, wanted_gender: String) -> Dictionary:
	var best: Dictionary = {}
	var best_score := -1000000
	for voice_value in voices:
		if typeof(voice_value) != TYPE_DICTIONARY:
			continue
		var voice: Dictionary = voice_value
		var voice_language := str(voice.get("language", ""))
		if not _language_matches(voice_language, language):
			continue
		var voice_name := str(voice.get("name", ""))
		if voice_name.is_empty():
			voice_name = str(voice.get("id", ""))
		var gender := gender_of_name(voice_name)
		var score := quality_score(voice_name)
		if not wanted_gender.is_empty():
			if gender == wanted_gender:
				score += 1000
			elif gender.is_empty():
				score += 100
		var wanted := language.to_lower().replace("_", "-")
		var voice_lang := voice_language.to_lower().replace("_", "-")
		if not wanted.is_empty() and voice_lang.begins_with(wanted):
			score += 20
		# Deterministic tiebreak on name so picks are stable.
		if score > best_score or (score == best_score and not best.is_empty() \
				and voice_name < str(best.get("name", ""))):
			best_score = score
			best = {
				"id": str(voice.get("id", "")), "name": voice_name,
				"language": voice_language, "gender": gender,
				"gender_matched": not wanted_gender.is_empty() and gender == wanted_gender,
				"score": score,
			}
	return best

## Pitch/rate compensation when the only available voice has
## the wrong gender: a male hero on a female voice drops pitch
## hard; a female hero on a male voice rises.
static func compensation(wanted_gender: String, actual_gender: String) -> Dictionary:
	if wanted_gender == "male" and actual_gender == "female":
		return {"pitch_factor": 0.62, "rate_factor": 0.94}
	if wanted_gender == "female" and actual_gender == "male":
		return {"pitch_factor": 1.38, "rate_factor": 1.02}
	return {"pitch_factor": 1.0, "rate_factor": 1.0}

## Hero profile with the voice_gender setting applied:
## "auto" keeps the hero's own gender, "male"/"female" force it.
static func profile_for_hero(hero_id: String, voice_gender_setting: String = "auto") -> Dictionary:
	var profile: Dictionary = PROFILES.get(hero_id, {"gender": "", "pitch": 1.0, "rate": 1.0}).duplicate()
	if voice_gender_setting in ["male", "female"]:
		profile["gender"] = voice_gender_setting
	return profile
