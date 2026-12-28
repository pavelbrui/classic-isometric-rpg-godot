extends GutTest

const MissionLoaderScript = preload("res://content/mission_loader.gd")
const MissionStateScript = preload("res://content/mission_state.gd")
const TacticalSimulationScript = preload("res://simulation/tactical_simulation.gd")
const AbilityResolverScript = preload("res://simulation/ability_resolver.gd")
const GridMathScript = preload("res://simulation/grid_math.gd")
const MissionViewScript = preload("res://presentation/mission_view.gd")
const MainScene = preload("res://scenes/main.tscn")

func test_stone_curse_spends_resource_applies_control_and_clears_pending_actions() -> void:
	var mission = _load_mission("res://content/fixtures/mission_01.json")
	if mission == null:
		return
	var hero = mission.units_by_id["hero_lyra"]
	var enemy = mission.units_by_id["enemy_ashfang"]
	assert_true(hero.ability_ids.has("stone_curse"), "Lyra knows Stone Curse in the opening fixture")
	if not _place_hero_near_target(mission, hero, enemy):
		assert_true(false, "a legal in-range cell is available for the cast")
		return

	var simulation = TacticalSimulationScript.new(mission)
	var enemy_cell: Vector2i = enemy.cell
	var enemy_hp_before: int = enemy.hp
	var resource_before: int = hero.resource_points
	simulation.pending_paths[enemy.id] = [enemy.cell + Vector2i(0, 1)]
	simulation.enemy_ai.path_cache[enemy.id] = {"target_id": hero.id, "path": [enemy.cell + Vector2i(0, 1)]}
	simulation.enemy_ai.lethal_attack_warnings["%s:%s" % [enemy.id, hero.id]] = true
	var emitted: Array[Dictionary] = []
	simulation.event_emitted.connect(func(event: Dictionary): emitted.append(event.duplicate(true)))
	simulation.queue_command({"type": "cast_ability", "unit_id": hero.id, "ability_id": "stone_curse", "target_cell": enemy.cell})
	simulation.step()

	assert_eq(enemy.hp, enemy_hp_before, "Stone Curse does not deal damage")
	assert_eq(hero.resource_points, resource_before - 24, "the cast spends its configured resource cost")
	assert_eq(int(hero.cooldowns_by_ability.get("stone_curse", 0)), 220, "the cast starts the configured cooldown")
	assert_eq(int(enemy.statuses_by_id["petrified"].get("remaining_ticks", 0)), 100, "an ordinary enemy is immobilized for 100 simulation ticks")
	assert_false(simulation.pending_paths.has(enemy.id), "the target's pending movement path is cleared immediately")
	assert_false(simulation.enemy_ai.path_cache.has(enemy.id), "the target's cached AI route is cleared immediately")
	assert_false(simulation.enemy_ai.lethal_attack_warnings.has("%s:%s" % [enemy.id, hero.id]), "a pending lethal-strike warning is interrupted")
	var saw_status := false
	var saw_damage := false
	for event in emitted:
		if str(event.get("type", "")) == "status_applied" and str(event.get("status_id", "")) == "petrified":
			saw_status = true
		if str(event.get("type", "")) == "ability_hit":
			saw_damage = true
	assert_true(saw_status, "the simulation emits a localized status event")
	assert_false(saw_damage, "the simulation emits no misleading zero-damage hit event")

	for _tick in range(TacticalSimulationScript.ACTION_INTERVAL_TICKS - 1):
		simulation.step()
	assert_eq(enemy.cell, enemy_cell, "a petrified enemy cannot advance on its next AI action")
	assert_true(enemy.is_immobilized(), "petrification remains active through the next AI action interval")
	for event in emitted:
		assert_false(str(event.get("type", "")) == "ai_action" and str(event.get("actor_id", "")) == enemy.id, "the petrified enemy emits no move, attack, or windup action")

func test_stone_curse_rejects_invalid_targets_resource_and_cooldown() -> void:
	var mission = _load_mission("res://content/fixtures/mission_01.json")
	if mission == null:
		return
	var hero = mission.units_by_id["hero_lyra"]
	var enemy = mission.units_by_id["enemy_ashfang"]
	var distant_preview: Dictionary = AbilityResolverScript.preview(mission, hero.id, "stone_curse", enemy.cell)
	assert_false(bool(distant_preview.get("ok", false)), "the initial distant target is rejected")
	assert_eq(str(distant_preview.get("reason_key", "")), "ability.error.out_of_range", "range rejection uses the existing localized validation")
	assert_eq(hero.resource_points, 100, "a rejected target does not spend resource")
	assert_false(hero.cooldowns_by_ability.has("stone_curse"), "a rejected target does not start cooldown")
	if not _place_hero_near_target(mission, hero, enemy):
		assert_true(false, "a legal in-range cell is available for validation tests")
		return

	hero.resource_points = 23
	var resource_preview: Dictionary = AbilityResolverScript.preview(mission, hero.id, "stone_curse", enemy.cell)
	assert_eq(str(resource_preview.get("reason_key", "")), "ability.error.not_enough_resource", "insufficient resource is rejected")
	hero.resource_points = 100
	hero.cooldowns_by_ability["stone_curse"] = 1
	var cooldown_preview: Dictionary = AbilityResolverScript.preview(mission, hero.id, "stone_curse", enemy.cell)
	assert_eq(str(cooldown_preview.get("reason_key", "")), "ability.error.on_cooldown", "an active cooldown is rejected")
	hero.cooldowns_by_ability.erase("stone_curse")
	var ally = mission.units_by_id["hero_bram"]
	var ally_preview: Dictionary = AbilityResolverScript.preview(mission, hero.id, "stone_curse", ally.cell)
	assert_eq(str(ally_preview.get("reason_key", "")), "ability.error.choose_hostile", "a hero cannot be chosen as a hostile target")

func test_ordinary_and_boss_durations_and_refresh_policy() -> void:
	var ordinary_mission = _load_mission("res://content/fixtures/mission_01.json")
	if ordinary_mission == null:
		return
	var ordinary_hero = ordinary_mission.units_by_id["hero_lyra"]
	var ordinary_enemy = ordinary_mission.units_by_id["enemy_ashfang"]
	if not _place_hero_near_target(ordinary_mission, ordinary_hero, ordinary_enemy):
		assert_true(false, "a legal cell is available for the ordinary duration test")
		return
	var first_result: Dictionary = AbilityResolverScript.resolve(ordinary_mission, ordinary_hero.id, "stone_curse", ordinary_enemy.cell, 0)
	assert_true(bool(first_result.get("ok", false)), "Stone Curse resolves against an in-range ordinary enemy")
	assert_eq(_status_duration_from_events(first_result.get("events", [])), 100, "the ordinary enemy receives the full five seconds at 20 Hz")
	for _tick in range(99):
		ordinary_enemy.advance_timed_state()
	assert_eq(int(ordinary_enemy.statuses_by_id["petrified"].get("remaining_ticks", 0)), 1, "the ordinary duration remains active through tick 99")
	ordinary_enemy.advance_timed_state()
	assert_false(ordinary_enemy.statuses_by_id.has("petrified"), "petrification expires exactly after 100 ticks")

	ordinary_hero.cooldowns_by_ability.erase("stone_curse")
	ordinary_enemy.apply_status("petrified", 12, 0)
	var refresh_result: Dictionary = AbilityResolverScript.resolve(ordinary_mission, ordinary_hero.id, "stone_curse", ordinary_enemy.cell, 101)
	assert_true(bool(refresh_result.get("ok", false)), "the effect can be refreshed after cooldown is cleared")
	assert_eq(int(ordinary_enemy.statuses_by_id["petrified"].get("remaining_ticks", 0)), 100, "refresh extends the status to the greater remaining duration instead of stacking")

	var boss_mission = _load_mission("res://content/fixtures/mission_08.json")
	if boss_mission == null:
		return
	var boss_hero = boss_mission.units_by_id["hero_lyra"]
	var boss = boss_mission.units_by_id["enemy_cinder_troll"]
	assert_true(boss.is_boss, "the late-game fixture marks the Cinder Troll as a boss")
	if not _place_hero_near_target(boss_mission, boss_hero, boss):
		assert_true(false, "a legal cell is available for the boss duration test")
		return
	var boss_result: Dictionary = AbilityResolverScript.resolve(boss_mission, boss_hero.id, "stone_curse", boss.cell, 0)
	assert_true(bool(boss_result.get("ok", false)), "Stone Curse resolves against the boss")
	assert_eq(_status_duration_from_events(boss_result.get("events", [])), 52, "the boss duration is 2.6 seconds at 20 Hz")
	assert_eq(int(boss.statuses_by_id["petrified"].get("remaining_ticks", 0)), 52, "the boss status stores the reduced duration")

func test_stone_curse_visual_and_localization_are_bilingual() -> void:
	var mission = _load_mission("res://content/fixtures/mission_01.json")
	if mission == null:
		return
	var hero = mission.units_by_id["hero_lyra"]
	var enemy = mission.units_by_id["enemy_ashfang"]
	if not _place_hero_near_target(mission, hero, enemy):
		assert_true(false, "a legal cell is available for the visual test")
		return
	var original_locale := TranslationServer.get_locale()
	var simulation = TacticalSimulationScript.new(mission)
	var emitted: Array[Dictionary] = []
	simulation.event_emitted.connect(func(event: Dictionary): emitted.append(event.duplicate(true)))
	var view = MissionViewScript.new()
	get_tree().root.add_child(view)
	view.setup(mission, simulation)
	TranslationServer.set_locale("en")
	assert_eq(view.localized_ability_name("stone_curse"), "Stone Curse", "the English spellbook name is localized")
	assert_eq(view.tr("status.petrified"), "Petrified", "the English control-status name is localized")
	TranslationServer.set_locale("ru")
	assert_eq(view.localized_ability_name("stone_curse"), "Окаменение", "the Russian spellbook name is localized")
	assert_eq(view.tr("status.petrified"), "Окаменевший", "the Russian control-status name is localized")

	simulation.queue_command({"type": "cast_ability", "unit_id": hero.id, "ability_id": "stone_curse", "target_cell": enemy.cell})
	var enemy_hp_before: int = enemy.hp
	simulation.step()
	view.sync_view()
	assert_true(bool(view.markers_by_id[enemy.id].get_node("PetrifiedShell").visible), "a live petrified target receives the stone shell overlay")
	assert_eq(view.active_spell_effects.size(), 1, "the status event creates a brief 2D cast pulse")
	if not view.active_spell_effects.is_empty():
		var effect: Dictionary = view.active_spell_effects[0]
		var root: Node2D = effect.get("root") as Node2D
		assert_eq(str(effect.get("kind", "")), "stone_curse", "Stone Curse uses its own short-lived effect")
		assert_true(root != null and root.has_node("StoneRing") and root.has_node("StoneShard_0"), "the pulse is built from restrained rings and stone facets")
	var saw_damage := false
	for event in emitted:
		if str(event.get("type", "")) == "ability_hit":
			saw_damage = true
	assert_false(saw_damage, "the visual-only status does not create a damage event")
	assert_eq(enemy.hp, enemy_hp_before, "the live visual cast leaves enemy health unchanged")
	view.queue_free()
	await get_tree().process_frame
	TranslationServer.set_locale(original_locale)

func test_live_combat_row_relocalizes_names_and_stays_in_viewport() -> void:
	var original_locale := TranslationServer.get_locale()
	var game := MainScene.instantiate()
	get_tree().root.add_child(game)
	await get_tree().process_frame
	game.set("is_simulation_running", false)
	var view = game.get("mission_view")
	view.select_unit("hero_lyra")
	var spellbook_grid: GridContainer = game.get("spellbook_grid") as GridContainer
	var spell_button: Button = spellbook_grid.get_node_or_null("Spell_stone_curse") as Button
	assert_true(spell_button != null, "Lyra's Stone Curse appears as a live combat-row choice")
	if spell_button == null:
		game.queue_free()
		await get_tree().process_frame
		TranslationServer.set_locale(original_locale)
		return

	TranslationServer.set_locale("ru")
	game._refresh_spellbook()
	assert_eq((spell_button.get_node("Name") as Label).text, "Окаменение", "the existing spell button refreshes to Russian")
	view.select_spell("stone_curse")
	var spellbook_panel: Control = game.get("spellbook_panel") as Control
	var viewport_size: Vector2 = game.get_viewport_rect().size
	assert_true(spellbook_panel.position.y >= 0.0 and spellbook_panel.position.y + spellbook_panel.size.y <= viewport_size.y + 1.0, "the expanded targeting panel stays fully inside the active landscape viewport")

	TranslationServer.set_locale("en")
	game._refresh_spellbook()
	assert_eq((spell_button.get_node("Name") as Label).text, "Stone\nCurse", "the same spell button refreshes back to English")
	game.queue_free()
	await get_tree().process_frame
	TranslationServer.set_locale(original_locale)

func _load_mission(path: String) -> Variant:
	var loaded: Dictionary = MissionLoaderScript.load_fixture(path)
	assert_true(bool(loaded.get("ok", false)), "%s passes fixture validation" % path)
	if not bool(loaded.get("ok", false)):
		return null
	var mission = MissionStateScript.new()
	var errors: Array[String] = mission.configure(loaded.data)
	assert_true(errors.is_empty(), "%s configures without errors" % path)
	if not errors.is_empty():
		return null
	return mission

func _place_hero_near_target(mission: Variant, hero: Variant, target: Variant) -> bool:
	for distance in range(1, 8):
		for y in range(mission.height):
			for x in range(mission.width):
				var candidate := Vector2i(x, y)
				if GridMathScript.manhattan_distance(candidate, target.cell) != distance:
					continue
				if not mission.grid.is_walkable(candidate, hero.id):
					continue
				if not GridMathScript.has_line_of_sight(candidate, target.cell, mission.grid.blocked_cells):
					continue
				if mission.grid.move_unit(hero.id, hero.cell, candidate):
					hero.cell = candidate
					return true
	return false

func _status_duration_from_events(events: Array) -> int:
	for event_value in events:
		var event: Dictionary = event_value
		if str(event.get("type", "")) == "status_applied" and str(event.get("status_id", "")) == "petrified":
			return int(event.get("duration_ticks", 0))
	return 0
