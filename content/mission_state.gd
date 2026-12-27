class_name MissionState
extends RefCounted

const GridStateScript = preload("res://simulation/grid_state.gd")
const UnitStateScript = preload("res://simulation/unit_state.gd")
const AbilityDefScript = preload("res://simulation/ability_def.gd")
const EffectDefScript = preload("res://simulation/effect_def.gd")
const DialogueDefScript = preload("res://content/dialogue_def.gd")
const QuestStateScript = preload("res://simulation/quest_state.gd")
const ItemDefScript = preload("res://simulation/item_def.gd")
const InventorySystemScript = preload("res://simulation/inventory_system.gd")
const CampaignStateScript = preload("res://simulation/campaign_state.gd")

var id: String = ""
var title: String = ""
var width: int = 0
var height: int = 0
var grid: GridState
var units_by_id: Dictionary = {}
var party_ids: Array[String] = []
var terrain_by_cell: Dictionary = {}
var decor_cells: Array[Vector2i] = []
var abilities_by_id: Dictionary = {}
var effects_by_id: Dictionary = {}
var dialogues_by_id: Dictionary = {}
var quests_by_id: Dictionary = {}
var quest_states_by_id: Dictionary = {}
var triggers: Array[Dictionary] = []
var item_defs_by_id: Dictionary = {}
var shop_stock: Array[Dictionary] = []
var inventory: RefCounted
var campaign: RefCounted
var victory_rule: String = "eliminate_all_enemies"
var defeat_rule: String = "no_living_heroes"
var reward_id: String = ""
var terminal_state: String = "ongoing"

func configure(data: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	id = str(data.get("id", ""))
	title = str(data.get("title", "Untitled Mission"))
	var map_data: Dictionary = data.get("map", {})
	width = int(map_data.get("width", 0))
	height = int(map_data.get("height", 0))
	var blocked: Array = map_data.get("blocked", []).duplicate(true)
	decor_cells.clear()
	for decor_value in map_data.get("decor", []):
		if typeof(decor_value) == TYPE_ARRAY and decor_value.size() >= 2:
			var decor_cell := Vector2i(int(decor_value[0]), int(decor_value[1]))
			decor_cells.append(decor_cell)
			blocked.append([decor_cell.x, decor_cell.y])
	var weights: Dictionary = {}
	terrain_by_cell.clear()
	for terrain_value in map_data.get("terrain", []):
		if typeof(terrain_value) != TYPE_DICTIONARY:
			continue
		var raw_cell: Array = terrain_value.get("cell", [])
		if raw_cell.size() < 2:
			continue
		var cell := Vector2i(int(raw_cell[0]), int(raw_cell[1]))
		var terrain_kind := str(terrain_value.get("kind", "grass"))
		terrain_by_cell[cell] = terrain_kind
		weights[cell] = _weight_for_terrain(terrain_kind)

	effects_by_id.clear()
	for effect_value in data.get("effects", []):
		if typeof(effect_value) == TYPE_DICTIONARY:
			var effect = EffectDefScript.from_dictionary(effect_value)
			effects_by_id[effect.id] = effect
	abilities_by_id.clear()
	for ability_value in data.get("abilities", []):
		if typeof(ability_value) == TYPE_DICTIONARY:
			var ability = AbilityDefScript.from_dictionary(ability_value)
			abilities_by_id[ability.id] = ability

	grid = GridStateScript.new()
	grid.configure(width, height, blocked, weights)
	units_by_id.clear()
	for unit_value in data.get("units", []):
		if typeof(unit_value) != TYPE_DICTIONARY:
			continue
		var unit = UnitStateScript.from_dictionary(unit_value)
		units_by_id[unit.id] = unit
		if unit.is_alive() and not grid.place_unit(unit.id, unit.cell):
			errors.append("Could not place unit '%s' at %s." % [unit.id, unit.cell])

	party_ids.clear()
	for party_value in data.get("party", []):
		party_ids.append(str(party_value))
	campaign = CampaignStateScript.from_dictionary(data.get("campaign", {"campaign_id": "campaign_%s" % id}))
	campaign.party_member_ids = party_ids.duplicate()

	dialogues_by_id.clear()
	for dialogue_value in data.get("dialogues", []):
		if typeof(dialogue_value) == TYPE_DICTIONARY:
			var dialogue = DialogueDefScript.from_dictionary(dialogue_value)
			dialogues_by_id[dialogue.id] = dialogue

	quests_by_id.clear()
	quest_states_by_id.clear()
	for quest_value in data.get("quests", []):
		if typeof(quest_value) != TYPE_DICTIONARY:
			continue
		var quest_id := str(quest_value.get("id", ""))
		quests_by_id[quest_id] = quest_value.duplicate(true)
		var saved_progress: Dictionary = campaign.quest_progress.get(quest_id, {})
		quest_states_by_id[quest_id] = QuestStateScript.from_definition(quest_value, saved_progress)

	triggers.clear()
	for trigger_value in data.get("triggers", []):
		if typeof(trigger_value) == TYPE_DICTIONARY:
			triggers.append(trigger_value.duplicate(true))

	item_defs_by_id.clear()
	for item_value in data.get("items", []):
		if typeof(item_value) == TYPE_DICTIONARY:
			var item_def = ItemDefScript.from_dictionary(item_value)
			item_defs_by_id[item_def.id] = item_def
	shop_stock.clear()
	for stock_value in data.get("shop_stock", []):
		if typeof(stock_value) == TYPE_DICTIONARY:
			shop_stock.append(stock_value.duplicate(true))
	inventory = InventorySystemScript.new()
	var inventory_errors: Array[String] = inventory.configure(item_defs_by_id, data.get("starting_inventory", []))
	errors.append_array(inventory_errors)

	var mission_rules: Dictionary = data.get("mission_rules", {})
	victory_rule = str(mission_rules.get("victory", "eliminate_all_enemies"))
	defeat_rule = str(mission_rules.get("defeat", "no_living_heroes"))
	reward_id = str(mission_rules.get("reward_id", ""))
	terminal_state = "ongoing"
	for unit in units_by_id.values():
		for ability_id in unit.ability_ids:
			if not abilities_by_id.has(ability_id):
				errors.append("Unit '%s' references missing ability '%s'." % [unit.id, ability_id])
	return errors

func all_units_sorted() -> Array:
	var result: Array = units_by_id.values()
	result.sort_custom(func(a, b): return a.id < b.id)
	return result

func unit_at(cell: Vector2i) -> Variant:
	if not grid.occupied_cells.has(cell):
		return null
	return units_by_id.get(str(grid.occupied_cells[cell]))

func terrain_kind_at(cell: Vector2i) -> String:
	return str(terrain_by_cell.get(cell, "grass"))

func dialogue_for_speaker(speaker_id: String) -> Variant:
	var dialogue_ids: Array = dialogues_by_id.keys()
	dialogue_ids.sort()
	for dialogue_id in dialogue_ids:
		var dialogue = dialogues_by_id[dialogue_id]
		if dialogue.speaker_id == speaker_id:
			return dialogue
	return null

func armor_bonus_for(owner_id: String) -> int:
	if inventory == null:
		return 0
	var snapshot: Dictionary = inventory.snapshot(owner_id)
	var items_by_id: Dictionary = {}
	for item_value in snapshot.get("items", []):
		items_by_id[str(item_value.get("id", ""))] = item_value
	var total := 0
	for instance_id_value in snapshot.get("equipped", {}).values():
		var item_record: Dictionary = items_by_id.get(str(instance_id_value), {})
		var definition = item_defs_by_id.get(str(item_record.get("item_def_id", "")))
		if definition != null:
			total += int(definition.armor_bonus) + int(item_record.get("upgrade_level", 0))
	return total

func apply_triggers(event: Dictionary) -> Array[Dictionary]:
	var generated: Array[Dictionary] = []
	for trigger in triggers:
		if str(trigger.get("event", "")) != str(event.get("type", "")):
			continue
		var source_id := str(trigger.get("source_id", ""))
		var target_id := str(trigger.get("target_id", ""))
		if not source_id.is_empty() and source_id != str(event.get("target_unit_id", event.get("source_id", ""))):
			continue
		if not target_id.is_empty() and target_id != str(event.get("target_id", "")):
			continue
		var quest_id := str(trigger.get("quest_id", ""))
		var quest = quest_states_by_id.get(quest_id)
		if quest == null:
			continue
		var from_stage := str(trigger.get("from_stage", ""))
		var to_stage := str(trigger.get("to_stage", ""))
		if quest.advance(from_stage, to_stage):
			campaign.quest_progress[quest_id] = quest.to_dictionary()
			generated.append({"type": "quest_stage_changed", "quest_id": quest_id, "from_stage": from_stage, "to_stage": to_stage, "complete": quest.complete})
	return generated

func campaign_snapshot() -> Dictionary:
	var progress: Dictionary = {}
	for quest_id_value in quest_states_by_id.keys():
		progress[str(quest_id_value)] = quest_states_by_id[quest_id_value].to_dictionary()
	campaign.quest_progress = progress
	campaign.party_state.clear()
	for party_id in party_ids:
		var party_unit = units_by_id.get(party_id)
		if party_unit != null:
			campaign.party_state[party_id] = party_unit.to_save_dictionary()
	campaign.inventory_snapshot = inventory.to_dictionary()
	var result: Dictionary = campaign.to_dictionary()
	result["item_definitions"] = _item_definitions_to_dictionary()
	return result

func to_save_dictionary() -> Dictionary:
	var result := campaign_snapshot()
	result["mission_id"] = id
	result["terminal_state"] = terminal_state
	var unit_snapshots: Array[Dictionary] = []
	for unit in all_units_sorted():
		unit_snapshots.append(unit.to_save_dictionary())
	result["units"] = unit_snapshots
	return result

func restore_save_dictionary(data: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	if str(data.get("mission_id", "")) != id:
		return ["Save mission ID does not match the loaded mission."]
	var saved_units_value: Variant = data.get("units", null)
	if typeof(saved_units_value) != TYPE_ARRAY:
		return ["Save units must be an array."]
	var saved_units: Dictionary = {}
	var living_cells: Dictionary = {}
	for saved_value in saved_units_value:
		if typeof(saved_value) != TYPE_DICTIONARY:
			errors.append("Saved unit state must be an object.")
			continue
		var saved_unit: Dictionary = saved_value
		var unit_id := str(saved_unit.get("id", ""))
		if not units_by_id.has(unit_id):
			errors.append("Save references missing unit definition '%s'." % unit_id)
			continue
		if saved_units.has(unit_id):
			errors.append("Save contains duplicate unit state '%s'." % unit_id)
			continue
		var cell_value: Variant = saved_unit.get("cell", [])
		if typeof(cell_value) != TYPE_ARRAY or cell_value.size() < 2:
			errors.append("Saved unit '%s' has an invalid cell." % unit_id)
			continue
		var cell := Vector2i(int(cell_value[0]), int(cell_value[1]))
		var unit = units_by_id[unit_id]
		var saved_hp := int(saved_unit.get("hp", -1))
		var saved_resource := int(saved_unit.get("resource_points", unit.resource_points))
		if not grid.is_in_bounds(cell) or grid.blocked_cells.has(cell):
			errors.append("Saved unit '%s' is outside the playable map." % unit_id)
		if saved_hp < 0 or saved_hp > unit.max_hp:
			errors.append("Saved unit '%s' HP is outside its definition bounds." % unit_id)
		if saved_resource < 0 or saved_resource > unit.max_resource_points:
			errors.append("Saved unit '%s' resource is outside its definition bounds." % unit_id)
		if saved_hp > 0:
			if living_cells.has(cell):
				errors.append("Saved living units '%s' and '%s' share a cell." % [str(living_cells[cell]), unit_id])
			living_cells[cell] = unit_id
		var cooldowns: Variant = saved_unit.get("cooldowns_by_ability", {})
		var statuses: Variant = saved_unit.get("statuses_by_id", {})
		var validated_cooldowns: Dictionary = {}
		if typeof(cooldowns) != TYPE_DICTIONARY or typeof(statuses) != TYPE_DICTIONARY:
			errors.append("Saved timed state for unit '%s' must be objects." % unit_id)
		else:
			for ability_id_value in cooldowns.keys():
				var cooldown_id := str(ability_id_value)
				var is_declared_ability: bool = unit.ability_ids.has(cooldown_id)
				var is_basic_attack: bool = unit.kind in ["hero", "enemy"] and cooldown_id == "basic_attack"
				var cooldown_value: Variant = cooldowns[ability_id_value]
				var is_numeric_cooldown: bool = typeof(cooldown_value) == TYPE_INT or typeof(cooldown_value) == TYPE_FLOAT
				var cooldown_number: float = float(cooldown_value) if is_numeric_cooldown else -1.0
				if (not is_declared_ability and not is_basic_attack) or not is_numeric_cooldown or not is_finite(cooldown_number) or cooldown_number < 0.0 or cooldown_number > 2147483647.0 or not is_equal_approx(cooldown_number, roundf(cooldown_number)):
					errors.append("Saved unit '%s' has an invalid ability cooldown." % unit_id)
				else:
					validated_cooldowns[cooldown_id] = int(roundf(cooldown_number))
		saved_units[unit_id] = {"cell": cell, "hp": saved_hp, "resource_points": saved_resource, "cooldowns_by_ability": validated_cooldowns if typeof(cooldowns) == TYPE_DICTIONARY else {}, "statuses_by_id": statuses}
	if saved_units.size() != units_by_id.size():
		errors.append("Save unit roster does not match this mission's stable unit IDs.")

	var saved_party_value: Variant = data.get("party_member_ids", null)
	if typeof(saved_party_value) != TYPE_ARRAY:
		errors.append("Save party_member_ids must be an array.")
	else:
		var seen_party_ids: Dictionary = {}
		for party_id_value in saved_party_value:
			var party_id := str(party_id_value)
			if seen_party_ids.has(party_id):
				errors.append("Save contains duplicate party ID '%s'." % party_id)
			seen_party_ids[party_id] = true
			if not units_by_id.has(party_id) or units_by_id[party_id].kind != "hero":
				errors.append("Save party ID '%s' does not resolve to a hero." % party_id)
	var saved_progress: Variant = data.get("quest_progress", {})
	if typeof(saved_progress) != TYPE_DICTIONARY:
		errors.append("Saved quest_progress must be an object.")
	else:
		for quest_id_value in saved_progress.keys():
			var quest_id := str(quest_id_value)
			if not quest_states_by_id.has(quest_id):
				errors.append("Save references missing quest definition '%s'." % quest_id)
				continue
			if typeof(saved_progress[quest_id_value]) != TYPE_DICTIONARY:
				errors.append("Saved quest state '%s' must be an object." % quest_id)
				continue
			var saved_quest: Dictionary = saved_progress[quest_id_value]
			var stage_id := str(saved_quest.get("stage_id", ""))
			var definition: Dictionary = quests_by_id[quest_id]
			var known_stages: Array = definition.get("stages", [])
			if stage_id != "complete" and not known_stages.has(stage_id):
				errors.append("Save references missing stage '%s' for quest '%s'." % [stage_id, quest_id])
	var requested_terminal_state := str(data.get("terminal_state", "ongoing"))
	if not ["ongoing", "victory", "defeat"].has(requested_terminal_state):
		errors.append("Save has an unsupported mission terminal state.")
	var saved_gold: Variant = data.get("gold", 120)
	var gold_is_numeric: bool = typeof(saved_gold) == TYPE_INT or typeof(saved_gold) == TYPE_FLOAT
	if not gold_is_numeric or float(saved_gold) < 0.0 or float(saved_gold) > 1_000_000_000.0 or not is_equal_approx(float(saved_gold), roundf(float(saved_gold))):
		errors.append("Save gold balance must be a whole number from 0 to 1000000000.")
	var saved_inventory: Variant = data.get("inventory", {"owners": {}})
	if typeof(saved_inventory) != TYPE_DICTIONARY:
		errors.append("Saved inventory must be an object.")
	var candidate_item_defs: Dictionary = item_defs_by_id.duplicate()
	var saved_definitions: Variant = data.get("item_definitions", {})
	if typeof(saved_definitions) == TYPE_DICTIONARY:
		for item_id_value in saved_definitions.keys():
			var item_id := str(item_id_value)
			if candidate_item_defs.has(item_id) or typeof(saved_definitions[item_id_value]) != TYPE_DICTIONARY:
				continue
			var definition_data: Dictionary = saved_definitions[item_id_value]
			if str(definition_data.get("id", item_id)) != item_id or item_id.is_empty():
				continue
			candidate_item_defs[item_id] = ItemDefScript.from_dictionary(definition_data)
	var candidate_inventory = InventorySystemScript.new()
	candidate_inventory.configure(candidate_item_defs)
	if typeof(saved_inventory) == TYPE_DICTIONARY:
		var inventory_errors: Array[String] = candidate_inventory.restore(saved_inventory)
		errors.append_array(inventory_errors)
	if not errors.is_empty():
		return errors

	var candidate_campaign = CampaignStateScript.from_dictionary(data)
	party_ids.clear()
	for party_value in data.get("party_member_ids", []):
		party_ids.append(str(party_value))
	candidate_campaign.party_member_ids = party_ids.duplicate()
	campaign = candidate_campaign
	item_defs_by_id = candidate_item_defs
	inventory = candidate_inventory
	campaign.inventory_snapshot = inventory.to_dictionary()
	grid.occupied_cells.clear()
	for unit in all_units_sorted():
		var snapshot: Dictionary = saved_units[unit.id]
		unit.cell = snapshot.cell
		unit.hp = int(snapshot.hp)
		unit.resource_points = int(snapshot.resource_points)
		unit.cooldowns_by_ability = snapshot.cooldowns_by_ability.duplicate(true)
		unit.statuses_by_id = snapshot.statuses_by_id.duplicate(true)
		if unit.is_alive():
			grid.place_unit(unit.id, unit.cell)
	campaign.party_state.clear()
	for party_id in party_ids:
		var party_unit = units_by_id.get(party_id)
		if party_unit != null:
			campaign.party_state[party_id] = party_unit.to_save_dictionary()
	for quest_id in quest_states_by_id.keys():
		var quest_definition: Dictionary = quests_by_id[quest_id]
		var quest_saved: Dictionary = campaign.quest_progress.get(quest_id, {})
		quest_states_by_id[quest_id] = QuestStateScript.from_definition(quest_definition, quest_saved)
	terminal_state = requested_terminal_state
	return []

func _item_definitions_to_dictionary() -> Dictionary:
	var result: Dictionary = {}
	for item_id_value in item_defs_by_id.keys():
		var item_id := str(item_id_value)
		var definition = item_defs_by_id[item_id_value]
		result[item_id] = {
			"id": item_id,
			"name_key": str(definition.name_key),
			"stackable": bool(definition.stackable),
			"max_stack": int(definition.max_stack),
			"equip_slot": str(definition.equip_slot),
			"armor_bonus": int(definition.armor_bonus)
		}
	return result

static func _weight_for_terrain(kind: String) -> float:
	match kind:
		"path":
			return 0.8
		"moss":
			return 1.15
		"water":
			return 2.0
		_:
			return 1.0
