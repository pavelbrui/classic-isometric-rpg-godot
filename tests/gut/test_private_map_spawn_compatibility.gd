extends GutTest

const MissionLoaderScript = preload("res://content/mission_loader.gd")
const MissionStateScript = preload("res://content/mission_state.gd")
const PrivateOriginalWorldScript = preload("res://presentation/private_local_original_world.gd")

func test_last_lantern_fixture_loads_on_the_actual_private_road_map() -> void:
	var private_world = PrivateOriginalWorldScript.new()
	if not private_world.is_available():
		pending("private original map assets are not installed on this computer")
		return

	assert_true(private_world.select_map(0), "the default private Road map can be selected")
	assert_eq(private_world.source_map_name(), "maps/Road.alm", "the test uses the real default Road map")
	assert_true(private_world.get_world_texture() != null, "the private Road map image is available")

	var loaded := MissionLoaderScript.load_fixture("res://content/fixtures/mission_02.json")
	assert_true(bool(loaded.get("ok", false)), "the Last Lantern mission fixture validates")
	if not bool(loaded.get("ok", false)):
		return

	var bram_spawn: Array = []
	for unit_value in loaded.data.get("units", []):
		if str(unit_value.get("id", "")) == "hero_bram":
			bram_spawn = unit_value.get("cell", [])
			break
	assert_eq(bram_spawn.size(), 2, "Bram has a valid two-dimensional spawn cell")
	if bram_spawn.size() == 2:
		assert_eq(Vector2i(int(bram_spawn[0]), int(bram_spawn[1])), Vector2i(2, 8), "Bram starts on the Road map's neighboring walkable cell")

	var mapped_data: Dictionary = private_world.apply_map_to_mission(loaded.data)
	var validated := MissionLoaderScript.validate(mapped_data)
	assert_true(bool(validated.get("ok", false)), "the real Road map no longer rejects a mission spawn: %s" % str(validated.get("errors", [])))
	assert_eq(validated.get("errors", []), [], "the private map has no fixture validation warnings")
	if not bool(validated.get("ok", false)):
		return

	var mission = MissionStateScript.new()
	var state_errors: Array[String] = mission.configure(validated.data)
	assert_eq(state_errors, [], "the real-map mission configures without blocked-spawn placement errors")
	if not state_errors.is_empty():
		return
	var bram = mission.units_by_id.get("hero_bram")
	assert_true(bram != null, "Bram remains in the loaded party")
	if bram != null:
		assert_true(mission.grid.is_walkable(bram.cell, bram.id), "Bram's cell is walkable on the loaded private map")
