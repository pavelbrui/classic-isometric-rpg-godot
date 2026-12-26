class_name SyntheticAtlas
extends RefCounted

const TILE_SIZE := Vector2i(64, 32)
const TILE_COUNT := 6
const VISUAL_VARIANTS := 4

static func build_tile_set() -> TileSet:
	var image := Image.create(TILE_SIZE.x * TILE_COUNT * VISUAL_VARIANTS, TILE_SIZE.y, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.0, 0.0, 0.0, 0.0))
	for tile_id in range(TILE_COUNT * VISUAL_VARIANTS):
		_draw_tile(image, tile_id)

	var atlas_source := TileSetAtlasSource.new()
	atlas_source.texture = ImageTexture.create_from_image(image)
	atlas_source.texture_region_size = TILE_SIZE
	for tile_id in range(TILE_COUNT * VISUAL_VARIANTS):
		atlas_source.create_tile(Vector2i(tile_id, 0))

	var tile_set := TileSet.new()
	tile_set.tile_size = TILE_SIZE
	tile_set.tile_shape = TileSet.TILE_SHAPE_ISOMETRIC
	tile_set.tile_layout = TileSet.TILE_LAYOUT_DIAMOND_RIGHT
	tile_set.add_source(atlas_source, 0)
	return tile_set

static func _draw_tile(image: Image, tile_id: int) -> void:
	var terrain_id := tile_id % TILE_COUNT
	var variant := tile_id / TILE_COUNT
	for y in range(TILE_SIZE.y):
		for x in range(TILE_SIZE.x):
			var color := _surface_pixel(terrain_id, x, y, variant)
			if color.a > 0.0:
				image.set_pixel(tile_id * TILE_SIZE.x + x, y, color)
	_draw_surface_marks(image, terrain_id, variant, tile_id)
	_draw_diamond_rim(image, terrain_id, variant, tile_id)

static func _surface_pixel(terrain_id: int, x: int, y: int, variant: int) -> Color:
	var diamond := absf((float(x) + 0.5 - 32.0) / 32.0) + absf((float(y) + 0.5 - 16.0) / 16.0)
	if diamond > 1.0:
		return Color(0.0, 0.0, 0.0, 0.0)

	var base: Color
	match terrain_id:
		0:
			base = Color8(67, 112, 61)
		1:
			base = Color8(126, 91, 56)
		2:
			base = Color8(42, 104, 137)
		3:
			base = Color8(45, 91, 55)
		4:
			base = Color8(91, 99, 82)
		5:
			base = Color8(54, 91, 54)

	# Two low-frequency integer fields create hand-painted mottling without a grid.
	var broad := _hash(x / 5, y / 4, variant + terrain_id * 17)
	var fine := _hash(x, y, variant * 31 + terrain_id * 7)
	var shade := float((broad % 13) - 6) * 0.012 + float((fine % 7) - 3) * 0.006
	shade += (0.5 - diamond) * 0.055
	if y > 20:
		shade -= float(y - 20) * 0.006
	if diamond > 0.88:
		shade -= (diamond - 0.88) * 0.32
	return Color(clampf(base.r + shade, 0.0, 1.0), clampf(base.g + shade, 0.0, 1.0), clampf(base.b + shade, 0.0, 1.0), 1.0)

static func _draw_surface_marks(image: Image, terrain_id: int, variant: int, tile_id: int) -> void:
	match terrain_id:
		0:
			# Meadow: scattered grass blades, seed heads, tiny flowers and soft worn patches.
			_blob(image, tile_id, 12 + variant * 3, 11, 7, 3, Color8(76, 119, 61), 17 + variant)
			_blob(image, tile_id, 43 - variant * 2, 20, 8, 3, Color8(56, 101, 57), 29 + variant)
			_grass_cluster(image, tile_id, 9 + variant, 18, Color8(39, 84, 45), Color8(112, 145, 72))
			_grass_cluster(image, tile_id, 27 - variant, 9, Color8(45, 91, 46), Color8(126, 153, 77))
			_grass_cluster(image, tile_id, 47, 13 + variant, Color8(42, 88, 44), Color8(111, 143, 68))
			_flower(image, tile_id, 18 + variant * 2, 19, Color8(218, 190, 96))
			_flower(image, tile_id, 39 - variant, 10, Color8(205, 180, 111))
		1:
			# Earth path: irregular exposed soil, roots and sparse stones rather than paving.
			_blob(image, tile_id, 13, 11 + variant, 10, 4, Color8(145, 101, 61), 41)
			_blob(image, tile_id, 31 + variant, 17, 13, 5, Color8(139, 94, 57), 53)
			_blob(image, tile_id, 46, 10, 6, 3, Color8(151, 108, 65), 67)
			_root(image, tile_id, 8, 22, 18, Color8(93, 62, 42))
			_root(image, tile_id, 35, 8 + variant, 15, Color8(101, 65, 42))
			_pebble(image, tile_id, 22 + variant, 12, Color8(173, 125, 77))
			_pebble(image, tile_id, 52 - variant, 22, Color8(91, 66, 46))
		2:
			# Water: deep-to-shallow tonal bands with broken reflected sky glints and reeds.
			_blob(image, tile_id, 12, 19, 11, 3, Color8(35, 92, 127), 73)
			_blob(image, tile_id, 43, 9 + variant, 10, 3, Color8(51, 119, 146), 79)
			_water_glint(image, tile_id, 8 + variant, 14, 14, Color8(119, 188, 194))
			_water_glint(image, tile_id, 27, 8 + variant, 11, Color8(151, 204, 199))
			_water_glint(image, tile_id, 38 - variant, 21, 17, Color8(87, 165, 181))
			_reed(image, tile_id, 20 + variant, 25, Color8(45, 103, 91))
			_put(image, tile_id, 24 + variant, 10, Color8(207, 222, 184))
			_put(image, tile_id, 49 - variant, 14, Color8(193, 216, 188))
		3:
			# Moss: velvety islands, damp dark hollows, lichen and a few half-buried stones.
			_blob(image, tile_id, 13, 12, 10, 4, Color8(65, 119, 65), 89)
			_blob(image, tile_id, 30 + variant, 8, 9, 3, Color8(73, 126, 67), 97)
			_blob(image, tile_id, 44, 18, 12, 5, Color8(53, 105, 59), 103)
			_grass_cluster(image, tile_id, 12, 23, Color8(30, 69, 41), Color8(114, 151, 78))
			_grass_cluster(image, tile_id, 48, 11, Color8(29, 67, 39), Color8(118, 153, 77))
			_pebble(image, tile_id, 28 + variant, 20, Color8(138, 133, 99))
			_put(image, tile_id, 31 + variant, 20, Color8(178, 163, 111))
		4:
			# Natural stony ground: irregular slabs, hairline cracks, grit and lichen, no grid.
			_blob(image, tile_id, 14, 11, 11, 5, Color8(108, 119, 99), 113)
			_blob(image, tile_id, 32 + variant, 9, 10, 5, Color8(99, 110, 94), 127)
			_blob(image, tile_id, 43, 20, 13, 5, Color8(103, 112, 91), 139)
			_crack(image, tile_id, 21, 16, 7, Color8(62, 74, 66))
			_crack(image, tile_id, 46, 14, 6, Color8(67, 77, 65))
			_pebble(image, tile_id, 9, 23, Color8(169, 160, 119))
			_put(image, tile_id, 12, 22, Color8(126, 132, 99))
		5:
			# Woodland floor: leaf litter, roots, moss cushions and sparse shafts of green.
			_blob(image, tile_id, 13, 12, 13, 4, Color8(62, 102, 56), 151)
			_blob(image, tile_id, 39, 16 + variant, 14, 5, Color8(48, 84, 51), 163)
			_root(image, tile_id, 9, 8 + variant, 20, Color8(76, 58, 39))
			_root(image, tile_id, 35, 24, 17, Color8(67, 52, 37))
			_leaf(image, tile_id, 25 + variant, 18, Color8(133, 111, 63))
			_leaf(image, tile_id, 46 - variant, 10, Color8(113, 101, 59))
			_grass_cluster(image, tile_id, 14, 22, Color8(27, 63, 37), Color8(96, 132, 67))
			_grass_cluster(image, tile_id, 51, 23, Color8(27, 62, 36), Color8(91, 126, 65))

static func _draw_diamond_rim(image: Image, terrain_id: int, variant: int, tile_id: int) -> void:
	var rim := Color8(35, 61, 40) if terrain_id == 0 or terrain_id == 5 else Color8(37, 56, 56)
	for x in range(4, 60):
		for y in range(32):
			var diamond := absf((float(x) + 0.5 - 32.0) / 32.0) + absf((float(y) + 0.5 - 16.0) / 16.0)
			if diamond > 0.955 and diamond <= 0.99 and _hash(x, y, variant + terrain_id * 19) % 3 == 0:
				_put(image, tile_id, x, y, rim.darkened(0.1))

static func _blob(image: Image, tile_id: int, cx: int, cy: int, rx: int, ry: int, color: Color, seed: int) -> void:
	for y in range(cy - ry, cy + ry + 1):
		for x in range(cx - rx, cx + rx + 1):
			var nx := float(x - cx) / float(maxi(rx, 1))
			var ny := float(y - cy) / float(maxi(ry, 1))
			var edge := nx * nx + ny * ny
			if edge < 1.0 and _hash(x, y, seed) % 7 < 6:
				var tone := color.lightened(0.08) if _hash(x, y, seed + 9) % 5 == 0 else color
				_put(image, tile_id, x, y, tone)

static func _grass_cluster(image: Image, tile_id: int, x: int, y: int, dark: Color, light: Color) -> void:
	for i in range(3):
		var ox := i * 2
		_put(image, tile_id, x + ox, y, dark)
		_put(image, tile_id, x + ox + 1, y - 2 - (i % 2), light)
		if i != 1:
			_put(image, tile_id, x + ox + 2, y - 1, dark)

static func _flower(image: Image, tile_id: int, x: int, y: int, color: Color) -> void:
	_put(image, tile_id, x, y, Color8(54, 91, 47))
	_put(image, tile_id, x + 1, y - 1, color)
	_put(image, tile_id, x + 2, y, color.lightened(0.12))
	_put(image, tile_id, x + 1, y + 1, color.darkened(0.12))

static func _root(image: Image, tile_id: int, x: int, y: int, length: int, color: Color) -> void:
	for i in range(length):
		var yy := y + int(round(sin(float(i) * 0.65)))
		_put(image, tile_id, x + i, yy, color)
		if i % 5 == 1:
			_put(image, tile_id, x + i, yy - 1, color.lightened(0.12))

static func _water_glint(image: Image, tile_id: int, x: int, y: int, length: int, color: Color) -> void:
	for i in range(length):
		if i % 5 != 4:
			_put(image, tile_id, x + i, y + int(i / 7), color)

static func _reed(image: Image, tile_id: int, x: int, y: int, color: Color) -> void:
	_put(image, tile_id, x, y, color.darkened(0.15))
	_put(image, tile_id, x + 1, y - 2, color)
	_put(image, tile_id, x + 2, y - 4, color.lightened(0.12))
	_put(image, tile_id, x + 1, y - 5, color.darkened(0.12))

static func _crack(image: Image, tile_id: int, x: int, y: int, length: int, color: Color) -> void:
	for i in range(length):
		_put(image, tile_id, x + i, y + int(i / 3), color)
		if i == 2 or i == 5:
			_put(image, tile_id, x + i, y + int(i / 3) + 1, color.darkened(0.15))

static func _pebble(image: Image, tile_id: int, x: int, y: int, color: Color) -> void:
	_put(image, tile_id, x, y, color.darkened(0.2))
	_put(image, tile_id, x + 1, y, color)
	_put(image, tile_id, x + 2, y, color.lightened(0.1))
	_put(image, tile_id, x + 1, y - 1, color.lightened(0.18))

static func _leaf(image: Image, tile_id: int, x: int, y: int, color: Color) -> void:
	_put(image, tile_id, x, y, color.darkened(0.18))
	_put(image, tile_id, x + 1, y - 1, color)
	_put(image, tile_id, x + 2, y, color.lightened(0.08))

static func _put(image: Image, tile_id: int, x: int, y: int, color: Color) -> void:
	if x < 0 or y < 0 or x >= TILE_SIZE.x or y >= TILE_SIZE.y:
		return
	var diamond := absf((float(x) + 0.5 - 32.0) / 32.0) + absf((float(y) + 0.5 - 16.0) / 16.0)
	if diamond <= 0.99:
		image.set_pixel(tile_id * TILE_SIZE.x + x, y, color)

static func _hash(x: int, y: int, seed: int) -> int:
	var value := x * 374761393 + y * 668265263 + seed * 1442695041
	value = (value ^ (value >> 13)) * 1274126177
	return absi(value ^ (value >> 16))
