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
			var color := _surface_pixel(terrain_id, x, y)
			if color.a > 0.0 and terrain_id in [0, 3, 5]:
				# Low-contrast hand-authored stippling breaks up repeated meadow diamonds.
				var speckle := posmod(x * 11 + y * 19 + variant * 37 + (x * y * 3), 101)
				if speckle < 3:
					color = color.lightened(0.07)
				elif speckle < 6:
					color = color.darkened(0.06)
			if color.a > 0.0:
				image.set_pixel(tile_id * TILE_SIZE.x + x, y, color)
	_draw_surface_marks(image, tile_id, terrain_id, variant)

static func _surface_pixel(tile_id: int, x: int, y: int) -> Color:
	var diamond := absf((float(x) + 0.5 - 32.0) / 32.0) + absf((float(y) + 0.5 - 16.0) / 16.0)
	if diamond > 1.0:
		return Color(0.0, 0.0, 0.0, 0.0)

	var base: Color
	match tile_id:
		0, 5:
			base = Color8(58, 104, 59)
		1:
			base = Color8(119, 88, 55)
		2:
			base = Color8(38, 102, 132)
		3:
			base = Color8(43, 91, 57)
		_:
			base = Color8(92, 100, 82)

	return base

static func _draw_surface_marks(image: Image, tile_id: int, terrain_id: int, variant: int) -> void:
	match terrain_id:
		0:
			# Fresh grass tufts and tiny buttercups; motifs are hand-placed inside the tile.
			_tuft(image, 8 + variant * 2, 15, Color8(45, 88, 46), Color8(107, 145, 77), tile_id)
			_tuft(image, 24 + variant * 2, 8, Color8(45, 88, 46), Color8(125, 157, 82), tile_id)
			_tuft(image, 45 - variant * 2, 17, Color8(45, 88, 46), Color8(111, 146, 72), tile_id)
			_tuft(image, 35 - variant * 2, 24, Color8(45, 88, 46), Color8(104, 138, 68), tile_id)
			_put(image, tile_id, 17, 19, Color8(214, 190, 105))
			_put(image, tile_id, 18, 19, Color8(242, 218, 149))
			_put(image, tile_id, 41, 11, Color8(215, 198, 132))
		1:
			# Uneven ochre flagstones set into a packed-earth track.
			_cobble(image, tile_id, 10, 9, 10, 5, Color8(151, 117, 74), Color8(180, 145, 96))
			_cobble(image, tile_id, 26, 7, 13, 6, Color8(135, 101, 64), Color8(165, 129, 82))
			_cobble(image, tile_id, 39, 15, 12, 5, Color8(144, 108, 67), Color8(174, 138, 87))
			_cobble(image, tile_id, 16, 19, 12, 5, Color8(131, 95, 60), Color8(160, 123, 78))
			_cobble(image, tile_id, 32, 23, 9, 4, Color8(139, 104, 65), Color8(169, 132, 83))
			_put(image, tile_id, 8, 24, Color8(83, 71, 46))
			_put(image, tile_id, 53, 11, Color8(89, 77, 51))
		2:
			# Broken blue reflections, with a deep channel at the lower edge.
			_stroke(image, tile_id, 9, 15, 13, Color8(92, 164, 184))
			_stroke(image, tile_id, 31, 8, 10, Color8(117, 190, 200))
			_stroke(image, tile_id, 39, 20, 15, Color8(72, 148, 170))
			_stroke(image, tile_id, 19, 24, 8, Color8(83, 153, 174))
			_put(image, tile_id, 24, 10, Color8(200, 218, 183))
			_put(image, tile_id, 47, 13, Color8(187, 213, 190))
		3:
			# Darker velvet moss, pale lichen flecks and a few worn pebbles.
			_patch(image, tile_id, 9, 12, 11, 5, Color8(68, 123, 69))
			_patch(image, tile_id, 25, 7, 12, 6, Color8(76, 133, 72))
			_patch(image, tile_id, 39, 16, 13, 6, Color8(59, 111, 63))
			_tuft(image, 13, 22, Color8(29, 69, 42), Color8(117, 150, 79), tile_id)
			_tuft(image, 47, 10, Color8(29, 69, 42), Color8(122, 154, 79), tile_id)
			_put(image, tile_id, 28, 20, Color8(142, 132, 92))
			_put(image, tile_id, 30, 21, Color8(105, 103, 75))
		4:
			# Stony ground under blocked cells, with hand-cut cracks and scattered grit.
			_cobble(image, tile_id, 11, 10, 13, 7, Color8(112, 123, 103), Color8(151, 158, 128))
			_cobble(image, tile_id, 30, 7, 12, 7, Color8(101, 113, 96), Color8(137, 148, 118))
			_cobble(image, tile_id, 35, 19, 15, 6, Color8(107, 117, 96), Color8(146, 151, 117))
			_stroke(image, tile_id, 21, 18, 5, Color8(70, 83, 72))
			_put(image, tile_id, 26, 17, Color8(70, 83, 72))
			_put(image, tile_id, 8, 22, Color8(165, 158, 119))
		5:
			# Rooted woodland floor, distinct from the open meadow tile.
			_patch(image, tile_id, 11, 12, 18, 7, Color8(52, 94, 53))
			_patch(image, tile_id, 31, 15, 19, 6, Color8(50, 92, 51))
			_tuft(image, 12, 22, Color8(31, 69, 38), Color8(106, 139, 69), tile_id)
			_tuft(image, 49, 23, Color8(31, 69, 38), Color8(100, 131, 66), tile_id)

static func _put(image: Image, tile_id: int, x: int, y: int, color: Color) -> void:
	if x < 0 or y < 0 or x >= TILE_SIZE.x or y >= TILE_SIZE.y:
		return
	var diamond := absf((float(x) + 0.5 - 32.0) / 32.0) + absf((float(y) + 0.5 - 16.0) / 16.0)
	if diamond <= 0.99:
		image.set_pixel(tile_id * TILE_SIZE.x + x, y, color)

static func _patch(image: Image, tile_id: int, x: int, y: int, width: int, height: int, color: Color) -> void:
	for dy in range(height):
		for dx in range(width):
			if dy == 0 or dy == height - 1 or dx == 0 or dx == width - 1:
				_put(image, tile_id, x + dx, y + dy, color.darkened(0.22))
			elif dy <= 2:
				_put(image, tile_id, x + dx, y + dy, color.lightened(0.12))
			else:
				_put(image, tile_id, x + dx, y + dy, color)

static func _cobble(image: Image, tile_id: int, x: int, y: int, width: int, height: int, shade: Color, highlight: Color) -> void:
	_patch(image, tile_id, x, y, width, height, shade)
	for dx in range(2, width - 2):
		_put(image, tile_id, x + dx, y + 1, highlight)
	_put(image, tile_id, x + 2, y + 2, highlight.lightened(0.08))

static func _stroke(image: Image, tile_id: int, x: int, y: int, length: int, color: Color) -> void:
	for dx in range(length):
		_put(image, tile_id, x + dx, y + (1 if dx > length / 2 else 0), color)

static func _tuft(image: Image, x: int, y: int, dark: Color, light: Color, tile_id: int = 0) -> void:
	_put(image, tile_id, x, y, dark)
	_put(image, tile_id, x + 1, y - 1, light)
	_put(image, tile_id, x + 2, y, dark)
	_put(image, tile_id, x + 3, y - 2, light)
	_put(image, tile_id, x + 4, y, dark)
