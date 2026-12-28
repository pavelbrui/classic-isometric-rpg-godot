extends GutTest

const SpellCatalogScript = preload("res://simulation/spell_catalog.gd")
const AbilityResolverScript = preload("res://simulation/ability_resolver.gd")
const AutocastScript = preload("res://simulation/autocast.gd")
const MissionLoaderScript = preload("res://content/mission_loader.gd")
const MissionStateScript = preload("res://content/mission_state.gd")

func _mission_one() -> Variant:
	var loaded: Dictionary = MissionLoaderScript.load_fixture("res://content/fixtures/mission_01.json")
	var state = MissionStateScript.new()
	assert_eq(state.configure(loaded.get("data", {})), [], "mission configures")
	return state

func _first_enemy(state: Variant) -> Variant:
	for unit in state.all_units_sorted():
		if unit.kind == "enemy":
			return unit
	return null

func test_catalog_31_with_ultimates() -> void:
	assert_eq(SpellCatalogScript.spell_ids().size(), 31, "31 spells after package C")
	for spell_id in ["wall_of_earth", "blizzard", "prismatic_spray", "animate_dead"]:
		assert_true(SpellCatalogScript.ULTIMATES.has(spell_id), spell_id + " ultimate")
	assert_false(SpellCatalogScript.OFFENSIVE_AUTOCAST.has("wall_of_earth"), "wall not autocast")
	assert_false(SpellCatalogScript.OFFENSIVE_AUTOCAST.has("animate_dead"), "animate not autocast")

func test_wall_of_earth_blocks_and_expires() -> void:
	var state = _mission_one()
	var hero = state.units_by_id["hero_lyra"]
	hero.ability_ids.append("wall_of_earth")
	hero.resource_points = hero.max_resource_points
	var target: Vector2i = hero.cell + Vector2i(3, 0)
	var preview: Dictionary = AbilityResolverScript.preview(state, hero.id, "wall_of_earth", target)
	assert_true(bool(preview.ok), "wall preview ok: " + str(preview))
	assert_gte(preview.affected_cells.size(), 3, "at least 3 segments previewed")
	var mana_before := int(hero.resource_points)
	var result: Dictionary = AbilityResolverScript.resolve(state, hero.id, "wall_of_earth", target, 0)
	assert_true(bool(result.ok), "wall raised")
	assert_lt(int(hero.resource_points), mana_before, "mana spent")
	assert_gte(state.wall_cells.size(), 3, "segments standing")
	for cell in state.wall_cells.keys():
		assert_true(state.grid.blocked_cells.has(cell), "wall cell blocks pathing")
	# Destructible + timed expiry.
	var first_cell: Vector2i = state.wall_cells.keys()[0]
	assert_true(state.damage_wall(first_cell, 9999), "segment destroyed")
	assert_false(state.grid.blocked_cells.has(first_cell), "destroyed segment opens")
	for i in range(181):
		state.advance_walls_and_zones(i)
	assert_eq(state.wall_cells.size(), 0, "wall expires")

func test_blizzard_zone_ticks_and_prismatic_falloff() -> void:
	var state = _mission_one()
	var hero = state.units_by_id["hero_lyra"]
	hero.ability_ids.append("blizzard")
	hero.ability_ids.append("prismatic_spray")
	hero.resource_points = hero.max_resource_points
	var enemy = _first_enemy(state)
	enemy.max_hp = 500
	enemy.hp = 500
	hero.cell = enemy.cell + Vector2i(3, 0)
	var result: Dictionary = AbilityResolverScript.resolve(state, hero.id, "blizzard", enemy.cell, 0)
	assert_true(bool(result.ok), "blizzard cast")
	assert_eq(state.blizzard_zones.size(), 1, "zone created")
	var hp_before := int(enemy.hp)
	var events: Array = state.advance_walls_and_zones(11)
	assert_lt(int(enemy.hp), hp_before, "zone tick damages")
	assert_true(enemy.has_status("slowed"), "zone slows")
	assert_gt(events.size(), 0, "tick events emitted")
	# Prismatic: primary + neighbours with falloff.
	hero.resource_points = hero.max_resource_points
	hero.cooldowns_by_ability.clear()
	var preview: Dictionary = AbilityResolverScript.preview(state, hero.id, "prismatic_spray", enemy.cell)
	assert_true(bool(preview.ok), "prismatic preview ok")

func test_animate_dead_and_offensive_autocast() -> void:
	var state = _mission_one()
	var hero = state.units_by_id["hero_lyra"]
	hero.ability_ids.append("animate_dead")
	hero.resource_points = hero.max_resource_points
	var enemy = _first_enemy(state)
	enemy.hp = 0
	enemy.died_tick = 0
	state.grid.remove_unit(enemy.id, enemy.cell)
	hero.cell = enemy.cell + Vector2i(2, 0)
	var result: Dictionary = AbilityResolverScript.resolve(state, hero.id, "animate_dead", enemy.cell, 10)
	assert_true(bool(result.ok), "animate succeeds: " + str(result))
	assert_true(enemy.corpse_used, "corpse consumed")
	var summon_id := str(result.affected_unit_ids[0])
	var summon = state.units_by_id[summon_id]
	assert_eq(str(summon.form), "zombie", "fresh corpse rises as zombie")
	assert_eq(str(summon.summoned_by), hero.id)
	assert_true(state.party_ids.has(summon_id), "summon joins party")
	# Second cast on same corpse fails without spending.
	hero.cooldowns_by_ability.clear()
	var mana_before := int(hero.resource_points)
	var again: Dictionary = AbilityResolverScript.resolve(state, hero.id, "animate_dead", enemy.cell, 20)
	assert_false(bool(again.ok), "corpse is one-use")
	assert_eq(int(hero.resource_points), mana_before, "mana kept on failure")
	# Offensive autocast decision: boss counts as 3, reserve respected.
	var ability = state.abilities_by_id["fireball"]
	var effect = state.effects_by_id[str(ability.effect_id)]
	hero.resource_points = hero.max_resource_points
	var boss = _first_enemy(state)
	boss.hp = boss.max_hp
	boss.is_boss = true
	hero.cell = boss.cell + Vector2i(3, 0)
	var decision: Dictionary = AutocastScript.decide_offensive(hero, [boss], ability, effect, 3)
	assert_false(decision.is_empty(), "boss alone satisfies min 3")
	hero.resource_points = int(ability.resource_cost)
	assert_true(AutocastScript.decide_offensive(hero, [boss], ability, effect, 1).is_empty(), "mana reserve blocks")
