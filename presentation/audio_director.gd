class_name AudioDirector
extends Node

## Procedural SFX + music zones (original generated audio). Player files
## in user://audio/<slot>.wav override the generated defaults, same
## local-import rule as sprites: nothing third-party is committed.

const VoicePickScript = preload("res://presentation/voice_pick.gd")
const SAMPLE_RATE := 22050
const LOCAL_DIR := "user://audio"
const SFX_SLOTS := ["attack", "cast", "heal", "death", "order", "hurt", "victory", "defeat"]
## Hero voices (web PR #26 parity): per-hero TTS profiles picked
## by VoicePick from the full platform voice list (gender match
## dominates, quality markers break ties, pitch compensation
## when only a wrong-gender voice exists). Priority: player
## recordings in user://audio/voice_<hero>_<event>.wav (or
## voice_<event>.wav) first, then a real TTS voice for the UI
## language, then the procedural formant blip. No external
## service is ever contacted; headless/no-voice platforms fall
## back to the blip honestly. Web export: DisplayServer TTS is
## the browser's speechSynthesis — its voice list differs per
## browser/OS and may have no gendered/enhanced voices.
const VOICE_EVENTS := ["select", "move", "attack", "cast", "hurt", "low_health", "death", "join", "victory", "dialogue"]
const VOICE_PITCH := {"lyra": 210.0, "bram": 120.0, "nyx": 180.0, "sella": 195.0, "mira": 225.0}
const VOICE_COOLDOWN_MSEC := {"select": 4000, "move": 3500, "attack": 6000, "cast": 6000,
	"hurt": 5000, "low_health": 15000, "death": 0, "join": 0, "victory": 0, "dialogue": 0}
const VOICE_GLOBAL_GAP_MSEC := 900

var enabled: bool = true
var _players: Array[AudioStreamPlayer] = []
var _music_player: AudioStreamPlayer
var _current_zone: String = ""
var _stream_cache: Dictionary = {}
var use_tts: bool = true
## Settings voice_gender: auto|male|female (auto = hero's own).
var voice_gender_setting: String = "auto"
var _voice_last_msec: Dictionary = {}
var _voice_global_last_msec: int = -100000
var last_voice: Dictionary = {}

func _ready() -> void:
	for i in range(6):
		var player := AudioStreamPlayer.new()
		player.bus = "Master"
		add_child(player)
		_players.append(player)
	_music_player = AudioStreamPlayer.new()
	_music_player.volume_db = -22.0
	add_child(_music_player)

static func zone_for(town_active: bool, boss_alive: bool) -> String:
	if boss_alive:
		return "boss"
	return "town" if town_active else "mission"

func play_sfx(slot: String) -> void:
	if not enabled or slot not in SFX_SLOTS:
		return
	for player in _players:
		if not player.playing:
			player.stream = _stream_for(slot)
			player.volume_db = -10.0
			player.play()
			return

static func voice_short_name(hero_id: String) -> String:
	return hero_id.trim_prefix("hero_").trim_prefix("merc_")

static func voice_slot(hero_id: String, event: String) -> String:
	return "voice_%s_%s" % [voice_short_name(hero_id), event]

## Full platform voice list as [{id, name, language}].
static func tts_voices() -> Array:
	var result: Array = []
	for voice_value in DisplayServer.tts_get_voices():
		if typeof(voice_value) == TYPE_DICTIONARY:
			result.append({
				"id": str(voice_value.get("id", "")),
				"name": str(voice_value.get("name", "")),
				"language": str(voice_value.get("language", "")),
			})
	return result

## True only when the OS actually provides a voice for the language;
## on headless CI this is false and callers get the procedural blip.
static func tts_available(language: String = "") -> bool:
	var lang := language if not language.is_empty() else TranslationServer.get_locale()
	return not VoicePickScript.pick(tts_voices(), lang, "").is_empty()

## The voice this hero would speak with right now ({} = none).
func pick_voice_for_hero(hero_id: String, language: String = "") -> Dictionary:
	var lang := language if not language.is_empty() else TranslationServer.get_locale()
	var profile := VoicePickScript.profile_for_hero(hero_id, voice_gender_setting)
	var picked := VoicePickScript.pick(tts_voices(), lang, str(profile.get("gender", "")))
	if picked.is_empty():
		return {}
	var compensation := VoicePickScript.compensation(str(profile.get("gender", "")), str(picked.get("gender", "")))
	picked["pitch"] = clampf(float(profile.get("pitch", 1.0)) * float(compensation.pitch_factor), 0.4, 2.0)
	picked["rate"] = clampf(float(profile.get("rate", 1.0)) * float(compensation.rate_factor), 0.5, 2.0)
	picked["wanted_gender"] = str(profile.get("gender", ""))
	return picked

## Settings diagnostic: chosen voice names for men and women.
func voice_diagnostic(language: String = "") -> Dictionary:
	var lang := language if not language.is_empty() else TranslationServer.get_locale()
	var voices := tts_voices()
	var male := VoicePickScript.pick(voices, lang, "male")
	var female := VoicePickScript.pick(voices, lang, "female")
	return {
		"male": male, "female": female,
		"has_male": bool(male.get("gender_matched", false)),
		"has_female": bool(female.get("gender_matched", false)),
		"has_any": not male.is_empty() or not female.is_empty(),
	}

func _has_local_voice(hero_id: String, event: String) -> bool:
	return FileAccess.file_exists(LOCAL_DIR + "/" + voice_slot(hero_id, event) + ".wav") \
		or FileAccess.file_exists(LOCAL_DIR + "/voice_" + event + ".wav")

## Speak one line for a hero: local recording > TTS > blip.
func _speak_hero(hero_id: String, event: String, line_text: String) -> bool:
	if _has_local_voice(hero_id, event):
		last_voice["via"] = "local"
	elif use_tts and not line_text.is_empty():
		var picked := pick_voice_for_hero(hero_id)
		if not picked.is_empty():
			DisplayServer.tts_speak(line_text, str(picked.id), 50, float(picked.pitch), float(picked.rate))
			last_voice["via"] = "tts"
			last_voice["voice_name"] = str(picked.name)
			last_voice["voice_gender"] = str(picked.gender)
			last_voice["gender_matched"] = bool(picked.gender_matched)
			last_voice["pitch"] = float(picked.pitch)
			last_voice["rate"] = float(picked.rate)
			return true
		last_voice["via"] = "procedural"
	else:
		last_voice["via"] = "procedural"
	for player in _players:
		if not player.playing:
			player.stream = _voice_stream_for(hero_id, event)
			player.volume_db = -8.0
			player.play()
			return true
	return true

## Settings preview: bypasses cooldowns, speaks the sample line.
func preview_voice(hero_id: String, line_text: String) -> bool:
	if not enabled or hero_id.is_empty():
		return false
	last_voice = {"hero_id": hero_id, "event": "preview", "slot": voice_slot(hero_id, "select")}
	return _speak_hero(hero_id, "select", line_text)

## Play a hero acknowledgement. Returns true when a line actually
## sounded (cooldowns/global gap suppress repeats). now_msec is
## injectable for tests; -1 uses the real clock.
func play_voice(hero_id: String, event: String, line_text: String = "", now_msec: int = -1) -> bool:
	if not enabled or event not in VOICE_EVENTS or hero_id.is_empty():
		return false
	var now := now_msec if now_msec >= 0 else int(Time.get_ticks_msec())
	var key := voice_slot(hero_id, event)
	var cooldown := int(VOICE_COOLDOWN_MSEC.get(event, 4000))
	if cooldown > 0 and now - int(_voice_last_msec.get(key, -1000000)) < cooldown:
		return false
	if now - _voice_global_last_msec < VOICE_GLOBAL_GAP_MSEC:
		return false
	_voice_last_msec[key] = now
	_voice_global_last_msec = now
	last_voice = {"hero_id": hero_id, "event": event, "slot": key, "msec": now}
	return _speak_hero(hero_id, event, line_text)

func _voice_stream_for(hero_id: String, event: String) -> AudioStream:
	var slot := voice_slot(hero_id, event)
	if _stream_cache.has(slot):
		return _stream_cache[slot]
	var stream: AudioStream = null
	for candidate_value in [slot, "voice_" + event]:
		var candidate := str(candidate_value)
		var local_path: String = LOCAL_DIR + "/" + candidate + ".wav"
		if FileAccess.file_exists(local_path):
			stream = AudioStreamWAV.load_from_file(local_path)
			if stream != null:
				break
	if stream == null:
		stream = _generate_voice(hero_id, event)
	_stream_cache[slot] = stream
	return stream

## Two-syllable formant blip: pitch per hero, contour per event, so
## orders/combat/pain read differently without any recorded asset.
func _generate_voice(hero_id: String, event: String) -> AudioStreamWAV:
	var base := float(VOICE_PITCH.get(voice_short_name(hero_id), 165.0))
	var contour: Array = {"select": [1.0, 1.12], "move": [1.0, 0.94], "attack": [1.18, 0.9],
		"cast": [0.95, 1.3], "hurt": [1.35, 0.8], "low_health": [0.9, 0.78],
		"death": [0.85, 0.5], "join": [1.0, 1.25], "victory": [1.05, 1.4]}.get(event, [1.0, 1.0])
	var seconds := 0.34 if event in ["death", "join", "victory"] else 0.22
	var frames := int(SAMPLE_RATE * seconds)
	var data := PackedByteArray()
	data.resize(frames * 2)
	var phase := 0.0
	for i in range(frames):
		var t := float(i) / float(maxi(frames, 1))
		var syllable := 0 if t < 0.5 else 1
		var hz := base * float(contour[syllable]) * (1.0 + 0.04 * sin(t * TAU * 3.0))
		phase += TAU * hz / SAMPLE_RATE
		var formant := sin(phase) + 0.55 * sin(phase * 2.76) + 0.28 * sin(phase * 5.4)
		var gap := 0.25 if absf(t - 0.5) < 0.045 else 1.0
		var envelope := sin(minf(t * 1.15, 1.0) * PI) * gap
		var value := int(clampf(formant * 0.34 * envelope, -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, value)
	return _wav(data, false)

func set_music_zone(zone: String) -> void:
	if zone == _current_zone:
		return
	_current_zone = zone
	if not enabled:
		_music_player.stop()
		return
	_music_player.stream = _stream_for("music_" + zone)
	_music_player.play()

func set_enabled(value: bool) -> void:
	enabled = value
	if not enabled:
		_music_player.stop()
		_current_zone = ""

func _stream_for(slot: String) -> AudioStream:
	if _stream_cache.has(slot):
		return _stream_cache[slot]
	var local_path := LOCAL_DIR + "/" + slot + ".wav"
	var stream: AudioStream = null
	if FileAccess.file_exists(local_path):
		stream = AudioStreamWAV.load_from_file(local_path)
	if stream == null:
		stream = _generate(slot)
	_stream_cache[slot] = stream
	return stream

func _generate(slot: String) -> AudioStreamWAV:
	if slot.begins_with("music_b"):
		var theme := int(slot.trim_prefix("music_b"))
		var roots := [196.0, 220.0, 174.6, 261.6]
		var root: float = roots[theme % roots.size()]
		return _pad_loop([root, root * 1.25, root * 1.5], 4.0)
	match slot:
		"music_town":
			return _pad_loop([261.6, 329.6, 392.0], 4.0)
		"music_boss":
			return _pad_loop([110.0, 130.8, 164.8], 4.0)
		"music_mission":
			return _pad_loop([196.0, 246.9, 293.7], 4.0)
		"attack":
			return _tone(180.0, 90.0, 0.12, 0.5, true)
		"cast":
			return _tone(520.0, 980.0, 0.22, 0.35, false)
		"heal":
			return _tone(440.0, 880.0, 0.3, 0.3, false)
		"death":
			return _tone(220.0, 55.0, 0.4, 0.45, true)
		"order":
			return _tone(660.0, 660.0, 0.07, 0.25, false)
		"hurt":
			return _tone(300.0, 160.0, 0.1, 0.4, true)
		"victory":
			return _tone(523.0, 1046.0, 0.6, 0.35, false)
		"defeat":
			return _tone(392.0, 98.0, 0.8, 0.35, false)
	return _tone(440.0, 440.0, 0.1, 0.2, false)

func _tone(from_hz: float, to_hz: float, seconds: float, volume: float, noisy: bool) -> AudioStreamWAV:
	var frames := int(SAMPLE_RATE * seconds)
	var data := PackedByteArray()
	data.resize(frames * 2)
	var phase := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	for i in range(frames):
		var t := float(i) / float(maxi(frames, 1))
		var hz := lerpf(from_hz, to_hz, t)
		phase += TAU * hz / SAMPLE_RATE
		var sample := sin(phase)
		if noisy:
			sample = sample * 0.6 + rng.randf_range(-0.4, 0.4)
		var envelope := 1.0 - t
		var value := int(clampf(sample * volume * envelope, -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, value)
	return _wav(data, false)

func _pad_loop(freqs: Array, seconds: float) -> AudioStreamWAV:
	var frames := int(SAMPLE_RATE * seconds)
	var data := PackedByteArray()
	data.resize(frames * 2)
	for i in range(frames):
		var t := float(i) / SAMPLE_RATE
		var sample := 0.0
		for freq in freqs:
			sample += sin(TAU * float(freq) * t) + 0.4 * sin(TAU * float(freq) * 2.0 * t)
		sample /= float(freqs.size()) * 1.4
		var fade := minf(1.0, minf(float(i), float(frames - i)) / (SAMPLE_RATE * 0.25))
		var value := int(clampf(sample * 0.32 * fade, -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, value)
	return _wav(data, true)

func _wav(data: PackedByteArray, loop: bool) -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	stream.stereo = false
	stream.data = data
	if loop:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = data.size() / 2
	return stream

## Imported-map music areas (type 12): nearest area whose radius
## strictly contains the hero; outside every area the head record is
## the default, admitted only when theme0 >= 0. Areas with all themes
## -1 are ignored. Theme t plays user://audio/music_bXX.wav when the
## player supplied it, else a procedural pad.
static func zone_has_theme(zone: Dictionary) -> bool:
	for theme in zone.get("themes", []):
		if int(theme) >= 0 and int(theme) <= 16:
			return true
	return false

static func select_music_zone(head: Dictionary, zones: Array, pos: Vector2) -> Dictionary:
	var best: Dictionary = {}
	var best_dist := INF
	for zone_value in zones:
		if typeof(zone_value) != TYPE_DICTIONARY:
			continue
		var zone: Dictionary = zone_value
		var radius := int(zone.get("radius", 0))
		if radius <= 0 or not zone_has_theme(zone):
			continue
		var dist := pos.distance_to(Vector2(float(zone.get("x", 0)), float(zone.get("y", 0))))
		if dist < float(radius) and dist < best_dist:
			best = zone
			best_dist = dist
	if not best.is_empty():
		return best
	if not head.is_empty():
		var themes: Array = head.get("themes", [])
		if not themes.is_empty() and int(themes[0]) >= 0 and int(themes[0]) <= 16:
			return head
	return {}

static func pick_music_theme(zone: Dictionary, rng: RandomNumberGenerator = null) -> int:
	var valid: Array[int] = []
	for theme in zone.get("themes", []):
		if int(theme) >= 0 and int(theme) <= 16:
			valid.append(int(theme))
	if valid.is_empty():
		return -1
	var themes: Array = zone.get("themes", [])
	for attempt in range(16):
		var slot := (rng.randi() % 4) if rng != null else (randi() % 4)
		if slot < themes.size() and int(themes[slot]) >= 0 and int(themes[slot]) <= 16:
			return int(themes[slot])
	return valid[0]

func set_music_theme(theme: int) -> void:
	if theme < 0 or theme > 16:
		return
	var zone_key := "theme_%02d" % theme
	if zone_key == _current_zone:
		return
	_current_zone = zone_key
	if not enabled:
		_music_player.stop()
		return
	_music_player.stream = _stream_for("music_b%02d" % theme)
	_music_player.play()
