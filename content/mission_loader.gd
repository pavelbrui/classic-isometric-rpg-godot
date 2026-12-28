class_name MissionLoader
extends RefCounted

const SpellCatalogScript = preload("res://simulation/spell_catalog.gd")

static func load_fixture(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": false, "errors": ["Mission fixture does not exist: %s" % path]}
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		return {"ok": false, "errors": ["Mission fixture is empty: %s" % path]}
	var parser := JSON.new()
	var parse_error := parser.parse(text)
	if parse_error != OK:
		return {"ok": false, "errors": ["Invalid JSON at line %d: %s" % [parser.get_error_line(), parser.get_error_message()]]}
	if typeof(parser.data) != TYPE_DICTIONARY:
		return {"ok": false, "errors": ["Mission root must be a JSON object."]}
	return validate(parser.data)

static func validate(data: Dictionary) -> Dictionary:
	var errors: Array[String] = []
	var global_ids: Dictionary = {}
	var map_value: Variant = data.get("map", {})
	if typeof(map_value) != TYPE_DICTIONARY:
		return {"ok": false, "errors": ["Mission map must be a JSON object."]}
	var map_data: Dictionary = map_value
	var width := int(map_data.get("width", 0))
	var height := int(map_data.get("height", 0))
	if width < 1 or height < 1 or width > 128 or height > 128:
		errors.append("Map dimensions must be between 1 and 128 cells.")
		return {"ok": false, "errors": errors}

	var tile_count := int(map_data.get("tile_count", 0))
	if tile_count < 1 or tile_count > 256:
		errors.append("Map tile_count must be between 1 and 256.")
	var palette_value: Variant = map_data.get("tile_palette", {})
	if typeof(palette_value) != TYPE_DICTIONARY:
		errors.append("Map tile_palette must be an object.")
	else:
		for palette_name in palette_value.keys():
			var tile_id := int(palette_value[palette_name])
			if tile_id < 0 or tile_id >= tile_count:
				errors.append("Tile palette '%s' is outside the declared tile range." % str(palette_name))

	var blocked_cells: Dictionary = {}
	for field in ["blocked", "decor"]:
		var cell_values: Variant = map_data.get(field, [])
		if typeof(cell_values) != TYPE_ARRAY:
			errors.append("Map field '%s' must be an array of [x, y] cells." % field)
			continue
		for cell_value in cell_values:
			var cell_result := _parse_cell(cell_value, width, height, "map.%s" % field)
			if not bool(cell_result.get("ok", false)):
				errors.append(str(cell_result.get("error", "Invalid map cell.")))
			else:
				blocked_cells[cell_result.cell] = true

	var terrain_values: Variant = map_data.get("terrain", [])
	if typeof(terrain_values) != TYPE_ARRAY:
		errors.append("Map field 'terrain' must be an array.")
	else:
		for terrain_value in terrain_values:
			if typeof(terrain_value) != TYPE_DICTIONARY:
				errors.append("Each terrain override must be an object.")
				continue
			var terrain_cell := _parse_cell(terrain_value.get("cell", []), width, height, "map.terrain.cell")
			if not bool(terrain_cell.get("ok", false)):
				errors.append(str(terrain_cell.get("error", "Invalid terrain cell.")))
			if not ["grass", "dark_grass", "path", "water", "shallow", "bridge", "moss", "sand", "rock", "stone", "swamp"].has(str(terrain_value.get("kind", ""))):
				errors.append("Unknown terrain kind '%s'." % str(terrain_value.get("kind", "")))

	var prop_values: Variant = map_data.get("props", [])
	if typeof(prop_values) != TYPE_ARRAY:
		errors.append("Map field 'props' must be an array.")
	else:
		for prop_value in prop_values:
			if typeof(prop_value) != TYPE_DICTIONARY:
				errors.append("Each prop entry must be an object.")
				continue
			var prop_cell := _parse_cell(prop_value.get("cell", []), width, height, "map.props.cell")
			if not bool(prop_cell.get("ok", false)):
				errors.append(str(prop_cell.get("error", "Invalid prop cell.")))
			var prop_kind := str(prop_value.get("kind", ""))
			if not ["oak", "pine", "willow", "autumn", "dead_tree", "bush", "rock", "stump", "crystal", "house", "ruin_wall", "ruin_pillar", "tower", "campfire", "signpost", "chest", "well", "haystack", "gravestone", "obelisk", "gate_closed", "gate_open"].has(prop_kind):
				errors.append("Unknown prop kind '%s'." % prop_kind)
			elif bool(prop_cell.get("ok", false)) and prop_kind not in ["bush", "campfire", "signpost", "gate_open"]:
				blocked_cells[prop_cell.cell] = true

	var units_by_id: Dictionary = {}
	var units_by_kind: Dictionary = {}
	var unit_values: Variant = data.get("units", [])
	if typeof(unit_values) != TYPE_ARRAY:
		errors.append("Mission units must be an array.")
	else:
		var occupied_spawn_cells: Dictionary = {}
		for unit_value in unit_values:
			if typeof(unit_value) != TYPE_DICTIONARY:
				errors.append("Each unit entry must be an object.")
				continue
			var unit_id := str(unit_value.get("id", ""))
			_register_id(unit_id, "unit", global_ids, errors)
			var kind := str(unit_value.get("kind", ""))
			if not ["hero", "npc", "enemy"].has(kind):
				errors.append("Unit '%s' has unsupported kind '%s'." % [unit_id, kind])
			if not unit_id.is_empty():
				units_by_id[unit_id] = unit_value
				units_by_kind[unit_id] = kind
			var cell_result := _parse_cell(unit_value.get("cell", []), width, height, "unit.%s.cell" % unit_id)
			if not bool(cell_result.get("ok", false)):
				errors.append(str(cell_result.get("error", "Invalid spawn cell.")))
			else:
				var cell: Vector2i = cell_result.cell
				if blocked_cells.has(cell):
					errors.append("Unit '%s' spawns in a blocked cell %s." % [unit_id, cell])
				if occupied_spawn_cells.has(cell):
					errors.append("Units '%s' and '%s' share spawn cell %s." % [str(occupied_spawn_cells[cell]), unit_id, cell])
				occupied_spawn_cells[cell] = unit_id
			if int(unit_value.get("max_hp", 0)) < 1:
				errors.append("Unit '%s' needs max_hp >= 1." % unit_id)

	var effect_defs := _register_definitions(data, "effects", global_ids, errors)
	var ability_defs := _register_definitions(data, "abilities", global_ids, errors)
	var dialogue_defs := _register_definitions(data, "dialogues", global_ids, errors)
	var quest_defs := _register_definitions(data, "quests", global_ids, errors)
	var item_defs := _register_definitions(data, "items", global_ids, errors)
	_register_definitions(data, "triggers", global_ids, errors)

	for ability_id_value in ability_defs.keys():
		var ability: Dictionary = ability_defs[ability_id_value]
		var effect_id := str(ability.get("effect_id", ""))
		if not effect_defs.has(effect_id):
			errors.append("Ability '%s' references missing effect '%s'." % [str(ability_id_value), effect_id])
		_require_localization(ability.get("name_key", ""), "ability %s" % str(ability_id_value), data, errors)
	for unit_id_value in units_by_id.keys():
		var unit: Dictionary = units_by_id[unit_id_value]
		var ability_values: Variant = unit.get("abilities", [])
		if typeof(ability_values) != TYPE_ARRAY:
			errors.append("Unit '%s' abilities must be an array." % str(unit_id_value))
			continue
		for ability_id_value in ability_values:
			if not ability_defs.has(str(ability_id_value)) and not SpellCatalogScript.spell_ids().has(str(ability_id_value)):
				errors.append("Unit '%s' references missing ability '%s'." % [str(unit_id_value), str(ability_id_value)])

	var party_value: Variant = data.get("party", [])
	if typeof(party_value) != TYPE_ARRAY:
		errors.append("Party must be an array of hero IDs.")
	else:
		var party_seen: Dictionary = {}
		for party_id_value in party_value:
			var party_id := str(party_id_value)
			if party_seen.has(party_id):
				errors.append("Duplicate party ID '%s'." % party_id)
			party_seen[party_id] = true
			if not units_by_id.has(party_id) or str(units_by_kind.get(party_id, "")) != "hero":
				errors.append("Party ID '%s' does not resolve to a hero." % party_id)

	for dialogue_id_value in dialogue_defs.keys():
		var dialogue: Dictionary = dialogue_defs[dialogue_id_value]
		var speaker_id := str(dialogue.get("speaker_id", ""))
		if str(units_by_kind.get(speaker_id, "")) != "npc":
			errors.append("Dialogue '%s' speaker '%s' does not resolve to an NPC." % [str(dialogue_id_value), speaker_id])
		_require_localization(dialogue.get("text_key", ""), "dialogue %s" % str(dialogue_id_value), data, errors)

	var quest_stages: Dictionary = {}
	for quest_id_value in quest_defs.keys():
		var quest: Dictionary = quest_defs[quest_id_value]
		var stages_value: Variant = quest.get("stages", [])
		if typeof(stages_value) != TYPE_ARRAY or stages_value.is_empty():
			errors.append("Quest '%s' must define stages." % str(quest_id_value))
			quest_stages[str(quest_id_value)] = {}
			continue
		var stage_set: Dictionary = {}
		for stage_value in stages_value:
			var stage_id := str(stage_value)
			if stage_id.is_empty() or stage_set.has(stage_id):
				errors.append("Quest '%s' has an empty or duplicate stage ID." % str(quest_id_value))
			stage_set[stage_id] = true
		var initial_stage := str(quest.get("initial_stage", ""))
		if not stage_set.has(initial_stage):
			errors.append("Quest '%s' initial stage does not exist." % str(quest_id_value))
		quest_stages[str(quest_id_value)] = stage_set
		_require_localization(quest.get("title_key", ""), "quest %s" % str(quest_id_value), data, errors)

	for item_id_value in item_defs.keys():
		var item: Dictionary = item_defs[item_id_value]
		if int(item.get("max_stack", 1)) < 1:
			errors.append("Item '%s' max_stack must be positive." % str(item_id_value))
		if not bool(item.get("stackable", false)) and int(item.get("max_stack", 1)) != 1:
			errors.append("Non-stackable item '%s' must have max_stack=1." % str(item_id_value))
		_require_localization(item.get("name_key", ""), "item %s" % str(item_id_value), data, errors)

	var trigger_values: Variant = data.get("triggers", [])
	if typeof(trigger_values) != TYPE_ARRAY:
		errors.append("Triggers must be an array.")
	else:
		for trigger_value in trigger_values:
			if typeof(trigger_value) != TYPE_DICTIONARY:
				continue
			var trigger: Dictionary = trigger_value
			var event_name := str(trigger.get("event", ""))
			var quest_id := str(trigger.get("quest_id", ""))
			if not ["interaction", "enemy_defeated", "caravan_arrived", "escort_arrived", "route_started", "wave_arrived"].has(event_name):
				errors.append("Trigger '%s' has unsupported event '%s'." % [str(trigger.get("id", "")), event_name])
			var trigger_action := str(trigger.get("action", ""))
			if not trigger_action.is_empty() and trigger_action not in ["open_gate", "close_gate"]:
				errors.append("Trigger '%s' has unsupported action '%s'." % [str(trigger.get("id", "")), trigger_action])
			if quest_id.is_empty() and trigger_action.is_empty():
				errors.append("Trigger '%s' needs a quest or an action." % str(trigger.get("id", "")))
			elif not quest_id.is_empty() and not quest_defs.has(quest_id):
				errors.append("Trigger '%s' references missing quest '%s'." % [str(trigger.get("id", "")), quest_id])
			else:
				var stages: Dictionary = quest_stages.get(quest_id, {})
				var from_stage := str(trigger.get("from_stage", ""))
				var to_stage := str(trigger.get("to_stage", ""))
				if not stages.has(from_stage) or (to_stage != "complete" and not stages.has(to_stage)):
					errors.append("Trigger '%s' references a missing quest stage." % str(trigger.get("id", "")))
			if event_name == "interaction" and str(units_by_kind.get(str(trigger.get("source_id", "")), "")) != "npc":
				errors.append("Interaction trigger '%s' source must resolve to an NPC." % str(trigger.get("id", "")))
			if event_name == "enemy_defeated" and str(units_by_kind.get(str(trigger.get("target_id", "")), "")) != "enemy":
				errors.append("Defeat trigger '%s' target must resolve to an enemy." % str(trigger.get("id", "")))

	var starting_inventory: Variant = data.get("starting_inventory", [])
	if typeof(starting_inventory) != TYPE_ARRAY:
		errors.append("starting_inventory must be an array.")
	else:
		var instance_ids: Dictionary = {}
		for record_value in starting_inventory:
			if typeof(record_value) != TYPE_DICTIONARY:
				errors.append("Starting inventory entries must be objects.")
				continue
			var record: Dictionary = record_value
			var owner_id := str(record.get("owner_id", ""))
			var item_id := str(record.get("item_def_id", ""))
			var instance_id := str(record.get("instance_id", ""))
			if str(units_by_kind.get(owner_id, "")) != "hero":
				errors.append("Starting inventory owner '%s' must be a party hero." % owner_id)
			if not item_defs.has(item_id):
				errors.append("Starting inventory references missing item '%s'." % item_id)
			_register_id(instance_id, "item instance", global_ids, errors)
			if instance_ids.has(instance_id):
				errors.append("Duplicate item instance ID '%s'." % instance_id)
			instance_ids[instance_id] = true
			if item_defs.has(item_id):
				var item_definition: Dictionary = item_defs[item_id]
				var quantity := int(record.get("quantity", 1))
				if quantity < 1 or quantity > int(item_definition.get("max_stack", 1)):
					errors.append("Starting item '%s' quantity exceeds its stack rules." % instance_id)

	var rules: Variant = data.get("mission_rules", {})
	if typeof(rules) != TYPE_DICTIONARY:
		errors.append("mission_rules must be an object.")
	else:
		if not ["eliminate_all_enemies", "survive_waves", "caravan_arrives", "escort_arrives", "quest_complete", "script"].has(str(rules.get("victory", "eliminate_all_enemies"))):
			errors.append("Mission victory rule is unsupported.")
		if not ["no_living_heroes", "protected_dies", "script"].has(str(rules.get("defeat", "no_living_heroes"))):
			errors.append("Mission defeat rule is unsupported.")

	var imported_script_value: Variant = data.get("imported_script", {})
	if typeof(imported_script_value) != TYPE_DICTIONARY:
		errors.append("imported_script must be an object.")
	else:
		for field in ["actions", "checks", "triggers"]:
			var nodes_value: Variant = imported_script_value.get(field, [])
			if typeof(nodes_value) != TYPE_ARRAY or nodes_value.size() > 4000:
				errors.append("imported_script.%s must be an array of at most 4000 nodes." % field)
				continue
			for node_value in nodes_value:
				if typeof(node_value) != TYPE_DICTIONARY:
					errors.append("imported_script.%s entries must be objects." % field)
					break
		if typeof(rules) == TYPE_DICTIONARY and str(rules.get("victory", "")) == "script" and imported_script_value.is_empty():
			errors.append("Script victory needs an imported_script program.")

	# Mission mechanics: gates/levers, defence waves, caravan/escort routes.
	var mechanics_value: Variant = data.get("mechanics", {})
	if typeof(mechanics_value) != TYPE_DICTIONARY:
		errors.append("mechanics must be an object.")
	else:
		var mechanics: Dictionary = mechanics_value
		var gate_ids: Dictionary = {}
		for gate_value in mechanics.get("gates", []):
			if typeof(gate_value) != TYPE_DICTIONARY:
				errors.append("Each gate entry must be an object.")
				continue
			var gate_id := str(gate_value.get("id", ""))
			_register_id(gate_id, "gate", global_ids, errors)
			gate_ids[gate_id] = true
			var gate_cell := _parse_cell(gate_value.get("cell", []), width, height, "mechanics.gates.cell")
			if not bool(gate_cell.get("ok", false)):
				errors.append(str(gate_cell.get("error", "Invalid gate cell.")))
			var lever_id := str(gate_value.get("lever_id", ""))
			if not lever_id.is_empty() and str(units_by_kind.get(lever_id, "")) != "npc":
				errors.append("Gate '%s' lever must resolve to an NPC." % gate_id)
		for trigger_value in data.get("triggers", []):
			if typeof(trigger_value) == TYPE_DICTIONARY and str(trigger_value.get("action", "")) in ["open_gate", "close_gate"]:
				if not gate_ids.has(str(trigger_value.get("gate_id", ""))):
					errors.append("Trigger '%s' references missing gate '%s'." % [str(trigger_value.get("id", "")), str(trigger_value.get("gate_id", ""))])
		for wave_value in mechanics.get("waves", []):
			if typeof(wave_value) != TYPE_DICTIONARY:
				errors.append("Each wave entry must be an object.")
				continue
			_register_id(str(wave_value.get("id", "")), "wave", global_ids, errors)
			if int(wave_value.get("at_tick", -1)) < 0:
				errors.append("Wave '%s' at_tick must be non-negative." % str(wave_value.get("id", "")))
			for wave_unit_id in wave_value.get("unit_ids", []):
				if str(units_by_kind.get(str(wave_unit_id), "")) != "enemy":
					errors.append("Wave '%s' unit '%s' must resolve to an enemy." % [str(wave_value.get("id", "")), str(wave_unit_id)])
		for route_key in ["caravan", "escort"]:
			var route_value: Variant = mechanics.get(route_key, {})
			if typeof(route_value) != TYPE_DICTIONARY:
				errors.append("mechanics.%s must be an object." % route_key)
				continue
			if route_value.is_empty():
				continue
			var route_unit_id := str(route_value.get("unit_id", ""))
			if str(units_by_kind.get(route_unit_id, "")) != "npc":
				errors.append("mechanics.%s unit must resolve to an NPC." % route_key)
			var waypoint_values: Variant = route_value.get("waypoints", [])
			if typeof(waypoint_values) != TYPE_ARRAY or waypoint_values.is_empty():
				errors.append("mechanics.%s needs at least one waypoint." % route_key)
			else:
				for waypoint_value in waypoint_values:
					var waypoint := _parse_cell(waypoint_value, width, height, "mechanics.%s.waypoints" % route_key)
					if not bool(waypoint.get("ok", false)):
						errors.append(str(waypoint.get("error", "Invalid waypoint.")))
					elif blocked_cells.has(waypoint.cell):
						errors.append("mechanics.%s waypoint %s is blocked." % [route_key, str(waypoint.cell)])


	if errors.is_empty():
		return {"ok": true, "data": data, "errors": []}
	return {"ok": false, "errors": errors}

static func _register_definitions(data: Dictionary, field: String, global_ids: Dictionary, errors: Array[String]) -> Dictionary:
	var result: Dictionary = {}
	var values: Variant = data.get(field, [])
	if typeof(values) != TYPE_ARRAY:
		errors.append("Mission field '%s' must be an array." % field)
		return result
	for value in values:
		if typeof(value) != TYPE_DICTIONARY:
			errors.append("Each '%s' entry must be an object." % field)
			continue
		var entry: Dictionary = value
		var id := str(entry.get("id", ""))
		_register_id(id, field.trim_suffix("s"), global_ids, errors)
		if not id.is_empty():
			result[id] = entry
	return result

static func _register_id(id: String, kind: String, global_ids: Dictionary, errors: Array[String]) -> void:
	if id.is_empty() or id.length() > 128 or id.contains(" "):
		errors.append("%s requires a stable non-empty ID without spaces." % kind.capitalize())
	elif global_ids.has(id):
		errors.append("Duplicate stable ID '%s' across content." % id)
	else:
		global_ids[id] = kind

static func _require_localization(value: Variant, owner: String, data: Dictionary, errors: Array[String]) -> void:
	var key := str(value)
	var keys: Variant = data.get("localization_keys", [])
	if key.is_empty():
		errors.append("%s is missing a localization key." % owner)
	elif typeof(keys) != TYPE_ARRAY or not keys.has(key):
		errors.append("%s references missing localization key '%s'." % [owner, key])

static func _parse_cell(value: Variant, width: int, height: int, label: String) -> Dictionary:
	if typeof(value) != TYPE_ARRAY or value.size() < 2:
		return {"ok": false, "error": "%s must be a two-number cell." % label}
	if typeof(value[0]) not in [TYPE_INT, TYPE_FLOAT] or typeof(value[1]) not in [TYPE_INT, TYPE_FLOAT]:
		return {"ok": false, "error": "%s coordinates must be numbers." % label}
	var cell := Vector2i(int(value[0]), int(value[1]))
	if cell.x < 0 or cell.y < 0 or cell.x >= width or cell.y >= height:
		return {"ok": false, "error": "%s is outside the %dx%d map." % [label, width, height]}
	return {"ok": true, "cell": cell}
