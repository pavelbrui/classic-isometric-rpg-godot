class_name MissionView
extends Node2D

signal selection_changed(unit_id: String)
signal feedback_changed(message_key: String, message_args: Array)
signal simulation_event(event: Dictionary)

const GridMathScript = preload("res://simulation/grid_math.gd")
const SyntheticAtlasScript = preload("res://presentation/synthetic_atlas.gd")
const OriginalPropScript = preload("res://presentation/original_prop.gd")
const OriginalActorScript = preload("res://presentation/original_actor.gd")
const WALK_PHASE_SECONDS := 0.065

var mission_state: Variant
var simulation: Variant
var selected_unit_id: String = ""
var ground_layer: TileMapLayer
var decor_layer: TileMapLayer
var collision_layer: TileMapLayer
var actors_root: Node2D
var markers_by_id: Dictionary = {}
var destination_marker: Node2D
var destination_cell := Vector2i(-1, -1)
var destination_unit_id := ""
var private_original_world: Variant
var private_world_texture: Texture2D
var original_sprites_by_id: Dictionary = {}
var last_actor_cells_by_id: Dictionary = {}
var actor_directions_by_id: Dictionary = {}
var walk_elapsed_by_id: Dictionary = {}
var actor_walking_by_id: Dictionary = {}
var using_private_original_world: bool = false

func setup(state: Variant, sim: Variant, private_world: Variant = null) -> void:
	mission_state = state
	simulation = sim
	private_original_world = private_world
	if private_original_world != null and private_original_world.is_available():
		private_world_texture = private_original_world.get_world_texture()
		using_private_original_world = private_world_texture != null
	_build_layers()
	_build_actor_markers()
	simulation.event_emitted.connect(_on_simulation_event)

func _build_layers() -> void:
	var tile_set := SyntheticAtlasScript.build_tile_set()
	ground_layer = TileMapLayer.new()
	ground_layer.name = "GroundLayer"
	ground_layer.tile_set = tile_set
	ground_layer.z_index = 0
	ground_layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(ground_layer)

	collision_layer = TileMapLayer.new()
	collision_layer.name = "CollisionLayer"
	collision_layer.tile_set = tile_set
	collision_layer.z_index = 1
	collision_layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(collision_layer)

	decor_layer = TileMapLayer.new()
	decor_layer.name = "DecorLayer"
	decor_layer.tile_set = tile_set
	decor_layer.z_index = 2
	decor_layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(decor_layer)

	if using_private_original_world:
		var original_map := Sprite2D.new()
		original_map.name = "OriginalRoadMap"
		original_map.texture = private_world_texture
		original_map.position = Vector2.ZERO
		original_map.centered = false
		original_map.z_index = -1
		original_map.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		add_child(original_map)
		ground_layer.visible = false
		collision_layer.visible = false
		decor_layer.visible = false
	else:
		for y in range(mission_state.height):
			for x in range(mission_state.width):
				var cell := Vector2i(x, y)
				var visual_variant := posmod(hash("terrain:%d:%d" % [x, y]), SyntheticAtlasScript.VISUAL_VARIANTS)
				var tile_index := _tile_for_terrain(mission_state.terrain_kind_at(cell)) + visual_variant * SyntheticAtlasScript.TILE_COUNT
				ground_layer.set_cell(cell, 0, Vector2i(tile_index, 0))
		for blocked_cell in mission_state.grid.blocked_cells.keys():
			if mission_state.terrain_kind_at(blocked_cell) != "water":
				collision_layer.set_cell(blocked_cell, 0, Vector2i(4, 0))
		for decor_cell in mission_state.decor_cells:
			decor_layer.set_cell(decor_cell, 0, Vector2i(5, 0))

	actors_root = Node2D.new()
	actors_root.name = "Actors"
	actors_root.z_index = 3
	actors_root.y_sort_enabled = true
	add_child(actors_root)
	_build_destination_marker()

func _build_destination_marker() -> void:
	destination_marker = Node2D.new()
	destination_marker.name = "DestinationMarker"
	destination_marker.z_index = 4
	destination_marker.visible = false
	add_child(destination_marker)
	var fill := Polygon2D.new()
	fill.name = "Fill"
	fill.polygon = PackedVector2Array([Vector2(-18, -18), Vector2(18, -18), Vector2(18, 18), Vector2(-18, 18)])
	fill.color = Color(0.95, 0.72, 0.23, 0.10)
	destination_marker.add_child(fill)
	var outline := Line2D.new()
	outline.name = "Outline"
	outline.points = PackedVector2Array([Vector2(-18, -18), Vector2(18, -18), Vector2(18, 18), Vector2(-18, 18)])
	outline.closed = true
	outline.width = 2.0
	outline.default_color = Color8(255, 218, 120, 235)
	outline.antialiased = false
	destination_marker.add_child(outline)
	var center_dot := Polygon2D.new()
	center_dot.name = "CenterDot"
	center_dot.polygon = PackedVector2Array([Vector2(0, -3), Vector2(3, 0), Vector2(0, 3), Vector2(-3, 0)])
	center_dot.color = Color8(255, 231, 161, 240)
	destination_marker.add_child(center_dot)

func _build_actor_markers() -> void:
	if not using_private_original_world:
		for blocked_cell in mission_state.grid.blocked_cells.keys():
			if mission_state.terrain_kind_at(blocked_cell) != "water":
				_add_prop("stone", blocked_cell)
		for decor_cell in mission_state.decor_cells:
			_add_prop("tree", decor_cell)
	for unit in mission_state.all_units_sorted():
		var marker := _make_marker(unit)
		actors_root.add_child(marker)
		markers_by_id[unit.id] = marker
	_sync_markers()

func _add_prop(prop_kind: String, cell: Vector2i) -> void:
	var prop := OriginalPropScript.new()
	prop.name = "%s_%d_%d" % [prop_kind.capitalize(), cell.x, cell.y]
	prop.position = GridMathScript.cell_to_local(cell)
	prop.configure(prop_kind, posmod(hash("%s:%d:%d" % [prop_kind, cell.x, cell.y]), 4))
	actors_root.add_child(prop)

func _make_marker(unit: Variant) -> Node2D:
	var marker := Node2D.new()
	marker.name = "Actor_%s" % unit.id
	marker.z_index = 1
	marker.set_meta("unit_id", unit.id)
	marker.position = GridMathScript.cell_to_local(unit.cell)

	var selection := Polygon2D.new()
	selection.name = "SelectionRing"
	selection.polygon = _circle_points(15.0, 24)
	selection.color = Color(0.92, 0.69, 0.24, 0.16)
	marker.add_child(selection)

	var selection_edge := Line2D.new()
	selection_edge.name = "SelectionEdge"
	selection_edge.points = selection.polygon
	selection_edge.closed = true
	selection_edge.width = 1.75
	selection_edge.default_color = Color8(239, 199, 89)
	selection_edge.antialiased = false
	selection.add_child(selection_edge)

	var body: Node2D
	if using_private_original_world:
		var original_sprite := Sprite2D.new()
		original_sprite.name = "Body"
		original_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		if _apply_original_actor_frame(original_sprite, str(unit.id), 8):
			body = original_sprite
			original_sprites_by_id[unit.id] = original_sprite
			actor_directions_by_id[unit.id] = 8
		else:
			var fallback_body := OriginalActorScript.new()
			fallback_body.name = "Body"
			fallback_body.configure(unit)
			body = fallback_body
	else:
		var fallback_body := OriginalActorScript.new()
		fallback_body.name = "Body"
		fallback_body.configure(unit)
		body = fallback_body
	marker.add_child(body)
	last_actor_cells_by_id[unit.id] = unit.cell

	var name_label := Label.new()
	name_label.name = "NameLabel"
	name_label.text = localized_unit_name(unit)
	name_label.position = Vector2(-62, -43)
	name_label.custom_minimum_size = Vector2(124, 18)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_label.add_theme_font_size_override("font_size", 8)
	name_label.add_theme_color_override("font_color", _label_color_for_kind(str(unit.kind)))
	name_label.add_theme_color_override("font_shadow_color", Color(0.025, 0.035, 0.03, 0.96))
	name_label.add_theme_constant_override("shadow_offset_x", 1)
	name_label.add_theme_constant_override("shadow_offset_y", 1)
	name_label.add_theme_constant_override("outline_size", 2)
	name_label.add_theme_color_override("font_outline_color", Color8(24, 27, 23))
	marker.add_child(name_label)
	return marker

func _apply_original_actor_frame(sprite: Sprite2D, unit_id: String, direction: int) -> bool:
	if private_original_world == null:
		return false
	var frame: Dictionary = private_original_world.get_actor_frame(unit_id, direction)
	return _apply_original_actor_record(sprite, frame)

func _apply_original_actor_walk_frame(sprite: Sprite2D, unit_id: String, direction: int, phase: int) -> bool:
	if private_original_world == null:
		return false
	var frame: Dictionary = private_original_world.get_actor_walk_frame(unit_id, direction, phase)
	return _apply_original_actor_record(sprite, frame)

func _apply_original_actor_record(sprite: Sprite2D, frame: Dictionary) -> bool:
	var texture: Texture2D = frame.get("texture") as Texture2D
	if texture == null:
		return false
	var anchor: Vector2 = frame.get("anchor", Vector2(texture.get_width() * 0.5, texture.get_height() - 1.0))
	sprite.texture = texture
	sprite.position = Vector2(texture.get_width() * 0.5, texture.get_height() * 0.5) - anchor
	return true

func _label_color_for_kind(kind: String) -> Color:
	match kind:
		"hero":
			return Color8(185, 224, 232)
		"npc":
			return Color8(230, 202, 137)
		_:
			return Color8(220, 170, 157)

func _circle_points(radius: float, segments: int) -> PackedVector2Array:
	var points := PackedVector2Array()
	for index in range(segments):
		var angle := TAU * float(index) / float(segments)
		points.append(Vector2(cos(angle) * radius, sin(angle) * radius))
	return points

func _direction_for_delta(delta: Vector2i) -> int:
	var angle := Vector2(float(delta.x), float(delta.y)).angle()
	return posmod(roundi(angle / TAU * 16.0) + 4, 16)

func _color_for_kind(kind: String) -> Color:
	match kind:
		"hero":
			return Color(0.27, 0.66, 0.83)
		"npc":
			return Color(0.84, 0.68, 0.32)
		_:
			return Color(0.75, 0.30, 0.28)

func _tile_for_terrain(kind: String) -> int:
	match kind:
		"path":
			return 1
		"water":
			return 2
		"moss":
			return 3
		_:
			return 0

func sync_view(delta: float = 0.0, simulation_is_running: bool = false) -> void:
	_sync_markers(delta, simulation_is_running)

func _sync_markers(delta: float = 0.0, simulation_is_running: bool = false) -> void:
	for unit_id in markers_by_id.keys():
		var marker: Node2D = markers_by_id[unit_id]
		var unit = mission_state.units_by_id.get(str(unit_id))
		if unit == null:
			continue
		marker.position = GridMathScript.cell_to_local(unit.cell)
		marker.visible = unit.is_alive()
		var actor_id := str(unit_id)
		var previous_cell: Vector2i = last_actor_cells_by_id.get(actor_id, unit.cell)
		var cell_changed: bool = unit.cell != previous_cell
		if cell_changed:
			var moved_direction := _direction_for_delta(unit.cell - previous_cell)
			actor_directions_by_id[actor_id] = moved_direction
			last_actor_cells_by_id[actor_id] = unit.cell
		var path: Array = simulation.pending_paths.get(actor_id, [])
		var is_walking: bool = simulation_is_running and unit.kind == "hero" and not path.is_empty()
		if original_sprites_by_id.has(unit_id):
			var sprite: Sprite2D = original_sprites_by_id[unit_id]
			var direction := int(actor_directions_by_id.get(actor_id, 8))
			if is_walking:
				var next_direction := _direction_for_delta(path[0] - unit.cell)
				if next_direction != direction:
					direction = next_direction
					actor_directions_by_id[actor_id] = direction
					walk_elapsed_by_id[actor_id] = 0.0
				var phase_count: int = private_original_world.walk_phase_count(actor_id)
				if phase_count > 0:
					var elapsed := float(walk_elapsed_by_id.get(actor_id, 0.0)) + maxf(delta, 0.0)
					walk_elapsed_by_id[actor_id] = elapsed
					var phase := posmod(floori(elapsed / WALK_PHASE_SECONDS), phase_count)
					if not _apply_original_actor_walk_frame(sprite, actor_id, direction, phase):
						_apply_original_actor_frame(sprite, actor_id, direction)
				else:
					_apply_original_actor_frame(sprite, actor_id, direction)
				actor_walking_by_id[actor_id] = true
			else:
				walk_elapsed_by_id[actor_id] = 0.0
				if bool(actor_walking_by_id.get(actor_id, false)) or cell_changed:
					_apply_original_actor_frame(sprite, actor_id, direction)
				actor_walking_by_id[actor_id] = false
		var name_label: Label = marker.get_node("NameLabel")
		name_label.text = "%s  %d/%d" % [localized_unit_name(unit), unit.hp, unit.max_hp]
		name_label.modulate = Color(1.0, 1.0, 1.0, 1.0 if str(unit_id) == selected_unit_id else 0.78)
		name_label.add_theme_font_size_override("font_size", 9 if str(unit_id) == selected_unit_id else 8)
		var ring: Polygon2D = marker.get_node("SelectionRing")
		ring.visible = str(unit_id) == selected_unit_id

func select_unit(unit_id: String) -> void:
	var unit = mission_state.units_by_id.get(unit_id)
	if unit == null or unit.kind != "hero" or not unit.is_alive():
		return
	if unit_id != selected_unit_id:
		destination_marker.visible = false
		destination_unit_id = ""
	selected_unit_id = unit_id
	_sync_markers()
	selection_changed.emit(unit_id)
	feedback_changed.emit("ui.selected_message", [{"unit_id": unit_id}])

func localized_unit_name(unit: Variant) -> String:
	if unit == null:
		return ""
	var key := str(unit.get("name_key"))
	if not key.is_empty():
		var translated := tr(key)
		if translated != key:
			return translated
	return str(unit.get("display_name"))

func refresh_localized_view() -> void:
	_sync_markers()

func handle_world_tap(world_position: Vector2) -> void:
	_handle_world_click(to_local(world_position))

func _handle_world_click(local_position: Vector2) -> void:
	var cell := GridMathScript.local_to_cell(local_position)
	if not mission_state.grid.is_in_bounds(cell):
		return
	var target = mission_state.unit_at(cell)
	if target != null:
		if target.kind == "hero":
			select_unit(target.id)
		elif target.kind == "npc":
			_queue_interaction(target.id)
		elif target.kind == "enemy":
			_queue_ability(target.id)
		return
	if selected_unit_id.is_empty():
		feedback_changed.emit("ui.select_hero_first", [])
		return
	if mission_state.grid.is_walkable(cell, selected_unit_id):
		destination_cell = cell
		destination_unit_id = selected_unit_id
		destination_marker.position = GridMathScript.cell_to_local(cell)
		destination_marker.visible = true
	simulation.queue_command({"type": "move", "unit_id": selected_unit_id, "target": cell})

func try_cast_nearest_enemy() -> void:
	var actor = mission_state.units_by_id.get(selected_unit_id)
	if actor == null:
		feedback_changed.emit("ui.select_hero_before_ability", [])
		return
	var target = _nearest_unit(actor, "enemy", actor.range_cells)
	if target == null:
		feedback_changed.emit("ui.no_hostile_in_range", [])
		return
	_queue_ability(target.id)

func try_cast_ability(ability_id: String) -> void:
	var actor = mission_state.units_by_id.get(selected_unit_id)
	if actor == null or actor.kind != "hero" or not actor.is_alive():
		feedback_changed.emit("ui.select_hero_before_ability", [])
		return
	var ability = mission_state.abilities_by_id.get(ability_id)
	if ability == null or not actor.ability_ids.has(ability_id):
		feedback_changed.emit("ability.error.unknown_ability", [])
		return
	var target = _nearest_unit(actor, "enemy", ability.range_cells)
	if target == null:
		feedback_changed.emit("ui.no_hostile_in_range", [])
		return
	simulation.queue_command({"type": "cast_ability", "unit_id": actor.id, "ability_id": ability_id, "target_cell": target.cell})

func try_interact_nearest_npc() -> void:
	var actor = mission_state.units_by_id.get(selected_unit_id)
	if actor == null:
		feedback_changed.emit("ui.select_hero_before_interaction", [])
		return
	var target = _nearest_unit(actor, "npc", 1)
	if target == null:
		feedback_changed.emit("ui.move_next_to_npc", [])
		return
	_queue_interaction(target.id)

func _nearest_unit(actor: Variant, target_kind: String, max_distance: int) -> Variant:
	var candidates: Array = []
	for unit in mission_state.all_units_sorted():
		if unit.kind != target_kind or not unit.is_alive():
			continue
		var distance := GridMathScript.manhattan_distance(actor.cell, unit.cell)
		if distance <= max_distance:
			candidates.append({"unit": unit, "distance": distance})
	candidates.sort_custom(func(a, b):
		if int(a.distance) == int(b.distance):
			return a.unit.id < b.unit.id
		return int(a.distance) < int(b.distance)
	)
	return candidates[0].unit if not candidates.is_empty() else null

func _queue_ability(target_id: String) -> void:
	if selected_unit_id.is_empty():
		feedback_changed.emit("ui.select_hero_before_ability", [])
		return
	simulation.queue_command({"type": "use_ability", "unit_id": selected_unit_id, "target_unit_id": target_id})

func _queue_interaction(target_id: String) -> void:
	if selected_unit_id.is_empty():
		feedback_changed.emit("ui.select_hero_before_speaking", [])
		return
	simulation.queue_command({"type": "interact", "unit_id": selected_unit_id, "target_unit_id": target_id})

func _on_simulation_event(event: Dictionary) -> void:
	if str(event.get("type", "")) == "ai_profile":
		return
	var event_type := str(event.get("type", ""))
	var message_key := str(event.get("message_key", ""))
	if (event_type == "move_complete" or event_type == "move_stopped") and str(event.get("unit_id", "")) == destination_unit_id:
		destination_marker.visible = false
		destination_unit_id = ""
	elif message_key == "event.move_no_path" and event.get("target_cell", Vector2i(-1, -1)) == destination_cell:
		destination_marker.visible = false
		destination_unit_id = ""
	simulation_event.emit(event)
