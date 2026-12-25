class_name SyntheticAtlas
extends RefCounted

const TILE_SIZE := Vector2i(64, 32)
const TILE_COUNT := 6

static func build_tile_set() -> TileSet:
	var image := Image.create(TILE_SIZE.x * TILE_COUNT, TILE_SIZE.y, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.0, 0.0, 0.0, 0.0))
	var palette: Array[Color] = [
		Color(0.22, 0.48, 0.31),
		Color(0.58, 0.43, 0.25),
		Color(0.20, 0.48, 0.62),
		Color(0.34, 0.56, 0.36),
		Color(0.43, 0.45, 0.43),
		Color(0.12, 0.32, 0.22)
	]
	for tile_id in range(TILE_COUNT):
		for y in range(TILE_SIZE.y):
			for x in range(TILE_SIZE.x):
				var color := _pixel_color(tile_id, x, y, palette[tile_id])
				if color.a > 0.0:
					image.set_pixel(tile_id * TILE_SIZE.x + x, y, color)

	var atlas_source := TileSetAtlasSource.new()
	atlas_source.texture = ImageTexture.create_from_image(image)
	atlas_source.texture_region_size = TILE_SIZE
	for tile_id in range(TILE_COUNT):
		atlas_source.create_tile(Vector2i(tile_id, 0))

	var tile_set := TileSet.new()
	tile_set.tile_size = TILE_SIZE
	tile_set.tile_shape = TileSet.TILE_SHAPE_ISOMETRIC
	tile_set.tile_layout = TileSet.TILE_LAYOUT_DIAMOND_RIGHT
	tile_set.add_source(atlas_source, 0)
	return tile_set

static func _pixel_color(tile_id: int, x: int, y: int, base: Color) -> Color:
	if tile_id == 5:
		# Small original canopy and trunk, centered inside one tile footprint.
		var shadow_x := (x >= 15 and x <= 48 and y >= 25 and y <= 30)
		var trunk := (x >= 29 and x <= 34 and y >= 17 and y <= 29)
		var canopy := false
		for row in range(3, 25):
			var width := int(4 + float(row - 3) * 0.95)
			if y == row and x >= 32 - width and x <= 32 + width:
				canopy = true
		if shadow_x:
			return Color(0.08, 0.10, 0.08, 0.52)
		if trunk:
			return Color(0.36, 0.25, 0.16)
		if canopy:
			return Color(0.14, 0.38, 0.22) if y > 9 else Color(0.21, 0.48, 0.27)
		return Color(0.0, 0.0, 0.0, 0.0)

	var diamond := absf((float(x) + 0.5 - 32.0) / 32.0) + absf((float(y) + 0.5 - 16.0) / 16.0)
	if diamond > 1.0:
		return Color(0.0, 0.0, 0.0, 0.0)
	if diamond > 0.91:
		return base.darkened(0.26)
	if tile_id == 1 and ((x + y) % 11 == 0):
		return base.lightened(0.12)
	if tile_id == 2 and (y % 7 < 2):
		return base.lightened(0.12)
	if tile_id == 3 and ((x * 3 + y * 5) % 19 < 3):
		return base.lightened(0.14)
	if tile_id == 4 and ((x + 2 * y) % 13 < 2):
		return base.lightened(0.12)
	return base
