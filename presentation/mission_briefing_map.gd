extends Control

var mission_state: Variant
var fixture_data: Dictionary = {}
var start_units: Array[Dictionary] = []
var enemy_units: Array[Dictionary] = []
var npc_units: Array[Dictionary] = []
var chest_cells: Array[Vector2i] = []
var boss_unit_id: String = ""

func configure(state: Variant, fixture: Dictionary) -> void:
	mission_state = state
	fixture_data = fixture.duplicate(true)
	custom_minimum_size = Vector2(300.0, 190.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_marker_cache()
	queue_redraw()

func get_marker_counts() -> Dictionary:
	return {
		"starts": start_units.size(),
		"enemies": enemy_units.size(),
		"bosses": 1 if not boss_unit_id.is_empty() else 0,
		"npcs": npc_units.size(),
		"chests": chest_cells.size()
	}

func _build_marker_cache() -> void:
	start_units.clear()
	enemy_units.clear()
	npc_units.clear()
	chest_cells.clear()
	boss_unit_id = ""
	if mission_state == null:
		return
	for party_id_value in mission_state.party_ids:
		var unit = mission_state.units_by_id.get(str(party_id_value))
		if unit != null and str(unit.kind) == "hero":
			start_units.append({"id": str(unit.id), "cell": unit.cell})
	for unit in mission_state.all_units_sorted():
		var record := {"id": str(unit.id), "cell": unit.cell}
		match str(unit.kind):
			"enemy":
				enemy_units.append(record)
			"npc":
				npc_units.append(record)
	boss_unit_id = str(fixture_data.get("boss_unit_id", ""))
	if boss_unit_id.is_empty():
		boss_unit_id = _final_quest_enemy_id()
	_read_chest_cells()

func _final_quest_enemy_id() -> String:
	if mission_state == null:
		return ""
	var quest_ids: Array = mission_state.quests_by_id.keys()
	quest_ids.sort()
	for quest_id_value in quest_ids:
		var quest_id := str(quest_id_value)
		for trigger in mission_state.triggers:
			if str(trigger.get("quest_id", "")) != quest_id:
				continue
			if str(trigger.get("event", "")) != "enemy_defeated" or str(trigger.get("to_stage", "")) != "complete":
				continue
			var target_id := str(trigger.get("target_id", ""))
			var target = mission_state.units_by_id.get(target_id)
			if target != null and str(target.kind) == "enemy":
				return target_id
	return ""

func _read_chest_cells() -> void:
	var chest_values: Array = fixture_data.get("treasure_chests", [])
	if chest_values.is_empty():
		var map_data: Dictionary = fixture_data.get("map", {})
		chest_values = map_data.get("treasure_chests", [])
	for chest_value in chest_values:
		var raw_cell: Array = []
		if typeof(chest_value) == TYPE_DICTIONARY:
			raw_cell = chest_value.get("cell", [])
		elif typeof(chest_value) == TYPE_ARRAY:
			raw_cell = chest_value
		if raw_cell.size() < 2:
			continue
		var cell := Vector2i(int(raw_cell[0]), int(raw_cell[1]))
		if cell.x >= 0 and cell.y >= 0 and cell.x < mission_state.width and cell.y < mission_state.height:
			chest_cells.append(cell)

func _draw() -> void:
	if mission_state == null or mission_state.width <= 0 or mission_state.height <= 0 or size.x <= 0.0 or size.y <= 0.0:
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color8(35, 48, 37), true)
	var padding := 8.0
	var available := Vector2(maxf(1.0, size.x - padding * 2.0), maxf(1.0, size.y - padding * 2.0))
	var tile_size := minf(available.x / float(mission_state.width), available.y / float(mission_state.height))
	if tile_size <= 0.0:
		return
	var map_size := Vector2(float(mission_state.width), float(mission_state.height)) * tile_size
	var map_origin := (size - map_size) * 0.5
	for y in range(mission_state.height):
		for x in range(mission_state.width):
			var cell := Vector2i(x, y)
			var tile_rect := Rect2(map_origin + Vector2(x, y) * tile_size, Vector2(tile_size, tile_size))
			var terrain: String = str(mission_state.terrain_kind_at(cell))
			var tile_color := _terrain_color(terrain)
			if mission_state.grid.blocked_cells.has(cell) and terrain != "water":
				tile_color = Color8(96, 90, 69)
			draw_rect(tile_rect, tile_color, true)
			if tile_size >= 6.0:
				draw_rect(tile_rect, Color(0.08, 0.12, 0.09, 0.2), false, 0.7)
	draw_rect(Rect2(map_origin, map_size), Color8(192, 162, 103), false, 1.5)
	for chest_cell in chest_cells:
		_draw_chest(_cell_center(chest_cell, map_origin, tile_size), tile_size)
	for npc in npc_units:
		_draw_diamond(_cell_center(npc.cell, map_origin, tile_size), _marker_radius(tile_size), Color8(231, 193, 99))
	for enemy in enemy_units:
		var marker_position := _cell_center(enemy.cell, map_origin, tile_size)
		if str(enemy.id) == boss_unit_id:
			_draw_star(marker_position, _marker_radius(tile_size) + 1.6, Color8(255, 220, 104))
		else:
			draw_circle(marker_position, _marker_radius(tile_size), Color8(207, 99, 83))
	for hero in start_units:
		_draw_start_marker(_cell_center(hero.cell, map_origin, tile_size), _marker_radius(tile_size) + 0.8)

func _terrain_color(kind: String) -> Color:
	match kind:
		"path":
			return Color8(166, 139, 91)
		"water":
			return Color8(69, 119, 143)
		"moss":
			return Color8(91, 119, 78)
		_:
			return Color8(107, 137, 83)

func _cell_center(cell: Vector2i, map_origin: Vector2, tile_size: float) -> Vector2:
	return map_origin + (Vector2(cell) + Vector2(0.5, 0.5)) * tile_size

func _marker_radius(tile_size: float) -> float:
	return clampf(tile_size * 0.32, 3.0, 7.0)

func _draw_start_marker(center: Vector2, radius: float) -> void:
	var points := PackedVector2Array([
		center + Vector2(0.0, -radius),
		center + Vector2(radius * 0.86, radius * 0.72),
		center + Vector2(-radius * 0.86, radius * 0.72)
	])
	draw_colored_polygon(points, Color8(107, 217, 220))

func _draw_diamond(center: Vector2, radius: float, color: Color) -> void:
	var points := PackedVector2Array([
		center + Vector2(0.0, -radius),
		center + Vector2(radius, 0.0),
		center + Vector2(0.0, radius),
		center + Vector2(-radius, 0.0)
	])
	draw_colored_polygon(points, color)

func _draw_star(center: Vector2, radius: float, color: Color) -> void:
	var points := PackedVector2Array()
	for index in range(10):
		var angle := -PI * 0.5 + TAU * float(index) / 10.0
		var point_radius := radius if index % 2 == 0 else radius * 0.48
		points.append(center + Vector2(cos(angle), sin(angle)) * point_radius)
	draw_colored_polygon(points, color)

func _draw_chest(center: Vector2, tile_size: float) -> void:
	var extent := maxf(4.0, tile_size * 0.38)
	var rect := Rect2(center - Vector2.ONE * extent, Vector2.ONE * extent * 2.0)
	draw_rect(rect, Color8(82, 45, 28), true)
	draw_rect(rect, Color8(236, 172, 76), false, 1.2)
