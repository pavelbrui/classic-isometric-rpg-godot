class_name AbilityResolver
extends RefCounted

const HeroClassesScript = preload("res://simulation/hero_classes.gd")

## Faction-relative ability resolution: heroes and enemy casters use the
## same path. "enemy_unit" means hostile to the caster, "ally_unit" means
## same kind as the caster (self allowed), "ground_cell" hits hostiles in
## the area — or allies when the effect heals (renewal).

static func _is_hostile(actor: Variant, unit: Variant) -> bool:
	return unit != null and unit.is_alive() and not unit.off_map and unit.kind in ["hero", "enemy"] and unit.kind != actor.kind

static func _is_ally(actor: Variant, unit: Variant) -> bool:
	return unit != null and (unit.is_alive() or unit.downed) and not unit.off_map and unit.kind == actor.kind

static func preview(mission_state: Variant, actor_id: String, ability_id: String, target_cell: Vector2i, options: Dictionary = {}) -> Dictionary:
	var checked := _validate(mission_state, actor_id, ability_id, target_cell, options)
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

static func resolve(mission_state: Variant, actor_id: String, ability_id: String, target_cell: Vector2i, tick: int, options: Dictionary = {}) -> Dictionary:
	var checked := _validate(mission_state, actor_id, ability_id, target_cell, options)
	if not bool(checked.get("ok", false)):
		return {"ok": false, "reason": str(checked.get("reason", "Invalid ability target.")), "reason_key": str(checked.get("reason_key", "ability.error.invalid_target")), "events": []}

	var actor = mission_state.units_by_id[actor_id]
	var ability: AbilityDef = mission_state.abilities_by_id[ability_id]
	var effect: EffectDef = mission_state.effects_by_id[ability.effect_id]
	var from_scroll := bool(options.get("from_scroll", false))
	var power := clampf(float(options.get("power", 1.0)), 0.5, 3.0)
	var is_martial: bool = str(ability.school) == "martial"
	if not is_martial and actor.has_status("mage_power"):
		power *= 1.25
	if not is_martial and actor.kind == "hero":
		power *= 1.0 + float(mission_state.enchant_totals(actor.id).get("magic_power", 0.0)) * 0.004
	if actor.has_status("blessed"):
		power *= 1.15
	if actor.has_status("cursed"):
		power *= 0.75
	if not from_scroll:
		actor.resource_points -= ability.resource_cost
		actor.cooldowns_by_ability[ability_id] = ability.cooldown_ticks
	var events: Array[Dictionary] = []
	# Package C ultimates with bespoke resolution.
	if ability_id == "wall_of_earth":
		var cells: Array = checked.get("wall_cells", [])
		var raised: int = mission_state.raise_wall(cells, power)
		events.append({"type": "wall_raised", "actor_id": actor_id, "ability_id": ability_id,
			"cells": cells, "segments": raised, "tick": tick})
		return {"ok": true, "events": events, "affected_unit_ids": [], "resource_remaining": actor.resource_points, "cooldown_ticks": ability.cooldown_ticks}
	if ability_id == "animate_dead":
		var raised_unit: Dictionary = mission_state.animate_dead(actor, target_cell, tick, power)
		if not bool(raised_unit.get("ok", false)):
			if not from_scroll:
				actor.resource_points += ability.resource_cost
				actor.cooldowns_by_ability.erase(ability_id)
			return {"ok": false, "reason": str(raised_unit.get("reason", "no_corpse")), "reason_key": "ability.error.no_targets_affected", "events": []}
		events.append({"type": "unit_summoned", "actor_id": actor_id, "target_id": str(raised_unit.summon_id),
			"ability_id": ability_id, "form": str(raised_unit.form), "tick": tick})
		return {"ok": true, "events": events, "affected_unit_ids": [str(raised_unit.summon_id)], "resource_remaining": actor.resource_points, "cooldown_ticks": ability.cooldown_ticks}
	if ability_id == "blizzard":
		mission_state.blizzard_zones.append({"cell": target_cell, "radius": maxi(1, ability.aoe_radius),
			"ticks_left": int(round(100.0 * clampf(power, 0.7, 1.5))), "next_tick": tick + 11,
			"damage": int(round(float(effect.damage) * power)), "caster_id": actor_id})
		events.append({"type": "blizzard_started", "actor_id": actor_id, "ability_id": ability_id,
			"target_cell": target_cell, "tick": tick})
	var chain_target_id := str(checked.get("chain_target_id", ""))
	var primary_target_id := str(checked.get("primary_target_id", ""))
	var cast_id := "%s:%s:%d" % [actor_id, ability_id, tick]
	var total_damage := 0
	var prismatic_index := 0
	for target_id in checked.affected_unit_ids:
		var target = mission_state.units_by_id.get(str(target_id))
		if target == null or (not target.is_alive() and not target.downed):
			continue
		var before_hp: int = target.hp
		var hit_damage: int = int(round(float(effect.damage) * power))
		if target.kind == "hero" and hit_damage > 0:
			var resist := float(mission_state.enchant_totals(target.id).get("resist", {}).get(str(ability.school), 0.0))
			if resist > 0.0:
				hit_damage = maxi(1, int(round(float(hit_damage) * (1.0 - minf(resist, 75.0) / 100.0))))
		if target.id == chain_target_id:
			hit_damage = roundi(float(hit_damage) * float(ability.chain_damage_percent) / 100.0)
		if ability_id == "prismatic_spray":
			hit_damage = int(round(float(hit_damage) * maxf(0.55, 1.0 - 0.075 * float(prismatic_index))))
			prismatic_index += 1
		var outcome := "alive"
		if target.kind == "hero" and hit_damage > 0:
			outcome = mission_state.apply_hero_damage(target, hit_damage)
		else:
			target.hp = maxi(0, target.hp - hit_damage)
			outcome = "dead" if not target.is_alive() else "alive"
		var damage_dealt: int = before_hp - int(target.hp)
		total_damage += damage_dealt
		if damage_dealt > 0:
			var hit_event: Dictionary = {"type": "ability_hit", "actor_id": actor_id, "target_id": target.id, "ability_id": ability_id, "damage": damage_dealt, "hp": target.hp, "max_hp": target.max_hp, "tick": tick, "cast_id": cast_id, "cast_target_cell": target_cell}
			if target.id == chain_target_id:
				hit_event["visual_source_id"] = primary_target_id
			events.append(hit_event)
		if effect.heal > 0 and (target.is_alive() or target.downed):
			var healed := mini(int(round(float(effect.heal) * power)), target.max_hp - target.hp)
			if healed > 0 and target.downed and target.hp + healed > 0:
				target.downed = false
				target.downed_ticks_left = 0
			if healed > 0:
				target.hp += healed
				events.append({"type": "ability_heal", "actor_id": actor_id, "target_id": target.id, "ability_id": ability_id, "healed": healed, "hp": target.hp, "max_hp": target.max_hp, "tick": tick, "cast_id": cast_id, "cast_target_cell": target_cell})
		if effect.status_id == "blessed" and mission_state.release_charm(target):
			events.append({"type": "charm_broken", "actor_id": actor_id, "target_id": target.id, "ability_id": ability_id, "tick": tick})
		if not effect.status_id.is_empty() and effect.status_duration_ticks > 0 and target.is_alive():
			var status_duration := effect.status_duration_ticks
			if target.is_boss and effect.boss_status_duration_ticks > 0:
				status_duration = effect.boss_status_duration_ticks
			target.apply_status(effect.status_id, status_duration, effect.status_magnitude)
			events.append({"type": "status_applied", "actor_id": actor_id, "target_id": target.id, "ability_id": ability_id, "status_id": effect.status_id, "duration_ticks": status_duration, "magnitude": effect.status_magnitude, "tick": tick})
		if outcome == "downed":
			events.append({"type": "hero_downed", "actor_id": actor_id, "target_id": target.id, "ability_id": ability_id, "tick": tick})
		if outcome == "dead":
			target.died_tick = tick
			mission_state.grid.remove_unit(target.id, target.cell)
			events.append({"type": "enemy_defeated" if target.kind == "enemy" else "hero_defeated", "actor_id": actor_id, "target_id": target.id, "ability_id": ability_id, "tick": tick})
			for unit in mission_state.all_units_sorted():
				if str(unit.charmed_by) == target.id:
					mission_state.release_charm(unit)
	if ability.aoe_radius > 0 and ability_id != "wall_of_earth":
		for cell_value in checked.affected_cells:
			if mission_state.wall_cells.has(cell_value):
				mission_state.damage_wall(cell_value, maxi(1, int(round(float(effect.damage) * power * 0.6))))
	if ability_id == "drain_life" and total_damage > 0 and actor.is_alive():
		var drained := mini(total_damage / 2, actor.max_hp - actor.hp)
		if drained > 0:
			actor.hp += drained
			events.append({"type": "ability_heal", "actor_id": actor_id, "target_id": actor_id, "ability_id": ability_id, "healed": drained, "hp": actor.hp, "max_hp": actor.max_hp, "tick": tick, "cast_id": cast_id, "cast_target_cell": target_cell})
	return {"ok": true, "events": events, "affected_unit_ids": checked.affected_unit_ids, "resource_remaining": actor.resource_points, "cooldown_ticks": ability.cooldown_ticks}

static func _validate(mission_state: Variant, actor_id: String, ability_id: String, target_cell: Vector2i, options: Dictionary = {}) -> Dictionary:
	var actor = mission_state.units_by_id.get(actor_id)
	if actor == null or actor.kind not in ["hero", "enemy"] or not actor.is_standing() or actor.off_map:
		return _failure("A living hero is required.")
	var from_scroll := bool(options.get("from_scroll", false))
	if not mission_state.abilities_by_id.has(ability_id) or (not from_scroll and not actor.ability_ids.has(ability_id)):
		return _failure("The hero does not know this ability.")
	var ability: AbilityDef = mission_state.abilities_by_id[ability_id]
	var effect: EffectDef = mission_state.effects_by_id.get(ability.effect_id)
	if effect == null:
		return _failure("Unsupported target mode.")
	if not HeroClassesScript.can_use_ability(actor, ability_id, ability, from_scroll):
		return _failure("Class cannot use this ability.")
	var is_ground_targeted := ability.target_mode == "ground_cell"
	var is_ally_targeted := ability.target_mode == "ally_unit"
	if ability.target_mode != "enemy_unit" and not is_ground_targeted and not is_ally_targeted:
		return _failure("Unsupported target mode.")
	if is_ground_targeted and ability.aoe_radius <= 0:
		return _failure("Unsupported target mode.")
	if not mission_state.grid.is_in_bounds(target_cell):
		return _failure("Target is outside the map.")
	var primary_target = mission_state.unit_at(target_cell)
	if is_ally_targeted:
		if ability.range_cells == 0:
			primary_target = actor
			target_cell = actor.cell
		elif not _is_ally(actor, primary_target):
			return _failure("Choose a living ally target.")
	elif not is_ground_targeted:
		if ability.aoe_radius <= 0 and not _is_hostile(actor, primary_target):
			return _failure("Choose a living hostile target.")
		if ability.aoe_radius > 0 and primary_target != null and not _is_hostile(actor, primary_target):
			return _failure("Choose a living hostile target.")
	if GridMath.manhattan_distance(actor.cell, target_cell) > ability.range_cells:
		return _failure("Target is out of range.")
	if ability.requires_line_of_sight and not GridMath.has_line_of_sight(actor.cell, target_cell, mission_state.grid.blocked_cells):
		return _failure("Line of sight is blocked.")
	if not from_scroll and actor.resource_points < ability.resource_cost:
		return _failure("Not enough resource points.")
	if not from_scroll and int(actor.cooldowns_by_ability.get(ability_id, 0)) > 0:
		return _failure("Ability is on cooldown.")
	var affected_cells: Array[Vector2i] = []
	var affected_unit_ids: Array[String] = []
	var effective_radius := ability.aoe_radius
	if from_scroll and float(options.get("power", 1.0)) > 1.5 and effective_radius > 0:
		effective_radius += 1
	var chain_target_id := ""
	var primary_target_id := str(primary_target.id) if primary_target != null else ""
	if effective_radius > 0:
		for y_offset in range(-effective_radius, effective_radius + 1):
			for x_offset in range(-effective_radius, effective_radius + 1):
				if absi(x_offset) + absi(y_offset) > effective_radius:
					continue
				var cell := target_cell + Vector2i(x_offset, y_offset)
				if mission_state.grid.is_in_bounds(cell):
					affected_cells.append(cell)
		var wants_allies := is_ally_targeted or (is_ground_targeted and effect.heal > 0 and effect.damage == 0)
		for unit in mission_state.all_units_sorted():
			if not affected_cells.has(unit.cell):
				continue
			if wants_allies and _is_ally(actor, unit):
				affected_unit_ids.append(unit.id)
			elif not wants_allies and _is_hostile(actor, unit):
				affected_unit_ids.append(unit.id)
	else:
		affected_cells.append(target_cell)
		affected_unit_ids.append(primary_target.id)
		if ability.chain_radius_cells > 0.0 and ability.chain_damage_percent > 0:
			var chain_target = _nearest_chain_target(mission_state, actor, primary_target, ability.chain_radius_cells)
			if chain_target != null:
				chain_target_id = str(chain_target.id)
				affected_unit_ids.append(chain_target_id)
				affected_cells.append(chain_target.cell)
	if ability_id == "prismatic_spray" and primary_target != null:
		var nearby: Array = []
		for unit in mission_state.all_units_sorted():
			if unit.id != primary_target.id and _is_hostile(actor, unit) \
					and GridMath.manhattan_distance(unit.cell, primary_target.cell) <= 3:
				nearby.append(unit)
		nearby.sort_custom(func(a, b): return GridMath.manhattan_distance(a.cell, primary_target.cell) < GridMath.manhattan_distance(b.cell, primary_target.cell))
		for unit in nearby.slice(0, 6):
			affected_unit_ids.append(unit.id)
			affected_cells.append(unit.cell)
	if affected_unit_ids.is_empty() and ability_id not in ["wall_of_earth", "animate_dead", "blizzard"]:
		return _failure("No living hostile units are affected.")
	var result := {"ok": true, "affected_cells": affected_cells, "affected_unit_ids": affected_unit_ids, "primary_target_id": primary_target_id, "chain_target_id": chain_target_id}
	if ability_id == "wall_of_earth":
		var wall_cells: Array = mission_state.wall_line_cells(actor, target_cell)
		if wall_cells.size() < 3:
			return _failure("No living hostile units are affected.")
		result["wall_cells"] = wall_cells
		result["affected_cells"] = wall_cells
	if ability_id == "animate_dead":
		var has_corpse := false
		for unit in mission_state.all_units_sorted():
			if unit.kind == "enemy" and not unit.is_alive() and not unit.corpse_used \
					and not str(unit.form).contains("dragon") \
					and GridMath.manhattan_distance(unit.cell, target_cell) <= 2:
				has_corpse = true
		if not has_corpse or mission_state.active_summons(actor.id) >= mission_state.summon_cap(actor):
			return _failure("No living hostile units are affected.")
	return result

static func _nearest_chain_target(mission_state: Variant, actor: Variant, primary_target: Variant, radius_cells: float) -> Variant:
	var nearest = null
	var nearest_distance: float = INF
	var primary_position := Vector2(primary_target.cell)
	for candidate in mission_state.all_units_sorted():
		if candidate.id == primary_target.id or not _is_hostile(actor, candidate):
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
		"Choose a living ally target.":
			reason_key = "ability.error.choose_ally"
		"Target is out of range.":
			reason_key = "ability.error.out_of_range"
		"Line of sight is blocked.":
			reason_key = "ability.error.line_of_sight_blocked"
		"Not enough resource points.":
			reason_key = "ability.error.not_enough_resource"
		"Ability is on cooldown.":
			reason_key = "ability.error.on_cooldown"
		"Class cannot use this ability.":
			reason_key = "ability.error.class_restricted"
		"No living hostile units are affected.":
			reason_key = "ability.error.no_targets_affected"
	return {"ok": false, "reason": reason, "reason_key": reason_key}
