class_name ImportedTriggerMachine
extends RefCounted

## Runtime for imported .alm mission scripts (type-7 records).
##
## Semantics follow the open againrom/againrom-knowledge trigger spec
## (CC BY 4.0), cross-checked with rageofmages/scripting (MIT) and the
## web project's trigger machine: every condition node owns the next
## register in file order, opcode 65538 is a constant preset, slot 93 is
## the pass counter, comparisons are register-vs-register, once=1
## latches, and victory/defeat are script actions (4/5), with check 18
## ("protect this unit") raising defeat by being authored.
##
## This Godot host executes the subset the engine can honour faithfully
## (counts, areas, distances, variables, messages, items, diplomacy,
## off-map/return, relocation, gold, unit modification, win/lose).
## Anything else is reported in `unsupported`/`diagnostics` and as a
## one-time script_unsupported event — never silently dropped, and in
## particular an unsupported victory path stays visible to the player.
## Coordinates in the program are expected in mission-cell space; the
## .alm converter translates them when it crops the source map.

const REGISTER_COUNT := 256
const PASS_SLOT := 93
const MAX_ACTIONS_PER_PASS := 512
const SUPPORTED_CHECKS := [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 12, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 65538]
const SUPPORTED_ACTIONS := [1, 2, 3, 4, 5, 6, 7, 8, 10, 11, 12, 13, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 27, 28, 29, 30, 32, 33, 34, 35, 36, 38, 39, 65538]

var program: Dictionary = {}
var mission_state: Variant = null
var registers: Array[int] = []
var latches: Array[bool] = []
var diagnostics: Array[String] = []
var unsupported: Array[String] = []
var pass_count: int = 0
var win_count: int = 0
var lose_reason: int = 0
var fired_total: int = 0
var outcome: String = ""
var self_owner: int = 1
var relations: Dictionary = {}
var owner_hostile: Dictionary = {}
var buildings: Array[Dictionary] = []
var sacks: Dictionary = {}
## Cell traps (action 25): cell -> {spell, power, dest}. Triggered by
## the simulation when a living unit stands on the cell.
var cell_traps: Dictionary = {}
## Scenario variable bank (actions 35/36, checks 23/24): 1024 DWORDs
## in the original, surviving missions; objectives live at 752+row.
## Kept per mission here (campaign persistence is a save-format
## decision), snapshot/restored with the script state.
var scenario_vars: Dictionary = {}
## Player formation mode byte (action 7); 2 = keep group offsets on
## scripted group moves. Value table beyond that is not in the spec.
var formation_mode: int = 2

var _checks: Array = []
var _triggers: Array[Dictionary] = []
var _unsupported_seen: Dictionary = {}

func _init(next_program: Dictionary = {}, state: Variant = null) -> void:
	registers.resize(REGISTER_COUNT)
	if not next_program.is_empty() or state != null:
		configure(next_program, state)

func configure(next_program: Dictionary, state: Variant) -> void:
	program = next_program.duplicate(true)
	mission_state = state
	registers.clear()
	registers.resize(REGISTER_COUNT)
	latches.clear()
	diagnostics.clear()
	unsupported.clear()
	_checks.clear()
	_triggers.clear()
	_unsupported_seen.clear()
	pass_count = 0
	win_count = 0
	lose_reason = 0
	fired_total = 0
	outcome = ""
	sacks.clear()
	cell_traps.clear()
	scenario_vars.clear()
	scenario_vars[768] = 10
	formation_mode = 2
	self_owner = int(program.get("self_owner", 1))
	relations.clear()
	var raw_relations: Variant = program.get("relations", {})
	if typeof(raw_relations) == TYPE_DICTIONARY:
		for key in raw_relations.keys():
			relations[str(key)] = int(raw_relations[key])
	owner_hostile.clear()
	var raw_hostile: Variant = program.get("owner_hostile", {})
	if typeof(raw_hostile) == TYPE_DICTIONARY:
		for key in raw_hostile.keys():
			owner_hostile[int(key)] = bool(raw_hostile[key])
	buildings.clear()
	for building_value in program.get("buildings", []):
		if typeof(building_value) == TYPE_DICTIONARY:
			buildings.append(building_value.duplicate(true))
	for diagnostic in program.get("diagnostics", []):
		diagnostics.append(str(diagnostic))

	var check_register_by_id: Dictionary = {}
	var next_register := 0
	for node_value in program.get("checks", []):
		if typeof(node_value) != TYPE_DICTIONARY:
			continue
		var node: Dictionary = node_value
		var opcode := int(node.get("opcode", 0))
		var node_id := int(node.get("id", 0))
		if opcode not in SUPPORTED_CHECKS:
			_add_unsupported("check:%d" % opcode)
		if opcode > 65538:
			# Spec: no register of its own; reads as the next check's.
			_checks.append(null)
			if not check_register_by_id.has(node_id):
				check_register_by_id[node_id] = next_register
			diagnostics.append("Check %d: opcode %d is outside the dictionary; kept without a register." % [node_id, opcode])
			continue
		var register := mini(next_register, REGISTER_COUNT - 1)
		if next_register >= REGISTER_COUNT:
			diagnostics.append("Check %d: script registers exhausted (%d)." % [node_id, REGISTER_COUNT])
		next_register += 1
		if opcode == 65538:
			var values: Array = node.get("values", [])
			registers[register] = _i32(int(values[0]) if not values.is_empty() else 0)
			_checks.append(null)
		else:
			_checks.append({"compiled": _compile_node(node), "register": register})
		if not check_register_by_id.has(node_id):
			check_register_by_id[node_id] = register
		elif int(check_register_by_id[node_id]) != register:
			diagnostics.append("Check id %d is duplicated; the first node wins." % node_id)

	var action_by_id: Dictionary = {}
	for node_value in program.get("actions", []):
		if typeof(node_value) != TYPE_DICTIONARY:
			continue
		var node: Dictionary = node_value
		var opcode := int(node.get("opcode", 0))
		if opcode not in SUPPORTED_ACTIONS:
			_add_unsupported("action:%d" % opcode)
		var node_id := int(node.get("id", 0))
		if not action_by_id.has(node_id):
			action_by_id[node_id] = _compile_node(node)
		else:
			diagnostics.append("Action id %d is duplicated; the first node wins." % node_id)

	for trigger_value in program.get("triggers", []):
		if typeof(trigger_value) != TYPE_DICTIONARY:
			continue
		var trigger: Dictionary = trigger_value
		var pairs: Array[Dictionary] = []
		for pair_value in trigger.get("pairs", []):
			if typeof(pair_value) != TYPE_DICTIONARY:
				continue
			var left := int(pair_value.get("left", 0))
			var right := int(pair_value.get("right", 0))
			if left == 0 or right == 0:
				continue
			if not check_register_by_id.has(left) or not check_register_by_id.has(right):
				diagnostics.append("Trigger '%s': pair (%d, %d) did not resolve; register 0 is read." % [str(trigger.get("name", "")), left, right])
			pairs.append({
				"left_reg": int(check_register_by_id.get(left, 0)),
				"right_reg": int(check_register_by_id.get(right, 0)),
				"code": int(pair_value.get("code", 0)),
			})
		var actions: Array[Dictionary] = []
		for action_id_value in trigger.get("actions", []):
			var action_id := int(action_id_value)
			if action_id == 0:
				continue
			if not action_by_id.has(action_id):
				diagnostics.append("Trigger '%s': action %d not found; skipped." % [str(trigger.get("name", "")), action_id])
				continue
			actions.append(action_by_id[action_id])
		_triggers.append({
			"name": str(trigger.get("name", "")),
			"pairs": pairs,
			"actions": actions,
			"once": bool(trigger.get("once", false)),
		})
		latches.append(false)

func has_win_action() -> bool:
	for node_value in program.get("actions", []):
		if typeof(node_value) == TYPE_DICTIONARY and int(node_value.get("opcode", 0)) == 4:
			return true
	return false

func has_lose_action() -> bool:
	for node_value in program.get("actions", []):
		if typeof(node_value) == TYPE_DICTIONARY and int(node_value.get("opcode", 0)) == 5:
			return true
	for node_value in program.get("checks", []):
		if typeof(node_value) == TYPE_DICTIONARY and int(node_value.get("opcode", 0)) == 18:
			return true
	return false

func trigger_count() -> int:
	return _triggers.size()

## One full script pass (~1 s of mission time): counter, checks, triggers.
func run_pass() -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if mission_state == null or not outcome.is_empty():
		return events
	pass_count += 1
	registers[PASS_SLOT] = pass_count
	for entry in _checks:
		if entry != null:
			_evaluate_check(entry.compiled, int(entry.register), events)
		if not outcome.is_empty():
			return events
	var budget := MAX_ACTIONS_PER_PASS
	for index in range(_triggers.size()):
		var trigger: Dictionary = _triggers[index]
		if bool(trigger.once) and latches[index]:
			continue
		var pairs: Array = trigger.pairs
		if pairs.is_empty():
			continue
		var passes := true
		for pair in pairs:
			var a := registers[int(pair.left_reg)]
			var b := registers[int(pair.right_reg)]
			var ok := false
			match int(pair.code):
				0: ok = a == b
				1: ok = a != b
				2: ok = a > b
				3: ok = a < b
				4: ok = a >= b
				5: ok = a <= b
			if not ok:
				passes = false
				break
		if not passes:
			continue
		latches[index] = true
		fired_total += 1
		for action in trigger.actions:
			if budget <= 0:
				events.append({"type": "script_budget_exhausted"})
				return events
			budget -= 1
			_execute_action(action, events)
			if not outcome.is_empty():
				return events
	return events

func snapshot() -> Dictionary:
	var sack_cells: Array = []
	for cell in sacks.keys():
		sack_cells.append([cell.x, cell.y, int(sacks[cell])])
	var hostile_snapshot: Dictionary = {}
	for owner in owner_hostile.keys():
		hostile_snapshot[str(owner)] = bool(owner_hostile[owner])
	var trap_cells: Array = []
	for trap_cell in cell_traps.keys():
		var trap: Dictionary = cell_traps[trap_cell]
		trap_cells.append([trap_cell.x, trap_cell.y, int(trap.spell), int(trap.power), int(trap.dest.x), int(trap.dest.y), int(trap.get("remaining", -1))])
	return {
		"cell_traps": trap_cells,
		"registers": registers.duplicate(),
		"latches": latches.duplicate(),
		"pass_count": pass_count,
		"win_count": win_count,
		"lose_reason": lose_reason,
		"fired_total": fired_total,
		"outcome": outcome,
		"sacks": sack_cells,
		"relations": relations.duplicate(true),
		"owner_hostile": hostile_snapshot,
		"scenario_vars": scenario_vars.duplicate(),
		"formation_mode": formation_mode,
	}

func restore(data: Variant) -> Array[String]:
	var errors: Array[String] = []
	if data == null:
		return errors
	if typeof(data) != TYPE_DICTIONARY:
		return ["Saved script_state must be an object."]
	var saved_registers: Variant = data.get("registers", [])
	var saved_latches: Variant = data.get("latches", [])
	if typeof(saved_registers) != TYPE_ARRAY or saved_registers.size() > REGISTER_COUNT:
		errors.append("Saved script registers are invalid.")
	if typeof(saved_latches) != TYPE_ARRAY or saved_latches.size() > _triggers.size():
		errors.append("Saved script latches are invalid.")
	var saved_outcome := str(data.get("outcome", ""))
	if saved_outcome not in ["", "victory", "defeat"]:
		errors.append("Saved script outcome is invalid.")
	for field in ["pass_count", "win_count", "lose_reason", "fired_total"]:
		var value: Variant = data.get(field, 0)
		if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or float(value) < 0.0 or float(value) > 2147483647.0:
			errors.append("Saved script %s is invalid." % field)
	var saved_sacks: Variant = data.get("sacks", [])
	if typeof(saved_sacks) != TYPE_ARRAY:
		errors.append("Saved script sacks must be an array.")
	var saved_traps: Variant = data.get("cell_traps", [])
	if typeof(saved_traps) != TYPE_ARRAY:
		errors.append("Saved script cell_traps must be an array.")
	var saved_relations: Variant = data.get("relations", {})
	var saved_hostile: Variant = data.get("owner_hostile", {})
	if typeof(saved_relations) != TYPE_DICTIONARY or typeof(saved_hostile) != TYPE_DICTIONARY:
		errors.append("Saved script diplomacy must be objects.")
	if not errors.is_empty():
		return errors
	for i in range(saved_registers.size()):
		registers[i] = _i32(int(saved_registers[i]))
	for i in range(saved_latches.size()):
		latches[i] = bool(saved_latches[i])
	pass_count = int(data.get("pass_count", 0))
	win_count = int(data.get("win_count", 0))
	lose_reason = int(data.get("lose_reason", 0))
	fired_total = int(data.get("fired_total", 0))
	outcome = saved_outcome
	sacks.clear()
	for sack_value in saved_sacks:
		if typeof(sack_value) == TYPE_ARRAY and sack_value.size() >= 2:
			var cell := Vector2i(int(sack_value[0]), int(sack_value[1]))
			sacks[cell] = maxi(1, int(sack_value[2]) if sack_value.size() >= 3 else 1)
	cell_traps.clear()
	for trap_value in saved_traps:
		if typeof(trap_value) == TYPE_ARRAY and trap_value.size() >= 4:
			var trap_cell := Vector2i(int(trap_value[0]), int(trap_value[1]))
			cell_traps[trap_cell] = {"spell": int(trap_value[2]), "power": int(trap_value[3]),
				"dest": Vector2i(int(trap_value[4]) if trap_value.size() >= 6 else trap_cell.x,
					int(trap_value[5]) if trap_value.size() >= 6 else trap_cell.y),
				"remaining": int(trap_value[6]) if trap_value.size() >= 7 else -1}
	relations.clear()
	for key in saved_relations.keys():
		relations[str(key)] = int(saved_relations[key])
	owner_hostile.clear()
	for key in saved_hostile.keys():
		owner_hostile[int(key)] = bool(saved_hostile[key])
	scenario_vars.clear()
	var saved_vars: Variant = data.get("scenario_vars", {})
	if typeof(saved_vars) == TYPE_DICTIONARY:
		for key in saved_vars.keys():
			var index := int(key)
			if index >= 0 and index < 1024:
				scenario_vars[index] = _i32(int(saved_vars[key]))
	formation_mode = int(data.get("formation_mode", 2)) & 0xff
	return []

func _add_unsupported(entry: String) -> void:
	if entry not in unsupported:
		unsupported.append(entry)

func _i32(value: int) -> int:
	var wrapped := value & 0xffffffff
	return wrapped - 0x100000000 if wrapped >= 0x80000000 else wrapped

func _compile_node(node: Dictionary) -> Dictionary:
	var compiled := {"node": node, "p": []}
	var values: Array = node.get("values", [])
	var types: Array = node.get("types", [])
	for i in range(10):
		var slot_type := int(types[i]) if i < types.size() else 0
		var value := int(values[i]) if i < values.size() else 0
		match slot_type:
			2:
				if not compiled.has("group"):
					compiled["group"] = value
				elif not compiled.has("group2"):
					compiled["group2"] = value
			3:
				if not compiled.has("player"):
					compiled["player"] = value
				elif not compiled.has("player2"):
					compiled["player2"] = value
			4:
				if not compiled.has("unit"):
					compiled["unit"] = value
				elif not compiled.has("unit2"):
					compiled["unit2"] = value
			8:
				compiled["item"] = value
			9:
				compiled["building"] = value
			_:
				compiled.p.append(_i32(value))
	return compiled

func _p(compiled: Dictionary, index: int) -> int:
	var params: Array = compiled.p
	return int(params[index]) if index < params.size() else 0

func _heroes() -> Array:
	var result: Array = []
	if mission_state == null:
		return result
	for hero_id in mission_state.party_ids:
		var hero = mission_state.units_by_id.get(str(hero_id))
		if hero != null:
			result.append(hero)
	return result

func _unit_by_script_id(script_id: Variant) -> Variant:
	if script_id == null or mission_state == null:
		return null
	var wanted := int(script_id)
	if wanted >= 10001 and wanted <= 10008:
		var heroes := _heroes()
		return heroes[wanted - 10001] if wanted - 10001 < heroes.size() else null
	if wanted >= 11001 and wanted <= 11004:
		var heroes := _heroes()
		return heroes[wanted - 11001] if wanted - 11001 < heroes.size() else null
	var found: Variant = null
	for unit in mission_state.units_by_id.values():
		if int(unit.get("script_id")) == wanted:
			found = unit  # last wins, per spec
	return found

func _group_members(group: Variant) -> Array:
	var result: Array = []
	if group == null or mission_state == null:
		return result
	for unit in mission_state.units_by_id.values():
		if int(unit.get("script_group")) == int(group) and unit.is_alive():
			result.append(unit)
	return result

func _player_members(player: Variant) -> Array:
	var result: Array = []
	if player == null or mission_state == null:
		return result
	if int(player) == self_owner:
		for hero in _heroes():
			if hero.is_alive():
				result.append(hero)
		return result
	for unit in mission_state.units_by_id.values():
		if int(unit.get("script_owner")) == int(player) and unit.is_alive():
			result.append(unit)
	return result

func _chebyshev(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))

func _building_by_id(building_id: Variant) -> Dictionary:
	if building_id == null:
		return {}
	for building in buildings:
		if int(building.get("building_id", -1)) == int(building_id):
			return building
	return {}

func _evaluate_check(compiled: Dictionary, register: int, events: Array[Dictionary]) -> void:
	var opcode := int(compiled.node.get("opcode", 0))
	match opcode:
		1:
			registers[register] = _group_members(compiled.get("group")).size()
		2:
			var unit = _unit_by_script_id(compiled.get("unit"))
			if unit == null:
				registers[register] = 0
			else:
				registers[register] = 1 if unit.cell.x >= _p(compiled, 0) and unit.cell.x <= _p(compiled, 2) and unit.cell.y >= _p(compiled, 1) and unit.cell.y <= _p(compiled, 3) else 0
		3:
			var unit = _unit_by_script_id(compiled.get("unit"))
			registers[register] = 255 if unit == null or not unit.is_alive() else (1 if _chebyshev(unit.cell, Vector2i(_p(compiled, 0), _p(compiled, 1))) <= _p(compiled, 2) else 0)
		4:
			if _p(compiled, 0) == 6:
				var unit = _unit_by_script_id(compiled.get("unit"))
				registers[register] = unit.hp if unit != null else 0
		5:
			var unit = _unit_by_script_id(compiled.get("unit"))
			registers[register] = 1 if unit != null and unit.is_alive() else 0
		6:
			var a = _unit_by_script_id(compiled.get("unit"))
			var b = _unit_by_script_id(compiled.get("unit2"))
			registers[register] = 255 if a == null or b == null or not a.is_alive() or not b.is_alive() else mini(255, _chebyshev(a.cell, b.cell))
		7:
			var unit = _unit_by_script_id(compiled.get("unit"))
			registers[register] = 255 if unit == null or not unit.is_alive() else mini(255, _chebyshev(unit.cell, Vector2i(_p(compiled, 0), _p(compiled, 1))))
		8:
			registers[register] = _player_members(compiled.get("player")).size()
		9:
			var unit = _unit_by_script_id(compiled.get("unit"))
			var target = mission_state.units_by_id.get(str(unit.get("current_target_id"))) if unit != null else null
			registers[register] = int(target.get("script_id")) if target != null else 0
		10:
			var from_owner := int(compiled.get("player", self_owner))
			var other = _unit_by_script_id(compiled.get("unit"))
			var to_owner := int(other.get("script_owner")) if other != null else int(compiled.get("player2", from_owner))
			registers[register] = int(relations.get("%d:%d" % [from_owner, to_owner], 0)) & 3
		12, 17:
			var unit = _unit_by_script_id(compiled.get("unit"))
			registers[register] = 1 if unit != null and compiled.has("item") and unit.script_items.has(int(compiled.item)) else 0
		14:
			registers[register] = 1 if sacks.has(Vector2i(_p(compiled, 0), _p(compiled, 1))) else 0
		15:
			var members := _player_members(compiled.get("player"))
			if members.is_empty():
				registers[register] = 255
			else:
				var best := 255
				for unit in members:
					best = mini(best, _chebyshev(unit.cell, Vector2i(_p(compiled, 0), _p(compiled, 1))))
				registers[register] = best
		16:
			var best := 255
			if compiled.has("item"):
				for unit in mission_state.units_by_id.values():
					if unit.is_alive() and unit.script_items.has(int(compiled.item)):
						best = mini(best, _chebyshev(unit.cell, Vector2i(_p(compiled, 0), _p(compiled, 1))))
			registers[register] = best
		18:
			var unit = _unit_by_script_id(compiled.get("unit"))
			if unit != null and not unit.is_alive() and lose_reason == 0:
				lose_reason = 1
				outcome = "defeat"
				events.append({"type": "script_defeat", "reason": 1, "unit_id": unit.id})
		19:
			var index := _p(compiled, 0)
			registers[register] = registers[index] if index >= 0 and index < REGISTER_COUNT else 0
		20:
			var count := 0
			for building in buildings:
				if int(building.get("value", 0)) > 0:
					count += 1
			registers[register] = count
		21:
			var building := _building_by_id(compiled.get("building"))
			registers[register] = int(building.get("value", 0))
		22:
			# Terrain cell exists. The spec's helper call on p2/p3 is
			# undocumented; existence is what shipped logic can rely on.
			registers[register] = 1 if mission_state.grid.is_in_bounds(Vector2i(_p(compiled, 0) & 0xff, _p(compiled, 1) & 0xff)) else 0
		23:
			registers[register] = int(scenario_vars.get(_p(compiled, 0), 0))
		24:
			registers[register] = int(scenario_vars.get(752 + _p(compiled, 0), 0))
		25:
			# Cell effect layer present (1/0; spec value is a pointer).
			var layer := _p(compiled, 2)
			registers[register] = 1 if layer >= 0 and layer <= 5 and cell_traps.has(Vector2i(_p(compiled, 0) & 0xff, _p(compiled, 1) & 0xff)) else 0
		26:
			var unit = _unit_by_script_id(compiled.get("unit"))
			registers[register] = 1 if unit != null and _unit_has_effect(unit, _p(compiled, 0)) else 0
		27:
			var cell := Vector2i(_p(compiled, 0), _p(compiled, 1))
			var found := false
			for unit in mission_state.units_by_id.values():
				if not unit.is_alive() and unit.cell == cell:
					found = true
					break
			registers[register] = 1 if found else 0
		_:
			pass  # unsupported checks keep their previous register value

func _set_off_map(unit: Variant, off: bool, at_cell: Variant = null) -> bool:
	if unit == null:
		return false
	if off:
		if not unit.off_map:
			mission_state.grid.remove_unit(unit.id, unit.cell)
			unit.off_map = true
			unit.current_target_id = ""
		return true
	var target: Vector2i = at_cell if typeof(at_cell) == TYPE_VECTOR2I else unit.cell
	if not mission_state.grid.is_walkable(target, unit.id):
		target = mission_state.grid.find_nearest_walkable(target, 8, unit.id)
	if target == Vector2i(-1, -1):
		return false
	unit.cell = target
	unit.home_cell = target
	unit.off_map = false
	if unit.is_alive() and not mission_state.grid.place_unit(unit.id, target):
		unit.off_map = true
		return false
	return true

func _apply_owner(unit: Variant, player: int) -> void:
	if unit == null:
		return
	unit.script_owner = player
	if unit.kind == "hero":
		return
	var hostile := bool(owner_hostile.get(player, player != self_owner))
	unit.kind = "enemy" if hostile else "npc"
	unit.faction = "hostile" if hostile else "neutral"
	if not hostile:
		unit.alerted = false
		unit.current_target_id = ""

## Script spell (actions 21/24, trap 25): damage scaled from power
## (web parity: max(5, min(255, power) * 0.55)), splash Chebyshev 1
## around the target cell, heroes and hostile units alike — the
## original does not spare anyone standing in the blast. Power is a
## signed 16-bit word: 256..32767 clamps to 255, 32768..65535 is 0.
func script_cast(source_cell: Vector2i, target_cell: Vector2i, target_unit: Variant, spell: int, power: int, events: Array[Dictionary]) -> void:
	var word := power & 0xffff
	var effective := 0 if word >= 32768 else mini(255, word)
	if effective == 0:
		events.append({"type": "script_cast", "spell": spell, "power": 0, "cell": target_cell, "damage": 0, "hit_ids": []})
		return
	var damage := maxi(5, int(round(float(effective) * 0.55)))
	var hit_ids: Array[String] = []
	for unit in mission_state.units_by_id.values():
		if not unit.is_alive() or unit.off_map or unit.dormant:
			continue
		if _chebyshev(unit.cell, target_cell) > 1:
			continue
		unit.hp = maxi(0, unit.hp - damage)
		hit_ids.append(unit.id)
		if not unit.is_alive():
			mission_state.grid.remove_unit(unit.id, unit.cell)
	events.append({"type": "script_cast", "spell": spell, "power": effective, "cell": target_cell, "source_cell": source_cell, "damage": damage, "hit_ids": hit_ids})

## One trap check per simulation second: a living unit on a trapped
## cell springs it (teleport traps move the entrant to the dest cell).
func advance_traps() -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if mission_state == null or not outcome.is_empty():
		return events
	for trap_cell in cell_traps.keys():
		var timed: Dictionary = cell_traps[trap_cell]
		if int(timed.get("remaining", -1)) >= 0:
			timed["remaining"] = int(timed.remaining) - 1
			if int(timed.remaining) <= 0:
				cell_traps.erase(trap_cell)
				continue
		var entrant: Variant = null
		for unit in mission_state.units_by_id.values():
			if unit.is_alive() and not unit.off_map and not unit.dormant and unit.cell == trap_cell:
				entrant = unit
				break
		if entrant == null:
			continue
		var trap: Dictionary = cell_traps[trap_cell]
		events.append({"type": "script_trap", "cell": trap_cell, "unit_id": entrant.id, "spell": int(trap.spell)})
		if int(trap.spell) == 23:
			# ROM2 cell-event kind 23 is relocation (teleport pad);
			# ROM1 used 26 — do not carry that over.
			_set_off_map(entrant, false, trap.dest)
		else:
			script_cast(trap_cell, entrant.cell, entrant, int(trap.spell), int(trap.power), events)
	return events

func _execute_action(compiled: Dictionary, events: Array[Dictionary]) -> void:
	var node: Dictionary = compiled.node
	var opcode := int(node.get("opcode", 0))
	match opcode:
		1:
			registers[90] = _i32(registers[90] + 1)
		2:
			var text := ""
			for name_value in node.get("names", []):
				var candidate := str(name_value)
				var lower := candidate.to_lower()
				if candidate.length() > 12 and not lower.begins_with("par") and not lower.begins_with("param") and not lower.begins_with("value") and not lower.begins_with("target"):
					text = candidate
					break
			if text.is_empty():
				text = str(node.get("label", ""))
			events.append({"type": "script_message", "message_num": _p(compiled, 0), "label": str(node.get("label", "")), "text": text})
		3:
			var index := _p(compiled, 0)
			if index >= 0 and index < REGISTER_COUNT:
				registers[index] = _i32(_p(compiled, 1))
		4:
			win_count += 1
			outcome = "victory"
			events.append({"type": "script_victory"})
		5:
			var reason := _p(compiled, 0)
			if reason > 0:
				lose_reason = reason
				outcome = "defeat"
				events.append({"type": "script_defeat", "reason": reason})
		8:
			var index := _p(compiled, 0)
			if index >= 0 and index < REGISTER_COUNT:
				registers[index] = _i32(registers[index] + 1)
		10:
			var from_owner := _p(compiled, 0)
			var to_owner := _p(compiled, 1)
			var raw := _p(compiled, 2)
			var key := "%d:%d" % [from_owner, to_owner]
			relations[key] = (int(relations.get(key, 0)) & ~3) | (raw & 3)
			if from_owner == self_owner or to_owner == self_owner:
				var other := to_owner if from_owner == self_owner else from_owner
				var hostile := (raw & 3) == 1
				owner_hostile[other] = hostile
				for unit in mission_state.units_by_id.values():
					if int(unit.get("script_owner")) == other and unit.kind != "hero":
						_apply_owner(unit, other)
				events.append({"type": "script_diplomacy", "owner": other, "hostile": hostile})
		11:
			var from_unit = _unit_by_script_id(compiled.get("unit"))
			var to_unit = _unit_by_script_id(compiled.get("unit2"))
			if from_unit != null and to_unit != null and compiled.has("item"):
				var at: int = from_unit.script_items.find(int(compiled.item))
				if at >= 0:
					from_unit.script_items.remove_at(at)
					to_unit.script_items.append(int(compiled.item))
		12:
			var unit = _unit_by_script_id(compiled.get("unit"))
			if unit != null and compiled.has("item"):
				unit.script_items.append(int(compiled.item))
		13:
			var unit = _unit_by_script_id(compiled.get("unit"))
			if unit != null and compiled.has("item"):
				var at: int = unit.script_items.find(int(compiled.item))
				if at >= 0:
					unit.script_items.remove_at(at)
		16:
			_set_off_map(_unit_by_script_id(compiled.get("unit")), true)
		17:
			_set_off_map(_unit_by_script_id(compiled.get("unit")), false)
		18:
			var first = _unit_by_script_id(compiled.get("unit"))
			var second = _unit_by_script_id(compiled.get("unit2"))
			if first != null:
				var cell: Vector2i = first.cell
				_set_off_map(first, true)
				if second != null:
					_set_off_map(second, false, cell)
		19:
			if compiled.has("player"):
				_apply_owner(_unit_by_script_id(compiled.get("unit")), int(compiled.player))
		20:
			var unit = _unit_by_script_id(compiled.get("unit"))
			if unit != null:
				unit.script_items.clear()
				sacks[unit.cell] = int(sacks.get(unit.cell, 0)) + 1
				events.append({"type": "script_sack_dropped", "unit_id": unit.id, "cell": unit.cell})
		22:
			if compiled.has("player"):
				for unit in _group_members(compiled.get("group")):
					_apply_owner(unit, int(compiled.player))
		23:
			if compiled.has("player") and int(compiled.player) == self_owner:
				var amount := _p(compiled, 0)
				mission_state.campaign.gold = maxi(0, int(mission_state.campaign.gold) + amount)
				events.append({"type": "script_gold", "amount": amount, "gold": int(mission_state.campaign.gold)})
		27:
			var unit = _unit_by_script_id(compiled.get("unit"))
			if unit != null:
				var target := Vector2i(_p(compiled, 0), _p(compiled, 1))
				if unit.off_map:
					_set_off_map(unit, false, target)
				else:
					if not mission_state.grid.is_walkable(target, unit.id):
						target = mission_state.grid.find_nearest_walkable(target, 8, unit.id)
					if target != Vector2i(-1, -1) and mission_state.grid.move_unit(unit.id, unit.cell, target):
						unit.cell = target
						unit.home_cell = target
						events.append({"type": "script_unit_moved", "unit_id": unit.id, "cell": target})
		28:
			var from_unit = _unit_by_script_id(compiled.get("unit"))
			var to_unit = _unit_by_script_id(compiled.get("unit2"))
			if from_unit != null and to_unit != null:
				for item in from_unit.script_items:
					to_unit.script_items.append(item)
				from_unit.script_items.clear()
		32:
			for unit in _group_members(compiled.get("group")):
				_set_off_map(unit, true)
		33:
			for unit in _group_members(compiled.get("group")):
				_set_off_map(unit, false)
		34:
			var unit = _unit_by_script_id(compiled.get("unit"))
			if unit != null:
				var selector := _p(compiled, 0)
				var value := _p(compiled, 1) & 0xffff
				if selector == 6:
					var was_dead: bool = not unit.is_alive()
					unit.hp = mini(unit.max_hp, value)
					if value > 0 and was_dead:
						unit.looted = false
						if not unit.off_map and not mission_state.grid.place_unit(unit.id, unit.cell):
							var free_cell: Vector2i = mission_state.grid.find_nearest_walkable(unit.cell, 8, unit.id)
							if free_cell != Vector2i(-1, -1):
								unit.cell = free_cell
								mission_state.grid.place_unit(unit.id, free_cell)
					elif value == 0 and not was_dead:
						mission_state.grid.remove_unit(unit.id, unit.cell)
				elif selector == 15:
					unit.script_armor_bonus = value
				elif selector == 16:
					unit.apply_status("armored", 600, value)
		38:
			if compiled.has("item"):
				for unit in mission_state.units_by_id.values():
					var at: int = unit.script_items.find(int(compiled.item))
					if at >= 0:
						unit.script_items.remove_at(at)
		6:
			# Group order; selector semantics from the web host (spec):
			# 1/18 guard post, 2/4 move, 5 attack-move, 14 patrol,
			# 3 hold, 10 attack unit, 11 defend unit, 15 follow unit,
			# 17 guard the group leader's cell.
			var selector := _p(compiled, 0)
			var members := _group_members(compiled.get("group"))
			var target = _unit_by_script_id(compiled.get("unit"))
			for member in members:
				if member.off_map:
					continue
				match selector:
					1, 18:
						member.script_order = "guard"
						member.home_cell = member.cell
						member.script_guard_range = (_p(compiled, 1) & 0xff) if _p(compiled, 1) != 0 else (20 if selector == 18 else 6)
						member.aggro_range = maxf(member.aggro_range, float(member.script_guard_range))
					2, 4, 5, 14:
						var goal := Vector2i(_p(compiled, 1) & 0xff, _p(compiled, 2) & 0xff)
						if formation_mode == 2 and selector in [4, 5] and not members.is_empty():
							goal += member.cell - members[0].cell
						member.script_order = "patrol" if selector == 14 else "attack_move" if selector == 5 else "move"
						member.script_order_cell = goal
						member.alerted = selector == 5
						if selector == 14:
							member.patrol_cells = [member.cell, goal]
							member.patrol_index = 1
					3:
						member.script_order = "hold"
					10:
						member.script_order = "attack"
						member.script_order_target_id = str(target.id) if target != null else ""
						member.current_target_id = member.script_order_target_id
						member.alerted = target != null
					11, 15:
						member.script_order = "defend" if selector == 11 else "follow"
						member.script_order_target_id = str(target.id) if target != null else ""
						member.script_guard_range = (_p(compiled, 1) & 0xff) if (_p(compiled, 1) & 0xff) != 0 else 3
					17:
						# Group patrol around a shared point (spec
						# program 17): patrol between own cell and a
						# point 20 cells away in a fixed direction.
						member.script_order = "patrol"
						var anchor: Vector2i = members[0].cell if not members.is_empty() else member.cell
						member.patrol_cells = [member.cell, anchor + Vector2i(20, 0)]
						member.patrol_index = 1
					_:
						_add_unsupported("action:6:%d" % selector)
			events.append({"type": "script_group_order", "selector": selector, "members": members.size()})
		21:
			script_cast(Vector2i(_p(compiled, 0) & 0xff, _p(compiled, 1) & 0xff),
				Vector2i(_p(compiled, 2) & 0xff, _p(compiled, 3) & 0xff), null,
				_p(compiled, 4) & 0xff, 99 if _p(compiled, 5) == 0 else _p(compiled, 5), events)
		24:
			var cast_target = _unit_by_script_id(compiled.get("unit"))
			if cast_target != null:
				script_cast(Vector2i(_p(compiled, 0) & 0xff, _p(compiled, 1) & 0xff),
					cast_target.cell, cast_target, _p(compiled, 2) & 0xff, _p(compiled, 3), events)
		25:
			# Cell event: kind/power bytes, event cell, then source
			# (p4,p5) and target (p6,p7); p4 == 0 makes both the event
			# cell. Blocked cells drop the event (plane-2 bit 0).
			var trap_cell := Vector2i(_p(compiled, 2) & 0xff, _p(compiled, 3) & 0xff)
			var spell := _p(compiled, 0) & 0xff
			cell_traps.erase(trap_cell)
			if spell != 0 and mission_state.grid.is_in_bounds(trap_cell) and not mission_state.grid.blocked_cells.has(trap_cell):
				var dest := trap_cell
				var source := trap_cell
				if _p(compiled, 4) != 0:
					source = Vector2i(_p(compiled, 4) & 0xff, _p(compiled, 5) & 0xff)
					dest = Vector2i(_p(compiled, 6) & 0xff, _p(compiled, 7) & 0xff)
				cell_traps[trap_cell] = {"spell": spell, "power": _p(compiled, 1) & 0xff,
					"dest": dest, "source": source, "remaining": -1}
			events.append({"type": "script_trap_set", "cell": trap_cell, "spell": spell})
		39:
			# Clears the group's forced-activity dword (record+0x48);
			# orders themselves stay. Approximation: drop alerted.
			for member in _group_members(compiled.get("group")):
				member.alerted = false
		7:
			formation_mode = _p(compiled, 0) & 0xff
		29:
			# Remaining time of cell area effects matching spell p2.
			# Units are not named in the spec; counted in trap passes.
			var trap_cell := Vector2i(_p(compiled, 0) & 0xff, _p(compiled, 1) & 0xff)
			if cell_traps.has(trap_cell) and int(cell_traps[trap_cell].spell) == _p(compiled, 2):
				cell_traps[trap_cell]["remaining"] = _p(compiled, 3) & 0xffff
		30:
			# Remaining duration of unit effects matching spell p0.
			# >9600 (and 0, which wraps) is effectively permanent.
			var unit = _unit_by_script_id(compiled.get("unit"))
			if unit != null:
				var duration := _p(compiled, 1) & 0xffff
				var seconds := 9999.0 if duration == 0 or duration > 9600 else float(duration) / 16.0
				for status_id in _status_ids_for_spell(_p(compiled, 0)):
					if unit.statuses_by_id.has(status_id):
						var status: Dictionary = unit.statuses_by_id[status_id]
						status["remaining"] = seconds
						unit.statuses_by_id[status_id] = status
		35:
			var index := _p(compiled, 0)
			if index >= 0 and index < 1024:
				scenario_vars[index] = _i32(_p(compiled, 1))
			else:
				_add_unsupported("action:35:%d" % index)
		36:
			var slot := 752 + _p(compiled, 0)
			var mode := _p(compiled, 1)
			if slot < 752 or slot >= 1024:
				_add_unsupported("action:36:%d" % _p(compiled, 0))
			else:
				var old := int(scenario_vars.get(slot, 0))
				match mode:
					1:
						if old == 0:
							scenario_vars[slot] = 1
					2:
						if old != 4:
							if old & 4 == 0:
								events.append({"type": "script_objective", "row": _p(compiled, 0), "notify": 253})
							scenario_vars[slot] = 3
					4:
						events.append({"type": "script_objective", "row": _p(compiled, 0), "notify": 254})
						scenario_vars[slot] = 5
					_:
						scenario_vars[slot] = mode
		65538:
			pass
		_:
			var key := "action:%d" % opcode
			_add_unsupported(key)
			if not _unsupported_seen.has(key):
				_unsupported_seen[key] = true
				events.append({"type": "script_unsupported", "opcode": opcode, "label": str(node.get("label", ""))})

## Spell/effect id -> our status ids (check 26, action 30). Only
## effects we model; unknown ids simply never match.
static func _status_ids_for_spell(spell: int) -> Array[String]:
	match spell:
		26:
			return ["petrified"]
		_:
			return []

static func _unit_has_effect(unit: Variant, spell: int) -> bool:
	for status_id in _status_ids_for_spell(spell):
		if unit.statuses_by_id.has(status_id):
			return true
	return false
