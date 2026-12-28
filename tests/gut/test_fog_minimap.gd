extends GutTest

const MissionLoaderScript = preload("res://content/mission_loader.gd")
const MissionStateScript = preload("res://content/mission_state.gd")
const FogOfWarScript = preload("res://simulation/fog_of_war.gd")
const MinimapScript = preload("res://presentation/minimap.gd")

func _mission() -> Variant:
	var loaded := MissionLoaderScript.load_fixture("res://content/fixtures/mission_01.json")
	var mission = MissionStateScript.new()
	mission.configure(loaded.data)
	return mission

func test_fog_reveals_around_heroes_only() -> void:
	var mission = _mission()
	var fog = FogOfWarScript.new()
	fog.configure(mission.width, mission.height)
	assert_true(fog.update(mission), "first fog update changes cells")
	var hero = mission.units_by_id["hero_lyra"]
	assert_eq(fog.state_at(hero.cell), FogOfWarScript.VISIBLE, "hero cell visible")
	assert_eq(fog.state_at(Vector2i(mission.width - 1, mission.height - 1)), FogOfWarScript.UNSEEN, "far corner unseen")
	var ashfang = mission.units_by_id["enemy_ashfang"]
	assert_ne(fog.state_at(ashfang.cell), FogOfWarScript.VISIBLE, "distant enemy hidden by fog")

func test_fog_remembers_explored_cells() -> void:
	var mission = _mission()
	var fog = FogOfWarScript.new()
	fog.configure(mission.width, mission.height)
	fog.update(mission)
	var hero = mission.units_by_id["hero_lyra"]
	var start_cell: Vector2i = hero.cell
	for unit in mission.all_units_sorted():
		if unit.kind == "hero":
			mission.grid.move_unit(unit.id, unit.cell, Vector2i(30, 25))
			unit.cell = Vector2i(30, 25)
	fog.update(mission)
	assert_eq(fog.state_at(start_cell), FogOfWarScript.EXPLORED, "previously seen cell stays explored")

func test_minimap_ping_and_setup() -> void:
	var mission = _mission()
	var fog = FogOfWarScript.new()
	fog.configure(mission.width, mission.height)
	fog.update(mission)
	var minimap = MinimapScript.new()
	add_child_autofree(minimap)
	minimap.setup(mission, fog)
	minimap.size = Vector2(190, 160)
	minimap.add_ping(Vector2i(10, 10))
	assert_eq(minimap.pings.size(), 1, "ping recorded")
	minimap._process(3.0)
	assert_eq(minimap.pings.size(), 0, "ping expires")
