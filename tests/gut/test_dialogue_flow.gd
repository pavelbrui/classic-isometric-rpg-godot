extends GutTest

const DialogueFlowScript = preload("res://presentation/dialogue_flow.gd")
const SettingsServiceScript = preload("res://persistence/settings_service.gd")
const DialogueDefScript = preload("res://content/dialogue_def.gd")
const TownHubWorldScript = preload("res://presentation/town_hub_world.gd")

func test_classify_auto_matrix() -> void:
	var f = DialogueFlowScript
	# Joining heroes and boss intros are scenes, even mid-combat.
	assert_eq(f.classify("auto", "", true, false, false), "scene")
	assert_eq(f.classify("auto", "flow", true, false, true), "scene")
	assert_eq(f.classify("auto", "", false, true, true), "scene")
	# Marked important: scene out of combat, flow while aggroed.
	assert_eq(f.classify("auto", "scene", false, false, false), "scene")
	assert_eq(f.classify("auto", "scene", false, false, true), "flow")
	# Explicit slow is kept in combat (that is what it is for).
	assert_eq(f.classify("auto", "slow", false, false, true), "slow")
	assert_eq(f.classify("auto", "slow", false, false, false), "slow")
	# Unmarked / flow / junk default to flow everywhere.
	assert_eq(f.classify("auto", "", false, false, false), "flow")
	assert_eq(f.classify("auto", "", false, false, true), "flow")
	assert_eq(f.classify("auto", "flow", false, false, false), "flow")
	assert_eq(f.classify("auto", "banana", false, false, false), "flow")
	assert_eq(f.classify("unknown_setting", "", false, false, false), "flow")

func test_classify_player_settings_override() -> void:
	var f = DialogueFlowScript
	assert_eq(f.classify("always_pause", "flow", false, false, true), "scene")
	assert_eq(f.classify("always_pause", "slow", false, false, false), "scene")
	assert_eq(f.classify("always_pause", "", true, false, false), "scene")
	assert_eq(f.classify("never_pause", "scene", true, true, false), "flow")
	assert_eq(f.classify("never_pause", "", false, false, false), "flow")
	# Slow never pauses, so never_pause keeps it.
	assert_eq(f.classify("never_pause", "slow", false, false, true), "slow")

func test_speed_factor_and_pacing_flags() -> void:
	var f = DialogueFlowScript
	assert_almost_eq(f.speed_factor("slow"), 0.35, 0.0001)
	assert_almost_eq(f.speed_factor("flow"), 1.0, 0.0001)
	assert_almost_eq(f.speed_factor("scene"), 1.0, 0.0001)
	assert_true(f.pauses_simulation("scene"))
	assert_false(f.pauses_simulation("flow"))
	assert_false(f.pauses_simulation("slow"))
	assert_true(f.auto_advances("flow"))
	assert_true(f.auto_advances("slow"))
	assert_false(f.auto_advances("scene"))
	assert_true(f.reading_seconds("Hi.") >= 2.4)
	assert_true(f.reading_seconds("x".repeat(400)) <= 7.5)
	assert_true(f.reading_seconds("x".repeat(90)) > f.reading_seconds("x".repeat(30)))

func test_restore_running_matrix() -> void:
	var f = DialogueFlowScript
	# Scene resumes only if it was running and user did not pause.
	assert_true(f.restore_running("scene", true, false, false, true))
	assert_false(f.restore_running("scene", true, true, false, true), "manual pause during scene stands")
	assert_false(f.restore_running("scene", false, false, false, true), "was paused before scene")
	# Flow/slow never touch the running state.
	assert_true(f.restore_running("flow", true, false, true, true))
	assert_false(f.restore_running("flow", true, true, false, true), "manual pause during flow stands")
	assert_false(f.restore_running("slow", true, false, false, true), "auto-pause during slow stands")
	assert_true(f.restore_running("slow", false, false, true, true), "manual resume during slow stands")
	# Terminal missions never resume, any mode.
	assert_false(f.restore_running("scene", true, false, true, false))
	assert_false(f.restore_running("flow", true, false, true, false))
	assert_false(f.restore_running("slow", true, false, true, false))

func test_dialogue_mode_setting_persistence() -> void:
	assert_eq(str(SettingsServiceScript.sanitize({}).dialogue_mode), "auto")
	assert_eq(str(SettingsServiceScript.sanitize({"dialogue_mode": "never_pause"}).dialogue_mode), "never_pause")
	assert_eq(str(SettingsServiceScript.sanitize({"dialogue_mode": "always_pause"}).dialogue_mode), "always_pause")
	assert_eq(str(SettingsServiceScript.sanitize({"dialogue_mode": "sometimes"}).dialogue_mode), "auto")
	var path := "user://test_dialogue_mode_settings.cfg"
	assert_true(SettingsServiceScript.save_settings(path, {"dialogue_mode": "never_pause"}))
	assert_eq(str(SettingsServiceScript.load_settings(path).dialogue_mode), "never_pause", "dialogue_mode round-trips")
	assert_eq(SettingsServiceScript.cycle("auto", ["auto", "always_pause", "never_pause"]), "always_pause")
	assert_eq(SettingsServiceScript.cycle("never_pause", ["auto", "always_pause", "never_pause"]), "auto")

func test_dialogue_def_mode_parsing() -> void:
	var marked = DialogueDefScript.from_dictionary({"id": "d1", "speaker_id": "npc_x", "mode": "slow", "text": "hi"})
	assert_eq(marked.mode, "slow")
	var unmarked = DialogueDefScript.from_dictionary({"id": "d2", "speaker_id": "npc_x", "text": "hi"})
	assert_eq(unmarked.mode, "")
	var junk = DialogueDefScript.from_dictionary({"id": "d3", "speaker_id": "npc_x", "mode": "pause_hard", "text": "hi"})
	assert_eq(junk.mode, "", "unknown mode falls back to auto-classify")

func test_town_ray_picking_at_closer_camera() -> void:
	# Rays from the closer plaza camera toward each building.
	var camera_pos := Vector3(0.0, 7.3, 13.1)
	var toward := func(target: Vector3) -> String:
		return TownHubWorldScript.hotspot_for_ray(camera_pos, (target - camera_pos).normalized())
	assert_eq(toward.call(Vector3(0.0, 3.0, -8.0)), "tavern", "tavern front")
	assert_eq(toward.call(Vector3(0.0, 6.8, -8.0)), "tavern", "tavern roof, not the gate behind")
	assert_eq(toward.call(Vector3(-8.0, 2.2, -2.7)), "market", "market stall")
	assert_eq(toward.call(Vector3(8.0, 2.4, -4.3)), "smithy", "smithy front")
	assert_eq(toward.call(Vector3(-6.8, 7.0, -15.0)), "gate", "left gate tower past the tavern")
	assert_eq(toward.call(Vector3(6.8, 7.0, -15.0)), "gate", "right gate tower past the tavern")
	assert_eq(toward.call(Vector3(0.0, 0.0, 5.0)), "", "open plaza foreground is no hotspot")
	# Ground-disc fallback still works for a low ray at the stall base.
	assert_eq(TownHubWorldScript.hotspot_at(Vector3(-8.0, 0.0, -2.7)), "market")

func test_town_night_sky_and_warm_lights() -> void:
	var world: Node3D = TownHubWorldScript.new()
	get_tree().root.add_child(world)
	await get_tree().process_frame
	assert_true(world.has_node("NightSky/Stars"), "procedural stars exist")
	assert_true(world.has_node("NightSky/Moon"), "moon exists")
	assert_true(world.has_node("PlazaScene/HoodedStatue"), "hooded statue on the plaza")
	assert_true(world.has_node("PlazaScene/HorseCart/CartHorse"), "horse-cart crosses the plaza")
	world.call("apply_time_of_day", "day")
	assert_false(world.get_node("NightSky").visible, "no stars by day")
	var day_sky: Color = world.get("_sky_material").sky_top_color
	world.call("apply_time_of_day", "night")
	assert_true(world.get_node("NightSky").visible, "stars and moon at night")
	var night_sky: Color = world.get("_sky_material").sky_top_color
	assert_true(night_sky.get_luminance() < day_sky.get_luminance() * 0.25, "night sky much darker than day")
	var lantern_lights: Array = world.get("_lantern_lights")
	assert_true(lantern_lights.size() >= 4, "plaza lanterns have real lights")
	assert_true(float(lantern_lights[0].light_energy) > 2.0, "lantern light up at night")
	var window_glasses: Array = world.get("_window_glasses")
	assert_true(window_glasses.size() >= 3, "windows registered for night glow")
	var night_glass: StandardMaterial3D = window_glasses[0].material_override
	assert_true(night_glass.emission_energy_multiplier > 1.5, "windows glow warm at night")
	world.call("apply_time_of_day", "day")
	assert_true(float(lantern_lights[0].light_energy) < 0.6, "lanterns dim by day")
	world.queue_free()
	await get_tree().process_frame
