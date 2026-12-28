class_name Minimap
extends Control

## Square-grid minimap (web parity): terrain, fog dimming, unit dots,
## camera viewport frame, event pings. Click/drag moves the camera.

signal camera_move_requested(world_position: Vector2)

const GridMathScript = preload("res://simulation/grid_math.gd")
const UiThemeScript = preload("res://presentation/ui_theme.gd")
const TERRAIN_COLORS := {
	"grass": Color8(110, 150, 84), "dark_grass": Color8(84, 122, 66),
	"path": Color8(214, 186, 130), "water": Color8(92, 156, 186),
	"shallow": Color8(128, 188, 204), "bridge": Color8(170, 132, 84),
	"moss": Color8(104, 140, 84), "sand": Color8(226, 205, 156),
	"rock": Color8(156, 148, 132), "stone": Color8(168, 160, 144),
	"swamp": Color8(110, 138, 92),
}

var mission_state: Variant
var fog: Variant
var view_cell_rect := Rect2()
var pings: Array[Dictionary] = []
var _dragging: bool = false

func setup(state: Variant, fog_of_war: Variant) -> void:
	mission_state = state
	fog = fog_of_war
	custom_minimum_size = Vector2(190, 160)
	mouse_filter = MOUSE_FILTER_STOP
	clip_contents = true
	queue_redraw()

func add_ping(cell: Vector2i, color: Color = Color8(240, 90, 70)) -> void:
	pings.append({"cell": cell, "color": color, "age": 0.0})
	queue_redraw()

func _process(delta: float) -> void:
	if pings.is_empty():
		return
	for i in range(pings.size() - 1, -1, -1):
		pings[i]["age"] = float(pings[i].get("age", 0.0)) + delta
		if float(pings[i]["age"]) > 2.4:
			pings.remove_at(i)
	queue_redraw()

func _cell_size() -> Vector2:
	if mission_state == null or mission_state.width <= 0:
		return Vector2.ONE
	return Vector2(size.x / float(mission_state.width), size.y / float(mission_state.height))

func _draw() -> void:
	var bg_frame := UiThemeScript.panel_style(Color8(34, 46, 36, 245), UiThemeScript.BRASS_DARK, 14, 2, 6, 3)
	bg_frame.content_margin_left = 0.0
	bg_frame.content_margin_right = 0.0
	bg_frame.content_margin_top = 0.0
	bg_frame.content_margin_bottom = 0.0
	draw_style_box(bg_frame, Rect2(Vector2.ZERO, size))
	if mission_state == null:
		return
	var cell_size := _cell_size()
	for y in range(mission_state.height):
		for x in range(mission_state.width):
			var cell := Vector2i(x, y)
			var fog_state: int = fog.state_at(cell) if fog != null else 2
			if fog_state == 0:
				continue
			var color: Color = TERRAIN_COLORS.get(mission_state.terrain_kind_at(cell), TERRAIN_COLORS["grass"])
			if fog_state == 1:
				color = color.darkened(0.55)
			draw_rect(Rect2(Vector2(x, y) * cell_size, cell_size + Vector2(0.6, 0.6)), color, true)
	for unit in mission_state.all_units_sorted():
		if not unit.is_alive():
			continue
		if unit.kind != "hero" and fog != null and not fog.is_visible(unit.cell):
			continue
		var dot_color := Color8(120, 220, 240) if unit.kind == "hero" else (Color8(245, 200, 90) if unit.kind == "npc" else Color8(240, 90, 70))
		var center := (Vector2(unit.cell) + Vector2(0.5, 0.5)) * cell_size
		var dot_radius := 4.2 if unit.kind == "hero" else 3.4
		draw_circle(center, dot_radius, dot_color)
		draw_arc(center, dot_radius, 0.0, TAU, 20, Color8(255, 248, 230), 1.4, true)
	for ping in pings:
		var ping_cell: Vector2i = ping.get("cell", Vector2i.ZERO)
		var center := (Vector2(ping_cell) + Vector2(0.5, 0.5)) * cell_size
		var progress := clampf(float(ping.get("age", 0.0)) / 2.4, 0.0, 1.0)
		var color: Color = ping.get("color", Color.RED)
		color.a = 1.0 - progress
		draw_arc(center, 4.0 + progress * 14.0, 0.0, TAU, 24, color, 2.0)
	if view_cell_rect.size.x > 0.0:
		var frame := Rect2(view_cell_rect.position * cell_size, view_cell_rect.size * cell_size)
		frame = frame.intersection(Rect2(Vector2.ZERO, size))
		if frame.size.x > 2.0 and frame.size.y > 2.0:
			draw_rect(frame, Color8(255, 217, 122), false, 1.8)
	var border := UiThemeScript.panel_style(Color(0, 0, 0, 0), UiThemeScript.BRASS_DARK, 14, 2, 0)
	border.draw_center = false
	draw_style_box(border, Rect2(Vector2.ZERO, size))

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		if mouse.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mouse.pressed
			if mouse.pressed:
				_emit_move(mouse.position)
			accept_event()
	elif event is InputEventMouseMotion and _dragging:
		_emit_move((event as InputEventMouseMotion).position)
		accept_event()

func _emit_move(local_position: Vector2) -> void:
	if mission_state == null:
		return
	var cell_size := _cell_size()
	var cell := Vector2i(clampi(int(local_position.x / cell_size.x), 0, mission_state.width - 1),
		clampi(int(local_position.y / cell_size.y), 0, mission_state.height - 1))
	camera_move_requested.emit(GridMathScript.cell_to_local(cell))
