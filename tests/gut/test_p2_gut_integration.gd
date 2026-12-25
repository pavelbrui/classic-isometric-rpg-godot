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
	assert_false(main.get("is_simulation_running"), "the game starts paused so the player can prepare")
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
