class_name MissionView
extends Node2D

signal selection_changed(unit_id: String)
signal feedback_changed(message_key: String, message_args: Array)
signal simulation_event(event: Dictionary)

const GridMathScript = preload("res://simulation/grid_math.gd")
const SyntheticAtlasScript = preload("res://presentation/synthetic_atlas.gd")
const OriginalPropScript = preload("res://presentation/original_prop.gd")
const OriginalActorScript = preload("res://presentation/original_actor.gd")

var mission_state: Variant
var simulation: Variant
var selected_unit_id: String = ""
var ground_layer: TileMapLayer
var decor_layer: TileMapLayer
var collision_layer: TileMapLayer
var actors_root: Node2D
var markers_by_id: Dictionary = {}

func setup(state: Variant, sim: Variant) -> void:
	mission_state = state
	simulation = sim
	_build_layers()
	_build_actor_markers()
	simulation.event_emitted.connect(_on_simulation_event)
	set_process(true)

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

func _build_actor_markers() -> void:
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
	selection.polygon = PackedVector2Array([Vector2(0, -8), Vector2(17, 0), Vector2(0, 8), Vector2(-17, 0)])
	selection.position = Vector2(0, 8)
	selection.color = Color(0.92, 0.69, 0.24, 0.20)
	marker.add_child(selection)

	var selection_edge := Line2D.new()
	selection_edge.name = "SelectionEdge"
	selection_edge.points = selection.polygon
	selection_edge.closed = true
	selection_edge.width = 1.5
	selection_edge.default_color = Color8(239, 199, 89)
	selection_edge.antialiased = false
	selection.add_child(selection_edge)

	var body := OriginalActorScript.new()
	body.name = "Body"
	body.configure(unit)
	marker.add_child(body)

	var name_label := Label.new()
	name_label.name = "NameLabel"
	name_label.text = localized_unit_name(unit)
	name_label.position = Vector2(-62, -53)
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

func _label_color_for_kind(kind: String) -> Color:
	match kind:
		"hero":
			return Color8(185, 224, 232)
		"npc":
			return Color8(230, 202, 137)
		_:
			return Color8(220, 170, 157)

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

func _process(_delta: float) -> void:
	_sync_markers()

func sync_view() -> void:
	_sync_markers()

func _sync_markers() -> void:
	for unit_id in markers_by_id.keys():
		var marker: Node2D = markers_by_id[unit_id]
		var unit = mission_state.units_by_id.get(str(unit_id))
		if unit == null:
			continue
		marker.position = GridMathScript.cell_to_local(unit.cell)
		marker.visible = unit.is_alive()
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
	simulation_event.emit(event)
