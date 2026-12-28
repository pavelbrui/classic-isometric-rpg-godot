class_name IsoTerrain
extends Node2D

## Procedural isometric terrain (web AllodisWorld parity: 64x32 diamonds,
## forest palette, neighbour-aware shores/roads, animated water). Replaces
## the old square TileMapLayer of flat noise tiles. All art is drawn from
## code; no external assets.

const GridMathScript = preload("res://simulation/grid_math.gd")

const PALETTE := {
	"grass": [Color8(74, 105, 45), Color8(91, 127, 54), Color8(135, 171, 82), Color8(46, 69, 25)],
	"dark_grass": [Color8(52, 79, 33), Color8(66, 99, 40), Color8(98, 133, 58), Color8(33, 52, 20)],
	"path": [Color8(125, 98, 62), Color8(147, 116, 75), Color8(182, 151, 108), Color8(94, 72, 44)],
	"water": [Color8(33, 84, 110), Color8(47, 110, 140), Color8(127, 198, 227), Color8(22, 58, 78)],
	"shallow": [Color8(54, 109, 122), Color8(71, 134, 148), Color8(142, 202, 214), Color8(38, 78, 90)],
	"bridge": [Color8(120, 83, 44), Color8(145, 103, 57), Color8(184, 138, 85), Color8(88, 60, 31)],
	"moss": [Color8(58, 96, 52), Color8(74, 118, 62), Color8(112, 152, 84), Color8(39, 66, 36)],
	"sand": [Color8(178, 152, 102), Color8(196, 170, 120), Color8(222, 198, 150), Color8(146, 122, 78)],
	"rock": [Color8(87, 83, 75), Color8(110, 105, 95), Color8(148, 142, 130), Color8(62, 59, 52)],
	"stone": [Color8(107, 103, 95), Color8(130, 125, 115), Color8(166, 160, 148), Color8(78, 74, 67)],
	"swamp": [Color8(64, 79, 42), Color8(80, 98, 52), Color8(116, 132, 74), Color8(44, 56, 29)],
}

var mission_state: Variant
var _anim_time: float = 0.0
var _redraw_accum: float = 0.0

func setup(state: Variant) -> void:
	mission_state = state
	z_index = 0
	queue_redraw()

func _process(delta: float) -> void:
	_anim_time += delta
	_redraw_accum += delta
	if _redraw_accum >= 0.35:
		_redraw_accum = 0.0
		queue_redraw()

func _draw() -> void:
	if mission_state == null:
		return
	_draw_apron()
	# Painter order: back (small x+y) first.
	for diagonal in range(mission_state.width + mission_state.height - 1):
		for x in range(maxi(0, diagonal - mission_state.height + 1), mini(mission_state.width, diagonal + 1)):
			_draw_tile(Vector2i(x, diagonal - x))

func _draw_apron() -> void:
	# Dark forest floor beyond the playable diamond so the camera never sees
	# the grey void that made the old maps look unfinished.
	var ring := 6
	for y in range(-ring, mission_state.height + ring):
		for x in range(-ring, mission_state.width + ring):
			if x >= 0 and y >= 0 and x < mission_state.width and y < mission_state.height:
				continue
			var cell := Vector2i(x, y)
			var shade := 0.75 + 0.25 * _hash01(x, y, 77)
			var base := Color8(28, 44, 26).lerp(Color8(40, 60, 34), shade)
			draw_colored_polygon(GridMathScript.cell_diamond(cell, -0.5), base)
			if _hash01(x, y, 78) < 0.42:
				var center := GridMathScript.cell_to_local(cell)
				var tree_color := Color8(22, 40, 24, 220)
				var tree_h := 34.0 + 22.0 * _hash01(x, y, 79)
				draw_colored_polygon(PackedVector2Array([center + Vector2(-13, 2), center + Vector2(0, -tree_h), center + Vector2(13, 2)]), tree_color)
				draw_colored_polygon(PackedVector2Array([center + Vector2(-9, -tree_h * 0.45), center + Vector2(0, -tree_h * 1.15), center + Vector2(9, -tree_h * 0.45)]), tree_color.lightened(0.06))

func _draw_tile(cell: Vector2i) -> void:
	var kind: String = mission_state.terrain_kind_at(cell)
	if kind == "grass" and sin(float(cell.x) * 0.32 + 1.7) * cos(float(cell.y) * 0.29 - 0.6) > 0.30:
		kind = "dark_grass"
	var colors: Array = PALETTE.get(kind, PALETTE["grass"])
	var variant := _hash01(cell.x, cell.y, 11)
	var base: Color = colors[0].lerp(colors[1], 0.25 + variant * 0.5)
	var center := GridMathScript.cell_to_local(cell)
	draw_colored_polygon(GridMathScript.cell_diamond(cell, -0.5), base)
	# Soft inner light patch, offset deterministically (painterly, no grid).
	var patch_offset := Vector2((_hash01(cell.x, cell.y, 12) - 0.5) * 18.0, (_hash01(cell.x, cell.y, 13) - 0.5) * 7.0)
	var patch := PackedVector2Array()
	for point in GridMathScript.cell_diamond(cell, 13.0):
		patch.append(point + patch_offset)
	draw_colored_polygon(patch, Color(colors[1], 0.22))
	match kind:
		"grass", "dark_grass", "moss":
			_draw_grass_detail(cell, center, colors)
		"path":
			_draw_path_detail(cell, center, colors)
		"water", "shallow":
			_draw_water_detail(cell, center, colors, kind)
		"bridge":
			_draw_bridge_detail(cell, center, colors)
		"rock", "stone":
			_draw_rock_detail(cell, center, colors)
		"sand":
			_draw_sand_detail(cell, center, colors)
		"swamp":
			_draw_swamp_detail(cell, center, colors)
	# Faint diamond edge keeps cells readable without a hard grid.
	var edge := GridMathScript.cell_diamond(cell, 0.0)
	edge.append(edge[0])
	draw_polyline(edge, Color(0, 0, 0, 0.035), 1.0)

func _draw_grass_detail(cell: Vector2i, center: Vector2, colors: Array) -> void:
	for i in range(5):
		var px := center.x + (_hash01(cell.x * 7 + i, cell.y, 21) - 0.5) * 40.0
		var py := center.y + (_hash01(cell.x, cell.y * 7 + i, 22) - 0.5) * 16.0
		var blade: Color = colors[2] if i % 2 == 0 else colors[3]
		draw_line(Vector2(px, py), Vector2(px + 1.5, py - 3.5), Color(blade, 0.8), 1.4)
	if _hash01(cell.x, cell.y, 23) < 0.10:
		var flower := center + Vector2((_hash01(cell.x, cell.y, 24) - 0.5) * 30.0, (_hash01(cell.x, cell.y, 25) - 0.5) * 12.0)
		draw_circle(flower, 1.8, Color8(223, 208, 115))
		draw_circle(flower + Vector2(3, 1), 1.4, Color8(226, 214, 180))

func _draw_path_detail(cell: Vector2i, center: Vector2, colors: Array) -> void:
	# Connect to neighbouring road cells so the road reads as one ribbon.
	for offset in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var neighbour: Vector2i = cell + offset
		if mission_state.grid.is_in_bounds(neighbour) and mission_state.terrain_kind_at(neighbour) in ["path", "bridge"]:
			var toward := GridMathScript.cell_to_local(neighbour)
			draw_line(center, toward, Color(colors[1], 0.55), 11.0)
			draw_line(center, toward, Color(colors[2], 0.25), 5.0)
	for i in range(4):
		var pebble := center + Vector2((_hash01(cell.x * 3 + i, cell.y, 31) - 0.5) * 38.0, (_hash01(cell.x, cell.y * 3 + i, 32) - 0.5) * 15.0)
		draw_circle(pebble, 1.6, Color(colors[3], 0.7))

func _draw_water_detail(cell: Vector2i, center: Vector2, colors: Array, kind: String) -> void:
	# Sandy shore where water meets land.
	var diamond := GridMathScript.cell_diamond(cell, 0.0)
	var neighbours := [Vector2i(1, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(-1, -1)]
	# Edge i (N-E, E-S, S-W, W-N) borders the diagonal neighbour across it;
	# the orthogonal neighbours decide the shore line visually.
	var orthogonals := [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
	for i in range(4):
		var neighbour: Vector2i = cell + orthogonals[i]
		var neighbour_kind := "grass"
		if mission_state.grid.is_in_bounds(neighbour):
			neighbour_kind = mission_state.terrain_kind_at(neighbour)
		if neighbour_kind not in ["water", "shallow", "bridge"]:
			var a: Vector2 = diamond[i]
			var b: Vector2 = diamond[(i + 1) % 4]
			draw_line(a.lerp(center, 0.16), b.lerp(center, 0.16), Color8(196, 170, 120, 200), 3.0)
	# Animated glints.
	var phase := int(_anim_time * 2.0) + cell.x + cell.y
	for i in range(3):
		var gx := center.x + (_hash01(cell.x * 5 + i, cell.y + phase % 3, 41) - 0.5) * 36.0
		var gy := center.y + (_hash01(cell.x, cell.y * 5 + i, 42) - 0.5) * 13.0
		var length := 5.0 + 6.0 * _hash01(cell.x + i, cell.y, 43)
		draw_line(Vector2(gx - length * 0.5, gy), Vector2(gx + length * 0.5, gy), Color(colors[2], 0.55 if kind == "water" else 0.4), 1.6)
	if kind == "shallow":
		for i in range(3):
			var stone := center + Vector2((_hash01(cell.x + i, cell.y, 44) - 0.5) * 34.0, (_hash01(cell.x, cell.y + i, 45) - 0.5) * 12.0)
			draw_circle(stone, 2.4, Color8(130, 125, 110, 180))

func _draw_bridge_detail(cell: Vector2i, center: Vector2, colors: Array) -> void:
	# Planks across the diamond + two rails along the walking direction.
	for i in range(-2, 3):
		var offset := Vector2(float(i) * 10.0, float(i) * 5.0)
		draw_line(center + offset + Vector2(-11, 5.5), center + offset + Vector2(11, -5.5), Color(colors[3], 0.65), 2.2)
	draw_line(center + Vector2(-30, -1), center + Vector2(30, 1), Color(colors[3], 0.55), 2.0)

func _draw_rock_detail(cell: Vector2i, center: Vector2, colors: Array) -> void:
	for i in range(3):
		var crack := center + Vector2((_hash01(cell.x + i, cell.y, 51) - 0.5) * 34.0, (_hash01(cell.x, cell.y + i, 52) - 0.5) * 12.0)
		draw_line(crack, crack + Vector2(7, 3), Color(colors[3], 0.75), 1.5)
		draw_circle(crack + Vector2(-6, -2), 2.0, Color(colors[2], 0.6))

func _draw_sand_detail(cell: Vector2i, center: Vector2, colors: Array) -> void:
	for i in range(4):
		var grain := center + Vector2((_hash01(cell.x * 3 + i, cell.y, 61) - 0.5) * 38.0, (_hash01(cell.x, cell.y * 3 + i, 62) - 0.5) * 14.0)
		draw_circle(grain, 1.3, Color(colors[3], 0.55))

func _draw_swamp_detail(cell: Vector2i, center: Vector2, colors: Array) -> void:
	var pool := center + Vector2((_hash01(cell.x, cell.y, 71) - 0.5) * 20.0, (_hash01(cell.x, cell.y, 72) - 0.5) * 8.0)
	draw_circle(pool, 7.0, Color8(46, 84, 78, 190))
	draw_circle(pool + Vector2(9, 3), 4.5, Color8(54, 96, 86, 170))
	for i in range(3):
		var reed := center + Vector2((_hash01(cell.x + i, cell.y, 73) - 0.5) * 36.0, (_hash01(cell.x, cell.y + i, 74) - 0.5) * 12.0)
		draw_line(reed, reed + Vector2(1, -7), Color(colors[2], 0.85), 1.6)

static func _hash01(x: int, y: int, seed_value: int) -> float:
	var value := x * 374761393 + y * 668265263 + seed_value * 1442695041
	value = (value ^ (value >> 13)) * 1274126177
	value = absi(value ^ (value >> 16))
	return float(value % 10000) / 10000.0
