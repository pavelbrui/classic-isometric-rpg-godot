extends Control

## Tactical preview for the mission briefing: a soft storybook island
## instead of a raw tile grid. Terrain diamonds overlap without grid
## lines, paths are sandy trails, blocked cells become little trees,
## water gets a pale shore, markers are chunky ringed icons shared
## with the legend (draw_marker).

const UiThemeScript = preload("res://presentation/ui_theme.gd")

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
	custom_minimum_size = Vector2(300.0, 220.0)
	clip_contents = true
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
	var frame := UiThemeScript.panel_style(Color8(38, 56, 42), UiThemeScript.BRASS_DARK, 14, 2, 0)
	frame.content_margin_left = 0.0
	frame.content_margin_right = 0.0
	frame.content_margin_top = 0.0
	frame.content_margin_bottom = 0.0
	draw_style_box(frame, Rect2(Vector2.ZERO, size))
	if mission_state == null or mission_state.width <= 0 or mission_state.height <= 0 or size.x <= 0.0 or size.y <= 0.0:
		return
	var padding := 14.0
	var available := Vector2(maxf(1.0, size.x - padding * 2.0), maxf(1.0, size.y - padding * 2.0))
	var span := float(mission_state.width + mission_state.height)
	var tile_w := minf(available.x / float(maxi(mission_state.width, mission_state.height)) * 1.9, available.y * 4.0 / span)
	if tile_w <= 0.0:
		return
	var tile_h := tile_w * 0.5
	var origin := Vector2(size.x * 0.5, padding + tile_h * 0.5 + (available.y - span * tile_h * 0.5) * 0.5)
	for y in range(mission_state.height):
		for x in range(mission_state.width):
			var center := _iso_center(Vector2i(x, y), origin, tile_w, tile_h) + Vector2(0.0, 7.0)
			draw_colored_polygon(_diamond(center, tile_w * 1.04, tile_h * 1.04), Color(0.05, 0.10, 0.06, 0.45))
	for y in range(mission_state.height):
		for x in range(mission_state.width):
			var cell := Vector2i(x, y)
			var center := _iso_center(cell, origin, tile_w, tile_h)
			var terrain: String = str(mission_state.terrain_kind_at(cell))
			if terrain == "water":
				draw_colored_polygon(_diamond(center, tile_w * 1.10, tile_h * 1.10), Color8(150, 196, 178))
			draw_colored_polygon(_diamond(center, tile_w * 1.06, tile_h * 1.06), _terrain_color(terrain, cell))
	for y in range(mission_state.height):
		for x in range(mission_state.width):
			var cell := Vector2i(x, y)
			if str(mission_state.terrain_kind_at(cell)) == "path":
				var center := _iso_center(cell, origin, tile_w, tile_h)
				draw_circle(center, tile_w * 0.34, Color8(219, 190, 132))
				draw_circle(center, tile_w * 0.26, Color8(228, 202, 148))
	for y in range(mission_state.height):
		for x in range(mission_state.width):
			var cell := Vector2i(x, y)
			var terrain: String = str(mission_state.terrain_kind_at(cell))
			if mission_state.grid.blocked_cells.has(cell) and terrain != "water" and terrain != "path":
				_draw_tree(_iso_center(cell, origin, tile_w, tile_h), tile_w, cell)
	var radius := clampf(tile_w * 0.30, 6.5, 10.5)
	for chest_cell in chest_cells:
		draw_marker(self, "chest", _iso_center(chest_cell, origin, tile_w, tile_h), radius)
	for npc in npc_units:
		draw_marker(self, "npc", _iso_center(npc.cell, origin, tile_w, tile_h), radius)
	for enemy in enemy_units:
		var kind := "boss" if str(enemy.id) == boss_unit_id else "enemy"
		draw_marker(self, kind, _iso_center(enemy.cell, origin, tile_w, tile_h), radius + (2.5 if kind == "boss" else 0.0))
	for hero in start_units:
		draw_marker(self, "start", _iso_center(hero.cell, origin, tile_w, tile_h), radius)

func _diamond(center: Vector2, width: float, height: float) -> PackedVector2Array:
	return PackedVector2Array([
		center + Vector2(0.0, -height * 0.5),
		center + Vector2(width * 0.5, 0.0),
		center + Vector2(0.0, height * 0.5),
		center + Vector2(-width * 0.5, 0.0),
	])

func _draw_tree(center: Vector2, tile_w: float, cell: Vector2i) -> void:
	var hash_value := absi(cell.x * 73856093 ^ cell.y * 19349663) % 100
	var scale_factor := 0.85 + float(hash_value) / 100.0 * 0.4
	var canopy := clampf(tile_w * 0.30, 4.0, 11.0) * scale_factor
	draw_circle(center + Vector2(0.0, 2.0), canopy * 0.9, Color(0.08, 0.16, 0.08, 0.35))
	draw_rect(Rect2(center + Vector2(-1.2, -canopy * 0.2), Vector2(2.4, canopy * 0.7)), Color8(107, 76, 47))
	var greens := [Color8(74, 116, 62), Color8(88, 132, 70), Color8(64, 102, 56)]
	draw_circle(center + Vector2(0.0, -canopy * 0.55), canopy, greens[hash_value % greens.size()])
	draw_circle(center + Vector2(-canopy * 0.35, -canopy * 0.95), canopy * 0.62, greens[(hash_value + 1) % greens.size()].lightened(0.12))

func _iso_center(cell: Vector2i, origin: Vector2, tile_w: float, tile_h: float) -> Vector2:
	return origin + Vector2(float(cell.x - cell.y) * tile_w * 0.5, float(cell.x + cell.y) * tile_h * 0.5)

func _terrain_color(kind: String, cell: Vector2i) -> Color:
	var base: Color
	match kind:
		"path":
			base = Color8(205, 178, 122)
		"water":
			base = Color8(92, 156, 186)
		"moss":
			base = Color8(104, 140, 84)
		"sand":
			base = Color8(226, 205, 156)
		"rock", "stone":
			base = Color8(156, 148, 132)
		"swamp":
			base = Color8(110, 138, 92)
		_:
			base = Color8(126, 164, 94)
	var hash_value := absi(cell.x * 2654435761 ^ cell.y * 40503) % 100
	var shift := (float(hash_value) / 100.0 - 0.5) * 0.10
	return base.lightened(shift) if shift > 0.0 else base.darkened(-shift)

## Chunky ringed marker icons, shared by the map and the legend so
## they always match. kind: start / enemy / boss / npc / chest.
static func draw_marker(ci: CanvasItem, kind: String, center: Vector2, radius: float) -> void:
	ci.draw_circle(center + Vector2(0.0, radius * 0.35), radius * 0.95, Color(0.05, 0.08, 0.05, 0.35))
	match kind:
		"start":
			ci.draw_circle(center, radius, Color8(64, 168, 176))
			ci.draw_arc(center, radius, 0.0, TAU, 28, Color8(255, 248, 230), 2.0, true)
			var flag := PackedVector2Array([
				center + Vector2(0.0, -radius * 0.55),
				center + Vector2(radius * 0.5, radius * 0.05),
				center + Vector2(0.0, radius * 0.05),
			])
			ci.draw_colored_polygon(flag, Color8(255, 248, 230))
			ci.draw_line(center + Vector2(0.0, -radius * 0.55), center + Vector2(0.0, radius * 0.55), Color8(255, 248, 230), 2.0, true)
		"enemy":
			ci.draw_circle(center, radius, Color8(192, 82, 63))
			ci.draw_arc(center, radius, 0.0, TAU, 28, Color8(255, 240, 220), 2.0, true)
			ci.draw_circle(center + Vector2(-radius * 0.32, -radius * 0.12), radius * 0.16, Color8(255, 240, 220))
			ci.draw_circle(center + Vector2(radius * 0.32, -radius * 0.12), radius * 0.16, Color8(255, 240, 220))
			ci.draw_arc(center + Vector2(0.0, radius * 0.42), radius * 0.34, PI * 1.15, PI * 1.85, 12, Color8(255, 240, 220), 1.8, true)
		"boss":
			ci.draw_circle(center, radius * 1.25, Color(1.0, 0.85, 0.45, 0.35))
			var points := PackedVector2Array()
			for index in range(10):
				var angle := -PI * 0.5 + TAU * float(index) / 10.0
				var point_radius := radius if index % 2 == 0 else radius * 0.52
				points.append(center + Vector2(cos(angle), sin(angle)) * point_radius)
			ci.draw_colored_polygon(points, Color8(255, 205, 84))
			var outline := points.duplicate()
			outline.append(points[0])
			ci.draw_polyline(outline, Color8(146, 106, 44), 1.8, true)
		"npc":
			var diamond := PackedVector2Array([
				center + Vector2(0.0, -radius),
				center + Vector2(radius * 0.8, 0.0),
				center + Vector2(0.0, radius),
				center + Vector2(-radius * 0.8, 0.0),
			])
			ci.draw_colored_polygon(diamond, Color8(240, 199, 102))
			var outline := diamond.duplicate()
			outline.append(diamond[0])
			ci.draw_polyline(outline, Color8(255, 248, 230), 2.0, true)
			ci.draw_circle(center, radius * 0.22, Color8(146, 106, 44))
		"chest":
			var rect := Rect2(center - Vector2(radius * 0.95, radius * 0.7), Vector2(radius * 1.9, radius * 1.4))
			ci.draw_rect(rect, Color8(146, 96, 54))
			ci.draw_rect(Rect2(rect.position, Vector2(rect.size.x, rect.size.y * 0.42)), Color8(170, 116, 66))
			ci.draw_rect(rect, Color8(255, 220, 140), false, 1.8)
			ci.draw_rect(Rect2(center - Vector2(radius * 0.16, radius * 0.18), Vector2(radius * 0.32, radius * 0.42)), Color8(255, 217, 122))
