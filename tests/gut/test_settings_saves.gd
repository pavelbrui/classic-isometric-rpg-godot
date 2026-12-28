extends GutTest

const SettingsServiceScript = preload("res://persistence/settings_service.gd")
const SaveServiceScript = preload("res://persistence/save_service.gd")
const FogOfWarScript = preload("res://simulation/fog_of_war.gd")
const MissionLoaderScript = preload("res://content/mission_loader.gd")
const MissionStateScript = preload("res://content/mission_state.gd")

func test_settings_sanitize_and_round_trip() -> void:
	var clean: Dictionary = SettingsServiceScript.sanitize({
		"difficulty": "nightmare", "autocast_mode": "max", "ui_scale": 99.0,
		"save_slot": 7, "camera_zoom": 0.01, "high_contrast": true,
	})
	assert_eq(str(clean.difficulty), "normal", "bad difficulty falls back")
	assert_eq(str(clean.autocast_mode), "max", "autocast kept")
	assert_almost_eq(float(clean.ui_scale), 1.6, 0.001, "ui scale clamped")
	assert_eq(int(clean.save_slot), 3, "slot clamped")
	var path := "user://test_settings_round_trip.cfg"
	assert_true(SettingsServiceScript.save_settings(path, clean), "settings save")
	var loaded: Dictionary = SettingsServiceScript.load_settings(path)
	assert_eq(str(loaded.autocast_mode), "max", "settings round-trip")
	assert_true(bool(loaded.high_contrast), "contrast round-trip")

func test_save_slots_have_distinct_paths() -> void:
	assert_ne(SaveServiceScript.slot_path("green_march_01", 1), SaveServiceScript.slot_path("green_march_01", 2), "slots differ")
	assert_eq(SaveServiceScript.slot_path("green_march_01", 1), SaveServiceScript.DEFAULT_SAVE_PATH, "slot 1 is legacy path")

func test_fog_explored_round_trip() -> void:
	var fog = FogOfWarScript.new()
	fog.configure(10, 10)
	fog.restore_explored([0, 55, 99, 10000, -1])
	assert_true(fog.is_explored(Vector2i(5, 5)), "explored restored")
	assert_eq(fog.explored_indices().size(), 3, "out-of-range indices ignored")

func test_save_payload_carries_difficulty_tick_stance_fog() -> void:
	var loaded: Dictionary = MissionLoaderScript.load_fixture("res://content/fixtures/mission_01.json")
	var state = MissionStateScript.new()
	state.configure(loaded.data)
	state.difficulty = "hard"
	state.saved_tick = 1234
	state.saved_stance = "defensive"
	state.explored_indices = [1, 2, 3]
	var payload: Dictionary = state.to_save_dictionary()
	var restored = MissionStateScript.new()
	restored.configure(loaded.data)
	assert_eq(restored.restore_save_dictionary(payload), [], "restore ok")
	assert_eq(restored.difficulty, "hard", "difficulty carried")
	assert_eq(restored.saved_tick, 1234, "tick carried")
	assert_eq(restored.saved_stance, "defensive", "stance carried")
	assert_eq(restored.explored_indices.size(), 3, "fog carried")

func test_hero_build_setting_sanitized() -> void:
	var SettingsServiceScript := load("res://persistence/settings_service.gd")
	assert_eq(str(SettingsServiceScript.sanitize({"hero_build": "mage"}).hero_build), "mage")
	assert_eq(str(SettingsServiceScript.sanitize({"hero_build": "paladin"}).hero_build), "balanced")
	assert_eq(str(SettingsServiceScript.sanitize({}).hero_build), "balanced")
