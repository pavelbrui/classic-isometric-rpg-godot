extends GutTest

## Campaign content 09-21: party by chapter, mechanics per mission,
## quest chains, save round-trips, lever reachability with gates shut.

const MissionLoaderScript = preload("res://content/mission_loader.gd")
const MissionStateScript = preload("res://content/mission_state.gd")
const RosterScript = preload("res://simulation/roster.gd")

const EXPECTED := {
	9: {"id": "bandit_treasure_09", "party": 4, "victory": "eliminate_all_enemies"},
	10: {"id": "adamantine_mines_10", "party": 4, "victory": "eliminate_all_enemies"},
	11: {"id": "lost_caravan_11", "party": 5, "victory": "caravan_arrives"},
	12: {"id": "squirrel_attack_12", "party": 5, "victory": "survive_waves"},
	13: {"id": "stone_web_13", "party": 5, "victory": "eliminate_all_enemies"},
	14: {"id": "dragon_slayer_14", "party": 5, "victory": "eliminate_all_enemies"},
	15: {"id": "druid_grove_15", "party": 5, "victory": "escort_arrives"},
	16: {"id": "medicine_hamlet_16", "party": 5, "victory": "escort_arrives"},
	17: {"id": "mire_guide_17", "party": 5, "victory": "escort_arrives"},
	18: {"id": "astrologer_18", "party": 5, "victory": "survive_waves"},
	19: {"id": "amulet_riddle_19", "party": 5, "victory": "eliminate_all_enemies"},
	20: {"id": "oracle_20", "party": 5, "victory": "eliminate_all_enemies"},
	21: {"id": "sword_chase_21", "party": 5, "victory": "eliminate_all_enemies"},
}

func _load(index: int) -> Variant:
	var loaded: Dictionary = MissionLoaderScript.load_fixture(
		"res://content/fixtures/mission_%02d.json" % index)
	assert_true(bool(loaded.get("ok", false)),
		"mission %d validates: %s" % [index, str(loaded.get("errors", []))])
	var state = MissionStateScript.new()
	assert_eq(state.configure(loaded.data), [], "mission %d configures" % index)
	return state

func test_new_missions_party_and_rules() -> void:
	for index in EXPECTED.keys():
		var state = _load(index)
		var expected: Dictionary = EXPECTED[index]
		assert_eq(state.id, str(expected.id))
		assert_eq(state.party_ids.size(), int(expected.party),
			"%s party size by chapter" % state.id)
		assert_eq(state.victory_rule, str(expected.victory))
		assert_true(state.party_ids.has("hero_sella"), "Sella from chapter 7 on")
		if index >= 11:
			assert_true(state.party_ids.has("hero_mira"), "Mira from chapter 11 on")
			var mira = state.units_by_id["hero_mira"]
			assert_true(mira.ability_ids.has("mend"), "Mira is the cleric")
		else:
			assert_false(state.party_ids.has("hero_mira"), "Mira not before chapter 11")

func test_new_missions_mechanics_wired() -> void:
	var mines = _load(10)
	assert_false(mines.gate_is_open("gate_mine"), "mine gate starts shut")
	var hero = mines.units_by_id[mines.party_ids[0]]
	var lever = mines.units_by_id["npc_mine_lever"]
	var lever_reachable := false
	for offset in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if not mines.grid.find_path(hero.cell, lever.cell + offset, hero.id).is_empty():
			lever_reachable = true
	assert_true(lever_reachable, "lever reachable while gate is shut")
	assert_true(mines.grid.find_path(hero.cell, Vector2i(30, 13), hero.id).is_empty(),
		"seam unreachable until the gate opens")

	var caravan = _load(11)
	assert_true(caravan.routes_by_unit_id.has("npc_supply_caravan"))
	assert_eq(caravan.pending_wave_count(), 1, "ambush wave declared")
	assert_true(caravan.units_by_id["enemy_ambush_orc_11"].dormant)

	var squirrels = _load(12)
	assert_eq(squirrels.pending_wave_count(), 3, "three squirrel waves")
	assert_true(squirrels.units_by_id["enemy_squirrel_king_12"].dormant)
	assert_true(squirrels.units_by_id["enemy_squirrel_king_12"].is_boss)

	var dragon = _load(14)
	var boss = dragon.units_by_id["enemy_cinder_dragon_14"]
	assert_true(boss.is_boss)
	assert_eq(boss.form, "dragon_fire")
	assert_true(boss.ability_ids.has("fireball"), "dragon breathes fire")

	var grove = _load(15)
	assert_true(grove.routes_by_unit_id.has("npc_elder_wren"))
	assert_eq(grove.units_by_id["npc_elder_wren"].role, "escort")

func test_missions_16_to_21_mechanics_wired() -> void:
	var medicine = _load(16)
	assert_true(medicine.routes_by_unit_id.has("npc_herbalist_sana"))
	assert_eq(medicine.units_by_id["npc_herbalist_sana"].role, "escort")
	assert_eq(medicine.pending_wave_count(), 1, "fever ambush wave declared")

	var guide = _load(17)
	assert_true(guide.routes_by_unit_id.has("npc_guide_petr"))
	var route: Array = guide.routes_by_unit_id["npc_guide_petr"].get("waypoints", [])
	assert_gte(route.size(), 4, "mire route bends through the swamp")

	var astrologer = _load(18)
	assert_eq(astrologer.pending_wave_count(), 3, "three night waves")
	assert_true(astrologer.units_by_id["enemy_star_wraith_18"].is_boss)
	assert_true(astrologer.units_by_id["enemy_star_wraith_18"].dormant)

	var amulet = _load(19)
	assert_false(amulet.gate_is_open("gate_amulet"), "ruin gate starts shut")
	var hero = amulet.units_by_id[amulet.party_ids[0]]
	var lever = amulet.units_by_id["npc_amulet_lever"]
	var lever_reachable := false
	for offset in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if not amulet.grid.find_path(hero.cell, lever.cell + offset, hero.id).is_empty():
			lever_reachable = true
	assert_true(lever_reachable, "amulet lever reachable while gate is shut")
	assert_true(amulet.grid.find_path(hero.cell, Vector2i(31, 14), hero.id).is_empty(),
		"amulet guardian unreachable until the gate opens")

	var oracle = _load(20)
	assert_eq(oracle.pending_wave_count(), 1, "shrine dead wave declared")
	assert_true(oracle.units_by_id["enemy_oracle_keeper_20"].is_boss)

	var chase = _load(21)
	var thief = chase.units_by_id["enemy_sword_thief_21"]
	assert_true(thief.is_boss)
	assert_gte(thief.patrol_cells.size(), 4, "sword thief runs the toll loop")

func test_missions_16_to_21_every_unit_reachable() -> void:
	# BFS connectivity through the real grid: every unit (party, NPC,
	# enemy, boss) must be approachable from the lead hero's spawn with
	# gates opened; dormant ambushers included.
	for index in range(16, 22):
		var state = _load(index)
		for gate_id in state.gates_by_id.keys():
			state.set_gate_open(str(gate_id), true)
		var hero = state.units_by_id[state.party_ids[0]]
		for unit_id in state.units_by_id.keys():
			var unit = state.units_by_id[unit_id]
			if unit.id == hero.id:
				continue
			var approachable: bool = unit.cell == hero.cell
			for offset in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if approachable:
					break
				if not state.grid.find_path(hero.cell, unit.cell + offset, hero.id).is_empty():
					approachable = true
			assert_true(approachable,
				"%s: %s at %s approachable" % [state.id, unit.id, str(unit.cell)])

func test_new_missions_quest_chains_and_saves() -> void:
	for index in EXPECTED.keys():
		var state = _load(index)
		assert_eq(state.quest_states_by_id.size(), 1, "one quest in %s" % state.id)
		var stages: Array = state.quests_by_id.values()[0].get("stages", [])
		assert_gte(stages.size(), 2, "quest chain has stages")
		for stage in stages:
			var has_trigger := false
			for trigger in state.triggers:
				if str(trigger.get("from_stage", "")) == str(stage):
					has_trigger = true
			assert_true(has_trigger, "%s stage %s has a trigger" % [state.id, stage])
		var save: Dictionary = state.to_save_dictionary()
		var restored = _load(index)
		assert_eq(restored.restore_save_dictionary(save), [],
			"%s save round-trips" % state.id)
		assert_eq(restored.party_ids.size(), state.party_ids.size())

func test_campaign_gating_extends_to_21() -> void:
	var catalog: Array = []
	for index in range(1, 22):
		var loaded: Dictionary = MissionLoaderScript.load_fixture(
			"res://content/fixtures/mission_%02d.json" % index)
		catalog.append(str(loaded.data.get("id", "")))
	assert_false(RosterScript.mission_unlocked(8, catalog, [], catalog[0]),
		"mission 9 locked until 8 is done")
	assert_true(RosterScript.mission_unlocked(8, catalog, [catalog[7]], catalog[0]),
		"mission 9 opens after 8")
	assert_true(RosterScript.mission_unlocked(14, catalog, [catalog[13]], catalog[0]),
		"mission 15 opens after 14")
	assert_false(RosterScript.mission_unlocked(20, catalog, [], catalog[0]),
		"mission 21 locked until 20 is done")
	assert_true(RosterScript.mission_unlocked(20, catalog, [catalog[19]], catalog[0]),
		"mission 21 opens after 20")
