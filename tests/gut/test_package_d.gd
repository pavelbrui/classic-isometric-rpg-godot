extends GutTest

const CombatModelScript = preload("res://simulation/combat_model.gd")
const PackageAScript = preload("res://simulation/package_a.gd")
const UnitStateScript = preload("res://simulation/unit_state.gd")
const EnemyAIScript = preload("res://simulation/enemy_ai.gd")
const MissionLoaderScript = preload("res://content/mission_loader.gd")
const MissionStateScript = preload("res://content/mission_state.gd")

func _unit(id: String, kind: String, form: String, reaction: int, grade: int = 1) -> Variant:
	return UnitStateScript.from_dictionary({"id": id, "kind": kind, "form": form,
		"cell": [0, 0], "max_hp": 100, "damage": 18, "reaction": reaction, "grade": grade})

func test_hit_chance_calibration() -> void:
	var hero = _unit("hero_bram", "hero", "", 10)
	var goblin = _unit("enemy_goblin", "enemy", "goblin", 9)
	var hero_attack := CombatModelScript.attack_rating(hero, "blade")
	var goblin_defence := CombatModelScript.defence_rating(goblin, 2.0)
	var hero_hit := CombatModelScript.hit_chance(hero_attack, goblin_defence)
	assert_between(hero_hit, 0.65, 0.90, "starting hero hits goblin ~78%")
	var goblin_attack := CombatModelScript.attack_rating(goblin, "natural")
	var hero_defence := CombatModelScript.defence_rating(hero, 4.0, true, "blade")
	var goblin_hit := CombatModelScript.hit_chance(goblin_attack, hero_defence)
	assert_between(goblin_hit, 0.45, 0.80, "goblin hits hero less often")
	assert_eq(CombatModelScript.hit_chance(0, 999), 0.35, "hit floor")
	assert_eq(CombatModelScript.hit_chance(999, 0), 0.96, "hit cap")
	assert_gt(CombatModelScript.defence_rating(_unit("e", "enemy", "ghost", 9), 0.0),
		CombatModelScript.defence_rating(_unit("e", "enemy", "zombie", 9), 0.0), "ghost evasive, zombie clumsy")

func test_damage_ranges_bless_curse() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	assert_eq(CombatModelScript.damage_range(20, "crossbow"), Vector2i(18, 22), "narrow crossbow")
	assert_eq(CombatModelScript.damage_range(20, "dagger"), Vector2i(13, 27), "wide dagger")
	assert_eq(CombatModelScript.roll_damage(20, "blade", rng, true, false), 23, "bless = max")
	assert_eq(CombatModelScript.roll_damage(20, "blade", rng, false, true), 17, "curse = min")
	for i in range(50):
		assert_between(CombatModelScript.roll_damage(20, "blade", rng), 17, 23, "roll in range")

func test_class_resists_and_signatures() -> void:
	assert_almost_eq(CombatModelScript.class_resist("skeleton", "blade"), 0.25, 0.001)
	assert_almost_eq(CombatModelScript.class_resist("skeleton", "mace"), -0.30, 0.001, "blunt vs skeleton")
	assert_almost_eq(CombatModelScript.class_resist("ghost", "bow"), 0.40, 0.001)
	var skeleton = _unit("enemy_skel", "enemy", "skeleton", 8)
	var mace_expected := CombatModelScript.expected_damage(95, 50, 20, "mace", 0.1, 3, skeleton)
	var blade_expected := CombatModelScript.expected_damage(95, 50, 20, "blade", 0.1, 3, skeleton)
	assert_gt(mace_expected, blade_expected * 1.6, "mace >> blade vs skeleton")
	var ogre = _unit("enemy_ogre", "enemy", "ogre", 8)
	assert_almost_eq(float(CombatModelScript.signature("crossbow", ogre, 8).ignore), 0.55, 0.001, "crossbow penetration")
	assert_almost_eq(float(CombatModelScript.signature("mace", skeleton, 3).mult), 1.35, 0.001, "mace anti-undead")
	assert_eq(CombatModelScript.skill_for_form("mace"), "blunt")
	assert_eq(CombatModelScript.skill_for_form("pole"), "pole")
	assert_eq(CombatModelScript.weapon_class("crossbow"), "shooting")

func test_dps_ehp_grid_by_chapter() -> void:
	# Analytic grid like web package D: hero DPS/TTK and survival
	# stay sane from solo chapter 1 to party chapter 11.
	var scenarios := [
		{"chapter": 1, "party": 1, "form": "goblin", "enemy_hp": 45, "enemy_dmg": 9},
		{"chapter": 3, "party": 2, "form": "wolf", "enemy_hp": 70, "enemy_dmg": 12},
		{"chapter": 7, "party": 3, "form": "orc", "enemy_hp": 130, "enemy_dmg": 16},
		{"chapter": 11, "party": 4, "form": "ogre", "enemy_hp": 220, "enemy_dmg": 22},
	]
	for scenario in scenarios:
		var chapter := int(scenario.chapter)
		var hero = _unit("hero_bram", "hero", "", 10 + chapter / 2)
		hero.level = maxi(1, int(round(float(chapter) * 0.9)))
		hero.mastery["sword"] = 1.0 + float(chapter) * 0.15
		var enemy = _unit("enemy_x", "enemy", str(scenario.form), 9 + chapter / 3, 1 + chapter / 4)
		var hero_center := 18 + chapter * 2
		var hero_dps := CombatModelScript.expected_damage(
			CombatModelScript.attack_rating(hero, "blade"),
			CombatModelScript.defence_rating(enemy, float(CombatModelScript.enemy_armor(enemy)) * 0.8),
			hero_center, "blade", PackageAScript.hero_crit_chance(hero.reaction),
			CombatModelScript.absorption_from_armor(CombatModelScript.enemy_armor(enemy)), enemy)
		var enemy_dps := CombatModelScript.expected_damage(
			CombatModelScript.attack_rating(enemy, "natural"),
			CombatModelScript.defence_rating(hero, 6.0, true, "blade"),
			int(scenario.enemy_dmg), "natural", PackageAScript.enemy_crit_chance(enemy.grade),
			CombatModelScript.absorption_from_armor(6), hero)
		var party_scale: float = [0.55, 0.8, 1.0, 1.25][clampi(int(scenario.party) - 1, 0, 3)]
		var ttk: float = float(scenario.enemy_hp) * party_scale / maxf(hero_dps, 0.1)
		var survive := 120.0 / maxf(enemy_dps, 0.1)
		assert_between(ttk, 0.5, 30.0, "chapter %d TTK sane (%.1fs)" % [chapter, ttk])
		assert_gt(survive, 8.0, "chapter %d hero survives (%.1fs)" % [chapter, survive])
		if chapter == 1:
			assert_lt(ttk, 6.0, "solo chapter 1 kills fast")
			assert_gt(survive, 15.0, "solo chapter 1 survives")

func test_miss_and_mastery_growth() -> void:
	var loaded: Dictionary = MissionLoaderScript.load_fixture("res://content/fixtures/mission_01.json")
	var state = MissionStateScript.new()
	assert_eq(state.configure(loaded.get("data", {})), [])
	var hero = state.units_by_id["hero_bram"]
	var enemy = null
	for unit in state.all_units_sorted():
		if unit.kind == "enemy":
			enemy = unit
			break
	enemy.max_hp = 500
	enemy.hp = 500
	var ai = EnemyAIScript.new()
	ai.crit_roll_override = 0.99
	var miss: Dictionary = ai.attack_unit(hero, enemy, state, 0)
	assert_true(bool(miss.get("missed", false)), "high roll misses")
	assert_eq(int(miss.damage), 0)
	hero.cooldowns_by_ability.clear()
	ai.crit_roll_override = 0.0
	var hit: Dictionary = ai.attack_unit(hero, enemy, state, 0)
	assert_gt(int(hit.damage), 0, "low roll hits")
	assert_gt(float(hero.mastery.get("sword", 1.0)), 1.0, "mastery grows on hit")
