extends GutTest

const PackageEScript = preload("res://simulation/package_e.gd")
const TownSystemScript = preload("res://simulation/town_system.gd")
const EnemyAIScript = preload("res://simulation/enemy_ai.gd")
const AbilityResolverScript = preload("res://simulation/ability_resolver.gd")
const MissionLoaderScript = preload("res://content/mission_loader.gd")
const MissionStateScript = preload("res://content/mission_state.gd")
const TacticalSimulationScript = preload("res://simulation/tactical_simulation.gd")

func _mission(path: String = "res://content/fixtures/mission_01.json") -> Variant:
	var loaded: Dictionary = MissionLoaderScript.load_fixture(path)
	var state = MissionStateScript.new()
	assert_eq(state.configure(loaded.get("data", {})), [], "mission configures")
	return state

func test_inn_board_deterministic_distinct_and_lifecycle() -> void:
	var board_a := PackageEScript.inn_board("plagat", 3, 1)
	var board_b := PackageEScript.inn_board("plagat", 3, 1)
	assert_eq(board_a.size(), 3, "three offers")
	assert_eq(str(board_a[0].id), str(board_b[0].id), "deterministic board")
	var kinds := {}
	for offer in board_a:
		kinds[str(offer.type)] = true
		assert_lte(int(offer.gold), 90 + 24 * 3, "gold capped by chapter")
	assert_eq(kinds.size(), 3, "distinct kinds")
	var state = _mission()
	var campaign = state.campaign
	var offers := TownSystemScript.inn_board(campaign, "plagat", 3)
	var accepted: Dictionary = TownSystemScript.accept_inn_quest(campaign, "plagat", 3, str(offers[0].id))
	assert_true(bool(accepted.ok), "accept inn quest")
	assert_eq(TownSystemScript.inn_active_count(campaign), 1)
	# Deadline failure + reputation penalty.
	var record: Dictionary = campaign.inn_quests[0]
	var advanced: Dictionary = TownSystemScript.advance_town_day(campaign, int(record.deadline_day) + 1)
	assert_true(advanced.failed.has(str(record.id)), "overdue quest fails")
	assert_lt(TownSystemScript.reputation(campaign, "plagat"), 0, "reputation penalty")
	# Ready quest turn-in choices.
	var offers2 := TownSystemScript.inn_board(campaign, "plagat", 3)
	var accepted2: Dictionary = TownSystemScript.accept_inn_quest(campaign, "plagat", 3, str(offers2[0].id))
	assert_true(bool(accepted2.ok))
	var record2: Dictionary = campaign.inn_quests[campaign.inn_quests.size() - 1]
	if str(record2.type) == "nest":
		campaign.bestiary_kills[str(record2.form)] = int(record2.baseline_kills) + int(record2.target)
	else:
		record2["objective_done"] = true
	assert_true(TownSystemScript.inn_quest_ready(campaign, record2), "quest ready")
	var gold_before := int(campaign.gold)
	var turned: Dictionary = TownSystemScript.turn_in_inn_quest(state, str(record2.id), "gold", "hero_lyra")
	assert_true(bool(turned.ok), "turn in")
	assert_gt(int(campaign.gold), gold_before, "gold reward paid")

func test_treasure_variance_ev_and_chest_open() -> void:
	var total := 0
	var tiers := {}
	for seed_value in range(400):
		var roll := PackageEScript.treasure_roll(90, 1, seed_value * 31 + 7)
		total += int(roll.gold)
		tiers[str(roll.tier)] = true
	var average := float(total) / 400.0
	assert_between(average, 70.0, 140.0, "treasure EV near base 102: %.1f" % average)
	assert_true(tiers.has("empty") and tiers.has("jackpot"), "variance tiers appear")
	var state = _mission("res://content/fixtures/mission_09.json")
	assert_false(state.treasure_chests.is_empty(), "authored chest configured")
	var cell: Vector2i = state.treasure_chests.keys()[0]
	assert_true(state.grid.blocked_cells.has(cell), "closed chest blocks")
	var hero = state.units_by_id[str(state.party_ids[0])]
	# Teleport next to the chest for the open test.
	state.grid.remove_unit(hero.id, hero.cell)
	var approach: Vector2i = state.grid.find_nearest_walkable(cell + Vector2i(1, 0), 4, hero.id)
	hero.cell = approach
	state.grid.place_unit(hero.id, approach)
	var gold_before := int(state.campaign.gold)
	var result: Dictionary = state.open_treasure_chest(hero.id, cell)
	assert_true(bool(result.ok), "chest opens: " + str(result))
	assert_gte(int(state.campaign.gold), gold_before, "gold granted")
	assert_false(state.grid.blocked_cells.has(cell), "opened chest unblocks")
	var again: Dictionary = state.open_treasure_chest(hero.id, cell)
	assert_false(bool(again.ok), "chest opens once")
	# Opened state survives save mechanics round-trip.
	var saved: Dictionary = state.mechanics_to_dictionary()
	var state2 = _mission("res://content/fixtures/mission_09.json")
	assert_eq(state2.mechanics_restore(saved), [])
	assert_true(bool(state2.treasure_chests[cell].opened), "opened chest restored")

func test_downed_hero_bleedout_and_revive() -> void:
	var state = _mission()
	var hero = state.units_by_id["hero_bram"]
	hero.hp = 10
	assert_eq(state.apply_hero_damage(hero, 15), "downed", "hero falls, not dies")
	assert_true(hero.downed)
	assert_gt(hero.downed_ticks_left, 0)
	hero.hp += 30
	assert_true(state.revive_if_healed(hero), "heal revives")
	assert_false(hero.downed)
	# Bleed-out timer kills.
	hero.hp = 5
	assert_eq(state.apply_hero_damage(hero, 8), "downed")
	hero.downed_ticks_left = 2
	var simulation = TacticalSimulationScript.new(state)
	for i in range(4):
		simulation.step()
	assert_false(hero.downed, "bleed-out ends downed")
	assert_lte(hero.hp, 0, "bleed-out kills")
	# Massive overkill kills outright.
	var hero2 = state.units_by_id["hero_lyra"]
	hero2.hp = 10
	assert_eq(state.apply_hero_damage(hero2, 10000), "dead", "overkill threshold")

func test_succubus_charm_and_countermeasures() -> void:
	assert_between(PackageEScript.charm_chance(8), 0.6, 0.8, "base charm chance")
	assert_lt(PackageEScript.charm_chance(20, 50.0), PackageEScript.charm_chance(8), "spirit/resist help")
	var state = _mission()
	# Two standing heroes minimum: mission 1 party may be solo; add bram+lyra check.
	var heroes: Array = []
	for hero_id in state.party_ids:
		heroes.append(state.units_by_id[str(hero_id)])
	if heroes.size() < 2:
		# Borrow a second hero definition from units if present.
		for unit in state.all_units_sorted():
			if unit.kind == "hero" and not heroes.has(unit):
				heroes.append(unit)
				if not state.party_ids.has(unit.id):
					state.party_ids.append(unit.id)
				break
	assert_gte(heroes.size(), 2, "two heroes for charm test")
	var succubus: Variant = null
	for unit in state.all_units_sorted():
		if unit.kind == "enemy":
			succubus = unit
			break
	succubus.form = "succubus"
	succubus.damage = 5
	var target = heroes[0]
	target.max_hp = 300
	target.hp = 300
	var ai = EnemyAIScript.new()
	ai.crit_roll_override = 0.0  # hit + charm attempt + resist all succeed
	var event: Dictionary = ai.attack_unit(succubus, target, state, 0)
	assert_true(bool(event.get("charmed_target", false)), "succubus charms: " + str(event))
	assert_eq(str(target.charmed_by), str(succubus.id))
	# Blessing breaks charm. Caster must be a class caster (not Bram).
	var caster = heroes[2] if heroes.size() > 2 else heroes[1]
	if not caster.ability_ids.has("blessing"):
		caster.ability_ids.append("blessing")
	caster.resource_points = caster.max_resource_points
	# Move caster in range.
	state.grid.remove_unit(caster.id, caster.cell)
	var near: Vector2i = state.grid.find_nearest_walkable(target.cell + Vector2i(1, 0), 4, caster.id)
	caster.cell = near
	state.grid.place_unit(caster.id, near)
	var result: Dictionary = AbilityResolverScript.resolve(state, caster.id, "blessing", target.cell, 10)
	assert_true(bool(result.ok), "blessing casts: " + str(result))
	assert_eq(str(target.charmed_by), "", "blessing breaks charm")

func test_uniques_sets_and_never_sold() -> void:
	var state = _mission()
	for definition_data in PackageEScript.special_item_defs():
		assert_true(state.item_defs_by_id.has(str(definition_data.id)), "special def registered")
		assert_eq(int(definition_data.price), 0, "specials not priced for sale")
	var totals2 := PackageEScript.set_bonus_totals({"roadwarden": 2})
	assert_eq(float(totals2.armor), 2.0)
	assert_eq(float(totals2.max_hp), 35.0)
	var totals3 := PackageEScript.set_bonus_totals({"roadwarden": 3, "quiet_dawn": 3})
	assert_eq(float(totals3.speed_percent), 14.0)
	assert_eq(float(totals3.magic_power), 10.0)
	# Equip two roadwarden pieces: set bonus merges into enchant totals.
	var hero_id := str(state.party_ids[0])
	for item_id in ["set_roadwarden_helm", "set_roadwarden_mail"]:
		var added: Dictionary = state.inventory.add_item(hero_id, item_id, "test_" + item_id, 1)
		assert_true(bool(added.ok), "add set piece")
		assert_true(state.inventory.equip(hero_id, "test_" + item_id), "equip set piece")
	assert_eq(int(state.set_counts(hero_id).get("roadwarden", 0)), 2, "two pieces counted")
	assert_gte(float(state.enchant_totals(hero_id).get("armor", 0.0)), 2.0, "set armor in totals")
	# Grant special item skips owned pieces.
	var granted := TownSystemScript.grant_special_item(state, hero_id)
	assert_false(granted.is_empty(), "special item granted")
	assert_false(granted in ["set_roadwarden_helm", "set_roadwarden_mail"], "owned skipped")

func test_succubus_spawns_in_authored_mission() -> void:
	var state = _mission("res://content/fixtures/mission_19.json")
	var succubus = state.units_by_id.get("enemy_amulet_succubus_19")
	assert_not_null(succubus, "amulet riddle spawns a succubus")
	assert_eq(str(succubus.form), "succubus")
	assert_eq(str(succubus.kind), "enemy")
	assert_true(succubus.is_alive())
	assert_gt(int(succubus.range_cells), 1, "ranged charmer, not a melee clone")

func test_set_speed_bonus_moves_hero_faster() -> void:
	var state = _mission()
	var hero_id := str(state.party_ids[0])
	for item_id in ["set_roadwarden_helm", "set_roadwarden_mail", "set_roadwarden_boots"]:
		assert_true(bool(state.inventory.add_item(hero_id, item_id, "speed_" + item_id, 1).ok))
		assert_true(state.inventory.equip(hero_id, "speed_" + item_id))
	assert_eq(float(state.enchant_totals(hero_id).get("speed_percent", 0.0)), 14.0,
		"3-piece roadwarden speed in totals")
	var simulation = TacticalSimulationScript.new(state)
	var boosted := 0
	for i in range(100):
		boosted += int(simulation.call("_movement_steps", hero_id))
	assert_eq(boosted, 114, "+14% set speed = 114 cells per 100 intervals")
	var plain_id := str(state.party_ids[1])
	var plain := 0
	for i in range(100):
		plain += int(simulation.call("_movement_steps", plain_id))
	assert_eq(plain, 100, "no set = authored pace")

func test_walk_and_cast_out_of_range() -> void:
	var state = _mission()
	var simulation = TacticalSimulationScript.new(state)
	var caster = null
	for hero_id in state.party_ids:
		var hero = state.units_by_id[hero_id]
		if hero.ability_ids.has("fireball"):
			caster = hero
			break
	assert_not_null(caster, "a fireball caster in mission 1 party")
	caster.resource_points = caster.max_resource_points
	# Target an enemy well beyond fireball range.
	var target = null
	var best := 0
	for unit in state.all_units_sorted():
		if unit.kind == "enemy" and unit.is_alive():
			var distance: int = absi(unit.cell.x - caster.cell.x) + absi(unit.cell.y - caster.cell.y)
			if distance > best:
				best = distance
				target = unit
	assert_gt(best, 6, "target starts out of range: %d" % best)
	var hp_before: int = target.hp
	simulation.queue_command({"type": "cast_move_ability", "unit_id": caster.id,
		"ability_id": "fireball", "target_cell": target.cell})
	for i in range(600):
		simulation.step()
		if target.hp < hp_before or not target.is_alive():
			break
	assert_true(target.hp < hp_before or not target.is_alive(),
		"caster walked into range and cast (hp %d -> %d)" % [hp_before, target.hp])
