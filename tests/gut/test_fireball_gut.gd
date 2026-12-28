extends GutTest

const GridMathScript = preload("res://simulation/grid_math.gd")
const MainScene = preload("res://scenes/main.tscn")

func test_live_fireball_spellbook_ground_target_aoe_and_visual_dedup() -> void:
	var original_locale := TranslationServer.get_locale()
	var game := MainScene.instantiate()
	get_tree().root.add_child(game)
	await get_tree().process_frame
	game.set("is_simulation_running", false)

	var mission = game.get("mission_state")
	var simulation = game.get("simulation")
	var view = game.get("mission_view")
	var hero = mission.units_by_id["hero_lyra"]
	var ashfang = mission.units_by_id["enemy_ashfang"]
	var mossling = mission.units_by_id["enemy_mossling"]
	assert_true(hero.ability_ids.has("fireball"), "Lyra knows Fireball in the opening mission")

	var hero_positioned: bool = mission.grid.move_unit(hero.id, hero.cell, Vector2i(14, 10))
	if hero_positioned:
		hero.cell = Vector2i(14, 10)
	var mossling_positioned: bool = mission.grid.move_unit(mossling.id, mossling.cell, Vector2i(16, 11))
	if mossling_positioned:
		mossling.cell = Vector2i(16, 11)
	assert_true(hero_positioned and mossling_positioned, "the test places two hostile units within one Fireball area")
	if not hero_positioned or not mossling_positioned:
		game.queue_free()
		await get_tree().process_frame
		TranslationServer.set_locale(original_locale)
		return
	view.sync_view(0.0, true)
	view.select_unit("hero_lyra")

	var spellbook_grid: GridContainer = game.get("spellbook_grid") as GridContainer
	var fireball_button: Button = spellbook_grid.get_node_or_null("Spell_fireball") as Button
	assert_true(fireball_button != null, "Fireball appears as a live combat-row choice for Lyra")
	if fireball_button == null:
		game.queue_free()
		await get_tree().process_frame
		TranslationServer.set_locale(original_locale)
		return

	TranslationServer.set_locale("en")
	game._refresh_spellbook()
	assert_eq((fireball_button.get_node("Name") as Label).text, "Fireball", "the English combat-row name is shown")
	TranslationServer.set_locale("ru")
	game._refresh_spellbook()
	assert_eq((fireball_button.get_node("Name") as Label).text, "Огненный\nшар", "the live combat-row name switches to Russian")
	TranslationServer.set_locale("en")
	game._refresh_spellbook()

	var hit_events: Array[Dictionary] = []
	simulation.event_emitted.connect(func(event: Dictionary):
		if str(event.get("type", "")) == "ability_hit" and str(event.get("ability_id", "")) == "fireball":
			hit_events.append(event.duplicate(true))
	)
	var resource_before: int = hero.resource_points
	var ashfang_hp_before: int = ashfang.hp
	var mossling_hp_before: int = mossling.hp
	fireball_button.pressed.emit()
	assert_eq(str(view.get("selected_ability_id")), "fireball", "pressing the spellbook button arms Fireball instead of auto-casting")
	assert_true(simulation.queued_commands.is_empty(), "spell selection alone queues no cast")

	var no_target_center := Vector2i(13, 10)
	view.call("_handle_world_click", GridMathScript.cell_to_local(no_target_center))
	assert_true(simulation.queued_commands.is_empty(), "an area with no hostiles does not queue a cast")
	assert_eq(str(view.get("selected_ability_id")), "fireball", "an invalid ground tap keeps Fireball selected")

	var blast_center := Vector2i(16, 10)
	view.call("_handle_world_click", GridMathScript.cell_to_local(blast_center))
	assert_eq(simulation.queued_commands.size(), 1, "tapping a valid ground tile queues one Fireball cast")
	if not simulation.queued_commands.is_empty():
		assert_eq(str(simulation.queued_commands[0].get("ability_id", "")), "fireball", "the cast command retains the selected Fireball ID")
		assert_eq(simulation.queued_commands[0].get("target_cell"), blast_center, "the tapped ground tile is the AoE center")
	game.call("_process", 0.0)

	assert_true(simulation.queued_commands.is_empty(), "the paused frame resolves the queued Fireball")
	assert_true(str(view.get("selected_ability_id")).is_empty(), "a successful ground tap exits Fireball targeting")
	assert_eq(ashfang.hp, ashfang_hp_before - 52, "Fireball deals 52 damage to the first hostile in the blast")
	assert_eq(mossling.hp, maxi(0, mossling_hp_before - 52), "Fireball damages the second hostile in the same blast")
	assert_eq(hero.resource_points, resource_before - 22, "Fireball consumes its configured resource cost")
	assert_eq(int(hero.cooldowns_by_ability.get("fireball", 0)), 80, "Fireball starts its four-second cooldown")
	assert_eq(hit_events.size(), 2, "the cast emits one hit event per affected hostile")
	var hit_events_share_cast := hit_events.size() == 2
	if hit_events_share_cast:
		hit_events_share_cast = str(hit_events[0].get("cast_id", "")) == str(hit_events[1].get("cast_id", ""))
	assert_true(hit_events_share_cast, "both AoE hit events share one cast identity")

	var fireball_count := 0
	var fireball_effect: Dictionary = {}
	for spell_effect in view.active_spell_effects:
		if str(spell_effect.get("kind", "")) == "fireball":
			fireball_count += 1
			fireball_effect = spell_effect
	assert_eq(fireball_count, 1, "a multi-target cast creates one projectile/impact visual, not one per enemy")
	var effect_root: Node2D = fireball_effect.get("root") as Node2D
	assert_true(effect_root != null and effect_root.has_node("FireballTrail") and effect_root.has_node("FireballProjectile") and effect_root.has_node("FireballImpact/FireBurst") and effect_root.has_node("FireballImpact/FireRing"), "the cast draws a 2D projectile, orange trail, burst, and impact ring")
	if effect_root != null:
		var projectile: Polygon2D = effect_root.get_node("FireballProjectile") as Polygon2D
		var impact_ring: Line2D = effect_root.get_node("FireballImpact/FireRing") as Line2D
		assert_eq(projectile.color, Color8(255, 222, 119, 255), "the projectile uses a bright flame color")
		assert_eq(impact_ring.default_color, Color8(255, 150, 48, 245), "the impact ring is orange")
	var hit_flash: Line2D = view.markers_by_id[ashfang.id].get_node("AbilityHitFlash") as Line2D
	assert_true(hit_flash.visible and hit_flash.default_color.r > hit_flash.default_color.g and hit_flash.default_color.g > hit_flash.default_color.b, "Fireball hit feedback is visible in orange")

	game.queue_free()
	await get_tree().process_frame
	TranslationServer.set_locale(original_locale)
