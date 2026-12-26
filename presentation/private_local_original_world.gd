extends RefCounted

const PRIVATE_WORLD_ROOT := "/workspace/private-allods2-reference/decoded-tools/local-private-world"
const MANIFEST_PATH := PRIVATE_WORLD_ROOT + "/manifest.json"
const MAP_VARIANTS_ROOT := PRIVATE_WORLD_ROOT + "/maps"

var _base_manifest: Dictionary = {}
var _manifest: Dictionary = {}
var _base_root: String = PRIVATE_WORLD_ROOT
var _active_root: String = PRIVATE_WORLD_ROOT
var _available_maps: Array[Dictionary] = []
var _selected_map_index: int = 0
var _texture_cache: Dictionary = {}

func _init() -> void:
	if OS.has_feature("web"):
		return
	var base_candidate := _read_manifest(MANIFEST_PATH, PRIVATE_WORLD_ROOT)
	if base_candidate.is_empty():
		return
	_base_manifest = base_candidate
	_available_maps.append({
		"manifest": base_candidate,
		"root": PRIVATE_WORLD_ROOT,
		"label": _label_for_manifest(base_candidate),
	})
	var directory_names := DirAccess.get_directories_at(MAP_VARIANTS_ROOT)
	directory_names.sort()
	for directory_name in directory_names:
		var map_root := MAP_VARIANTS_ROOT.path_join(directory_name)
		var candidate := _read_manifest(map_root.path_join("manifest.json"), map_root)
		if candidate.is_empty():
			continue
		var source_name := str(candidate.get("source_map", ""))
		var already_listed := false
		for existing in _available_maps:
			if str(existing.manifest.get("source_map", "")) == source_name:
				already_listed = true
				break
		if not already_listed:
			_available_maps.append({
				"manifest": candidate,
				"root": map_root,
				"label": _label_for_manifest(candidate),
			})
	_activate_map(0)

func _read_manifest(path: String, root: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	var candidate: Dictionary = parsed
	if int(candidate.get("format_version", 0)) != 1 or not bool(candidate.get("private_local_only", false)):
		return {}
	var relative_image := str(candidate.get("world_image", ""))
	if relative_image.is_empty() or relative_image.begins_with("/") or relative_image.contains(".."):
		return {}
	if not FileAccess.file_exists(root.path_join(relative_image)):
		return {}
	return candidate

func _label_for_manifest(candidate: Dictionary) -> String:
	var source_name := str(candidate.get("source_map", "")).get_file().get_basename()
	return source_name.capitalize() if not source_name.is_empty() else "Map"

func _activate_map(index: int) -> void:
	if index < 0 or index >= _available_maps.size():
		return
	_selected_map_index = index
	_manifest = _available_maps[index].manifest
	_active_root = str(_available_maps[index].root)

func is_available() -> bool:
	return not _manifest.is_empty()

func map_count() -> int:
	return _available_maps.size()

func map_labels() -> Array[String]:
	var labels: Array[String] = []
	for entry in _available_maps:
		labels.append(str(entry.get("label", "Map")))
	return labels

func selected_map_index() -> int:
	return _selected_map_index

func selected_map_label() -> String:
	if _selected_map_index < 0 or _selected_map_index >= _available_maps.size():
		return ""
	return str(_available_maps[_selected_map_index].get("label", "Map"))

func select_map(index: int) -> bool:
	if index < 0 or index >= _available_maps.size():
		return false
	_activate_map(index)
	return true

func cycle_map() -> bool:
	if _available_maps.size() < 2:
		return false
	_activate_map(posmod(_selected_map_index + 1, _available_maps.size()))
	return true

func apply_map_to_mission(mission_data: Dictionary) -> Dictionary:
	var result := mission_data.duplicate(true)
	if not is_available():
		return result
	var source_map: Variant = _manifest.get("map", {})
	if typeof(source_map) != TYPE_DICTIONARY:
		return result
	var map_data: Dictionary = result.get("map", {}).duplicate(true)
	for field in ["width", "height", "tile_count", "tile_palette", "blocked", "decor", "terrain"]:
		if not source_map.has(field):
			continue
		var source_value: Variant = source_map[field]
		if source_value is Array or source_value is Dictionary:
			map_data[field] = source_value.duplicate(true)
		else:
			map_data[field] = source_value
	result["map"] = map_data
	return result

func get_world_texture() -> Texture2D:
	if not is_available():
		return null
	var path := _active_root.path_join(str(_manifest.get("world_image", "")))
	return _load_texture(path)

func get_actor_frame(unit_id: String, direction: int) -> Dictionary:
	if not is_available():
		return {}
	var actors: Variant = _base_manifest.get("actors", {})
	if typeof(actors) != TYPE_DICTIONARY:
		return {}
	var actor_frames: Variant = actors.get(unit_id, [])
	if typeof(actor_frames) != TYPE_ARRAY or actor_frames.is_empty():
		return {}
	var record: Variant = actor_frames[posmod(direction, actor_frames.size())]
	return _load_frame_record(record)

func get_actor_walk_frame(unit_id: String, direction: int, phase: int) -> Dictionary:
	if not is_available():
		return {}
	var animations: Variant = _base_manifest.get("walking_animations", {})
	if typeof(animations) != TYPE_DICTIONARY:
		return {}
	var animation: Variant = animations.get(unit_id, {})
	if typeof(animation) != TYPE_DICTIONARY:
		return {}
	var directions: Variant = animation.get("directions", [])
	if typeof(directions) != TYPE_ARRAY or directions.is_empty():
		return {}
	var direction_frames: Variant = directions[posmod(direction, directions.size())]
	if typeof(direction_frames) != TYPE_ARRAY or direction_frames.is_empty():
		return {}
	return _load_frame_record(direction_frames[posmod(phase, direction_frames.size())])

func walk_phase_count(unit_id: String) -> int:
	var animations: Variant = _base_manifest.get("walking_animations", {})
	if typeof(animations) != TYPE_DICTIONARY:
		return 0
	var animation: Variant = animations.get(unit_id, {})
	return int(animation.get("phase_count", 0)) if typeof(animation) == TYPE_DICTIONARY else 0

func _load_frame_record(record_value: Variant) -> Dictionary:
	if typeof(record_value) != TYPE_DICTIONARY:
		return {}
	var record: Dictionary = record_value
	var relative_path := str(record.get("file", ""))
	if relative_path.is_empty() or relative_path.begins_with("/") or relative_path.contains(".."):
		return {}
	var texture := _load_texture(_base_root.path_join(relative_path))
	if texture == null:
		return {}
	var anchor_value: Variant = record.get("anchor", [texture.get_width() / 2, texture.get_height() - 1])
	if typeof(anchor_value) != TYPE_ARRAY or anchor_value.size() < 2:
		return {}
	return {
		"texture": texture,
		"anchor": Vector2(float(anchor_value[0]), float(anchor_value[1])),
		"tile_size": int(record.get("tile_size", 1)),
	}

func source_map_name() -> String:
	if not is_available():
		return ""
	return str(_manifest.get("source_map", ""))

func _load_texture(path: String) -> Texture2D:
	var cached: Variant = _texture_cache.get(path)
	if cached is Texture2D:
		return cached
	if not FileAccess.file_exists(path):
		return null
	var image := Image.new()
	if image.load(path) != OK:
		return null
	var texture := ImageTexture.create_from_image(image)
	_texture_cache[path] = texture
	return texture
