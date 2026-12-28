class_name Autocast
extends RefCounted

const HeroClassesScript = preload("res://simulation/hero_classes.gd")

## Support autocast Min/Avg/Max with mana reserve (web/againrom parity).
## Casters only: non-caster heroes never autocast (engine guard).

const THRESHOLDS := {"min": 0.35, "avg": 0.55, "max": 0.75}

static func decide(caster: Variant, allies: Array, mode: String, spell_cost: int, reserve_fraction: float = 0.25) -> Dictionary:
	if mode not in THRESHOLDS or caster == null or not caster.is_alive() or not HeroClassesScript.is_caster(caster):
		return {}
	var reserve := int(round(float(caster.max_resource_points) * reserve_fraction))
	if caster.resource_points - spell_cost < reserve:
		return {}
	var threshold := float(THRESHOLDS[mode])
	var worst: Variant = null
	for ally in allies:
		if ally == null or not ally.is_alive() or ally.kind != caster.kind:
			continue
		if ally.health_fraction() < threshold and (worst == null or ally.health_fraction() < worst.health_fraction()):
			worst = ally
	if worst == null:
		return {}
	return {"caster_id": caster.id, "target_id": worst.id, "mode": mode}

## Offensive autocast (package C): pick a target cell for the chosen
## spell when enough hostiles are caught (boss counts as 3), keeping
## the shared mana reserve. Returns {} when not worth casting.
static func decide_offensive(caster: Variant, enemies: Array, ability: Variant, effect: Variant, min_targets: int, reserve_fraction: float = 0.25) -> Dictionary:
	if caster == null or not caster.is_standing() or ability == null or not HeroClassesScript.is_caster(caster) or HeroClassesScript.is_technique(str(ability.id)):
		return {}
	if caster.resource_points - int(ability.resource_cost) < int(round(float(caster.max_resource_points) * reserve_fraction)):
		return {}
	if int(caster.cooldowns_by_ability.get(str(ability.id), 0)) > 0:
		return {}
	var in_range: Array = []
	for enemy in enemies:
		if enemy == null or not enemy.is_standing() or enemy.dormant or enemy.off_map:
			continue
		if GridMath.manhattan_distance(caster.cell, enemy.cell) <= int(ability.range_cells):
			in_range.append(enemy)
	if in_range.is_empty():
		return {}
	var radius := int(ability.aoe_radius)
	var best_cell: Vector2i = in_range[0].cell
	var best_weight := -1
	for candidate in in_range:
		var weight := 0
		for enemy in in_range:
			if radius <= 0:
				weight = 3 if candidate.is_boss else 1
			elif GridMath.manhattan_distance(enemy.cell, candidate.cell) <= radius:
				weight += 3 if enemy.is_boss else 1
		if weight > best_weight:
			best_weight = weight
			best_cell = candidate.cell
	if best_weight < maxi(1, min_targets):
		return {}
	return {"caster_id": caster.id, "ability_id": str(ability.id), "target_cell": best_cell, "caught": best_weight}
