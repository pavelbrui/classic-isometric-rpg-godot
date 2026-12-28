class_name IsoTerrain
extends Node2D

## Procedural top-down terrain in the pre-rendered spirit of the
## original Allods: square 64px cells. The ground itself is the
## restored pre-iso-wave renderer (885a172 synthetic atlas, removed
## in eea3e67/463c063): per-pixel hash grain dirt/moss tiles on a
## NEAREST TileMapLayer, not flat vector fills. This node only
## overlays what tiles cannot: soft moss/dirt patches crossing
## cells, neighbour-aware shores and road ribbons, animated water
## glints, plank bridges, swamp pools and rocky ground.
##
## Around the playable rectangle lies a dense forest apron several
## cells deep (real tree crowns over forest-floor tiles), so the
## camera never sees empty void at the map edge.

const GridMathScript = preload("res://simulation/grid_math.gd")
const SyntheticAtlasScript = preload("res://presentation/synthetic_atlas.gd")
const APRON_TREES := [
	preload("res://assets/original/trees/oak.png"),
	preload("res://assets/original/trees/pine.png"),
	preload("res://assets/original/trees/willow.png"),
	preload("res://assets/original/trees/pine.png"),
]

const PALETTE := {
	"grass": [Color8(62, 88, 42), Color8(76, 106, 50), Color8(110, 140, 72), Color8(40, 60, 28)],
	"dark_grass": [Color8(46, 68, 34), Color8(58, 84, 42), Color8(84, 112, 56), Color8(30, 46, 24)],
	"path": [Color8(112, 90, 60), Color8(130, 104, 70), Color8(158, 132, 96), Color8(84, 66, 44)],
	"water": [Color8(33, 84, 110), Color8(47, 110, 140), Color8(127, 198, 227), Color8(22, 58, 78)],
	"shallow": [Color8(54, 109, 122), Color8(71, 134, 148), Color8(142, 202, 214), Color8(38, 78, 90)],
	"bridge": [Color8(120, 83, 44), Color8(145, 103, 57), Color8(184, 138, 85), Color8(88, 60, 31)],
	"moss": [Color8(58, 96, 52), Color8(74, 118, 62), Color8(112, 152, 84), Color8(39, 66, 36)],
	"sand": [Color8(178, 152, 102), Color8(196, 170, 120), Color8(222, 198, 150), Color8(146, 122, 78)],
	"rock": [Color8(87, 83, 75), Color8(110, 105, 95), Color8(148, 142, 130), Color8(62, 59, 52)],
	"stone": [Color8(107, 103, 95), Color8(130, 125, 115), Color8(166, 160, 148), Color8(78, 74, 67)],
	"swamp": [Color8(64, 79, 42), Color8(80, 98, 52), Color8(116, 132, 74), Color8(44, 56, 29)],
}

## Forest apron depth in cells beyond the playable rectangle.
const APRON_RING := 9

var mission_state: Variant
var _anim_time: float = 0.0
var _redraw_accum: float = 0.0
var _ground_layer: TileMapLayer
var _has_water: bool = false

func setup(state: Variant) -> void:
	mission_state = state
	z_index = 0
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_build_ground_layer()
	_build_apron_forest()
	queue_redraw()

## Restored 885a172 ground: grainy synthetic-atlas tiles on a
## batched TileMapLayer (NEAREST keeps the pixel grain), covering
## the playable rectangle and the forest-floor apron around it.
func _build_ground_layer() -> void:
	_ground_layer = TileMapLayer.new()
	_ground_layer.name = "GrainGround"
	_ground_layer.tile_set = SyntheticAtlasScript.build_tile_set()
	_ground_layer.z_index = -1
	_ground_layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_ground_layer)
	for y in range(-APRON_RING, mission_state.height + APRON_RING):
		for x in range(-APRON_RING, mission_state.width + APRON_RING):
			var cell := Vector2i(x, y)
			var kind := "forest_floor"
			if x >= 0 and y >= 0 and x < mission_state.width and y < mission_state.height:
				kind = mission_state.terrain_kind_at(cell)
				if kind in ["water", "shallow", "bridge"]:
					_has_water = true
			elif _apron_depth(cell) >= 4:
				kind = "forest_deep"
			_ground_layer.set_cell(cell, 0, Vector2i(SyntheticAtlasScript.tile_index_for_kind(kind, cell), 0))

func _apron_depth(cell: Vector2i) -> int:
	var depth := 0
	if cell.x < 0:
		depth = maxi(depth, -cell.x)
	if cell.y < 0:
		depth = maxi(depth, -cell.y)
	if cell.x >= mission_state.width:
		depth = maxi(depth, cell.x - mission_state.width + 1)
	if cell.y >= mission_state.height:
		depth = maxi(depth, cell.y - mission_state.height + 1)
	return depth

## Dense overlapping crowns beyond the playable rectangle: the
## same project tree sprites as in-map props, NEAREST, darkened
## with depth. Sprites are built once (no per-frame redraw cost)
## in north-to-south order so crowns overlap like a real forest
## edge instead of the old flat fir triangles.
func _build_apron_forest() -> void:
	var forest := Node2D.new()
	forest.name = "ApronForest"
	forest.z_index = -1
	add_child(forest)
	for y in range(-APRON_RING, mission_state.height + APRON_RING):
		for x in range(-APRON_RING, mission_state.width + APRON_RING):
			if x >= 0 and y >= 0 and x < mission_state.width and y < mission_state.height:
				continue
			var depth := _apron_depth(Vector2i(x, y))
			var density := 0.78 if depth <= 2 else (0.62 if depth <= 5 else 0.48)
			if _hash01(x, y, 78) >= density:
				continue
			var tree := Sprite2D.new()
			tree.texture = APRON_TREES[posmod(int(_hash01(x, y, 79) * 100.0), APRON_TREES.size())]
			tree.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			var height := 150.0 + 55.0 * _hash01(x, y, 80)
			tree.scale = Vector2.ONE * (height / maxf(tree.texture.get_height(), 1.0))
			if _hash01(x, y, 81) < 0.5:
				tree.scale.x = -tree.scale.x
			var center := GridMathScript.cell_to_local(Vector2i(x, y))
			tree.position = center + Vector2((_hash01(x, y, 82) - 0.5) * 44.0,
				14.0 + _hash01(x, y, 83) * 30.0 - height * 0.5)
			var shade := clampf(0.82 - float(depth) * 0.055, 0.34, 0.82)
			tree.modulate = Color(shade * 0.92, shade, shade * 0.9)
			forest.add_child(tree)

func _process(delta: float) -> void:
	_anim_time += delta
	_redraw_accum += delta
	if _has_water and _redraw_accum >= 0.35:
		_redraw_accum = 0.0
		queue_redraw()

func _draw() -> void:
	if mission_state == null:
		return
	_draw_ground_patches()
	# Overlay detail only; the grainy ground tiles underneath are
	# the restored synthetic atlas. North rows first.
	for y in range(mission_state.height):
		for x in range(mission_state.width):
			_draw_tile(Vector2i(x, y))

## Large soft moss/dirt/light patches spanning several cells, so
## the ground reads as continuous forest floor masses (reference)
## rather than repeating tiles. Deterministic per 2x2 block.
func _draw_ground_patches() -> void:
	for by in range(0, mission_state.height, 2):
		for bx in range(0, mission_state.width, 2):
			var kind: String = mission_state.terrain_kind_at(Vector2i(bx, by))
			if kind not in ["grass", "dark_grass", "moss", "swamp"]:
				continue
			var roll := _hash01(bx, by, 301)
			var center := GridMathScript.cell_to_local(Vector2i(bx, by)) + Vector2(32, 32) \
				+ Vector2((_hash01(bx, by, 302) - 0.5) * 56.0, (_hash01(bx, by, 303) - 0.5) * 56.0)
			var radius_x := 58.0 + 46.0 * _hash01(bx, by, 304)
			var radius_y := radius_x * (0.62 + 0.3 * _hash01(bx, by, 305))
			if roll < 0.38:
				_ellipse(center, radius_x, radius_y, Color8(88, 68, 44, 42))
			elif roll < 0.72:
				_ellipse(center, radius_x, radius_y, Color8(58, 94, 42, 46))
			elif roll < 0.88:
				_ellipse(center, radius_x * 0.8, radius_y * 0.8, Color8(126, 152, 82, 30))
			else:
				_ellipse(center, radius_x * 0.9, radius_y * 0.9, Color8(30, 46, 26, 44))

func _draw_tile(cell: Vector2i) -> void:
	var kind: String = mission_state.terrain_kind_at(cell)
	var colors: Array = PALETTE.get(kind, PALETTE["grass"])
	var center := GridMathScript.cell_to_local(cell)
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

func _draw_grass_detail(cell: Vector2i, center: Vector2, colors: Array) -> void:
	for i in range(6):
		var px := center.x + (_hash01(cell.x * 7 + i, cell.y, 21) - 0.5) * 52.0
		var py := center.y + (_hash01(cell.x, cell.y * 7 + i, 22) - 0.5) * 52.0
		var blade: Color = colors[2] if i % 2 == 0 else colors[3]
		var lean := (_hash01(cell.x + i, cell.y, 26) - 0.5) * 4.0
		draw_line(Vector2(px, py), Vector2(px + lean, py - 6.5), Color(blade, 0.85), 1.7)
		draw_line(Vector2(px + 3.0, py + 1.0), Vector2(px + 3.0 - lean, py - 4.5), Color(blade.darkened(0.15), 0.7), 1.4)
	if _hash01(cell.x, cell.y, 23) < 0.12:
		var flower := center + Vector2((_hash01(cell.x, cell.y, 24) - 0.5) * 40.0, (_hash01(cell.x, cell.y, 25) - 0.5) * 40.0)
		draw_circle(flower, 2.4, Color8(223, 208, 115))
		draw_circle(flower + Vector2(5, 2), 1.9, Color8(226, 214, 180))
		draw_circle(flower + Vector2(-4, 4), 1.6, Color8(214, 170, 190))

func _draw_path_detail(cell: Vector2i, center: Vector2, colors: Array) -> void:
	# Connect to neighbouring road cells so the road reads as one
	# wide dirt ribbon with soft worn edges, not a chain of tiles.
	for offset in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var neighbour: Vector2i = cell + offset
		if mission_state.grid.is_in_bounds(neighbour) and mission_state.terrain_kind_at(neighbour) in ["path", "bridge"]:
			var toward := GridMathScript.cell_to_local(neighbour)
			draw_line(center, toward, Color(colors[3], 0.30), 40.0)
			draw_line(center, toward, Color(colors[0], 0.30), 34.0)
			draw_line(center, toward, Color(colors[1], 0.22), 26.0)
			draw_line(center, toward, Color(colors[2], 0.30), 13.0)
	# Wheel ruts along the ribbon direction.
	var horizontal := _is_road(cell + Vector2i(1, 0)) or _is_road(cell + Vector2i(-1, 0))
	var vertical := _is_road(cell + Vector2i(0, 1)) or _is_road(cell + Vector2i(0, -1))
	if horizontal and not vertical:
		draw_line(center + Vector2(-32, -7), center + Vector2(32, -7), Color(colors[3], 0.35), 2.6)
		draw_line(center + Vector2(-32, 7), center + Vector2(32, 7), Color(colors[3], 0.35), 2.6)
	elif vertical and not horizontal:
		draw_line(center + Vector2(-7, -32), center + Vector2(-7, 32), Color(colors[3], 0.35), 2.6)
		draw_line(center + Vector2(7, -32), center + Vector2(7, 32), Color(colors[3], 0.35), 2.6)
	for i in range(6):
		var pebble := center + Vector2((_hash01(cell.x * 3 + i, cell.y, 31) - 0.5) * 50.0, (_hash01(cell.x, cell.y * 3 + i, 32) - 0.5) * 50.0)
		draw_circle(pebble, 2.2, Color(colors[3], 0.7))
		draw_circle(pebble + Vector2(-0.8, -0.8), 1.0, Color(colors[2], 0.8))

func _is_bridge(cell: Vector2i) -> bool:
	return mission_state.grid.is_in_bounds(cell) and mission_state.terrain_kind_at(cell) == "bridge"

func _is_road(cell: Vector2i) -> bool:
	return mission_state.grid.is_in_bounds(cell) and mission_state.terrain_kind_at(cell) in ["path", "bridge"]

func _draw_water_detail(cell: Vector2i, center: Vector2, colors: Array, kind: String) -> void:
	# Depth shading: broad faint washes drifting off-centre so the
	# surface does not polka-dot cell by cell.
	var wash := center + Vector2((_hash01(cell.x, cell.y, 46) - 0.5) * 36.0, (_hash01(cell.x, cell.y, 47) - 0.5) * 36.0)
	_ellipse(wash, 30.0, 24.0, Color(colors[3], 0.16))
	_ellipse(wash + Vector2(-9, -8), 18.0, 13.0, Color(colors[2], 0.10))
	# Sandy shore where water meets land, along the square edge.
	var square := GridMathScript.cell_square(cell, 0.0)
	var orthogonals := [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
	for i in range(4):
		var neighbour: Vector2i = cell + orthogonals[i]
		var neighbour_kind := "grass"
		if mission_state.grid.is_in_bounds(neighbour):
			neighbour_kind = mission_state.terrain_kind_at(neighbour)
		if neighbour_kind not in ["water", "shallow", "bridge"]:
			var a: Vector2 = square[i]
			var b: Vector2 = square[(i + 1) % 4]
			draw_line(a.lerp(center, 0.05), b.lerp(center, 0.05), Color8(196, 170, 120, 215), 6.0)
			draw_line(a.lerp(center, 0.20), b.lerp(center, 0.20), Color8(222, 204, 158, 150), 3.0)
			# Foam flecks lapping the bank.
			for f in range(3):
				var foam := a.lerp(b, 0.2 + 0.3 * float(f)).lerp(center, 0.30)
				draw_line(foam + Vector2(-4, 0), foam + Vector2(4, 0), Color(1, 1, 1, 0.35), 1.8)
	# Animated glints drifting on the surface.
	var phase := int(_anim_time * 2.0) + cell.x + cell.y
	for i in range(4):
		var gx := center.x + (_hash01(cell.x * 5 + i, cell.y + phase % 3, 41) - 0.5) * 46.0
		var gy := center.y + (_hash01(cell.x, cell.y * 5 + i, 42) - 0.5) * 46.0
		var length := 7.0 + 10.0 * _hash01(cell.x + i, cell.y, 43)
		draw_line(Vector2(gx - length * 0.5, gy), Vector2(gx + length * 0.5, gy), Color(colors[2], 0.55 if kind == "water" else 0.4), 2.0)
	if kind == "shallow":
		for i in range(4):
			var stone := center + Vector2((_hash01(cell.x + i, cell.y, 44) - 0.5) * 44.0, (_hash01(cell.x, cell.y + i, 45) - 0.5) * 44.0)
			_ellipse(stone, 4.2, 3.0, Color8(130, 125, 110, 185))
			_ellipse(stone + Vector2(-1, -1), 2.2, 1.5, Color8(166, 160, 144, 200))

func _draw_bridge_detail(cell: Vector2i, center: Vector2, colors: Array) -> void:
	# Water shows at both banks; planks run across the walking
	# direction (from the road neighbours), rails along it.
	var horizontal := _is_road(cell + Vector2i(1, 0)) or _is_road(cell + Vector2i(-1, 0))
	# Timber deck narrower than the cell, water at both banks;
	# adjacent bridge cells merge into one wide deck, rails only
	# on the outer edges.
	var deck_top := -32.0 if _is_bridge(cell + Vector2i(0, -1)) else -22.0
	var deck_bottom := 32.0 if _is_bridge(cell + Vector2i(0, 1)) else 22.0
	var deck_left := -32.0 if _is_bridge(cell + Vector2i(-1, 0)) else -22.0
	var deck_right := 32.0 if _is_bridge(cell + Vector2i(1, 0)) else 22.0
	if horizontal:
		draw_rect(Rect2(center + Vector2(-33, deck_top), Vector2(66, deck_bottom - deck_top)), colors[0])
		for i in range(-3, 4):
			var px := center.x + float(i) * 9.0
			draw_line(Vector2(px, center.y + deck_top), Vector2(px, center.y + deck_bottom), Color(colors[1], 0.95), 7.0)
			draw_line(Vector2(px - 3.5, center.y + deck_top), Vector2(px - 3.5, center.y + deck_bottom), Color(colors[3], 0.8), 1.8)
		if not _is_bridge(cell + Vector2i(0, -1)):
			draw_line(center + Vector2(-32, deck_top + 1.0), center + Vector2(32, deck_top + 1.0), Color(colors[3], 0.9), 3.4)
		if not _is_bridge(cell + Vector2i(0, 1)):
			draw_line(center + Vector2(-32, deck_bottom - 1.0), center + Vector2(32, deck_bottom - 1.0), Color(colors[3], 0.9), 3.4)
	else:
		draw_rect(Rect2(center + Vector2(deck_left, -33), Vector2(deck_right - deck_left, 66)), colors[0])
		for i in range(-3, 4):
			var py := center.y + float(i) * 9.0
			draw_line(Vector2(center.x + deck_left, py), Vector2(center.x + deck_right, py), Color(colors[1], 0.95), 7.0)
			draw_line(Vector2(center.x + deck_left, py - 3.5), Vector2(center.x + deck_right, py - 3.5), Color(colors[3], 0.8), 1.8)
		if not _is_bridge(cell + Vector2i(-1, 0)):
			draw_line(center + Vector2(deck_left + 1.0, -32), center + Vector2(deck_left + 1.0, 32), Color(colors[3], 0.9), 3.4)
		if not _is_bridge(cell + Vector2i(1, 0)):
			draw_line(center + Vector2(deck_right - 1.0, -32), center + Vector2(deck_right - 1.0, 32), Color(colors[3], 0.9), 3.4)
	for post in [Vector2(-24, -24), Vector2(24, -24), Vector2(-24, 24), Vector2(24, 24)]:
		draw_circle(center + post, 3.4, colors[3])
		draw_circle(center + post + Vector2(-1, -1), 1.6, colors[2])

func _draw_rock_detail(cell: Vector2i, center: Vector2, colors: Array) -> void:
	# Broken stone slabs with lit top faces and dark cracks.
	for i in range(3):
		var slab := center + Vector2((_hash01(cell.x * 3 + i, cell.y, 51) - 0.5) * 34.0,
			(_hash01(cell.x, cell.y * 3 + i, 52) - 0.5) * 34.0)
		var w := 13.0 + 9.0 * _hash01(cell.x + i, cell.y, 53)
		var h := 9.0 + 7.0 * _hash01(cell.x, cell.y + i, 54)
		draw_colored_polygon(PackedVector2Array([
			slab + Vector2(-w, h * 0.4), slab + Vector2(-w * 0.5, -h),
			slab + Vector2(w * 0.6, -h * 0.8), slab + Vector2(w, h * 0.5),
			slab + Vector2(0, h)]), colors[1])
		draw_colored_polygon(PackedVector2Array([
			slab + Vector2(-w * 0.5, -h), slab + Vector2(w * 0.6, -h * 0.8),
			slab + Vector2(w * 0.2, -h * 0.1), slab + Vector2(-w * 0.3, 0)]), Color(colors[2], 0.85))
		draw_line(slab + Vector2(-w * 0.4, -h * 0.2), slab + Vector2(w * 0.3, h * 0.5), Color(colors[3], 0.8), 1.8)
	for i in range(4):
		var pebble := center + Vector2((_hash01(cell.x + i, cell.y, 55) - 0.5) * 50.0, (_hash01(cell.x, cell.y + i, 56) - 0.5) * 50.0)
		draw_circle(pebble, 2.4, Color(colors[2], 0.65))

func _draw_sand_detail(cell: Vector2i, center: Vector2, colors: Array) -> void:
	# Wind ripples across the sand.
	for i in range(4):
		var ripple_y := center.y - 21.0 + float(i) * 14.0 + (_hash01(cell.x, cell.y + i, 63) - 0.5) * 6.0
		var ripple_x := center.x + (_hash01(cell.x + i, cell.y, 64) - 0.5) * 18.0
		draw_arc(Vector2(ripple_x, ripple_y), 15.0, PI * 1.08, PI * 1.92, 14, Color(colors[3], 0.45), 2.0)
	for i in range(6):
		var grain := center + Vector2((_hash01(cell.x * 3 + i, cell.y, 61) - 0.5) * 52.0, (_hash01(cell.x, cell.y * 3 + i, 62) - 0.5) * 52.0)
		draw_circle(grain, 1.7, Color(colors[3], 0.55))

func _draw_swamp_detail(cell: Vector2i, center: Vector2, colors: Array) -> void:
	# Stagnant pools with scum rims and reed clumps.
	var pool := center + Vector2((_hash01(cell.x, cell.y, 71) - 0.5) * 26.0, (_hash01(cell.x, cell.y, 72) - 0.5) * 26.0)
	_ellipse(pool, 17.0, 12.0, Color8(116, 132, 74, 150))
	_ellipse(pool, 14.0, 9.5, Color8(46, 84, 78, 215))
	_ellipse(pool + Vector2(-4, -3), 7.0, 4.0, Color8(90, 140, 128, 160))
	var pool2 := center + Vector2((_hash01(cell.x, cell.y, 75) - 0.5) * 38.0, (_hash01(cell.x, cell.y, 76) - 0.5) * 38.0)
	_ellipse(pool2, 9.0, 6.5, Color8(54, 96, 86, 190))
	for i in range(6):
		var reed := center + Vector2((_hash01(cell.x * 3 + i, cell.y, 73) - 0.5) * 50.0, (_hash01(cell.x, cell.y * 3 + i, 74) - 0.5) * 50.0)
		var lean := (_hash01(cell.x + i, cell.y, 77) - 0.5) * 5.0
		draw_line(reed, reed + Vector2(lean, -12), Color(colors[2], 0.9), 1.9)
		draw_circle(reed + Vector2(lean, -13), 2.0, Color8(120, 92, 52))

func _ellipse(center: Vector2, radius_x: float, radius_y: float, color: Color) -> void:
	var points := PackedVector2Array()
	for index in range(24):
		var angle := TAU * float(index) / 24.0
		points.append(center + Vector2(cos(angle) * radius_x, sin(angle) * radius_y))
	draw_colored_polygon(points, color)

static func _hash01(x: int, y: int, seed_value: int) -> float:
	var value := x * 374761393 + y * 668265263 + seed_value * 1442695041
	value = (value ^ (value >> 13)) * 1274126177
	value = absi(value ^ (value >> 16))
	return float(value % 10000) / 10000.0
