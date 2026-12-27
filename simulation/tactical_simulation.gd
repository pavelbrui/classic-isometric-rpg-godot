class_name TacticalSimulation
extends RefCounted

signal event_emitted(event: Dictionary)

const AbilityResolverScript = preload("res://simulation/ability_resolver.gd")
const EnemyAIScript = preload("res://simulation/enemy_ai.gd")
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
		if str(command.get("type", "")) in ["use_ability", "cast_ability", "interact"]:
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
	var commands := queued_commands.duplicate(true)
	queued_commands.clear()
	for command in commands:
		_apply_command(command)
	moved_this_action.clear()
	_advance_pending_paths()
	if tick_count % ACTION_INTERVAL_TICKS == 0:
		_advance_enemy_ai()
	else:
		last_ai_path_queries = 0
		_emit("ai_profile", "event.ai_profile", {"actions": 0, "path_queries": 0, "action_budget": enemy_ai.action_budget_per_tick})
	_evaluate_mission_state()

func _apply_command(command: Dictionary) -> void:
	match str(command.get("type", "")):
		"move":
			_handle_move(str(command.get("unit_id", "")), command.get("target", Vector2i(-1, -1)))
		"use_ability":
			_handle_ability(str(command.get("unit_id", "")), str(command.get("target_unit_id", "")))
		"cast_ability":
			_handle_cast_ability(str(command.get("unit_id", "")), str(command.get("ability_id", "")), command.get("target_cell", Vector2i(-1, -1)))
		"interact":
			_handle_interaction(str(command.get("unit_id", "")), str(command.get("target_unit_id", "")))
		_:
			_emit("command_rejected", "event.command_unknown", {"command_type": str(command.get("type", ""))})

func _handle_move(unit_id: String, target_value: Variant) -> void:
	var unit = mission_state.units_by_id.get(unit_id)
	if unit == null or unit.kind != "hero" or not unit.is_alive():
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
	var path: Array[Vector2i] = mission_state.grid.find_path(unit.cell, target_cell, unit.id)
	if path.is_empty():
		_emit("command_rejected", "event.move_no_path", {"target_cell": target_cell})
		return
	if path.size() <= 1:
		pending_paths.erase(unit_id)
		_emit("move_complete", "event.move_already_there", {"unit_id": unit_id})
		return
	pending_paths[unit_id] = path.slice(1)
	_emit("move_started", "event.move_started", {"unit_id": unit_id, "target_cell": target_cell})

func _handle_ability(unit_id: String, target_unit_id: String) -> void:
	var target = mission_state.units_by_id.get(target_unit_id)
	var target_cell: Vector2i = Vector2i(-1, -1)
	if target != null:
		target_cell = target.cell
	_handle_cast_ability(unit_id, "spark", target_cell)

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
		_emit("command_rejected", "event.interaction_move_adjacent", {"target_unit_id": target_unit_id})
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
		var unit = mission_state.units_by_id.get(unit_id)
		if unit == null or not unit.is_alive() or unit.is_immobilized() or (unit.kind == "hero" and not is_party_active(unit_id)):
			pending_paths.erase(unit_id)
			continue
		var path: Array = pending_paths[unit_id]
		if path.is_empty():
			pending_paths.erase(unit_id)
			continue
		var next_cell: Vector2i = path[0]
		if not mission_state.grid.move_unit(unit.id, unit.cell, next_cell):
			pending_paths.erase(unit_id)
			_emit("move_stopped", "event.move_stopped", {"unit_id": unit_id})
			continue
		unit.cell = next_cell
		moved_this_action[unit_id] = true
		path.remove_at(0)
		if path.is_empty():
			pending_paths.erase(unit_id)
			_emit("move_complete", "event.move_arrived", {"unit_id": unit_id, "cell": next_cell})
		else:
			pending_paths[unit_id] = path
			_emit("unit_moved", "event.unit_moved", {"unit_id": unit_id, "cell": next_cell})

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
	_emit("ai_action", message_key, event)
	var defeated = mission_state.units_by_id.get(str(event.get("target_id", "")))
	if bool(event.get("target_defeated", false)) and defeated != null and defeated.kind == "enemy":
		_emit("enemy_defeated", "event.enemy_defeated", {"actor_id": str(event.get("actor_id", "")), "target_id": str(event.get("target_id", ""))})

func _evaluate_mission_state() -> void:
	if mission_state.terminal_state != "ongoing":
		return
	var living_heroes := 0
	var living_enemies := 0
	for unit in mission_state.units_by_id.values():
		if not unit.is_alive():
			continue
		if unit.kind == "hero":
			living_heroes += 1
		elif unit.kind == "enemy":
			living_enemies += 1
	if mission_state.defeat_rule == "no_living_heroes" and living_heroes == 0:
		mission_state.terminal_state = "defeat"
		_emit("mission_defeat", "event.mission_defeat", {"mission_id": mission_state.id})
	elif mission_state.victory_rule == "eliminate_all_enemies" and living_enemies == 0:
		mission_state.terminal_state = "victory"
		var completion: Dictionary = mission_state.campaign.complete_mission(mission_state.id, mission_state.reward_id)
		_emit("mission_victory", "event.mission_victory", {"mission_id": mission_state.id, "reward_id": mission_state.reward_id, "reward_granted": bool(completion.get("reward_granted", false)), "completed_now": bool(completion.get("completed_now", false))})

func _emit(event_type: String, message_key: String, details: Dictionary = {}) -> void:
	var event := {"type": event_type, "message_key": message_key, "tick": tick_count}
	for key in details.keys():
		event[key] = details[key]
	event_emitted.emit(event)
	for quest_event in mission_state.apply_triggers(event):
		_emit_raw(quest_event)

func _emit_raw(event: Dictionary) -> void:
	var complete_event := {"message_key": "event.quest_progress_updated", "tick": tick_count}
	for key in event.keys():
		complete_event[key] = event[key]
	event_emitted.emit(complete_event)
