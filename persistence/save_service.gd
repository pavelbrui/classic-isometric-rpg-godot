class_name SaveService
extends RefCounted

const CURRENT_SCHEMA_VERSION := 2
const DEFAULT_SAVE_PATH := "user://classic_isometric_rpg_save.json"
const MAX_SAVE_BYTES := 1_048_576

func save_state(payload: Dictionary, path: String = DEFAULT_SAVE_PATH) -> Dictionary:
	if path.is_empty() or not _validate_payload(payload).is_empty():
		return {"ok": false, "errors": _validate_payload(payload)}
	var envelope := {"schema_version": CURRENT_SCHEMA_VERSION, "payload": payload.duplicate(true)}
	envelope["checksum"] = _checksum(envelope)
	var encoded := JSON.stringify(envelope, "\t").to_utf8_buffer()
	if encoded.size() > MAX_SAVE_BYTES:
		return {"ok": false, "errors": ["Save exceeds the 1 MiB size limit."]}
	var temp_path := path + ".tmp"
	var backup_path := path + ".bak"
	var file := FileAccess.open(temp_path, FileAccess.WRITE)
	if file == null:
		return {"ok": false, "errors": ["Could not open the temporary save file."]}
	file.store_buffer(encoded)
	file.flush()
	file.close()
	if not FileAccess.file_exists(temp_path) or FileAccess.get_file_as_bytes(temp_path).size() != encoded.size():
		return {"ok": false, "errors": ["Temporary save verification failed."]}
	if FileAccess.file_exists(path):
		if FileAccess.file_exists(backup_path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(backup_path))
		var backup_error := DirAccess.rename_absolute(ProjectSettings.globalize_path(path), ProjectSettings.globalize_path(backup_path))
		if backup_error != OK:
			return {"ok": false, "errors": ["Could not preserve the previous save as backup."]}
	var replace_error := DirAccess.rename_absolute(ProjectSettings.globalize_path(temp_path), ProjectSettings.globalize_path(path))
	if replace_error != OK:
		if FileAccess.file_exists(backup_path):
			DirAccess.rename_absolute(ProjectSettings.globalize_path(backup_path), ProjectSettings.globalize_path(path))
		return {"ok": false, "errors": ["Atomic save replacement failed."]}
	return {"ok": true, "schema_version": CURRENT_SCHEMA_VERSION, "path": path, "backup_path": backup_path}

func load_state(path: String = DEFAULT_SAVE_PATH, known_item_def_ids: Array[String] = []) -> Dictionary:
	var primary := _read_and_validate(path, known_item_def_ids)
	if bool(primary.get("ok", false)):
		return primary
	var backup_path := path + ".bak"
	if FileAccess.file_exists(backup_path):
		var backup := _read_and_validate(backup_path, known_item_def_ids)
		if bool(backup.get("ok", false)):
			backup["recovered_from_backup"] = true
			backup["primary_error"] = primary.get("errors", [])
			return backup
	return primary

func _read_and_validate(path: String, known_item_def_ids: Array[String]) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": false, "errors": ["Save file does not exist."]}
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.is_empty() or bytes.size() > MAX_SAVE_BYTES:
		return {"ok": false, "errors": ["Save file is empty or exceeds the size limit."]}
	var parser := JSON.new()
	if parser.parse(bytes.get_string_from_utf8()) != OK or typeof(parser.data) != TYPE_DICTIONARY:
		return {"ok": false, "errors": ["Save JSON is invalid."]}
	var envelope: Dictionary = parser.data
	var version := int(envelope.get("schema_version", 0))
	if version < 1 or version > CURRENT_SCHEMA_VERSION:
		return {"ok": false, "errors": ["Unsupported save schema version %d." % version]}
	var stored_checksum := str(envelope.get("checksum", ""))
	var checksum_input := envelope.duplicate(true)
	checksum_input.erase("checksum")
	if stored_checksum.is_empty() or stored_checksum != _checksum(checksum_input):
		return {"ok": false, "errors": ["Save checksum mismatch."]}
	if typeof(envelope.get("payload", null)) != TYPE_DICTIONARY:
		return {"ok": false, "errors": ["Save payload must be an object."]}
	var payload: Dictionary = envelope.payload.duplicate(true)
	var original_version := version
	while version < CURRENT_SCHEMA_VERSION:
		payload = _migrate_payload(version, payload)
		version += 1
	var errors := _validate_payload(payload, known_item_def_ids)
	if not errors.is_empty():
		return {"ok": false, "errors": errors}
	return {"ok": true, "schema_version": CURRENT_SCHEMA_VERSION, "loaded_schema_version": original_version, "data": payload, "path": path}

func _migrate_payload(from_version: int, payload: Dictionary) -> Dictionary:
	var migrated := payload.duplicate(true)
	if from_version == 1:
		if typeof(migrated.get("quest_progress", null)) != TYPE_DICTIONARY:
			migrated["quest_progress"] = {}
		if typeof(migrated.get("inventory", null)) != TYPE_DICTIONARY:
			migrated["inventory"] = {"owners": {}}
		if typeof(migrated.get("completed_mission_ids", null)) != TYPE_ARRAY:
			migrated["completed_mission_ids"] = []
	return migrated

func _validate_payload(payload: Dictionary, known_item_def_ids: Array[String] = []) -> Array[String]:
	var errors: Array[String] = []
	var recognized_item_def_ids: Dictionary = {}
	for known_item_def_id in known_item_def_ids:
		recognized_item_def_ids[str(known_item_def_id)] = true
	var embedded_definitions: Variant = payload.get("item_definitions", {})
	if typeof(embedded_definitions) == TYPE_DICTIONARY:
		for item_id_value in embedded_definitions.keys():
			var item_id := str(item_id_value)
			if item_id.is_empty() or typeof(embedded_definitions[item_id_value]) != TYPE_DICTIONARY:
				continue
			var definition_data: Dictionary = embedded_definitions[item_id_value]
			if str(definition_data.get("id", item_id)) == item_id:
				recognized_item_def_ids[item_id] = true
	for field in ["campaign_id", "party_member_ids", "completed_mission_ids"]:
		if not payload.has(field):
			errors.append("Save payload is missing '%s'." % field)
	if str(payload.get("campaign_id", "")).is_empty():
		errors.append("campaign_id must be a stable non-empty ID.")
	for field in ["party_member_ids", "completed_mission_ids"]:
		if typeof(payload.get(field, null)) != TYPE_ARRAY:
			errors.append("%s must be an array." % field)
			continue
		var seen: Dictionary = {}
		for value in payload[field]:
			var id := str(value)
			if id.is_empty() or seen.has(id):
				errors.append("%s contains an empty or duplicate ID." % field)
			seen[id] = true
	if payload.has("inventory"):
		if typeof(payload.inventory) != TYPE_DICTIONARY or typeof(payload.inventory.get("owners", null)) != TYPE_DICTIONARY:
			errors.append("inventory must contain an owners object.")
		else:
			for owner_data_value in payload.inventory.owners.values():
				if typeof(owner_data_value) != TYPE_DICTIONARY:
					errors.append("Inventory owner snapshot must be an object.")
					continue
				for item_value in owner_data_value.get("items", []):
					if typeof(item_value) != TYPE_DICTIONARY:
						errors.append("Inventory item snapshot must be an object.")
						continue
					var item_def_id := str(item_value.get("item_def_id", ""))
					if item_def_id.is_empty() or (not known_item_def_ids.is_empty() and not recognized_item_def_ids.has(item_def_id)):
						errors.append("Inventory references missing item definition '%s'." % item_def_id)
	return errors

func _checksum(value: Dictionary) -> String:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(JSON.stringify(_normalize_for_checksum(value)).to_utf8_buffer())
	return context.finish().hex_encode()

func _normalize_for_checksum(value: Variant) -> Variant:
	if typeof(value) == TYPE_DICTIONARY:
		var normalized: Dictionary = {}
		var keys: Array = value.keys()
		keys.sort_custom(func(a, b): return str(a) < str(b))
		for key in keys:
			normalized[str(key)] = _normalize_for_checksum(value[key])
		return normalized
	if typeof(value) == TYPE_ARRAY:
		var normalized_array: Array = []
		for item in value:
			normalized_array.append(_normalize_for_checksum(item))
		return normalized_array
	if typeof(value) == TYPE_FLOAT:
		var number := float(value)
		if is_equal_approx(number, roundf(number)):
			return int(roundf(number))
	return value

## Three save slots per mission (slot 1 keeps the legacy path).
static func slot_path(mission_id: String, slot: int) -> String:
	var clean_slot := clampi(slot, 1, 3)
	if clean_slot == 1:
		return DEFAULT_SAVE_PATH if mission_id == "green_march_01" else "user://classic_isometric_rpg_save_%s.json" % mission_id
	return "user://classic_isometric_rpg_save_%s_slot%d.json" % [mission_id, clean_slot]

static func slot_exists(mission_id: String, slot: int) -> bool:
	return FileAccess.file_exists(slot_path(mission_id, slot))
