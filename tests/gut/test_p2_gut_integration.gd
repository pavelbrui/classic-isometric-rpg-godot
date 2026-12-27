extends GutTest

const GridMathScript = preload("res://simulation/grid_math.gd")
const MissionLoaderScript = preload("res://content/mission_loader.gd")
const MissionStateScript = preload("res://content/mission_state.gd")
const TacticalSimulationScript = preload("res://simulation/tactical_simulation.gd")
const MissionViewScript = preload("res://presentation/mission_view.gd")
const PrivateOriginalWorldScript = preload("res://presentation/private_local_original_world.gd")
const MissionBriefingMapScript = preload("res://presentation/mission_briefing_map.gd")
const MissionBriefingScreenScript = preload("res://presentation/mission_briefing_screen.gd")
const MissionSummaryScreenScript = preload("res://presentation/mission_summary_screen.gd")

func test_unit_grid_math_round_trip() -> void:
	var cell := Vector2i(7, 13)
	assert_eq(GridMathScript.local_to_cell(GridMathScript.cell_to_local(cell)), cell)
	assert_true(GridMathScript.is_cell_in_bounds(Vector2i(23, 23), 24, 24))
	assert_false(GridMathScript.is_cell_in_bounds(Vector2i(24, 23), 24, 24))

func test_integration_fixture_builds_mission_state() -> void:
	var loaded := MissionLoaderScript.load_fixture("res://content/fixtures/mission_01.json")
	assert_true(bool(loaded.get("ok", false)), "the synthetic mission fixture validates")
	if not bool(loaded.get("ok", false)):
		return
	var mission = MissionStateScript.new()
	var errors: Array[String] = mission.configure(loaded.data)
	assert_true(errors.is_empty(), "mission state configures without errors")
	assert_eq(mission.units_by_id.size(), 9)
	assert_eq(mission.grid.occupied_cells.size(), 9)
	assert_false(mission.grid.is_walkable(Vector2i(10, 10)))

func test_last_lantern_fixture_builds_short_playable_scenario() -> void:
	var loaded := MissionLoaderScript.load_fixture("res://content/fixtures/mission_02.json")
	assert_true(bool(loaded.get("ok", false)), "The Last Lantern fixture validates")
	if not bool(loaded.get("ok", false)):
		return
	var mission = MissionStateScript.new()
	var errors: Array[String] = mission.configure(loaded.data)
	assert_true(errors.is_empty(), "The Last Lantern configures into a playable mission state")
	if not errors.is_empty():
		return
	assert_eq(mission.id, "last_lantern_02", "scenario keeps its stable mission ID")
	assert_eq(mission.units_by_id.size(), 5, "the short scenario has a two-hero party, courier, and two enemies")
	assert_eq(mission.quests_by_id["quest_last_lantern"].get("title_key", ""), "quest.last_lantern.title", "the new quest uses a localized title key")
	assert_eq(mission.quests_by_id["quest_last_lantern"].get("initial_stage", ""), "find_renn", "the story begins by finding the courier")
	assert_eq(loaded.data.get("triggers", []).size(), 3, "the short story has three interaction/defeat progression triggers")

func test_two_crossings_fixture_has_passable_bridges_and_playable_mission_flow() -> void:
	var loaded := MissionLoaderScript.load_fixture("res://content/fixtures/mission_03.json")
	assert_true(bool(loaded.get("ok", false)), "The Two Crossings fixture validates")
	if not bool(loaded.get("ok", false)):
		return
	var mission = MissionStateScript.new()
	var errors: Array[String] = mission.configure(loaded.data)
	assert_true(errors.is_empty(), "The Two Crossings configures into a playable mission state")
	if not errors.is_empty():
		return
	assert_eq(mission.id, "riverwatch_03", "the adaptation keeps its own stable scenario ID")
	assert_eq(mission.units_by_id.size(), 10, "the adapted mission has three heroes, one guide, and six enemies")
	assert_false(mission.grid.is_walkable(Vector2i(15, 12)), "river water is explicitly blocked")
	assert_true(mission.grid.is_walkable(Vector2i(15, 7)), "the northern bridge remains passable")
	assert_true(mission.grid.is_walkable(Vector2i(16, 20)), "the southern bridge remains passable")
	var path: Array[Vector2i] = mission.grid.find_path(Vector2i(4, 12), Vector2i(18, 12), "hero_lyra")
	assert_false(path.is_empty(), "the party can reach the east bank through a bridge")
	var uses_bridge := false
	for cell in path:
		if cell.x in [15, 16] and ((cell.y >= 6 and cell.y <= 8) or (cell.y >= 19 and cell.y <= 21)):
			uses_bridge = true
	assert_true(uses_bridge, "the route between banks crosses a designated bridge cell")
	var started: Array[Dictionary] = mission.apply_triggers({"type":"interaction", "target_unit_id":"npc_tamsin"})
	assert_eq(started.size(), 1, "speaking to the guide starts the crossing objective")
	var completed: Array[Dictionary] = mission.apply_triggers({"type":"enemy_defeated", "target_id":"enemy_orc_chief"})
	assert_eq(completed.size(), 1, "defeating the chief completes the story objective")
	assert_true(mission.quest_states_by_id["quest_riverwatch"].complete, "the adapted quest reaches its completed state")
	var simulation = TacticalSimulationScript.new(mission)
	var defeated := 0
	for unit in mission.units_by_id.values():
		if unit.kind == "enemy":
			unit.hp = 0
			defeated += 1
	simulation.call("_evaluate_mission_state")
	assert_eq(defeated, 6, "the full encounter is represented in simulation state")
	assert_eq(mission.terminal_state, "victory", "eliminating all adapted encounter enemies produces a mission victory")

func test_briefing_map_uses_fixture_markers_without_inventing_chests() -> void:
	for fixture_path in ["res://content/fixtures/mission_01.json", "res://content/fixtures/mission_02.json", "res://content/fixtures/mission_03.json"]:
		var loaded := MissionLoaderScript.load_fixture(fixture_path)
		assert_true(bool(loaded.get("ok", false)), "%s validates for briefing preview" % fixture_path)
		if not bool(loaded.get("ok", false)):
			continue
		var mission = MissionStateScript.new()
		var errors: Array[String] = mission.configure(loaded.data)
		assert_true(errors.is_empty(), "%s configures for briefing preview" % fixture_path)
		if not errors.is_empty():
			continue
		var map_preview = MissionBriefingMapScript.new()
		map_preview.configure(mission, loaded.data)
		var counts: Dictionary = map_preview.get_marker_counts()
		if mission.id == "green_march_01":
			assert_eq(counts.get("starts", -1), 3, "first scenario marks each party starting point")
			assert_eq(counts.get("enemies", -1), 4, "first scenario reads all enemies from its fixture")
			assert_eq(counts.get("bosses", -1), 1, "first scenario highlights the final enemy quest target")
		elif mission.id == "last_lantern_02":
			assert_eq(counts.get("starts", -1), 2, "second scenario marks each party starting point")
			assert_eq(counts.get("enemies", -1), 2, "second scenario reads both enemies from its fixture")
			assert_eq(counts.get("bosses", -1), 1, "second scenario highlights the final enemy quest target")
		elif mission.id == "riverwatch_03":
			assert_eq(counts.get("starts", -1), 3, "third scenario marks each party starting point")
			assert_eq(counts.get("enemies", -1), 6, "third scenario reads every river-crossing enemy")
			assert_eq(counts.get("bosses", -1), 1, "third scenario highlights the orc chief as its boss")
		assert_eq(counts.get("chests", -1), 0, "fixture with no chest locations shows no invented treasure markers")
		map_preview.free()

func test_spell_hit_feedback_is_distinct_and_visual_only() -> void:
	var loaded := MissionLoaderScript.load_fixture("res://content/fixtures/mission_01.json")
	assert_true(bool(loaded.get("ok", false)), "the mission fixture validates for spell feedback")
	if not bool(loaded.get("ok", false)):
		return
	var mission = MissionStateScript.new()
	var errors: Array[String] = mission.configure(loaded.data)
	assert_true(errors.is_empty(), "mission state configures for spell feedback")
	if not errors.is_empty():
		return
	var simulation = TacticalSimulationScript.new(mission)
	var hero = mission.units_by_id["hero_lyra"]
	var enemy = mission.units_by_id["enemy_ashfang"]
	var enemy_hp_before: int = enemy.hp
	var hero_resource_before: int = hero.resource_points
	var tick_before: int = simulation.tick_count
	var view = MissionViewScript.new()
	get_tree().root.add_child(view)
	view.setup(mission, simulation)
	var actor_position: Vector2 = view.markers_by_id[hero.id].position
	var target_position: Vector2 = view.markers_by_id[enemy.id].position
	view.call("_on_simulation_event", {
		"type": "ability_hit",
		"actor_id": hero.id,
		"target_id": enemy.id,
		"ability_id": "spark"
	})
	assert_eq(view.active_spell_effects.size(), 1, "Spark hit creates one short-lived visual effect")
	var spark_effect: Dictionary = view.active_spell_effects[0]
	assert_eq(str(spark_effect.get("kind", "")), "spark", "Spark uses its electrical bolt effect")
	var spark_root: Node2D = spark_effect.get("root") as Node2D
	assert_true(spark_root != null and spark_root.has_node("SparkOrb") and spark_root.has_node("ImpactRing"), "Spark effect contains a moving bolt core and impact ring")
	view.sync_view(0.12, false)
	var spark_orb: Polygon2D = spark_root.get_node("SparkOrb") as Polygon2D
	assert_ne(spark_orb.position, actor_position, "Spark projectile moves away from its caster")
	assert_ne(spark_orb.position, target_position, "Spark projectile travels toward, rather than appearing only on, its target")
	var target_flash: Line2D = view.markers_by_id[enemy.id].get_node("AbilityHitFlash") as Line2D
	assert_eq(target_flash.default_color, Color8(255, 211, 91, 245), "Spark outlines its target in warm gold")
	view.call("_on_simulation_event", {
		"type": "ability_hit",
		"actor_id": hero.id,
		"target_id": enemy.id,
		"ability_id": "frost_nova"
	})
	assert_eq(view.active_spell_effects.size(), 2, "a Frost Nova hit adds an independent effect")
	var frost_effect: Dictionary = view.active_spell_effects[1]
	assert_eq(str(frost_effect.get("kind", "")), "frost_nova", "Frost Nova uses its own ice burst")
	var frost_root: Node2D = frost_effect.get("root") as Node2D
	assert_true(frost_root != null and frost_root.has_node("OuterIceRing") and frost_root.has_node("IceShard_0"), "Frost Nova shows expanding ice rings and shards")
	view.sync_view(0.12, false)
	assert_eq(target_flash.default_color, Color8(122, 224, 255, 245), "Frost Nova outlines its target in icy cyan")
	assert_gt(frost_root.scale.x, 0.22, "Frost Nova rings expand over time")
	view.sync_view(0.18, false)
	assert_eq(view.active_spell_effects.size(), 1, "the faster Spark effect cleans itself up independently")
	assert_eq(str(view.active_spell_effects[0].get("kind", "")), "frost_nova", "Frost Nova remains visible after Spark ends")
	view.sync_view(0.22, false)
	assert_eq(view.active_spell_effects.size(), 0, "the Frost Nova burst also removes itself after its animation")
	var chain_enemy = mission.units_by_id["enemy_mossling"]
	var chain_position: Vector2 = view.markers_by_id[chain_enemy.id].position
	view.call("_on_simulation_event", {"type": "ability_hit", "actor_id": hero.id, "target_id": enemy.id, "ability_id": "lightning", "damage": 48})
	view.call("_on_simulation_event", {"type": "ability_hit", "actor_id": hero.id, "target_id": chain_enemy.id, "ability_id": "lightning", "visual_source_id": enemy.id, "damage": 31})
	view.sync_view(0.0, false)
	assert_eq(view.active_spell_effects.size(), 2, "Lightning creates separate primary and chain arc visuals")
	var primary_lightning: Dictionary = view.active_spell_effects[0]
	var chained_lightning: Dictionary = view.active_spell_effects[1]
	assert_eq(str(primary_lightning.get("kind", "")), "lightning_primary", "the first Lightning hit uses its primary arc")
	assert_eq(str(chained_lightning.get("kind", "")), "lightning_chain", "the secondary hit uses a distinct chain arc")
	var primary_lightning_root: Node2D = primary_lightning.get("root") as Node2D
	var chain_lightning_root: Node2D = chained_lightning.get("root") as Node2D
	assert_true(primary_lightning_root.has_node("LightningArcCore") and primary_lightning_root.has_node("LightningSourceSpark"), "primary Lightning shows its caster-to-target bolt")
	assert_true(chain_lightning_root.has_node("LightningArcCore") and chain_lightning_root.has_node("ChainOriginSpark") and chain_lightning_root.has_node("ChainFork"), "secondary Lightning shows a separate forked arc from the primary impact")
	var primary_lightning_core: Line2D = primary_lightning_root.get_node("LightningArcCore") as Line2D
	var chain_lightning_core: Line2D = chain_lightning_root.get_node("LightningArcCore") as Line2D
	assert_eq(primary_lightning_core.points[0], actor_position, "primary Lightning arc begins at the caster")
	assert_eq(primary_lightning_core.points[primary_lightning_core.points.size() - 1], target_position, "primary Lightning arc ends at the selected hostile")
	assert_eq(chain_lightning_core.points[0], target_position, "chain arc starts at the primary impact rather than the caster")
	assert_eq(chain_lightning_core.points[chain_lightning_core.points.size() - 1], chain_position, "chain arc ends at the secondary hostile")
	var chain_flash: Line2D = view.markers_by_id[chain_enemy.id].get_node("AbilityHitFlash") as Line2D
	assert_eq(chain_flash.default_color, Color8(184, 138, 255, 245), "Lightning marks the chained target in violet")
	view.sync_view(0.14, false)
	assert_lt(primary_lightning_root.modulate.a, 1.0, "primary Lightning arc fades over time")
	view.sync_view(0.20, false)
	assert_eq(view.active_spell_effects.size(), 0, "both Lightning arc visuals expire cleanly")
	assert_eq(enemy.hp, enemy_hp_before, "visual feedback does not change target HP")
	assert_eq(hero.resource_points, hero_resource_before, "visual feedback does not spend resources")
	assert_eq(simulation.tick_count, tick_before, "visual feedback does not advance simulation ticks")
	view.queue_free()
	await get_tree().process_frame

func test_combat_impact_feedback_follows_targets_localizes_and_expires() -> void:
	var original_locale := TranslationServer.get_locale()
	TranslationServer.set_locale("ru")
	var loaded := MissionLoaderScript.load_fixture("res://content/fixtures/mission_01.json")
	assert_true(bool(loaded.get("ok", false)), "the impact feedback fixture validates")
	if not bool(loaded.get("ok", false)):
		TranslationServer.set_locale(original_locale)
		return
	var mission = MissionStateScript.new()
	var errors: Array[String] = mission.configure(loaded.data)
	assert_true(errors.is_empty(), "mission state configures for impact feedback")
	if not errors.is_empty():
		TranslationServer.set_locale(original_locale)
		return
	var simulation = TacticalSimulationScript.new(mission)
	var view = MissionViewScript.new()
	get_tree().root.add_child(view)
	view.setup(mission, simulation)
	var enemy = mission.units_by_id["enemy_ashfang"]
	var enemy_hp_before: int = enemy.hp
	view.call("_on_simulation_event", {
		"type": "ability_hit",
		"actor_id": "hero_lyra",
		"target_id": enemy.id,
		"ability_id": "spark",
		"damage": 18,
		"hp": 36,
		"max_hp": enemy.max_hp
	})
	assert_eq(view.active_combat_feedback.size(), 1, "an ability_hit event creates one impact overlay")
	var ability_feedback: Dictionary = view.active_combat_feedback[0]
	var ability_root: Node2D = ability_feedback.get("root") as Node2D
	assert_eq(ability_root.get_node("DamageLabel").text, "-18", "impact overlay displays the event damage")
	assert_eq(ability_root.get_node("HpLabel").text, "ЗД 36/54", "impact overlay localizes current HP into Russian")
	assert_eq(ability_root.get_node("DamageLabel").mouse_filter, Control.MOUSE_FILTER_IGNORE, "damage text does not intercept map taps")
	assert_eq(ability_root.get_node("HpLabel").mouse_filter, Control.MOUSE_FILTER_IGNORE, "HP text does not intercept map taps")
	assert_eq(enemy.hp, enemy_hp_before, "presentation reads ability event data without changing simulation HP")
	var hero = mission.units_by_id["hero_bram"]
	var hero_hp_before: int = hero.hp
	hero.hp = maxi(0, hero_hp_before - 12)
	view.call("_on_simulation_event", {
		"type": "ai_action",
		"action": "attack",
		"actor_id": "enemy_ashfang",
		"target_id": hero.id,
		"damage": 12
	})
	assert_eq(view.active_combat_feedback.size(), 2, "an AI attack reuses the same impact overlay")
	var ai_feedback: Dictionary = view.active_combat_feedback[1]
	var ai_root: Node2D = ai_feedback.get("root") as Node2D
	assert_eq(ai_root.get_node("DamageLabel").text, "-12", "AI attack displays its event damage")
	assert_eq(ai_root.get_node("HpLabel").text, "ЗД %d/%d" % [hero.hp, hero.max_hp], "AI impact reads the target's updated HP")
	var hero_marker: Node2D = view.markers_by_id[hero.id] as Node2D
	var hero_marker_position: Vector2 = hero_marker.position
	hero_marker.position += Vector2(24.0, 0.0)
	view.call("_update_combat_feedback", 0.1)
	assert_true(absf(ai_root.position.x - hero_marker.position.x) < 0.01, "impact overlay follows a target that moves during the fade")
	hero_marker.position = hero_marker_position
	hero.hp = hero_hp_before
	TranslationServer.set_locale("en")
	view.call("_update_combat_feedback", 0.0)
	assert_eq(ability_root.get_node("HpLabel").text, "HP 36/54", "visible ability feedback relocalizes to English")
	assert_eq(ai_root.get_node("HpLabel").text, "HP %d/%d" % [hero_hp_before - 12, hero.max_hp], "visible AI feedback relocalizes to English")
	view.sync_view(1.2, false)
	assert_eq(view.active_combat_feedback.size(), 0, "impact overlays expire after their short lifetime")
	assert_true(ability_root.is_queued_for_deletion(), "expired impact nodes leave the scene tree")
	TranslationServer.set_locale(original_locale)
	view.queue_free()
	await get_tree().process_frame

func test_enemy_ai_step_uses_private_walk_cycle() -> void:
	var private_world = PrivateOriginalWorldScript.new()
	if not private_world.is_available():
		pending("private original frames are not installed on this computer")
		return
	var loaded := MissionLoaderScript.load_fixture("res://content/fixtures/mission_01.json")
	assert_true(bool(loaded.get("ok", false)), "the mission fixture validates")
	if not bool(loaded.get("ok", false)):
		return
	var mission = MissionStateScript.new()
	var errors: Array[String] = mission.configure(loaded.data)
	assert_true(errors.is_empty(), "the independent mission state configures")
	if not errors.is_empty():
		return
	var simulation = TacticalSimulationScript.new(mission)
	var view = MissionViewScript.new()
	get_tree().root.add_child(view)
	view.setup(mission, simulation, private_world)
	var moves: Array[Dictionary] = []
	simulation.event_emitted.connect(func(event: Dictionary):
		if event.get("type") == "ai_action" and event.get("action") == "move":
			moves.append(event.duplicate(true))
	)
	var initial_cells_by_id: Dictionary = {}
	for initial_actor_id in mission.units_by_id.keys():
		initial_cells_by_id[initial_actor_id] = mission.units_by_id[initial_actor_id].cell
	for tick in range(TacticalSimulationScript.ACTION_INTERVAL_TICKS):
		simulation.step()
	assert_gt(moves.size(), 0, "EnemyAI made at least one real movement step")
	if not moves.is_empty():
		var actor_id := str(moves[0].get("actor_id", ""))
		var unit = mission.units_by_id.get(actor_id)
		var start_cell: Vector2i = initial_cells_by_id.get(actor_id, unit.cell)
		var target_cell: Vector2i = unit.cell
		var sprite: Sprite2D = view.original_sprites_by_id.get(actor_id) as Sprite2D
		assert_not_null(sprite, "the moved enemy has a private sprite")
		assert_false(simulation.pending_paths.has(actor_id), "the AI did not use the hero pending path")
		assert_ne(start_cell, target_cell, "the AI changed its canonical grid cell")
		var tick_before_visual_sync: int = int(simulation.tick_count)
		view.sync_view(0.0, true)
		assert_true(bool(view.actor_walking_by_id.get(actor_id, false)), "a real AI cell step starts its walk animation")
		assert_eq(view.markers_by_id[actor_id].position, GridMathScript.cell_to_local(start_cell), "the marker begins at the previous cell")
		view.sync_view(0.15, true)
		assert_eq(float(view.movement_progress_by_id.get(actor_id, 0.0)), 0.5, "visual progress is halfway through the existing step interval")
		assert_eq(view.markers_by_id[actor_id].position, GridMathScript.cell_to_local(start_cell).lerp(GridMathScript.cell_to_local(target_cell), 0.5), "the marker is visibly between the two grid cells")
		var direction: int = int(view.actor_directions_by_id.get(actor_id, 8))
		var phase_count: int = private_world.walk_phase_count(actor_id)
		var phase := mini(floori(0.5 * float(phase_count)), phase_count - 1)
		var frame: Dictionary = private_world.get_actor_walk_frame(actor_id, direction, phase)
		if sprite != null:
			assert_eq(sprite.texture, frame.get("texture"), "the walk frame phase is synchronized to the same halfway progress")
		assert_eq(unit.cell, target_cell, "visual interpolation leaves the canonical cell unchanged")
		assert_eq(str(mission.grid.occupied_cells.get(target_cell, "")), actor_id, "grid occupancy remains at the canonical destination during interpolation")
		assert_false(mission.grid.occupied_cells.has(start_cell), "visual interpolation does not reoccupy the source cell")
		view.sync_view(0.15, true)
		assert_eq(view.markers_by_id[actor_id].position, GridMathScript.cell_to_local(target_cell), "the marker reaches the target cell at the end of the step interval")
		assert_false(bool(view.actor_walking_by_id.get(actor_id, true)), "the enemy returns to idle when no new step occurs")
		assert_eq(simulation.tick_count, tick_before_visual_sync, "view interpolation does not advance simulation ticks")
	view.queue_free()
	await get_tree().process_frame

func test_scene_smoke_main_scene_initializes() -> void:
	var original_locale := TranslationServer.get_locale()
	var settings_path := "user://classic_isometric_rpg_settings.cfg"
	var had_settings := FileAccess.file_exists(settings_path)
	var previous_settings := ""
	if had_settings:
		var previous_file := FileAccess.open(settings_path, FileAccess.READ)
		if previous_file != null:
			previous_settings = previous_file.get_as_text()
			previous_file.close()
	var test_settings := ConfigFile.new()
	test_settings.set_value("display", "locale", "en")
	test_settings.set_value("display", "camera_zoom", 0.82)
	test_settings.set_value("display", "simulation_speed", 1.0)
	assert_eq(test_settings.save(settings_path), OK, "test uses a known local display-settings baseline")
	TranslationServer.set_locale("en")
	var scene := load("res://scenes/main.tscn") as PackedScene
	assert_not_null(scene, "main scene is loadable")
	if scene == null:
		return
	var main := scene.instantiate()
	assert_not_null(main)
	get_tree().root.add_child(main)
	await get_tree().process_frame
	assert_not_null(main.get("mission_state"), "main scene initializes mission state")
	assert_not_null(main.get("mission_view"), "main scene creates mission view")
	var mission_selector: OptionButton = main.get("mission_selector") as OptionButton
	assert_not_null(mission_selector, "HUD creates a mission selector")
	var briefing: Variant = main.get("mission_briefing_screen")
	assert_not_null(briefing, "main scene creates the mission briefing screen")
	assert_true(briefing.visible, "a fresh mission opens on its briefing before simulation starts")
	assert_eq(briefing.briefing_title_label.text, "MISSION BRIEFING", "briefing heading is localized")
	assert_true(briefing.description_label.text.contains("Ashfang"), "briefing summary comes from the initial quest dialogue")
	assert_eq(briefing.objective_labels.size(), 2, "briefing lists every objective stage from the mission fixture")
	assert_true(briefing.objective_labels[0].text.contains("Tamsin"), "first objective resolves the NPC from the fixture")
	assert_true(briefing.objective_labels[1].text.contains("Ashfang"), "final objective resolves the enemy from the fixture")
	assert_eq(briefing.map_preview.get_marker_counts(), {"starts": 3, "enemies": 4, "bosses": 1, "npcs": 2, "chests": 0}, "tactical map markers match mission one fixture data")
	assert_eq(briefing.chest_count_label.text, "Chests in this mission: 0", "preview reports absent chest data instead of inventing locations")
	briefing.call("_apply_responsive_layout", Vector2(390, 844))
	assert_gte(briefing.mission_title_label.get_theme_font_size("font_size"), 28, "portrait briefing title uses a readable phone size")
	assert_gte(briefing.description_label.get_theme_font_size("font_size"), 19, "portrait briefing body text is enlarged")
	assert_gte(briefing.objective_labels[0].get_theme_font_size("font_size"), 18, "portrait objectives use a readable size")
	briefing.call("_apply_responsive_layout", Vector2(1280, 720))
	main.call("_close_briefing")
	assert_false(briefing.visible, "Back closes the briefing without starting combat")
	main.call("_open_briefing")
	assert_true(briefing.visible, "the pre-start HUD action reopens the briefing")
	assert_eq(mission_selector.item_count, 8, "mission selector offers the demo and seven adapted campaign scenarios")
	assert_eq(mission_selector.get_item_metadata(0), "green_march_01", "the demo remains the first mission")
	assert_eq(mission_selector.get_item_metadata(1), "last_lantern_02", "The Last Lantern is available as mission two")
	assert_eq(mission_selector.get_item_metadata(2), "riverwatch_03", "The Two Crossings is available as mission three")
	assert_eq(mission_selector.get_item_metadata(3), "stonegate_04", "The Stonegate Assault follows the existing third mission")
	assert_eq(mission_selector.get_item_metadata(4), "three_spans_05", "Three Spans is available as mission five")
	assert_eq(mission_selector.get_item_metadata(5), "reedbed_06", "Whispers in the Reedbed is available as mission six")
	assert_eq(mission_selector.get_item_metadata(6), "hollow_watch_07", "Watchers of the Hollow is available as mission seven")
	assert_eq(mission_selector.get_item_metadata(7), "cinderward_08", "The Cinderward Spire is available as mission eight")
	main.call("_on_mission_selected", 1)
	assert_eq(main.get("pending_mission_id"), "last_lantern_02", "choosing another mission opens a pending confirmation")
	assert_eq(main.get("mission_switch_dialog").dialog_text, tr("ui.mission_switch_confirm") % ["The Last Lantern"], "confirmation names the selected scenario and warns about unsaved progress")
	main.call("_cancel_mission_switch")
	main.get("mission_switch_dialog").hide()
	assert_eq(main.get("pending_mission_id"), "", "cancel clears the pending mission change")
	assert_eq(mission_selector.get_selected_id(), 0, "cancel restores the current mission in the selector")
	assert_eq(main.call("_mission_save_path", "green_march_01"), "user://classic_isometric_rpg_save.json", "the demo keeps its existing save path")
	assert_ne(main.call("_mission_save_path", "last_lantern_02"), main.call("_mission_save_path", "green_march_01"), "each scenario has an isolated save file")
	assert_not_null(main.get_node_or_null("Camera2D"), "main scene creates camera")
	assert_eq(main.get("mission_panel").theme_type_variation, &"WindowPanel", "HUD uses the textured RPG window frame")
	assert_true(main.get("mission_panel").theme.get_stylebox("panel", "WindowPanel") is StyleBoxTexture, "the RPG window frame resolves to its pixel texture")
	assert_eq(main.get("mission_panel").theme.default_font, ThemeDB.fallback_font, "the theme keeps a Cyrillic-capable engine font")
	assert_eq(main.get("help_label").theme_type_variation, &"Ink", "help text uses the parchment ink style")
	assert_eq(main.get("status_label").theme_type_variation, &"Ink", "live feedback uses the parchment ink style")
	assert_eq(main.get("event_log_label").theme_type_variation, &"Ink", "the event log uses the parchment ink style")
	assert_not_null(main.get("spark_button").icon, "the magic action uses a licensed icon")
	assert_not_null(main.get("frost_button").icon, "the Frost Nova action uses a licensed icon")
	var private_ui: Variant = main.get("private_classic_ui")
	assert_not_null(private_ui, "private local reference UI is attached with a fallback")
	assert_not_null(private_ui.menu_overlay, "the original-style pause menu remains available without its optional artwork")
	assert_eq(private_ui.menu_title_label.text, "Menu", "pause menu uses the English localization")
	assert_eq(private_ui.continue_button.text, "Continue game", "pause menu exposes a working continue action")
	var menu_entry: Button = main.get("menu_button") as Button
	assert_eq(menu_entry.text, "≡", "the compact menu entry replaces the permanent language toggle")
	assert_eq(menu_entry.tooltip_text, "Menu", "the menu entry remains identified for mouse and assistive input")
	assert_true(menu_entry.visible, "the compact menu entry is available before mission start")
	var menu_surface: StyleBox = menu_entry.get_theme_stylebox("normal")
	assert_true(menu_surface is StyleBoxFlat, "the compact menu entry uses a defined high-contrast surface")
	if menu_surface is StyleBoxFlat:
		assert_eq((menu_surface as StyleBoxFlat).bg_color, Color8(242, 222, 178, 255), "the menu surface remains warm and clearly visible")
	var camera: Camera2D = main.get("camera")
	assert_eq(camera.zoom, Vector2(0.82, 0.82), "opening camera uses uniform scaling for the direct square-grid view")
	main.call("_on_camera_zoom_requested", 1.1, Vector2(640, 356))
	assert_true(is_equal_approx(camera.zoom.y, camera.zoom.x), "camera zoom stays uniform on both axes")
	main.call("_reset_camera_to_overview")
	assert_eq(camera.zoom, Vector2(0.82, 0.82), "overview reset restores the square-grid starting camera framing")
	var selected_hero = main.get("mission_state").units_by_id["hero_lyra"]
	assert_eq(main.get("health_bar").value, float(selected_hero.hp), "the selected-unit health bar reflects current HP")
	assert_eq(main.get("health_bar").max_value, float(selected_hero.max_hp), "the health bar scales to the selected hero's maximum HP")
	assert_true(main.get("health_bar").get_theme_stylebox("fill") is StyleBoxTexture, "the health meter uses the licensed pixel bar art")
	var party_row: HBoxContainer = main.get("party_row") as HBoxContainer
	var party_buttons: Dictionary = main.get("party_buttons")
	var party_panel: PanelContainer = main.get("party_panel") as PanelContainer
	assert_eq(party_row.get_child_count(), 3, "the mission party status strip has one card per hero")
	assert_true(party_buttons.has("hero_lyra") and party_buttons.has("hero_bram") and party_buttons.has("hero_nyx"), "the strip exposes every playable hero for quick selection")
	assert_true(party_panel.visible, "the compact portrait panel is a separate persistent HUD element")
	assert_eq(party_panel.position, Vector2(12, 12), "the party panel stays in the upper-left corner")
	assert_not_null(party_buttons["hero_lyra"].get_node_or_null("PortraitArt"), "each square touch target contains a visible hero illustration")
	party_buttons["hero_bram"].pressed.emit()
	assert_eq(main.get("mission_view").selected_unit_id, "hero_bram", "tapping a party card selects that hero")
	assert_true(main.get("mission_view").selected_unit_ids.has("hero_lyra") and main.get("mission_view").selected_unit_ids.has("hero_bram"), "tapping another portrait adds that hero without clearing the active party")
	assert_true(main.get("mission_view").markers_by_id["hero_lyra"].get_node("SelectionRing").visible, "the original active hero keeps a map ring")
	assert_true(main.get("mission_view").markers_by_id["hero_bram"].get_node("SelectionRing").visible, "the newly active hero also receives a map ring")
	party_buttons["hero_bram"].pressed.emit()
	assert_false(main.get("mission_view").selected_unit_ids.has("hero_bram"), "tapping an active portrait a second time deactivates it")
	assert_false(main.get("mission_view").markers_by_id["hero_bram"].get_node("SelectionRing").visible, "deactivated heroes lose their map ring")
	main.get("party_select_all_button").pressed.emit()
	assert_eq(main.get("mission_view").selected_unit_ids.size(), 3, "All activates every living party member")
	for hero_id in ["hero_lyra", "hero_bram", "hero_nyx"]:
		assert_true(main.get("mission_view").markers_by_id[hero_id].get_node("SelectionRing").visible, "%s shows its active map ring" % hero_id)
	main.get("party_select_all_button").pressed.emit()
	assert_true(main.get("mission_view").selected_unit_ids.is_empty(), "All toggles off when the full party is already active")
	for hero_id in ["hero_lyra", "hero_bram", "hero_nyx"]:
		assert_false(main.get("mission_view").markers_by_id[hero_id].get_node("SelectionRing").visible, "%s loses its map ring when cleared" % hero_id)
	main.get("mission_view").select_unit("hero_nyx")
	main.get("party_inspect_button").pressed.emit()
	assert_true(private_ui.pages["equipment"].visible, "the separate Inspect action opens the existing equipment page")
	assert_eq(private_ui.selected_owner_id, "hero_nyx", "equipment opens for the hero whose portrait has focus")
	main.call("_toggle_menu")
	main.get("mission_view").select_unit("hero_lyra")
	main.call("_on_feedback_changed", "ui.mission_ready", [])
	assert_eq(main.get("party_health_bars")["hero_bram"].max_value, float(main.get("mission_state").units_by_id["hero_bram"].max_hp), "each party card scales health to its own hero")
	assert_eq(main.get("party_resource_bars")["hero_nyx"].value, float(main.get("mission_state").units_by_id["hero_nyx"].resource_points), "each party card shows current magic resource")
	main.get("focus_button").pressed.emit()
	assert_eq(camera.position, GridMathScript.cell_to_local(selected_hero.cell), "touch focus button centers the selected hero")
	main.call("_reset_camera_to_overview")
	assert_false(main.get("is_simulation_running"), "the game starts paused so the player can prepare")
	assert_false(main.get("has_started"), "opening the briefing does not mark the mission as running")
	assert_true(briefing.visible, "the briefing stays open until the player starts or backs out")
	main.call("_toggle_simulation")
	assert_false(main.get("has_started"), "the HUD start action does not bypass the briefing")
	assert_true(briefing.visible, "the HUD start action keeps the briefing available until its Begin button is pressed")
	assert_eq(main.get("status_record").get("key", ""), "ui.mission_ready", "the start instruction remains visible in the status line")
	var startup_instruction_in_event_log := false
	for event_record in main.get("event_messages"):
		if str(event_record.get("key", "")) == "ui.mission_ready":
			startup_instruction_in_event_log = true
	assert_false(startup_instruction_in_event_log, "the start instruction is not duplicated in the event log")
	menu_entry.pressed.emit()
	assert_true(private_ui.is_menu_open(), "the compact menu entry opens the full pause/settings menu")
	private_ui.settings_button.pressed.emit()
	assert_true(private_ui.pages["settings"].visible, "language and display options are inside the settings page")
	private_ui.settings_locale_button.pressed.emit()
	assert_eq(TranslationServer.get_locale(), "ru", "locale switch selects Russian in place")
	assert_eq(briefing.briefing_title_label.text, "ПОДГОТОВКА К МИССИИ", "briefing heading follows the selected locale")
	assert_true(briefing.description_label.text.contains("Пепельный клык"), "briefing description relocalizes without reloading")
	assert_true(briefing.objective_labels[1].text.contains("Пепельный клык"), "fixture-derived objectives relocalize without reloading")
	assert_eq(main.get("party_heading").text, "Отряд", "the party strip heading follows the selected locale")
	assert_eq(main.get("quest_title_label").text, "Зелёный поход", "quest title updates without reloading")
	assert_eq(private_ui.menu_title_label.text, "Меню", "the private menu title relocalizes to Russian")
	assert_eq(private_ui.continue_button.text, "Продолжить игру", "menu actions relocalize to Russian")
	assert_eq(private_ui.page_back_buttons["trade"].text, "Назад", "gameplay-page Back buttons relocalize to Russian")
	private_ui.settings_speed_slider.set_value_no_signal(1.5)
	private_ui.settings_speed_slider.value_changed.emit(1.5)
	assert_true(is_equal_approx(float(main.get("settings_simulation_speed")), 1.5), "the in-menu speed slider updates the live simulation setting")
	assert_true(private_ui.settings_speed_label.text.contains("Скорость игры: 1.5×"), "the speed control is readable in Russian")
	assert_true(private_ui.settings_note_label.text.contains("скорость игры"), "the Russian settings note includes the saved simulation speed")
	var language_settings := ConfigFile.new()
	assert_eq(language_settings.load(settings_path), OK, "language preference is saved locally")
	assert_eq(language_settings.get_value("display", "locale", ""), "ru", "local settings store the chosen Russian locale")
	assert_true(is_equal_approx(float(language_settings.get_value("display", "simulation_speed", 0.0)), 1.5), "local settings store the chosen simulation speed")
	main.call("_on_simulation_event", {"type": "ability_hit", "message_key": "event.ability_hit", "actor_id": "hero_lyra", "target_id": "enemy_ashfang", "damage": 18, "hp": 36, "max_hp": 54})
	assert_true(main.get("status_label").text.contains("Пепельный клык"), "combat event renders the localized enemy name")
	private_ui.settings_locale_button.pressed.emit()
	assert_eq(TranslationServer.get_locale(), "en", "locale switch returns to English")
	assert_eq(briefing.briefing_title_label.text, "MISSION BRIEFING", "briefing returns to English in place")
	assert_eq(private_ui.menu_title_label.text, "Menu", "private menu switches back to English")
	assert_true(private_ui.settings_note_label.text.contains("simulation speed"), "the English settings note includes the saved simulation speed")
	assert_true(main.get("status_label").text.contains("Ashfang"), "existing combat event relocalizes its actor names")
	assert_false(main.get("status_label").text.contains("Пепельный клык"), "old language does not persist in formatted combat event")
	private_ui.page_back_buttons["settings"].pressed.emit()
	private_ui.continue_button.pressed.emit()
	assert_false(private_ui.is_menu_open(), "Continue exits the settings menu after edits")
	TranslationServer.set_locale(original_locale)
	main.call("_refresh_localized_ui")
	main.call("_set_simulation_speed", 1.0)
	main.call("_set_camera_zoom", 0.96)
	var zoom_settings := ConfigFile.new()
	assert_eq(zoom_settings.load(settings_path), OK, "camera preference is saved locally")
	assert_true(is_equal_approx(float(zoom_settings.get_value("display", "camera_zoom", 0.0)), 0.96), "local settings store the chosen uniform camera zoom")
	main.call("_reset_camera_zoom_setting")
	var spellbook_panel: Control = main.get("spellbook_panel") as Control
	main.call("_apply_responsive_layout", Vector2(1298, 600))
	assert_false(main.get("help_label").visible, "landscape phone HUD hides long help text by default")
	assert_false(main.get("event_log_label").visible, "landscape phone HUD hides the redundant event log by default")
	assert_true(main.get("ability_row").visible, "landscape phone HUD keeps spell controls visible after rotation")
	assert_true(main.get("main_action_row").visible, "landscape phone HUD keeps movement and interaction buttons visible")
	assert_false(main.get("portrait_hud_button").visible, "portrait HUD toggle stays hidden in landscape")
	assert_false(main.get("save_row").visible, "landscape phone HUD hides secondary save controls to preserve map space")
	assert_true(party_row.visible, "compact landscape HUD keeps the party portraits available")
	assert_true(party_panel.visible, "compact landscape keeps the party panel visible")
	assert_eq(main.get("mission_panel").custom_minimum_size.x, 355.0, "landscape phone panel uses a compact width")
	assert_gt(main.get("mission_panel").position.x, party_panel.position.x, "landscape mission controls sit beside, not over, the party panel")
	assert_lt(main.get("mission_panel").get_combined_minimum_size().y, 460.0, "compact landscape HUD gives more vertical room back to the map")
	assert_gte(spellbook_panel.position.y, 8.0, "landscape spellbook stays below the safe top inset")
	assert_lte(spellbook_panel.position.x + spellbook_panel.size.x, 1298.0, "landscape spellbook stays inside the right edge")
	assert_lte(spellbook_panel.position.y + spellbook_panel.size.y, 600.0, "landscape spellbook stays inside the bottom edge")
	assert_gte(menu_entry.position.x, party_panel.position.x + party_panel.size.x, "landscape menu entry sits clear of party touch targets")
	assert_lte(menu_entry.position.x + menu_entry.size.x, spellbook_panel.position.x, "landscape menu entry stays clear of the spellbook")
	assert_eq(menu_entry.size, Vector2(48, 48), "the compact menu entry keeps a touch-friendly target")
	main.call("_apply_responsive_layout", Vector2(390, 844))
	main.call("_apply_responsive_layout", Vector2(844, 390))
	await get_tree().process_frame
	assert_false(party_panel.get_global_rect().intersects(spellbook_panel.get_global_rect()), "phone landscape keeps party portraits and spellbook in separate corners")
	assert_false(menu_entry.get_global_rect().intersects(party_panel.get_global_rect()), "phone landscape menu button avoids the party touch targets")
	assert_false(menu_entry.get_global_rect().intersects(spellbook_panel.get_global_rect()), "phone landscape menu button avoids the spellbook")
	assert_gte(main.get("party_select_all_button").custom_minimum_size.y, 44.0, "Select All remains a 44 px touch target on phone landscape")
	assert_gte(main.get("party_inspect_button").custom_minimum_size.y, 44.0, "Inspect remains a 44 px touch target on phone landscape")
	assert_gte(menu_entry.size.x, 44.0, "phone landscape menu entry remains at least 44 px wide")
	assert_gte(menu_entry.size.y, 44.0, "phone landscape menu entry remains at least 44 px high")
	for hero_button_value in party_buttons.values():
		var phone_hero_button := hero_button_value as Button
		assert_gte(phone_hero_button.size.x, 44.0, "every phone-landscape hero portrait is at least 44 px wide")
		assert_gte(phone_hero_button.size.y, 44.0, "every phone-landscape hero portrait is at least 44 px high")
	var landscape_camera: Camera2D = main.get("camera") as Camera2D
	var landscape_mission_view: Node2D = main.get("mission_view") as Node2D
	var landscape_bounds: Rect2 = main.call("_battlefield_world_bounds")
	var landscape_map_center_x := 844.0 * 0.5 + (landscape_bounds.get_center().x + landscape_mission_view.position.x - landscape_camera.position.x) * landscape_camera.zoom.x
	assert_true(absf(landscape_map_center_x - 422.0) < 1.0, "phone-landscape battlefield is centered instead of leaving a fixed left gutter")
	main.call("_apply_responsive_layout", Vector2(390, 844))
	await get_tree().process_frame
	assert_true(main.get("portrait_hud_button").visible, "portrait phone HUD exposes a details toggle")
	assert_false(main.get("help_label").visible, "portrait phone HUD starts compact without long help text")
	assert_false(main.get("event_log_label").visible, "portrait phone HUD starts compact without the event log")
	assert_true(main.get("ability_row").visible, "portrait HUD keeps spell buttons available")
	assert_true(main.get("main_action_row").visible, "portrait HUD keeps Spark, Talk, and Hero controls available")
	assert_true(main.get("start_pause_button").visible, "portrait HUD keeps Start/Pause reachable")
	assert_false(main.get("save_row").visible, "portrait HUD hides secondary save controls until expanded")
	assert_true(party_row.visible, "compact portrait HUD keeps all party portraits touch-accessible")
	assert_eq(party_panel.position, Vector2(12.0, 12.0), "the party portraits remain at the top-left in portrait orientation")
	assert_gte(spellbook_panel.position.x, 8.0, "portrait spellbook stays inside the left edge")
	assert_gte(spellbook_panel.position.y, 8.0, "portrait spellbook stays below the safe top inset")
	assert_lte(spellbook_panel.position.x + spellbook_panel.size.x, 390.0, "portrait spellbook stays inside the right edge")
	assert_lte(spellbook_panel.position.y + spellbook_panel.size.y, 844.0, "portrait spellbook stays inside the bottom edge")
	assert_false(party_panel.get_global_rect().intersects(spellbook_panel.get_global_rect()), "narrow portrait stacks the spellbook below rather than overlapping the party portraits")
	assert_false(menu_entry.get_global_rect().intersects(party_panel.get_global_rect()), "portrait menu button stays clear of the party portraits")
	assert_false(menu_entry.get_global_rect().intersects(spellbook_panel.get_global_rect()), "portrait menu button stays clear of the stacked spellbook")
	assert_eq(menu_entry.position.y, 12.0, "narrow portrait keeps the menu in the upper-right corner")
	assert_lte(menu_entry.position.x + menu_entry.size.x, 390.0, "portrait menu entry stays inside the right edge")
	assert_lt(main.get("mission_panel").get_combined_minimum_size().y, 420.0, "compact portrait HUD leaves most of the map visible")
	assert_eq(main.get("mission_panel").custom_minimum_size.x, 354.0, "portrait phone panel stays within the 390 px viewport")
	assert_gte(main.get("mission_panel").position.y, 8.0, "portrait HUD docks above the viewport bottom margin")
	assert_lte(main.get("mission_panel").position.y + main.get("mission_panel").get_combined_minimum_size().y, 844.0, "portrait HUD remains inside the viewport")
	main.call("_apply_responsive_layout", Vector2(600, 1298))
	var portrait_camera: Camera2D = main.get("camera") as Camera2D
	var portrait_mission: Variant = main.get("mission_state")
	var portrait_view: Node2D = main.get("mission_view") as Node2D
	var portrait_bounds: Rect2 = main.call("_battlefield_world_bounds")
	var portrait_map_height := portrait_bounds.size.y
	var portrait_map_width := portrait_bounds.size.x
	var portrait_map_center := portrait_bounds.get_center()
	var rendered_map_center_x := 600.0 * 0.5 + (portrait_map_center.x + portrait_view.position.x - portrait_camera.position.x) * portrait_camera.zoom.x
	var rendered_map_center_y := 1298.0 * 0.5 + (portrait_map_center.y + portrait_view.position.y - portrait_camera.position.y) * portrait_camera.zoom.y
	var portrait_safe_top := maxf(party_panel.position.y + party_panel.size.y, spellbook_panel.position.y + spellbook_panel.size.y) + 16.0
	var portrait_safe_bottom: float = main.get("mission_panel").position.y - 16.0
	var active_private_world: Variant = main.get("private_original_world")
	if active_private_world != null and active_private_world.is_available():
		var private_world_texture: Texture2D = active_private_world.get_world_texture()
		assert_eq(portrait_bounds.size, private_world_texture.get_size(), "private-world camera bounds use the rendered map texture extent")
	var saved_private_world: Variant = main.get("private_original_world")
	main.set("private_original_world", null)
	var synthetic_bounds: Rect2 = main.call("_battlefield_world_bounds")
	assert_eq(synthetic_bounds.size, Vector2(float(portrait_mission.width) * float(GridMathScript.TILE_SIZE.x), float(portrait_mission.height) * float(GridMathScript.TILE_SIZE.y)), "synthetic map bounds fall back to the stable grid extent")
	main.set("private_original_world", saved_private_world)
	assert_true(absf(rendered_map_center_x - 600.0 * 0.5) < 1.0, "portrait battlefield is horizontally centered beneath the top controls")
	assert_true(absf(rendered_map_center_y - (portrait_safe_top + portrait_safe_bottom) * 0.5) < 1.0, "portrait battlefield uses the free vertical space between the party/spellbook and the action HUD")
	assert_true(is_equal_approx(portrait_camera.zoom.y, (portrait_safe_bottom - portrait_safe_top) / portrait_map_height), "390×844 portrait uses the full safe corridor without an extra world-space gutter")
	var portrait_map_left_x := 600.0 * 0.5 + (portrait_view.position.x - portrait_camera.position.x) * portrait_camera.zoom.x
	var portrait_map_right_x := 600.0 * 0.5 + (portrait_map_width + portrait_view.position.x - portrait_camera.position.x) * portrait_camera.zoom.x
	assert_lte(portrait_map_left_x, 0.0, "portrait map fills the left screen edge instead of leaving an unused gutter")
	assert_gte(portrait_map_right_x, 600.0, "portrait map fills the right screen edge instead of leaving an unused gutter")
	var portrait_map_top_y := 1298.0 * 0.5 + (portrait_view.position.y - portrait_camera.position.y) * portrait_camera.zoom.y
	var portrait_map_bottom_y := 1298.0 * 0.5 + (portrait_map_height + portrait_view.position.y - portrait_camera.position.y) * portrait_camera.zoom.y
	assert_gte(portrait_map_top_y, portrait_safe_top - 0.1, "portrait battlefield clears the top touch panels")
	assert_lte(portrait_map_bottom_y, portrait_safe_bottom + 0.1, "portrait battlefield clears the bottom action panel")
	assert_true(is_equal_approx(portrait_camera.zoom.x, portrait_camera.zoom.y), "portrait fit keeps square map cells undistorted")
	var input_router_script: Script = load("res://input/input_router.gd") as Script
	var touch_router: Node = input_router_script.new()
	get_tree().root.add_child(touch_router)
	var routed_world_positions: Array[Vector2] = []
	touch_router.world_tapped.connect(func(world_position: Vector2): routed_world_positions.append(world_position))
	var edge_near_cell := Vector2i(4, 12)
	var touch_screen_position: Vector2 = get_viewport().get_canvas_transform() * portrait_view.to_global(GridMathScript.cell_to_local(edge_near_cell))
	var touch_gestures: Array[Dictionary] = [{"type": "tap", "position": touch_screen_position}]
	touch_router.call("_handle_gestures", touch_gestures)
	assert_eq(routed_world_positions.size(), 1, "a portrait map tap still reaches the world input router")
	if not routed_world_positions.is_empty():
		assert_eq(GridMathScript.local_to_cell(portrait_view.to_local(routed_world_positions[0])), edge_near_cell, "camera zoom and framing preserve tap-to-cell targeting near the viewport edge")
	touch_router.queue_free()
	main.call("_apply_responsive_layout", Vector2(600, 1066))
	var tall_portrait_bounds: Rect2 = main.call("_battlefield_world_bounds")
	var tall_portrait_safe_top := maxf(party_panel.position.y + party_panel.size.y, spellbook_panel.position.y + spellbook_panel.size.y) + 16.0
	var tall_portrait_safe_bottom: float = main.get("mission_panel").position.y - 16.0
	var tall_portrait_map_top := 1066.0 * 0.5 + (tall_portrait_bounds.position.y + portrait_view.position.y - portrait_camera.position.y) * portrait_camera.zoom.y
	var tall_portrait_map_bottom := 1066.0 * 0.5 + (tall_portrait_bounds.position.y + tall_portrait_bounds.size.y + portrait_view.position.y - portrait_camera.position.y) * portrait_camera.zoom.y
	# Camera/layout calculations can differ by a few millionths of a logical pixel.
	assert_gte(tall_portrait_map_top, tall_portrait_safe_top - 0.01, "720×1280 portrait logical viewport keeps the top map edge below touch HUD")
	assert_lte(tall_portrait_map_bottom, tall_portrait_safe_bottom + 0.01, "720×1280 portrait logical viewport keeps the bottom map edge above action HUD")
	assert_true(is_equal_approx(portrait_camera.zoom.y, (tall_portrait_safe_bottom - tall_portrait_safe_top) / tall_portrait_bounds.size.y), "720×1280 portrait fits the rendered map to the available safe height")
	main.call("_apply_responsive_layout", Vector2(1280, 720))
	assert_eq(portrait_camera.zoom, Vector2(float(main.get("settings_camera_zoom")), float(main.get("settings_camera_zoom"))), "landscape layout restores the saved zoom without portrait composition changes")
	main.call("_apply_responsive_layout", Vector2(1024, 768))
	await get_tree().process_frame
	assert_false(private_ui.is_phone_layout, "1024×768 tablet uses the tablet/desktop layout instead of phone stacking")
	assert_false(party_panel.get_global_rect().intersects(spellbook_panel.get_global_rect()), "tablet party and spellbook stay separated")
	assert_lte(spellbook_panel.position.x + spellbook_panel.size.x, 1024.0, "tablet spellbook remains inside the right edge")
	assert_lte(spellbook_panel.position.y + spellbook_panel.size.y, 768.0, "tablet spellbook remains inside the bottom edge")
	main.call("_apply_responsive_layout", Vector2(1280, 800))
	await get_tree().process_frame
	assert_false(party_panel.get_global_rect().intersects(spellbook_panel.get_global_rect()), "1280×800 landscape keeps HUD corners independent")
	assert_lte(spellbook_panel.position.x + spellbook_panel.size.x, 1280.0, "1280×800 spellbook remains inside the viewport")
	assert_lte(spellbook_panel.position.y + spellbook_panel.size.y, 800.0, "1280×800 spellbook remains inside the viewport height")
	main.call("_apply_responsive_layout", Vector2(1280, 720))
	main.call("_apply_responsive_layout", Vector2(390, 844))
	main.get("portrait_hud_button").pressed.emit()
	main.call("_apply_responsive_layout", Vector2(390, 844))
	assert_true(main.get("portrait_hud_expanded"), "portrait details toggle expands the secondary controls")
	assert_true(main.get("help_label").visible, "expanded portrait HUD restores the help text")
	assert_false(main.get("event_log_label").visible, "portrait HUD keeps only the latest status instead of a duplicate event log")
	assert_true(main.get("save_row").visible, "expanded portrait HUD restores save and load controls")
	assert_true(party_row.visible, "expanded portrait HUD keeps touch access to the full party")
	assert_lte(main.get("mission_panel").position.y + main.get("mission_panel").get_combined_minimum_size().y, 844.0, "expanded portrait HUD with the party strip stays inside the phone viewport")
	assert_true(main.get("main_action_row").visible and main.get("ability_row").visible, "expansion preserves essential action and magic buttons")
	main.get("portrait_hud_button").pressed.emit()
	main.call("_apply_responsive_layout", Vector2(390, 844))
	assert_false(main.get("portrait_hud_expanded"), "portrait details toggle collapses back to the map-first HUD")
	assert_false(main.get("help_label").visible, "re-collapsing hides secondary portrait details")
	main.call("_apply_responsive_layout", Vector2(1280, 713))
	await get_tree().process_frame
	assert_true(party_row.visible, "short desktop HUD keeps the party strip available")
	assert_false(main.get("help_label").visible, "short landscape hides long instructions to free map space")
	assert_false(main.get("event_log_label").visible, "short desktop HUD hides the secondary event log")
	assert_false(main.get("save_row").visible, "short landscape hides secondary save controls")
	assert_false(main.get("private_map_button").visible, "short desktop HUD hides the secondary local map switch")
	assert_lte(main.get("mission_panel").position.y + main.get("mission_panel").get_combined_minimum_size().y, 713.0, "short desktop HUD keeps the party and essential controls inside the viewport")
	assert_lt(main.get("mission_panel").get_combined_minimum_size().y, 460.0, "short landscape HUD uses less map area than the expanded layout")
	assert_gte(spellbook_panel.position.x, 8.0, "landscape spellbook keeps a safe left inset")
	assert_gte(spellbook_panel.position.y, 8.0, "landscape spellbook keeps a safe top inset")
	assert_lte(spellbook_panel.position.x + spellbook_panel.size.x, 1280.0, "landscape spellbook fits horizontally")
	assert_lte(spellbook_panel.position.y + spellbook_panel.size.y, 713.0, "landscape spellbook fits vertically")
	assert_true(private_ui.original_ui_dock.visible, "wide desktop layout shows the optional inventory and spellbook strips")
	assert_eq(private_ui.inventory_dock_button.visible, private_ui.original_inventory_texture != null, "the inventory interaction is hidden without the private texture")
	assert_eq(private_ui.inventory_summary_label.visible, private_ui.original_inventory_texture != null, "the inventory summary is hidden without the private texture")
	assert_eq(private_ui.spellbook_summary_label.visible, private_ui.original_spellbook_texture != null, "the spell summary is hidden without the private texture")
	if private_ui.original_inventory_texture != null:
		briefing.start_button.pressed.emit()
		private_ui.inventory_dock_button.pressed.emit()
		assert_true(private_ui.is_menu_open(), "clicking the private inventory opens the menu")
		assert_true(private_ui.pages["equipment"].visible, "clicking the private inventory opens equipment")
		assert_false(main.get("is_simulation_running"), "opening equipment from the dock pauses the game")
		main.call("_toggle_menu")
		assert_true(main.get("is_simulation_running"), "closing equipment resumes the previously running game")
		main.call("_toggle_simulation")
	var view: Variant = main.get("mission_view")
	var feedback_keys: Array[String] = []
	view.feedback_changed.connect(func(key: String, _args: Array): feedback_keys.append(key))
	var simulation = main.get("simulation")
	view.selected_unit_id = ""
	view.selected_unit_ids.clear()
	simulation.set_active_party([])
	view.call("_handle_world_click", GridMathScript.cell_to_local(Vector2i(0, 0)))
	assert_true(feedback_keys.has("ui.select_hero_first"), "open-cell tap without a selected hero produces feedback")
	view.select_unit("hero_lyra")
	await get_tree().process_frame
	var populated_lightning_button: Button = (main.get("spellbook_grid") as GridContainer).get_node_or_null("Spell_lightning") as Button
	assert_true(populated_lightning_button != null and populated_lightning_button.is_visible_in_tree() and spellbook_panel.get_global_rect().encloses(populated_lightning_button.get_global_rect()), "selecting a hero relayouts the newly populated Lightning spellbook without a later viewport resize")
	assert_eq(view.markers_by_id["hero_lyra"].get_node("SelectionRing").polygon.size(), 24, "selected hero uses a circular overhead selection ring")
	var private_world: Variant = view.get("private_original_world")
	if private_world != null and private_world.is_available():
		var visual_test_mission = main.get("mission_state")
		var visual_test_offsets: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]
		for walking_actor_id in ["npc_tamsin", "enemy_ashfang"]:
			var phase_count: int = private_world.walk_phase_count(walking_actor_id)
			assert_gt(phase_count, 0, "%s exposes extracted walk phases" % walking_actor_id)
			var walking_actor = visual_test_mission.units_by_id.get(walking_actor_id)
			var walking_sprite: Sprite2D = view.original_sprites_by_id.get(walking_actor_id) as Sprite2D
			if phase_count <= 0 or walking_actor == null or walking_sprite == null:
				continue
			var visual_start_cell: Vector2i = walking_actor.cell
			var visual_target_cell := visual_start_cell
			var found_visual_target := false
			for offset in visual_test_offsets:
				var candidate_cell: Vector2i = visual_start_cell + offset
				if visual_test_mission.grid.is_walkable(candidate_cell, walking_actor_id):
					visual_target_cell = candidate_cell
					found_visual_target = true
					break
			assert_true(found_visual_target, "%s has a walkable adjacent test cell" % walking_actor_id)
			if not found_visual_target:
				continue
			var grid_move_succeeded: bool = visual_test_mission.grid.move_unit(walking_actor_id, visual_start_cell, visual_target_cell)
			assert_true(grid_move_succeeded, "%s test movement keeps grid occupancy coherent" % walking_actor_id)
			if not grid_move_succeeded:
				continue
			walking_actor.cell = visual_target_cell
			var visual_step_duration := float(TacticalSimulationScript.ACTION_INTERVAL_TICKS) / TacticalSimulationScript.TICK_RATE
			view.sync_view(0.0, true)
			view.sync_view(visual_step_duration * 0.5, true)
			assert_true(bool(view.actor_walking_by_id.get(walking_actor_id, false)), "%s walks while its marker is interpolating" % walking_actor_id)
			assert_eq(float(view.movement_progress_by_id.get(walking_actor_id, 0.0)), 0.5, "%s movement has halfway visual progress" % walking_actor_id)
			assert_eq(view.markers_by_id[walking_actor_id].position, GridMathScript.cell_to_local(visual_start_cell).lerp(GridMathScript.cell_to_local(visual_target_cell), 0.5), "%s marker interpolates between cells" % walking_actor_id)
			var direction: int = int(view.actor_directions_by_id.get(walking_actor_id, 8))
			var phase := mini(floori(0.5 * float(phase_count)), phase_count - 1)
			var expected_frame: Dictionary = private_world.get_actor_walk_frame(walking_actor_id, direction, phase)
			assert_true(expected_frame.get("texture") is Texture2D, "%s has a real texture for its current walk phase" % walking_actor_id)
			assert_eq(walking_sprite.texture, expected_frame.get("texture"), "%s sprite phase matches its visual movement progress" % walking_actor_id)
			view.sync_view(visual_step_duration * 0.5, true)
			assert_eq(view.markers_by_id[walking_actor_id].position, GridMathScript.cell_to_local(visual_target_cell), "%s marker arrives at the canonical grid cell" % walking_actor_id)
			assert_false(bool(view.actor_walking_by_id.get(walking_actor_id, true)), "%s returns to idle when the step interpolation completes" % walking_actor_id)
			var grid_restore_succeeded: bool = visual_test_mission.grid.move_unit(walking_actor_id, visual_target_cell, visual_start_cell)
			assert_true(grid_restore_succeeded, "%s test restores original grid occupancy" % walking_actor_id)
			if grid_restore_succeeded:
				walking_actor.cell = visual_start_cell
			view.sync_view(0.0, false)
	var frost_actor = main.get("mission_state").units_by_id["hero_lyra"]
	var frost_enemy = main.get("mission_state").units_by_id["enemy_ashfang"]
	var actor_cell_before_frost: Vector2i = frost_actor.cell
	var enemy_hp_before_frost: int = frost_enemy.hp
	var tick_before_frost: int = simulation.tick_count
	frost_actor.cell = Vector2i(15, 10)
	view.sync_view()
	main.get("frost_button").pressed.emit()
	assert_true(simulation.queued_commands.is_empty(), "choosing Frost Nova only arms the spell and does not auto-cast")
	assert_eq(str(view.get("selected_ability_id")), "frost_nova", "the selected spell waits for a battlefield target")
	view.call("_handle_world_click", GridMathScript.cell_to_local(Vector2i(15, 11)))
	assert_true(simulation.queued_commands.is_empty(), "an empty AoE tile with no affected enemies is rejected")
	assert_eq(str(view.get("selected_ability_id")), "frost_nova", "an invalid target leaves spell targeting active")
	var aoe_center := Vector2i(16, 10)
	view.call("_handle_world_click", GridMathScript.cell_to_local(aoe_center))
	assert_eq(simulation.queued_commands.size(), 1, "tapping a valid empty AoE center queues Frost Nova")
	assert_eq(str(simulation.queued_commands[0].get("ability_id", "")), "frost_nova", "the command preserves the selected spell ID")
	assert_eq(simulation.queued_commands[0].get("target_cell"), aoe_center, "the command uses the tapped tile as its AoE center")
	main.call("_process", 0.0)
	assert_true(simulation.queued_commands.is_empty(), "a paused frame resolves the queued spell instead of leaving it pending")
	assert_eq(simulation.tick_count, tick_before_frost, "a paused spell cast does not advance the simulation clock")
	assert_lt(frost_enemy.hp, enemy_hp_before_frost, "Frost Nova damages the selected nearby enemy while paused")
	assert_true(view.markers_by_id["enemy_ashfang"].get_node("AbilityHitFlash").visible, "a successful spell briefly outlines its target")
	assert_eq(view.markers_by_id["enemy_ashfang"].get_node("AbilityHitFlash").default_color, Color8(122, 224, 255, 245), "a real Frost Nova cast displays its icy hit color")
	var frost_visual_found: bool = false
	for spell_effect in view.active_spell_effects:
		if str(spell_effect.get("kind", "")) == "frost_nova":
			frost_visual_found = true
	assert_true(frost_visual_found, "the real Frost Nova ability_hit event creates an ice burst")
	main.get("frost_button").pressed.emit()
	assert_eq(str(view.get("selected_ability_id")), "frost_nova", "a spell can be selected again for cancellation testing")
	main.get("spellbook_cancel_button").pressed.emit()
	assert_true(str(view.get("selected_ability_id")).is_empty(), "the spellbook cancel control exits target selection")
	assert_true(simulation.queued_commands.is_empty(), "cancelling a selected spell does not queue a cast")
	var lightning_grid: GridContainer = main.get("spellbook_grid") as GridContainer
	var lightning_button: Button = null
	if lightning_grid != null:
		lightning_button = lightning_grid.get_node_or_null("Spell_lightning") as Button
	assert_true(lightning_button != null, "Lightning appears in the corner spellbook as a selectable spell")
	var lightning_spellbook_panel: PanelContainer = main.get("spellbook_panel") as PanelContainer
	assert_true(lightning_spellbook_panel != null, "the spellbook panel remains available for responsive layout")
	if lightning_button != null:
		main.call("_apply_responsive_layout", Vector2(1280, 720))
		await get_tree().process_frame
		var landscape_panel_rect := lightning_spellbook_panel.get_global_rect()
		var landscape_button_rect := lightning_button.get_global_rect()
		assert_true(lightning_button.is_visible_in_tree(), "Lightning remains visible in the landscape spellbook")
		assert_true(landscape_panel_rect.encloses(landscape_button_rect), "Lightning stays within the spellbook panel in landscape")
		main.call("_apply_responsive_layout", Vector2(720, 1280))
		await get_tree().process_frame
		var portrait_panel_rect := lightning_spellbook_panel.get_global_rect()
		var portrait_button_rect := lightning_button.get_global_rect()
		assert_true(lightning_button.is_visible_in_tree(), "Lightning remains visible in the portrait spellbook")
		assert_true(portrait_panel_rect.encloses(portrait_button_rect), "Lightning stays within the spellbook panel in portrait")
		var lightning_primary_hp_before: int = frost_enemy.hp
		var lightning_chain_enemy = main.get("mission_state").units_by_id["enemy_mossling"]
		var lightning_chain_hp_before: int = lightning_chain_enemy.hp
		lightning_button.pressed.emit()
		assert_true(simulation.queued_commands.is_empty(), "choosing Lightning arms target selection without auto-casting")
		assert_eq(str(view.get("selected_ability_id")), "lightning", "Lightning remains selected until a battlefield target tile is tapped")
		view.call("_handle_world_click", GridMathScript.cell_to_local(frost_enemy.cell))
		assert_eq(simulation.queued_commands.size(), 1, "tapping the hostile tile queues the selected Lightning cast")
		assert_eq(str(simulation.queued_commands[0].get("ability_id", "")), "lightning", "the queued tile action keeps Lightning selected")
		main.call("_process", 0.0)
		assert_true(simulation.queued_commands.is_empty(), "the paused frame resolves the Lightning spell command")
		assert_lt(frost_enemy.hp, lightning_primary_hp_before, "Lightning damages its primary hostile target")
		assert_lt(lightning_chain_enemy.hp, lightning_chain_hp_before, "Lightning damages one nearby hostile with its chain")
		var lightning_primary_visual_found: bool = false
		var lightning_chain_visual_found: bool = false
		for spell_effect in view.active_spell_effects:
			if str(spell_effect.get("kind", "")) == "lightning_primary":
				lightning_primary_visual_found = true
			elif str(spell_effect.get("kind", "")) == "lightning_chain":
				lightning_chain_visual_found = true
		assert_true(lightning_primary_visual_found and lightning_chain_visual_found, "a real cast renders both Lightning arc segments")
	frost_actor.cell = actor_cell_before_frost
	view.sync_view()
	main.call("_on_selection_changed", "hero_lyra")
	main.call("_apply_responsive_layout")
	var initial_tick: int = simulation.tick_count
	main.call("_process", 1.0)
	assert_eq(simulation.tick_count, initial_tick, "paused simulation does not advance")
	if main.get("has_started"):
		main.call("_toggle_simulation")
	else:
		briefing.start_button.pressed.emit()
	assert_true(main.get("has_started"), "Begin action records that the mission has started")
	assert_false(briefing.visible, "Begin action dismisses the pre-mission screen")
	assert_true(main.get("is_simulation_running"), "start button resumes the simulation")
	assert_false(main.get("mission_panel").visible, "the large utility panel disappears once active play begins")
	assert_false(main.get("main_action_row").visible, "Hero and Talk controls are not permanently displayed during combat")
	assert_false(main.get("ability_row").visible, "duplicate spell buttons yield the screen to the corner spellbook")
	assert_true(main.get("party_panel").visible and main.get("spellbook_panel").visible, "party selection and spell targeting stay accessible during combat")
	assert_true(menu_entry.visible, "the small menu entry remains available during combat")
	simulation.accumulator = 0.0
	var speed_test_tick: int = simulation.tick_count
	main.call("_set_simulation_speed", 2.0)
	main.call("_process", 0.12)
	assert_eq(simulation.tick_count, speed_test_tick + 4, "2× speed advances four fixed simulation ticks in 0.12 seconds")
	main.call("_set_simulation_speed", 1.0)
	assert_gt(simulation.tick_count, initial_tick, "the running simulation advances")
	main.call("_toggle_simulation")
	assert_false(main.get("is_simulation_running"), "pause button pauses the simulation")
	menu_entry.pressed.emit()
	assert_false(main.get("menu_content").visible, "opening pause menu collapses mission controls")
	assert_true(private_ui.is_menu_open(), "pause menu overlay opens")
	private_ui.shop_button.pressed.emit()
	assert_true(private_ui.pages["trade"].visible, "pause-menu Shop button opens the functional trade page")
	private_ui.page_back_buttons["trade"].pressed.emit()
	private_ui.settings_button.pressed.emit()
	assert_true(private_ui.pages["settings"].visible, "pause-menu Settings button opens camera, language, and speed controls")
	assert_not_null(private_ui.settings_speed_slider, "the speed slider is only exposed inside the settings page")
	main.call("_apply_responsive_layout", Vector2(390, 844))
	await get_tree().process_frame
	await get_tree().process_frame
	var phone_settings_page: Control = private_ui.pages["settings"] as Control
	assert_lte(phone_settings_page.size.y, 400.0, "portrait phone Settings page fits its content instead of filling the whole display")
	assert_gte(private_ui.settings_speed_slider.custom_minimum_size.y, 44.0, "phone speed slider keeps a touch-sized track")
	assert_gte(private_ui.settings_zoom_slider.custom_minimum_size.y, 44.0, "phone zoom slider keeps a touch-sized track")
	assert_gte(private_ui.page_back_buttons["settings"].custom_minimum_size.y, 44.0, "phone Settings Back button stays touch-sized")
	main.call("_apply_responsive_layout", Vector2(844, 390))
	await get_tree().process_frame
	await get_tree().process_frame
	assert_gte(phone_settings_page.position.x, 0.0, "landscape phone Settings page stays inside the left edge")
	assert_lte(phone_settings_page.position.x + phone_settings_page.size.x, 844.0, "landscape phone Settings page stays inside the right edge")
	assert_gte(phone_settings_page.position.y, 0.0, "landscape phone Settings page stays inside the top edge")
	assert_lte(phone_settings_page.size.y, 366.0, "landscape phone Settings page fits its safe viewport and remains scrollable")
	assert_lte(phone_settings_page.position.y + phone_settings_page.size.y, 390.0, "landscape phone Settings page stays within the screen")
	main.call("_apply_responsive_layout", Vector2(1280, 720))
	await get_tree().process_frame
	private_ui.page_back_buttons["settings"].pressed.emit()
	private_ui.continue_button.pressed.emit()
	assert_false(private_ui.is_menu_open(), "Continue closes the pause menu")
	assert_true(main.get("menu_content").visible, "closing pause menu restores mission controls")
	assert_false(main.get("mission_panel").visible, "closing the menu does not restore the persistent utility panel during play")
	main.call("_toggle_simulation")
	menu_entry.pressed.emit()
	assert_false(main.get("is_simulation_running"), "opening the pause menu pauses a running simulation")
	private_ui.continue_button.pressed.emit()
	assert_true(main.get("is_simulation_running"), "Continue resumes a simulation that was running before the menu opened")
	main.call("_toggle_simulation")
	assert_false(main.get("is_simulation_running"), "the simulation can be paused again after Continue")
	assert_eq(main.call("_next_mission_entry", "green_march_01").get("id", ""), "last_lantern_02", "the next action resolves through the existing campaign catalog")
	assert_eq(main.call("_next_mission_entry", "last_lantern_02").get("id", ""), "riverwatch_03", "the campaign catalog advances to The Two Crossings")
	assert_eq(main.call("_next_mission_entry", "riverwatch_03").get("id", ""), "stonegate_04", "the adapted missions continue the campaign after The Two Crossings")
	var summary: Variant = main.get("mission_summary_screen")
	main.get("mission_state").terminal_state = "victory"
	main.call("_on_simulation_event", {"type": "mission_victory", "message_key": "event.mission_victory"})
	assert_true(summary.visible, "the connected mission victory event opens the summary overlay")
	assert_eq(summary.action_kind, "next", "first mission summary offers the existing next scenario")
	main.call("_close_mission_summary")
	assert_false(summary.visible, "summary dismiss action closes the overlay")
	main.get("start_pause_button").pressed.emit()
	assert_true(summary.visible, "the outcome control reopens the summary after dismissal")
	assert_false(main.get("is_simulation_running"), "a terminal mission cannot be resumed from the HUD")
	main.queue_free()
	await get_tree().process_frame
	if had_settings:
		var restore_file := FileAccess.open(settings_path, FileAccess.WRITE)
		if restore_file != null:
			restore_file.store_string(previous_settings)
			restore_file.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(settings_path))
	TranslationServer.set_locale(original_locale)

func test_mission_summary_uses_fixture_state_and_catalog_for_both_scenarios() -> void:
	var original_locale := TranslationServer.get_locale()
	TranslationServer.set_locale("en")
	for fixture_path in ["res://content/fixtures/mission_01.json", "res://content/fixtures/mission_02.json", "res://content/fixtures/mission_03.json"]:
		var loaded := MissionLoaderScript.load_fixture(fixture_path)
		assert_true(bool(loaded.get("ok", false)), "%s validates for mission summary" % fixture_path)
		if not bool(loaded.get("ok", false)):
			continue
		var mission = MissionStateScript.new()
		var errors: Array[String] = mission.configure(loaded.data)
		assert_true(errors.is_empty(), "%s configures for mission summary" % fixture_path)
		if not errors.is_empty():
			continue
		var expected_enemies := 4 if mission.id == "green_march_01" else (2 if mission.id == "last_lantern_02" else 6)
		var expected_objectives := 3 if mission.id == "last_lantern_02" else 2
		var briefing = MissionBriefingScreenScript.new()
		briefing.setup(mission, loaded.data, Theme.new(), true)
		assert_true(briefing.visible, "%s briefing opens before the mission" % mission.id)
		assert_eq(briefing.objective_labels.size(), expected_objectives, "%s briefing shows fixture objectives" % mission.id)
		var begin_events: Array[bool] = []
		briefing.start_requested.connect(func(): begin_events.append(true))
		briefing.start_button.pressed.emit()
		assert_eq(begin_events.size(), 1, "%s Begin button emits its start request" % mission.id)
		briefing.free()

		var first_enemy: Variant = null
		var enemy_total := 0
		for unit in mission.units_by_id.values():
			if str(unit.kind) == "enemy":
				enemy_total += 1
				if first_enemy == null:
					first_enemy = unit
		assert_eq(enemy_total, expected_enemies, "%s enemy total comes from its fixture" % mission.id)
		if first_enemy != null:
			first_enemy.hp = 0
		for quest in mission.quest_states_by_id.values():
			quest.complete = true

		var summary = MissionSummaryScreenScript.new()
		get_tree().root.add_child(summary)
		summary.setup(Theme.new())
		var next_id := "last_lantern_02" if mission.id == "green_march_01" else ("riverwatch_03" if mission.id == "last_lantern_02" else ("stonegate_04" if mission.id == "riverwatch_03" else ""))
		var next_title := "The Last Lantern" if next_id == "last_lantern_02" else ("The Two Crossings" if next_id == "riverwatch_03" else ("The Stonegate Assault" if next_id == "stonegate_04" else ""))
		summary.show_summary(mission, mission.id, mission.id, "victory", next_id, next_title)
		assert_eq(summary.enemy_count_label.text, "Enemies defeated: 1/%d" % expected_enemies, "%s summary reads defeated count from unit HP" % mission.id)
		var statistics: Dictionary = summary._mission_statistics()
		assert_eq(summary.quest_count_label.text, tr("ui.summary.quests") % [int(statistics.get("quests_complete", 0)), int(statistics.get("quests_total", 0))], "%s summary reads objective completion from quest state" % mission.id)
		assert_eq(summary.quest_count_label.text, "Objectives completed: 1/1", "%s reflects the completed quest in mission state" % mission.id)
		var expected_action := "next" if not next_id.is_empty() else "finish"
		assert_eq(summary.action_kind, expected_action, "%s summary follows the existing campaign order" % mission.id)
		assert_eq(summary.campaign_note_label.visible, next_id.is_empty(), "%s only marks the catalog's final scenario as campaign complete" % mission.id)
		var actions: Array[String] = []
		summary.action_requested.connect(func(action: String): actions.append(action))
		summary.primary_button.pressed.emit()
		assert_eq(actions, [expected_action], "%s primary action emits the selected next/finish operation" % mission.id)
		summary.show_summary(mission, mission.id, mission.id, "defeat")
		assert_eq(summary.action_kind, "retry", "%s defeat summary offers replay rather than a reward" % mission.id)
		assert_true(summary.close_button.visible, "%s defeat summary can be dismissed" % mission.id)
		actions.clear()
		summary.primary_button.pressed.emit()
		assert_eq(actions, ["retry"], "%s retry button emits the retry action" % mission.id)
		summary.queue_free()
		await get_tree().process_frame
	TranslationServer.set_locale(original_locale)

func test_paused_lethal_ability_immediately_emits_mission_victory() -> void:
	var loaded := MissionLoaderScript.load_fixture("res://content/fixtures/mission_01.json")
	assert_true(bool(loaded.get("ok", false)), "mission validates for paused victory")
	if not bool(loaded.get("ok", false)):
		return
	var mission = MissionStateScript.new()
	assert_true(mission.configure(loaded.data).is_empty(), "mission configures for paused victory")
	var hero = mission.units_by_id["hero_lyra"]
	var target = mission.units_by_id["enemy_ashfang"]
	for unit in mission.units_by_id.values():
		if unit.kind == "enemy":
			unit.hp = 0
	target.hp = 1
	hero.cell = target.cell + Vector2i(-1, 0)
	var simulation = TacticalSimulationScript.new(mission)
	var events: Array[String] = []
	simulation.event_emitted.connect(func(event: Dictionary): events.append(str(event.get("type", ""))))
	simulation.queue_command({"type": "use_ability", "unit_id": hero.id, "target_unit_id": target.id})
	simulation.resolve_paused_commands()
	assert_false(target.is_alive(), "paused ability defeats the last enemy")
	assert_eq(mission.terminal_state, "victory", "victory is evaluated immediately while paused")
	assert_true(events.has("mission_victory"), "paused last hit emits the summary-triggering victory event")
	assert_eq(simulation.tick_count, 0, "resolving the paused hit does not advance time")

func test_hostile_ai_limits_burst_to_one_attack_per_action() -> void:
	var loaded := MissionLoaderScript.load_fixture("res://content/fixtures/mission_01.json")
	assert_true(bool(loaded.get("ok", false)), "mission validates for hostile burst pacing")
	if not bool(loaded.get("ok", false)):
		return
	var fixture: Dictionary = loaded.data.duplicate(true)
	fixture.units = []
	for source_unit in loaded.data.units:
		if str(source_unit.id) in ["hero_lyra", "enemy_ashfang", "enemy_briar"]:
			fixture.units.append(source_unit.duplicate(true))
	fixture.party = ["hero_lyra"]
	fixture.starting_inventory = []
	var mission = MissionStateScript.new()
	assert_true(mission.configure(fixture).is_empty(), "one-hero, two-enemy burst fixture configures")
	var hero = mission.units_by_id["hero_lyra"]
	var ashfang = mission.units_by_id["enemy_ashfang"]
	var briar = mission.units_by_id["enemy_briar"]
	for enemy_data in [[ashfang, hero.cell + Vector2i(1, 0)], [briar, hero.cell + Vector2i(0, 1)]]:
		var enemy = enemy_data[0]
		var destination: Vector2i = enemy_data[1]
		mission.grid.set_blocked(destination, false)
		assert_true(mission.grid.move_unit(enemy.id, enemy.cell, destination), "%s moves next to the test hero" % enemy.id)
		enemy.cell = destination
	var simulation = TacticalSimulationScript.new(mission)
	simulation.party_ai.action_budget_per_tick = 0
	var hostile_attacks: Array[Dictionary] = []
	simulation.event_emitted.connect(func(event: Dictionary):
		if str(event.get("type", "")) == "ai_action" and str(event.get("action", "")) == "attack":
			hostile_attacks.append(event.duplicate(true))
	)
	var hp_before: int = hero.hp
	for _tick in range(TacticalSimulationScript.ACTION_INTERVAL_TICKS):
		simulation.step()
	assert_eq(hostile_attacks.size(), 1, "only one hostile strike resolves in a tactical action even when two enemies are adjacent")
	if not hostile_attacks.is_empty():
			assert_eq(str(hostile_attacks[0].get("target_id", "")), hero.id, "the single incoming strike is directed at the test hero")
			assert_eq(hero.hp, hp_before - int(hostile_attacks[0].get("damage", 0)), "the first hit applies its real damage without a same-action follow-up burst")

func test_lethal_enemy_strike_pauses_before_damage_and_allows_response() -> void:
	var original_locale := TranslationServer.get_locale()
	TranslationServer.set_locale("en")
	var scene := load("res://scenes/main.tscn") as PackedScene
	assert_not_null(scene, "main scene is loadable for lethal-strike response")
	if scene == null:
		TranslationServer.set_locale(original_locale)
		return
	var main := scene.instantiate()
	get_tree().root.add_child(main)
	await get_tree().process_frame
	var mission = main.get("mission_state")
	var hero = mission.units_by_id["hero_lyra"]
	var enemy = mission.units_by_id["enemy_ashfang"]
	main.get("mission_view").select_unit("hero_bram")
	hero.hp = 40
	for hero_id_value in mission.party_ids:
		var party_hero = mission.units_by_id[str(hero_id_value)]
		if party_hero.id != hero.id:
			mission.grid.remove_unit(party_hero.id, party_hero.cell)
			party_hero.hp = 0
	for unit in mission.units_by_id.values():
		if unit.kind == "enemy" and unit.id != enemy.id:
			mission.grid.remove_unit(unit.id, unit.cell)
			unit.hp = 0
	enemy.hp = 1
	enemy.damage = 1000
	var found_adjacent_cell := false
	for offset in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
		var adjacent_cell: Vector2i = hero.cell + offset
		if not mission.grid.is_walkable(adjacent_cell, enemy.id):
			continue
		if not GridMathScript.has_line_of_sight(adjacent_cell, hero.cell, mission.grid.blocked_cells):
			continue
		if mission.grid.move_unit(enemy.id, enemy.cell, adjacent_cell):
			enemy.cell = adjacent_cell
			found_adjacent_cell = true
			break
	assert_true(found_adjacent_cell, "the threatened hero has an adjacent attack cell on the active map")
	if not found_adjacent_cell:
		main.queue_free()
		await get_tree().process_frame
		TranslationServer.set_locale(original_locale)
		return
	var simulation = main.get("simulation")
	var lethal_warnings: Array[Dictionary] = []
	var hostile_attacks: Array[Dictionary] = []
	simulation.event_emitted.connect(func(event: Dictionary):
		if str(event.get("type", "")) != "ai_action" or str(event.get("target_id", "")) != hero.id:
			return
		if str(event.get("action", "")) == "lethal_warning":
			lethal_warnings.append(event.duplicate(true))
		elif str(event.get("action", "")) == "attack":
			hostile_attacks.append(event.duplicate(true))
	)
	main.set("has_started", true)
	main.set("is_simulation_running", true)
	main.get("mission_briefing_screen").hide_briefing()
	var hp_before: int = hero.hp
	simulation.advance(0.5)
	assert_eq(lethal_warnings.size(), 1, "the hostile AI telegraphs the first potentially fatal strike")
	assert_true(hostile_attacks.is_empty(), "the warning arrives before any hostile damage event")
	assert_eq(hero.hp, hp_before, "hero HP remains unchanged until the player has a chance to respond")
	assert_true(hero.is_alive(), "the endangered hero stays alive during the warning pause")
	assert_false(main.get("is_simulation_running"), "a predicted lethal hit pauses combat")
	assert_eq(main.get("mission_view").selected_unit_id, hero.id, "the pause switches focus from another party card to the threatened hero")
	assert_eq(main.get("start_pause_button").text, "Resume", "the touch pause control reflects the automatic pause")
	assert_eq(simulation.tick_count, TacticalSimulationScript.ACTION_INTERVAL_TICKS, "the warning halts catch-up before another tactical action")
	var english_status: String = main.get("status_label").text
	assert_true(english_status.contains("Lethal strike") and english_status.contains("Lyra"), "the English status explains the threat: %s" % english_status)
	TranslationServer.set_locale("ru")
	main.call("_refresh_localized_ui")
	var russian_status: String = main.get("status_label").text
	assert_true(russian_status.contains("Смертельный удар") and russian_status.contains("Лира"), "the Russian status explains the threat: %s" % russian_status)
	TranslationServer.set_locale("en")
	main.call("_refresh_localized_ui")
	simulation.queue_command({"type": "use_ability", "unit_id": hero.id, "target_unit_id": enemy.id, "ability_id": "spark"})
	main.call("_process", 0.0)
	assert_false(enemy.is_alive(), "the player can defeat the threatening enemy with a spell while combat is paused")
	assert_true(hero.is_alive(), "responding during the pause prevents the threatened hero from taking fatal damage")
	assert_eq(mission.terminal_state, "victory", "resolving the response while paused evaluates mission victory immediately")
	main.queue_free()
	await get_tree().process_frame
	TranslationServer.set_locale(original_locale)

func test_critical_health_pause_halts_catch_up_and_focuses_hero() -> void:
	var original_locale := TranslationServer.get_locale()
	TranslationServer.set_locale("en")
	var scene := load("res://scenes/main.tscn") as PackedScene
	assert_not_null(scene, "main scene is loadable for critical-health response")
	if scene == null:
		TranslationServer.set_locale(original_locale)
		return
	var main := scene.instantiate()
	get_tree().root.add_child(main)
	await get_tree().process_frame
	var mission = main.get("mission_state")
	var hero = mission.units_by_id["hero_lyra"]
	var enemy = mission.units_by_id["enemy_ashfang"]
	hero.hp = 31
	for hero_id_value in mission.party_ids:
		var party_hero = mission.units_by_id[str(hero_id_value)]
		if party_hero.id != hero.id:
			mission.grid.remove_unit(party_hero.id, party_hero.cell)
			party_hero.hp = 0
	var enemy_old_cell: Vector2i = enemy.cell
	var found_adjacent_cell := false
	for offset in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
		var adjacent_cell: Vector2i = hero.cell + offset
		if not mission.grid.is_walkable(adjacent_cell, enemy.id):
			continue
		if not GridMathScript.has_line_of_sight(adjacent_cell, hero.cell, mission.grid.blocked_cells):
			continue
		if mission.grid.move_unit(enemy.id, enemy.cell, adjacent_cell):
			enemy.cell = adjacent_cell
			found_adjacent_cell = true
			break
	assert_true(found_adjacent_cell, "the threatened hero has an adjacent attack cell on the active map")
	if not found_adjacent_cell:
		main.queue_free()
		await get_tree().process_frame
		TranslationServer.set_locale(original_locale)
		return
	var simulation = main.get("simulation")
	var hostile_attacks: Array[Dictionary] = []
	simulation.event_emitted.connect(func(event: Dictionary):
		if str(event.get("type", "")) == "ai_action" and str(event.get("action", "")) == "attack" and str(event.get("target_id", "")) == hero.id:
			hostile_attacks.append(event.duplicate(true))
	)
	main.set("has_started", true)
	main.set("is_simulation_running", true)
	main.get("mission_briefing_screen").hide_briefing()
	var hp_before: int = hero.hp
	simulation.advance(0.5)
	assert_eq(hostile_attacks.size(), 1, "a large frame catch-up cannot deliver a second hostile strike in the same action window")
	assert_true(hero.is_alive(), "the first incoming hit leaves the hero alive for a response")
	assert_lt(hero.hp, hp_before, "hostile damage is applied before the warning pause")
	assert_false(main.get("is_simulation_running"), "critical health automatically pauses combat")
	assert_eq(main.get("mission_view").selected_unit_id, hero.id, "the pause focuses the endangered hero")
	assert_eq(main.get("start_pause_button").text, "Resume", "the mobile-accessible control reflects the pause")
	var low_health_status: String = main.get("status_label").text
	assert_true(low_health_status.contains("Low HP") and low_health_status.contains("Lyra"), "the localized status identifies the low-health hero: %s" % low_health_status)
	assert_eq(simulation.tick_count, TacticalSimulationScript.ACTION_INTERVAL_TICKS, "the pause halts catch-up ticks immediately after the first attack")
	main.queue_free()
	await get_tree().process_frame
	TranslationServer.set_locale(original_locale)

func test_adapted_missions_04_to_08_have_playable_routes_and_objective_flows() -> void:
	var fixture_ids := {
		"res://content/fixtures/mission_04.json": "stonegate_04",
		"res://content/fixtures/mission_05.json": "three_spans_05",
		"res://content/fixtures/mission_06.json": "reedbed_06",
		"res://content/fixtures/mission_07.json": "hollow_watch_07",
		"res://content/fixtures/mission_08.json": "cinderward_08"
	}
	for fixture_path in fixture_ids.keys():
		var loaded := MissionLoaderScript.load_fixture(str(fixture_path))
		assert_true(bool(loaded.get("ok", false)), "%s validates as an adapted fixture" % fixture_path)
		if not bool(loaded.get("ok", false)):
			continue
		var mission = MissionStateScript.new()
		var configure_errors: Array[String] = mission.configure(loaded.data)
		assert_true(configure_errors.is_empty(), "%s configures without spawn or content errors" % fixture_path)
		if not configure_errors.is_empty():
			continue
		assert_eq(mission.id, str(fixture_ids[fixture_path]), "%s retains its stable campaign ID" % fixture_path)
		assert_eq(mission.victory_rule, "eliminate_all_enemies", "%s defines the supported eliminate-all victory rule" % mission.id)
		assert_eq(mission.defeat_rule, "no_living_heroes", "%s defines the supported no-living-heroes defeat rule" % mission.id)
		assert_eq(mission.party_ids.size(), 3, "%s provides all three playable heroes" % mission.id)

		var interaction_trigger: Dictionary = {}
		var boss_trigger: Dictionary = {}
		for trigger in mission.triggers:
			var event_name := str(trigger.get("event", ""))
			assert_true(event_name in ["interaction", "enemy_defeated"], "%s only uses supported quest events" % mission.id)
			var quest_id := str(trigger.get("quest_id", ""))
			assert_true(mission.quest_states_by_id.has(quest_id), "%s trigger points to a defined quest" % mission.id)
			if event_name == "interaction":
				interaction_trigger = trigger
			elif event_name == "enemy_defeated":
				boss_trigger = trigger
		assert_false(interaction_trigger.is_empty(), "%s has a guide interaction to start its objective" % mission.id)
		assert_false(boss_trigger.is_empty(), "%s has a boss-defeat objective trigger" % mission.id)
		if interaction_trigger.is_empty() or boss_trigger.is_empty():
			continue
		assert_eq(str(interaction_trigger.get("from_stage", "")), "briefing", "%s begins with the briefing objective" % mission.id)
		assert_eq(str(boss_trigger.get("to_stage", "")), "complete", "%s boss trigger completes the quest" % mission.id)
		var npc_id := str(interaction_trigger.get("source_id", ""))
		var npc = mission.units_by_id.get(npc_id)
		var boss_id := str(boss_trigger.get("target_id", ""))
		var boss = mission.units_by_id.get(boss_id)
		assert_true(npc != null and npc.kind == "npc", "%s interaction source is a real NPC" % mission.id)
		assert_true(boss != null and boss.kind == "enemy", "%s objective target is a real enemy" % mission.id)
		if npc == null or boss == null:
			continue

		for hero_id in mission.party_ids:
			var hero = mission.units_by_id.get(hero_id)
			assert_not_null(hero, "%s party member resolves to a unit" % mission.id)
			if hero == null:
				continue
			var npc_path: Array[Vector2i] = _path_to_adjacent_unit(mission, hero.cell, npc.cell, hero.id)
			assert_false(npc_path.is_empty(), "%s %s can reach an interaction cell beside the guide" % [mission.id, hero.id])
			for target in mission.units_by_id.values():
				if str(target.kind) not in ["npc", "enemy"]:
					continue
				var target_path: Array[Vector2i] = _path_to_adjacent_unit(mission, hero.cell, target.cell, hero.id)
				assert_false(target_path.is_empty(), "%s %s can reach a free cell beside %s" % [mission.id, hero.id, target.id])

		if mission.id == "stonegate_04":
			var stonegate_start: Vector2i = mission.units_by_id[mission.party_ids[0]].cell
			for crossing in [[5, 7], [16, 18]]:
				var crossing_start := int(crossing[0])
				var crossing_end := int(crossing[1])
				for y in range(5, 19):
					if y >= crossing_start and y <= crossing_end:
						continue
					for x in range(12, 15):
						if not mission.grid.blocked_cells.has(Vector2i(x, y)):
							mission.grid.set_blocked(Vector2i(x, y), true)
				var crossing_path: Array[Vector2i] = _path_to_adjacent_unit(mission, stonegate_start, boss.cell, str(mission.party_ids[0]))
				var used_this_crossing := false
				for cell in crossing_path:
					if cell.x in range(12, 15) and cell.y >= crossing_start and cell.y <= crossing_end:
						used_this_crossing = true
				assert_false(crossing_path.is_empty(), "Stonegate remains reachable through crossing rows %d-%d" % [crossing_start, crossing_end])
				assert_true(used_this_crossing, "Stonegate route actually crosses the isolated causeway at rows %d-%d" % [crossing_start, crossing_end])
				for y in range(5, 19):
					if y >= crossing_start and y <= crossing_end:
						continue
					for x in range(12, 15):
						mission.grid.set_blocked(Vector2i(x, y), false)

		if mission.id == "three_spans_05":
			var three_spans_start: Vector2i = mission.units_by_id[mission.party_ids[0]].cell
			var spans := [[4, 5, 6], [13, 14, 15], [24, 25, 26]]
			for span_index in range(spans.size()):
				for other_index in range(spans.size()):
					if other_index == span_index:
						continue
					for x in spans[other_index]:
						for y in range(11, 15):
							mission.grid.set_blocked(Vector2i(int(x), y), true)
				var span_path: Array[Vector2i] = _path_to_adjacent_unit(mission, three_spans_start, boss.cell, str(mission.party_ids[0]))
				var used_selected_span := false
				for cell in span_path:
					if cell.y in range(11, 15) and spans[span_index].has(cell.x):
						used_selected_span = true
				assert_false(span_path.is_empty(), "Three Spans remains reachable while span %d is the only open crossing" % (span_index + 1))
				assert_true(used_selected_span, "the route to the ogre crosses the selected span %d" % (span_index + 1))
				for other_index in range(spans.size()):
					if other_index == span_index:
						continue
					for x in spans[other_index]:
						for y in range(11, 15):
							mission.grid.set_blocked(Vector2i(int(x), y), false)

		if mission.id == "cinderward_08":
			var cinder_start: Vector2i = mission.units_by_id[mission.party_ids[0]].cell
			var cinder_path: Array[Vector2i] = _path_to_adjacent_unit(mission, cinder_start, boss.cell, str(mission.party_ids[0]))
			var crossed_lower_band := false
			var crossed_upper_band := false
			for cell in cinder_path:
				if cell.x in range(13, 16) and cell.y in [16, 17]:
					crossed_lower_band = true
				if cell.x in range(13, 16) and cell.y in [7, 8]:
					crossed_upper_band = true
			assert_true(crossed_lower_band, "Cinderward boss route crosses the lower sealed band at its central causeway")
			assert_true(crossed_upper_band, "Cinderward boss route also crosses the upper sealed band at its central causeway")

		var adjacent_hero_id := ""
		for hero_id in mission.party_ids:
			var hero = mission.units_by_id.get(hero_id)
			if GridMathScript.manhattan_distance(hero.cell, npc.cell) <= 1:
				adjacent_hero_id = hero.id
				break
		assert_false(adjacent_hero_id.is_empty(), "%s begins with at least one hero beside the guide" % mission.id)
		if adjacent_hero_id.is_empty():
			continue
		var simulation = TacticalSimulationScript.new(mission)
		var interaction_events: Array[Dictionary] = []
		simulation.event_emitted.connect(func(event: Dictionary): interaction_events.append(event.duplicate(true)))
		simulation.queue_command({"type": "interact", "unit_id": adjacent_hero_id, "target_unit_id": npc_id})
		assert_eq(simulation.resolve_paused_commands(), 1, "%s resolves the guide interaction without advancing combat time" % mission.id)
		var saw_dialogue := false
		for event in interaction_events:
			if str(event.get("type", "")) == "interaction" and str(event.get("dialogue_id", "")).begins_with("dialogue_tamsin"):
				saw_dialogue = true
		assert_true(saw_dialogue, "%s guide interaction presents fixture dialogue" % mission.id)
		var quest_id := str(interaction_trigger.get("quest_id", ""))
		assert_eq(str(mission.quest_states_by_id[quest_id].stage_id), str(interaction_trigger.get("to_stage", "")), "%s talking to the guide advances the quest stage" % mission.id)
		boss.hp = 0
		mission.grid.remove_unit(boss.id, boss.cell)
		var boss_progress: Array[Dictionary] = mission.apply_triggers({"type": "enemy_defeated", "target_id": boss_id})
		assert_eq(boss_progress.size(), 1, "%s boss defeat advances its objective" % mission.id)
		assert_true(mission.quest_states_by_id[quest_id].complete, "%s boss defeat completes its quest" % mission.id)
		for unit in mission.units_by_id.values():
			if unit.kind == "enemy":
				unit.hp = 0
				mission.grid.remove_unit(unit.id, unit.cell)
		simulation.call("_evaluate_mission_state")
		assert_eq(mission.terminal_state, "victory", "%s ends in victory after all hostiles are removed" % mission.id)

		var defeat_mission = MissionStateScript.new()
		assert_true(defeat_mission.configure(loaded.data).is_empty(), "%s can also configure a clean defeat-state fixture" % mission.id)
		var defeat_simulation = TacticalSimulationScript.new(defeat_mission)
		for hero_id in defeat_mission.party_ids:
			var defeat_hero = defeat_mission.units_by_id[hero_id]
			defeat_hero.hp = 0
			defeat_mission.grid.remove_unit(defeat_hero.id, defeat_hero.cell)
		defeat_simulation.step()
		assert_eq(defeat_mission.terminal_state, "defeat", "%s ends in defeat when every party hero falls" % mission.id)

func test_party_commands_and_party_ai_only_use_active_heroes() -> void:
	var loaded := MissionLoaderScript.load_fixture("res://content/fixtures/mission_01.json")
	assert_true(bool(loaded.get("ok", false)), "the mission fixture validates for active-party commands")
	if not bool(loaded.get("ok", false)):
		return
	var mission = MissionStateScript.new()
	assert_true(mission.configure(loaded.data).is_empty(), "the active-party scenario configures")
	var simulation = TacticalSimulationScript.new(mission)
	var view = MissionViewScript.new()
	get_tree().root.add_child(view)
	view.setup(mission, simulation)
	view.select_unit("hero_lyra")
	view.toggle_unit_selection("hero_bram")
	assert_eq(view.selected_unit_ids.size(), 2, "two portraits form a two-hero active group")
	var click_cell := Vector2i(-1, -1)
	for y in range(mission.height):
		for x in range(mission.width):
			var candidate := Vector2i(x, y)
			if mission.unit_at(candidate) != null:
				continue
			if not mission.grid.is_walkable(candidate, "hero_lyra"):
				continue
			if view._formation_destinations(candidate, view._living_selected_hero_ids()).size() == 2:
				click_cell = candidate
				break
		if click_cell != Vector2i(-1, -1):
			break
	assert_ne(click_cell, Vector2i(-1, -1), "the active heroes can receive distinct reachable formation cells")
	if click_cell == Vector2i(-1, -1):
		view.queue_free()
		await get_tree().process_frame
		return
	view._handle_world_click(GridMathScript.cell_to_local(click_cell))
	assert_eq(view.planned_route_unit_id, "hero_bram", "the visible route follows the focused hero in the active group")
	assert_gt(view.planned_route_cells.size(), 1, "a map tap leaves the selected hero's route visible")
	assert_eq(simulation.queued_commands.size(), 2, "one empty-cell tap queues movement for both active heroes")
	var queued_ids: Array[String] = []
	for command in simulation.queued_commands:
		queued_ids.append(str(command.get("unit_id", "")))
	assert_true(queued_ids.has("hero_lyra") and queued_ids.has("hero_bram"), "the group movement targets the two selected heroes")
	view.toggle_unit_selection("hero_bram")
	assert_true(view.planned_route_cells.is_empty(), "changing the active group clears the old route overlay")
	assert_eq(simulation.queued_commands.size(), 1, "deactivating a hero cancels that hero's queued movement")
	assert_eq(str(simulation.queued_commands[0].get("unit_id", "")), "hero_lyra", "the remaining active hero keeps its movement command")
	var rejected_inactive_events: Array[Dictionary] = []
	simulation.event_emitted.connect(func(event: Dictionary):
		rejected_inactive_events.append(event.duplicate(true))
	)
	simulation.queue_command({"type": "move", "unit_id": "hero_bram", "target": click_cell})
	simulation.step()
	assert_true(simulation.pending_paths.has("hero_lyra"), "the active hero starts its path")
	assert_false(simulation.pending_paths.has("hero_bram"), "the simulation rejects a move command from an inactive hero")
	var rejected_inactive_command := false
	for event in rejected_inactive_events:
		if str(event.get("message_key", "")) == "event.command_inactive_hero":
			rejected_inactive_command = true
	assert_true(rejected_inactive_command, "the rejected command explains that only active heroes can act")
	view.queue_free()
	await get_tree().process_frame

	var ai_mission = MissionStateScript.new()
	assert_true(ai_mission.configure(loaded.data).is_empty(), "the autonomous-party scenario configures independently")
	var lyra = ai_mission.units_by_id["hero_lyra"]
	var bram = ai_mission.units_by_id["hero_bram"]
	var ashfang = ai_mission.units_by_id["enemy_ashfang"]
	for hostile in ai_mission.units_by_id.values():
		if hostile.kind == "enemy" and hostile.id != ashfang.id:
			hostile.hp = 0
			ai_mission.grid.remove_unit(hostile.id, hostile.cell)
	var moved_enemy := false
	for offset in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
		var adjacent_cell: Vector2i = lyra.cell + offset
		if ai_mission.grid.move_unit(ashfang.id, ashfang.cell, adjacent_cell):
			ashfang.cell = adjacent_cell
			moved_enemy = true
			break
	assert_true(moved_enemy, "the test places one enemy beside the inactive hero")
	if not moved_enemy:
		return
	var ai_simulation = TacticalSimulationScript.new(ai_mission)
	ai_simulation.set_active_party(["hero_bram"])
	var ashfang_hp_before: int = ashfang.hp
	var party_actions: Array[Dictionary] = ai_simulation.party_ai.advance_party(ai_simulation)
	assert_gt(party_actions.size(), 0, "the active hero performs an autonomous tactical action")
	var active_damage := 0
	for action in party_actions:
		assert_eq(str(action.get("actor_id", "")), bram.id, "autonomous party actions are limited to the active hero")
		if str(action.get("action", "")) == "attack":
			active_damage += int(action.get("damage", 0))
	assert_eq(ashfang.hp, ashfang_hp_before - active_damage, "enemy damage is exactly the damage dealt by active-hero actions")

func _path_to_adjacent_unit(mission: Variant, start_cell: Vector2i, target_cell: Vector2i, moving_unit_id: String) -> Array[Vector2i]:
	for offset in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
		var adjacent_cell: Vector2i = target_cell + offset
		if not mission.grid.is_walkable(adjacent_cell, moving_unit_id):
			continue
		var path: Array[Vector2i] = mission.grid.find_path(start_cell, adjacent_cell, moving_unit_id)
		if not path.is_empty():
			return path
	return []
