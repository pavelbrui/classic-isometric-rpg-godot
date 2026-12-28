extends GutTest

const PackageAScript = preload("res://simulation/package_a.gd")
const TownSystemScript = preload("res://simulation/town_system.gd")
const EnemyAIScript = preload("res://simulation/enemy_ai.gd")
const MissionLoaderScript = preload("res://content/mission_loader.gd")
const MissionStateScript = preload("res://content/mission_state.gd")

func _mission_one() -> Variant:
	var loader = MissionLoaderScript.new()
	var loaded: Dictionary = loader.load_fixture("res://content/fixtures/mission_01.json")
	assert_true(bool(loaded.get("ok", false)), "fixture loads")
	var state = MissionStateScript.new()
	assert_eq(state.configure(loaded.get("data", {})), [], "mission configures")
	return state

func test_crit_formulas() -> void:
	assert_almost_eq(PackageAScript.hero_crit_chance(10), 0.14, 0.001, "hero crit base+reaction")
	assert_almost_eq(PackageAScript.hero_crit_chance(10, 1.0, 0.0, true), 0.20, 0.001, "dagger +6%")
	assert_eq(PackageAScript.hero_crit_chance(99, 10.0, 90.0, true), 0.5, "hero crit capped")
	assert_almost_eq(PackageAScript.enemy_crit_chance(1), 0.05, 0.001)
	assert_almost_eq(PackageAScript.enemy_crit_chance(5, true), 0.10, 0.001, "enemy crit capped")
	assert_eq(PackageAScript.crit_damage(20, true), 34, "crit x1.7")
	assert_eq(PackageAScript.crit_damage(20, false), 20)

func test_crit_applies_both_ways_in_combat() -> void:
	var state = _mission_one()
	var hero = state.units_by_id["hero_bram"]
	var enemy = null
	for unit in state.all_units_sorted():
		if unit.kind == "enemy":
			enemy = unit
			break
	assert_not_null(enemy)
	enemy.hp = enemy.max_hp
	var ai = EnemyAIScript.new()
	ai.crit_roll_override = 0.0
	var event: Dictionary = ai.attack_unit(hero, enemy, state, 0)
	assert_true(bool(event.get("critical", false)), "forced roll crits")
	assert_gt(int(event.damage), hero.damage, "crit damage exceeds base (range+absorption, package D)")
	hero.cooldowns_by_ability.clear()
	ai.crit_roll_override = 0.5
	var plain: Dictionary = ai.attack_unit(hero, enemy, state, 0)
	assert_false(bool(plain.get("critical", true)), "high roll does not crit")

func test_training_cost_cap_and_persistence() -> void:
	assert_eq(PackageAScript.training_cost(10, 0), 90, "base price")
	assert_gt(PackageAScript.training_cost(14, 0), PackageAScript.training_cost(10, 0), "grows with value")
	assert_gt(PackageAScript.training_cost(10, 3), PackageAScript.training_cost(10, 0), "grows with trained count")
	assert_eq(PackageAScript.training_cap(1, 1), 18, "cap level1 chapter1")
	assert_eq(PackageAScript.training_cap(30, 21), 45, "cap ceiling")
	var state = _mission_one()
	state.campaign.gold = 100000
	var hero = state.units_by_id["hero_lyra"]
	var before := int(hero.mind)
	var result: Dictionary = TownSystemScript.train_attribute(state, "hero_lyra", "mind", 1)
	assert_true(bool(result.ok), "training succeeds")
	assert_eq(int(hero.mind), before + 1)
	# Progression reapplies on a fresh mission configure.
	var state2 = _mission_one()
	state2.campaign = state.campaign
	state2._apply_hero_progression()
	assert_eq(int(state2.units_by_id["hero_lyra"].mind), before + 1, "gain survives missions")

func test_potions_elixir_and_scroll() -> void:
	var state = _mission_one()
	var hero = state.units_by_id["hero_lyra"]
	hero.hp = 10
	state.inventory.add_item("hero_lyra", "item_potion_regen", "test_regen", 1)
	var used: Dictionary = state.use_consumable("hero_lyra", "test_regen")
	assert_true(bool(used.ok), "regen potion used")
	assert_eq(int(used.healed), 60, "instant part")
	assert_true(hero.has_status("regen"), "timed part separate")
	state.inventory.add_item("hero_lyra", "item_potion_fighter", "test_fighter", 1)
	assert_true(bool(state.use_consumable("hero_lyra", "test_fighter").ok))
	assert_true(hero.has_status("fighter") and hero.has_status("regen"), "effects do not overwrite each other")
	var mind_before := int(hero.mind)
	state.inventory.add_item("hero_lyra", "item_elixir_mind", "test_elixir", 1)
	var elixir: Dictionary = state.use_consumable("hero_lyra", "test_elixir")
	assert_true(bool(elixir.ok))
	assert_eq(int(hero.mind), mind_before + 1, "elixir +1 permanent")
	# Scroll: needs target, invalid target keeps it, valid cast spends it.
	state.inventory.add_item("hero_lyra", "item_scroll_fireball", "test_scroll", 1)
	var needs: Dictionary = state.use_consumable("hero_lyra", "test_scroll")
	assert_eq(str(needs.reason), "scroll_needs_target")
	var enemy = null
	for unit in state.all_units_sorted():
		if unit.kind == "enemy":
			enemy = unit
			break
	hero.cell = enemy.cell + Vector2i(2, 0)
	var bad: Dictionary = state.use_scroll_at("hero_lyra", "test_scroll", Vector2i(0, 0), 0)
	assert_false(bool(bad.ok), "out of range scroll rejected")
	assert_eq(state.inventory.snapshot("hero_lyra").items.filter(func(i): return str(i.id) == "test_scroll").size(), 1, "scroll kept")
	var hp_before := int(enemy.hp)
	var cast: Dictionary = state.use_scroll_at("hero_lyra", "test_scroll", enemy.cell, 0)
	assert_true(bool(cast.ok), "scroll casts without knowledge/mana")
	assert_lt(int(enemy.hp), hp_before, "scroll damage landed")
	assert_true(cast.has("preview"), "AoE preview returned")
	assert_eq(state.inventory.snapshot("hero_lyra").items.filter(func(i): return str(i.id) == "test_scroll").size(), 0, "scroll spent")

func test_contract_counts_only_after_acceptance() -> void:
	var state = _mission_one()
	state.campaign.bestiary_kills["wolf"] = 4
	var accepted: Dictionary = TownSystemScript.accept_contract(state.campaign, "contract_wolves")
	assert_true(bool(accepted.ok))
	assert_eq(PackageAScript.contract_progress(state.campaign.contracts["contract_wolves"], state.campaign.bestiary_kills), 0, "earlier kills do not count")
	state.campaign.bestiary_kills["wolf"] = 8
	assert_eq(PackageAScript.contract_progress(state.campaign.contracts["contract_wolves"], state.campaign.bestiary_kills), 4)
	assert_eq(TownSystemScript.contract_state(state.campaign, "contract_wolves"), "active")
	state.campaign.bestiary_kills["wolf"] = 9
	assert_eq(TownSystemScript.contract_state(state.campaign, "contract_wolves"), "ready")
	var gold_before := int(state.campaign.gold)
	var claimed: Dictionary = TownSystemScript.claim_contract(state.campaign, "contract_wolves")
	assert_true(bool(claimed.ok))
	assert_eq(int(state.campaign.gold), gold_before + 120, "contract gold paid once")
	assert_false(bool(TownSystemScript.claim_contract(state.campaign, "contract_wolves").ok), "no double claim")
