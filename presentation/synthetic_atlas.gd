class_name SyntheticAtlas
extends RefCounted

## Restored from 885a172 (removed by the iso wave in eea3e67 /
## 463c063): per-pixel hash grain painted into a tile atlas and
## shown with NEAREST filtering, so the ground reads as dense
## painterly pixel earth/moss instead of flat vector fills.
## Adapted from the old 48px square tiles to the current 64px
## top-down cell and the current terrain kinds; the forest-floor
## kinds mix exposed dirt with moss patches like the reference.
## All art is generated from code; no external assets.

const TILE_SIZE := Vector2i(64, 64)
const TILE_COUNT := 12
const VISUAL_VARIANTS := 6

## Terrain kind -> tile id (bridge decks are drawn over water).
const KIND_TILES := {
	"grass": 0,
	"dark_grass": 1,
	"moss": 2,
	"path": 3,
	"water": 4,
	"shallow": 5,
	"sand": 6,
	"rock": 7,
	"stone": 8,
	"swamp": 9,
	"forest_floor": 10,
	"forest_deep": 11,
	"bridge": 4,
}

static var _cached_tile_set: TileSet

static func tile_index_for_kind(kind: String, cell: Vector2i) -> int:
	var terrain_id := int(KIND_TILES.get(kind, 0))
	# Variant by 2x2 region, not per cell: per-cell variants made
	# a checkerboard; regions read as continuous earth/moss masses.
	var variant := posmod(_hash(floori(float(cell.x) / 2.0), floori(float(cell.y) / 2.0), 913), VISUAL_VARIANTS)
	return terrain_id + variant * TILE_COUNT

static func build_tile_set() -> TileSet:
	if _cached_tile_set != null:
		return _cached_tile_set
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
	_cached_tile_set = tile_set
	return tile_set

static func _draw_tile(image: Image, tile_id: int) -> void:
	var terrain_id := tile_id % TILE_COUNT
	var variant := floori(float(tile_id) / float(TILE_COUNT))
	for y in range(TILE_SIZE.y):
		for x in range(TILE_SIZE.x):
			_put(image, tile_id, x, y, _surface_pixel(terrain_id, variant, x, y))
	_draw_surface_marks(image, terrain_id, variant, tile_id)

## One grainy ground pixel: a low-frequency patch field (dirt /
## moss / grass masses) plus broad and fine hash grain, exactly
## the restored 885a172 technique with a stronger patch mix.
static func _surface_pixel(terrain_id: int, variant: int, x: int, y: int) -> Color:
	var base: Color
	# Patch field in ~4px clumps (finer than the first restore, closer to the reference grain), offset per variant so neighbouring
	# cells do not repeat the same mosaic.
	var patch := _hash(floori(float(x) / 4.0) + variant * 7, floori(float(y) / 4.0) - variant * 3,
		variant * 131 + terrain_id * 17) % 100
	var patch_fine := _hash(floori(float(x) / 2.0) + variant * 11, floori(float(y) / 2.0),
		variant * 57 + terrain_id * 29) % 100
	match terrain_id:
		0: # grass = forest floor: exposed dirt, moss, grass
			base = Color8(88, 72, 50) if patch < 54 else (Color8(66, 92, 48) if patch < 84 else Color8(80, 110, 58))
			if patch_fine < 14:
				base = Color8(102, 84, 58)
			elif patch_fine > 90:
				base = Color8(52, 80, 40)
		1: # dark grass: deeper shade, less dirt
			base = Color8(78, 64, 44) if patch < 42 else (Color8(52, 80, 40) if patch < 82 else Color8(68, 100, 50))
			if patch_fine > 90:
				base = Color8(40, 64, 32)
		2: # moss: bright moss over dirt
			base = Color8(88, 70, 48) if patch < 24 else (Color8(74, 116, 54) if patch < 68 else Color8(104, 142, 66))
			if patch_fine < 12:
				base = Color8(126, 160, 84)
		3: # path: worn light dirt
			base = Color8(122, 96, 64) if patch < 55 else Color8(140, 112, 76)
			if patch_fine < 16:
				base = Color8(102, 80, 52)
			elif patch_fine > 88:
				base = Color8(158, 130, 92)
		4:
			base = Color8(36, 88, 112) if patch < 60 else Color8(44, 104, 130)
		5:
			base = Color8(58, 114, 126) if patch < 60 else Color8(72, 132, 144)
		6:
			base = Color8(182, 154, 104) if patch < 60 else Color8(198, 170, 120)
			if patch_fine > 88:
				base = Color8(222, 198, 150)
		7:
			base = Color8(92, 88, 80) if patch < 55 else Color8(108, 103, 94)
			if patch_fine < 14:
				base = Color8(70, 72, 58)
		8:
			base = Color8(112, 108, 100) if patch < 55 else Color8(128, 124, 114)
			if patch_fine < 12:
				base = Color8(84, 92, 70)
		9: # swamp: murky moss and mud
			base = Color8(78, 66, 44) if patch < 34 else (Color8(62, 84, 44) if patch < 76 else Color8(84, 104, 56))
			if patch_fine > 90:
				base = Color8(48, 68, 40)
		10: # forest floor apron near the map edge
			base = Color8(64, 54, 38) if patch < 44 else (Color8(44, 66, 36) if patch < 80 else Color8(56, 82, 44))
			if patch_fine > 90:
				base = Color8(34, 52, 30)
		_: # deep forest apron
			base = Color8(44, 40, 30) if patch < 40 else (Color8(30, 48, 28) if patch < 82 else Color8(40, 62, 34))
			if patch_fine > 90:
				base = Color8(22, 38, 24)
	var broad := _hash(floori(float(x) / 5.0), floori(float(y) / 5.0), variant + terrain_id * 17)
	var fine := _hash(x, y, variant * 31 + terrain_id * 7)
	var shade := float((broad % 13) - 6) * 0.008 + float((fine % 7) - 3) * 0.004
	if terrain_id in [4, 5]:
		shade += sin(float(y + variant * 5) * 0.20) * 0.025
	return _shade(base, shade)

static func _draw_surface_marks(image: Image, terrain_id: int, variant: int, tile_id: int) -> void:
	var seed := variant * 113 + terrain_id * 31
	match terrain_id:
		0, 1, 2, 10, 11:
			for i in range(26):
				var x := 3 + _hash(i, variant, seed + 1) % 58
				var y := 3 + _hash(i, variant, seed + 2) % 58
				var blade := Color8(42, 86, 43) if i % 3 == 0 else Color8(122, 152, 76)
				_put(image, tile_id, x, y, blade)
				if i % 4 == 0:
					_put(image, tile_id, x + 1, y - 1, blade.lightened(0.12))
			for i in range(16):
				var x := 2 + _hash(i, variant, seed + 21) % 60
				var y := 2 + _hash(i, variant, seed + 22) % 60
				_leaf(image, tile_id, x, y, Color8(138, 112, 62) if i % 3 == 0 else Color8(70, 104, 52))
			_root(image, tile_id, 8 + variant * 3, 46 - variant * 2, 22, Color8(96, 68, 44))
			if terrain_id in [0, 2]:
				for i in range(2):
					var fx := 12 + _hash(i, variant, seed + 7) % 40
					var fy := 10 + _hash(i, variant, seed + 8) % 40
					_flower(image, tile_id, fx, fy, Color8(219, 191, 100) if i == 0 else Color8(204, 181, 148))
			_blob(image, tile_id, 16 + variant * 5, 40 - variant * 4, 9, 5, Color8(80, 122, 60), seed + 13)
			_blob(image, tile_id, 46 - variant * 4, 18 + variant * 3, 8, 5, Color8(104, 82, 54), seed + 19)
		3:
			for i in range(34):
				var x := 2 + _hash(i, variant, seed + 1) % 60
				var y := 2 + _hash(i, variant, seed + 2) % 60
				var grit := Color8(164, 122, 78) if i % 3 == 0 else Color8(104, 78, 50)
				_put(image, tile_id, x, y, grit)
				if i % 5 == 0:
					_put(image, tile_id, x + 1, y, grit.lightened(0.12))
			_root(image, tile_id, 9 + variant * 2, 46 - variant, 24, Color8(99, 68, 43))
			_pebble(image, tile_id, 40 + variant, 18 + variant * 5, Color8(184, 144, 92))
			_pebble(image, tile_id, 16 + variant * 4, 28 + variant * 3, Color8(150, 118, 80))
		4, 5:
			for i in range(10):
				var x := 2 + _hash(i, variant, seed + 1) % 52
				var y := 4 + _hash(i, variant, seed + 2) % 56
				_water_glint(image, tile_id, x, y, 5 + _hash(i, variant, seed + 3) % 11,
					Color8(127, 198, 227) if i % 2 == 0 else Color8(84, 160, 190))
			if variant % 2 == 0:
				_lily_pad(image, tile_id, 16 + variant * 3, 40 - variant * 2)
			_reed(image, tile_id, 50 - variant * 2, 14 + variant * 6, Color8(57, 112, 91))
		6:
			for i in range(30):
				var x := 2 + _hash(i, variant, seed + 1) % 60
				var y := 2 + _hash(i, variant, seed + 2) % 60
				_put(image, tile_id, x, y, Color8(226, 202, 154) if i % 3 == 0 else Color8(160, 132, 88))
			_blob(image, tile_id, 20 + variant * 4, 30, 10, 5, Color8(196, 168, 118), seed + 13)
		7, 8:
			for i in range(16):
				var x := 4 + _hash(i, variant, seed + 1) % 54
				var y := 4 + _hash(i, variant, seed + 2) % 54
				_pebble(image, tile_id, x, y, Color8(150, 146, 132) if i % 2 == 0 else Color8(72, 72, 64))
			_crack(image, tile_id, 14 + variant * 3, 16 + variant * 2, 12, Color8(62, 72, 65))
			_crack(image, tile_id, 40 - variant, 44 - variant * 2, 10, Color8(74, 81, 69))
			_blob(image, tile_id, 18 + variant * 5, 48 - variant * 3, 8, 4, Color8(86, 110, 64), seed + 23)
		9:
			for i in range(12):
				var x := 6 + _hash(i, variant, seed + 1) % 50
				var y := 5 + _hash(i, variant, seed + 2) % 52
				_blob(image, tile_id, x, y, 6, 4, Color8(70, 96, 52) if i % 2 == 0 else Color8(46, 74, 46), seed + i)
			for i in range(6):
				_reed(image, tile_id, 8 + i * 9 + variant, 20 + (i % 3) * 14, Color8(96, 128, 70))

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
