class_name SyntheticAtlas
extends RefCounted

const TILE_SIZE := Vector2i(48, 48)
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
	tile_set.tile_shape = TileSet.TILE_SHAPE_SQUARE
	tile_set.tile_layout = TileSet.TILE_LAYOUT_STACKED
	tile_set.add_source(atlas_source, 0)
	return tile_set

static func _draw_tile(image: Image, tile_id: int) -> void:
	var terrain_id := tile_id % TILE_COUNT
	var variant := floori(float(tile_id) / float(TILE_COUNT))
	var base: Color
	match terrain_id:
		0:
			base = Color8(67, 112, 61)
		1:
			base = Color8(132, 94, 58)
		2:
			base = Color8(40, 104, 137)
		3:
			base = Color8(48, 92, 54)
		4:
			base = Color8(91, 99, 82)
		_:
			base = Color8(46, 80, 48)

	for y in range(TILE_SIZE.y):
		for x in range(TILE_SIZE.x):
			var broad := _hash(floori(float(x) / 5.0), floori(float(y) / 5.0), variant + terrain_id * 17)
			var fine := _hash(x, y, variant * 31 + terrain_id * 7)
			var shade := float((broad % 13) - 6) * 0.010 + float((fine % 7) - 3) * 0.004
			shade += (0.5 - float(y) / float(TILE_SIZE.y)) * 0.035
			if terrain_id == 2:
				shade += sin(float(y + variant * 5) * 0.20) * 0.025
			_put(image, tile_id, x, y, _shade(base, shade))

	_draw_surface_marks(image, terrain_id, variant, tile_id)

static func _draw_surface_marks(image: Image, terrain_id: int, variant: int, tile_id: int) -> void:
	var seed := variant * 113 + terrain_id * 31
	match terrain_id:
		0:
			for i in range(17):
				var x := 3 + _hash(i, variant, seed + 1) % 42
				var y := 3 + _hash(i, variant, seed + 2) % 42
				var blade := Color8(42, 86, 43) if i % 3 == 0 else Color8(116, 143, 73)
				_put(image, tile_id, x, y, blade)
				if i % 4 == 0:
					_put(image, tile_id, x + 1, y - 1, blade.lightened(0.12))
			for i in range(2):
				var fx := 9 + _hash(i, variant, seed + 7) % 30
				var fy := 8 + _hash(i, variant, seed + 8) % 30
				_flower(image, tile_id, fx, fy, Color8(219, 191, 100) if i == 0 else Color8(204, 181, 148))
			_blob(image, tile_id, 12 + variant * 4, 30 - variant * 3, 7, 4, Color8(75, 119, 61), seed + 13)
		1:
			for i in range(24):
				var x := 2 + _hash(i, variant, seed + 1) % 44
				var y := 2 + _hash(i, variant, seed + 2) % 44
				var grit := Color8(158, 116, 72) if i % 3 == 0 else Color8(103, 73, 49)
				_put(image, tile_id, x, y, grit)
				if i % 5 == 0:
					_put(image, tile_id, x + 1, y, grit.lightened(0.12))
			_root(image, tile_id, 7 + variant * 2, 35 - variant, 18, Color8(99, 68, 43))
			_pebble(image, tile_id, 30 + variant, 13 + variant * 4, Color8(180, 139, 88))
		2:
			for i in range(8):
				var x := 2 + _hash(i, variant, seed + 1) % 40
				var y := 4 + _hash(i, variant, seed + 2) % 40
				_water_glint(image, tile_id, x, y, 4 + _hash(i, variant, seed + 3) % 9, Color8(112, 180, 190) if i % 2 == 0 else Color8(73, 147, 170))
			if variant % 2 == 0:
				_lily_pad(image, tile_id, 12 + variant * 3, 30 - variant * 2)
			_reed(image, tile_id, 37 - variant * 2, 10 + variant * 5, Color8(57, 112, 91))
		3:
			for i in range(8):
				var x := 6 + _hash(i, variant, seed + 1) % 34
				var y := 5 + _hash(i, variant, seed + 2) % 36
				_blob(image, tile_id, x, y, 5, 3, Color8(67, 119, 63) if i % 2 == 0 else Color8(39, 77, 46), seed + i)
			for i in range(3):
				_pebble(image, tile_id, 8 + i * 13, 35 - i * 7, Color8(144, 139, 106))
		4:
			for i in range(13):
				var x := 4 + _hash(i, variant, seed + 1) % 38
				var y := 4 + _hash(i, variant, seed + 2) % 38
				_pebble(image, tile_id, x, y, Color8(139, 146, 124) if i % 2 == 0 else Color8(67, 78, 68))
			_crack(image, tile_id, 12 + variant * 3, 18 + variant * 2, 8, Color8(62, 72, 65))
			_crack(image, tile_id, 31 - variant, 34 - variant * 2, 6, Color8(74, 81, 69))
		_:
			for i in range(19):
				var x := 2 + _hash(i, variant, seed + 1) % 43
				var y := 3 + _hash(i, variant, seed + 2) % 41
				_leaf(image, tile_id, x, y, Color8(133, 111, 63) if i % 3 == 0 else Color8(62, 105, 57))
			if variant % 2 == 1:
				_grass_cluster(image, tile_id, 9 + variant, 25, Color8(31, 69, 40), Color8(112, 145, 71))

static func _blob(image: Image, tile_id: int, cx: int, cy: int, rx: int, ry: int, color: Color, seed: int) -> void:
	for y in range(cy - ry, cy + ry + 1):
		for x in range(cx - rx, cx + rx + 1):
			var nx := float(x - cx) / float(maxi(rx, 1))
			var ny := float(y - cy) / float(maxi(ry, 1))
			if nx * nx + ny * ny < 1.0 and _hash(x, y, seed) % 7 < 6:
				var tone := color.lightened(0.08) if _hash(x, y, seed + 9) % 5 == 0 else color
				_put(image, tile_id, x, y, tone)

static func _grass_cluster(image: Image, tile_id: int, x: int, y: int, dark: Color, light: Color) -> void:
	for i in range(3):
		_put(image, tile_id, x + i * 2, y, dark)
		_put(image, tile_id, x + i * 2 + 1, y - 2 - (i % 2), light)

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
		if i % 4 != 3:
			_put(image, tile_id, x + i, y + int(i / 5), color)

static func _lily_pad(image: Image, tile_id: int, x: int, y: int) -> void:
	_blob(image, tile_id, x, y, 4, 3, Color8(57, 120, 83), 263)
	_put(image, tile_id, x + 2, y, Color8(44, 91, 67))
	_put(image, tile_id, x + 1, y - 1, Color8(82, 148, 92))

static func _reed(image: Image, tile_id: int, x: int, y: int, color: Color) -> void:
	_put(image, tile_id, x, y, color.darkened(0.15))
	_put(image, tile_id, x + 1, y - 1, color)
	_put(image, tile_id, x + 2, y - 3, color.lightened(0.12))
	_put(image, tile_id, x + 1, y - 4, color.darkened(0.12))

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
	image.set_pixel(tile_id * TILE_SIZE.x + x, y, color)

static func _shade(base: Color, amount: float) -> Color:
	return Color(clampf(base.r + amount, 0.0, 1.0), clampf(base.g + amount, 0.0, 1.0), clampf(base.b + amount, 0.0, 1.0), 1.0)

static func _hash(x: int, y: int, seed: int) -> int:
	var value := x * 374761393 + y * 668265263 + seed * 1442695041
	value = (value ^ (value >> 13)) * 1274126177
	return absi(value ^ (value >> 16))
