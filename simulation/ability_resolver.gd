class_name AbilityResolver
extends RefCounted

static func preview(mission_state: Variant, actor_id: String, ability_id: String, target_cell: Vector2i) -> Dictionary:
	var checked := _validate(mission_state, actor_id, ability_id, target_cell)
	if not bool(checked.get("ok", false)):
		return {"ok": false, "reason": str(checked.get("reason", "Invalid ability target.")), "reason_key": str(checked.get("reason_key", "ability.error.invalid_target")), "ability_id": ability_id, "target_cell": target_cell}
	return {
		"ok": true,
		"ability_id": ability_id,
		"target_cell": target_cell,
		"affected_cells": checked.affected_cells,
		"affected_unit_ids": checked.affected_unit_ids,
		"primary_target_id": checked.get("primary_target_id", ""),
		"chain_target_id": checked.get("chain_target_id", "")
	}

static func resolve(mission_state: Variant, actor_id: String, ability_id: String, target_cell: Vector2i, tick: int) -> Dictionary:
	var checked := _validate(mission_state, actor_id, ability_id, target_cell)
	if not bool(checked.get("ok", false)):
		return {"ok": false, "reason": str(checked.get("reason", "Invalid ability target.")), "reason_key": str(checked.get("reason_key", "ability.error.invalid_target")), "events": []}

	var actor = mission_state.units_by_id[actor_id]
	var ability: AbilityDef = mission_state.abilities_by_id[ability_id]
	var effect: EffectDef = mission_state.effects_by_id[ability.effect_id]
	actor.resource_points -= ability.resource_cost
	actor.cooldowns_by_ability[ability_id] = ability.cooldown_ticks
	var events: Array[Dictionary] = []
	var chain_target_id := str(checked.get("chain_target_id", ""))
	var primary_target_id := str(checked.get("primary_target_id", ""))
	var cast_id := "%s:%s:%d" % [actor_id, ability_id, tick]
	for target_id in checked.affected_unit_ids:
		var target = mission_state.units_by_id.get(str(target_id))
		if target == null or not target.is_alive():
			continue
		var before_hp: int = target.hp
		var hit_damage: int = effect.damage
		if target.id == chain_target_id:
			hit_damage = roundi(float(effect.damage) * float(ability.chain_damage_percent) / 100.0)
		target.hp = maxi(0, target.hp - hit_damage)
		var damage_dealt: int = before_hp - int(target.hp)
		if damage_dealt > 0:
			var hit_event: Dictionary = {"type": "ability_hit", "actor_id": actor_id, "target_id": target.id, "ability_id": ability_id, "damage": damage_dealt, "hp": target.hp, "max_hp": target.max_hp, "tick": tick, "cast_id": cast_id, "cast_target_cell": target_cell}
			if target.id == chain_target_id:
				hit_event["visual_source_id"] = primary_target_id
			events.append(hit_event)
		if not effect.status_id.is_empty() and effect.status_duration_ticks > 0:
			var status_duration := effect.status_duration_ticks
			if target.is_boss and effect.boss_status_duration_ticks > 0:
				status_duration = effect.boss_status_duration_ticks
			target.apply_status(effect.status_id, status_duration, effect.status_magnitude)
			events.append({"type": "status_applied", "actor_id": actor_id, "target_id": target.id, "ability_id": ability_id, "status_id": effect.status_id, "duration_ticks": status_duration, "magnitude": effect.status_magnitude, "tick": tick})
		if not target.is_alive():
			mission_state.grid.remove_unit(target.id, target.cell)
			events.append({"type": "enemy_defeated", "actor_id": actor_id, "target_id": target.id, "ability_id": ability_id, "tick": tick})
	return {"ok": true, "events": events, "affected_unit_ids": checked.affected_unit_ids, "resource_remaining": actor.resource_points, "cooldown_ticks": ability.cooldown_ticks}

static func _validate(mission_state: Variant, actor_id: String, ability_id: String, target_cell: Vector2i) -> Dictionary:
	var actor = mission_state.units_by_id.get(actor_id)
	if actor == null or actor.kind != "hero" or not actor.is_alive():
		return _failure("A living hero is required.")
	if not mission_state.abilities_by_id.has(ability_id) or not actor.ability_ids.has(ability_id):
		return _failure("The hero does not know this ability.")
	var ability: AbilityDef = mission_state.abilities_by_id[ability_id]
	var is_ground_targeted := ability.target_mode == "ground_cell"
	if ability.target_mode != "enemy_unit" and not is_ground_targeted:
		return _failure("Unsupported target mode.")
	if is_ground_targeted and ability.aoe_radius <= 0:
		return _failure("Unsupported target mode.")
	if not mission_state.grid.is_in_bounds(target_cell):
		return _failure("Target is outside the map.")
	var primary_target = mission_state.unit_at(target_cell)
	if not is_ground_targeted:
		if ability.aoe_radius <= 0 and (primary_target == null or primary_target.kind != "enemy" or not primary_target.is_alive()):
			return _failure("Choose a living hostile target.")
		if ability.aoe_radius > 0 and primary_target != null and (primary_target.kind != "enemy" or not primary_target.is_alive()):
			return _failure("Choose a living hostile target.")
	if GridMath.manhattan_distance(actor.cell, target_cell) > ability.range_cells:
		return _failure("Target is out of range.")
	if ability.requires_line_of_sight and not GridMath.has_line_of_sight(actor.cell, target_cell, mission_state.grid.blocked_cells):
		return _failure("Line of sight is blocked.")
	if actor.resource_points < ability.resource_cost:
		return _failure("Not enough resource points.")
	if int(actor.cooldowns_by_ability.get(ability_id, 0)) > 0:
		return _failure("Ability is on cooldown.")
	var affected_cells: Array[Vector2i] = []
	var affected_unit_ids: Array[String] = []
	var chain_target_id := ""
	var primary_target_id := str(primary_target.id) if primary_target != null else ""
	if ability.aoe_radius > 0:
		for y_offset in range(-ability.aoe_radius, ability.aoe_radius + 1):
			for x_offset in range(-ability.aoe_radius, ability.aoe_radius + 1):
				if absi(x_offset) + absi(y_offset) > ability.aoe_radius:
					continue
				var cell := target_cell + Vector2i(x_offset, y_offset)
				if mission_state.grid.is_in_bounds(cell):
					affected_cells.append(cell)
		for unit in mission_state.all_units_sorted():
			if unit.kind == "enemy" and unit.is_alive() and affected_cells.has(unit.cell):
				affected_unit_ids.append(unit.id)
	else:
		affected_cells.append(target_cell)
		affected_unit_ids.append(primary_target.id)
		if ability.chain_radius_cells > 0.0 and ability.chain_damage_percent > 0:
			var chain_target = _nearest_chain_target(mission_state, primary_target, ability.chain_radius_cells)
			if chain_target != null:
				chain_target_id = str(chain_target.id)
				affected_unit_ids.append(chain_target_id)
				affected_cells.append(chain_target.cell)
	if affected_unit_ids.is_empty():
		return _failure("No living hostile units are affected.")
	return {"ok": true, "affected_cells": affected_cells, "affected_unit_ids": affected_unit_ids, "primary_target_id": primary_target_id, "chain_target_id": chain_target_id}

static func _nearest_chain_target(mission_state: Variant, primary_target: Variant, radius_cells: float) -> Variant:
	var nearest = null
	var nearest_distance: float = INF
	var primary_position := Vector2(primary_target.cell)
	for candidate in mission_state.all_units_sorted():
		if candidate.id == primary_target.id or candidate.kind != "enemy" or not candidate.is_alive():
			continue
		var candidate_distance: float = primary_position.distance_to(Vector2(candidate.cell))
		if candidate_distance > radius_cells:
			continue
		if candidate_distance < nearest_distance or (is_equal_approx(candidate_distance, nearest_distance) and (nearest == null or candidate.id < nearest.id)):
			nearest = candidate
			nearest_distance = candidate_distance
	return nearest

static func _failure(reason: String) -> Dictionary:
	var reason_key := "ability.error.invalid_target"
	match reason:
		"A living hero is required.":
			reason_key = "ability.error.living_hero_required"
		"The hero does not know this ability.":
			reason_key = "ability.error.unknown_ability"
		"Unsupported target mode.":
			reason_key = "ability.error.unsupported_target_mode"
		"Target is outside the map.":
			reason_key = "ability.error.target_outside_map"
		"Choose a living hostile target.":
			reason_key = "ability.error.choose_hostile"
		"Target is out of range.":
			reason_key = "ability.error.out_of_range"
		"Line of sight is blocked.":
			reason_key = "ability.error.line_of_sight_blocked"
		"Not enough resource points.":
			reason_key = "ability.error.not_enough_resource"
		"Ability is on cooldown.":
			reason_key = "ability.error.on_cooldown"
		"No living hostile units are affected.":
			reason_key = "ability.error.no_targets_affected"
	return {"ok": false, "reason": reason, "reason_key": reason_key}
