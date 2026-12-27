class_name CommandPreview
extends RefCounted

const AbilityResolverScript = preload("res://simulation/ability_resolver.gd")
const GridMathScript = preload("res://simulation/grid_math.gd")

## Builds feedback only; it never queues commands or mutates MissionState.
static func for_cell(mission_state: Variant, unit_id: String, cell: Vector2i) -> Dictionary:
	var result := {
		"kind": "invalid",
		"cell": cell,
		"status_key": "preview.invalid",
		"status_args": [],
		"path": [],
		"los": false,
		"target_id": "",
		"affected_cells": []
	}
	if mission_state == null or mission_state.grid == null:
		return result
	var actor = mission_state.units_by_id.get(unit_id)
	if actor == null or actor.kind != "hero" or not actor.is_alive():
		result.status_key = "preview.select_hero"
		return result
	if not mission_state.grid.is_in_bounds(cell):
		result.status_key = "preview.outside_map"
		return result
	var target = mission_state.unit_at(cell)
	if target != null:
		result.target_id = target.id
		if target.kind == "enemy" and target.is_alive():
			var attack := AbilityResolverScript.preview(mission_state, actor.id, "spark", target.cell)
			result.los = GridMathScript.has_line_of_sight(actor.cell, target.cell, mission_state.grid.blocked_cells)
			if bool(attack.get("ok", false)):
				result.kind = "attack"
				result.status_key = "preview.attack"
				result.affected_cells = attack.get("affected_cells", [])
			else:
				result.kind = "attack_invalid"
				result.status_key = _friendly_attack_status(str(attack.get("reason_key", "")))
			return result
		if target.kind == "npc" and target.is_alive():
			if GridMathScript.manhattan_distance(actor.cell, target.cell) <= 1 and mission_state.dialogue_for_speaker(target.id) != null:
				result.kind = "talk"
				result.status_key = "preview.talk"
			else:
				result.kind = "talk_invalid"
				result.status_key = "preview.talk_invalid"
			return result
		result.status_key = "preview.occupied"
		return result
	if mission_state.grid.is_walkable(cell, actor.id):
		var path: Array[Vector2i] = mission_state.grid.find_path(actor.cell, cell, actor.id)
		if not path.is_empty():
			result.kind = "move"
			result.status_key = "preview.move"
			result.status_args = [maxi(path.size() - 1, 0)]
			result.path = path
			return result
	result.status_key = "preview.blocked"
	return result

static func _friendly_attack_status(reason_key: String) -> String:
	match reason_key:
		"ability.error.out_of_range": return "preview.attack_out_of_range"
		"ability.error.line_of_sight_blocked": return "preview.attack_los_blocked"
		"ability.error.on_cooldown": return "preview.attack_cooldown"
		"ability.error.not_enough_resource": return "preview.attack_resource"
		_: return "preview.attack_invalid"
