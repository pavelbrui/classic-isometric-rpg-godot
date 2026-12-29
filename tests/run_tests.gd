extends SceneTree

const GridMathScript = preload("res://simulation/grid_math.gd")
const GridStateScript = preload("res://simulation/grid_state.gd")
const MissionLoaderScript = preload("res://content/mission_loader.gd")
const MissionStateScript = preload("res://content/mission_state.gd")
const TacticalSimulationScript = preload("res://simulation/tactical_simulation.gd")
const AbilityResolverScript = preload("res://simulation/ability_resolver.gd")
const EnemyAIScript = preload("res://simulation/enemy_ai.gd")
const GestureRecognizerScript = preload("res://input/gesture_recognizer.gd")
const InputRouterScript = preload("res://input/input_router.gd")
const InventorySystemScript = preload("res://simulation/inventory_system.gd")
const TradeSystemScript = preload("res://simulation/trade_system.gd")
const CampaignStateScript = preload("res://simulation/campaign_state.gd")
const SaveServiceScript = preload("res://persistence/save_service.gd")
const SyntheticImporterScript = preload("res://content/synthetic_importer.gd")
const ContentValidatorScript = preload("res://editor/content_validator.gd")
const MissionViewScript = preload("res://presentation/mission_view.gd")

var failures: int = 0
var checks: int = 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	_test_coordinate_round_trips()
	_test_tilemap_projection()
	var loaded := MissionLoaderScript.load_fixture("res://content/fixtures/mission_01.json")
	_check(bool(loaded.get("ok", false)), "synthetic mission fixture validates")	
	if bool(loaded.get("ok", false)):
		_test_fixture_validation(loaded.data)
		_test_mission_state_and_paths(loaded.data)
		_test_trade_equipment_armor_and_save(loaded.data)
		_test_click_to_move_uses_existing_simulation(loaded.data)
		_test_simulation_commands(loaded.data)
		_test_input_router_and_gestures()
		_test_ability_resolver(loaded.data)
		_test_enemy_ai_budget_and_cache(loaded.data)
		_test_party_ai_attacks_nearby_hostiles(loaded.data)
		_test_dialogue_quests_and_inventory(loaded.data)
		_test_campaign_terminal_states(loaded.data)
		_test_save_service()
		_test_synthetic_importer()
		_test_content_validators(loaded.data)
	if failures == 0:
		print("P1_TESTS_OK: %d checks" % checks)
	else:
		push_error("P1_TESTS_FAILED: %d of %d checks" % [failures, checks])
	quit(0 if failures == 0 else 1)

func _test_coordinate_round_trips() -> void:
	for y in range(24):
		for x in range(24):
			var cell := Vector2i(x, y)
			var restored := GridMathScript.local_to_cell(GridMathScript.cell_to_local(cell))
			if restored != cell:
				_check(false, "coordinate round-trip at %s" % cell)
				return
	_check(true, "all 576 top-down coordinate round-trips")
	_check(GridMathScript.cell_to_local(Vector2i.ZERO) == Vector2(32, 32), "cell (0,0) centre is half a 64px square in")
	_check(GridMathScript.cell_to_local(Vector2i(1, 0)) == Vector2(96, 32), "+x runs right in top-down projection")
	_check(GridMathScript.cell_to_local(Vector2i(0, 1)) == Vector2(32, 96), "+y runs down in top-down projection")
	_check(GridMathScript.local_to_cell(Vector2(0, -1)) == Vector2i(0, -1), "positions north of the map stay outside the first row")
	_check(GridMathScript.local_to_cell(Vector2(-1, -1)) == Vector2i(-1, -1), "positions north-west of the map stay outside the first cell")
	_check(GridMathScript.grid_to_local(Vector2(2.5, 1.25)) == Vector2(160, 80), "continuous grid coordinates scale by the 64px cell")
	_check(GridMathScript.is_cell_in_bounds(Vector2i(23, 23), 24, 24), "last fixture cell is in bounds")
	_check(not GridMathScript.is_cell_in_bounds(Vector2i(24, 23), 24, 24), "out-of-bounds cell is rejected")

func _test_tilemap_projection() -> void:
	var square := GridMathScript.cell_diamond(Vector2i(3, 2))
	_check(square.size() == 4 and square[1].x - square[0].x == 64.0 and square[2].y - square[1].y == 64.0, "top-down cell square is 64x64")
	var shrunk := GridMathScript.cell_diamond(Vector2i(3, 2), 4.0)
	_check(shrunk[1].x - shrunk[0].x == 56.0 and shrunk[2].y - shrunk[1].y == 56.0, "cell square shrink pulls every edge in")
	var bounds := GridMathScript.map_bounds(36, 30)
	_check(bounds.position == Vector2.ZERO and bounds.size == Vector2(2304, 1920), "map bounds are the top-down rectangle")
	_check(GridMathScript.map_center(36, 30) == Vector2(1152, 960), "map centre matches top-down projection")

func _test_fixture_validation(data: Dictionary) -> void:
	var unit_count: int = data.units.size()
	var hero_count := 0
	var npc_count := 0
	var enemy_count := 0
	for unit in data.units:
		match str(unit.get("kind", "")):
			"hero": hero_count += 1
			"npc": npc_count += 1
			"enemy": enemy_count += 1
	_check(int(data.map.width) == 36 and int(data.map.height) == 30, "fixture map is 36 by 30")
	_check(unit_count == 9 and hero_count == 3 and npc_count == 2 and enemy_count == 4, "fixture has three heroes, two NPCs, and four enemies")

	var duplicate_data: Dictionary = data.duplicate(true)
	var duplicate_hero: Dictionary = duplicate_data.units[0].duplicate(true)
	duplicate_hero.name = "Duplicate Lyra"
	duplicate_data.units.append(duplicate_hero)
	var duplicate_result := MissionLoaderScript.validate(duplicate_data)
	_check(not bool(duplicate_result.get("ok", true)), "duplicate IDs/spawn cells are rejected")

	var outside_data: Dictionary = data.duplicate(true)
	outside_data.units[0].cell = [36, 5]
	var outside_result := MissionLoaderScript.validate(outside_data)
	_check(not bool(outside_result.get("ok", true)), "out-of-bounds spawn cells are rejected")

func _test_mission_state_and_paths(data: Dictionary) -> void:
	var mission = MissionStateScript.new()
	var state_errors: Array[String] = mission.configure(data)
	_check(state_errors.is_empty(), "mission state loads without Node references or spawn conflicts")
	_check(mission.grid.occupied_cells.size() == 9, "all living mission units occupy unique grid cells")
	_check(not mission.grid.is_walkable(Vector2i(10, 10)), "blocked water cell cannot be walked")
	_check(is_equal_approx(float(mission.grid.terrain_weights.get(Vector2i(5, 5), 0.0)), 0.8), "terrain weight is transferred to GridState")
	_check(mission.dialogues_by_id.has("dialogue_tamsin") and mission.quest_states_by_id.has("quest_green_march"), "MissionState loads dialogue and quest definitions by stable ID")

	var path: Array[Vector2i] = mission.grid.find_path(Vector2i(4, 5), Vector2i(7, 7), "hero_lyra")
	var path_valid := path.size() > 1 and path[0] == Vector2i(4, 5) and path[path.size() - 1] == Vector2i(7, 7)
	for cell in path:
		if mission.grid.blocked_cells.has(cell):
			path_valid = false
		if mission.grid.occupied_cells.has(cell) and str(mission.grid.occupied_cells[cell]) != "hero_lyra":
			path_valid = false
	_check(path_valid, "AStarGrid2D returns a collision-safe path through the fixture")

	var open_grid = GridStateScript.new()
	open_grid.configure(5, 5, [])
	open_grid.place_unit("mover", Vector2i.ZERO)
	var diagonal_path: Array[Vector2i] = open_grid.find_path(Vector2i.ZERO, Vector2i(2, 1), "mover")
	_check(diagonal_path.size() >= 2 and diagonal_path.size() <= 3, "AStarGrid2D supports short diagonal movement")

	var sealed_grid = GridStateScript.new()
	sealed_grid.configure(4, 4, [[1, 0], [0, 1], [1, 1]])
	sealed_grid.place_unit("mover", Vector2i.ZERO)
	var unreachable: Array[Vector2i] = sealed_grid.find_path(Vector2i.ZERO, Vector2i(3, 3), "mover")
	_check(unreachable.is_empty(), "solid cells can make a target unreachable")

func _test_trade_equipment_armor_and_save(data: Dictionary) -> void:
	var mission = MissionStateScript.new()
	var setup_errors: Array[String] = mission.configure(data)
	var trade = TradeSystemScript.new()
	trade.configure(mission.inventory, mission.campaign, mission.shop_stock)
	_check(setup_errors.is_empty() and int(mission.campaign.gold) == 120, "trade fixture starts with the configured campaign gold balance")

	var armor_purchase: Dictionary = trade.buy("hero_lyra", "item_iron_armor")
	_check(bool(armor_purchase.get("ok", false)) and int(mission.campaign.gold) == 30, "buying listed armor charges its price and places it in the selected hero's bag")
	var rejected_purchase: Dictionary = trade.buy("hero_lyra", "item_copper_blade")
	_check(not bool(rejected_purchase.get("ok", true)) and str(rejected_purchase.get("reason", "")) == "not_enough_gold" and int(mission.campaign.gold) == 30, "insufficient gold rejects a purchase without changing the balance")

	var armor_instance_id := str(armor_purchase.get("instance_id", ""))
	_check(mission.inventory.equip("hero_lyra", armor_instance_id) and mission.armor_bonus_for("hero_lyra") == 3, "equipping the purchased armor raises the hero's effective armor")
	var hero = mission.units_by_id["hero_lyra"]
	var enemy = mission.units_by_id["enemy_ashfang"]
	var enemy_ai = EnemyAIScript.new()
	enemy_ai.crit_roll_override = 0.0
	var armored_attack: Dictionary = enemy_ai._attack(enemy, hero, mission, 1)
	_check(int(armored_attack.get("damage", 0)) > 0 and int(armored_attack.get("damage", 0)) < enemy.damage * 2, "equipped armor absorbs part of an enemy attack (package D)")
	_check(mission.inventory.unequip("hero_lyra", "armor") and mission.armor_bonus_for("hero_lyra") == 0, "unequipping removes the armor bonus but keeps the item in the bag")
	hero.hp = hero.max_hp
	enemy.cooldowns_by_ability.clear()
	var unarmored_attack: Dictionary = enemy_ai._attack(enemy, hero, mission, 2)
	_check(int(unarmored_attack.get("damage", 0)) >= int(armored_attack.get("damage", 0)), "removing armor never reduces incoming damage (package D)")

	var sale: Dictionary = trade.sell("hero_lyra", armor_instance_id)
	_check(bool(sale.get("ok", false)) and int(mission.campaign.gold) == 70, "selling the unequipped armor removes it and credits the listed sale price")
	var blade_purchase: Dictionary = trade.buy("hero_lyra", "item_copper_blade")
	_check(bool(blade_purchase.get("ok", false)) and int(mission.campaign.gold) == 15, "a later purchase succeeds after the balance changes")
	var payload: Dictionary = mission.to_save_dictionary()
	var restored = MissionStateScript.new()
	var restored_setup_errors: Array[String] = restored.configure(data)
	var restore_errors: Array[String] = restored.restore_save_dictionary(payload)
	_check(restored_setup_errors.is_empty() and restore_errors.is_empty() and int(restored.campaign.gold) == 15, "saving and restoring the mission preserves the remaining gold")
	_check(restored.inventory.snapshot("hero_lyra").get("items", []).size() == 1 and restored.inventory.snapshot("hero_lyra").items[0].item_def_id == "item_copper_blade", "saving and restoring the mission preserves trade results in inventory")

func _test_click_to_move_uses_existing_simulation(data: Dictionary) -> void:
	var mission = MissionStateScript.new()
	mission.configure(data)
	var sim = TacticalSimulationScript.new(mission)
	var view = MissionViewScript.new()
	view.position = Vector2(31, 17)
	root.add_child(view)
	view.setup(mission, sim)
	view.select_unit("hero_lyra")
	var router = InputRouterScript.new()
	root.add_child(router)
	router.world_tapped.connect(view.handle_world_tap)
	var start_cell: Vector2i = mission.units_by_id["hero_lyra"].cell
	var target_cell := Vector2i(7, 7)
	var screen_position: Vector2 = root.get_canvas_transform() * view.to_global(GridMathScript.cell_to_local(target_cell))
	var touch := InputEventScreenTouch.new()
	touch.index = 0
	touch.position = screen_position
	touch.pressed = true
	router.call("_unhandled_input", touch)
	touch.pressed = false
	router.call("_unhandled_input", touch)
	_check(sim.queued_commands.size() == 1 and str(sim.queued_commands[0].get("type", "")) == "move" and sim.queued_commands[0].get("target", Vector2i(-1, -1)) == target_cell, "tap on an open square cell queues the existing move command for that exact cell")
	_check(view.destination_marker.visible and view.destination_cell == target_cell, "movement tap shows the gold destination ring (no square) on the selected cell")
	sim.step()
	for index in range(TacticalSimulationScript.ACTION_INTERVAL_TICKS - 1):
		sim.step()
	view.sync_view()
	var moved_cell: Vector2i = mission.units_by_id["hero_lyra"].cell
	_check(moved_cell != start_cell and mission.grid.occupied_cells.get(moved_cell, "") == "hero_lyra", "the tapped hero moves through the existing pathfinding and fixed-tick simulation")
	for index in range(TacticalSimulationScript.ACTION_INTERVAL_TICKS * 12):
		sim.step()
		if mission.units_by_id["hero_lyra"].cell == target_cell:
			break
	_check(mission.units_by_id["hero_lyra"].cell == target_cell, "the tapped hero arrives at the exact requested cell")
	_check(not view.destination_marker.visible, "the destination ring clears when the simulation reports arrival")
	router.queue_free()
	view.queue_free()

func _test_simulation_commands(data: Dictionary) -> void:
	var mission = MissionStateScript.new()
	mission.configure(data)
	var sim = TacticalSimulationScript.new(mission)
	var observed: Array[Dictionary] = []
	sim.event_emitted.connect(func(event: Dictionary): observed.append(event))

	sim.queue_command({"type": "move", "unit_id": "hero_lyra", "target": Vector2i(7, 7)})
	sim.advance(0.01)
	_check(sim.tick_count == 0, "simulation does not advance before one fixed tick")
	sim.advance(0.041)
	_check(sim.tick_count == 1, "simulation advances on its fixed 20 Hz tick")
	var hero = mission.units_by_id["hero_lyra"]
	var initial_hero_cell: Vector2i = hero.cell
	_check(hero.cell == initial_hero_cell, "movement waits for the slower actor-action interval after its command is accepted")
	for index in range(TacticalSimulationScript.ACTION_INTERVAL_TICKS - 1):
		sim.step()
	_check(hero.cell != initial_hero_cell, "Move command advances the hero after the six-tick action interval")
	_check(_events_contain(observed, "move_started"), "Move command emits a start event")

	var enemy = mission.units_by_id["enemy_ashfang"]
	var old_enemy_hp: int = enemy.hp
	var old_hero_cell: Vector2i = hero.cell
	mission.grid.move_unit(hero.id, old_hero_cell, Vector2i(16, 10))
	hero.cell = Vector2i(16, 10)
	sim.pending_paths.erase(hero.id)
	sim.queue_command({"type": "use_ability", "unit_id": hero.id, "target_unit_id": enemy.id})
	var paused_action_tick: int = sim.tick_count
	_check(sim.resolve_paused_commands() == 1, "paused simulation resolves queued combat actions immediately")
	_check(sim.tick_count == paused_action_tick and hero.cell == Vector2i(16, 10), "paused combat does not advance time or movement")
	_check(enemy.hp == old_enemy_hp - hero.damage, "UseAbility command applies bounded deterministic damage")
	_check(_events_contain(observed, "ability_hit"), "ability use emits a combat event")
	_check(_events_contain(observed, "ai_profile"), "simulation emits per-tick AI profiling evidence")

	var npc = mission.units_by_id["npc_tamsin"]
	var current_hero_cell: Vector2i = hero.cell
	mission.grid.move_unit(hero.id, current_hero_cell, Vector2i(8, 5))
	hero.cell = Vector2i(8, 5)
	sim.queue_command({"type": "interact", "unit_id": hero.id, "target_unit_id": npc.id})
	var paused_dialogue_tick: int = sim.tick_count
	_check(sim.resolve_paused_commands() == 1, "paused simulation resolves an adjacent NPC interaction immediately")
	_check(sim.tick_count == paused_dialogue_tick, "paused dialogue does not advance the simulation clock")
	_check(_events_contain(observed, "interaction"), "Interact command works when a hero is adjacent to an NPC")

func _test_input_router_and_gestures() -> void:
	var recognizer = GestureRecognizerScript.new()
	var events := recognizer.feed({"kind": "down", "id": 0, "position": Vector2(10, 10), "time": 0.0})
	events = recognizer.feed({"kind": "up", "id": 0, "position": Vector2(10, 10), "time": 0.1})
	_check(events.size() == 1 and str(events[0].type) == "tap", "touch tap is recognized independently")
	recognizer.feed({"kind": "down", "id": 0, "position": Vector2.ZERO, "time": 1.0})
	events = recognizer.feed({"kind": "move", "id": 0, "position": Vector2(25, 0), "time": 1.1})
	_check(_events_contain(events, "pan"), "single-finger drag becomes a pan")
	events = recognizer.feed({"kind": "up", "id": 0, "position": Vector2(25, 0), "time": 1.2})
	_check(not _events_contain(events, "tap"), "drag does not also become a tap")
	recognizer.feed({"kind": "down", "id": 0, "position": Vector2.ZERO, "time": 2.0})
	recognizer.feed({"kind": "down", "id": 1, "position": Vector2(20, 0), "time": 2.0})
	events = recognizer.feed({"kind": "move", "id": 1, "position": Vector2(30, 0), "time": 2.1})
	_check(_events_contain(events, "pinch"), "two-pointer distance change becomes a pinch")
	_check(not recognizer.pointers.is_empty(), "gesture state remains bounded to active pointers")
	recognizer.cancel_all()
	_check(recognizer.pointers.is_empty(), "focus cancellation clears active gestures")

	var router = InputRouterScript.new()
	root.add_child(router)
	var pan_events: Array[Vector2] = []
	var zoom_events: Array[Dictionary] = []
	var ability_events: Array[bool] = []
	var interact_events: Array[bool] = []
	var center_events: Array[bool] = []
	var reset_events: Array[bool] = []
	router.camera_pan_requested.connect(func(delta: Vector2): pan_events.append(delta))
	router.camera_zoom_requested.connect(func(scale: float, anchor: Vector2): zoom_events.append({"scale": scale, "anchor": anchor}))
	router.ability_requested.connect(func(): ability_events.append(true))
	router.interact_requested.connect(func(): interact_events.append(true))
	router.camera_center_requested.connect(func(): center_events.append(true))
	router.camera_reset_requested.connect(func(): reset_events.append(true))
	var key := InputEventKey.new()
	key.keycode = KEY_W
	key.pressed = true
	router.call("_unhandled_input", key)
	key = InputEventKey.new()
	key.keycode = KEY_F
	key.pressed = true
	router.call("_unhandled_input", key)
	key = InputEventKey.new()
	key.keycode = KEY_E
	key.pressed = true
	router.call("_unhandled_input", key)
	key = InputEventKey.new()
	key.keycode = KEY_C
	key.pressed = true
	router.call("_unhandled_input", key)
	key = InputEventKey.new()
	key.keycode = KEY_HOME
	key.pressed = true
	router.call("_unhandled_input", key)
	key = InputEventKey.new()
	key.keycode = KEY_PLUS
	key.pressed = true
	router.call("_unhandled_input", key)
	key = InputEventKey.new()
	key.keycode = KEY_MINUS
	key.pressed = true
	router.call("_unhandled_input", key)
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	wheel.position = Vector2(100, 80)
	router.call("_unhandled_input", wheel)
	_check(pan_events.size() == 1 and ability_events.size() == 1 and interact_events.size() == 1 and center_events.size() == 1 and reset_events.size() == 1, "InputRouter routes pan, ability, interact, center, and reset shortcuts")
	_check(zoom_events.size() == 3 and is_equal_approx(float(zoom_events[0].scale), 1.1) and is_equal_approx(float(zoom_events[1].scale), 0.9) and is_equal_approx(float(zoom_events[2].scale), 1.1), "wheel and keyboard zoom share the pointer-anchored zoom signal")
	var tap_positions: Array[Vector2] = []
	router.world_tapped.connect(func(position: Vector2): tap_positions.append(position))
	var emulated_mouse := InputEventMouseButton.new()
	emulated_mouse.device = InputEvent.DEVICE_ID_EMULATION
	emulated_mouse.button_index = MOUSE_BUTTON_LEFT
	emulated_mouse.pressed = true
	emulated_mouse.position = Vector2(100, 80)
	router.call("_unhandled_input", emulated_mouse)
	var touch := InputEventScreenTouch.new()
	touch.index = 0
	touch.position = Vector2(100, 80)
	touch.pressed = true
	router.call("_unhandled_input", touch)
	emulated_mouse.pressed = false
	router.call("_unhandled_input", emulated_mouse)
	touch.pressed = false
	router.call("_unhandled_input", touch)
	_check(tap_positions.size() == 1, "emulated mouse copy does not suppress a native touch world tap")
	var physical_mouse := InputEventMouseButton.new()
	physical_mouse.button_index = MOUSE_BUTTON_LEFT
	physical_mouse.position = Vector2(100, 80)
	physical_mouse.pressed = true
	router.call("_unhandled_input", physical_mouse)
	physical_mouse.pressed = false
	router.call("_unhandled_input", physical_mouse)
	_check(tap_positions.size() == 1, "physical mouse left click selects instead of issuing a touch tap order")
	router.queue_free()

func _test_ability_resolver(data: Dictionary) -> void:
	var mission = MissionStateScript.new()
	mission.configure(data)
	var actor = mission.units_by_id["hero_lyra"]
	var target = mission.units_by_id["enemy_ashfang"]
	_check(mission.grid.move_unit(actor.id, actor.cell, Vector2i(14, 10)), "ability test positions the hero on an open cell")
	actor.cell = Vector2i(14, 10)
	var spark_preview: Dictionary = AbilityResolverScript.preview(mission, actor.id, "spark", target.cell)
	_check(bool(spark_preview.get("ok", false)) and spark_preview.affected_unit_ids == ["enemy_ashfang"], "Spark preview validates range and identifies its single target")
	var empty_spark_preview: Dictionary = AbilityResolverScript.preview(mission, actor.id, "spark", Vector2i(15, 9))
	_check(not bool(empty_spark_preview.get("ok", true)) and empty_spark_preview.get("reason_key") == "ability.error.choose_hostile", "single-target Spark rejects an empty target cell")
	var resource_before: int = actor.resource_points
	var spark_result: Dictionary = AbilityResolverScript.resolve(mission, actor.id, "spark", target.cell, 10)
	_check(bool(spark_result.get("ok", false)) and actor.resource_points == resource_before - 5, "Spark consumes its declared resource cost")
	_check(int(actor.cooldowns_by_ability.get("spark", 0)) == 20, "Spark applies its declared cooldown")
	_check(not bool(AbilityResolverScript.preview(mission, actor.id, "spark", target.cell).get("ok", true)), "Spark preview rejects an ability on cooldown")
	var preview_rejection: Dictionary = AbilityResolverScript.preview(mission, actor.id, "spark", target.cell)
	var resolve_rejection: Dictionary = AbilityResolverScript.resolve(mission, actor.id, "spark", target.cell, 11)
	_check(preview_rejection.get("reason_key") == "ability.error.on_cooldown" and resolve_rejection.get("reason_key") == "ability.error.on_cooldown", "ability rejection exposes a stable localization reason in preview and execution")

	var lightning_data: Dictionary = data.duplicate(true)
	for unit_value in lightning_data.units:
		if str(unit_value.get("id", "")) == "enemy_briar":
			unit_value.cell = [17, 13]
	var lightning_mission = MissionStateScript.new()
	var lightning_errors: Array[String] = lightning_mission.configure(lightning_data)
	_check(lightning_errors.is_empty(), "Lightning chain fixture includes two eligible secondary hostiles")
	if lightning_errors.is_empty():
		var lightning_actor = lightning_mission.units_by_id["hero_lyra"]
		var lightning_primary = lightning_mission.units_by_id["enemy_ashfang"]
		var lightning_secondary = lightning_mission.units_by_id["enemy_mossling"]
		var lightning_farther = lightning_mission.units_by_id["enemy_briar"]
		var lightning_move_ok: bool = lightning_mission.grid.move_unit(lightning_actor.id, lightning_actor.cell, Vector2i(14, 10))
		_check(lightning_move_ok, "Lightning test positions the caster within range and line of sight")
		if lightning_move_ok:
			lightning_actor.cell = Vector2i(14, 10)
			var lightning_ability = lightning_mission.abilities_by_id["lightning"]
			_check(lightning_ability.range_cells == 7 and lightning_ability.resource_cost == 18 and lightning_ability.cooldown_ticks == 68, "Lightning preserves the source spell's range, cost, and 3.4-second cooldown at 20 Hz")
			_check(is_equal_approx(lightning_ability.chain_radius_cells, 3.6) and lightning_ability.chain_damage_percent == 65, "Lightning parses its 3.6-cell Euclidean chain radius and 65-percent secondary damage")
			var lightning_preview: Dictionary = AbilityResolverScript.preview(lightning_mission, lightning_actor.id, "lightning", lightning_primary.cell)
			_check(bool(lightning_preview.get("ok", false)) and lightning_preview.get("chain_target_id", "") == lightning_secondary.id, "Lightning deterministically selects the nearest living hostile for its chain")
			_check(lightning_preview.get("affected_unit_ids", []) == ["enemy_ashfang", "enemy_mossling"] and lightning_preview.get("affected_unit_ids", []).size() == 2, "Lightning previews exactly one secondary even when a second hostile is in range")
			var lightning_resource_before: int = lightning_actor.resource_points
			var lightning_result: Dictionary = AbilityResolverScript.resolve(lightning_mission, lightning_actor.id, "lightning", lightning_primary.cell, 20)
			var lightning_hits: Array[Dictionary] = []
			for event_value in lightning_result.get("events", []):
				var lightning_event: Dictionary = event_value
				if str(lightning_event.get("type", "")) == "ability_hit":
					lightning_hits.append(lightning_event)
			_check(bool(lightning_result.get("ok", false)) and lightning_actor.resource_points == lightning_resource_before - 18, "Lightning consumes its declared 18 resource points")
			_check(int(lightning_actor.cooldowns_by_ability.get("lightning", 0)) == 68, "Lightning applies its exact 68-tick cooldown")
			_check(lightning_primary.hp == 6 and lightning_secondary.hp == 11 and lightning_farther.hp == 64, "Lightning deals 48 primary damage, rounded 31 secondary damage, and no extra hit")
			_check(lightning_hits.size() == 2 and int(lightning_hits[0].get("damage", 0)) == 48 and int(lightning_hits[1].get("damage", 0)) == 31, "Lightning emits separate primary and reduced secondary hit events")
			if lightning_hits.size() == 2:
				_check(str(lightning_hits[1].get("visual_source_id", "")) == lightning_primary.id, "Lightning chain event names the primary impact as its visual source")
			var lightning_cooldown_preview: Dictionary = AbilityResolverScript.preview(lightning_mission, lightning_actor.id, "lightning", lightning_primary.cell)
			_check(lightning_cooldown_preview.get("reason_key") == "ability.error.on_cooldown", "Lightning rejects another cast during cooldown")
			lightning_actor.cooldowns_by_ability.erase("lightning")
			var moved_far: bool = lightning_mission.grid.move_unit(lightning_actor.id, lightning_actor.cell, Vector2i(4, 5))
			_check(moved_far, "range rejection test moves the caster to a distant open cell")
			if moved_far:
				lightning_actor.cell = Vector2i(4, 5)
				var lightning_range_preview: Dictionary = AbilityResolverScript.preview(lightning_mission, lightning_actor.id, "lightning", lightning_primary.cell)
				_check(lightning_range_preview.get("reason_key") == "ability.error.out_of_range", "Lightning enforces its seven-cell Manhattan cast range")
				lightning_mission.grid.move_unit(lightning_actor.id, lightning_actor.cell, Vector2i(14, 10))
				lightning_actor.cell = Vector2i(14, 10)
			var resource_after_cast: int = lightning_actor.resource_points
			lightning_actor.resource_points = 17
			var lightning_resource_preview: Dictionary = AbilityResolverScript.preview(lightning_mission, lightning_actor.id, "lightning", lightning_primary.cell)
			_check(lightning_resource_preview.get("reason_key") == "ability.error.not_enough_resource", "Lightning rejects a cast without its full resource cost")
			lightning_actor.resource_points = resource_after_cast
			lightning_secondary.hp = 0
			var moved_outside_chain: bool = lightning_mission.grid.move_unit(lightning_farther.id, lightning_farther.cell, Vector2i(17, 15))
			if moved_outside_chain:
				lightning_farther.cell = Vector2i(17, 15)
			var no_chain_preview: Dictionary = AbilityResolverScript.preview(lightning_mission, lightning_actor.id, "lightning", lightning_primary.cell)
			_check(bool(no_chain_preview.get("ok", false)) and no_chain_preview.get("affected_unit_ids", []) == ["enemy_ashfang"], "Lightning excludes dead and out-of-radius hostiles from its chain")

	var aoe_data: Dictionary = data.duplicate(true)
	aoe_data.units[6].cell = [16, 11]
	var aoe_mission = MissionStateScript.new()
	var aoe_errors: Array[String] = aoe_mission.configure(aoe_data)
	_check(aoe_errors.is_empty(), "AoE fixture places two hostiles within the synthetic blast")
	var aoe_actor = aoe_mission.units_by_id["hero_lyra"]
	var aoe_target = aoe_mission.units_by_id["enemy_ashfang"]
	aoe_mission.grid.move_unit(aoe_actor.id, aoe_actor.cell, Vector2i(14, 10))
	aoe_actor.cell = Vector2i(14, 10)
	var empty_center := Vector2i(16, 10)
	var nova_preview: Dictionary = AbilityResolverScript.preview(aoe_mission, aoe_actor.id, "frost_nova", empty_center)
	_check(bool(nova_preview.get("ok", false)) and nova_preview.affected_cells.has(empty_center) and nova_preview.affected_unit_ids.has("enemy_ashfang") and nova_preview.affected_unit_ids.has("enemy_mossling"), "Frost Nova accepts an empty center tile and previews every hostile in its AoE")
	var nova_result: Dictionary = AbilityResolverScript.resolve(aoe_mission, aoe_actor.id, "frost_nova", empty_center, 11)
	var nova_target = aoe_mission.units_by_id["enemy_ashfang"]
	_check(bool(nova_result.get("ok", false)) and int(nova_target.statuses_by_id.get("chilled", {}).get("remaining_ticks", 0)) == 40, "Frost Nova applies its timed status effect")
	_check(aoe_actor.resource_points == 88 and int(aoe_actor.cooldowns_by_ability.get("frost_nova", 0)) == 60, "Frost Nova consumes resource and starts its longer cooldown")
	var mossling = aoe_mission.units_by_id["enemy_mossling"]
	mossling.max_hp = 80
	mossling.hp = 80
	aoe_target.max_hp = 80
	aoe_target.hp = 80
	var fireball_preview: Dictionary = AbilityResolverScript.preview(aoe_mission, aoe_actor.id, "fireball", empty_center)
	_check(bool(fireball_preview.get("ok", false)) and fireball_preview.affected_cells.has(empty_center) and fireball_preview.affected_unit_ids.has("enemy_ashfang") and fireball_preview.affected_unit_ids.has("enemy_mossling"), "Fireball accepts an empty ground center and previews every hostile in its area")
	var empty_fireball_preview: Dictionary = AbilityResolverScript.preview(aoe_mission, aoe_actor.id, "fireball", Vector2i(13, 10))
	_check(not bool(empty_fireball_preview.get("ok", true)) and empty_fireball_preview.get("reason_key") == "ability.error.no_targets_affected", "Fireball rejects a ground center that would not affect any hostile")
	var ashfang_hp_before: int = aoe_target.hp
	var mossling_hp_before: int = mossling.hp
	var fireball_result: Dictionary = AbilityResolverScript.resolve(aoe_mission, aoe_actor.id, "fireball", empty_center, 12)
	var fireball_hits: Array[Dictionary] = []
	for fireball_event in fireball_result.get("events", []):
		if str(fireball_event.get("type", "")) == "ability_hit":
			fireball_hits.append(fireball_event)
	_check(bool(fireball_result.get("ok", false)) and fireball_hits.size() == 2, "Fireball resolves one hit event for each hostile in its AoE")
	_check(aoe_target.hp == ashfang_hp_before - 52 and mossling.hp == mossling_hp_before - 52 and fireball_hits.size() == 2 and int(fireball_hits[0].get("damage", 0)) == 52 and int(fireball_hits[1].get("damage", 0)) == 52, "Fireball deals its configured 52 damage independently to both targets")
	_check(str(fireball_hits[0].get("cast_id", "")) == str(fireball_hits[1].get("cast_id", "")) and fireball_hits[0].get("cast_target_cell") == empty_center and fireball_hits[1].get("cast_target_cell") == empty_center, "all Fireball hit events preserve one cast identity and the chosen ground center")
	_check(aoe_actor.resource_points == 66 and int(aoe_actor.cooldowns_by_ability.get("fireball", 0)) == 80, "Fireball spends 22 resource and starts its four-second cooldown at 20 Hz")
	var later_target_data: Dictionary = data.duplicate(true)
	later_target_data.units[5].cell = [20, 10]
	later_target_data.units[6].cell = [16, 11]
	var later_target_mission = MissionStateScript.new()
	var later_target_errors: Array[String] = later_target_mission.configure(later_target_data)
	var later_actor = later_target_mission.units_by_id["hero_lyra"]
	var later_ashfang = later_target_mission.units_by_id["enemy_ashfang"]
	var later_mossling = later_target_mission.units_by_id["enemy_mossling"]
	later_target_mission.grid.move_unit(later_actor.id, later_actor.cell, Vector2i(14, 10))
	later_actor.cell = Vector2i(14, 10)
	var later_preview: Dictionary = AbilityResolverScript.preview(later_target_mission, later_actor.id, "fireball", empty_center)
	_check(later_target_errors.is_empty() and bool(later_preview.get("ok", false)) and later_preview.get("affected_unit_ids", []) == ["enemy_mossling"], "Fireball finds a single later-sorted hostile after an earlier enemy outside its blast")
	var later_mossling_hp_before: int = later_mossling.hp
	var later_result: Dictionary = AbilityResolverScript.resolve(later_target_mission, later_actor.id, "fireball", empty_center, 13)
	var later_hits: Array[Dictionary] = []
	for later_event in later_result.get("events", []):
		if str(later_event.get("type", "")) == "ability_hit":
			later_hits.append(later_event)
	_check(bool(later_result.get("ok", false)) and later_hits.size() == 1 and later_mossling.hp == maxi(0, later_mossling_hp_before - 52) and later_ashfang.hp == later_ashfang.max_hp, "Fireball resolves the later-sorted target once without touching the earlier out-of-area enemy")
	var fireball_cooldown_preview: Dictionary = AbilityResolverScript.preview(aoe_mission, aoe_actor.id, "fireball", empty_center)
	var fireball_cooldown_result: Dictionary = AbilityResolverScript.resolve(aoe_mission, aoe_actor.id, "fireball", empty_center, 13)
	_check(fireball_cooldown_preview.get("reason_key") == "ability.error.on_cooldown" and fireball_cooldown_result.get("reason_key") == "ability.error.on_cooldown" and aoe_actor.resource_points == 66, "Fireball rejects repeat casts during cooldown without spending resource")
	aoe_actor.cooldowns_by_ability.erase("fireball")
	aoe_actor.resource_points = 21
	var fireball_resource_preview: Dictionary = AbilityResolverScript.preview(aoe_mission, aoe_actor.id, "fireball", empty_center)
	var fireball_resource_result: Dictionary = AbilityResolverScript.resolve(aoe_mission, aoe_actor.id, "fireball", empty_center, 14)
	_check(fireball_resource_preview.get("reason_key") == "ability.error.not_enough_resource" and fireball_resource_result.get("reason_key") == "ability.error.not_enough_resource" and aoe_actor.resource_points == 21, "Fireball rejects insufficient resource without changing the balance")
	aoe_actor.resource_points = 100
	var fireball_range_preview: Dictionary = AbilityResolverScript.preview(aoe_mission, aoe_actor.id, "fireball", Vector2i(22, 10))
	_check(fireball_range_preview.get("reason_key") == "ability.error.out_of_range", "Fireball rejects a ground center beyond its declared range")

	var los_mission = MissionStateScript.new()
	los_mission.configure(data)
	var los_actor = los_mission.units_by_id["hero_lyra"]
	los_mission.grid.move_unit(los_actor.id, los_actor.cell, Vector2i(13, 10))
	los_actor.cell = Vector2i(13, 10)
	los_mission.grid.set_blocked(Vector2i(15, 10), true)
	_check(not bool(AbilityResolverScript.preview(los_mission, los_actor.id, "spark", Vector2i(17, 10)).get("ok", true)), "ability preview rejects a hostile behind blocked line of sight")

func _test_enemy_ai_budget_and_cache(data: Dictionary) -> void:
	var full_mission = MissionStateScript.new()
	full_mission.configure(data)
	var full_sim = TacticalSimulationScript.new(full_mission)
	var events: Array[Dictionary] = []
	full_sim.event_emitted.connect(func(event: Dictionary): events.append(event))
	full_sim.step()
	var profile: Dictionary = _event_by_type(events, "ai_profile")
	_check(int(profile.get("actions", 99)) <= 4 and int(profile.get("path_queries", 99)) <= 4, "four-enemy AI stays within its per-tick action and path-query budget")

	var minimal_data: Dictionary = data.duplicate(true)
	minimal_data.units = []
	for unit_value in data.units:
		if str(unit_value.id) in ["hero_lyra", "enemy_ashfang"]:
			var copy: Dictionary = unit_value.duplicate(true)
			if str(copy.id) == "enemy_ashfang":
				copy.cell = [10, 5]
			minimal_data.units.append(copy)
	minimal_data.party = ["hero_lyra"]
	minimal_data.starting_inventory = []
	var mission = MissionStateScript.new()
	mission.configure(minimal_data)
	var sim = TacticalSimulationScript.new(mission)
	var ai = EnemyAIScript.new()
	ai.advance(sim)
	_check(ai.last_actions == 1 and ai.last_path_queries == 1, "AI computes one initial path for the single hostile")
	ai.advance(sim)
	_check(ai.last_path_queries == 0, "AI reuses a valid cached path")
	var hero = mission.units_by_id["hero_lyra"]
	var old_cell: Vector2i = hero.cell
	mission.grid.move_unit(hero.id, old_cell, Vector2i(4, 6))
	hero.cell = Vector2i(4, 6)
	ai.advance(sim)
	_check(ai.last_path_queries == 1, "AI invalidates its cached route when the target cell changes")
	mission.grid.set_blocked(Vector2i(22, 22), true)
	ai.advance(sim)
	_check(ai.last_path_queries == 1, "AI invalidates its cached route when GridState blocker revision changes")

func _test_party_ai_attacks_nearby_hostiles(data: Dictionary) -> void:
	var minimal_data: Dictionary = data.duplicate(true)
	minimal_data.units = []
	for unit_value in data.units:
		if str(unit_value.id) == "hero_bram":
			var hero_data: Dictionary = unit_value.duplicate(true)
			hero_data.cell = [4, 5]
			minimal_data.units.append(hero_data)
		elif str(unit_value.id) == "enemy_ashfang":
			var enemy_data: Dictionary = unit_value.duplicate(true)
			enemy_data.cell = [7, 5]
			minimal_data.units.append(enemy_data)
	minimal_data.party = ["hero_bram"]
	minimal_data.starting_inventory = []
	var mission = MissionStateScript.new()
	var setup_errors: Array[String] = mission.configure(minimal_data)
	_check(setup_errors.is_empty(), "party-combat fixture configures with one melee hero and one hostile")
	if not setup_errors.is_empty():
		return
	var simulation = TacticalSimulationScript.new(mission)
	simulation.party_ai.crit_roll_override = 0.0
	simulation.enemy_ai.crit_roll_override = 0.0
	var observed: Array[Dictionary] = []
	simulation.event_emitted.connect(func(event: Dictionary): observed.append(event))
	var view = MissionViewScript.new()
	root.add_child(view)
	view.setup(mission, simulation)
	var hero = mission.units_by_id["hero_bram"]
	var enemy = mission.units_by_id["enemy_ashfang"]
	var initial_hero_cell: Vector2i = hero.cell
	var initial_enemy_hp: int = enemy.hp
	for tick in range(TacticalSimulationScript.ACTION_INTERVAL_TICKS):
		simulation.step()
	_check(hero.cell != initial_hero_cell and _event_has_action(observed, "hero_bram", "move"), "party hero autonomously moves into range of a nearby hostile")
	for tick in range(TacticalSimulationScript.ACTION_INTERVAL_TICKS):
		simulation.step()
	var party_attack := _event_for_actor_action(observed, "hero_bram", "attack")
	_check(not party_attack.is_empty() and str(party_attack.get("target_id", "")) == "enemy_ashfang", "party AI emits a real attack event against the hostile")
	_check(enemy.hp < initial_enemy_hp and enemy.hp == initial_enemy_hp - int(party_attack.get("damage", 0)), "party attack changes the hostile's canonical HP")
	_check(int(hero.cooldowns_by_ability.get("basic_attack", 0)) == 20 and int(enemy.cooldowns_by_ability.get("basic_attack", 0)) == 20, "both combatants enter attack cooldown after resolving attacks")
	_check(hero.hp < hero.max_hp, "hostile attack also changes the party hero's canonical HP")
	view.sync_view(0.0, true)
	var hit_flash: Line2D = view.markers_by_id["enemy_ashfang"].get_node("AbilityHitFlash")
	_check(hit_flash.visible and hit_flash.default_color == Color8(255, 100, 70, 245), "a real party basic attack displays a hit flash on its target")
	var save_payload: Dictionary = mission.to_save_dictionary()
	var restored = MissionStateScript.new()
	var restore_setup_errors: Array[String] = restored.configure(minimal_data)
	var restore_errors: Array[String] = restored.restore_save_dictionary(save_payload)
	_check(restore_setup_errors.is_empty() and restore_errors.is_empty() and int(restored.units_by_id["hero_bram"].cooldowns_by_ability.get("basic_attack", 0)) == 20, "party basic-attack cooldown survives save/load")
	for tick in range(100):
		simulation.step()
		if mission.terminal_state != "ongoing":
			break
	_check(enemy.hp == 0 and not mission.grid.occupied_cells.has(enemy.cell) and _event_count(observed, "enemy_defeated") == 1, "autonomous attacks defeat the enemy once and release its occupied grid cell")
	_check(mission.terminal_state == "victory" and _events_contain(observed, "mission_victory"), "party AI kills use the existing mission victory flow")
	view.queue_free()

	var ordered_mission = MissionStateScript.new()
	ordered_mission.configure(minimal_data)
	var ordered_sim = TacticalSimulationScript.new(ordered_mission)
	ordered_sim.enemy_ai.action_budget_per_tick = 0
	var ordered_hero = ordered_mission.units_by_id["hero_bram"]
	var order_events: Array[Dictionary] = []
	ordered_sim.event_emitted.connect(func(event: Dictionary): order_events.append(event))
	ordered_sim.queue_command({"type": "move", "unit_id": ordered_hero.id, "target": Vector2i(4, 8)})
	for tick in range(TacticalSimulationScript.ACTION_INTERVAL_TICKS):
		ordered_sim.step()
	_check(ordered_sim.pending_paths.has(ordered_hero.id) and not _event_has_action(order_events, ordered_hero.id, "move"), "manual movement takes priority over autonomous pursuit")
	for tick in range(TacticalSimulationScript.ACTION_INTERVAL_TICKS * 8):
		ordered_sim.step()
		if not ordered_sim.pending_paths.has(ordered_hero.id):
			break
	_check(ordered_hero.cell == Vector2i(4, 8), "the hero completes a manual move order even with a nearby hostile")

	var ranged_data: Dictionary = minimal_data.duplicate(true)
	for unit_value in ranged_data.units:
		if str(unit_value.id) == "hero_bram":
			unit_value.id = "hero_lyra"
			unit_value.range = 4
	ranged_data.party = ["hero_lyra"]
	var ranged_mission = MissionStateScript.new()
	var ranged_errors: Array[String] = ranged_mission.configure(ranged_data)
	_check(ranged_errors.is_empty(), "blocked-line-of-sight combat fixture configures")
	if ranged_errors.is_empty():
		ranged_mission.grid.set_blocked(Vector2i(5, 5), true)
		var ranged_sim = TacticalSimulationScript.new(ranged_mission)
		ranged_sim.enemy_ai.action_budget_per_tick = 0
		var ranged_events: Array[Dictionary] = []
		ranged_sim.event_emitted.connect(func(event: Dictionary): ranged_events.append(event))
		for tick in range(TacticalSimulationScript.ACTION_INTERVAL_TICKS * 8):
			ranged_sim.step()
			if _event_has_action(ranged_events, "hero_lyra", "attack"):
				break
		_check(_event_has_action(ranged_events, "hero_lyra", "move") and _event_has_action(ranged_events, "hero_lyra", "attack") and ranged_mission.units_by_id["enemy_ashfang"].hp < initial_enemy_hp, "a ranged hero moves to clear line of sight before dealing damage")

func _test_dialogue_quests_and_inventory(data: Dictionary) -> void:
	var mission = MissionStateScript.new()
	mission.configure(data)
	var sim = TacticalSimulationScript.new(mission)
	var events: Array[Dictionary] = []
	sim.event_emitted.connect(func(event: Dictionary): events.append(event))
	var hero = mission.units_by_id["hero_lyra"]
	mission.grid.move_unit(hero.id, hero.cell, Vector2i(8, 5))
	hero.cell = Vector2i(8, 5)
	sim.queue_command({"type": "interact", "unit_id": hero.id, "target_unit_id": "npc_tamsin"})
	sim.step()
	var interaction: Dictionary = _event_by_type(events, "interaction")
	_check(str(interaction.get("dialogue_id", "")) == "dialogue_tamsin" and str(interaction.get("text_key", "")) == "dialogue.tamsin.greeting", "NPC interaction selects its data-backed DialogueDef")
	_check(str(mission.quest_states_by_id["quest_green_march"].stage_id) == "clear_ashfang" and _events_contain(events, "quest_stage_changed"), "talking to the guide advances the first quest stage")
	var quest_events: Array[Dictionary] = mission.apply_triggers({"type": "enemy_defeated", "target_id": "enemy_ashfang"})
	_check(quest_events.size() == 1 and mission.quest_states_by_id["quest_green_march"].complete, "defeating Ashfang completes the second quest stage")
	_check(mission.campaign_snapshot().quest_progress["quest_green_march"].complete, "campaign snapshot preserves quest progress by stable ID")

	var inventory = mission.inventory
	var initial_snapshot: Dictionary = inventory.snapshot("hero_bram")
	_check(initial_snapshot.items.size() == 1 and initial_snapshot.equipped.get("charm", "") == "item_start_moss_charm", "starting inventory contains and equips the synthetic charm")
	var inventory_events: Array[Dictionary] = []
	inventory.inventory_changed.connect(func(owner_id: String, snapshot: Dictionary, event: Dictionary): inventory_events.append(event))
	_check(inventory.remove_item("hero_bram", "item_start_moss_charm"), "InventorySystem removes an item instance through its public operation")
	_check(inventory.snapshot("hero_bram").equipped.is_empty(), "removing an equipped item clears its slot")
	_check(bool(inventory.add_item("hero_bram", "item_moss_charm", "item_moss_charm_copy").get("ok", false)), "InventorySystem adds a valid instance by definition ID")
	_check(inventory.equip("hero_bram", "item_moss_charm_copy"), "InventorySystem equips an item into its declared slot")
	_check(inventory_events.size() == 3, "inventory changes publish UI-facing events and snapshots")
	var restored = InventorySystemScript.new()
	restored.configure(mission.item_defs_by_id)
	var restore_errors: Array[String] = restored.restore(inventory.to_dictionary())
	_check(restore_errors.is_empty() and restored.snapshot("hero_bram").equipped.get("charm", "") == "item_moss_charm_copy", "inventory item and equipment survive dictionary save/load")
	hero.cooldowns_by_ability["spark"] = 3
	mission.units_by_id["enemy_ashfang"].cooldowns_by_ability["basic_attack"] = 7
	hero.apply_status("guarded", 4, 2)
	var mission_save: Dictionary = mission.to_save_dictionary()
	_check(mission_save.party_state.has("hero_lyra") and mission_save.inventory.owners.has("hero_bram"), "CampaignState owns party runtime and inventory snapshots")
	var loaded_mission = MissionStateScript.new()
	loaded_mission.configure(data)
	var parsed_mission_save: Variant = JSON.parse_string(JSON.stringify(mission_save))
	var mission_restore_errors: Array[String] = loaded_mission.restore_save_dictionary(parsed_mission_save)
	_check(mission_restore_errors.is_empty(), "MissionState validates and restores a complete stable-ID save snapshot")
	_check(loaded_mission.quest_states_by_id["quest_green_march"].complete and loaded_mission.inventory.snapshot("hero_bram").equipped.get("charm", "") == "item_moss_charm_copy", "mission restore preserves completed quest and equipped item")
	_check(int(loaded_mission.units_by_id["hero_lyra"].cooldowns_by_ability.get("spark", 0)) == 3 and loaded_mission.units_by_id["hero_lyra"].statuses_by_id.has("guarded"), "mission restore preserves timed status and ability cooldown")
	_check(int(loaded_mission.units_by_id["enemy_ashfang"].cooldowns_by_ability.get("basic_attack", 0)) == 7, "mission restore preserves the enemy AI attack cooldown")

func _test_campaign_terminal_states(data: Dictionary) -> void:
	var victory_mission = MissionStateScript.new()
	victory_mission.configure(data)
	var victory_sim = TacticalSimulationScript.new(victory_mission)
	var victory_events: Array[Dictionary] = []
	victory_sim.event_emitted.connect(func(event: Dictionary): victory_events.append(event))
	for enemy_id in ["enemy_ashfang", "enemy_mossling", "enemy_wisp", "enemy_briar"]:
		var enemy = victory_mission.units_by_id[enemy_id]
		enemy.hp = 0
		victory_mission.grid.remove_unit(enemy.id, enemy.cell)
	victory_sim.step()
	_check(victory_mission.terminal_state == "victory" and _events_contain(victory_events, "mission_victory"), "eliminating all enemies produces an explicit victory state")
	_check(victory_mission.campaign.claimed_reward_ids.has("reward_green_march"), "mission victory grants its campaign reward once")
	victory_sim.step()
	_check(_event_count(victory_events, "mission_victory") == 1, "repeated simulation ticks do not duplicate mission completion or rewards")
	var duplicate_completion: Dictionary = victory_mission.campaign.complete_mission(victory_mission.id, victory_mission.reward_id)
	_check(not bool(duplicate_completion.get("completed_now", true)) and not bool(duplicate_completion.get("reward_granted", true)), "CampaignState rejects duplicate mission/reward claims")

	var defeat_mission = MissionStateScript.new()
	defeat_mission.configure(data)
	var defeat_sim = TacticalSimulationScript.new(defeat_mission)
	for hero_id in ["hero_lyra", "hero_bram", "hero_nyx"]:
		var hero = defeat_mission.units_by_id[hero_id]
		hero.hp = 0
		defeat_mission.grid.remove_unit(hero.id, hero.cell)
	defeat_sim.step()
	_check(defeat_mission.terminal_state == "defeat", "having no living heroes produces an explicit defeat state")

func _test_save_service() -> void:
	var service = SaveServiceScript.new()
	var path := "user://p1_test_save.json"
	var payload := {"campaign_id": "campaign_green_march", "party_member_ids": ["hero_lyra"], "completed_mission_ids": [], "quest_progress": {}, "inventory": {"owners": {}}}
	var saved: Dictionary = service.save_state(payload, path)
	_check(bool(saved.get("ok", false)) and FileAccess.file_exists(path), "SaveService writes a versioned user:// save")
	var next_payload: Dictionary = payload.duplicate(true)
	next_payload.completed_mission_ids = ["green_march_01"]
	var next_saved: Dictionary = service.save_state(next_payload, path)
	_check(bool(next_saved.get("ok", false)) and FileAccess.file_exists(path + ".bak"), "SaveService preserves the previous save as a backup")
	var corrupted := FileAccess.open(path, FileAccess.WRITE)
	corrupted.store_string("{corrupt")
	corrupted.close()
	var known_items: Array[String] = ["item_moss_charm"]
	var recovered: Dictionary = service.load_state(path, known_items)
	_check(bool(recovered.get("ok", false)) and bool(recovered.get("recovered_from_backup", false)), "SaveService recovers a valid backup when the primary save is corrupted")
	_check(recovered.data.completed_mission_ids.is_empty(), "backup recovery returns the last known good campaign state")

	var migration_path := "user://p1_test_migration.json"
	var v1_payload := {"campaign_id": "campaign_migration", "party_member_ids": ["hero_lyra"], "completed_mission_ids": []}
	var v1_envelope := {"schema_version": 1, "payload": v1_payload}
	v1_envelope.checksum = _checksum(JSON.stringify(v1_envelope).to_utf8_buffer())
	var migration_file := FileAccess.open(migration_path, FileAccess.WRITE)
	migration_file.store_string(JSON.stringify(v1_envelope, "\t"))
	migration_file.close()
	var migrated: Dictionary = service.load_state(migration_path)
	_check(bool(migrated.get("ok", false)) and int(migrated.get("loaded_schema_version", 0)) == 1 and migrated.data.has("quest_progress") and migrated.data.has("inventory"), "SaveService migrates schema 1 payloads to schema 2")
	_remove_user_file(path)
	_remove_user_file(path + ".bak")
	_remove_user_file(path + ".tmp")
	_remove_user_file(migration_path)

func _test_synthetic_importer() -> void:
	var json_bytes := JSON.stringify({"fixture": "synthetic", "value": 7}).to_utf8_buffer()
	var opaque_bytes := "Q7zRawBlob".to_ascii_buffer()
	var container := _make_synthetic_container([
		{"id": SyntheticImporterScript.KNOWN_JSON_SECTION_ID, "bytes": json_bytes},
		{"id": 900, "bytes": opaque_bytes}
	])
	var parsed: Dictionary = SyntheticImporterScript.parse_bytes(container)
	_check(bool(parsed.get("ok", false)) and parsed.sections.size() == 2, "synthetic importer accepts a valid bounded section container")
	_check(parsed.sections[0].data.fixture == "synthetic", "known synthetic JSON section decodes into neutral data")
	_check(parsed.sections[1].kind == "unknown_raw" and parsed.sections[1].raw == opaque_bytes, "unknown section bytes are preserved raw and opaque")
	var diagnostic := SyntheticImporterScript.safe_diagnostic_dump(parsed)
	_check(not diagnostic.contains("Q7zRawBlob") and diagnostic.contains("unknown_raw bytes=10"), "synthetic diagnostic reports unknown byte count/hash without exposing payload")
	var truncated := container.duplicate()
	truncated.resize(truncated.size() - 1)
	_check(not bool(SyntheticImporterScript.parse_bytes(truncated).get("ok", true)), "synthetic importer rejects a truncated section")
	var wrong_magic := container.duplicate()
	wrong_magic[0] = 65
	_check(not bool(SyntheticImporterScript.parse_bytes(wrong_magic).get("ok", true)), "synthetic importer rejects non-SYN1 input")

func _test_content_validators(data: Dictionary) -> void:
	var invalid_tiles: Dictionary = data.duplicate(true)
	invalid_tiles.map.tile_palette.grass = 99
	_check(not bool(ContentValidatorScript.validate_mission(invalid_tiles).get("ok", true)), "validator rejects tile IDs outside the declared palette range")
	var missing_effect: Dictionary = data.duplicate(true)
	missing_effect.abilities[0].effect_id = "effect_missing"
	_check(not bool(ContentValidatorScript.validate_mission(missing_effect).get("ok", true)), "validator rejects missing ability effect references")
	var missing_localization: Dictionary = data.duplicate(true)
	missing_localization.localization_keys.erase("dialogue.tamsin.greeting")
	_check(not bool(ContentValidatorScript.validate_mission(missing_localization).get("ok", true)), "validator rejects absent localization keys")
	var broken_trigger: Dictionary = data.duplicate(true)
	broken_trigger.triggers[0].to_stage = "stage_does_not_exist"
	_check(not bool(ContentValidatorScript.validate_mission(broken_trigger).get("ok", true)), "validator rejects trigger references to missing quest stages")
	var dump_a := ContentValidatorScript.diagnostic_dump(data)
	var dump_b := ContentValidatorScript.diagnostic_dump(data)
	_check(dump_a == dump_b and dump_a.begins_with("mission_diagnostic: synthetic-safe"), "diagnostic dump is deterministic and explicitly synthetic-safe")

func _make_synthetic_container(specs: Array[Dictionary]) -> PackedByteArray:
	var bytes := PackedByteArray()
	bytes.append_array("SYN1".to_ascii_buffer())
	bytes.resize(8)
	bytes.encode_u16(4, 1)
	bytes.encode_u16(6, specs.size())
	for spec in specs:
		var payload: PackedByteArray = spec.bytes
		var start := bytes.size()
		bytes.resize(start + 6)
		bytes.encode_u16(start, int(spec.id))
		bytes.encode_u32(start + 2, payload.size())
		bytes.append_array(payload)
	return bytes

func _checksum(bytes: PackedByteArray) -> String:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(bytes)
	return context.finish().hex_encode()

func _remove_user_file(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

func _event_by_type(events: Array[Dictionary], event_type: String) -> Dictionary:
	for event in events:
		if str(event.get("type", "")) == event_type:
			return event
	return {}

func _event_count(events: Array[Dictionary], event_type: String) -> int:
	var count := 0
	for event in events:
		if str(event.get("type", "")) == event_type:
			count += 1
	return count

func _events_contain(events: Array[Dictionary], event_type: String) -> bool:
	return not _event_by_type(events, event_type).is_empty()

func _event_for_actor_action(events: Array[Dictionary], actor_id: String, action: String) -> Dictionary:
	for event in events:
		if str(event.get("type", "")) == "ai_action" and str(event.get("actor_id", "")) == actor_id and str(event.get("action", "")) == action:
			return event
	return {}

func _event_has_action(events: Array[Dictionary], actor_id: String, action: String) -> bool:
	return not _event_for_actor_action(events, actor_id, action).is_empty()

func _check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("PASS: %s" % label)
	else:
		failures += 1
		push_error("FAIL: %s" % label)
