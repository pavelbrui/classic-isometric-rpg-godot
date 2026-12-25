class_name LocalizationCatalog
extends RefCounted

const SUPPORTED_LOCALES := ["en", "ru"]

static func read_csv(path: String) -> Dictionary:
	var errors: Array[String] = []
	var rows: Array[PackedStringArray] = []
	if not FileAccess.file_exists(path):
		return {"ok": false, "errors": ["Translation file does not exist: %s" % path], "entries": {}}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {"ok": false, "errors": ["Could not open translation file: %s" % path], "entries": {}}
	while not file.eof_reached():
		var row := file.get_csv_line()
		if row.size() == 1 and row[0].is_empty() and file.eof_reached():
			break
		rows.append(row)
	file.close()
	if rows.is_empty():
		return {"ok": false, "errors": ["Translation file is empty."], "entries": {}}
	var header := rows[0]
	if header.size() != SUPPORTED_LOCALES.size() + 1 or str(header[0]) != "keys":
		errors.append("First CSV row must be keys,en,ru.")
	else:
		for index in SUPPORTED_LOCALES.size():
			if str(header[index + 1]) != SUPPORTED_LOCALES[index]:
				errors.append("Expected locale column '%s'." % SUPPORTED_LOCALES[index])
	var entries: Dictionary = {}
	for row_index in range(1, rows.size()):
		var row := rows[row_index]
		if row.size() != header.size():
			errors.append("Row %d has %d columns; expected %d." % [row_index + 1, row.size(), header.size()])
			continue
		var key := str(row[0]).strip_edges()
		if key.is_empty():
			errors.append("Row %d has an empty key." % (row_index + 1))
			continue
		if entries.has(key):
			errors.append("Duplicate localization key '%s'." % key)
			continue
		var values: Dictionary = {}
		for index in SUPPORTED_LOCALES.size():
			var locale: String = SUPPORTED_LOCALES[index]
			var value := str(row[index + 1])
			if value.is_empty():
				errors.append("Key '%s' has an empty '%s' translation." % [key, locale])
			values[locale] = value
		entries[key] = values
	return {"ok": errors.is_empty(), "errors": errors, "entries": entries}

static func install_translation_server(catalog: Dictionary) -> void:
	for locale_value in SUPPORTED_LOCALES:
		var locale: String = locale_value
		var translation := Translation.new()
		translation.locale = locale
		for key_value in catalog.get("entries", {}).keys():
			var key := str(key_value)
			translation.add_message(key, str(catalog.entries[key].get(locale, "")))
		TranslationServer.add_translation(translation)

static func validate_required_keys(catalog: Dictionary, required_keys: Array) -> Array[String]:
	var errors: Array[String] = []
	var entries: Dictionary = catalog.get("entries", {})
	for required_value in required_keys:
		var key := str(required_value)
		if not entries.has(key):
			errors.append("Missing localization key '%s'." % key)
	return errors

static func required_keys_from_mission(data: Dictionary) -> Array[String]:
	var keys: Array[String] = []
	for value in data.get("localization_keys", []):
		var key := str(value)
		if not key.is_empty() and not keys.has(key):
			keys.append(key)
	keys.sort()
	return keys

static func save_uses_stable_ids(payload: Dictionary) -> bool:
	for forbidden_field in ["title", "name", "text", "display_name", "localized_text"]:
		if payload.has(forbidden_field):
			return false
	return str(payload.get("campaign_id", "")).strip_edges() != ""
