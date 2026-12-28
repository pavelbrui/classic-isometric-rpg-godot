class_name EnemyAI
extends RefCounted

var action_budget_per_tick: int = 16
var path_cache: Dictionary = {}
var last_path_queries: int = 0
var last_actions: int = 0
var lethal_attack_warnings: Dictionary = {}

const PARTY_ENGAGEMENT_RANGE_CELLS := 8
const AbilityResolverScript = preload("res://simulation/ability_resolver.gd")
const HeroClassesScript = preload("res://simulation/hero_classes.gd")
const AutocastScript = preload("res://simulation/autocast.gd")
const MAX_HOSTILE_ATTACKS_PER_ACTION := 4
const PackageAScript = preload("res://simulation/package_a.gd")
const EnchantScript = preload("res://simulation/enchant.gd")
const CombatModelScript = preload("res://simulation/combat_model.gd")
const PackageEScript = preload("res://simulation/package_e.gd")
const AbilityResolverScript2 = preload("res://simulation/ability_resolver.gd")
## Seeded combat RNG: crits (package A) stay deterministic per
## simulation instance; tests can reseed or force via crit_roll_override.
var combat_rng := RandomNumberGenerator.new()
var crit_roll_override: float = -1.0

func _init() -> void:
	combat_rng.seed = 20261228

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
		if enemy.kind != "enemy" or not enemy.is_alive() or (enemy.dormant or enemy.off_map):
			continue
		if enemy.is_immobilized():
			cancel_unit_action(enemy.id)
			continue
		# Script group orders (action 6) override the default program.
		if enemy.script_order == "hold":
			var hold_target = _nearest_living_hero(mission_state, enemy)
			if hold_target != null and GridMath.manhattan_distance(enemy.cell, hold_target.cell) <= enemy.range_cells and GridMath.has_line_of_sight(enemy.cell, hold_target.cell, mission_state.grid.blocked_cells):
				if attacks_this_action < MAX_HOSTILE_ATTACKS_PER_ACTION:
					var hold_event := _attack(enemy, hold_target, mission_state, simulation.tick_count)
					if not hold_event.is_empty():
						events.append(hold_event)
						last_actions += 1
						budget -= 1
			continue
		if enemy.script_order in ["move", "attack_move"]:
			var order_goal: Vector2i = enemy.script_order_cell
			if order_goal.x < 0 or enemy.cell == order_goal:
				enemy.script_order = ""
				enemy.home_cell = enemy.cell
			else:
				var near_hero = _nearest_living_hero(mission_state, enemy)
				var hero_close: bool = near_hero != null and GridMath.cell_distance(enemy.cell, near_hero.cell) <= enemy.aggro_range
				if enemy.script_order == "move" or not hero_close:
					var order_event := _move_toward_cell(enemy, order_goal, mission_state, simulation.tick_count)
					if not order_event.is_empty() and str(order_event.get("action", "")) == "move":
						events.append(order_event)
						last_actions += 1
						budget -= 1
					continue
		if enemy.script_order in ["defend", "follow"]:
			var ward = mission_state.units_by_id.get(enemy.script_order_target_id)
			if ward != null and ward.is_alive() and GridMath.cell_distance(enemy.cell, ward.cell) > float(maxi(1, enemy.script_guard_range)):
				var ward_event := _move_toward_cell(enemy, ward.cell, mission_state, simulation.tick_count)
				if not ward_event.is_empty() and str(ward_event.get("action", "")) == "move":
					events.append(ward_event)
					last_actions += 1
					budget -= 1
				continue
		var target = _nearest_living_hero(mission_state, enemy)
		if enemy.script_order == "attack":
			var script_target = mission_state.units_by_id.get(enemy.script_order_target_id)
			if script_target != null and script_target.is_alive() and not script_target.off_map:
				target = script_target
				enemy.alerted = true
		if target == null:
			break
		var target_distance := GridMath.cell_distance(enemy.cell, target.cell)
		var engaged: bool = enemy.alerted or enemy.hp < enemy.max_hp or target_distance <= enemy.aggro_range
		if engaged and not enemy.alerted:
			enemy.alerted = true
			_alert_nearby_allies(mission_state, enemy)
		if engaged and GridMath.cell_distance(enemy.home_cell, target.cell) > enemy.leash_range and target_distance > enemy.aggro_range:
			# Guard leash (web parity): the hero left the post's territory.
			enemy.alerted = false
			engaged = false
		if not engaged:
			if not enemy.patrol_cells.is_empty():
				var patrol_goal: Vector2i = enemy.patrol_cells[enemy.patrol_index % enemy.patrol_cells.size()]
				if enemy.cell == patrol_goal:
					enemy.patrol_index = (enemy.patrol_index + 1) % enemy.patrol_cells.size()
					patrol_goal = enemy.patrol_cells[enemy.patrol_index]
				var patrol_event := _move_toward_cell(enemy, patrol_goal, mission_state, simulation.tick_count)
				if not patrol_event.is_empty() and str(patrol_event.get("action", "")) == "move":
					events.append(patrol_event)
					last_actions += 1
					budget -= 1
			elif enemy.cell != enemy.home_cell:
				var home_event := _move_toward_cell(enemy, enemy.home_cell, mission_state, simulation.tick_count)
				if not home_event.is_empty() and str(home_event.get("action", "")) == "move":
					events.append(home_event)
					last_actions += 1
					budget -= 1
			continue
		var action_event: Dictionary
		if enemy.is_boss:
			var phase := 2 if enemy.health_fraction() < 0.33 else 1 if enemy.health_fraction() < 0.66 else 0
			if phase > enemy.boss_phase:
				enemy.boss_phase = phase
				enemy.damage = int(round(float(enemy.damage) * 1.25)) + 2
				enemy.apply_status("blessed", 9999, 3 * phase)
				events.append({"type": "event.boss_phase", "actor_id": enemy.id, "phase": phase, "tick": simulation.tick_count})
				_alert_nearby_allies(mission_state, enemy)
		var cast_event := _try_cast(enemy, target, mission_state, simulation.tick_count, "avg")
		if not cast_event.is_empty():
			action_event = cast_event
		elif _is_ranged_caster(enemy, mission_state) and target_distance <= 2.0 and not enemy.is_boss:
			# Caster kiting: keep spell range instead of trading melee.
			var kite_goal: Vector2i = enemy.cell + Vector2i(signi(enemy.cell.x - target.cell.x), signi(enemy.cell.y - target.cell.y)) * 3
			action_event = _move_toward_cell(enemy, kite_goal, mission_state, simulation.tick_count)
			if action_event.is_empty():
				action_event = _attack(enemy, target, mission_state, simulation.tick_count)
		elif not enemy.is_boss and not enemy.wimpy_fled and enemy.health_fraction() < 0.12 and target_distance <= 3.0 and target.hp > enemy.damage:
			# Wimpy (web parity): badly hurt non-boss enemies break off.
			enemy.wimpy_fled = true
			var flee_goal: Vector2i = enemy.cell + Vector2i(signi(enemy.cell.x - target.cell.x), signi(enemy.cell.y - target.cell.y)) * 3
			action_event = _move_toward_cell(enemy, flee_goal, mission_state, simulation.tick_count)
		elif GridMath.manhattan_distance(enemy.cell, target.cell) <= enemy.range_cells and GridMath.has_line_of_sight(enemy.cell, target.cell, mission_state.grid.blocked_cells):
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

## Enemy casters share the hero mechanism: heal a hurt ally with mend
## (autocast thresholds + mana reserve), otherwise cast the strongest
## affordable hostile spell at the target when in range and off cooldown.
func _try_cast(enemy: Variant, target: Variant, mission_state: Variant, tick: int, mode: String) -> Dictionary:
	if enemy.ability_ids.is_empty() or enemy.max_resource_points <= 0:
		return {}
	if enemy.ability_ids.has("mend"):
		var allies: Array = []
		for unit in mission_state.all_units_sorted():
			if unit.kind == "enemy" and not unit.dormant and not unit.off_map:
				allies.append(unit)
		var mend = mission_state.abilities_by_id.get("mend")
		var decision: Dictionary = AutocastScript.decide(enemy, allies, mode, int(mend.resource_cost) if mend != null else 12)
		if not decision.is_empty():
			var heal_target = mission_state.units_by_id.get(str(decision.get("target_id", "")))
			if heal_target != null and GridMath.manhattan_distance(enemy.cell, heal_target.cell) <= int(mend.range_cells):
				var heal_result := AbilityResolverScript.resolve(mission_state, enemy.id, "mend", heal_target.cell, tick)
				if bool(heal_result.get("ok", false)):
					return {"type": "ai_action", "action": "cast", "actor_id": enemy.id, "target_id": heal_target.id, "ability_id": "mend", "tick": tick, "events": heal_result.get("events", [])}
	var best_id := ""
	var best_damage := -1
	for ability_id in enemy.ability_ids:
		if HeroClassesScript.is_technique(str(ability_id)):
			continue
		var ability = mission_state.abilities_by_id.get(ability_id)
		if ability == null or str(ability.target_mode) != "enemy_unit":
			continue
		var effect = mission_state.effects_by_id.get(str(ability.effect_id))
		if effect == null or int(effect.damage) <= best_damage:
			continue
		if enemy.resource_points < int(ability.resource_cost) or int(enemy.cooldowns_by_ability.get(ability_id, 0)) > 0:
			continue
		if GridMath.manhattan_distance(enemy.cell, target.cell) > int(ability.range_cells):
			continue
		best_id = ability_id
		best_damage = int(effect.damage)
	if best_id.is_empty() or best_damage <= 0:
		return {}
	var result := AbilityResolverScript.resolve(mission_state, enemy.id, best_id, target.cell, tick)
	if not bool(result.get("ok", false)):
		return {}
	return {"type": "ai_action", "action": "cast", "actor_id": enemy.id, "target_id": target.id, "ability_id": best_id, "tick": tick, "events": result.get("events", [])}

func _is_ranged_caster(enemy: Variant, mission_state: Variant) -> bool:
	if enemy.ability_ids.is_empty() or enemy.max_resource_points <= 0:
		return false
	for ability_id in enemy.ability_ids:
		var ability = mission_state.abilities_by_id.get(ability_id)
		if ability != null and str(ability.target_mode) == "enemy_unit" and int(ability.range_cells) >= 4:
			return true
	return false

func _alert_nearby_allies(mission_state: Variant, source: Variant) -> void:
	for ally in mission_state.all_units_sorted():
		if ally.kind == "enemy" and ally.is_alive() and not ally.alerted and not ally.dormant and not ally.off_map:
			if GridMath.cell_distance(source.cell, ally.cell) <= 5.0:
				ally.alerted = true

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
		if hero == null or hero.kind != "hero" or not hero.is_alive() or hero.off_map or hero.downed:
			continue
		if not str(hero.charmed_by).is_empty():
			var victim: Variant = null
			var victim_distance := 999
			for ally_id in mission_state.party_ids:
				var ally = mission_state.units_by_id.get(str(ally_id))
				if ally == null or ally.id == hero.id or not ally.is_standing() or not str(ally.charmed_by).is_empty():
					continue
				var distance := GridMath.manhattan_distance(hero.cell, ally.cell)
				if distance < victim_distance:
					victim_distance = distance
					victim = ally
			if victim != null:
				var charm_event: Dictionary
				if victim_distance <= hero.range_cells and GridMath.has_line_of_sight(hero.cell, victim.cell, mission_state.grid.blocked_cells):
					charm_event = _attack(hero, victim, mission_state, simulation.tick_count)
				elif not simulation.pending_paths.has(hero.id):
					charm_event = _move_toward(hero, victim, mission_state, simulation.tick_count)
				else:
					charm_event = {}
				if not charm_event.is_empty():
					charm_event["charmed"] = true
					events.append(charm_event)
					last_actions += 1
			budget -= 1
			continue
		var autocast_mode := str(simulation.get("autocast_mode")) if simulation.get("autocast_mode") != null else "avg"
		if autocast_mode != "off" and HeroClassesScript.is_caster(hero) and hero.ability_ids.has("mend"):
			var party_units: Array = []
			for ally_id in mission_state.party_ids:
				var ally = mission_state.units_by_id.get(str(ally_id))
				if ally != null:
					party_units.append(ally)
			var mend = mission_state.abilities_by_id.get("mend")
			var decision: Dictionary = AutocastScript.decide(hero, party_units, autocast_mode, int(mend.resource_cost) if mend != null else 12)
			if not decision.is_empty():
				var heal_target = mission_state.units_by_id.get(str(decision.get("target_id", "")))
				if heal_target != null and GridMath.manhattan_distance(hero.cell, heal_target.cell) <= int(mend.range_cells):
					var heal_result := AbilityResolverScript.resolve(mission_state, hero.id, "mend", heal_target.cell, simulation.tick_count)
					if bool(heal_result.get("ok", false)):
						events.append({"type": "ai_action", "action": "cast", "actor_id": hero.id, "target_id": heal_target.id, "ability_id": "mend", "tick": simulation.tick_count, "events": heal_result.get("events", [])})
						budget -= 1
						continue
		# Offensive autocast (package C) after support healing.
		var offensive_spell := str(simulation.get("offensive_autocast_spell")) if simulation.get("offensive_autocast_spell") != null else ""
		if not offensive_spell.is_empty() and HeroClassesScript.is_caster(hero) and not HeroClassesScript.is_technique(offensive_spell) and hero.ability_ids.has(offensive_spell):
			var ability = mission_state.abilities_by_id.get(offensive_spell)
			var effect = mission_state.effects_by_id.get(str(ability.effect_id)) if ability != null else null
			var enemies: Array = []
			for unit in mission_state.all_units_sorted():
				if unit.kind == "enemy":
					enemies.append(unit)
			var decision: Dictionary = AutocastScript.decide_offensive(hero, enemies, ability, effect, int(simulation.get("offensive_autocast_min_targets")))
			if not decision.is_empty():
				var cast_result: Dictionary = AbilityResolverScript.resolve(mission_state, hero.id, offensive_spell, decision.target_cell, simulation.tick_count)
				if bool(cast_result.get("ok", false)):
					events.append({"type": "ai_action", "action": "cast", "actor_id": hero.id, "ability_id": offensive_spell, "tick": simulation.tick_count, "events": cast_result.get("events", [])})
					budget -= 1
					continue
		var order: Dictionary = simulation.orders.get(hero.id, {}) if simulation.get("orders") != null else {}
		var target: Variant = null
		if str(order.get("type", "")) == "attack":
			var ordered_target = mission_state.units_by_id.get(str(order.get("target_id", "")))
			if ordered_target != null and ordered_target.is_alive():
				target = ordered_target
		if target == null:
			var stance := str(simulation.get("party_stance")) if simulation.get("party_stance") != null else "aggressive"
			if stance == "hold":
				target = _nearest_living_enemy_in_range(mission_state, hero, hero.range_cells)
			elif stance == "defensive":
				target = _nearest_living_enemy_in_range(mission_state, hero, 5)
			else:
				target = _nearest_living_enemy_in_range(mission_state, hero)
		if target == null:
			path_cache.erase(hero.id)
			continue
		var action_event: Dictionary
		if GridMath.manhattan_distance(hero.cell, target.cell) <= hero.range_cells and GridMath.has_line_of_sight(hero.cell, target.cell, mission_state.grid.blocked_cells):
			action_event = _attack(hero, target, mission_state, simulation.tick_count)
		elif str(order.get("type", "")) == "attack":
			if simulation.pending_paths.has(hero.id) or simulation.moved_this_action.has(hero.id):
				continue
			action_event = _move_toward(hero, target, mission_state, simulation.tick_count)
		elif str(simulation.get("party_stance")) == "hold":
			continue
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
	# Target hysteresis: keep the current target unless another hero is
	# clearly closer (by 3+ cells), so enemies do not flip-flop.
	var current = mission_state.units_by_id.get(enemy.current_target_id)
	var best: Variant = null
	var best_distance := 2147483647
	for unit in mission_state.all_units_sorted():
		# Caravan/escort NPCs are valid prey, with a distance penalty so
		# heroes who step in front of them draw the attacks first.
		var is_protected: bool = unit.kind == "npc" and str(unit.get("role")) in ["caravan", "escort"]
		if (unit.kind != "hero" and not is_protected) or not unit.is_alive() or unit.off_map:
			continue
		if unit.downed or not str(unit.charmed_by).is_empty():
			continue  # package E: no finishing downed, charmed are allies
		var distance := GridMath.manhattan_distance(enemy.cell, unit.cell) + (3 if is_protected else 0)
		if distance < best_distance or (distance == best_distance and (best == null or unit.id < best.id)):
			best = unit
			best_distance = distance
	if current != null and current.is_alive() and not current.downed and str(current.charmed_by).is_empty() and best != null and current.id != best.id:
		if GridMath.manhattan_distance(enemy.cell, current.cell) <= best_distance + 2:
			best = current
	if best != null:
		enemy.current_target_id = best.id
	return best

func _nearest_living_enemy_in_range(mission_state: Variant, hero: Variant, max_range: int = PARTY_ENGAGEMENT_RANGE_CELLS) -> Variant:
	var best: Variant = null
	var best_distance := max_range + 1
	for unit in mission_state.all_units_sorted():
		if unit.kind != "enemy" or not unit.is_alive() or unit.dormant or unit.off_map:
			continue
		var distance := GridMath.manhattan_distance(hero.cell, unit.cell)
		if distance > max_range:
			continue
		if distance < best_distance or (distance == best_distance and (best == null or unit.id < best.id)):
			best = unit
			best_distance = distance
	return best

func _lethal_attack_warning(enemy: Variant, target: Variant, mission_state: Variant, tick: int) -> Dictionary:
	if target.kind != "hero" or int(enemy.cooldowns_by_ability.get("basic_attack", 0)) > 0:
		return {}
	var incoming_damage := _expected_attack_damage(enemy, target, mission_state)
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

func _attack_context(attacker: Variant, target: Variant, mission_state: Variant) -> Dictionary:
	var form: String = mission_state.weapon_form_for(attacker.id) if attacker.kind == "hero" else (str(attacker.weapon_form) if not str(attacker.weapon_form).is_empty() else "natural")
	var enchant_totals: Dictionary = mission_state.enchant_totals(attacker.id) if attacker.kind == "hero" else {}
	var target_form: String = mission_state.weapon_form_for(target.id) if target.kind == "hero" else ""
	var equipment_defence: float = mission_state.equipment_defence(target.id) if target.kind == "hero" else float(CombatModelScript.enemy_armor(target)) * 0.8
	var attack := CombatModelScript.attack_rating(attacker, form, float(enchant_totals.get("to_hit", 0.0)))
	var defence := CombatModelScript.defence_rating(target, equipment_defence,
		mission_state.has_shield(target.id) if target.kind == "hero" else false, target_form)
	var armor_total: int = mission_state.armor_bonus_for(target.id) if target.kind == "hero" else CombatModelScript.enemy_armor(target)
	var absorption := CombatModelScript.absorption_from_armor(armor_total, target.has_status("cursed"))
	return {"form": form, "enchant_totals": enchant_totals, "attack": attack,
		"defence": defence, "absorption": absorption, "armor_total": armor_total}

func _expected_attack_damage(attacker: Variant, target: Variant, mission_state: Variant) -> int:
	var context := _attack_context(attacker, target, mission_state)
	var weapon_bonus: int = mission_state.damage_bonus_for(attacker.id) if attacker.kind == "hero" else 0
	var center := maxi(attacker.damage + weapon_bonus, 1)
	var crit_chance := PackageAScript.hero_crit_chance(attacker.reaction) if attacker.kind == "hero" else PackageAScript.enemy_crit_chance(attacker.grade, attacker.is_boss)
	var expected := CombatModelScript.expected_damage(int(context.attack), int(context.defence), center,
		str(context.form), crit_chance, int(context.absorption), target,
		attacker.has_status("blessed"), attacker.has_status("cursed"))
	return maxi(1, int(round(expected)))

func _attack(enemy: Variant, target: Variant, mission_state: Variant, tick: int) -> Dictionary:
	var cooldown_key := "basic_attack"
	if int(enemy.cooldowns_by_ability.get(cooldown_key, 0)) > 0:
		return {"type": "ai_action", "action": "wait", "actor_id": enemy.id, "target_id": target.id, "tick": tick}
	enemy.cooldowns_by_ability[cooldown_key] = 20
	var context := _attack_context(enemy, target, mission_state)
	var form := str(context.form)
	var enchant_totals: Dictionary = context.enchant_totals
	var hit_chance := CombatModelScript.hit_chance(int(context.attack), int(context.defence))
	# Petrified/downed targets cannot dodge (web parity).
	var auto_hit: bool = target.is_immobilized() or target.downed
	var hit_roll := crit_roll_override if crit_roll_override >= 0.0 else combat_rng.randf()
	if not auto_hit and hit_roll >= hit_chance:
		if target.kind == "hero" and mission_state.has_shield(target.id):
			target.mastery["shield"] = minf(10.0, float(target.mastery.get("shield", 1.0)) + 0.06)
		return {"type": "ai_action", "action": "attack", "actor_id": enemy.id, "target_id": target.id,
			"damage": 0, "missed": true, "hit_chance": hit_chance, "tick": tick}
	var weapon_bonus: int = mission_state.damage_bonus_for(enemy.id) if enemy.kind == "hero" else 0
	var center := maxi(enemy.damage + weapon_bonus, 1)
	if enemy.has_status("fighter"):
		center = int(round(float(center) * 1.25))
	var raw_damage := CombatModelScript.roll_damage(center, form, combat_rng,
		enemy.has_status("blessed"), enemy.has_status("cursed"))
	var crit_chance := PackageAScript.hero_crit_chance(enemy.reaction, float(enemy.mastery.get(CombatModelScript.skill_for_form(form), 1.0)), float(enchant_totals.get("crit", 0.0)), form == "dagger") if enemy.kind == "hero" else PackageAScript.enemy_crit_chance(enemy.grade, enemy.is_boss)
	var crit_roll := crit_roll_override if crit_roll_override >= 0.0 else combat_rng.randf()
	var is_critical: bool = crit_roll < crit_chance
	if is_critical:
		raw_damage = PackageAScript.crit_damage(raw_damage, true)
	var elem_bonus := 0
	for element_value in enchant_totals.get("elem_damage", {}).values():
		elem_bonus = maxi(elem_bonus, int(round(float(element_value))))
	raw_damage += elem_bonus
	var sig := CombatModelScript.signature(form, target, int(context.absorption))
	var resisted := float(raw_damage) * float(sig.mult) * (1.0 - CombatModelScript.class_resist(str(target.form), form))
	var damage := maxi(int(round(resisted - float(context.absorption) * (1.0 - float(sig.ignore)))), 1)
	var outcome := "alive"
	if target.kind == "hero":
		outcome = mission_state.apply_hero_damage(target, damage)
	else:
		damage = mini(damage, target.hp)
		target.hp = maxi(0, target.hp - damage)
		outcome = "dead" if not target.is_alive() else "alive"
	if enemy.kind == "hero":
		mission_state.inventory.wear_equipped(enemy.id, "weapon")
		var skill := CombatModelScript.skill_for_form(form)
		enemy.mastery[skill] = minf(10.0, float(enemy.mastery.get(skill, 1.0)) + 0.08)
		var progression: Dictionary = mission_state.progression_record(enemy.id)
		progression.mastery[skill] = float(enemy.mastery[skill])
	if target.kind == "hero":
		mission_state.inventory.wear_equipped(target.id, "armor")
	var event := {"type": "ai_action", "action": "attack", "actor_id": enemy.id, "target_id": target.id, "damage": damage, "armor_bonus": int(context.armor_total), "weapon_bonus": weapon_bonus, "critical": is_critical, "hit_chance": hit_chance, "weapon_form": form, "tick": tick, "hp": target.hp, "max_hp": target.max_hp}
	if outcome == "downed":
		event["target_downed"] = true
	# A solid hit from anyone but the charmer breaks the charm.
	if damage >= 10 and not str(target.charmed_by).is_empty() and str(target.charmed_by) != enemy.id:
		if mission_state.release_charm(target):
			event["charm_broken"] = true
	# Succubus charm (package E): on her attack, cooldown-gated.
	if str(enemy.form) == "succubus" and target.kind == "hero" and target.is_standing() \
			and str(target.charmed_by).is_empty() and str(target.summoned_by).is_empty() \
			and int(enemy.cooldowns_by_ability.get("charm", 0)) <= 0:
		enemy.cooldowns_by_ability["charm"] = PackageEScript.CHARM_COOLDOWN_TICKS
		var attempt_roll := crit_roll_override if crit_roll_override >= 0.0 else combat_rng.randf()
		if attempt_roll < 0.45:
			var astral := float(mission_state.enchant_totals(target.id).get("resist", {}).get("astral", 0.0))
			var resist_roll := crit_roll_override if crit_roll_override >= 0.0 else combat_rng.randf()
			if resist_roll < PackageEScript.charm_chance(int(target.spirit), astral, enemy.is_boss):
				if mission_state.standing_party_count() >= 2:
					target.charmed_by = enemy.id
					target.apply_status("charmed", PackageEScript.CHARM_BOSS_TICKS if enemy.is_boss else PackageEScript.CHARM_TICKS, 1)
					event["charmed_target"] = true
				else:
					target.apply_status("petrified", 48, 0)  # fear instead of charming the last hero
					event["feared_target"] = true
	if enemy.kind == "hero" and damage > 0:
		var lifesteal := float(enchant_totals.get("lifesteal", 0.0))
		if lifesteal > 0.0 and enemy.is_alive():
			var stolen := mini(int(round(float(damage) * lifesteal / 100.0)), enemy.max_hp - enemy.hp)
			if stolen > 0:
				enemy.hp += stolen
				event["lifesteal"] = stolen
		var proc: Dictionary = enchant_totals.get("cast_on_hit", {})
		if not proc.is_empty() and target.is_alive() and int(enemy.cooldowns_by_ability.get("cast_on_hit", 0)) <= 0:
			var proc_roll := crit_roll_override if crit_roll_override >= 0.0 else combat_rng.randf()
			if proc_roll < EnchantScript.cast_on_hit_chance(float(proc.get("power", 1.0))):
				enemy.cooldowns_by_ability["cast_on_hit"] = 70
				var proc_result: Dictionary = AbilityResolverScript2.resolve(mission_state, enemy.id, str(proc.get("spell", "fireball")), target.cell, tick, {"from_scroll": true, "power": float(proc.get("power", 1.0))})
				if bool(proc_result.get("ok", false)):
					event["cast_on_hit_spell"] = str(proc.get("spell", ""))
					event["cast_on_hit_events"] = proc_result.get("events", [])
	if enemy.has_status("fire_arrows") and target.is_alive() and target.kind == "enemy":
		# Sella's technique: arrows ignite what they hit.
		var burn_magnitude := int(enemy.statuses_by_id.get("fire_arrows", {}).get("magnitude", 4))
		target.apply_status("burning", 60, maxi(1, burn_magnitude))
		event["fire_arrows"] = true
	if form == "axe" and target.is_alive() and not target.is_boss and combat_rng.randf() < 0.18:
		target.apply_status("petrified", 29, 0)
		event["stunned"] = true
	if outcome == "dead":
		mission_state.grid.remove_unit(target.id, target.cell)
		event["target_defeated"] = true
		# The succubus death frees everyone she charmed.
		for unit in mission_state.all_units_sorted():
			if str(unit.charmed_by) == target.id:
				mission_state.release_charm(unit)
	return event

func _move_toward(enemy: Variant, target: Variant, mission_state: Variant, tick: int) -> Dictionary:
	if (enemy.has_status("slowed") or enemy.has_status("chilled")) and (tick / 6) % 2 == 0:
		return {"type": "ai_action", "action": "wait", "actor_id": enemy.id, "target_id": target.id, "tick": tick}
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

## Public wrappers so TacticalSimulation orders can reuse AI movement/combat.
func attack_unit(actor: Variant, target: Variant, mission_state: Variant, tick: int) -> Dictionary:
	return _attack(actor, target, mission_state, tick)

func move_toward_unit(actor: Variant, target: Variant, mission_state: Variant, tick: int) -> Dictionary:
	return _move_toward(actor, target, mission_state, tick)

func _move_toward_cell(actor: Variant, goal_cell: Vector2i, mission_state: Variant, tick: int) -> Dictionary:
	if (actor.has_status("slowed") or actor.has_status("chilled")) and (tick / 6) % 2 == 0:
		return {}
	var grid = mission_state.grid
	var goal := goal_cell
	if not grid.is_walkable(goal, actor.id):
		goal = grid.find_nearest_walkable(goal_cell, 3, actor.id)
	if goal == Vector2i(-1, -1) or goal == actor.cell:
		return {}
	last_path_queries += 1
	var path: Array[Vector2i] = grid.find_path(actor.cell, goal, actor.id)
	if path.size() <= 1:
		return {}
	var next_cell: Vector2i = path[1]
	if not grid.move_unit(actor.id, actor.cell, next_cell):
		return {}
	actor.cell = next_cell
	return {"type": "ai_action", "action": "move", "actor_id": actor.id, "target_id": "", "cell": next_cell, "tick": tick}
