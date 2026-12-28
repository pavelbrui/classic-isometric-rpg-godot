extends GutTest

const EnchantScript = preload("res://simulation/enchant.gd")
const ItemGeneratorScript = preload("res://simulation/item_generator.gd")
const ForgeSystemScript = preload("res://simulation/forge_system.gd")
const EnemyAIScript = preload("res://simulation/enemy_ai.gd")
const MissionLoaderScript = preload("res://content/mission_loader.gd")
const MissionStateScript = preload("res://content/mission_state.gd")

func _mission_one() -> Variant:
	var loaded: Dictionary = MissionLoaderScript.load_fixture("res://content/fixtures/mission_01.json")
	var state = MissionStateScript.new()
	assert_eq(state.configure(loaded.get("data", {})), [], "mission configures")
	return state

func test_magcap_budget_and_generation_invariants() -> void:
	assert_eq(EnchantScript.budget("crystal", "elven"), 360, "crystal elven budget")
	assert_eq(EnchantScript.budget("iron", "common"), 9, "iron common budget")
	assert_gt(EnchantScript.budget("silver", "common"), EnchantScript.budget("steel", "common"), "silver holds more magic")
	for seed_value in range(1, 80):
		for material in ["iron", "steel", "silver", "mithril", "crystal"]:
			for quality in ["common", "fine", "legendary"]:
				var effects: Array = EnchantScript.generate(seed_value * 17, material, quality, "weapon")
				assert_lte(effects.size(), 3, "at most 3 effects")
				assert_lte(EnchantScript.spent(effects), EnchantScript.budget(material, quality), "never above budget")
				var keys := {}
				for effect in effects:
					var key := str(effect.kind) + ":" + str(effect.get("element", ""))
					assert_false(keys.has(key), "no duplicate kind:element")
					keys[key] = true

func test_resonance_and_totals() -> void:
	var effects := [
		{"kind": "resist", "element": "fire", "power": 20.0, "cost": 30},
		{"kind": "elem_damage", "element": "fire", "power": 8.0, "cost": 27},
		{"kind": "teach_spell", "element": "fire", "power": 1.0, "cost": 90, "spell": "blessing"},
	]
	assert_eq(EnchantScript.resonance_elements(effects), ["fire"], "two fire effects resonate")
	assert_almost_eq(EnchantScript.effective_power(effects[0], effects), 25.0, 0.01, "+25% power")
	assert_almost_eq(EnchantScript.effective_power(effects[2], effects), 1.0, 0.01, "teach excluded")
	var totals: Dictionary = EnchantScript.totals([effects])
	assert_almost_eq(float(totals.resist.fire), 25.0, 0.01)
	assert_almost_eq(float(totals.elem_damage.fire), 10.0, 0.01)
	assert_eq(totals.teach_spells, ["blessing"])
	assert_almost_eq(EnchantScript.cast_on_hit_chance(1.0), 0.22, 0.001)
	assert_eq(EnchantScript.cast_on_hit_chance(9.0), 0.4, "proc chance capped")

func test_generator_keeps_identity_and_enchants() -> void:
	var enchanted := 0
	for seed_value in range(1, 60):
		var item: Dictionary = ItemGeneratorScript.generate(seed_value * 101, 3)
		assert_true(item.has("material") and item.has("quality") and item.has("form"), "identity kept")
		if not item.enchantments.is_empty():
			enchanted += 1
			assert_lte(EnchantScript.spent(item.enchantments), EnchantScript.budget(str(item.material), str(item.quality)))
	assert_gt(enchanted, 0, "some generated loot is enchanted")

func test_forge_enchant_and_cast_on_hit() -> void:
	var state = _mission_one()
	state.campaign.gold = 100000
	var hero = state.units_by_id["hero_bram"]
	# Give Bram a silver weapon definition + instance, equip it.
	state.item_defs_by_id["test_silver_blade"] = state.item_defs_by_id.values()[0].from_dictionary({
		"id": "test_silver_blade", "name_key": "item.gen.blade.name", "equip_slot": "weapon",
		"damage_bonus": 5, "material": "silver", "quality": "fine", "form": "blade", "durability_max": 80})
	state.inventory.item_defs["test_silver_blade"] = state.item_defs_by_id["test_silver_blade"]
	state.inventory.add_item("hero_bram", "test_silver_blade", "test_blade_1", 1)
	assert_true(state.inventory.equip("hero_bram", "test_blade_1"))
	var forge = ForgeSystemScript.new()
	forge.configure(state.inventory, state.campaign)
	var result: Dictionary = forge.enchant_item("hero_bram", "test_blade_1", 4242)
	assert_true(bool(result.ok), "forge enchants within budget: " + str(result))
	assert_lte(int(result.spent), int(result.budget), "spent within MagCap")
	# Cast-on-hit: force proc via definition effect + roll override.
	state.item_defs_by_id["test_silver_blade"].enchantments = [
		{"kind": "cast_on_hit", "element": "storm", "power": 2.0, "cost": 110, "spell": "lightning"},
		{"kind": "lifesteal", "power": 50.0, "cost": 108},
	]
	var enemy = null
	for unit in state.all_units_sorted():
		if unit.kind == "enemy":
			enemy = unit
			break
	enemy.max_hp = 500
	enemy.hp = 500
	hero.cell = enemy.cell + Vector2i(1, 0)
	hero.hp = hero.max_hp - 30
	var ai = EnemyAIScript.new()
	ai.crit_roll_override = 0.0
	var event: Dictionary = ai.attack_unit(hero, enemy, state, 0)
	assert_eq(str(event.get("cast_on_hit_spell", "")), "lightning", "cast-on-hit procs")
	assert_gt(int(event.get("lifesteal", 0)), 0, "lifesteal heals")
	assert_gt(int(hero.cooldowns_by_ability.get("cast_on_hit", 0)), 0, "internal cooldown set")
