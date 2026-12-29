class_name MissionView
extends Node2D

signal selection_changed(unit_id: String)
signal feedback_changed(message_key: String, message_args: Array)
signal simulation_event(event: Dictionary)
signal preview_changed(message_key: String, message_args: Array)
signal spell_selection_changed(ability_id: String)

const GridMathScript = preload("res://simulation/grid_math.gd")
const TacticalSimulationScript = preload("res://simulation/tactical_simulation.gd")
const CommandPreviewScript = preload("res://presentation/command_preview.gd")
const AbilityResolverScript = preload("res://simulation/ability_resolver.gd")
const HeroClassesScript = preload("res://simulation/hero_classes.gd")
const IsoTerrainScript = preload("res://presentation/iso_terrain.gd")
const FogOfWarScript = preload("res://simulation/fog_of_war.gd")
const OriginalPropScript = preload("res://presentation/original_prop.gd")
const OriginalActorScript = preload("res://presentation/original_actor.gd")
const FOG_TREES := [
	preload("res://assets/original/trees/oak.png"),
	preload("res://assets/original/trees/pine.png"),
	preload("res://assets/original/trees/willow.png"),
]
const VISUAL_STEP_SECONDS := float(TacticalSimulationScript.ACTION_INTERVAL_TICKS) / TacticalSimulationScript.TICK_RATE
const COMBAT_FEEDBACK_DURATION := 1.05
## Top-down fog: unseen ground is a dark forest silhouette, never a
## black hole; explored-but-unwatched ground only dims lightly.
# Unseen ground stays a deep-forest veil, not a black void:
# at the reference phone zoom half the frame is unexplored, and
# 0.82 alpha read as empty black (Pavel screenshot).
const FOG_UNSEEN_COLOR := Color(0.05, 0.13, 0.07, 0.42)
const FOG_EXPLORED_COLOR := Color(0.03, 0.07, 0.05, 0.35)
const FOG_UNSEEN_HIGH_CONTRAST := Color(0.02, 0.06, 0.04, 0.92)
const FOG_EXPLORED_HIGH_CONTRAST := Color(0.02, 0.05, 0.04, 0.50)
## Generous touch target around a figure (world px): heroes are
## large on screen now and must never be lost to a near miss.
const PICK_RADIUS := 44.0
const PICK_HERO_BIAS := 12.0
const MAX_COMBAT_FEEDBACK_ITEMS := 6

var mission_state: Variant
var simulation: Variant
var selected_unit_id: String = ""
var selected_unit_ids: Array[String] = []
var terrain_layer: Node2D
var fog: Variant
var high_contrast: bool = false
var reduce_flashes: bool = false
var fog_layer: Node2D
var _fog_timer: float = 0.0
var actors_root: Node2D
var markers_by_id: Dictionary = {}
var prop_nodes_by_cell: Dictionary = {}
var destination_marker: Node2D
var destination_cell := Vector2i(-1, -1)
var destination_unit_id := ""
var planned_route_cells: Array[Vector2i] = []
var planned_route_unit_id := ""
var private_original_world: Variant
var private_world_texture: Texture2D
var original_sprites_by_id: Dictionary = {}
var last_actor_cells_by_id: Dictionary = {}
var movement_from_positions_by_id: Dictionary = {}
var movement_to_positions_by_id: Dictionary = {}
var movement_elapsed_by_id: Dictionary = {}
var movement_progress_by_id: Dictionary = {}
var movement_active_by_id: Dictionary = {}
var actor_directions_by_id: Dictionary = {}
## Eight-way screen heading per actor for the procedural figure.
var actor_headings_by_id: Dictionary = {}
var actor_walking_by_id: Dictionary = {}
var ability_hit_seconds_by_id: Dictionary = {}
var ability_hit_colors_by_id: Dictionary = {}
var combat_feedback_root: Node2D
var active_combat_feedback: Array[Dictionary] = []
var combat_feedback_sequence: int = 0
var spell_effects_root: Node2D
var active_spell_effects: Array[Dictionary] = []
var spell_effect_sequence: int = 0
var using_private_original_world: bool = false
var command_preview: Dictionary = {}
var ability_preview: Dictionary = {}
var selected_ability_id: String = ""
## Armed scroll (package A): {owner_id, instance_id, spell, power}.
## Reuses spell targeting + AoE preview; spent only on success.
var pending_scroll: Dictionary = {}
var preview_cell := Vector2i(-1, -1)
var preview_signature := ""
## RTS order feedback + box selection + attack-move arming.
var order_markers: Array[Dictionary] = []
var box_select_rect := Rect2()
var box_select_active: bool = false
var attack_move_armed: bool = false

func setup(state: Variant, sim: Variant, private_world: Variant = null) -> void:
	mission_state = state
	simulation = sim
	z_index = 4
	private_original_world = private_world
	if private_original_world != null and private_original_world.is_available():
		private_world_texture = private_original_world.get_world_texture()
		using_private_original_world = private_world_texture != null
	_build_layers()
	_build_actor_markers()
	simulation.event_emitted.connect(_on_simulation_event)
	set_process_input(false)
	queue_redraw()

func _build_layers() -> void:
	fog = FogOfWarScript.new()
	fog.configure(mission_state.width, mission_state.height)
	fog.update(mission_state)
	if using_private_original_world:
		var original_map := Sprite2D.new()
		original_map.name = "OriginalRoadMap"
		original_map.texture = private_world_texture
		original_map.centered = false
		# The decoded world image is a square cell crop; scale it to
		# 64px per cell (no warp) so it aligns with actors/fog/picking.
		original_map.transform = GridMathScript.square_texture_transform(
			Vector2(private_world_texture.get_width(), private_world_texture.get_height()),
			mission_state.width, mission_state.height)
		original_map.z_index = -1
		original_map.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		add_child(original_map)
	else:
		terrain_layer = IsoTerrainScript.new()
		terrain_layer.name = "TopDownTerrain"
		add_child(terrain_layer)
		terrain_layer.setup(mission_state)

	actors_root = Node2D.new()
	actors_root.name = "Actors"
	actors_root.z_index = 3
	actors_root.y_sort_enabled = true
	add_child(actors_root)
	_build_destination_marker()
	spell_effects_root = Node2D.new()
	spell_effects_root.name = "SpellEffects"
	spell_effects_root.z_index = 5
	add_child(spell_effects_root)
	combat_feedback_root = Node2D.new()
	combat_feedback_root.name = "CombatFeedback"
	combat_feedback_root.z_index = 6
	add_child(combat_feedback_root)
	if not using_private_original_world:
		fog_layer = Node2D.new()
		fog_layer.name = "FogOfWar"
		fog_layer.z_index = 7
		fog_layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		fog_layer.draw.connect(_draw_fog)
		add_child(fog_layer)

func _build_destination_marker() -> void:
	destination_marker = Node2D.new()
	destination_marker.name = "DestinationMarker"
	destination_marker.z_index = 4
	destination_marker.visible = false
	add_child(destination_marker)
	# A quiet gold ring at the destination — no square cell
	# highlight and no route line (Pavel: both read as foreign
	# debug overlays, not as the original game).
	var ring := Line2D.new()
	ring.name = "Ring"
	ring.points = _circle_points(17.0, 28)
	ring.closed = true
	ring.width = 2.0
	ring.default_color = Color8(255, 231, 161, 220)
	destination_marker.add_child(ring)
	var center_dot := Polygon2D.new()
	center_dot.name = "CenterDot"
	center_dot.polygon = _circle_points(3.5, 14)
	center_dot.color = Color8(255, 231, 161, 240)
	destination_marker.add_child(center_dot)

func _build_actor_markers() -> void:
	if not using_private_original_world:
		var prop_cells: Dictionary = {}
		for cell in mission_state.props_by_cell.keys():
			_add_prop(str(mission_state.props_by_cell[cell]), cell)
			prop_cells[cell] = true
		for decor_cell in mission_state.decor_cells:
			if not prop_cells.has(decor_cell):
				_add_prop(["oak", "pine", "willow", "autumn"][posmod(hash("tree:%d:%d" % [decor_cell.x, decor_cell.y]), 4)], decor_cell)
				prop_cells[decor_cell] = true
		for blocked_cell in mission_state.grid.blocked_cells.keys():
			if prop_cells.has(blocked_cell):
				continue
			if mission_state.terrain_kind_at(blocked_cell) not in ["water", "shallow", "rock"]:
				_add_prop("rock", blocked_cell)
				prop_cells[blocked_cell] = true
		_scatter_ground_detail(prop_cells)
	for unit in mission_state.all_units_sorted():
		var marker := _make_marker(unit)
		actors_root.add_child(marker)
		markers_by_id[unit.id] = marker
	_sync_markers()

## Deterministic non-blocking undergrowth so the forest floor reads
## dense like the reference: bushes and saplings clustered near
## existing trees and the map edge (forest thickening into the
## apron), sparser in open clearings. Visual only; they never
## affect collision or pathfinding.
func _scatter_ground_detail(prop_cells: Dictionary) -> void:
	var unit_cells: Dictionary = {}
	for unit in mission_state.all_units_sorted():
		unit_cells[unit.cell] = true
	for y in range(mission_state.height):
		for x in range(mission_state.width):
			var cell := Vector2i(x, y)
			if prop_cells.has(cell) or unit_cells.has(cell) or mission_state.grid.blocked_cells.has(cell):
				continue
			if mission_state.terrain_kind_at(cell) not in ["grass", "moss", "dark_grass"]:
				continue
			var roll := posmod(hash("scatter:%d:%d" % [x, y]), 100)
			var near_forest: bool = x <= 1 or y <= 1 or x >= mission_state.width - 2 or y >= mission_state.height - 2
			for offset in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
					Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)]:
				if prop_cells.has(cell + offset):
					near_forest = true
					break
			# Reference density: canopy and undergrowth cover most
			# of the frame; clearings stay readable because scatter
			# never lands on paths, units or blocked cells.
			var tree_chance := 13 if near_forest else 3
			var bush_chance := 30 if near_forest else 12
			var sapling_chance := 12 if near_forest else 4
			if roll < tree_chance:
				_add_prop(["oak", "pine", "willow", "autumn"][posmod(hash("scattertree:%d:%d" % [x, y]), 4)], cell, true)
			elif roll < tree_chance + sapling_chance:
				_add_prop("sapling", cell, true)
			elif roll < tree_chance + sapling_chance + bush_chance:
				_add_prop("bush", cell, true)

func _add_prop(prop_kind: String, cell: Vector2i, jitter: bool = false) -> void:
	var prop := OriginalPropScript.new()
	if not jitter:
		prop_nodes_by_cell[cell] = prop
	prop.name = "%s_%d_%d" % [prop_kind.capitalize(), cell.x, cell.y]
	prop.position = GridMathScript.cell_to_local(cell)
	if jitter:
		# Scatter props sit off-grid like real forest growth.
		prop.position += Vector2(
			float(posmod(hash("jx:%d:%d" % [cell.x, cell.y]), 33)) - 16.0,
			float(posmod(hash("jy:%d:%d" % [cell.x, cell.y]), 25)) - 8.0)
	# Same z as actor markers so y-sort alone decides depth: a hero
	# north of a tree is partly hidden behind its crown.
	prop.z_index = 1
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
	selection.polygon = _ellipse_points(27.0, 22.0, 24)
	selection.color = Color(0.92, 0.69, 0.24, 0.16)
	selection.visible = false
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
	var petrified_shell := Polygon2D.new()
	petrified_shell.name = "PetrifiedShell"
	petrified_shell.polygon = PackedVector2Array([
		Vector2(-16, -54), Vector2(-5, -70), Vector2(12, -65), Vector2(19, -40),
		Vector2(15, -7), Vector2(7, 4), Vector2(-9, 5), Vector2(-18, -8), Vector2(-19, -24)
	])
	petrified_shell.color = Color8(145, 158, 165, 168)
	petrified_shell.visible = false
	petrified_shell.z_index = 2
	marker.add_child(petrified_shell)
	var stone_crack := Line2D.new()
	stone_crack.name = "StoneCrack"
	stone_crack.points = PackedVector2Array([Vector2(-4, -32), Vector2(0, -23), Vector2(-5, -15), Vector2(1, -8), Vector2(4, 1)])
	stone_crack.width = 1.5
	stone_crack.default_color = Color8(72, 82, 87, 230)
	stone_crack.antialiased = false
	petrified_shell.add_child(stone_crack)
	var ability_flash := Line2D.new()
	ability_flash.name = "AbilityHitFlash"
	ability_flash.points = _circle_points(33.0, 32)
	ability_flash.closed = true
	ability_flash.width = 3.0
	ability_flash.default_color = Color8(74, 216, 255, 230)
	ability_flash.visible = false
	marker.add_child(ability_flash)
	last_actor_cells_by_id[unit.id] = unit.cell
	var initial_position := GridMathScript.cell_to_local(unit.cell)
	movement_from_positions_by_id[unit.id] = initial_position
	movement_to_positions_by_id[unit.id] = initial_position
	movement_elapsed_by_id[unit.id] = VISUAL_STEP_SECONDS
	movement_progress_by_id[unit.id] = 1.0
	movement_active_by_id[unit.id] = false

	var name_label := Label.new()
	name_label.name = "NameLabel"
	name_label.text = localized_unit_name(unit)
	name_label.position = Vector2(-80, -96)
	name_label.custom_minimum_size = Vector2(160, 20)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_label.add_theme_font_size_override("font_size", 15)
	name_label.add_theme_color_override("font_color", _label_color_for_kind(str(unit.kind)))
	name_label.add_theme_color_override("font_shadow_color", Color(0.025, 0.035, 0.03, 0.96))
	name_label.add_theme_constant_override("shadow_offset_x", 1)
	name_label.add_theme_constant_override("shadow_offset_y", 1)
	name_label.add_theme_constant_override("outline_size", 3)
	name_label.add_theme_color_override("font_outline_color", Color8(24, 27, 23))
	marker.add_child(name_label)
	var hp_back := Polygon2D.new()
	hp_back.name = "HpBarBack"
	hp_back.polygon = PackedVector2Array([Vector2(-24, -3), Vector2(24, -3), Vector2(24, 3), Vector2(-24, 3)])
	hp_back.position = Vector2(0, -74)
	hp_back.color = Color(0.05, 0.06, 0.05, 0.78)
	marker.add_child(hp_back)
	var hp_fill := Polygon2D.new()
	hp_fill.name = "HpBarFill"
	hp_fill.polygon = PackedVector2Array([Vector2(-23, -2), Vector2(23, -2), Vector2(23, 2), Vector2(-23, 2)])
	hp_fill.position = Vector2(0, -74)
	hp_fill.color = Color8(96, 199, 92)
	marker.add_child(hp_fill)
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

func _ellipse_points(radius_x: float, radius_y: float, segments: int) -> PackedVector2Array:
	var points := PackedVector2Array()
	for index in range(segments):
		var angle := TAU * float(index) / float(segments)
		points.append(Vector2(cos(angle) * radius_x, sin(angle) * radius_y))
	return points

func _circle_points(radius: float, segments: int) -> PackedVector2Array:
	var points := PackedVector2Array()
	for index in range(segments):
		var angle := TAU * float(index) / float(segments)
		points.append(Vector2(cos(angle) * radius, sin(angle) * radius))
	return points

func _diamond_points(radius: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(0.0, -radius), Vector2(radius, 0.0), Vector2(0.0, radius), Vector2(-radius, 0.0)])

func _lightning_points(start_position: Vector2, target_position: Vector2) -> PackedVector2Array:
	var points := PackedVector2Array()
	var direction := target_position - start_position
	points.append(start_position)
	if direction.length() <= 0.001:
		points.append(target_position)
		return points
	var perpendicular := direction.normalized().orthogonal()
	for index in range(1, 6):
		var progress := float(index) / 6.0
		var bend := 11.0 if index % 2 == 1 else -11.0
		points.append(start_position.lerp(target_position, progress) + perpendicular * bend)
	points.append(target_position)
	return points

func _spell_flash_color(ability_id: String) -> Color:
	match ability_id:
		"spark":
			return Color8(255, 211, 91, 245)
		"frost_nova":
			return Color8(122, 224, 255, 245)
		"fireball":
			return Color8(255, 128, 48, 245)
		"stone_curse":
			return Color8(188, 202, 207, 245)
		"lightning":
			return Color8(184, 138, 255, 245)
		_:
			return Color8(74, 216, 255, 230)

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
	_fog_timer += delta
	if _fog_timer >= 0.18 and fog != null and mission_state != null:
		_fog_timer = 0.0
		if fog.update(mission_state) and fog_layer != null:
			fog_layer.queue_redraw()
	_reconcile_defeated_party_selection()
	if delta > 0.0 and not order_markers.is_empty():
		for i in range(order_markers.size() - 1, -1, -1):
			order_markers[i]["age"] = float(order_markers[i].get("age", 0.0)) + delta
			if float(order_markers[i]["age"]) > 0.8:
				order_markers.remove_at(i)
		queue_redraw()
	_sync_markers(delta, simulation_is_running)
	_refresh_command_preview()
	_update_spell_effects(delta)
	_update_combat_feedback(delta)

func _sync_markers(delta: float = 0.0, simulation_is_running: bool = false) -> void:
	# Runtime-created units (summons, package C) get markers on sync.
	for unit in mission_state.all_units_sorted():
		if not markers_by_id.has(unit.id):
			var marker := _make_marker(unit)
			actors_root.add_child(marker)
			markers_by_id[unit.id] = marker
	# Earth-wall segments appear/disappear as props.
	for cell_value in mission_state.wall_cells.keys():
		if not prop_nodes_by_cell.has(cell_value):
			_add_prop("earth_wall", cell_value)
	for cell_value in prop_nodes_by_cell.keys():
		var prop = prop_nodes_by_cell[cell_value]
		if str(prop.get("prop_kind")) == "earth_wall" and not mission_state.wall_cells.has(cell_value):
			prop.queue_free()
			prop_nodes_by_cell.erase(cell_value)
	# Treasure chests (package E) appear/open at runtime.
	for cell_value in mission_state.treasure_chests.keys():
		var chest: Dictionary = mission_state.treasure_chests[cell_value]
		var wanted_chest := "chest_open" if bool(chest.get("opened", false)) else "chest"
		var chest_prop = prop_nodes_by_cell.get(cell_value)
		if chest_prop == null:
			_add_prop(wanted_chest, cell_value)
		elif str(chest_prop.get("prop_kind")) != wanted_chest:
			chest_prop.configure(wanted_chest, 0)
	# Gates open/close at runtime: keep their prop drawing in step.
	for gate_id in mission_state.gates_by_id.keys():
		var gate: Dictionary = mission_state.gates_by_id[gate_id]
		var gate_prop = prop_nodes_by_cell.get(gate.cell)
		var wanted_kind := "gate_open" if bool(gate.get("open", false)) else "gate_closed"
		if gate_prop != null and str(gate_prop.get("prop_kind")) != wanted_kind:
			gate_prop.configure(wanted_kind, 0)
	for unit_id in markers_by_id.keys():
		var marker: Node2D = markers_by_id[unit_id]
		var unit = mission_state.units_by_id.get(str(unit_id))
		if unit == null:
			continue
		var actor_id := str(unit_id)
		var target_position := GridMathScript.cell_to_local(unit.cell)
		marker.visible = (unit.is_alive() or unit.downed) and not unit.dormant and not unit.off_map and (unit.kind == "hero" or fog == null or fog.is_visible(unit.cell))
		var is_petrified: bool = unit.is_immobilized()
		var petrified_shell: Polygon2D = marker.get_node("PetrifiedShell") as Polygon2D
		petrified_shell.visible = is_petrified
		var body := marker.get_node("Body") as CanvasItem
		if body != null:
			body.modulate = Color(0.70, 0.76, 0.79, 1.0) if is_petrified else Color.WHITE
		var flash_remaining := maxf(0.0, float(ability_hit_seconds_by_id.get(actor_id, 0.0)) - maxf(delta, 0.0))
		ability_hit_seconds_by_id[actor_id] = flash_remaining
		var ability_flash: Line2D = marker.get_node("AbilityHitFlash")
		ability_flash.default_color = ability_hit_colors_by_id.get(actor_id, Color8(74, 216, 255, 230))
		var flash_alpha := clampf(flash_remaining / 0.65, 0.0, 1.0)
		ability_flash.visible = flash_alpha > 0.0 and not reduce_flashes
		ability_flash.modulate = Color(1.0, 1.0, 1.0, flash_alpha)
		ability_flash.scale = Vector2.ONE * (1.0 + (1.0 - flash_alpha) * 0.35)
		var previous_cell: Vector2i = last_actor_cells_by_id.get(actor_id, unit.cell)
		var cell_changed: bool = unit.cell != previous_cell
		if cell_changed:
			var moved_direction := _direction_for_delta(unit.cell - previous_cell)
			actor_directions_by_id[actor_id] = moved_direction
			var delta_vec := Vector2(unit.cell - previous_cell)
			if delta_vec.length() > 0.01:
				actor_headings_by_id[actor_id] = delta_vec.normalized()
			last_actor_cells_by_id[actor_id] = unit.cell
			if actor_id == planned_route_unit_id:
				_refresh_planned_route()
		var movement_active: bool = bool(movement_active_by_id.get(actor_id, false))
		var movement_elapsed: float = float(movement_elapsed_by_id.get(actor_id, VISUAL_STEP_SECONDS))
		var movement_progress: float = float(movement_progress_by_id.get(actor_id, 1.0))
		if cell_changed and simulation_is_running and unit.is_alive():
			movement_from_positions_by_id[actor_id] = marker.position
			movement_to_positions_by_id[actor_id] = target_position
			movement_elapsed = 0.0
			movement_progress = 0.0
			movement_active = true
		elif cell_changed or not unit.is_alive():
			movement_from_positions_by_id[actor_id] = target_position
			movement_to_positions_by_id[actor_id] = target_position
			movement_elapsed = VISUAL_STEP_SECONDS
			movement_progress = 1.0
			movement_active = false
			marker.position = target_position
		if movement_active and simulation_is_running and unit.is_alive():
			movement_elapsed = minf(movement_elapsed + maxf(delta, 0.0), VISUAL_STEP_SECONDS)
			movement_progress = clampf(movement_elapsed / VISUAL_STEP_SECONDS, 0.0, 1.0)
			var eased_progress := _ease_movement_progress(movement_progress)
			var from_position: Vector2 = movement_from_positions_by_id.get(actor_id, marker.position)
			var to_position: Vector2 = movement_to_positions_by_id.get(actor_id, target_position)
			marker.position = from_position.lerp(to_position, eased_progress)
			if movement_progress >= 1.0:
				movement_active = false
				marker.position = target_position
		elif not movement_active:
			marker.position = target_position
		movement_elapsed_by_id[actor_id] = movement_elapsed
		movement_progress_by_id[actor_id] = movement_progress
		movement_active_by_id[actor_id] = movement_active
		var phase_count: int = private_original_world.walk_phase_count(actor_id) if private_original_world != null else 0
		var is_walking: bool = movement_active and unit.is_alive() and phase_count > 0
		if original_sprites_by_id.has(unit_id):
			var sprite: Sprite2D = original_sprites_by_id[unit_id]
			var direction := int(actor_directions_by_id.get(actor_id, 8))
			if is_walking:
				var walk_eased_progress := _ease_movement_progress(movement_progress)
				var phase := mini(floori(walk_eased_progress * float(phase_count)), phase_count - 1)
				if not _apply_original_actor_walk_frame(sprite, actor_id, direction, phase):
					_apply_original_actor_frame(sprite, actor_id, direction)
				actor_walking_by_id[actor_id] = true
			else:
				if bool(actor_walking_by_id.get(actor_id, false)) or cell_changed:
					_apply_original_actor_frame(sprite, actor_id, direction)
				actor_walking_by_id[actor_id] = false
		var hp_fill := marker.get_node_or_null("HpBarFill") as Polygon2D
		if hp_fill != null:
			var fraction := clampf(unit.health_fraction(), 0.0, 1.0)
			hp_fill.scale = Vector2(maxf(fraction, 0.001), 1.0)
			hp_fill.position = Vector2(-23.0 + 23.0 * fraction, -85)
			hp_fill.color = Color8(96, 199, 92) if fraction > 0.5 else (Color8(232, 184, 74) if fraction > 0.25 else Color8(224, 84, 64))
			var hp_back := marker.get_node_or_null("HpBarBack") as Polygon2D
			if hp_back != null:
				hp_back.visible = fraction < 0.999
			hp_fill.visible = fraction < 0.999
		var body_node := marker.get_node_or_null("Body")
		if body_node != null and body_node.has_method("set_pose_dir"):
			# Eight-way heading: movement sets it, idle keeps the
			# last one (default north = back/cloak to the camera).
			var heading: Vector2 = actor_headings_by_id.get(actor_id, Vector2(0, -1))
			body_node.set_pose_dir(heading, movement_progress if movement_active else -1.0)
		var name_label: Label = marker.get_node("NameLabel")
		name_label.text = "%s  %d/%d" % [localized_unit_name(unit), unit.hp, unit.max_hp]
		var is_active: bool = selected_unit_ids.has(actor_id)
		var is_focus: bool = actor_id == selected_unit_id
		name_label.modulate = Color(1.0, 1.0, 1.0, 1.0 if is_active else 0.72)
		name_label.add_theme_font_size_override("font_size", 11 if is_focus else 10)
		if body_node != null and body_node.has_method("set_selected"):
			body_node.set_selected(is_active)
		if body_node != null and unit.kind == "hero" and body_node.has_method("set_equipment"):
			body_node.set_equipment(mission_state.equipment_figure(actor_id))
		var ring: Polygon2D = marker.get_node("SelectionRing")
		ring.visible = is_active
		ring.color = Color(0.98, 0.76, 0.25, 0.16) if is_focus else Color(0.92, 0.69, 0.24, 0.10)
		var ring_edge: Line2D = ring.get_node("SelectionEdge") as Line2D
		ring_edge.default_color = Color8(255, 218, 120) if is_focus else Color8(232, 190, 92)
		ring_edge.width = 3.0 if is_focus else 2.2

func _ease_movement_progress(progress: float) -> float:
	# Mostly linear: smoothstep made units visibly stop at every cell.
	var clamped_progress := clampf(progress, 0.0, 1.0)
	return clamped_progress * 0.82 + clamped_progress * clamped_progress * (3.0 - 2.0 * clamped_progress) * 0.18

func _spawn_spell_hit_visual(event: Dictionary) -> void:
	if spell_effects_root == null:
		return
	var ability_id := str(event.get("ability_id", ""))
	var actor_id := str(event.get("actor_id", ""))
	var target_id := str(event.get("target_id", ""))
	var target_marker: Node2D = markers_by_id.get(target_id) as Node2D
	if target_marker == null:
		return
	match ability_id:
		"spark":
			var actor_marker: Node2D = markers_by_id.get(actor_id) as Node2D
			if actor_marker != null:
				_spawn_spark_visual(actor_marker.position + Vector2(0, -38), target_marker.position + Vector2(0, -38))
		"frost_nova":
			_spawn_frost_hit_visual(target_marker.position + Vector2(0, -22))
		"lightning":
			var source_id := str(event.get("visual_source_id", actor_id))
			var source_marker: Node2D = markers_by_id.get(source_id) as Node2D
			if source_marker != null:
				_spawn_lightning_arc_visual(source_marker.position + Vector2(0, -38), target_marker.position + Vector2(0, -38), source_id != actor_id)
		"fireball":
			var actor_marker: Node2D = markers_by_id.get(actor_id) as Node2D
			if actor_marker != null:
				var cast_cell_value: Variant = event.get("cast_target_cell", Vector2i(-1, -1))
				var cast_position: Vector2 = target_marker.position
				if typeof(cast_cell_value) == TYPE_VECTOR2I and mission_state.grid.is_in_bounds(cast_cell_value):
					cast_position = GridMathScript.cell_to_local(cast_cell_value)
				var cast_id := str(event.get("cast_id", ""))
				if cast_id.is_empty():
					cast_id = "%s:%s:%s:%s" % [actor_id, ability_id, str(event.get("tick", -1)), str(cast_cell_value)]
				_spawn_fireball_visual(actor_marker.position + Vector2(0, -38), cast_position + Vector2(0, -14), cast_id)

func _spawn_spark_visual(start_position: Vector2, target_position: Vector2) -> void:
	spell_effect_sequence += 1
	var root := Node2D.new()
	root.name = "SpellEffectSpark_%d" % spell_effect_sequence
	spell_effects_root.add_child(root)
	var bolt_points := _lightning_points(start_position, target_position)
	var glow := Line2D.new()
	glow.name = "ElectricGlow"
	glow.points = bolt_points
	glow.width = 8.0
	glow.default_color = Color8(50, 173, 255, 165)
	glow.antialiased = false
	root.add_child(glow)
	var core := Line2D.new()
	core.name = "ElectricCore"
	core.points = bolt_points
	core.width = 2.5
	core.default_color = Color8(255, 245, 170, 255)
	core.antialiased = false
	root.add_child(core)
	var projectile := Polygon2D.new()
	projectile.name = "SparkOrb"
	projectile.polygon = _diamond_points(5.0)
	projectile.color = Color8(255, 248, 190, 255)
	projectile.position = start_position
	root.add_child(projectile)
	var impact := Line2D.new()
	impact.name = "ImpactRing"
	impact.points = _circle_points(14.0, 20)
	impact.closed = true
	impact.position = target_position
	impact.width = 2.0
	impact.default_color = Color8(255, 220, 119, 230)
	root.add_child(impact)
	active_spell_effects.append({
		"kind": "spark",
		"root": root,
		"duration": 0.28,
		"elapsed": 0.0,
		"start": start_position,
		"target": target_position,
		"projectile": projectile,
		"glow": glow,
		"core": core,
		"impact": impact
	})

func _spawn_frost_hit_visual(target_position: Vector2) -> void:
	spell_effect_sequence += 1
	var root := Node2D.new()
	root.name = "SpellEffectFrostNova_%d" % spell_effect_sequence
	root.position = target_position
	root.scale = Vector2.ONE * 0.22
	spell_effects_root.add_child(root)
	var outer_ring := Line2D.new()
	outer_ring.name = "OuterIceRing"
	outer_ring.points = _circle_points(22.0, 32)
	outer_ring.closed = true
	outer_ring.width = 2.5
	outer_ring.default_color = Color8(111, 224, 255, 240)
	root.add_child(outer_ring)
	var inner_ring := Line2D.new()
	inner_ring.name = "InnerIceRing"
	inner_ring.points = _circle_points(11.0, 24)
	inner_ring.closed = true
	inner_ring.width = 1.5
	inner_ring.default_color = Color8(225, 251, 255, 245)
	root.add_child(inner_ring)
	var center_flash := Polygon2D.new()
	center_flash.name = "IceFlash"
	center_flash.polygon = _circle_points(7.0, 16)
	center_flash.color = Color8(207, 246, 255, 150)
	root.add_child(center_flash)
	for index in range(6):
		var angle := TAU * float(index) / 6.0
		var shard := Polygon2D.new()
		shard.name = "IceShard_%d" % index
		shard.polygon = _diamond_points(4.0)
		shard.position = Vector2(cos(angle), sin(angle)) * 19.0
		shard.rotation = angle
		shard.color = Color8(224, 251, 255, 245)
		root.add_child(shard)
	active_spell_effects.append({
		"kind": "frost_nova",
		"root": root,
			"duration": 0.48,
			"elapsed": 0.0
		})

func _spawn_fireball_visual(start_position: Vector2, target_position: Vector2, cast_id: String) -> void:
	if not cast_id.is_empty():
		for active_effect in active_spell_effects:
			if str(active_effect.get("kind", "")) == "fireball" and str(active_effect.get("cast_id", "")) == cast_id:
				return
	spell_effect_sequence += 1
	var root := Node2D.new()
	root.name = "SpellEffectFireball_%d" % spell_effect_sequence
	spell_effects_root.add_child(root)
	var trail := Line2D.new()
	trail.name = "FireballTrail"
	trail.points = PackedVector2Array([start_position, target_position])
	trail.width = 8.0
	trail.default_color = Color8(255, 91, 26, 150)
	trail.antialiased = false
	root.add_child(trail)
	var projectile := Polygon2D.new()
	projectile.name = "FireballProjectile"
	projectile.polygon = _diamond_points(8.0)
	projectile.color = Color8(255, 222, 119, 255)
	projectile.position = start_position
	root.add_child(projectile)
	var core := Polygon2D.new()
	core.name = "FireballCore"
	core.polygon = _diamond_points(4.0)
	core.color = Color8(255, 112, 37, 250)
	core.position = start_position
	root.add_child(core)
	var impact := Node2D.new()
	impact.name = "FireballImpact"
	impact.position = target_position
	impact.scale = Vector2.ONE * 0.24
	root.add_child(impact)
	var burst := Polygon2D.new()
	burst.name = "FireBurst"
	var burst_points := PackedVector2Array()
	for point_index in range(16):
		var angle := -PI * 0.5 + TAU * float(point_index) / 16.0
		var radius := 32.0 if point_index % 2 == 0 else 20.0
		burst_points.append(Vector2(cos(angle), sin(angle)) * radius)
	burst.polygon = burst_points
	burst.color = Color8(239, 76, 23, 225)
	impact.add_child(burst)
	var outer_ring := Line2D.new()
	outer_ring.name = "FireRing"
	outer_ring.points = _circle_points(42.0, 24)
	outer_ring.closed = true
	outer_ring.width = 3.0
	outer_ring.default_color = Color8(255, 150, 48, 245)
	impact.add_child(outer_ring)
	var inner_flash := Polygon2D.new()
	inner_flash.name = "FireCoreFlash"
	inner_flash.polygon = _circle_points(12.0, 18)
	inner_flash.color = Color8(255, 220, 122, 245)
	impact.add_child(inner_flash)
	active_spell_effects.append({
		"kind": "fireball",
		"cast_id": cast_id,
		"root": root,
		"duration": 0.72,
		"elapsed": 0.0,
		"start": start_position,
		"target": target_position,
		"projectile": projectile,
		"core": core,
		"trail": trail,
		"impact": impact
	})

func _spawn_stone_curse_visual(target_position: Vector2) -> void:
	spell_effect_sequence += 1
	var root := Node2D.new()
	root.name = "SpellEffectStoneCurse_%d" % spell_effect_sequence
	root.position = target_position
	root.scale = Vector2.ONE * 0.32
	spell_effects_root.add_child(root)
	var outer_ring := Line2D.new()
	outer_ring.name = "StoneRing"
	outer_ring.points = _circle_points(24.0, 8)
	outer_ring.closed = true
	outer_ring.width = 2.5
	outer_ring.default_color = Color8(185, 200, 207, 245)
	root.add_child(outer_ring)
	var inner_ring := Line2D.new()
	inner_ring.name = "RuneRing"
	inner_ring.points = _circle_points(15.0, 8)
	inner_ring.closed = true
	inner_ring.width = 1.5
	inner_ring.default_color = Color8(127, 145, 153, 230)
	root.add_child(inner_ring)
	for index in range(6):
		var angle := TAU * float(index) / 6.0
		var shard := Polygon2D.new()
		shard.name = "StoneShard_%d" % index
		shard.polygon = PackedVector2Array([Vector2(0, -5), Vector2(3, 0), Vector2(0, 5), Vector2(-3, 0)])
		shard.position = Vector2(cos(angle), sin(angle)) * 22.0
		shard.rotation = angle
		shard.color = Color8(209, 219, 222, 240)
		root.add_child(shard)
	active_spell_effects.append({"kind": "stone_curse", "root": root, "duration": 0.62, "elapsed": 0.0})
func _spawn_lightning_arc_visual(start_position: Vector2, target_position: Vector2, is_chain: bool) -> void:
	spell_effect_sequence += 1
	var effect_kind := "lightning_chain" if is_chain else "lightning_primary"
	var root := Node2D.new()
	root.name = "SpellEffectLightningChain_%d" % spell_effect_sequence if is_chain else "SpellEffectLightningPrimary_%d" % spell_effect_sequence
	spell_effects_root.add_child(root)
	var bolt_points := _lightning_points(start_position, target_position)
	var glow := Line2D.new()
	glow.name = "LightningArcGlow"
	glow.points = bolt_points
	glow.width = 7.0 if is_chain else 9.0
	glow.default_color = Color8(133, 101, 255, 210)
	glow.antialiased = false
	root.add_child(glow)
	var core := Line2D.new()
	core.name = "LightningArcCore"
	core.points = bolt_points
	core.width = 2.4 if is_chain else 3.2
	core.default_color = Color8(235, 245, 255, 255)
	core.antialiased = false
	root.add_child(core)
	if is_chain:
		var origin_spark := Polygon2D.new()
		origin_spark.name = "ChainOriginSpark"
		origin_spark.polygon = _diamond_points(4.5)
		origin_spark.position = start_position
		origin_spark.color = Color8(188, 151, 255, 250)
		root.add_child(origin_spark)
		var fork := Line2D.new()
		fork.name = "ChainFork"
		var midpoint := start_position.lerp(target_position, 0.48)
		var perpendicular := (target_position - start_position).normalized().orthogonal()
		fork.points = PackedVector2Array([midpoint, midpoint + perpendicular * 10.0, midpoint + perpendicular * 3.0])
		fork.width = 1.5
		fork.default_color = Color8(214, 204, 255, 230)
		fork.antialiased = false
		root.add_child(fork)
	else:
		var source_spark := Polygon2D.new()
		source_spark.name = "LightningSourceSpark"
		source_spark.polygon = _diamond_points(5.0)
		source_spark.position = start_position
		source_spark.color = Color8(223, 231, 255, 250)
		root.add_child(source_spark)
	var impact := Line2D.new()
	impact.name = "LightningImpactRing"
	impact.points = _circle_points(11.0, 20)
	impact.closed = true
	impact.position = target_position
	impact.width = 1.8
	impact.default_color = Color8(197, 172, 255, 230)
	root.add_child(impact)
	active_spell_effects.append({
		"kind": effect_kind,
		"root": root,
		"duration": 0.28 if is_chain else 0.32,
		"elapsed": 0.0
	})

func _update_spell_effects(delta: float) -> void:
	var frame_delta := maxf(delta, 0.0)
	for effect_index in range(active_spell_effects.size() - 1, -1, -1):
		var effect: Dictionary = active_spell_effects[effect_index]
		var root: Node2D = effect.get("root") as Node2D
		if root == null or not is_instance_valid(root):
			active_spell_effects.remove_at(effect_index)
			continue
		var duration: float = maxf(float(effect.get("duration", 0.01)), 0.01)
		var elapsed: float = minf(float(effect.get("elapsed", 0.0)) + frame_delta, duration)
		var progress := clampf(elapsed / duration, 0.0, 1.0)
		var eased_progress := _ease_movement_progress(progress)
		match str(effect.get("kind", "")):
			"spark":
				var start_position: Vector2 = effect.get("start", Vector2.ZERO)
				var target_position: Vector2 = effect.get("target", Vector2.ZERO)
				var projectile: Polygon2D = effect.get("projectile") as Polygon2D
				if projectile != null:
					projectile.position = start_position.lerp(target_position, eased_progress)
					projectile.scale = Vector2.ONE * (0.8 + 0.35 * sin(progress * PI))
				var glow: Line2D = effect.get("glow") as Line2D
				if glow != null:
					glow.modulate = Color(1.0, 1.0, 1.0, 1.0 - progress * 0.55)
				var core: Line2D = effect.get("core") as Line2D
				if core != null:
					core.modulate = Color(1.0, 1.0, 1.0, 1.0 - progress * 0.45)
				var impact: Line2D = effect.get("impact") as Line2D
				if impact != null:
					var impact_progress := clampf((progress - 0.45) / 0.55, 0.0, 1.0)
					impact.scale = Vector2.ONE * (0.2 + impact_progress)
					impact.modulate = Color(1.0, 1.0, 1.0, impact_progress * (1.0 - progress))
			"fireball":
				var start_position: Vector2 = effect.get("start", Vector2.ZERO)
				var target_position: Vector2 = effect.get("target", Vector2.ZERO)
				var flight_progress := clampf(progress / 0.52, 0.0, 1.0)
				var projectile: Polygon2D = effect.get("projectile") as Polygon2D
				if projectile != null:
					projectile.position = start_position.lerp(target_position, _ease_movement_progress(flight_progress))
					projectile.rotation = progress * TAU * 1.35
					projectile.scale = Vector2.ONE * (0.9 + 0.24 * sin(flight_progress * PI))
					projectile.visible = progress < 0.58
				var core: Polygon2D = effect.get("core") as Polygon2D
				if core != null:
					core.position = projectile.position if projectile != null else start_position
					core.rotation = -progress * TAU
					core.visible = projectile.visible if projectile != null else progress < 0.58
				var trail: Line2D = effect.get("trail") as Line2D
				if trail != null:
					trail.modulate = Color(1.0, 1.0, 1.0, 0.82 * (1.0 - flight_progress * 0.55))
				var impact: Node2D = effect.get("impact") as Node2D
				if impact != null:
					var impact_progress := clampf((progress - 0.24) / 0.76, 0.0, 1.0)
					var impact_eased := _ease_movement_progress(impact_progress)
					impact.scale = Vector2.ONE * (0.24 + impact_eased * 1.3)
					impact.modulate = Color(1.0, 1.0, 1.0, impact_progress * (1.0 - progress) * 1.7)
			"frost_nova":
				root.scale = Vector2.ONE * (0.22 + eased_progress * 1.15)
				root.rotation = progress * 0.35
			"stone_curse":
				root.scale = Vector2.ONE * (0.32 + eased_progress * 0.48)
				root.rotation = -0.18 + progress * 0.24
			"lightning_primary", "lightning_chain":
				root.scale = Vector2.ONE * (0.92 + 0.14 * sin(progress * PI))
		root.modulate = Color(1.0, 1.0, 1.0, 1.0 - progress)
		effect["elapsed"] = elapsed
		if progress >= 1.0:
			root.queue_free()
			active_spell_effects.remove_at(effect_index)
		else:
			active_spell_effects[effect_index] = effect

func _spawn_combat_impact_feedback(event: Dictionary, impact_color: Color) -> void:
	if combat_feedback_root == null or mission_state == null:
		return
	var target_id := str(event.get("target_id", ""))
	var target = mission_state.units_by_id.get(target_id)
	var target_marker: Node2D = markers_by_id.get(target_id) as Node2D
	var damage := maxi(int(event.get("damage", 0)), 0)
	var missed := bool(event.get("missed", false))
	if target_id.is_empty() or target == null or target_marker == null or (damage <= 0 and not missed):
		return
	var current_hp := int(event.get("hp", target.hp))
	var maximum_hp := maxi(int(event.get("max_hp", target.max_hp)), 1)
	var stack_index := 0
	for existing_feedback in active_combat_feedback:
		if str(existing_feedback.get("target_id", "")) == target_id:
			stack_index += 1
	while active_combat_feedback.size() >= MAX_COMBAT_FEEDBACK_ITEMS:
		var oldest_feedback: Dictionary = active_combat_feedback.pop_front()
		var oldest_root: Node2D = oldest_feedback.get("root") as Node2D
		if oldest_root != null and is_instance_valid(oldest_root):
			oldest_root.queue_free()
	combat_feedback_sequence += 1
	var root := Node2D.new()
	root.name = "CombatImpact_%d" % combat_feedback_sequence
	root.position = to_local(target_marker.global_position)
	combat_feedback_root.add_child(root)
	var damage_label := Label.new()
	damage_label.name = "DamageLabel"
	damage_label.text = tr("combat.miss") if missed else ("-%d!" % damage if bool(event.get("critical", false)) else "-%d" % damage)
	damage_label.position = Vector2(-85.0, -102.0)
	damage_label.size = Vector2(170.0, 34.0)
	damage_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	damage_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	damage_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	damage_label.add_theme_font_size_override("font_size", 24)
	damage_label.add_theme_color_override("font_color", impact_color)
	damage_label.add_theme_color_override("font_outline_color", Color8(20, 19, 18, 245))
	damage_label.add_theme_constant_override("outline_size", 4)
	root.add_child(damage_label)
	var hp_label := Label.new()
	hp_label.name = "HpLabel"
	hp_label.text = tr("combat.impact_hp") % [current_hp, maximum_hp]
	hp_label.position = Vector2(-76.0, -69.0)
	hp_label.size = Vector2(152.0, 22.0)
	hp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hp_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hp_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_label.add_theme_font_size_override("font_size", 14)
	hp_label.add_theme_color_override("font_color", Color8(246, 237, 210, 250))
	hp_label.add_theme_color_override("font_outline_color", Color8(20, 19, 18, 245))
	hp_label.add_theme_constant_override("outline_size", 3)
	root.add_child(hp_label)
	active_combat_feedback.append({
		"root": root,
		"target_id": target_id,
		"damage": damage,
		"hp": current_hp,
		"max_hp": maximum_hp,
		"stack_index": stack_index,
		"elapsed": 0.0,
		"duration": COMBAT_FEEDBACK_DURATION
	})

func _update_combat_feedback(delta: float) -> void:
	var frame_delta := maxf(delta, 0.0)
	var camera_zoom := Vector2.ONE
	var active_camera: Camera2D = get_viewport().get_camera_2d() if get_viewport() != null else null
	if active_camera != null:
		camera_zoom = active_camera.zoom
	var safe_zoom := Vector2(maxf(camera_zoom.x, 0.001), maxf(camera_zoom.y, 0.001))
	var base_viewport_width := maxf(float(ProjectSettings.get_setting("display/window/size/viewport_width", 600)), 1.0)
	var window_width := maxf(float(DisplayServer.window_get_size().x), 1.0)
	var viewport_scale := minf(1.0, window_width / base_viewport_width)
	var inverse_viewport_scale := 1.0 / maxf(viewport_scale, 0.5)
	for feedback_index in range(active_combat_feedback.size() - 1, -1, -1):
		var feedback: Dictionary = active_combat_feedback[feedback_index]
		var root: Node2D = feedback.get("root") as Node2D
		if root == null or not is_instance_valid(root):
			active_combat_feedback.remove_at(feedback_index)
			continue
		var duration := maxf(float(feedback.get("duration", COMBAT_FEEDBACK_DURATION)), 0.01)
		var elapsed := minf(float(feedback.get("elapsed", 0.0)) + frame_delta, duration)
		var progress := clampf(elapsed / duration, 0.0, 1.0)
		var target_marker: Node2D = markers_by_id.get(str(feedback.get("target_id", ""))) as Node2D
		if target_marker != null and is_instance_valid(target_marker):
			var stack_offset := float(feedback.get("stack_index", 0)) * 18.0
			var rise_offset := progress * 24.0
			root.position = to_local(target_marker.global_position) + Vector2(0.0, -(stack_offset + rise_offset) / safe_zoom.y)
		var inverse_zoom := Vector2(1.0 / safe_zoom.x, 1.0 / safe_zoom.y)
		var pop_scale := 1.0
		if progress < 0.16:
			pop_scale = lerpf(0.84, 1.0, progress / 0.16)
			root.scale = inverse_zoom * inverse_viewport_scale * pop_scale
		var fade_progress := clampf((progress - 0.58) / 0.42, 0.0, 1.0)
		root.modulate = Color(1.0, 1.0, 1.0, 1.0 - fade_progress)
		var hp_label: Label = root.get_node_or_null("HpLabel") as Label
		if hp_label != null:
			hp_label.text = tr("combat.impact_hp") % [int(feedback.get("hp", 0)), int(feedback.get("max_hp", 0))]
		feedback["elapsed"] = elapsed
		if progress >= 1.0:
			root.queue_free()
			active_combat_feedback.remove_at(feedback_index)
		else:
			active_combat_feedback[feedback_index] = feedback

func select_unit(unit_id: String) -> void:
	var unit = mission_state.units_by_id.get(unit_id)
	if unit == null or unit.kind != "hero" or not unit.is_standing() or not str(unit.charmed_by).is_empty():
		return
	destination_marker.visible = false
	destination_unit_id = ""
	_clear_planned_route()
	selected_unit_id = unit_id
	selected_unit_ids = [unit_id]
	simulation.set_active_party(selected_unit_ids)
	_clear_command_preview()
	_sync_markers()
	selection_changed.emit(unit_id)
	feedback_changed.emit("ui.selected_message", [{"unit_id": unit_id}])

func toggle_unit_selection(unit_id: String) -> void:
	var unit = mission_state.units_by_id.get(unit_id)
	if unit == null or unit.kind != "hero" or not unit.is_alive():
		return
	if selected_unit_ids.has(unit_id):
		selected_unit_ids.erase(unit_id)
		if selected_unit_id == unit_id:
			selected_unit_id = selected_unit_ids.back() if not selected_unit_ids.is_empty() else ""
	else:
		selected_unit_ids.append(unit_id)
		selected_unit_id = unit_id
	_apply_party_selection("ui.selected_message" if not selected_unit_id.is_empty() else "ui.select_hero_first")

func toggle_all_party_selection() -> void:
	var living_party: Array[String] = []
	for hero_id_value in mission_state.party_ids:
		var hero_id := str(hero_id_value)
		var hero = mission_state.units_by_id.get(hero_id)
		if hero != null and hero.kind == "hero" and hero.is_standing() and str(hero.charmed_by).is_empty():
			living_party.append(hero_id)
	var all_selected := not living_party.is_empty()
	for hero_id in living_party:
		if not selected_unit_ids.has(hero_id):
			all_selected = false
	if all_selected:
		selected_unit_ids.clear()
		selected_unit_id = ""
	else:
		selected_unit_ids = living_party
		if not selected_unit_ids.has(selected_unit_id):
			selected_unit_id = selected_unit_ids[0] if not selected_unit_ids.is_empty() else ""
	_apply_party_selection("ui.party_selected_all" if not selected_unit_ids.is_empty() else "ui.select_hero_first")

func _apply_party_selection(feedback_key: String) -> void:
	if simulation != null:
		simulation.set_active_party(selected_unit_ids)
	_drop_unavailable_spell_selection()
	destination_marker.visible = false
	destination_unit_id = ""
	_clear_planned_route()
	_clear_command_preview()
	_sync_markers()
	selection_changed.emit(selected_unit_id)
	if feedback_key == "ui.selected_message" and not selected_unit_id.is_empty():
		feedback_changed.emit(feedback_key, [{"unit_id": selected_unit_id}])
	else:
		feedback_changed.emit(feedback_key, [])

func _reconcile_defeated_party_selection() -> void:
	var surviving_selection: Array[String] = []
	for hero_id in selected_unit_ids:
		var hero = mission_state.units_by_id.get(hero_id)
		if hero != null and hero.kind == "hero" and hero.is_alive():
			surviving_selection.append(hero_id)
	if surviving_selection == selected_unit_ids:
		return
	selected_unit_ids = surviving_selection
	if not selected_unit_ids.has(selected_unit_id):
		selected_unit_id = selected_unit_ids.back() if not selected_unit_ids.is_empty() else ""
	if simulation != null:
		simulation.set_active_party(selected_unit_ids)
	_drop_unavailable_spell_selection()
	destination_marker.visible = false
	destination_unit_id = ""
	_clear_planned_route()
	_clear_command_preview()
	_sync_markers()
	selection_changed.emit(selected_unit_id)

func _drop_unavailable_spell_selection() -> void:
	if selected_ability_id.is_empty() or not pending_scroll.is_empty() or _caster_for_ability(selected_ability_id) != null:
		return
	selected_ability_id = ""
	ability_preview = {}
	spell_selection_changed.emit("")

func localized_unit_name(unit: Variant) -> String:
	if unit == null:
		return ""
	var key := str(unit.get("name_key"))
	if not key.is_empty():
		var translated := tr(key)
		if translated != key:
			return translated
	return str(unit.get("display_name"))

func localized_ability_name(ability_id: String) -> String:
	var key := "ability.%s.name" % ability_id
	var translated := tr(key)
	if translated != key:
		return translated
	var ability = mission_state.abilities_by_id.get(ability_id)
	return str(ability.display_name) if ability != null else ability_id

func refresh_localized_view() -> void:
	_sync_markers()

## Touch tap keeps the one-finger smart order (select hero / move / attack /
## talk), because touch has no right button.
func handle_world_tap(world_position: Vector2) -> void:
	# Visible touch feedback first: a shrinking gold ring exactly
	# where the finger landed, whatever the tap then does (select
	# hero, move, talk, attack) — on a phone there is no cursor,
	# so the ring is how the player knows the tap registered.
	_spawn_order_marker(to_local(world_position), Color8(245, 200, 90))
	_handle_world_click(to_local(world_position))

## Desktop left click: selection only (RTS standard).
func handle_select_click(world_position: Vector2, additive: bool = false) -> void:
	var cell := GridMathScript.local_to_cell(to_local(world_position))
	if not selected_ability_id.is_empty():
		if mission_state.grid.is_in_bounds(cell):
			_queue_spell_target(cell)
		return
	var target = _pick_unit(to_local(world_position))
	if target != null and target.kind == "hero":
		if additive:
			toggle_unit_selection(target.id)
		else:
			select_unit(target.id)
	elif not additive:
		selected_unit_ids.clear()
		selected_unit_id = ""
		_apply_party_selection("ui.select_hero_first")

## Desktop right click: contextual smart order for the selected group.
func handle_order_click(world_position: Vector2) -> void:
	if attack_move_armed:
		attack_move_armed = false
		var cell := GridMathScript.local_to_cell(to_local(world_position))
		if mission_state.grid.is_in_bounds(cell):
			for hero_id in _living_selected_hero_ids():
				simulation.queue_command({"type": "attack_move", "unit_id": hero_id, "target": cell})
			_spawn_order_marker(GridMathScript.cell_to_local(cell), Color8(240, 120, 60))
		return
	_handle_world_click(to_local(world_position))

func handle_box_select(world_rect: Rect2, additive: bool = false) -> void:
	var local_rect := Rect2(to_local(world_rect.position), world_rect.size)
	# to_local only translates (no rotation/scale on the view), size is kept.
	var picked: Array[String] = []
	for hero_id_value in mission_state.party_ids:
		var hero_id := str(hero_id_value)
		var hero = mission_state.units_by_id.get(hero_id)
		if hero != null and hero.is_alive() and local_rect.has_point(GridMathScript.cell_to_local(hero.cell)):
			picked.append(hero_id)
	if picked.is_empty():
		if not additive:
			selected_unit_ids.clear()
			selected_unit_id = ""
			_apply_party_selection("ui.select_hero_first")
		return
	if additive:
		for hero_id in picked:
			if not selected_unit_ids.has(hero_id):
				selected_unit_ids.append(hero_id)
	else:
		selected_unit_ids = picked
	selected_unit_id = picked[0]
	_apply_party_selection("ui.selected_message")

func set_box_select(world_rect: Rect2, active: bool) -> void:
	box_select_active = active
	if active:
		box_select_rect = Rect2(to_local(world_rect.position), world_rect.size)
	queue_redraw()

func arm_attack_move() -> void:
	if _living_selected_hero_ids().is_empty():
		feedback_changed.emit("ui.select_hero_first", [])
		return
	attack_move_armed = true
	feedback_changed.emit("ui.attack_move_hint", [])

func stop_selected() -> void:
	for hero_id in _living_selected_hero_ids():
		simulation.queue_command({"type": "stop", "unit_id": hero_id})
	destination_marker.visible = false
	_clear_planned_route()

func _spawn_order_marker(local_position: Vector2, color: Color) -> void:
	order_markers.append({"position": local_position, "color": color, "age": 0.0})
	queue_redraw()

## Pick the unit whose figure is under the cursor/tap. Figures are
## taller than a cell and taps are imprecise, so the target zone is
## a generous PICK_RADIUS around the figure's heart; the nearest
## unit wins, with a small bias so a hero next to an enemy is not
## lost when the tap lands between them. Falls back to the cell
## occupant.
func _pick_unit(local_position: Vector2) -> Variant:
	var best: Variant = null
	var best_score := INF
	for unit in mission_state.all_units_sorted():
		if not unit.is_alive():
			continue
		var marker: Node2D = markers_by_id.get(unit.id) as Node2D
		var feet := marker.position if marker != null else GridMathScript.cell_to_local(unit.cell)
		var anchor := feet + Vector2(0, -28)
		var distance := anchor.distance_to(local_position)
		if distance > PICK_RADIUS:
			continue
		var score := distance - (PICK_HERO_BIAS if unit.kind == "hero" else 0.0)
		if score < best_score:
			best_score = score
			best = unit
	if best != null:
		return best
	var cell := GridMathScript.local_to_cell(local_position)
	if mission_state.grid.is_in_bounds(cell):
		return mission_state.unit_at(cell)
	return null

## Desktop hover affordance. Touch input never calls this, so a mobile tap remains
## an explicit command and cannot accidentally alter a command while previewing.
func handle_world_hover(world_position: Vector2) -> void:
	var cell := GridMathScript.local_to_cell(to_local(world_position))
	preview_cell = cell
	_refresh_command_preview()

func _refresh_command_preview() -> void:
	if not selected_ability_id.is_empty():
		command_preview = {}
		preview_signature = ""
		preview_changed.emit("", [])
		_refresh_ability_preview()
		return
	ability_preview = {}
	if preview_cell == Vector2i(-1, -1) or selected_unit_id.is_empty() or not mission_state.grid.is_in_bounds(preview_cell):
		if not command_preview.is_empty():
			_clear_command_preview()
		return
	var next_signature := _preview_state_signature(preview_cell)
	if next_signature == preview_signature and not command_preview.is_empty():
		return
	command_preview = CommandPreviewScript.for_cell(mission_state, selected_unit_id, preview_cell)
	preview_signature = next_signature
	preview_changed.emit(str(command_preview.get("status_key", "preview.invalid")), command_preview.get("status_args", []))
	queue_redraw()

func _refresh_ability_preview() -> void:
	if preview_cell == Vector2i(-1, -1) or not mission_state.grid.is_in_bounds(preview_cell):
		ability_preview = {}
		queue_redraw()
		return
	if not pending_scroll.is_empty():
		ability_preview = AbilityResolverScript.preview(mission_state, str(pending_scroll.owner_id), selected_ability_id, preview_cell, {"from_scroll": true, "power": float(pending_scroll.power)})
		ability_preview["target_cell"] = preview_cell
		queue_redraw()
		return
	var caster = _caster_for_ability(selected_ability_id)
	if caster == null:
		ability_preview = {"ok": false, "reason_key": "ui.select_hero_before_ability", "target_cell": preview_cell}
		queue_redraw()
		return
	ability_preview = AbilityResolverScript.preview(mission_state, str(caster.id), selected_ability_id, preview_cell)
	ability_preview["target_cell"] = preview_cell
	queue_redraw()

func _preview_state_signature(cell: Vector2i) -> String:
	var actor = mission_state.units_by_id.get(selected_unit_id)
	var occupants := []
	for unit in mission_state.all_units_sorted():
		occupants.append([str(unit.id), unit.cell, int(unit.hp), int(unit.resource_points), unit.cooldowns_by_ability.duplicate(true)])
	return JSON.stringify([selected_unit_id, selected_unit_ids, cell, mission_state.grid.blocking_revision, actor.cell if actor != null else Vector2i(-1, -1), occupants])

func _clear_command_preview() -> void:
	command_preview = {}
	ability_preview = {}
	preview_cell = Vector2i(-1, -1)
	preview_signature = ""
	preview_changed.emit("", [])
	queue_redraw()

## Fog tint for a fog state (0 unseen, 1 explored, 2 visible).
## Unseen is a translucent dark-green forest veil \u2014 terrain and
## tree silhouettes ghost through it \u2014 never opaque black.
func fog_color_for_state(state: int) -> Color:
	if state == 0:
		return FOG_UNSEEN_HIGH_CONTRAST if high_contrast else FOG_UNSEEN_COLOR
	if state == 1:
		return FOG_EXPLORED_HIGH_CONTRAST if high_contrast else FOG_EXPLORED_COLOR
	return Color(0, 0, 0, 0)

func _draw_fog() -> void:
	if fog == null or mission_state == null or fog_layer == null:
		return
	for y in range(mission_state.height):
		for x in range(mission_state.width):
			var cell := Vector2i(x, y)
			var state: int = fog.state_at(cell)
			if state == 2:
				continue
			fog_layer.draw_colored_polygon(GridMathScript.cell_square(cell, -0.5), fog_color_for_state(state))
			if state == 0:
				_draw_fog_forest_silhouette(cell)

## Dark crown silhouettes inside unseen cells: unexplored ground
## reads as deep forest, matching the apron around the map. Uses
## the same project tree sprites, heavily darkened, so the fog
## forest has the reference's overlapping-crown shapes instead of
## flat triangles.
func _draw_fog_forest_silhouette(cell: Vector2i) -> void:
	var center := GridMathScript.cell_to_local(cell)
	for i in range(2):
		var roll := posmod(hash("fogtree:%d:%d:%d" % [cell.x, cell.y, i]), 1000) / 1000.0
		var roll_y := posmod(hash("fogtreey:%d:%d:%d" % [cell.x, cell.y, i]), 1000) / 1000.0
		if roll > 0.92:
			continue
		var image: Texture2D = FOG_TREES[posmod(cell.x * 3 + cell.y + i, FOG_TREES.size())]
		var tree_h := 138.0 + roll_y * 72.0
		var tree_w := tree_h * float(image.get_width()) / maxf(float(image.get_height()), 1.0)
		var foot := center + Vector2((roll - 0.39) * 56.0, 18.0 + roll_y * 26.0)
		fog_layer.draw_texture_rect(image,
			Rect2(foot + Vector2(-tree_w * 0.5, -tree_h), Vector2(tree_w, tree_h)),
			false, Color(0.10, 0.22, 0.12, 0.92))

func _draw() -> void:
	for marker in order_markers:
		var age := float(marker.get("age", 0.0))
		var progress := clampf(age / 0.8, 0.0, 1.0)
		var marker_pos: Vector2 = marker.get("position", Vector2.ZERO)
		var marker_color: Color = marker.get("color", Color.WHITE)
		marker_color.a = 1.0 - progress
		var radius := lerpf(30.0, 11.0, progress)
		var ring := PackedVector2Array()
		for i in range(29):
			var angle := TAU * float(i) / 28.0
			ring.append(marker_pos + Vector2(cos(angle) * radius, sin(angle) * radius))
		draw_polyline(ring, marker_color, 2.5)
		draw_circle(marker_pos, 3.0, marker_color)
	if box_select_active and box_select_rect.size.length() > 4.0:
		draw_rect(box_select_rect, Color(0.35, 0.85, 0.65, 0.14), true)
		draw_rect(box_select_rect, Color(0.45, 0.95, 0.72, 0.9), false, 1.6)
	if not ability_preview.is_empty():
		var is_valid_spell_target := bool(ability_preview.get("ok", false))
		var is_fireball_targeting := selected_ability_id == "fireball"
		var affected_tint := Color(1.0, 0.36, 0.08, 0.22) if is_fireball_targeting else Color(0.28, 0.78, 0.96, 0.20)
		# Cast-range ring around the caster: gold = reachable now.
		var ring_caster = _caster_for_ability(selected_ability_id)
		var ring_ability = mission_state.abilities_by_id.get(selected_ability_id)
		if ring_caster != null and ring_ability != null and int(ring_ability.range_cells) > 0:
			var ring_range := int(ring_ability.range_cells)
			for ring_y in range(-ring_range, ring_range + 1):
				for ring_x in range(-ring_range, ring_range + 1):
					if absi(ring_x) + absi(ring_y) != ring_range:
						continue
					var ring_cell: Vector2i = ring_caster.cell + Vector2i(ring_x, ring_y)
					if mission_state.grid.is_in_bounds(ring_cell):
						draw_colored_polygon(GridMathScript.cell_square(ring_cell, 2.0), Color(0.95, 0.78, 0.30, 0.16))
		for affected_cell in ability_preview.get("affected_cells", []):
			draw_colored_polygon(GridMathScript.cell_square(affected_cell, 1.0), affected_tint)
		var spell_target_cell: Vector2i = ability_preview.get("target_cell", Vector2i(-1, -1))
		if mission_state.grid.is_in_bounds(spell_target_cell):
			var spell_target_center := GridMathScript.cell_to_local(spell_target_cell)
			var valid_tint := Color(1.0, 0.46, 0.10, 0.38) if is_fireball_targeting else Color(0.26, 0.88, 0.98, 0.34)
			var spell_tint := valid_tint if is_valid_spell_target else Color(0.90, 0.24, 0.22, 0.30)
			draw_colored_polygon(GridMathScript.cell_square(spell_target_cell, 1.0), spell_tint)
			var spell_outline := GridMathScript.cell_square(spell_target_cell, 1.0)
			spell_outline.append(spell_outline[0])
			draw_polyline(spell_outline, spell_tint.lightened(0.38), 3.0)
			var caster = _caster_for_ability(selected_ability_id)
			if caster != null:
				draw_line(GridMathScript.cell_to_local(caster.cell), spell_target_center, spell_tint.lightened(0.20), 3.0, false)
	if command_preview.is_empty():
		return
	var kind := str(command_preview.get("kind", "invalid"))
	var tint := Color(0.95, 0.72, 0.23, 0.25)
	match kind:
		"move": tint = Color(0.28, 0.88, 0.72, 0.26)
		"attack": tint = Color(0.96, 0.28, 0.25, 0.30)
		"talk": tint = Color(0.98, 0.78, 0.28, 0.30)
		"attack_invalid", "talk_invalid", "invalid": tint = Color(0.78, 0.25, 0.23, 0.24)
	var cell: Vector2i = command_preview.get("cell", Vector2i(-1, -1))
	var center := GridMathScript.cell_to_local(cell)
	draw_colored_polygon(GridMathScript.cell_square(cell, 2.0), tint)
	var preview_outline := GridMathScript.cell_square(cell, 2.0)
	preview_outline.append(preview_outline[0])
	draw_polyline(preview_outline, tint.lightened(0.32), 2.0)
	if kind == "move":
		var path: Array = command_preview.get("path", [])
		for index in range(1, path.size()):
			var from_position := GridMathScript.cell_to_local(path[index - 1])
			var to_position := GridMathScript.cell_to_local(path[index])
			draw_line(from_position, to_position, Color(0.28, 0.88, 0.72, 0.75), 4.0, false)
	elif kind in ["attack", "attack_invalid"]:
		var actor = mission_state.units_by_id.get(selected_unit_id)
		if actor != null:
			draw_line(GridMathScript.cell_to_local(actor.cell), center, Color(0.98, 0.32, 0.27, 0.76 if bool(command_preview.get("los", false)) else 0.32), 3.0, false)
			draw_arc(center + Vector2(0, -26), 30.0, 0.0, TAU, 28, Color(0.98, 0.32, 0.27, 0.8), 2.5)
	elif kind in ["talk", "talk_invalid"]:
		draw_circle(center + Vector2(0, -40), 6.0, Color(0.98, 0.78, 0.28, 0.85))

func _handle_world_click(local_position: Vector2) -> void:
	var cell := GridMathScript.local_to_cell(local_position)
	if not mission_state.grid.is_in_bounds(cell):
		return
	if not selected_ability_id.is_empty():
		_queue_spell_target(cell)
		return
	if mission_state.treasure_chests.has(cell) and not bool(mission_state.treasure_chests[cell].get("opened", false)):
		var openers := _living_selected_hero_ids()
		if openers.is_empty():
			feedback_changed.emit("ui.select_hero_first", [])
			return
		simulation.queue_command({"type": "open_chest", "unit_id": openers[0], "target": cell})
		_spawn_order_marker(GridMathScript.cell_to_local(cell), Color8(245, 200, 90))
		return
	var target = _pick_unit(local_position)
	if target != null:
		if target.kind == "hero":
			select_unit(target.id)
		elif target.kind == "npc":
			_queue_interaction(target.id)
			_spawn_order_marker(GridMathScript.cell_to_local(target.cell), Color8(245, 200, 90))
		elif target.kind == "enemy":
			var attackers := _living_selected_hero_ids()
			if attackers.is_empty():
				feedback_changed.emit("ui.select_hero_first", [])
				return
			for hero_id in attackers:
				simulation.queue_command({"type": "attack", "unit_id": hero_id, "target_unit_id": target.id})
			_spawn_order_marker(GridMathScript.cell_to_local(target.cell), Color8(240, 80, 60))
		return
	var active_hero_ids := _living_selected_hero_ids()
	if active_hero_ids.is_empty():
		feedback_changed.emit("ui.select_hero_first", [])
		return
	var destinations := _formation_destinations(cell, active_hero_ids)
	if destinations.is_empty():
		feedback_changed.emit("event.move_no_path", [cell])
		return
	var focus_destination: Vector2i = destinations.get(selected_unit_id, destinations[active_hero_ids[0]])
	destination_cell = focus_destination
	destination_unit_id = selected_unit_id if destinations.has(selected_unit_id) else active_hero_ids[0]
	planned_route_unit_id = destination_unit_id
	planned_route_cells = mission_state.grid.find_path(mission_state.units_by_id[planned_route_unit_id].cell, focus_destination, planned_route_unit_id)
	destination_marker.position = GridMathScript.cell_to_local(focus_destination)
	destination_marker.visible = true
	_spawn_order_marker(GridMathScript.cell_to_local(cell), Color8(120, 235, 170))
	queue_redraw()
	for hero_id in active_hero_ids:
		if destinations.has(hero_id):
			simulation.queue_command({"type": "move", "unit_id": hero_id, "target": destinations[hero_id]})

func _living_selected_hero_ids() -> Array[String]:
	var result: Array[String] = []
	for hero_id_value in mission_state.party_ids:
		var hero_id := str(hero_id_value)
		var hero = mission_state.units_by_id.get(hero_id)
		if selected_unit_ids.has(hero_id) and hero != null and hero.kind == "hero" and hero.is_standing() and str(hero.charmed_by).is_empty():
			result.append(hero_id)
	return result

func _formation_destinations(target_cell: Vector2i, hero_ids: Array[String]) -> Dictionary:
	# Wedge slots around the target (web formation parity), pulled to the
	# nearest reachable cell; no full-map sort + A* per candidate.
	var slots := [Vector2i(0, 0), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1), Vector2i(2, 0), Vector2i(0, 2), Vector2i(-2, 0), Vector2i(0, -2)]
	var destinations: Dictionary = {}
	var reserved_cells: Dictionary = {}
	for index in range(hero_ids.size()):
		var hero_id := hero_ids[index]
		var hero = mission_state.units_by_id.get(hero_id)
		if hero == null:
			continue
		var wanted: Vector2i = target_cell + slots[mini(index, slots.size() - 1)]
		var chosen := Vector2i(-1, -1)
		for radius in range(0, 7):
			for dy in range(-radius, radius + 1):
				for dx in range(-radius, radius + 1):
					if maxi(absi(dx), absi(dy)) != radius:
						continue
					var candidate := wanted + Vector2i(dx, dy)
					if reserved_cells.has(candidate):
						continue
					if not mission_state.grid.is_walkable(candidate, hero_id):
						continue
					if mission_state.grid.find_path(hero.cell, candidate, hero_id).is_empty():
						continue
					chosen = candidate
					break
				if chosen != Vector2i(-1, -1):
					break
			if chosen != Vector2i(-1, -1):
				break
		if chosen != Vector2i(-1, -1):
			reserved_cells[chosen] = hero_id
			destinations[hero_id] = chosen
	return destinations

func _refresh_planned_route() -> void:
	var unit = mission_state.units_by_id.get(planned_route_unit_id)
	if unit == null or not unit.is_alive():
		_clear_planned_route()
		return
	var refreshed_path: Array[Vector2i] = mission_state.grid.find_path(unit.cell, destination_cell, planned_route_unit_id)
	if refreshed_path.is_empty():
		_clear_planned_route()
		return
	planned_route_cells = refreshed_path
	queue_redraw()

func _clear_planned_route() -> void:
	planned_route_cells.clear()
	planned_route_unit_id = ""
	queue_redraw()

func try_cast_nearest_enemy() -> void:
	# Class-aware quick cast: spark for casters, technique otherwise.
	var actor = mission_state.units_by_id.get(selected_unit_id)
	var ability_id := HeroClassesScript.preferred_quick_ability(actor)
	if ability_id.is_empty():
		for hero_id in _living_selected_hero_ids():
			ability_id = HeroClassesScript.preferred_quick_ability(mission_state.units_by_id.get(hero_id))
			if not ability_id.is_empty():
				break
	if ability_id.is_empty():
		feedback_changed.emit("ability.error.class_restricted", [])
		return
	select_spell(ability_id)

func try_cast_ability(ability_id: String) -> void:
	select_spell(ability_id)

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

func select_spell(ability_id: String) -> void:
	if selected_ability_id == ability_id:
		cancel_spell_targeting()
		return
	if _living_selected_hero_ids().is_empty():
		feedback_changed.emit("ui.select_hero_before_ability", [])
		return
	var ability = mission_state.abilities_by_id.get(ability_id)
	if ability == null or _caster_for_ability(ability_id) == null:
		feedback_changed.emit("ability.error.unknown_ability", [])
		return
	selected_ability_id = ability_id
	ability_preview = {}
	_clear_command_preview()
	spell_selection_changed.emit(selected_ability_id)
	feedback_changed.emit("ui.spell_target_hint", [localized_ability_name(ability_id)])

func arm_scroll(owner_id: String, instance_id: String, spell_id: String, power: float) -> void:
	pending_scroll = {"owner_id": owner_id, "instance_id": instance_id, "spell": spell_id, "power": power}
	selected_ability_id = spell_id
	ability_preview = {}
	_clear_command_preview()
	feedback_changed.emit("ui.scroll_target_hint", [localized_ability_name(spell_id)])

func cancel_spell_targeting() -> void:
	if selected_ability_id.is_empty():
		return
	pending_scroll = {}
	selected_ability_id = ""
	ability_preview = {}
	spell_selection_changed.emit("")
	_clear_command_preview()
	feedback_changed.emit("ui.spell_target_cancelled", [])

## Spellbook contents: magic only — martial techniques live in
## their own HUD section, never in the spellbook.
func available_spell_ids() -> Array[String]:
	var result: Array[String] = []
	var seen: Dictionary = {}
	for hero_id in _living_selected_hero_ids():
		var hero = mission_state.units_by_id.get(hero_id)
		for ability_id_value in hero.ability_ids:
			var ability_id := str(ability_id_value)
			if HeroClassesScript.is_technique(ability_id):
				continue
			if mission_state.abilities_by_id.has(ability_id) and HeroClassesScript.can_use_ability(hero, ability_id, mission_state.abilities_by_id[ability_id]) and not seen.has(ability_id):
				seen[ability_id] = true
				result.append(ability_id)
	result.sort()
	return result

func available_technique_ids() -> Array[String]:
	var result: Array[String] = []
	for hero_id in _living_selected_hero_ids():
		var hero = mission_state.units_by_id.get(hero_id)
		for technique_id in HeroClassesScript.techniques_for(hero_id):
			if hero.ability_ids.has(technique_id) and mission_state.abilities_by_id.has(technique_id) and not result.has(technique_id):
				result.append(technique_id)
	return result

func _caster_for_ability(ability_id: String) -> Variant:
	var candidates := _living_selected_hero_ids()
	if candidates.has(selected_unit_id):
		candidates.erase(selected_unit_id)
		candidates.push_front(selected_unit_id)
	for hero_id in candidates:
		var hero = mission_state.units_by_id.get(hero_id)
		if hero != null and hero.ability_ids.has(ability_id) and HeroClassesScript.can_use_ability(hero, ability_id, mission_state.abilities_by_id.get(ability_id)):
			return hero
	return null

func _queue_spell_target(target_cell: Vector2i) -> void:
	if not pending_scroll.is_empty():
		var result: Dictionary = mission_state.use_scroll_at(str(pending_scroll.owner_id), str(pending_scroll.instance_id), target_cell, simulation.tick_count)
		if not bool(result.get("ok", false)):
			ability_preview = result.get("preview", {"ok": false, "reason_key": str(result.get("reason", "ability.error.invalid_target"))})
			ability_preview["target_cell"] = target_cell
			feedback_changed.emit(str(result.get("reason", "ability.error.invalid_target")), [])
			queue_redraw()
			return
		for scroll_event in result.get("events", []):
			simulation_event.emit(scroll_event)
		feedback_changed.emit("ui.scroll_used", [localized_ability_name(selected_ability_id)])
		pending_scroll = {}
		selected_ability_id = ""
		ability_preview = {}
		spell_selection_changed.emit("")
		_sync_markers()
		queue_redraw()
		return
	var caster = _caster_for_ability(selected_ability_id)
	if caster == null:
		feedback_changed.emit("ui.select_hero_before_ability", [])
		return
	var ability = mission_state.abilities_by_id.get(selected_ability_id)
	var checked: Dictionary = AbilityResolverScript.preview(mission_state, str(caster.id), selected_ability_id, target_cell)
	if not bool(checked.get("ok", false)):
		if str(checked.get("reason_key", "")) in ["ability.error.out_of_range", "ability.error.line_of_sight_blocked"]:
			# Walk-and-cast instead of a flat refusal (web spell UX).
			simulation.queue_command({"type": "cast_move_ability", "unit_id": caster.id, "ability_id": selected_ability_id, "target_cell": target_cell})
			var walk_name := localized_ability_name(selected_ability_id)
			selected_ability_id = ""
			ability_preview = {}
			spell_selection_changed.emit("")
			_clear_command_preview()
			feedback_changed.emit("ui.spell_walk_and_cast", [walk_name])
			return
		ability_preview = checked.duplicate(true)
		ability_preview["target_cell"] = target_cell
		feedback_changed.emit(str(checked.get("reason_key", "ability.error.invalid_target")), [])
		queue_redraw()
		return
	simulation.queue_command({"type": "cast_ability", "unit_id": caster.id, "ability_id": selected_ability_id, "target_cell": target_cell})
	var ability_name := localized_ability_name(selected_ability_id)
	selected_ability_id = ""
	ability_preview = {}
	spell_selection_changed.emit("")
	_clear_command_preview()
	feedback_changed.emit("ui.spell_target_queued", [ability_name])

func _queue_interaction(target_id: String) -> void:
	if selected_unit_id.is_empty():
		feedback_changed.emit("ui.select_hero_before_speaking", [])
		return
	simulation.queue_command({"type": "interact", "unit_id": selected_unit_id, "target_unit_id": target_id})

## Attacker turns to its target (8-way) and lunges; presentation only.
func _face_and_strike(actor_id: String, target_id: String) -> void:
	if actor_id.is_empty() or target_id.is_empty() or mission_state == null:
		return
	var actor = mission_state.units_by_id.get(actor_id)
	var target = mission_state.units_by_id.get(target_id)
	if actor == null or target == null:
		return
	var delta := Vector2(target.cell - actor.cell)
	if delta.length() < 0.01:
		return
	actor_headings_by_id[actor_id] = delta.normalized()
	var marker: Node2D = markers_by_id.get(actor_id) as Node2D
	if marker != null:
		var body_node := marker.get_node_or_null("Body")
		if body_node != null and body_node.has_method("play_attack"):
			body_node.play_attack(delta.normalized())

func _on_simulation_event(event: Dictionary) -> void:
	if str(event.get("type", "")) == "ai_profile":
		return
	var event_type := str(event.get("type", ""))
	var message_key := str(event.get("message_key", ""))
	if event_type == "ability_hit":
		var target_id := str(event.get("target_id", ""))
		_face_and_strike(str(event.get("actor_id", "")), target_id)
		var ability_id := str(event.get("ability_id", ""))
		ability_hit_seconds_by_id[target_id] = 0.65
		var impact_color := Color8(74, 216, 255, 230)
		if not ability_id.is_empty():
			impact_color = _spell_flash_color(ability_id)
			_spawn_spell_hit_visual(event)
		ability_hit_colors_by_id[target_id] = impact_color
		_spawn_combat_impact_feedback(event, impact_color)
	if event_type == "status_applied" and str(event.get("status_id", "")) == "petrified":
		var target_id := str(event.get("target_id", ""))
		var target_marker: Node2D = markers_by_id.get(target_id) as Node2D
		if target_marker != null:
			ability_hit_seconds_by_id[target_id] = 0.65
			ability_hit_colors_by_id[target_id] = _spell_flash_color("stone_curse")
			_spawn_stone_curse_visual(target_marker.position + Vector2(0, -22))
			_sync_markers()
	if event_type == "ai_action" and str(event.get("action", "")) == "attack":
		var target_id := str(event.get("target_id", ""))
		_face_and_strike(str(event.get("actor_id", "")), target_id)
		ability_hit_seconds_by_id[target_id] = 0.65
		var impact_color := Color8(255, 100, 70, 245)
		ability_hit_colors_by_id[target_id] = impact_color
		_spawn_combat_impact_feedback(event, impact_color)
	if (event_type == "move_complete" or event_type == "move_stopped") and str(event.get("unit_id", "")) == destination_unit_id:
		destination_marker.visible = false
		destination_unit_id = ""
		_clear_planned_route()
	elif message_key == "event.move_no_path" and event.get("target_cell", Vector2i(-1, -1)) == destination_cell:
		destination_marker.visible = false
		destination_unit_id = ""
		_clear_planned_route()
	simulation_event.emit(event)
