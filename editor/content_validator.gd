class_name ContentValidator
extends RefCounted

const MissionLoaderScript = preload("res://content/mission_loader.gd")

static func validate_mission(data: Dictionary) -> Dictionary:
	return MissionLoaderScript.validate(data)

static func diagnostic_dump(data: Dictionary) -> String:
	var lines: Array[String] = ["mission_diagnostic: synthetic-safe"]
	lines.append("mission_id: %s" % _safe_token(str(data.get("id", ""))))
	var map_data: Dictionary = data.get("map", {})
	lines.append("map: %dx%d" % [int(map_data.get("width", 0)), int(map_data.get("height", 0))])
	for field in ["units", "abilities", "effects", "dialogues", "quests", "triggers", "items"]:
		var ids: Array[String] = []
		for entry in data.get(field, []):
			if typeof(entry) == TYPE_DICTIONARY:
				ids.append(str(entry.get("id", "")))
		ids.sort()
		lines.append("%s: %d [%s]" % [field, ids.size(), ",".join(ids.map(func(value): return _safe_token(value)))])
	var palette: Dictionary = map_data.get("tile_palette", {})
	var palette_names: Array = palette.keys()
	palette_names.sort()
	var palette_rows: Array[String] = []
	for palette_name in palette_names:
		palette_rows.append("%s=%d" % [_safe_token(str(palette_name)), int(palette[palette_name])])
	lines.append("tile_palette: %s" % ",".join(palette_rows))
	var localization: Array[String] = []
	for value in data.get("localization_keys", []):
		localization.append(_safe_token(str(value)))
	localization.sort()
	lines.append("localization_keys: %d [%s]" % [localization.size(), ",".join(localization)])
	return "\n".join(lines) + "\n"

static func _safe_token(value: String) -> String:
	var sanitized := value.replace("\n", "_").replace("\r", "_").replace("\t", "_")
	return sanitized.substr(0, 128)
