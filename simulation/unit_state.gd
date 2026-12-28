class_name UnitState
extends RefCounted

var id: String = ""
var display_name: String = ""
var name_key: String = ""
var kind: String = ""
var is_boss: bool = false
var faction: String = ""
var cell: Vector2i = Vector2i.ZERO
var hp: int = 1
var max_hp: int = 1
var damage: int = 0
var range_cells: int = 1
var resource_points: int = 0
var max_resource_points: int = 0
var ability_ids: Array[String] = []
var cooldowns_by_ability: Dictionary = {}
var statuses_by_id: Dictionary = {}
## RTS/AI fields (web parity): enemies wake inside aggro_range cells (or when
## damaged/alerted), chase up to leash_range from home_cell, then return home.
var aggro_range: float = 7.5
var leash_range: float = 11.0
var home_cell: Vector2i = Vector2i.ZERO
var alerted: bool = false
var grade: int = 1
var form: String = ""
var patrol_cells: Array[Vector2i] = []
var patrol_index: int = 0
var looted: bool = false
var wimpy_fled: bool = false
## Mission mechanics: dormant units are pre-declared in the fixture (so
## saves stay stable) but inactive/hidden until a defence wave wakes
## them. role marks protected/moving NPCs: "caravan", "escort", "lever".
var dormant: bool = false
var role: String = ""
var current_target_id: String = ""
var boss_phase: int = 0
## Imported .alm script identity/state. script_id/group/owner are the
## original record references; off_map units exist for the script but
## occupy no cell and are invisible/inactive until returned.
var script_id: int = 0
var script_group: int = 0
var script_owner: int = 0
var script_items: Array[int] = []
var script_armor_bonus: int = 0
var off_map: bool = false
## Script group order (action 6/7/39): guard/hold/move/attack_move/
## patrol/attack/defend/follow + goal cell / target / guard radius.
var script_order: String = ""
var script_order_cell: Vector2i = Vector2i(-1, -1)
var script_order_target_id: String = ""
var script_guard_range: int = 0
## Exact imported stats (data.bin / authored HP) must not be rescaled by
## party-size/grade/difficulty multipliers a second time.
var exact_stats: bool = false
## Attributes (packages A/D): training/elixirs raise them, combat
## ratings derive from them. Defaults by hero id / enemy grade.
var body: int = 10
var reaction: int = 10
var mind: int = 10
var spirit: int = 10
var level: int = 1
var weapon_form: String = ""
var mastery: Dictionary = {}
## Package E: downed heroes bleed out on a timer instead of dying
## outright; charmed heroes fight for the succubus; summoned units
## expire and follow their caster.
var downed: bool = false
var downed_ticks_left: int = 0
var charmed_by: String = ""
var summoned_by: String = ""
var summon_ticks_left: int = 0
var charm_cooldown_ticks: int = 0
var corpse_used: bool = false
var died_tick: int = -1

static func from_dictionary(data: Dictionary) -> UnitState:
	var unit := UnitState.new()
	unit.id = str(data.get("id", ""))
	unit.display_name = str(data.get("name", unit.id))
	unit.name_key = str(data.get("name_key", ""))
	unit.kind = str(data.get("kind", ""))
	unit.is_boss = bool(data.get("is_boss", false))
	unit.faction = str(data.get("faction", "neutral"))
	var cell_data: Array = data.get("cell", [0, 0])
	unit.cell = Vector2i(int(cell_data[0]), int(cell_data[1]))
	unit.home_cell = unit.cell
	unit.aggro_range = maxf(0.0, float(data.get("aggro_range", 7.5 if unit.kind == "enemy" else 8.0)))
	unit.leash_range = maxf(unit.aggro_range, float(data.get("leash_range", 11.0)))
	unit.max_hp = maxi(1, int(data.get("max_hp", 1)))
	unit.hp = clampi(int(data.get("hp", unit.max_hp)), 0, unit.max_hp)
	unit.damage = maxi(0, int(data.get("damage", 0)))
	unit.grade = clampi(int(data.get("grade", 1)), 1, 5)
	unit.form = str(data.get("form", ""))
	unit.dormant = bool(data.get("dormant", false))
	unit.role = str(data.get("role", ""))
	unit.script_id = int(data.get("script_id", 0))
	unit.script_group = int(data.get("script_group", 0))
	unit.script_owner = int(data.get("script_owner", 0))
	unit.script_armor_bonus = maxi(0, int(data.get("armor_bonus", 0)))
	unit.off_map = bool(data.get("off_map", false))
	unit.exact_stats = bool(data.get("exact_stats", false))
	for item_value in data.get("script_items", []):
		unit.script_items.append(int(item_value))
	unit.range_cells = maxi(1, int(data.get("range", 1)))
	var defaults := _attribute_defaults(unit.id, unit.kind, unit.grade, unit.is_boss)
	unit.body = clampi(int(data.get("body", defaults.body)), 1, 99)
	unit.reaction = clampi(int(data.get("reaction", defaults.reaction)), 1, 99)
	unit.mind = clampi(int(data.get("mind", defaults.mind)), 1, 99)
	unit.spirit = clampi(int(data.get("spirit", defaults.spirit)), 1, 99)
	unit.level = clampi(int(data.get("level", defaults.level)), 1, 30)
	unit.weapon_form = str(data.get("weapon_form", ""))
	if typeof(data.get("mastery", null)) == TYPE_DICTIONARY:
		unit.mastery = data.mastery.duplicate(true)
	unit.max_resource_points = maxi(0, int(data.get("max_resource", data.get("resource", 0))))
	unit.resource_points = clampi(int(data.get("resource", unit.max_resource_points)), 0, unit.max_resource_points)
	for patrol_value in data.get("patrol", []):
		if typeof(patrol_value) == TYPE_ARRAY and patrol_value.size() >= 2:
			unit.patrol_cells.append(Vector2i(int(patrol_value[0]), int(patrol_value[1])))
	for ability_value in data.get("abilities", []):
		var ability_id := str(ability_value)
		if not ability_id.is_empty() and not unit.ability_ids.has(ability_id):
			unit.ability_ids.append(ability_id)
	return unit

static func _attribute_defaults(unit_id: String, kind: String, grade: int, boss: bool) -> Dictionary:
	match unit_id:
		"hero_lyra": return {"body": 9, "reaction": 11, "mind": 14, "spirit": 12, "level": 1}
		"hero_bram": return {"body": 14, "reaction": 10, "mind": 8, "spirit": 10, "level": 1}
		"hero_nyx": return {"body": 9, "reaction": 13, "mind": 12, "spirit": 11, "level": 1}
		"hero_sella": return {"body": 10, "reaction": 14, "mind": 10, "spirit": 11, "level": 1}
		"hero_mira": return {"body": 9, "reaction": 10, "mind": 12, "spirit": 14, "level": 1}
	if kind == "hero":
		return {"body": 11, "reaction": 11, "mind": 10, "spirit": 10, "level": 1}
	var bump := (grade - 1) * 2 + (3 if boss else 0)
	return {"body": 10 + bump, "reaction": 9 + bump, "mind": 8 + bump, "spirit": 8 + bump, "level": grade}

func attribute(attr: String) -> int:
	match attr:
		"body": return body
		"reaction": return reaction
		"mind": return mind
		"spirit": return spirit
	return 10

func set_attribute(attr: String, value: int) -> void:
	match attr:
		"body": body = clampi(value, 1, 99)
		"reaction": reaction = clampi(value, 1, 99)
		"mind": mind = clampi(value, 1, 99)
		"spirit": spirit = clampi(value, 1, 99)

func is_alive() -> bool:
	return hp > 0

## Standing = can act/be targeted normally (not downed).
func is_standing() -> bool:
	return hp > 0 and not downed

func health_fraction() -> float:
	return float(hp) / float(maxi(max_hp, 1))

func has_status(status_id: String) -> bool:
	var status: Dictionary = statuses_by_id.get(status_id, {})
	return int(status.get("remaining_ticks", 0)) > 0

func is_immobilized() -> bool:
	return has_status("petrified")

func to_save_dictionary() -> Dictionary:
	return {
		"id": id,
		"cell": [cell.x, cell.y],
		"hp": hp,
		"resource_points": resource_points,
		"cooldowns_by_ability": cooldowns_by_ability.duplicate(true),
		"statuses_by_id": statuses_by_id.duplicate(true),
		"dormant": dormant,
		"alerted": alerted,
		"off_map": off_map,
		"script_items": script_items.duplicate(),
		"script_armor_bonus": script_armor_bonus,
		"script_owner": script_owner,
		"script_order": script_order,
		"script_order_cell": [script_order_cell.x, script_order_cell.y],
		"script_order_target_id": script_order_target_id,
		"script_guard_range": script_guard_range,
		"kind": kind,
		"faction": faction,
		"body": body, "reaction": reaction, "mind": mind, "spirit": spirit,
		"level": level, "weapon_form": weapon_form,
		"mastery": mastery.duplicate(true),
		"downed": downed, "downed_ticks_left": downed_ticks_left,
		"charmed_by": charmed_by, "charm_cooldown_ticks": charm_cooldown_ticks, "summoned_by": summoned_by,
		"summon_ticks_left": summon_ticks_left,
		"ability_ids": ability_ids.duplicate(),
		"form": form, "max_hp": max_hp, "damage": damage,
		"range": range_cells, "max_resource": max_resource_points,
		"grade": grade, "is_boss": is_boss, "corpse_used": corpse_used,
		"died_tick": died_tick, "name": display_name, "name_key": name_key
	}

func apply_status(status_id: String, duration_ticks: int, magnitude: int) -> void:
	if status_id.is_empty() or duration_ticks <= 0:
		return
	var current: Dictionary = statuses_by_id.get(status_id, {})
	statuses_by_id[status_id] = {
		"remaining_ticks": maxi(duration_ticks, int(current.get("remaining_ticks", 0))),
		"magnitude": maxi(magnitude, int(current.get("magnitude", 0)))
	}

func advance_timed_state() -> void:
	for ability_id in cooldowns_by_ability.keys():
		var remaining := int(cooldowns_by_ability[ability_id]) - 1
		if remaining <= 0:
			cooldowns_by_ability.erase(ability_id)
		else:
			cooldowns_by_ability[ability_id] = remaining
	for status_id in statuses_by_id.keys():
		var status: Dictionary = statuses_by_id[status_id]
		var remaining := int(status.get("remaining_ticks", 0)) - 1
		if remaining <= 0:
			statuses_by_id.erase(status_id)
		else:
			status["remaining_ticks"] = remaining
			statuses_by_id[status_id] = status
