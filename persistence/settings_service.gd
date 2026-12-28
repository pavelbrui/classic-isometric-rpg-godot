class_name SettingsService
extends RefCounted

## User settings with validation/clamping (difficulty, autocast,
## accessibility, display). Unknown/corrupt values fall back to defaults.

const DEFAULTS := {
	"locale": "en",
	"camera_zoom": 1.0,
	# False until the player zooms explicitly (pinch/wheel/slider);
	# while false the game opens at the device default zoom, so a
	# stale saved value never forces a tiny whole-map view.
	"camera_zoom_user_set": false,
	"simulation_speed": 1.0,
	"difficulty": "normal",
	"autocast_mode": "avg",
	"ui_scale": 1.0,
	"high_contrast": false,
	"reduce_flashes": false,
	"reduce_motion": false,
	"save_slot": 1,
	"sound": true,
	"hero_build": "balanced",
	"voice_gender": "auto",
	"dialogue_mode": "auto",
}

static func load_settings(path: String) -> Dictionary:
	var result := DEFAULTS.duplicate(true)
	var config := ConfigFile.new()
	if config.load(path) != OK:
		return result
	for key in DEFAULTS.keys():
		var section := "display" if key in ["locale", "camera_zoom", "camera_zoom_user_set", "simulation_speed"] else "gameplay"
		if config.has_section_key(section, key):
			result[key] = config.get_value(section, key, DEFAULTS[key])
	return sanitize(result)

static func save_settings(path: String, settings: Dictionary) -> bool:
	var clean := sanitize(settings)
	var config := ConfigFile.new()
	for key in clean.keys():
		var section := "display" if key in ["locale", "camera_zoom", "camera_zoom_user_set", "simulation_speed"] else "gameplay"
		config.set_value(section, key, clean[key])
	return config.save(path) == OK

static func sanitize(settings: Dictionary) -> Dictionary:
	var result := DEFAULTS.duplicate(true)
	if str(settings.get("locale", "en")) in ["en", "ru"]:
		result["locale"] = str(settings.get("locale", "en"))
	var zoom := float(settings.get("camera_zoom", 1.0))
	if is_finite(zoom):
		result["camera_zoom"] = clampf(zoom, 0.3, 3.0)
	result["camera_zoom_user_set"] = bool(settings.get("camera_zoom_user_set", false))
	var speed := float(settings.get("simulation_speed", 1.0))
	if is_finite(speed):
		result["simulation_speed"] = clampf(speed, 0.5, 3.0)
	if str(settings.get("difficulty", "normal")) in ["easy", "normal", "hard"]:
		result["difficulty"] = str(settings.get("difficulty", "normal"))
	if str(settings.get("autocast_mode", "avg")) in ["off", "min", "avg", "max"]:
		result["autocast_mode"] = str(settings.get("autocast_mode", "avg"))
	var ui_scale := float(settings.get("ui_scale", 1.0))
	if is_finite(ui_scale):
		result["ui_scale"] = clampf(ui_scale, 0.8, 1.6)
	result["high_contrast"] = bool(settings.get("high_contrast", false))
	result["reduce_flashes"] = bool(settings.get("reduce_flashes", false))
	result["reduce_motion"] = bool(settings.get("reduce_motion", false))
	result["save_slot"] = clampi(int(settings.get("save_slot", 1)), 1, 3)
	result["sound"] = bool(settings.get("sound", true))
	if str(settings.get("hero_build", "balanced")) in ["balanced", "warrior", "mage", "scout"]:
		result["hero_build"] = str(settings.get("hero_build", "balanced"))
	if str(settings.get("voice_gender", "auto")) in ["auto", "male", "female"]:
		result["voice_gender"] = str(settings.get("voice_gender", "auto"))
	if str(settings.get("dialogue_mode", "auto")) in ["auto", "always_pause", "never_pause"]:
		result["dialogue_mode"] = str(settings.get("dialogue_mode", "auto"))
	return result

static func cycle(current: String, options: Array) -> String:
	var index := options.find(current)
	return str(options[(index + 1) % options.size()])
