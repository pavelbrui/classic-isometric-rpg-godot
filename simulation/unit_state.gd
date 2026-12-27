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
	unit.max_hp = maxi(1, int(data.get("max_hp", 1)))
	unit.hp = clampi(int(data.get("hp", unit.max_hp)), 0, unit.max_hp)
	unit.damage = maxi(0, int(data.get("damage", 0)))
	unit.range_cells = maxi(1, int(data.get("range", 1)))
	unit.max_resource_points = maxi(0, int(data.get("max_resource", data.get("resource", 0))))
	unit.resource_points = clampi(int(data.get("resource", unit.max_resource_points)), 0, unit.max_resource_points)
	for ability_value in data.get("abilities", []):
		var ability_id := str(ability_value)
		if not ability_id.is_empty() and not unit.ability_ids.has(ability_id):
			unit.ability_ids.append(ability_id)
	return unit

func is_alive() -> bool:
	return hp > 0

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
		"statuses_by_id": statuses_by_id.duplicate(true)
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
