class_name EnemyAI
extends RefCounted

var action_budget_per_tick: int = 4
var path_cache: Dictionary = {}
var last_path_queries: int = 0
var last_actions: int = 0
var lethal_attack_warnings: Dictionary = {}

const PARTY_ENGAGEMENT_RANGE_CELLS := 8
const MAX_HOSTILE_ATTACKS_PER_ACTION := 1

func advance(simulation: Variant) -> Array[Dictionary]:
	var mission_state = simulation.mission_state
	var events: Array[Dictionary] = []
	last_path_queries = 0
	last_actions = 0
	var attacks_this_action := 0
	var budget := maxi(action_budget_per_tick, 0)
	for enemy in mission_state.all_units_sorted():
		if budget <= 0:
			break
		if enemy.kind != "enemy" or not enemy.is_alive():
			continue
		if enemy.is_immobilized():
			cancel_unit_action(enemy.id)
			continue
		var target = _nearest_living_hero(mission_state, enemy)
		if target == null:
			break
		var action_event: Dictionary
		if GridMath.manhattan_distance(enemy.cell, target.cell) <= enemy.range_cells and GridMath.has_line_of_sight(enemy.cell, target.cell, mission_state.grid.blocked_cells):
			if attacks_this_action >= MAX_HOSTILE_ATTACKS_PER_ACTION:
				continue
			var warning_event := _lethal_attack_warning(enemy, target, mission_state, simulation.tick_count)
			if not warning_event.is_empty():
				events.append(warning_event)
				last_actions += 1
				return events
			action_event = _attack(enemy, target, mission_state, simulation.tick_count)
			if str(action_event.get("action", "")) == "attack":
				attacks_this_action += 1
				lethal_attack_warnings.erase(_lethal_attack_warning_key(enemy, target))
		else:
			action_event = _move_toward(enemy, target, mission_state, simulation.tick_count)
		if not action_event.is_empty():
			events.append(action_event)
			last_actions += 1
			budget -= 1
	return events

func cancel_unit_action(unit_id: String) -> void:
	path_cache.erase(unit_id)
	var warning_prefix := "%s:" % unit_id
	for warning_key in lethal_attack_warnings.keys():
		if str(warning_key).begins_with(warning_prefix):
			lethal_attack_warnings.erase(warning_key)

func advance_party(simulation: Variant) -> Array[Dictionary]:
	var mission_state = simulation.mission_state
	var events: Array[Dictionary] = []
	last_path_queries = 0
	last_actions = 0
	var budget := mini(maxi(action_budget_per_tick, 0), mission_state.party_ids.size())
	for hero_id_value in mission_state.party_ids:
		if budget <= 0:
			break
		var hero_id := str(hero_id_value)
		if not simulation.is_party_active(hero_id):
			continue
		var hero = mission_state.units_by_id.get(hero_id)
		if hero == null or hero.kind != "hero" or not hero.is_alive():
			continue
		var target = _nearest_living_enemy_in_range(mission_state, hero)
		if target == null:
			path_cache.erase(hero.id)
			continue
		var action_event: Dictionary
		if GridMath.manhattan_distance(hero.cell, target.cell) <= hero.range_cells and GridMath.has_line_of_sight(hero.cell, target.cell, mission_state.grid.blocked_cells):
			action_event = _attack(hero, target, mission_state, simulation.tick_count)
		elif simulation.pending_paths.has(hero.id) or simulation.moved_this_action.has(hero.id):
			continue
		else:
			action_event = _move_toward(hero, target, mission_state, simulation.tick_count)
		if not action_event.is_empty():
			events.append(action_event)
			last_actions += 1
		budget -= 1
	return events

func _nearest_living_hero(mission_state: Variant, enemy: Variant) -> Variant:
	var best: Variant = null
	var best_distance := 2147483647
	for unit in mission_state.all_units_sorted():
		if unit.kind != "hero" or not unit.is_alive():
			continue
		var distance := GridMath.manhattan_distance(enemy.cell, unit.cell)
		if distance < best_distance or (distance == best_distance and (best == null or unit.id < best.id)):
			best = unit
			best_distance = distance
	return best

func _nearest_living_enemy_in_range(mission_state: Variant, hero: Variant) -> Variant:
	var best: Variant = null
	var best_distance := PARTY_ENGAGEMENT_RANGE_CELLS + 1
	for unit in mission_state.all_units_sorted():
		if unit.kind != "enemy" or not unit.is_alive():
			continue
		var distance := GridMath.manhattan_distance(hero.cell, unit.cell)
		if distance > PARTY_ENGAGEMENT_RANGE_CELLS:
			continue
		if distance < best_distance or (distance == best_distance and (best == null or unit.id < best.id)):
			best = unit
			best_distance = distance
	return best

func _lethal_attack_warning(enemy: Variant, target: Variant, mission_state: Variant, tick: int) -> Dictionary:
	if target.kind != "hero" or int(enemy.cooldowns_by_ability.get("basic_attack", 0)) > 0:
		return {}
	var armor_bonus: int = mission_state.armor_bonus_for(target.id)
	var incoming_damage := maxi(enemy.damage - armor_bonus, 1)
	var warning_key := _lethal_attack_warning_key(enemy, target)
	if incoming_damage < target.hp:
		lethal_attack_warnings.erase(warning_key)
		return {}
	if lethal_attack_warnings.has(warning_key):
		return {}
	lethal_attack_warnings[warning_key] = true
	return {
		"type": "ai_action",
		"action": "lethal_warning",
		"actor_id": enemy.id,
		"target_id": target.id,
		"damage": mini(incoming_damage, target.hp),
		"tick": tick
	}

func _lethal_attack_warning_key(enemy: Variant, target: Variant) -> String:
	return "%s:%s" % [str(enemy.id), str(target.id)]

func _attack(enemy: Variant, target: Variant, mission_state: Variant, tick: int) -> Dictionary:
	var cooldown_key := "basic_attack"
	if int(enemy.cooldowns_by_ability.get(cooldown_key, 0)) > 0:
		return {"type": "ai_action", "action": "wait", "actor_id": enemy.id, "target_id": target.id, "tick": tick}
	var armor_bonus: int = mission_state.armor_bonus_for(target.id) if target.kind == "hero" else 0
	var damage := mini(maxi(enemy.damage - armor_bonus, 1), target.hp)
	target.hp = maxi(0, target.hp - damage)
	enemy.cooldowns_by_ability[cooldown_key] = 20
	var event := {"type": "ai_action", "action": "attack", "actor_id": enemy.id, "target_id": target.id, "damage": damage, "armor_bonus": armor_bonus, "tick": tick}
	if not target.is_alive():
		mission_state.grid.remove_unit(target.id, target.cell)
		event["target_defeated"] = true
	return event

func _move_toward(enemy: Variant, target: Variant, mission_state: Variant, tick: int) -> Dictionary:
	var grid = mission_state.grid
	var cached: Dictionary = path_cache.get(enemy.id, {})
	var valid_cache: bool = not cached.is_empty() \
		and str(cached.get("target_id", "")) == target.id \
		and Vector2i(cached.get("target_cell", Vector2i(-1, -1))) == target.cell \
		and int(cached.get("blocking_revision", -1)) == grid.blocking_revision
	var path: Array = cached.get("path", [])
	if valid_cache and path.is_empty():
		valid_cache = false
	if valid_cache and not grid.is_walkable(path[0], enemy.id):
		valid_cache = false
	if not valid_cache:
		var goal := _nearest_open_attack_cell(enemy, target, grid)
		if goal == Vector2i(-1, -1):
			path_cache.erase(enemy.id)
			return {"type": "ai_action", "action": "wait", "actor_id": enemy.id, "target_id": target.id, "tick": tick}
		last_path_queries += 1
		var complete_path: Array[Vector2i] = grid.find_path(enemy.cell, goal, enemy.id)
		if complete_path.size() <= 1:
			path_cache.erase(enemy.id)
			return {"type": "ai_action", "action": "wait", "actor_id": enemy.id, "target_id": target.id, "tick": tick}
		path = complete_path.slice(1)
	var next_cell: Vector2i = path[0]
	if not grid.move_unit(enemy.id, enemy.cell, next_cell):
		path_cache.erase(enemy.id)
		return {"type": "ai_action", "action": "wait", "actor_id": enemy.id, "target_id": target.id, "tick": tick}
	enemy.cell = next_cell
	path.remove_at(0)
	if path.is_empty():
		path_cache.erase(enemy.id)
	else:
		path_cache[enemy.id] = {"target_id": target.id, "target_cell": target.cell, "blocking_revision": grid.blocking_revision, "path": path}
	return {"type": "ai_action", "action": "move", "actor_id": enemy.id, "target_id": target.id, "cell": next_cell, "tick": tick}

func _nearest_open_attack_cell(enemy: Variant, target: Variant, grid: Variant) -> Vector2i:
	var candidates: Array[Vector2i] = []
	var max_range := maxi(enemy.range_cells, 1)
	for y_offset in range(-max_range, max_range + 1):
		for x_offset in range(-max_range, max_range + 1):
			if absi(x_offset) + absi(y_offset) > max_range:
				continue
			if x_offset == 0 and y_offset == 0:
				continue
			var cell: Vector2i = target.cell + Vector2i(x_offset, y_offset)
			if grid.is_walkable(cell, enemy.id) and GridMath.has_line_of_sight(cell, target.cell, grid.blocked_cells):
				candidates.append(cell)
	candidates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var distance_a := GridMath.manhattan_distance(enemy.cell, a)
		var distance_b := GridMath.manhattan_distance(enemy.cell, b)
		if distance_a == distance_b:
			if a.y == b.y:
				return a.x < b.x
			return a.y < b.y
		return distance_a < distance_b
	)
	return candidates[0] if not candidates.is_empty() else Vector2i(-1, -1)
