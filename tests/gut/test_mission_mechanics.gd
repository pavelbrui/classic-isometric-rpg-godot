extends GutTest

## Mission mechanics: gates/levers, defence waves of dormant units,
## caravan/escort routes, new victory/defeat rules, save migration.

const MissionLoaderScript = preload("res://content/mission_loader.gd")
const MissionStateScript = preload("res://content/mission_state.gd")
const TacticalSimulationScript = preload("res://simulation/tactical_simulation.gd")
const EnemyAIScript = preload("res://simulation/enemy_ai.gd")

func _unit(id: String, kind: String, cell: Array, extra: Dictionary = {}) -> Dictionary:
	var unit := {
		"id": id, "name": id, "name_key": "unit." + id + ".name",
		"kind": kind, "faction": "party" if kind == "hero" else "wild" if kind == "enemy" else "neutral",
		"cell": cell, "hp": 100, "max_hp": 100, "damage": 10, "range": 1,
		"resource": 0, "max_resource": 0, "abilities": [],
	}
	unit.merge(extra, true)
	return unit

func _data(mechanics: Dictionary, rules: Dictionary, units: Array, triggers: Array = []) -> Dictionary:
	var blocked: Array = []
	for y in range(12):
		if y != 6:
			blocked.append([8, y])
	return {
		"id": "mechanics_test", "title": "Mechanics Test",
		"map": {"width": 16, "height": 12, "tile_count": 1,
			"tile_palette": {"grass": 0}, "blocked": blocked,
			"decor": [], "terrain": [], "props": []},
		"units": units,
		"party": ["hero_lyra"],
		"abilities": [], "effects": [], "dialogues": [],
		"quests": [{"id": "quest_test", "title_key": "quest.test.title", "title": "Test",
			"stages": ["briefing", "finish"], "initial_stage": "briefing"}],
		"triggers": triggers,
		"items": [], "shop_stock": [], "starting_inventory": [],
		"localization_keys": [],
		"mission_rules": rules,
		"mechanics": mechanics,
	}

func _state(data: Dictionary) -> Variant:
	var state = MissionStateScript.new()
	assert_eq(state.configure(data), [], "mechanics mission configures")
	return state

func test_gate_blocks_until_lever_pulled() -> void:
	var data := _data(
		{"gates": [{"id": "gate_east", "cell": [8, 6], "lever_id": "npc_lever", "open": false}]},
		{"victory": "eliminate_all_enemies", "defeat": "no_living_heroes", "reward_id": "r"},
		[
			_unit("hero_lyra", "hero", [2, 6]),
			_unit("npc_lever", "npc", [3, 6], {"role": "lever", "form": "lever", "damage": 0}),
			_unit("enemy_east", "enemy", [13, 6]),
		],
		[{"id": "trigger_lever", "event": "interaction", "source_id": "npc_lever",
			"action": "open_gate", "gate_id": "gate_east"}])
	var state = _state(data)
	assert_false(state.gate_is_open("gate_east"))
	assert_true(state.grid.find_path(Vector2i(2, 6), Vector2i(12, 6), "hero_lyra").is_empty(),
		"closed gate seals the only crossing")
	var sim = TacticalSimulationScript.new(state)
	sim.autocast_mode = "off"
	sim.queue_command({"type": "interact", "unit_id": "hero_lyra", "target_unit_id": "npc_lever"})
	for i in range(30):
		sim.step()
	assert_true(state.gate_is_open("gate_east"), "lever interaction opens the gate")
	assert_false(state.grid.find_path(Vector2i(2, 6), Vector2i(12, 6), "hero_lyra").is_empty(),
		"open gate lets the party through")
	assert_eq(state.props_by_cell[Vector2i(8, 6)], "gate_open")
	# Never close a gate on a unit standing in it.
	var hero = state.units_by_id["hero_lyra"]
	state.grid.remove_unit(hero.id, hero.cell)
	hero.cell = Vector2i(8, 6)
	state.grid.place_unit(hero.id, hero.cell)
	assert_false(state.set_gate_open("gate_east", false), "gate refuses to close on a unit")
	assert_true(state.gate_is_open("gate_east"))

func test_defence_wave_wakes_dormant_units() -> void:
	var data := _data(
		{"waves": [{"id": "wave_1", "at_tick": 60, "unit_ids": ["enemy_wave_a", "enemy_wave_b"]}]},
		{"victory": "survive_waves", "defeat": "no_living_heroes", "reward_id": "r"},
		[
			_unit("hero_lyra", "hero", [2, 6]),
			_unit("enemy_wave_a", "enemy", [13, 5], {"dormant": true, "leash_range": 40.0}),
			_unit("enemy_wave_b", "enemy", [13, 7], {"dormant": true, "leash_range": 40.0}),
		])
	var state = _state(data)
	var sim = TacticalSimulationScript.new(state)
	sim.autocast_mode = "off"
	for i in range(30):
		sim.step()
	assert_true(state.units_by_id["enemy_wave_a"].dormant, "wave stays dormant before its tick")
	assert_eq(state.terminal_state, "ongoing", "no victory while a wave is pending")
	for i in range(60):
		sim.step()
	assert_false(state.units_by_id["enemy_wave_a"].dormant, "wave wakes at its tick")
	assert_true(state.units_by_id["enemy_wave_a"].alerted)
	assert_eq(state.pending_wave_count(), 0)
	state.units_by_id["enemy_wave_a"].hp = 0
	state.units_by_id["enemy_wave_b"].hp = 0
	sim.step()
	assert_eq(state.terminal_state, "victory", "survive_waves wins once waves are beaten")

func test_caravan_route_arrives_and_wins() -> void:
	var data := _data(
		{"caravan": {"unit_id": "npc_caravan", "waypoints": [[5, 6], [12, 6]],
			"start_radius": 0.0, "move_every_actions": 1}},
		{"victory": "caravan_arrives", "defeat": "protected_dies", "reward_id": "r"},
		[
			_unit("hero_lyra", "hero", [2, 5]),
			_unit("npc_caravan", "npc", [2, 6], {"role": "caravan", "form": "caravan", "damage": 0}),
			_unit("enemy_far", "enemy", [15, 0], {"aggro_range": 1.0}),
		])
	# Gate cell (8,6) is open ground here: no gate declared, wall gap only.
	var state = _state(data)
	var sim = TacticalSimulationScript.new(state)
	sim.autocast_mode = "off"
	for i in range(400):
		sim.step()
		if state.terminal_state != "ongoing":
			break
	assert_true(state.route_arrived("caravan"), "caravan follows its route to the end")
	assert_eq(state.terminal_state, "victory")

func test_escort_waits_for_hero_and_protected_death_loses() -> void:
	var data := _data(
		{"escort": {"unit_id": "npc_ward", "waypoints": [[12, 6]],
			"start_radius": 3.0, "move_every_actions": 1}},
		{"victory": "escort_arrives", "defeat": "protected_dies", "reward_id": "r"},
		[
			_unit("hero_lyra", "hero", [2, 2]),
			_unit("npc_ward", "npc", [2, 6], {"role": "escort", "damage": 0}),
			_unit("enemy_far", "enemy", [15, 0], {"aggro_range": 1.0}),
		])
	var state = _state(data)
	var sim = TacticalSimulationScript.new(state)
	sim.autocast_mode = "off"
	for i in range(60):
		sim.step()
	assert_eq(state.units_by_id["npc_ward"].cell, Vector2i(2, 6),
		"escort waits until a hero is near")
	state.units_by_id["npc_ward"].hp = 0
	sim.step()
	assert_eq(state.terminal_state, "defeat", "protected death loses the mission")

func test_enemy_prefers_hero_over_caravan_but_hunts_caravan() -> void:
	var data := _data(
		{"caravan": {"unit_id": "npc_caravan", "waypoints": [[12, 6]], "start_radius": 0.0}},
		{"victory": "caravan_arrives", "defeat": "protected_dies", "reward_id": "r"},
		[
			_unit("hero_lyra", "hero", [10, 6]),
			_unit("npc_caravan", "npc", [11, 6], {"role": "caravan", "form": "caravan", "damage": 0}),
			_unit("enemy_raider", "enemy", [13, 6]),
		])
	var state = _state(data)
	var ai = EnemyAIScript.new()
	var enemy = state.units_by_id["enemy_raider"]
	assert_eq(ai._nearest_living_hero(state, enemy).id, "hero_lyra",
		"hero stepping in front draws the attack")
	state.units_by_id["hero_lyra"].hp = 0
	enemy.current_target_id = ""
	assert_eq(ai._nearest_living_hero(state, enemy).id, "npc_caravan",
		"without heroes the caravan is prey")

func test_mechanics_state_round_trips_through_save() -> void:
	var data := _data(
		{"gates": [{"id": "gate_east", "cell": [8, 6], "lever_id": "npc_lever", "open": false}],
			"waves": [{"id": "wave_1", "at_tick": 10, "unit_ids": ["enemy_wave_a"]}],
			"caravan": {"unit_id": "npc_caravan", "waypoints": [[5, 6], [12, 6]], "start_radius": 0.0}},
		{"victory": "caravan_arrives", "defeat": "protected_dies", "reward_id": "r"},
		[
			_unit("hero_lyra", "hero", [2, 5]),
			_unit("npc_lever", "npc", [3, 6], {"role": "lever", "form": "lever", "damage": 0}),
			_unit("npc_caravan", "npc", [2, 6], {"role": "caravan", "form": "caravan", "damage": 0}),
			_unit("enemy_wave_a", "enemy", [13, 5], {"dormant": true, "leash_range": 40.0}),
		])
	var state = _state(data)
	state.set_gate_open("gate_east", true)
	state.advance_waves(20)
	var save: Dictionary = state.to_save_dictionary()
	var restored = _state(data)
	assert_eq(restored.restore_save_dictionary(save), [], "mechanics save restores")
	assert_true(restored.gate_is_open("gate_east"), "open gate survives save")
	assert_eq(restored.pending_wave_count(), 0, "fired wave survives save")
	assert_false(restored.units_by_id["enemy_wave_a"].dormant, "woken unit stays awake")

func test_old_save_subset_migrates_new_units() -> void:
	var data := _data({}, {"victory": "eliminate_all_enemies", "defeat": "no_living_heroes", "reward_id": "r"},
		[
			_unit("hero_lyra", "hero", [2, 6]),
			_unit("hero_newcomer", "hero", [2, 7]),
			_unit("enemy_east", "enemy", [13, 6]),
		])
	data["party"] = ["hero_lyra", "hero_newcomer"]
	var state = _state(data)
	var save: Dictionary = state.to_save_dictionary()
	# Simulate a save written before hero_newcomer joined this mission.
	save["units"] = save["units"].filter(func(u): return str(u.id) != "hero_newcomer")
	save["party_member_ids"] = ["hero_lyra"]
	save.erase("mechanics_state")
	var restored = _state(data)
	assert_eq(restored.restore_save_dictionary(save), [], "subset save migrates instead of failing")
	assert_true(restored.party_ids.has("hero_newcomer"), "new companion rejoins the party")
	assert_true(restored.units_by_id["hero_newcomer"].is_alive())

func test_loader_validates_mechanics() -> void:
	var good := _data(
		{"gates": [{"id": "gate_east", "cell": [8, 6], "lever_id": "npc_lever"}],
			"waves": [{"id": "wave_1", "at_tick": 10, "unit_ids": ["enemy_wave_a"]}],
			"caravan": {"unit_id": "npc_caravan", "waypoints": [[5, 6]]}},
		{"victory": "caravan_arrives", "defeat": "protected_dies", "reward_id": "r"},
		[
			_unit("hero_lyra", "hero", [2, 5]),
			_unit("npc_lever", "npc", [3, 6], {"role": "lever", "form": "lever", "damage": 0}),
			_unit("npc_caravan", "npc", [2, 6], {"role": "caravan", "form": "caravan", "damage": 0}),
			_unit("enemy_wave_a", "enemy", [13, 5], {"dormant": true}),
		],
		[{"id": "trigger_lever", "event": "interaction", "source_id": "npc_lever",
			"action": "open_gate", "gate_id": "gate_east"}])
	# Localization manifest is empty in the synthetic fixture; only
	# mechanics/rule errors matter here.
	var errors: Array = MissionLoaderScript.validate(good).errors
	for error in errors:
		assert_false(str(error).contains("gate") or str(error).contains("Wave") or str(error).contains("mechanics") or str(error).contains("rule"),
			"valid mechanics pass validation: " + str(error))
	var bad := _data(
		{"gates": [{"id": "gate_east", "cell": [8, 6], "lever_id": "enemy_wave_a"}],
			"waves": [{"id": "wave_1", "at_tick": -5, "unit_ids": ["npc_caravan"]}],
			"caravan": {"unit_id": "npc_caravan", "waypoints": [[8, 3]]}},
		{"victory": "bogus_rule", "defeat": "no_living_heroes", "reward_id": "r"},
		[
			_unit("hero_lyra", "hero", [2, 5]),
			_unit("npc_caravan", "npc", [2, 6], {"role": "caravan", "form": "caravan", "damage": 0}),
			_unit("enemy_wave_a", "enemy", [13, 5], {"dormant": true}),
		])
	var bad_errors: Array = MissionLoaderScript.validate(bad).errors
	var joined := " ".join(bad_errors)
	assert_true(joined.contains("lever must resolve to an NPC"))
	assert_true(joined.contains("must resolve to an enemy"))
	assert_true(joined.contains("waypoint"))
	assert_true(joined.contains("victory rule is unsupported"))
