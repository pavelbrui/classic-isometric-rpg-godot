class_name TacticalSimulation
extends RefCounted

signal event_emitted(event: Dictionary)

const AbilityResolverScript = preload("res://simulation/ability_resolver.gd")
const EnemyAIScript = preload("res://simulation/enemy_ai.gd")
const TownSystemScript = preload("res://simulation/town_system.gd")
const HeroClassesScript = preload("res://simulation/hero_classes.gd")
const TICK_RATE := 20.0
const ACTION_INTERVAL_TICKS := 6
const MAX_CATCH_UP_STEPS := 8

var mission_state: Variant
var accumulator: float = 0.0
var tick_count: int = 0
var queued_commands: Array[Dictionary] = []
var pending_paths: Dictionary = {}
var moved_this_action: Dictionary = {}
var enemy_ai: RefCounted
var party_ai: RefCounted
var active_party_ids: Array[String] = []
var active_party_selection_initialized: bool = false
var last_ai_path_queries: int = 0
var halt_after_current_advance_requested: bool = false
## Explicit RTS orders per hero: {type: attack|attack_move|interact, ...}.
var orders: Dictionary = {}
var pending_destinations: Dictionary = {}
var blocked_waits: Dictionary = {}
## Fractional movement credit: set/enchant speed_percent accumulates
## here so +14% really moves a hero ~14% more cells over time.
var move_credit: Dictionary = {}
## aggressive (engage <=8) | defensive (<=5) | hold (attack in range only).
var party_stance: String = "aggressive"
## Support autocast mode: off|min|avg|max (mana reserve inside Autocast).
var autocast_mode: String = "avg"
## Offensive autocast (package C): off by default, per-simulation
## spell + minimum caught targets (boss counts as 3).
var offensive_autocast_spell: String = ""
var offensive_autocast_min_targets: int = 1

func _init(state: Variant = null) -> void:
	mission_state = state
	enemy_ai = EnemyAIScript.new()
	party_ai = EnemyAIScript.new()

func queue_command(command: Dictionary) -> void:
	queued_commands.append(command.duplicate(true))

func set_active_party(unit_ids: Array) -> void:
	var next_active_ids: Array[String] = []
	if mission_state != null:
		for unit_id_value in unit_ids:
			var unit_id := str(unit_id_value)
			var unit = mission_state.units_by_id.get(unit_id)
			if unit != null and unit.kind == "hero" and unit.is_alive() and mission_state.party_ids.has(unit_id) and not next_active_ids.has(unit_id):
				next_active_ids.append(unit_id)
	for previous_id in active_party_ids:
		if next_active_ids.has(previous_id):
			continue
		pending_paths.erase(previous_id)
		orders.erase(previous_id)
		pending_destinations.erase(previous_id)
		for command_index in range(queued_commands.size() - 1, -1, -1):
			var queued: Dictionary = queued_commands[command_index]
			if str(queued.get("type", "")) == "move" and str(queued.get("unit_id", "")) == previous_id:
				queued_commands.remove_at(command_index)
	active_party_ids = next_active_ids
	active_party_selection_initialized = true

func is_party_active(unit_id: String) -> bool:
	if not active_party_selection_initialized:
		return true
	return active_party_ids.has(unit_id)

func request_halt_after_current_advance() -> void:
	halt_after_current_advance_requested = true

func resolve_paused_commands() -> int:
	var immediate_commands: Array[Dictionary] = []
	var retained_commands: Array[Dictionary] = []
	for command in queued_commands:
		if str(command.get("type", "")) in ["use_ability", "cast_ability", "interact", "stance", "stop", "autocast"]:
			immediate_commands.append(command)
		else:
			retained_commands.append(command)
	queued_commands = retained_commands
	for command in immediate_commands:
		_apply_command(command)
	if not immediate_commands.is_empty():
		_evaluate_mission_state()
	return immediate_commands.size()

func advance(delta: float) -> void:
	if delta <= 0.0:
		return
	halt_after_current_advance_requested = false
	accumulator = minf(accumulator + delta, (1.0 / TICK_RATE) * float(MAX_CATCH_UP_STEPS))
	var steps := 0
	while accumulator >= 1.0 / TICK_RATE and steps < MAX_CATCH_UP_STEPS:
		step()
		accumulator -= 1.0 / TICK_RATE
		steps += 1
		if halt_after_current_advance_requested:
			accumulator = 0.0
			halt_after_current_advance_requested = false
			break

func step() -> void:
	if mission_state.terminal_state != "ongoing":
		return
	tick_count += 1
	for unit in mission_state.units_by_id.values():
		unit.advance_timed_state()
		# Package E timers: charm expiry, downed bleed-out.
		if not str(unit.charmed_by).is_empty() and not unit.has_status("charmed"):
			mission_state.release_charm(unit)
			_emit("charm_expired", "event.charm_expired", {"target_id": unit.id})
		if unit.downed:
			unit.downed_ticks_left -= 1
			if unit.downed_ticks_left <= 0:
				unit.downed = false
				unit.hp = mini(unit.hp, 0)
				mission_state.grid.remove_unit(unit.id, unit.cell)
				_emit("hero_defeated", "event.hero_defeated", {"target_id": unit.id})
		if tick_count % 20 == 0 and unit.is_alive():
			if unit.max_resource_points > 0:
				unit.resource_points = mini(unit.max_resource_points, unit.resource_points + 2)
			if unit.has_status("burning"):
				var burn := int(unit.statuses_by_id.get("burning", {}).get("magnitude", 0))
				if burn > 0:
					_apply_dot(unit, burn)
			if unit.is_alive() and unit.has_status("poisoned") and not unit.has_status("antipoison"):
				var poison := int(unit.statuses_by_id.get("poisoned", {}).get("magnitude", 0))
				if poison > 0:
					_apply_dot(unit, poison)
			if unit.is_alive() and unit.has_status("regen"):
				var regen := int(unit.statuses_by_id.get("regen", {}).get("magnitude", 0))
				if regen > 0 and unit.hp < unit.max_hp:
					unit.hp = mini(unit.max_hp, unit.hp + regen)
			if unit.is_alive() and unit.has_status("mana_regen") and unit.max_resource_points > 0:
				var mana_regen := int(unit.statuses_by_id.get("mana_regen", {}).get("magnitude", 0))
				unit.resource_points = mini(unit.max_resource_points, unit.resource_points + mana_regen)
	for zone_event in mission_state.advance_walls_and_zones(tick_count):
		_emit_raw(zone_event)
	var commands := queued_commands.duplicate(true)
	queued_commands.clear()
	for command in commands:
		_apply_command(command)
	moved_this_action.clear()
	_advance_pending_paths()
	_process_orders()
	_advance_mechanics()
	if tick_count % 20 == 0:
		_advance_imported_script()
	if tick_count % ACTION_INTERVAL_TICKS == 0:
		_advance_enemy_ai()
	else:
		last_ai_path_queries = 0
		_emit("ai_profile", "event.ai_profile", {"actions": 0, "path_queries": 0, "action_budget": enemy_ai.action_budget_per_tick})
	_evaluate_mission_state()

func _apply_dot(unit: Variant, damage: int) -> void:
	if unit.kind == "hero":
		var outcome: String = mission_state.apply_hero_damage(unit, damage)
		_emit("burning_tick", "event.burning_tick", {"target_id": unit.id, "damage": damage, "hp": unit.hp})
		if outcome == "downed":
			_emit("hero_downed", "event.hero_downed", {"target_id": unit.id})
		elif outcome == "dead":
			_emit("hero_defeated", "event.hero_defeated", {"target_id": unit.id})
	else:
		unit.hp = maxi(0, unit.hp - damage)
		_emit("burning_tick", "event.burning_tick", {"target_id": unit.id, "damage": damage, "hp": unit.hp})
		if not unit.is_alive():
			unit.died_tick = tick_count
			mission_state.grid.remove_unit(unit.id, unit.cell)
			_emit("enemy_defeated", "event.enemy_defeated", {"target_id": unit.id})

## Imported .alm script: one pass per simulated second (20 ticks).
func _advance_imported_script() -> void:
	var machine = mission_state.get("script_machine")
	if machine == null:
		return
	for script_event in machine.run_pass():
		var event_type := str(script_event.get("type", "script_event"))
		_emit(event_type, "event." + event_type, script_event)
	for trap_event in machine.advance_traps():
		var trap_type := str(trap_event.get("type", "script_trap"))
		_emit(trap_type, "event." + trap_type, trap_event)

func _apply_command(command: Dictionary) -> void:
	match str(command.get("type", "")):
		"move":
			_handle_move(str(command.get("unit_id", "")), command.get("target", Vector2i(-1, -1)))
		"use_ability":
			_handle_ability(str(command.get("unit_id", "")), str(command.get("target_unit_id", "")))
		"cast_ability":
			_handle_cast_ability(str(command.get("unit_id", "")), str(command.get("ability_id", "")), command.get("target_cell", Vector2i(-1, -1)))
		"cast_move_ability":
			_handle_cast_move_ability(str(command.get("unit_id", "")), str(command.get("ability_id", "")), command.get("target_cell", Vector2i(-1, -1)))
		"interact":
			_handle_interaction(str(command.get("unit_id", "")), str(command.get("target_unit_id", "")))
		"open_chest":
			_handle_open_chest(str(command.get("unit_id", "")), command.get("target", Vector2i(-1, -1)))
		"attack":
			_handle_attack_order(str(command.get("unit_id", "")), str(command.get("target_unit_id", "")))
		"attack_move":
			_handle_attack_move(str(command.get("unit_id", "")), command.get("target", Vector2i(-1, -1)))
		"stop":
			_handle_stop(str(command.get("unit_id", "")))
		"autocast":
			var next_mode := str(command.get("mode", "avg"))
			if next_mode in ["off", "min", "avg", "max"]:
				autocast_mode = next_mode
				_emit("autocast_changed", "event.autocast_changed", {"mode": autocast_mode})
		"stance":
			var next_stance := str(command.get("stance", "aggressive"))
			if next_stance in ["aggressive", "defensive", "hold"]:
				party_stance = next_stance
				_emit("stance_changed", "event.stance_changed", {"stance": party_stance})
		_:
			_emit("command_rejected", "event.command_unknown", {"command_type": str(command.get("type", ""))})

func _handle_open_chest(unit_id: String, target_value: Variant) -> void:
	var unit = mission_state.units_by_id.get(unit_id)
	if unit == null or unit.kind != "hero" or not unit.is_standing() or not str(unit.charmed_by).is_empty():
		_emit("command_rejected", "event.move_select_hero")
		return
	var cell := Vector2i(-1, -1)
	if typeof(target_value) == TYPE_VECTOR2I:
		cell = target_value
	elif typeof(target_value) == TYPE_ARRAY and target_value.size() >= 2:
		cell = Vector2i(int(target_value[0]), int(target_value[1]))
	if GridMath.manhattan_distance(unit.cell, cell) > 1:
		orders[unit_id] = {"type": "open_chest", "target_cell": cell}
		var approach := _nearest_adjacent_cell(unit, {"cell": cell})
		if approach == Vector2i(-1, -1):
			orders.erase(unit_id)
			_emit("command_rejected", "event.move_no_path", {"target_cell": cell})
			return
		var path: Array[Vector2i] = mission_state.grid.find_path(unit.cell, approach, unit.id)
		if path.size() <= 1:
			orders.erase(unit_id)
			_emit("command_rejected", "event.move_no_path", {"target_cell": approach})
			return
		pending_paths[unit_id] = path.slice(1)
		pending_destinations[unit_id] = approach
		_emit("move_started", "event.move_started", {"unit_id": unit_id, "target_cell": approach})
		return
	var result: Dictionary = mission_state.open_treasure_chest(unit_id, cell)
	if not bool(result.get("ok", false)):
		_emit("command_rejected", "event.chest_failed", {"unit_id": unit_id, "target_cell": cell})
		return
	_emit("chest_opened", "event.chest_opened", {"unit_id": unit_id, "target_cell": cell,
		"gold": int(result.gold), "tier": str(result.tier), "items": result.items})

func _handle_move(unit_id: String, target_value: Variant) -> void:
	var unit = mission_state.units_by_id.get(unit_id)
	if unit == null or unit.kind != "hero" or not unit.is_standing() or not str(unit.charmed_by).is_empty():
		_emit("command_rejected", "event.move_select_hero")
		return
	if not is_party_active(unit_id):
		_emit("command_rejected", "event.command_inactive_hero", {"unit_id": unit_id})
		return
	var target_cell := Vector2i.ZERO
	if typeof(target_value) == TYPE_VECTOR2I:
		target_cell = target_value
	elif typeof(target_value) == TYPE_ARRAY and target_value.size() >= 2:
		target_cell = Vector2i(int(target_value[0]), int(target_value[1]))
	else:
		_emit("command_rejected", "event.move_target_invalid")
		return
	orders.erase(unit_id)
	if not mission_state.grid.is_walkable(target_cell, unit.id):
		var pulled: Vector2i = mission_state.grid.find_nearest_walkable(target_cell, 4, unit.id)
		if pulled != Vector2i(-1, -1):
			target_cell = pulled
	var path: Array[Vector2i] = mission_state.grid.find_path(unit.cell, target_cell, unit.id)
	if path.is_empty():
		_emit("command_rejected", "event.move_no_path", {"target_cell": target_cell})
		return
	if path.size() <= 1:
		pending_paths.erase(unit_id)
		_emit("move_complete", "event.move_already_there", {"unit_id": unit_id})
		return
	pending_paths[unit_id] = path.slice(1)
	pending_destinations[unit_id] = target_cell
	blocked_waits.erase(unit_id)
	_emit("move_started", "event.move_started", {"unit_id": unit_id, "target_cell": target_cell})

func _handle_ability(unit_id: String, target_unit_id: String) -> void:
	var target = mission_state.units_by_id.get(target_unit_id)
	var target_cell: Vector2i = Vector2i(-1, -1)
	if target != null:
		target_cell = target.cell
	# Quick cast is class-aware: Bram power-strikes, Sella volleys.
	var unit = mission_state.units_by_id.get(unit_id)
	var ability_id := HeroClassesScript.preferred_quick_ability(unit)
	if ability_id.is_empty():
		_emit("command_rejected", "event.ability_rejected", {"unit_id": unit_id, "ability_id": "", "target_cell": target_cell, "reason_key": "ability.error.class_restricted"})
		return
	_handle_cast_ability(unit_id, ability_id, target_cell)

func _handle_cast_ability(unit_id: String, ability_id: String, target_value: Variant) -> void:
	if not is_party_active(unit_id):
		_emit("command_rejected", "event.command_inactive_hero", {"unit_id": unit_id})
		return
	var target_cell := Vector2i(-1, -1)
	if typeof(target_value) == TYPE_VECTOR2I:
		target_cell = target_value
	elif typeof(target_value) == TYPE_ARRAY and target_value.size() >= 2:
		target_cell = Vector2i(int(target_value[0]), int(target_value[1]))
	else:
		_emit("command_rejected", "event.ability_target_invalid")
		return
	var result := AbilityResolverScript.resolve(mission_state, unit_id, ability_id, target_cell, tick_count)
	if not bool(result.get("ok", false)):
		_emit("command_rejected", "event.ability_rejected", {"unit_id": unit_id, "ability_id": ability_id, "target_cell": target_cell, "reason_key": str(result.get("reason_key", "ability.error.invalid_target"))})
		return
	for affected_id_value in result.get("affected_unit_ids", []):
		var affected_id := str(affected_id_value)
		var affected_unit = mission_state.units_by_id.get(affected_id)
		if affected_unit == null or not affected_unit.is_immobilized():
			continue
		pending_paths.erase(affected_id)
		enemy_ai.cancel_unit_action(affected_id)
		party_ai.cancel_unit_action(affected_id)
	for event_value in result.get("events", []):
		var event: Dictionary = event_value
		_emit(str(event.get("type", "ability_event")), "event." + str(event.get("type", "ability_event")), event)

## Walk-and-cast (web spell UX): out-of-range target becomes an order
## to approach until the spell preview passes, then cast. Any other
## preview failure (mana/cooldown/invalid) rejects immediately.
func _handle_cast_move_ability(unit_id: String, ability_id: String, target_value: Variant) -> void:
	var unit = mission_state.units_by_id.get(unit_id)
	if unit == null or not unit.is_alive() or typeof(target_value) != TYPE_VECTOR2I:
		_emit("command_rejected", "event.ability_target_invalid")
		return
	var target_cell: Vector2i = target_value
	var checked: Dictionary = AbilityResolverScript.preview(mission_state, unit_id, ability_id, target_cell)
	if bool(checked.get("ok", false)):
		_handle_cast_ability(unit_id, ability_id, target_cell)
		return
	if str(checked.get("reason_key", "")) not in ["ability.error.out_of_range", "ability.error.line_of_sight_blocked"]:
		_emit("command_rejected", "event.ability_rejected", {"unit_id": unit_id, "ability_id": ability_id, "target_cell": target_cell, "reason_key": str(checked.get("reason_key", "ability.error.invalid_target"))})
		return
	orders[unit_id] = {"type": "cast_move", "ability_id": ability_id, "target_cell": target_cell, "attempts": 0}
	_path_toward_cast(unit, target_cell)
	_emit("cast_move_ordered", "event.cast_move_ordered", {"unit_id": unit_id, "ability_id": ability_id, "target_cell": target_cell})

func _path_toward_cast(unit: Variant, target_cell: Vector2i) -> bool:
	var destination: Vector2i = mission_state.grid.find_nearest_walkable(target_cell, 6, unit.id)
	if destination == Vector2i(-1, -1) or destination == unit.cell:
		return false
	var path: Array[Vector2i] = mission_state.grid.find_path(unit.cell, destination, unit.id)
	if path.size() <= 1:
		return false
	pending_paths[unit.id] = path.slice(1)
	pending_destinations[unit.id] = destination
	return true

func _handle_interaction(unit_id: String, target_unit_id: String) -> void:
	var actor = mission_state.units_by_id.get(unit_id)
	var target = mission_state.units_by_id.get(target_unit_id)
	if actor == null or actor.kind != "hero" or not actor.is_alive():
		_emit("command_rejected", "event.interaction_requires_hero")
		return
	if not is_party_active(unit_id):
		_emit("command_rejected", "event.command_inactive_hero", {"unit_id": unit_id})
		return
	if target == null or target.kind != "npc" or not target.is_alive():
		_emit("command_rejected", "event.interaction_choose_npc")
		return
	if GridMath.manhattan_distance(actor.cell, target.cell) > 1:
		# Smart order: walk next to the NPC first, talk on arrival.
		orders[unit_id] = {"type": "interact", "target_unit_id": target_unit_id}
		var approach := _nearest_adjacent_cell(actor, target)
		if approach == Vector2i(-1, -1):
			orders.erase(unit_id)
			_emit("command_rejected", "event.interaction_move_adjacent", {"target_unit_id": target_unit_id})
			return
		var approach_path: Array[Vector2i] = mission_state.grid.find_path(actor.cell, approach, actor.id)
		if approach_path.size() <= 1:
			orders.erase(unit_id)
			_emit("command_rejected", "event.move_no_path", {"target_cell": approach})
			return
		pending_paths[unit_id] = approach_path.slice(1)
		pending_destinations[unit_id] = approach
		_emit("move_started", "event.move_started", {"unit_id": unit_id, "target_cell": approach})
		return
	var dialogue = mission_state.dialogue_for_speaker(target_unit_id)
	if dialogue == null:
		_emit("interaction", "event.interaction_no_dialogue", {"unit_id": unit_id, "target_unit_id": target_unit_id})
		return
	_emit("interaction", "event.interaction_dialogue", {"unit_id": unit_id, "target_unit_id": target_unit_id, "dialogue_id": dialogue.id, "text_key": dialogue.text_key})

func _advance_pending_paths() -> void:
	if tick_count % ACTION_INTERVAL_TICKS != 0:
		return
	var unit_ids: Array = pending_paths.keys()
	unit_ids.sort()
	for unit_id_value in unit_ids:
		var unit_id := str(unit_id_value)
		var steps := _movement_steps(unit_id)
		for _step in range(steps):
			if not pending_paths.has(unit_id):
				break
			if not _advance_one_path_step(unit_id):
				break

## Cells this action interval: 1 + speed_percent/100 accumulated as
## fractional credit (heroes only; enemies keep the authored pace).
func _movement_steps(unit_id: String) -> int:
	var unit = mission_state.units_by_id.get(unit_id)
	var percent := 0.0
	if unit != null and unit.kind == "hero" and mission_state.has_method("enchant_totals"):
		percent = clampf(float(mission_state.enchant_totals(unit_id).get("speed_percent", 0.0)), -50.0, 100.0)
	var credit := float(move_credit.get(unit_id, 0.0)) + 1.0 + percent / 100.0
	var steps := clampi(int(floor(credit)), 0, 2)
	move_credit[unit_id] = credit - float(steps)
	return steps

## One cell along the pending path. Returns true while the path can
## continue this interval (moved or repathed), false when done/waiting.
func _advance_one_path_step(unit_id: String) -> bool:
	var unit = mission_state.units_by_id.get(unit_id)
	if unit == null or not unit.is_alive() or unit.is_immobilized() or (unit.kind == "hero" and not is_party_active(unit_id)):
		pending_paths.erase(unit_id)
		return false
	var path: Array = pending_paths[unit_id]
	if path.is_empty():
		pending_paths.erase(unit_id)
		return false
	var next_cell: Vector2i = path[0]
	if not mission_state.grid.move_unit(unit.id, unit.cell, next_cell):
		# Blocked by a unit/obstacle: repath around it, wait briefly if
		# the corridor is jammed, only then give up (stuck recovery).
		var destination: Vector2i = pending_destinations.get(unit_id, path[path.size() - 1])
		var waits := int(blocked_waits.get(unit_id, 0)) + 1
		blocked_waits[unit_id] = waits
		var repath: Array[Vector2i] = []
		if destination != unit.cell:
			repath = mission_state.grid.find_path(unit.cell, destination, unit.id)
		if repath.size() > 1 and repath[1] != next_cell:
			pending_paths[unit_id] = repath.slice(1)
			return true
		if waits <= 12:
			return false
		pending_paths.erase(unit_id)
		pending_destinations.erase(unit_id)
		blocked_waits.erase(unit_id)
		_emit("move_stopped", "event.move_stopped", {"unit_id": unit_id})
		return false
	blocked_waits.erase(unit_id)
	unit.cell = next_cell
	moved_this_action[unit_id] = true
	path.remove_at(0)
	if path.is_empty():
		pending_paths.erase(unit_id)
		pending_destinations.erase(unit_id)
		_emit("move_complete", "event.move_arrived", {"unit_id": unit_id, "cell": next_cell})
		_on_unit_arrived(unit_id)
	else:
		pending_paths[unit_id] = path
		_emit("unit_moved", "event.unit_moved", {"unit_id": unit_id, "cell": next_cell})
	return pending_paths.has(unit_id)

## Defence waves, caravan and escort routes (fixture "mechanics").
func _advance_mechanics() -> void:
	for wave_event in mission_state.advance_waves(tick_count):
		_emit("wave_arrived", "event.wave_arrived", wave_event)
	if tick_count % ACTION_INTERVAL_TICKS != 0:
		return
	for unit_id_value in mission_state.routes_by_unit_id.keys():
		var unit_id := str(unit_id_value)
		var route: Dictionary = mission_state.routes_by_unit_id[unit_id]
		var unit = mission_state.units_by_id.get(unit_id)
		if unit == null or not unit.is_alive() or bool(route.get("arrived", false)):
			continue
		if not bool(route.get("started", false)):
			var start_radius := float(route.get("start_radius", 5.0))
			var hero_near := start_radius <= 0.0
			if not hero_near:
				for hero_id in mission_state.party_ids:
					var hero = mission_state.units_by_id.get(str(hero_id))
					if hero != null and hero.is_alive() and GridMath.cell_distance(hero.cell, unit.cell) <= start_radius:
						hero_near = true
						break
			if not hero_near:
				continue
			route["started"] = true
			mission_state.routes_by_unit_id[unit_id] = route
			_emit("route_started", "event.route_started", {"unit_id": unit_id, "kind": str(route.get("kind", ""))})
		var move_every := maxi(1, int(route.get("move_every_actions", 1)))
		if (tick_count / ACTION_INTERVAL_TICKS) % move_every != 0:
			continue
		var waypoints: Array = route.get("waypoints", [])
		var waypoint_index := int(route.get("waypoint_index", 0))
		while waypoint_index < waypoints.size() and unit.cell == waypoints[waypoint_index]:
			waypoint_index += 1
		if waypoint_index >= waypoints.size():
			route["waypoint_index"] = waypoint_index
			route["arrived"] = true
			mission_state.routes_by_unit_id[unit_id] = route
			var kind := str(route.get("kind", "caravan"))
			_emit(kind + "_arrived", "event." + kind + "_arrived", {"unit_id": unit_id, "source_id": unit_id, "target_unit_id": unit_id})
			continue
		route["waypoint_index"] = waypoint_index
		mission_state.routes_by_unit_id[unit_id] = route
		var path: Array[Vector2i] = mission_state.grid.find_path(unit.cell, waypoints[waypoint_index], unit.id)
		if path.size() > 1 and mission_state.grid.move_unit(unit.id, unit.cell, path[1]):
			unit.cell = path[1]
			_emit("unit_moved", "event.unit_moved", {"unit_id": unit_id, "cell": path[1]})
	# Script group orders for NPCs (enemies are driven by EnemyAI,
	# heroes stay under player control): walk toward the goal cell.
	for unit in mission_state.all_units_sorted():
		if unit.kind != "npc" or not unit.is_alive() or unit.off_map or unit.dormant:
			continue
		if unit.script_order not in ["move", "attack_move", "patrol", "defend", "follow"]:
			continue
		var goal: Vector2i = unit.script_order_cell
		if unit.script_order in ["defend", "follow"]:
			var ward = mission_state.units_by_id.get(unit.script_order_target_id)
			if ward == null or not ward.is_alive():
				continue
			if GridMath.cell_distance(unit.cell, ward.cell) <= float(maxi(1, unit.script_guard_range)):
				continue
			goal = ward.cell
		if goal.x < 0 or unit.cell == goal:
			if unit.script_order in ["move", "attack_move"]:
				unit.script_order = ""
			continue
		var npc_path: Array[Vector2i] = mission_state.grid.find_path(unit.cell, goal, unit.id)
		if npc_path.size() > 1 and mission_state.grid.move_unit(unit.id, unit.cell, npc_path[1]):
			unit.cell = npc_path[1]
			_emit("unit_moved", "event.unit_moved", {"unit_id": unit.id, "cell": npc_path[1]})


func _advance_enemy_ai() -> void:
	var events: Array[Dictionary] = enemy_ai.advance(self)
	var contains_lethal_warning := false
	for event in events:
		if str(event.get("action", "")) == "lethal_warning":
			contains_lethal_warning = true
			break
	if contains_lethal_warning:
		last_ai_path_queries = enemy_ai.last_path_queries
		for event in events:
			_emit_ai_action(event)
		_emit("ai_profile", "event.ai_profile", {"actions": enemy_ai.last_actions, "path_queries": last_ai_path_queries, "action_budget": enemy_ai.action_budget_per_tick})
		return
	_process_orders()
	var party_events: Array[Dictionary] = party_ai.advance_party(self)
	last_ai_path_queries = enemy_ai.last_path_queries + party_ai.last_path_queries
	var total_actions: int = enemy_ai.last_actions + party_ai.last_actions
	for event in events:
		_emit_ai_action(event)
	for event in party_events:
		_emit_ai_action(event)
	_emit("ai_profile", "event.ai_profile", {"actions": total_actions, "path_queries": last_ai_path_queries, "action_budget": enemy_ai.action_budget_per_tick + party_ai.action_budget_per_tick})

func _emit_ai_action(event: Dictionary) -> void:
	var message_key := "event.ai_wait"
	match str(event.get("action", "")):
		"move":
			message_key = "event.ai_advance"
		"attack":
			message_key = "event.ai_attack"
			if bool(event.get("target_defeated", false)):
				message_key = "event.ai_target_defeated"
		"lethal_warning":
			message_key = "event.ai_lethal_warning"
		"cast":
			message_key = "event.ai_cast"
	_emit("ai_action", message_key, event)
	for nested in event.get("events", []):
		_emit(str(nested.get("type", "ability_event")), "event." + str(nested.get("type", "ability_event")), nested)
	var defeated = mission_state.units_by_id.get(str(event.get("target_id", "")))
	if bool(event.get("target_downed", false)) and defeated != null:
		_emit("hero_downed", "event.hero_downed", {"actor_id": str(event.get("actor_id", "")), "target_id": str(event.get("target_id", ""))})
	if bool(event.get("target_defeated", false)) and defeated != null and defeated.kind == "enemy":
		_emit("enemy_defeated", "event.enemy_defeated", {"actor_id": str(event.get("actor_id", "")), "target_id": str(event.get("target_id", ""))})
	elif bool(event.get("target_defeated", false)) and defeated != null and defeated.kind == "hero":
		_emit("hero_defeated", "event.hero_defeated", {"actor_id": str(event.get("actor_id", "")), "target_id": str(event.get("target_id", ""))})

func _evaluate_mission_state() -> void:
	if mission_state.terminal_state != "ongoing":
		return
	var living_heroes := 0
	var living_enemies := 0
	for unit in mission_state.units_by_id.values():
		if unit.kind == "hero" and unit.downed:
			continue  # downed alone = defeat (package E)
		if not unit.is_alive():
			continue
		if unit.kind == "hero":
			living_heroes += 1
		elif unit.kind == "enemy" and not unit.dormant:
			# Off-map script enemies still count: the script may return
			# them, so eliminate-all must not end the mission early.
			living_enemies += 1
	var machine = mission_state.get("script_machine")
	var script_outcome := str(machine.get("outcome")) if machine != null else ""
	var defeated := false
	if script_outcome == "defeat":
		defeated = true
	elif mission_state.defeat_rule == "no_living_heroes" and living_heroes == 0:
		defeated = true
	elif mission_state.defeat_rule == "protected_dies" and (living_heroes == 0 or mission_state.protected_unit_dead()):
		defeated = true
	elif mission_state.defeat_rule == "script" and living_heroes == 0:
		defeated = true
	if defeated:
		mission_state.terminal_state = "defeat"
		_emit("mission_defeat", "event.mission_defeat", {"mission_id": mission_state.id})
		return
	var victorious := script_outcome == "victory"
	match mission_state.victory_rule:
		"script":
			victorious = script_outcome == "victory"
		"eliminate_all_enemies":
			victorious = living_enemies == 0 and mission_state.pending_wave_count() == 0
		"survive_waves":
			victorious = living_enemies == 0 and mission_state.pending_wave_count() == 0
		"caravan_arrives":
			victorious = mission_state.route_arrived("caravan")
		"escort_arrives":
			victorious = mission_state.route_arrived("escort")
		"quest_complete":
			victorious = not mission_state.quest_states_by_id.is_empty()
			for quest in mission_state.quest_states_by_id.values():
				if not quest.complete:
					victorious = false
	victorious = victorious or script_outcome == "victory"
	if victorious:
		mission_state.terminal_state = "victory"
		TownSystemScript.inn_objectives_on_victory(mission_state.campaign)
		var completion: Dictionary = mission_state.campaign.complete_mission(mission_state.id, mission_state.reward_id)
		_emit("mission_victory", "event.mission_victory", {"mission_id": mission_state.id, "reward_id": mission_state.reward_id, "reward_granted": bool(completion.get("reward_granted", false)), "completed_now": bool(completion.get("completed_now", false))})

func _emit(event_type: String, message_key: String, details: Dictionary = {}) -> void:
	if event_type == "enemy_defeated":
		var defeated = mission_state.units_by_id.get(str(details.get("target_id", "")))
		if defeated != null and defeated.kind == "enemy" and not defeated.looted:
			defeated.looted = true
			if defeated.died_tick < 0:
				defeated.died_tick = tick_count
			var kill_form := str(defeated.form) if not str(defeated.form).is_empty() else str(defeated.kind)
			mission_state.campaign.bestiary_kills[kill_form] = int(mission_state.campaign.bestiary_kills.get(kill_form, 0)) + 1
			var loot_gold: int = 4 + defeated.grade * 3 + (12 if defeated.is_boss else 0)
			mission_state.campaign.gold += loot_gold
			details = details.duplicate()
			details["loot_gold"] = loot_gold
	var event := {"type": event_type, "message_key": message_key, "tick": tick_count}
	for key in details.keys():
		event[key] = details[key]
	event_emitted.emit(event)
	for quest_event in mission_state.apply_triggers(event):
		_emit_raw(quest_event)

func _emit_raw(event: Dictionary) -> void:
	var event_type := str(event.get("type", ""))
	var message_key := "event.quest_progress_updated" if event_type == "quest_stage_changed" else "event." + event_type
	var complete_event := {"message_key": message_key, "tick": tick_count}
	for key in event.keys():
		complete_event[key] = event[key]
	event_emitted.emit(complete_event)

func _handle_attack_order(unit_id: String, target_unit_id: String) -> void:
	var unit = mission_state.units_by_id.get(unit_id)
	var target = mission_state.units_by_id.get(target_unit_id)
	if unit == null or unit.kind != "hero" or not unit.is_alive() or target == null or target.kind != "enemy" or not target.is_alive() or target.off_map:
		_emit("command_rejected", "event.move_select_hero")
		return
	if not is_party_active(unit_id):
		_emit("command_rejected", "event.command_inactive_hero", {"unit_id": unit_id})
		return
	pending_paths.erase(unit_id)
	pending_destinations.erase(unit_id)
	orders[unit_id] = {"type": "attack", "target_id": target_unit_id}
	target.alerted = true
	_emit("attack_ordered", "event.attack_ordered", {"unit_id": unit_id, "target_id": target_unit_id})

func _handle_attack_move(unit_id: String, target_value: Variant) -> void:
	var unit = mission_state.units_by_id.get(unit_id)
	if unit == null or unit.kind != "hero" or not unit.is_alive() or not is_party_active(unit_id):
		_emit("command_rejected", "event.move_select_hero")
		return
	var target_cell := Vector2i(-1, -1)
	if typeof(target_value) == TYPE_VECTOR2I:
		target_cell = target_value
	elif typeof(target_value) == TYPE_ARRAY and target_value.size() >= 2:
		target_cell = Vector2i(int(target_value[0]), int(target_value[1]))
	if not mission_state.grid.is_walkable(target_cell, unit.id):
		target_cell = mission_state.grid.find_nearest_walkable(target_cell, 4, unit.id)
	if target_cell == Vector2i(-1, -1):
		_emit("command_rejected", "event.move_no_path", {"target_cell": target_cell})
		return
	orders[unit_id] = {"type": "attack_move", "target_cell": target_cell}
	var path: Array[Vector2i] = mission_state.grid.find_path(unit.cell, target_cell, unit.id)
	if path.size() > 1:
		pending_paths[unit_id] = path.slice(1)
		pending_destinations[unit_id] = target_cell
	_emit("attack_move_ordered", "event.attack_move_ordered", {"unit_id": unit_id, "target_cell": target_cell})

func _handle_stop(unit_id: String) -> void:
	pending_paths.erase(unit_id)
	pending_destinations.erase(unit_id)
	blocked_waits.erase(unit_id)
	orders.erase(unit_id)
	_emit("move_stopped", "event.move_stopped", {"unit_id": unit_id})

func _process_orders() -> void:
	for unit_id in orders.keys():
		var order: Dictionary = orders[unit_id]
		var unit = mission_state.units_by_id.get(str(unit_id))
		if unit == null or not unit.is_alive():
			orders.erase(unit_id)
			continue
		match str(order.get("type", "")):
			"attack":
				var target = mission_state.units_by_id.get(str(order.get("target_id", "")))
				if target == null or not target.is_alive():
					orders.erase(unit_id)
			"cast_move":
				var cast_target: Vector2i = order.get("target_cell", unit.cell)
				var checked: Dictionary = AbilityResolverScript.preview(mission_state, str(unit_id), str(order.get("ability_id", "")), cast_target)
				if bool(checked.get("ok", false)):
					orders.erase(unit_id)
					pending_paths.erase(unit_id)
					pending_destinations.erase(unit_id)
					_handle_cast_ability(str(unit_id), str(order.get("ability_id", "")), cast_target)
				elif str(checked.get("reason_key", "")) not in ["ability.error.out_of_range", "ability.error.line_of_sight_blocked"]:
					orders.erase(unit_id)
					_emit("command_rejected", "event.ability_rejected", {"unit_id": unit_id, "ability_id": str(order.get("ability_id", "")), "target_cell": cast_target, "reason_key": str(checked.get("reason_key", "ability.error.invalid_target"))})
				elif not pending_paths.has(unit_id):
					var attempts := int(order.get("attempts", 0)) + 1
					order["attempts"] = attempts
					orders[unit_id] = order
					if attempts > 3 or not _path_toward_cast(unit, cast_target):
						orders.erase(unit_id)
						_emit("command_rejected", "event.ability_rejected", {"unit_id": unit_id, "ability_id": str(order.get("ability_id", "")), "target_cell": cast_target, "reason_key": "ability.error.out_of_range"})
			"attack_move":
				var destination: Vector2i = order.get("target_cell", unit.cell)
				if _enemy_within(unit, 6) and pending_paths.has(unit_id):
					# Pause the advance and fight; _process_orders resumes it
					# once no hostile is near.
					pending_paths.erase(unit_id)
					pending_destinations.erase(unit_id)
				elif unit.cell == destination and not pending_paths.has(unit_id):
					orders.erase(unit_id)
				elif not pending_paths.has(unit_id) and not _enemy_within(unit, 6):
					var path: Array[Vector2i] = mission_state.grid.find_path(unit.cell, destination, unit.id)
					if path.size() > 1:
						pending_paths[unit_id] = path.slice(1)
						pending_destinations[unit_id] = destination
					else:
						orders.erase(unit_id)

func _enemy_within(unit: Variant, radius: int) -> bool:
	for other in mission_state.all_units_sorted():
		if other.kind == "enemy" and other.is_alive() and not other.off_map and not other.dormant and GridMath.manhattan_distance(unit.cell, other.cell) <= radius:
			return true
	return false

func _on_unit_arrived(unit_id: String) -> void:
	var order: Dictionary = orders.get(unit_id, {})
	if str(order.get("type", "")) == "open_chest":
		orders.erase(unit_id)
		_handle_open_chest(unit_id, order.get("target_cell", Vector2i(-1, -1)))
	elif str(order.get("type", "")) == "interact":
		orders.erase(unit_id)
		_handle_interaction(unit_id, str(order.get("target_unit_id", "")))
	elif str(order.get("type", "")) == "attack_move":
		orders.erase(unit_id)

func _nearest_adjacent_cell(actor: Variant, target: Variant) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_path_size := 1 << 30
	for offset in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]:
		var cell: Vector2i = target.cell + offset
		if not mission_state.grid.is_walkable(cell, actor.id):
			continue
		var path: Array[Vector2i] = mission_state.grid.find_path(actor.cell, cell, actor.id)
		if not path.is_empty() and path.size() < best_path_size:
			best_path_size = path.size()
			best = cell
	return best
