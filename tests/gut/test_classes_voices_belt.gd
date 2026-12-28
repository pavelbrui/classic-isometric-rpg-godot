extends GutTest

## Chunk 1 (web PR #26 parity): hero classes/techniques/mana
## rules, potion belt logic, per-hero voice picking.

const HeroClassesScript = preload("res://simulation/hero_classes.gd")
const PotionBeltScript = preload("res://simulation/potion_belt.gd")
const VoicePickScript = preload("res://presentation/voice_pick.gd")
const AutocastScript = preload("res://simulation/autocast.gd")
const AbilityResolverScript = preload("res://simulation/ability_resolver.gd")
const MissionLoaderScript = preload("res://content/mission_loader.gd")
const MissionStateScript = preload("res://content/mission_state.gd")
const SettingsServiceScript = preload("res://persistence/settings_service.gd")
const TownSystemScript = preload("res://simulation/town_system.gd")

func _mission(path: String) -> Variant:
	var loaded: Dictionary = MissionLoaderScript.load_fixture(path)
	assert_true(bool(loaded.get("ok", false)), "fixture loads: " + path)
	var state = MissionStateScript.new()
	assert_eq(state.configure(loaded.data), [], "mission configures: " + path)
	return state

func test_hero_roles_genders_and_casters() -> void:
	assert_eq(HeroClassesScript.role_for("hero_lyra"), "mage")
	assert_eq(HeroClassesScript.role_for("hero_bram"), "warrior")
	assert_eq(HeroClassesScript.role_for("hero_nyx"), "mage")
	assert_eq(HeroClassesScript.role_for("hero_sella"), "ranger")
	assert_eq(HeroClassesScript.role_for("hero_mira"), "cleric")
	assert_eq(HeroClassesScript.gender_for("hero_bram"), "male")
	for hero_id in ["hero_lyra", "hero_nyx", "hero_sella", "hero_mira"]:
		assert_eq(HeroClassesScript.gender_for(hero_id), "female", hero_id + " female")
	assert_true(HeroClassesScript.is_caster("hero_lyra"))
	assert_true(HeroClassesScript.is_caster("hero_nyx"))
	assert_true(HeroClassesScript.is_caster("hero_mira"), "cleric casts")
	assert_false(HeroClassesScript.is_caster("hero_bram"))
	assert_false(HeroClassesScript.is_caster("hero_sella"))
	assert_true(HeroClassesScript.is_caster("merc_mage"))
	assert_true(HeroClassesScript.is_caster("merc_cleric"))
	assert_false(HeroClassesScript.is_caster("merc_knight"))
	assert_eq(HeroClassesScript.techniques_for("hero_bram"), ["power_strike"] as Array[String])
	assert_eq(HeroClassesScript.techniques_for("hero_sella"), ["volley", "fire_arrow"] as Array[String])

func test_fixture_sanitize_strips_magic_and_mana() -> void:
	var state = _mission("res://content/fixtures/mission_11.json")
	var bram = state.units_by_id["hero_bram"]
	assert_false(bram.ability_ids.has("spark"), "Bram loses spark")
	assert_true(bram.ability_ids.has("power_strike"), "Bram gains power strike")
	assert_eq(bram.max_resource_points, 0, "Bram has no mana pool")
	assert_eq(bram.resource_points, 0)
	var sella = state.units_by_id["hero_sella"]
	assert_false(sella.ability_ids.has("frost_shard"), "Sella loses frost shard")
	assert_false(sella.ability_ids.has("chain_spark"), "Sella loses chain spark")
	assert_true(sella.ability_ids.has("volley"))
	assert_true(sella.ability_ids.has("fire_arrow"))
	assert_eq(sella.max_resource_points, 0)
	var lyra = state.units_by_id["hero_lyra"]
	assert_true(lyra.ability_ids.has("spark"), "Lyra keeps magic")
	assert_gt(lyra.max_resource_points, 0, "Lyra keeps mana")
	assert_false(lyra.ability_ids.has("power_strike"), "no foreign techniques")
	var mira = state.units_by_id["hero_mira"]
	assert_true(mira.ability_ids.has("mend"), "Mira keeps cleric magic")
	assert_gt(mira.max_resource_points, 0)

func test_techniques_cost_zero_martial_and_role_gated() -> void:
	var state = _mission("res://content/fixtures/mission_11.json")
	for technique_id in ["power_strike", "volley", "fire_arrow"]:
		var ability = state.abilities_by_id[technique_id]
		assert_eq(int(ability.resource_cost), 0, technique_id + " free")
		assert_eq(str(ability.school), "martial", technique_id + " martial")
		assert_gt(int(ability.cooldown_ticks), 0, technique_id + " cooldown only")
		assert_false(HeroClassesScript.is_magic_ability(technique_id, ability))
	var bram = state.units_by_id["hero_bram"]
	var lyra = state.units_by_id["hero_lyra"]
	assert_true(HeroClassesScript.can_use_ability(bram, "power_strike"))
	assert_false(HeroClassesScript.can_use_ability(lyra, "power_strike"), "mage cannot power strike")
	assert_false(HeroClassesScript.can_use_ability(bram, "spark"), "warrior cannot spark")
	assert_true(HeroClassesScript.can_use_ability(bram, "spark", null, true), "scrolls work for all")
	# Resolver refuses class violations even if ids are forced in.
	bram.ability_ids.append("spark")
	var enemy = null
	for unit in state.all_units_sorted():
		if unit.kind == "enemy" and unit.is_standing():
			enemy = unit
			break
	bram.cell = enemy.cell + Vector2i(1, 0)
	var refused: Dictionary = AbilityResolverScript.preview(state, "hero_bram", "spark", enemy.cell)
	assert_false(bool(refused.get("ok", true)), "resolver blocks Bram spark")
	assert_eq(str(refused.get("reason_key", "")), "ability.error.class_restricted")

func test_power_strike_and_fire_arrow_resolve() -> void:
	var state = _mission("res://content/fixtures/mission_11.json")
	var bram = state.units_by_id["hero_bram"]
	var enemy = null
	for unit in state.all_units_sorted():
		if unit.kind == "enemy" and unit.is_standing():
			enemy = unit
			break
	# Park Bram next to the enemy on a free cell.
	var placed := false
	for offset in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var cell: Vector2i = enemy.cell + offset
		if state.grid.is_walkable(cell, bram.id):
			state.grid.remove_unit(bram.id, bram.cell)
			bram.cell = cell
			state.grid.place_unit(bram.id, cell)
			placed = true
			break
	assert_true(placed, "Bram placed beside enemy")
	var hp_before: int = enemy.hp
	var result: Dictionary = AbilityResolverScript.resolve(state, "hero_bram", "power_strike", enemy.cell, 1)
	assert_true(bool(result.get("ok", false)), "power strike resolves: " + str(result))
	assert_lt(enemy.hp, hp_before, "power strike damages")
	assert_eq(bram.resource_points, 0, "no mana spent")
	assert_gt(int(bram.cooldowns_by_ability.get("power_strike", 0)), 0, "cooldown set")
	var sella = state.units_by_id["hero_sella"]
	var buff: Dictionary = AbilityResolverScript.resolve(state, "hero_sella", "fire_arrow", sella.cell, 2)
	assert_true(bool(buff.get("ok", false)), "fire arrows resolve")
	assert_true(sella.has_status("fire_arrows"), "burning-arrows status applied")

func test_old_save_sanitize_and_restore() -> void:
	var state = _mission("res://content/fixtures/mission_01.json")
	var payload: Dictionary = state.to_save_dictionary()
	# Simulate a pre-class save: Bram with mana, spark known + on cooldown.
	for unit_value in payload.units:
		if str(unit_value.get("id", "")) == "hero_bram":
			unit_value["resource_points"] = 45
			unit_value["ability_ids"] = ["spark"]
			unit_value["cooldowns_by_ability"] = {"spark": 30}
	payload["hero_progression"] = {"hero_bram": {"attr_gain": {}, "trained": {},
		"learned_spells": ["fireball"], "mastery": {}, "level": 1}}
	var restored = _mission("res://content/fixtures/mission_01.json")
	assert_eq(restored.restore_save_dictionary(payload), [], "old save restores")
	var bram = restored.units_by_id["hero_bram"]
	assert_false(bram.ability_ids.has("spark"), "spark stripped on load")
	assert_false(bram.ability_ids.has("fireball"), "learned magic stripped")
	assert_true(bram.ability_ids.has("power_strike"), "technique kept after restore")
	assert_eq(bram.max_resource_points, 0)
	assert_eq(bram.resource_points, 0)
	assert_false(bram.cooldowns_by_ability.has("spark"), "spark cooldown dropped")
	var learned: Array = restored.campaign.hero_progression.get("hero_bram", {}).get("learned_spells", [])
	assert_false(learned.has("fireball"), "progression record cleaned")

func test_mana_potion_refused_for_non_caster() -> void:
	var state = _mission("res://content/fixtures/mission_01.json")
	state.inventory.add_item("hero_bram", "item_potion_mp", "bram_mana_potion")
	var refused: Dictionary = state.use_consumable("hero_bram", "bram_mana_potion")
	assert_false(bool(refused.get("ok", true)), "Bram cannot drink mana")
	assert_eq(str(refused.get("reason", "")), "mana_potion_non_caster")
	assert_eq(str(refused.get("reason_key", "")), "ui.belt.mana_non_caster")
	var still_there := false
	for item in state.inventory.snapshot("hero_bram").items:
		if str(item.get("id", "")) == "bram_mana_potion":
			still_there = true
	assert_true(still_there, "potion not wasted")
	state.inventory.add_item("hero_bram", "item_potion_mage", "bram_mage_potion")
	assert_false(bool(state.use_consumable("hero_bram", "bram_mage_potion").get("ok", true)),
		"mage draught also refused")
	# Fighter draught is fine for Bram; mana potion fine for Lyra.
	state.inventory.add_item("hero_bram", "item_potion_fighter", "bram_fighter")
	assert_true(bool(state.use_consumable("hero_bram", "bram_fighter").get("ok", false)))
	var lyra = state.units_by_id["hero_lyra"]
	lyra.resource_points = 10
	state.inventory.add_item("hero_lyra", "item_potion_mp", "lyra_mana")
	var drunk: Dictionary = state.use_consumable("hero_lyra", "lyra_mana")
	assert_true(bool(drunk.get("ok", false)), "Lyra drinks mana")
	assert_gt(int(drunk.get("mana_restored", 0)), 0)

func test_autocast_casters_only_and_enemy_caster_inference() -> void:
	var state = _mission("res://content/fixtures/mission_01.json")
	var bram = state.units_by_id["hero_bram"]
	var lyra = state.units_by_id["hero_lyra"]
	bram.hp = bram.max_hp / 4
	assert_eq(AutocastScript.decide(bram, [bram], "max", 0), {}, "non-caster never autocasts")
	lyra.resource_points = lyra.max_resource_points
	var decision: Dictionary = AutocastScript.decide(lyra, [lyra, bram], "max", 12)
	assert_eq(str(decision.get("target_id", "")), "hero_bram", "caster autocast still works")
	var ability = state.abilities_by_id["power_strike"]
	var effect = state.effects_by_id[ability.effect_id]
	assert_eq(AutocastScript.decide_offensive(bram, [], ability, effect, 1), {},
		"techniques are not autocast")
	# Enemy casters are inferred from known spells and keep casting.
	var enemy_caster = null
	for unit in state.all_units_sorted():
		if unit.kind == "enemy" and not unit.ability_ids.is_empty():
			enemy_caster = unit
			break
	if enemy_caster != null:
		assert_true(HeroClassesScript.is_caster(enemy_caster), "enemy caster inferred")
		assert_gt(enemy_caster.max_resource_points, 0, "enemy caster keeps mana")

func test_learn_spell_gated_by_class() -> void:
	var state = _mission("res://content/fixtures/mission_01.json")
	state.campaign.gold = 500
	var refused: Dictionary = TownSystemScript.learn_spell(state, "hero_bram", "ember_dart")
	assert_false(bool(refused.get("ok", true)), "Bram cannot learn spells")
	assert_eq(str(refused.get("reason", "")), "not_a_caster")
	assert_eq(int(state.campaign.gold), 500, "no gold taken")

func test_belt_slot_visibility() -> void:
	var counts := {"health": 0, "regen": 2, "antidote": 0, "fighter": 1,
		"mana": 3, "mage": 0, "mana_flow": 1}
	var with_caster := PotionBeltScript.visible_slots(counts, true)
	var ids: Array[String] = []
	for slot in with_caster:
		ids.append(str(slot.slot_id))
	assert_eq(ids, ["health", "regen", "fighter", "mana", "mana_flow"] as Array[String],
		"health always, empty hidden, mana with caster")
	var without := PotionBeltScript.visible_slots(counts, false)
	var ids2: Array[String] = []
	for slot in without:
		ids2.append(str(slot.slot_id))
	assert_eq(ids2, ["health", "regen", "fighter"] as Array[String],
		"mana slots hidden without caster")
	var snapshots := [
		{"items": [{"item_def_id": "item_potion_hp", "quantity": 2},
			{"item_def_id": "item_potion_hp_big", "quantity": 1},
			{"item_def_id": "item_potion_mp", "quantity": 3}]},
		{"items": [{"item_def_id": "item_potion_hp", "quantity": 1}]},
	]
	var pooled := PotionBeltScript.counts_from_snapshots(snapshots)
	assert_eq(int(pooled.health), 4, "health pools small+big across party")
	assert_eq(int(pooled.mana), 3)

func test_belt_target_choice_and_drinking() -> void:
	var state = _mission("res://content/fixtures/mission_01.json")
	var lyra = state.units_by_id["hero_lyra"]
	var bram = state.units_by_id["hero_bram"]
	var nyx = state.units_by_id["hero_nyx"]
	# Most wounded selected first.
	lyra.hp = lyra.max_hp - 10
	bram.hp = bram.max_hp / 2
	var target = PotionBeltScript.choose_target("health", state.party_units(), ["hero_lyra"])
	assert_eq(str(target.id), "hero_lyra", "selected wounded before party wounded")
	target = PotionBeltScript.choose_target("health", state.party_units(), [])
	assert_eq(str(target.id), "hero_bram", "most wounded party member")
	# Downed ally beats everyone.
	nyx.hp = 0
	nyx.downed = true
	nyx.downed_ticks_left = 100
	target = PotionBeltScript.choose_target("health", state.party_units(), ["hero_lyra"])
	assert_eq(str(target.id), "hero_nyx", "downed first")
	# Belt drinking pools stock: potion sits with Lyra, Nyx drinks.
	state.inventory.add_item("hero_lyra", "item_potion_hp", "belt_heal")
	var result: Dictionary = state.use_belt_potion("health", ["hero_lyra"])
	assert_true(bool(result.get("ok", false)), "belt heal works: " + str(result))
	assert_eq(str(result.get("target_id", "")), "hero_nyx")
	assert_false(nyx.downed, "downed revived by belt potion")
	assert_gt(nyx.hp, 0)
	# Mana slot picks a caster even when Bram is selected.
	lyra.resource_points = 5
	state.inventory.add_item("hero_bram", "item_potion_mp", "belt_mana")
	var mana_result: Dictionary = state.use_belt_potion("mana", ["hero_bram"])
	assert_true(bool(mana_result.get("ok", false)), "belt mana works")
	assert_true(HeroClassesScript.is_caster(state.units_by_id[str(mana_result.target_id)]),
		"mana goes to a caster")
	# Other slots: first selected living.
	var fighter_target = PotionBeltScript.choose_target("fighter", state.party_units(), ["hero_bram", "hero_lyra"])
	assert_eq(str(fighter_target.id), "hero_bram")

func test_voice_gender_markers() -> void:
	assert_eq(VoicePickScript.gender_of_name("Milena"), "female")
	assert_eq(VoicePickScript.gender_of_name("Yuri Enhanced"), "male")
	assert_eq(VoicePickScript.gender_of_name("Samantha"), "female", "not a whole-word Sam")
	assert_eq(VoicePickScript.gender_of_name("Sam"), "male")
	assert_eq(VoicePickScript.gender_of_name("Alexander"), "male")
	assert_eq(VoicePickScript.gender_of_name("Anna (Female)"), "female")
	assert_eq(VoicePickScript.gender_of_name("Microsoft Pavel"), "male")
	assert_eq(VoicePickScript.gender_of_name("Google русский"), "", "unknown stays unknown")
	assert_eq(VoicePickScript.gender_of_name("Katya"), "female")

func test_voice_pick_gender_dominates_quality() -> void:
	var voices := [
		{"id": "f1", "name": "Milena Premium", "language": "ru-RU"},
		{"id": "m1", "name": "Yuri Compact", "language": "ru-RU"},
		{"id": "e1", "name": "Samantha Premium", "language": "en-US"},
	]
	var male := VoicePickScript.pick(voices, "ru", "male")
	assert_eq(str(male.id), "m1", "male match beats premium female")
	assert_true(bool(male.gender_matched))
	var female := VoicePickScript.pick(voices, "ru-RU", "female")
	assert_eq(str(female.id), "f1")
	assert_true(bool(female.gender_matched))
	assert_eq(VoicePickScript.pick(voices, "de", "male"), {}, "no voice for language")
	# Unknown gender beats a known mismatch.
	var unknown := [
		{"id": "f1", "name": "Milena", "language": "ru-RU"},
		{"id": "u1", "name": "Google русский", "language": "ru-RU"},
	]
	var picked := VoicePickScript.pick(unknown, "ru", "male")
	assert_eq(str(picked.id), "u1", "unknown preferred over mismatch")
	assert_false(bool(picked.gender_matched))
	# Quality breaks ties within the same gender.
	var quality := [
		{"id": "c1", "name": "Yuri Compact", "language": "ru-RU"},
		{"id": "p1", "name": "Pavel Enhanced", "language": "ru-RU"},
	]
	assert_eq(str(VoicePickScript.pick(quality, "ru", "male").id), "p1")
	assert_gt(VoicePickScript.quality_score("Siri Neural"), VoicePickScript.quality_score("eSpeak Compact"))

func test_voice_compensation_and_profiles() -> void:
	var male_on_female := VoicePickScript.compensation("male", "female")
	assert_almost_eq(float(male_on_female.pitch_factor), 0.62, 0.001)
	assert_almost_eq(float(male_on_female.rate_factor), 0.94, 0.001)
	var female_on_male := VoicePickScript.compensation("female", "male")
	assert_almost_eq(float(female_on_male.pitch_factor), 1.38, 0.001)
	assert_almost_eq(float(female_on_male.rate_factor), 1.02, 0.001)
	assert_almost_eq(float(VoicePickScript.compensation("male", "male").pitch_factor), 1.0, 0.001)
	var bram := VoicePickScript.profile_for_hero("hero_bram")
	assert_eq(str(bram.gender), "male")
	assert_lt(float(bram.pitch), 0.85, "Bram low")
	var lyra := VoicePickScript.profile_for_hero("hero_lyra")
	assert_eq(str(lyra.gender), "female")
	assert_ne(float(lyra.pitch), float(VoicePickScript.profile_for_hero("hero_nyx").pitch),
		"women varied")
	assert_eq(str(VoicePickScript.profile_for_hero("hero_bram", "female").gender), "female",
		"setting forces gender")
	assert_eq(str(SettingsServiceScript.sanitize({"voice_gender": "male"}).voice_gender), "male")
	assert_eq(str(SettingsServiceScript.sanitize({"voice_gender": "robot"}).voice_gender), "auto")
	assert_eq(str(SettingsServiceScript.sanitize({}).voice_gender), "auto")
