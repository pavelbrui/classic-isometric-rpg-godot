extends GutTest

const GridMathScript = preload("res://simulation/grid_math.gd")
const MissionLoaderScript = preload("res://content/mission_loader.gd")
const MissionStateScript = preload("res://content/mission_state.gd")

func test_unit_grid_math_round_trip() -> void:
	var cell := Vector2i(7, 13)
	assert_eq(GridMathScript.local_to_cell(GridMathScript.cell_to_local(cell)), cell)
	assert_true(GridMathScript.is_cell_in_bounds(Vector2i(23, 23), 24, 24))
	assert_false(GridMathScript.is_cell_in_bounds(Vector2i(24, 23), 24, 24))

func test_integration_fixture_builds_mission_state() -> void:
	var loaded := MissionLoaderScript.load_fixture("res://content/fixtures/mission_01.json")
	assert_true(bool(loaded.get("ok", false)), "the synthetic mission fixture validates")
	if not bool(loaded.get("ok", false)):
		return
	var mission = MissionStateScript.new()
	var errors: Array[String] = mission.configure(loaded.data)
	assert_true(errors.is_empty(), "mission state configures without errors")
	assert_eq(mission.units_by_id.size(), 9)
	assert_eq(mission.grid.occupied_cells.size(), 9)
	assert_false(mission.grid.is_walkable(Vector2i(10, 10)))

func test_scene_smoke_main_scene_initializes() -> void:
	var original_locale := TranslationServer.get_locale()
	TranslationServer.set_locale("en")
	var scene := load("res://scenes/main.tscn") as PackedScene
	assert_not_null(scene, "main scene is loadable")
	if scene == null:
		return
	var main := scene.instantiate()
	assert_not_null(main)
	get_tree().root.add_child(main)
	await get_tree().process_frame
	assert_not_null(main.get("mission_state"), "main scene initializes mission state")
	assert_not_null(main.get("mission_view"), "main scene creates mission view")
	assert_not_null(main.get_node_or_null("Camera2D"), "main scene creates camera")
	var camera: Camera2D = main.get("camera")
	assert_eq(camera.zoom, Vector2(0.66, 0.76), "opening camera uses a higher overhead 2D view")
	main.call("_on_camera_zoom_requested", 1.1, Vector2(640, 356))
	assert_true(is_equal_approx(camera.zoom.y / camera.zoom.x, 0.76 / 0.66), "camera zoom preserves the overhead projection ratio")
	main.call("_reset_camera_to_overview")
	assert_eq(camera.zoom, Vector2(0.66, 0.76), "overview reset restores the starting camera framing")
	var selected_hero = main.get("mission_state").units_by_id["hero_lyra"]
	main.get("focus_button").pressed.emit()
	assert_eq(camera.position, GridMathScript.cell_to_local(selected_hero.cell), "touch focus button centers the selected hero")
	main.call("_reset_camera_to_overview")
	assert_false(main.get("is_simulation_running"), "the game starts paused so the player can prepare")
	assert_eq(main.get("language_button").text, "EN/RU", "phone HUD exposes the locale switch")
	main.call("_toggle_locale")
	assert_eq(TranslationServer.get_locale(), "ru", "locale switch selects Russian in place")
	assert_eq(main.get("quest_title_label").text, "Зелёный поход", "quest title updates without reloading")
	main.call("_on_simulation_event", {"type": "ability_hit", "message_key": "event.ability_hit", "actor_id": "hero_lyra", "target_id": "enemy_ashfang", "damage": 18, "hp": 36, "max_hp": 54})
	assert_true(main.get("status_label").text.contains("Пепельный клык"), "combat event renders the localized enemy name")
	main.call("_toggle_locale")
	assert_eq(TranslationServer.get_locale(), "en", "locale switch returns to English")
	assert_true(main.get("status_label").text.contains("Ashfang"), "existing combat event relocalizes its actor names")
	assert_false(main.get("status_label").text.contains("Пепельный клык"), "old language does not persist in formatted combat event")
	TranslationServer.set_locale(original_locale)
	main.call("_refresh_localized_ui")
	main.call("_apply_responsive_layout", Vector2(1298, 600))
	assert_false(main.get("help_label").visible, "landscape phone HUD hides long help text by default")
	assert_false(main.get("event_log_label").visible, "landscape phone HUD hides the redundant event log by default")
	assert_eq(main.get("mission_panel").custom_minimum_size.x, 355.0, "landscape phone panel uses a compact width")
	main.call("_apply_responsive_layout", Vector2(600, 1298))
	assert_true(main.get("help_label").visible, "portrait phone HUD restores the help text")
	assert_true(main.get("event_log_label").visible, "portrait phone HUD restores the event log")
	assert_eq(main.get("mission_panel").custom_minimum_size.x, 550.0, "portrait phone panel expands for readable text")
	var view: Variant = main.get("mission_view")
	var feedback_keys: Array[String] = []
	view.feedback_changed.connect(func(key: String, _args: Array): feedback_keys.append(key))
	view.selected_unit_id = ""
	view.call("_handle_world_click", GridMathScript.cell_to_local(Vector2i(0, 0)))
	assert_true(feedback_keys.has("ui.select_hero_first"), "open-cell tap without a selected hero produces feedback")
	view.select_unit("hero_lyra")
	main.call("_apply_responsive_layout")
	var simulation = main.get("simulation")
	var initial_tick: int = simulation.tick_count
	main.call("_process", 1.0)
	assert_eq(simulation.tick_count, initial_tick, "paused simulation does not advance")
	main.call("_toggle_simulation")
	assert_true(main.get("is_simulation_running"), "start button resumes the simulation")
	main.call("_process", 0.1)
	assert_gt(simulation.tick_count, initial_tick, "the running simulation advances")
	main.call("_toggle_simulation")
	assert_false(main.get("is_simulation_running"), "pause button pauses the simulation")
	main.call("_toggle_menu")
	assert_false(main.get("menu_content").visible, "phone controls can be collapsed")
	main.queue_free()
	await get_tree().process_frame
