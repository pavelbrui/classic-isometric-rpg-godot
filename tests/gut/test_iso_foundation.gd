extends GutTest

const GridMathScript = preload("res://simulation/grid_math.gd")
const GridStateScript = preload("res://simulation/grid_state.gd")
const MissionLoaderScript = preload("res://content/mission_loader.gd")
const MissionStateScript = preload("res://content/mission_state.gd")
const TacticalSimulationScript = preload("res://simulation/tactical_simulation.gd")
const EnemyAIScript = preload("res://simulation/enemy_ai.gd")
const MissionViewScript = preload("res://presentation/mission_view.gd")

func _mission() -> Variant:
	var loaded := MissionLoaderScript.load_fixture("res://content/fixtures/mission_01.json")
	assert_true(bool(loaded.get("ok", false)), "mission 1 fixture validates")
	var mission = MissionStateScript.new()
	assert_true(mission.configure(loaded.data).is_empty(), "mission 1 configures")
	return mission

func test_topdown_projection_round_trips() -> void:
	for cell in [Vector2i(0, 0), Vector2i(35, 0), Vector2i(0, 29), Vector2i(35, 29), Vector2i(17, 10)]:
		assert_eq(GridMathScript.local_to_cell(GridMathScript.cell_to_local(cell)), cell, "top-down round-trip %s" % cell)

func test_pathfinding_does_not_cut_corners() -> void:
	var grid = GridStateScript.new()
	grid.configure(5, 5, [[2, 1], [1, 2]])
	var path: Array[Vector2i] = grid.find_path(Vector2i(1, 1), Vector2i(2, 2), "hero")
	for i in range(1, path.size()):
		var step: Vector2i = path[i] - path[i - 1]
		if absi(step.x) == 1 and absi(step.y) == 1:
			assert_false(grid.blocked_cells.has(path[i - 1] + Vector2i(step.x, 0)) and grid.blocked_cells.has(path[i - 1] + Vector2i(0, step.y)),
				"diagonal step never squeezes between two blocked cells")
	assert_false(path.is_empty(), "a route around the corner exists")

func test_nearest_walkable_pulls_blocked_target() -> void:
	var mission = _mission()
	var pulled: Vector2i = mission.grid.find_nearest_walkable(Vector2i(10, 10), 4, "hero_lyra")
	assert_ne(pulled, Vector2i(-1, -1), "water target pulls to a shore cell")
	assert_true(mission.grid.is_walkable(pulled, "hero_lyra"), "pulled cell is walkable")

func test_enemy_idle_outside_aggro_and_wakes_inside() -> void:
	var mission = _mission()
	var sim = TacticalSimulationScript.new(mission)
	var ai = EnemyAIScript.new()
	var ashfang = mission.units_by_id["enemy_ashfang"]
	var start_cell: Vector2i = ashfang.cell
	ai.advance(sim)
	assert_eq(ashfang.cell, start_cell, "enemy far from heroes stays at its post")
	assert_false(ashfang.alerted, "enemy is not alerted at spawn distance")
	var hero = mission.units_by_id["hero_lyra"]
	mission.grid.move_unit(hero.id, hero.cell, ashfang.cell + Vector2i(-4, 0))
	hero.cell = ashfang.cell + Vector2i(-4, 0)
	ai.advance(sim)
	assert_true(ashfang.alerted, "enemy wakes inside aggro range")

func test_attack_order_chases_and_hits() -> void:
	var mission = _mission()
	var sim = TacticalSimulationScript.new(mission)
	var bram = mission.units_by_id["hero_bram"]
	var ashfang = mission.units_by_id["enemy_ashfang"]
	mission.grid.move_unit(bram.id, bram.cell, ashfang.cell + Vector2i(-5, 0))
	bram.cell = ashfang.cell + Vector2i(-5, 0)
	var hp_before: int = ashfang.hp
	sim.queue_command({"type": "attack", "unit_id": bram.id, "target_unit_id": ashfang.id})
	for tick in range(20 * 8):
		sim.step()
		if ashfang.hp < hp_before:
			break
	assert_lt(ashfang.hp, hp_before, "attack order chases the target and lands a hit")

func test_stop_and_hold_stance() -> void:
	var mission = _mission()
	var sim = TacticalSimulationScript.new(mission)
	sim.queue_command({"type": "move", "unit_id": "hero_lyra", "target": Vector2i(20, 5)})
	sim.step()
	assert_true(sim.pending_paths.has("hero_lyra"), "move order creates a path")
	sim.queue_command({"type": "stop", "unit_id": "hero_lyra"})
	sim.step()
	assert_false(sim.pending_paths.has("hero_lyra"), "stop clears the path")
	sim.queue_command({"type": "stance", "stance": "hold"})
	sim.resolve_paused_commands()
	assert_eq(sim.party_stance, "hold", "hold stance applies immediately")

func test_interact_order_walks_to_npc() -> void:
	var mission = _mission()
	var sim = TacticalSimulationScript.new(mission)
	var events: Array[Dictionary] = []
	sim.event_emitted.connect(func(event: Dictionary): events.append(event))
	sim.queue_command({"type": "interact", "unit_id": "hero_lyra", "target_unit_id": "npc_tamsin"})
	for tick in range(20 * 10):
		sim.step()
		if events.any(func(e): return str(e.get("type", "")) == "interaction"):
			break
	assert_true(events.any(func(e): return str(e.get("type", "")) == "interaction"), "interact order walks adjacent and talks")
	assert_eq(str(mission.quest_states_by_id["quest_green_march"].stage_id), "clear_ashfang", "quest advances after the talk")

func test_box_select_and_smart_order() -> void:
	var mission = _mission()
	var sim = TacticalSimulationScript.new(mission)
	var view = MissionViewScript.new()
	add_child_autofree(view)
	view.setup(mission, sim)
	var lyra_pos := GridMathScript.cell_to_local(mission.units_by_id["hero_lyra"].cell)
	var bram_pos := GridMathScript.cell_to_local(mission.units_by_id["hero_bram"].cell)
	var rect := Rect2(Vector2(minf(lyra_pos.x, bram_pos.x) - 10, minf(lyra_pos.y, bram_pos.y) - 10),
		Vector2(absf(bram_pos.x - lyra_pos.x) + 20, absf(bram_pos.y - lyra_pos.y) + 20))
	view.handle_box_select(rect, false)
	assert_gte(view.selected_unit_ids.size(), 2, "box select picks the heroes inside")
	var ashfang_pos := GridMathScript.cell_to_local(mission.units_by_id["enemy_ashfang"].cell)
	view.handle_order_click(ashfang_pos)
	assert_true(sim.queued_commands.any(func(c): return str(c.get("type", "")) == "attack"), "right-click on enemy queues attack orders")

func test_all_missions_have_props_and_reachable_units() -> void:
	for index in range(1, 16):
		var loaded := MissionLoaderScript.load_fixture("res://content/fixtures/mission_%02d.json" % index)
		assert_true(bool(loaded.get("ok", false)), "mission %d validates" % index)
		var mission = MissionStateScript.new()
		assert_true(mission.configure(loaded.data).is_empty(), "mission %d configures" % index)
		assert_gt(mission.props_by_cell.size(), 5, "mission %d has authored props" % index)
		for gate_id in mission.gates_by_id.keys():
			mission.set_gate_open(gate_id, true)
		var hero = mission.units_by_id[mission.party_ids[0]]
		for unit in mission.all_units_sorted():
			if unit.kind == "hero":
				continue
			var reachable := false
			for offset in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var cell: Vector2i = unit.cell + offset
				if mission.grid.is_walkable(cell, hero.id) and not mission.grid.find_path(hero.cell, cell, hero.id).is_empty():
					reachable = true
					break
			assert_true(reachable, "mission %d: %s reachable" % [index, unit.id])

func test_fog_is_forest_veil_not_black_hole() -> void:
	var mission = _mission()
	var sim = TacticalSimulationScript.new(mission)
	var view = MissionViewScript.new()
	add_child_autofree(view)
	view.setup(mission, sim)
	var unseen: Color = view.fog_color_for_state(0)
	var explored: Color = view.fog_color_for_state(1)
	assert_almost_eq(unseen.a, 0.42, 0.01, "unseen fog is a light forest veil, terrain and crowns ghost through (not a black band at reference zoom)")
	assert_true(unseen.g > unseen.r and unseen.g > unseen.b, "unseen fog is dark forest green, not black")
	assert_almost_eq(explored.a, 0.35, 0.01, "explored fog only dims lightly")
	assert_eq(view.fog_color_for_state(2).a, 0.0, "visible cells have no fog tint")

func test_pick_unit_has_generous_topdown_touch_zone() -> void:
	var mission = _mission()
	var sim = TacticalSimulationScript.new(mission)
	var view = MissionViewScript.new()
	add_child_autofree(view)
	view.setup(mission, sim)
	var lyra = mission.units_by_id["hero_lyra"]
	var anchor := GridMathScript.cell_to_local(lyra.cell) + Vector2(0, -28)
	assert_eq(view._pick_unit(anchor + Vector2(0, -40)), lyra, "tap 40px above the figure heart still picks the hero")
	assert_eq(view._pick_unit(anchor + Vector2(-40, 0)), lyra, "tap 40px beside the figure still picks the hero")
	assert_null(view._pick_unit(GridMathScript.cell_to_local(Vector2i(0, 29))), "far empty ground picks nobody")
