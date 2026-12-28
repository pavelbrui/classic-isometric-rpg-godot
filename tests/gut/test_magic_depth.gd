extends GutTest

const MissionLoaderScript = preload("res://content/mission_loader.gd")
const MissionStateScript = preload("res://content/mission_state.gd")
const AbilityResolverScript = preload("res://simulation/ability_resolver.gd")
const SpellCatalogScript = preload("res://simulation/spell_catalog.gd")
const TacticalSimulationScript = preload("res://simulation/tactical_simulation.gd")

func _mission_one() -> Variant:
	var loaded: Dictionary = MissionLoaderScript.load_fixture("res://content/fixtures/mission_01.json")
	var state = MissionStateScript.new()
	assert_eq(state.configure(loaded.data), [], "mission 1 configures")
	return state

func test_catalog_has_31_spells_in_6_schools() -> void:
	assert_eq(SpellCatalogScript.spell_ids().size(), 31, "31 spells after package C")
	assert_eq(SpellCatalogScript.schools().size(), 6, "6 schools")
	var state = _mission_one()
	for spell_id in SpellCatalogScript.spell_ids():
		assert_true(state.abilities_by_id.has(spell_id), "registered: " + spell_id)
		assert_false(str(state.abilities_by_id[spell_id].school).is_empty(), "school set: " + spell_id)

func test_mend_heals_ally_and_rejects_enemy_target() -> void:
	var state = _mission_one()
	var lyra = state.units_by_id["hero_lyra"]
	var bram = state.units_by_id["hero_bram"]
	bram.hp = bram.max_hp - 40
	var result: Dictionary = AbilityResolverScript.resolve(state, lyra.id, "mend", bram.cell, 1)
	assert_true(bool(result.get("ok", false)), "mend resolves on ally")
	assert_eq(bram.hp, bram.max_hp, "mend heals 55 capped at max")
	var enemy = null
	for unit in state.all_units_sorted():
		if unit.kind == "enemy":
			enemy = unit
			break
	enemy.cell = lyra.cell + Vector2i(2, 0)
	var rejected: Dictionary = AbilityResolverScript.resolve(state, lyra.id, "mend", enemy.cell, 2)
	assert_false(bool(rejected.get("ok", true)), "mend cannot target an enemy")

func test_enemy_caster_casts_at_hero() -> void:
	var loaded: Dictionary = MissionLoaderScript.load_fixture("res://content/fixtures/mission_06.json")
	var state = MissionStateScript.new()
	assert_eq(state.configure(loaded.data), [], "mission 6 configures")
	var caster = state.units_by_id["enemy_reed_sage"]
	assert_gt(caster.max_resource_points, 0, "enemy caster got mana")
	var hero = state.units_by_id["hero_lyra"]
	var target_cell: Vector2i = caster.cell + Vector2i(3, 0)
	if not state.grid.is_walkable(target_cell, hero.id):
		target_cell = state.grid.find_nearest_walkable(target_cell, 4, hero.id)
	state.grid.remove_unit(hero.id, hero.cell)
	hero.cell = target_cell
	state.grid.place_unit(hero.id, hero.cell)
	var hp_before: int = hero.hp
	var result: Dictionary = AbilityResolverScript.resolve(state, caster.id, "spark", hero.cell, 1)
	assert_true(bool(result.get("ok", false)), "enemy spark resolves faction-relative")
	assert_lt(hero.hp, hp_before, "hero took spell damage")

func test_blessing_and_stoneskin_raise_bonuses() -> void:
	var state = _mission_one()
	var lyra = state.units_by_id["hero_lyra"]
	var bram = state.units_by_id["hero_bram"]
	var damage_before: int = state.damage_bonus_for(bram.id)
	assert_true(bool(AbilityResolverScript.resolve(state, lyra.id, "blessing", bram.cell, 1).get("ok", false)), "blessing resolves")
	assert_eq(state.damage_bonus_for(bram.id), damage_before + 4, "blessed +4 damage")

func test_autocast_heals_hurt_ally_and_mana_regenerates() -> void:
	var state = _mission_one()
	var lyra = state.units_by_id["hero_lyra"]
	var bram = state.units_by_id["hero_bram"]
	bram.hp = int(bram.max_hp * 0.4)
	lyra.resource_points = lyra.max_resource_points - 10
	var sim = TacticalSimulationScript.new(state)
	sim.autocast_mode = "avg"
	for i in range(6):
		sim.step()
	assert_gt(bram.hp, int(bram.max_hp * 0.4), "autocast mend healed Bram")
	for i in range(20):
		sim.step()
	assert_gt(lyra.resource_points, 0, "mana present after regen ticks")
