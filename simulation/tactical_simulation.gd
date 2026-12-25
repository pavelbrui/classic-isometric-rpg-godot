class_name TacticalSimulation
extends RefCounted

signal event_emitted(event: Dictionary)

const AbilityResolverScript = preload("res://simulation/ability_resolver.gd")
const EnemyAIScript = preload("res://simulation/enemy_ai.gd")
const TICK_RATE := 20.0
const MAX_CATCH_UP_STEPS := 8

var mission_state: Variant
var accumulator: float = 0.0
var tick_count: int = 0
var queued_commands: Array[Dictionary] = []
var pending_paths: Dictionary = {}
var enemy_ai: RefCounted
var last_ai_path_queries: int = 0

func _init(state: Variant = null) -> void:
	mission_state = state
	enemy_ai = EnemyAIScript.new()

func queue_command(command: Dictionary) -> void:
	queued_commands.append(command.duplicate(true))

func advance(delta: float) -> void:
	if delta <= 0.0:
		return
	accumulator = minf(accumulator + delta, (1.0 / TICK_RATE) * float(MAX_CATCH_UP_STEPS))
	var steps := 0
	while accumulator >= 1.0 / TICK_RATE and steps < MAX_CATCH_UP_STEPS:
		step()
		accumulator -= 1.0 / TICK_RATE
		steps += 1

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
	_advance_pending_paths()
	_advance_enemy_ai()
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
			_emit("command_rejected", "Unknown command type '%s'." % str(command.get("type", "")))

func _handle_move(unit_id: String, target_value: Variant) -> void:
	var unit = mission_state.units_by_id.get(unit_id)
	if unit == null or unit.kind != "hero" or not unit.is_alive():
		_emit("command_rejected", "Select a living hero before moving.")
		return
	var target_cell := Vector2i.ZERO
	if typeof(target_value) == TYPE_VECTOR2I:
		target_cell = target_value
	elif typeof(target_value) == TYPE_ARRAY and target_value.size() >= 2:
		target_cell = Vector2i(int(target_value[0]), int(target_value[1]))
	else:
		_emit("command_rejected", "Move target is not a grid cell.")
		return
	var path: Array[Vector2i] = mission_state.grid.find_path(unit.cell, target_cell, unit.id)
	if path.is_empty():
		_emit("command_rejected", "No open path to %s." % target_cell)
		return
	if path.size() <= 1:
		pending_paths.erase(unit_id)
		_emit("move_complete", "%s is already there." % unit.display_name)
		return
	pending_paths[unit_id] = path.slice(1)
	_emit("move_started", "%s moves toward %s." % [unit.display_name, target_cell], {"unit_id": unit_id, "target_cell": target_cell})

func _handle_ability(unit_id: String, target_unit_id: String) -> void:
	var target = mission_state.units_by_id.get(target_unit_id)
	var target_cell: Vector2i = Vector2i(-1, -1)
	if target != null:
		target_cell = target.cell
	_handle_cast_ability(unit_id, "spark", target_cell)

func _handle_cast_ability(unit_id: String, ability_id: String, target_value: Variant) -> void:
	var target_cell := Vector2i(-1, -1)
	if typeof(target_value) == TYPE_VECTOR2I:
		target_cell = target_value
	elif typeof(target_value) == TYPE_ARRAY and target_value.size() >= 2:
		target_cell = Vector2i(int(target_value[0]), int(target_value[1]))
	else:
		_emit("command_rejected", "Ability target is not a grid cell.")
		return
	var result := AbilityResolverScript.resolve(mission_state, unit_id, ability_id, target_cell, tick_count)
	if not bool(result.get("ok", false)):
		_emit("command_rejected", str(result.get("reason", "Ability rejected.")), {"unit_id": unit_id, "ability_id": ability_id, "target_cell": target_cell})
		return
	for event_value in result.get("events", []):
		var event: Dictionary = event_value
		_emit(str(event.get("type", "ability_event")), _ability_event_message(event), event)

func _ability_event_message(event: Dictionary) -> String:
	var target = mission_state.units_by_id.get(str(event.get("target_id", "")))
	var actor = mission_state.units_by_id.get(str(event.get("actor_id", "")))
	var target_name: String = str(event.get("target_id", "unit"))
	var actor_name: String = str(event.get("actor_id", "unit"))
	if target != null:
		target_name = target.display_name
	if actor != null:
		actor_name = actor.display_name
	match str(event.get("type", "")):
		"ability_hit":
			return "%s hits %s for %d damage (%d/%d HP)." % [actor_name, target_name, int(event.get("damage", 0)), int(event.get("hp", 0)), int(event.get("max_hp", 0))]
		"status_applied":
			return "%s is affected by %s." % [target_name, str(event.get("status_id", "status"))]
		"enemy_defeated":
			return "%s defeats %s." % [actor_name, target_name]
	return str(event.get("type", "Ability event"))

func _handle_interaction(unit_id: String, target_unit_id: String) -> void:
	var actor = mission_state.units_by_id.get(unit_id)
	var target = mission_state.units_by_id.get(target_unit_id)
	if actor == null or actor.kind != "hero" or not actor.is_alive():
		_emit("command_rejected", "Only a living hero can interact.")
		return
	if target == null or target.kind != "npc" or not target.is_alive():
		_emit("command_rejected", "Choose a living NPC.")
		return
	if GridMath.manhattan_distance(actor.cell, target.cell) > 1:
		_emit("command_rejected", "Move next to %s to speak." % target.display_name)
		return
	var dialogue = mission_state.dialogue_for_speaker(target_unit_id)
	if dialogue == null:
		_emit("interaction", "%s has nothing new to say." % target.display_name, {"unit_id": unit_id, "target_unit_id": target_unit_id})
		return
	_emit("interaction", "%s: %s" % [target.display_name, dialogue.fallback_text], {"unit_id": unit_id, "target_unit_id": target_unit_id, "dialogue_id": dialogue.id, "text_key": dialogue.text_key})

func _advance_pending_paths() -> void:
	var unit_ids: Array = pending_paths.keys()
	unit_ids.sort()
	for unit_id_value in unit_ids:
		var unit_id := str(unit_id_value)
		var unit = mission_state.units_by_id.get(unit_id)
		if unit == null or not unit.is_alive():
			pending_paths.erase(unit_id)
			continue
		var path: Array = pending_paths[unit_id]
		if path.is_empty():
			pending_paths.erase(unit_id)
			continue
		var next_cell: Vector2i = path[0]
		if not mission_state.grid.move_unit(unit.id, unit.cell, next_cell):
			pending_paths.erase(unit_id)
			_emit("move_stopped", "%s stops because the path is blocked." % unit.display_name)
			continue
		unit.cell = next_cell
		path.remove_at(0)
		if path.is_empty():
			pending_paths.erase(unit_id)
			_emit("move_complete", "%s arrives." % unit.display_name, {"unit_id": unit_id, "cell": next_cell})
		else:
			pending_paths[unit_id] = path
			_emit("unit_moved", "%s advances to %s." % [unit.display_name, unit.cell], {"unit_id": unit_id, "cell": next_cell})

func _advance_enemy_ai() -> void:
	var events: Array[Dictionary] = enemy_ai.advance(self)
	last_ai_path_queries = enemy_ai.last_path_queries
	for event in events:
		var actor = mission_state.units_by_id.get(str(event.get("actor_id", "")))
		var target = mission_state.units_by_id.get(str(event.get("target_id", "")))
		var actor_name: String = str(event.get("actor_id", "Enemy"))
		var target_name: String = str(event.get("target_id", "target"))
		if actor != null:
			actor_name = actor.display_name
		if target != null:
			target_name = target.display_name
		var message := "%s waits." % actor_name
		match str(event.get("action", "")):
			"move":
				message = "%s advances toward %s." % [actor_name, target_name]
			"attack":
				message = "%s strikes %s for %d damage." % [actor_name, target_name, int(event.get("damage", 0))]
				if bool(event.get("target_defeated", false)):
					message = "%s is defeated by %s." % [target_name, actor_name]
		_emit("ai_action", message, event)
		if bool(event.get("target_defeated", false)):
			_emit("enemy_defeated", "%s was defeated." % target_name, {"actor_id": str(event.get("actor_id", "")), "target_id": str(event.get("target_id", ""))})
	_emit("ai_profile", "AI tick: %d actions, %d path queries." % [enemy_ai.last_actions, last_ai_path_queries], {"actions": enemy_ai.last_actions, "path_queries": last_ai_path_queries, "action_budget": enemy_ai.action_budget_per_tick})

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
		_emit("mission_defeat", "The party has been defeated.", {"mission_id": mission_state.id})
	elif mission_state.victory_rule == "eliminate_all_enemies" and living_enemies == 0:
		mission_state.terminal_state = "victory"
		var completion: Dictionary = mission_state.campaign.complete_mission(mission_state.id, mission_state.reward_id)
		_emit("mission_victory", "Mission complete.", {"mission_id": mission_state.id, "reward_id": mission_state.reward_id, "reward_granted": bool(completion.get("reward_granted", false)), "completed_now": bool(completion.get("completed_now", false))})

func _emit(event_type: String, message: String, details: Dictionary = {}) -> void:
	var event := {"type": event_type, "message": message, "tick": tick_count}
	for key in details.keys():
		event[key] = details[key]
	event_emitted.emit(event)
	for quest_event in mission_state.apply_triggers(event):
		_emit_raw(quest_event)

func _emit_raw(event: Dictionary) -> void:
	var complete_event := {"message": "Quest progress updated.", "tick": tick_count}
	for key in event.keys():
		complete_event[key] = event[key]
	event_emitted.emit(complete_event)
