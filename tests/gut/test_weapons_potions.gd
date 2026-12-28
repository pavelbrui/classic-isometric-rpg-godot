extends GutTest

const MissionLoaderScript = preload("res://content/mission_loader.gd")
const MissionStateScript = preload("res://content/mission_state.gd")
const EnemyAIScript = preload("res://simulation/enemy_ai.gd")

func _mission_one() -> Variant:
	var loaded: Dictionary = MissionLoaderScript.load_fixture("res://content/fixtures/mission_01.json")
	var state = MissionStateScript.new()
	assert_eq(state.configure(loaded.data), [], "mission 1 configures")
	return state

func test_equipped_weapon_adds_damage_and_wears() -> void:
	var state = _mission_one()
	var hero = state.units_by_id[state.party_ids[0]]
	assert_eq(state.damage_bonus_for(hero.id), 0, "no weapon, no bonus")
	state.inventory.add_item(hero.id, "item_copper_blade", "blade_1")
	state.inventory.equip(hero.id, "blade_1")
	assert_eq(state.damage_bonus_for(hero.id), 4, "copper blade adds +4")
	var enemy = null
	for unit in state.all_units_sorted():
		if unit.kind == "enemy":
			enemy = unit
			break
	var hp_before: int = enemy.hp
	var ai = EnemyAIScript.new()
	var event: Dictionary = ai.attack_unit(hero, enemy, state, 1)
	assert_eq(int(event.get("weapon_bonus", -1)), 4, "attack event carries weapon bonus")
	assert_eq(hp_before - enemy.hp, int(event.get("damage", 0)), "damage applied")
	assert_gt(int(event.get("damage", 0)), hero.damage - 1, "weapon damage included")
	var record: Dictionary = state.inventory.snapshot(hero.id).items.filter(
		func(item: Dictionary) -> bool: return str(item.get("id", "")) == "blade_1")[0]
	assert_eq(int(record.get("durability", -1)), 59, "weapon wore by 1")

func test_broken_gear_gives_no_bonus_until_repaired() -> void:
	var state = _mission_one()
	var hero_id: String = state.party_ids[0]
	state.inventory.add_item(hero_id, "item_copper_blade", "blade_2")
	state.inventory.equip(hero_id, "blade_2")
	for i in range(60):
		state.inventory.wear_equipped(hero_id, "weapon")
	assert_eq(state.damage_bonus_for(hero_id), 0, "broken blade gives nothing")
	assert_true(state.inventory.repair(hero_id, "blade_2"), "repair works")
	assert_eq(state.damage_bonus_for(hero_id), 4, "repaired blade works again")

func test_potion_heals_and_is_not_wasted_at_full_hp() -> void:
	var state = _mission_one()
	var hero = state.units_by_id["hero_nyx"]
	var full: Dictionary = state.use_consumable(hero.id, "item_start_potions")
	assert_false(bool(full.get("ok", true)), "full HP: potion not wasted")
	hero.hp = hero.max_hp - 20
	var used: Dictionary = state.use_consumable(hero.id, "item_start_potions")
	assert_true(bool(used.get("ok", false)), "potion used")
	assert_eq(int(used.get("healed", 0)), 20, "heals only the missing HP")
	assert_eq(hero.hp, hero.max_hp, "back to full")
	var record: Dictionary = state.inventory.snapshot(hero.id).items.filter(
		func(item: Dictionary) -> bool: return str(item.get("id", "")) == "item_start_potions")[0]
	assert_eq(int(record.get("quantity", 0)), 1, "one potion consumed")

func test_carried_weight_counts_stack() -> void:
	var state = _mission_one()
	var hero_id := "hero_nyx"
	assert_almost_eq(state.carried_weight(hero_id), 0.8, 0.01, "two potions weigh 0.8")
	state.inventory.add_item(hero_id, "item_iron_armor", "armor_w")
	assert_almost_eq(state.carried_weight(hero_id), 9.8, 0.01, "armor adds 9")
