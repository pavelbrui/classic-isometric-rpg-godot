class_name OriginalProp
extends Node2D

## Upright isometric props drawn from code + the project-owned tree PNGs.
## Kinds match content/mission_loader.gd prop validation. The node origin is
## the cell centre (the unit's feet), so y-sort gives correct depth.

const TREE_TEXTURES := {
	"oak": preload("res://assets/original/trees/oak.png"),
	"pine": preload("res://assets/original/trees/pine.png"),
	"willow": preload("res://assets/original/trees/willow.png"),
	"autumn": preload("res://assets/original/trees/autumn.png"),
}

var prop_kind: String = "oak"
var variant: int = 0

func configure(kind: String, variant_index: int = 0) -> void:
	prop_kind = kind
	variant = posmod(variant_index, 4)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	queue_redraw()

func _draw() -> void:
	match prop_kind:
		"oak", "pine", "willow", "autumn":
			_draw_tree(prop_kind)
		"dead_tree":
			_draw_dead_tree()
		"bush":
			_draw_bush()
		"rock":
			_draw_rock()
		"stump":
			_draw_stump()
		"crystal":
			_draw_crystal()
		"house":
			_draw_house()
		"tower":
			_draw_tower()
		"ruin_wall":
			_draw_ruin_wall()
		"ruin_pillar", "obelisk":
			_draw_pillar(prop_kind == "obelisk")
		"campfire":
			_draw_campfire()
		"signpost":
			_draw_signpost()
		"chest":
			_draw_chest()
		"chest_open":
			_draw_chest_open()
		"well":
			_draw_well()
		"haystack":
			_draw_haystack()
		"gravestone":
			_draw_gravestone()
		"gate_closed":
			_draw_gate(false)
		"gate_open":
			_draw_gate(true)
		"earth_wall":
			_draw_earth_wall()
		_:
			_draw_rock()

func _draw_earth_wall() -> void:
	_shadow(26.0, 10.0)
	var rock := Color8(116, 92, 66)
	draw_colored_polygon(PackedVector2Array([Vector2(-26, 0), Vector2(-20, -34), Vector2(-6, -44), Vector2(10, -40), Vector2(24, -28), Vector2(26, 0)]), rock)
	draw_colored_polygon(PackedVector2Array([Vector2(0, -42), Vector2(10, -40), Vector2(24, -28), Vector2(26, 0), Vector2(0, 0)]), rock.darkened(0.18))
	draw_line(Vector2(-18, -18), Vector2(-4, -26), rock.lightened(0.25), 2.5)
	draw_line(Vector2(4, -30), Vector2(16, -14), rock.darkened(0.3), 2.5)
	draw_circle(Vector2(-10, -34), 3.0, Color8(140, 160, 90))

func _shadow(radius_x: float, radius_y: float, alpha: float = 0.32) -> void:
	_ellipse(Vector2(3, 2), radius_x, radius_y, Color(0.02, 0.04, 0.02, alpha))

func _draw_tree(kind: String) -> void:
	_shadow(24.0, 9.0)
	var image: Texture2D = TREE_TEXTURES[kind]
	var size := image.get_size()
	var height := 92.0 + float(variant) * 5.0
	if kind == "pine":
		height = 104.0 + float(variant) * 4.0
	var width := height * size.x / maxf(size.y, 1.0)
	draw_texture_rect(image, Rect2(Vector2(-width * 0.5, 4.0 - height), Vector2(width, height)), false)

func _draw_dead_tree() -> void:
	_shadow(16.0, 6.0)
	var bark := Color8(74, 62, 52)
	draw_line(Vector2(0, 2), Vector2(-2, -46), bark, 5.0)
	draw_line(Vector2(-2, -30), Vector2(-18, -48), bark, 3.0)
	draw_line(Vector2(-2, -38), Vector2(14, -56), bark, 3.0)
	draw_line(Vector2(-2, -46), Vector2(-6, -64), bark, 2.5)
	draw_line(Vector2(14, -56), Vector2(22, -62), bark, 2.0)
	draw_line(Vector2(-18, -48), Vector2(-26, -52), bark, 2.0)

func _draw_bush() -> void:
	_shadow(15.0, 6.0, 0.25)
	_ellipse(Vector2(-8, -6), 11.0, 8.0, Color8(44, 78, 40))
	_ellipse(Vector2(8, -7), 12.0, 9.0, Color8(52, 92, 44))
	_ellipse(Vector2(0, -13), 13.0, 9.0, Color8(66, 110, 52))
	_ellipse(Vector2(-4, -16), 6.0, 4.0, Color8(96, 138, 70))
	for berry in [Vector2(-9, -10), Vector2(5, -15), Vector2(11, -7)]:
		draw_circle(berry, 1.7, Color8(178, 64, 58))

func _draw_rock() -> void:
	_shadow(22.0, 8.0)
	var height := 26.0 + float(variant) * 5.0
	_poly(PackedVector2Array([Vector2(-24, 2), Vector2(-16, -height * 0.6), Vector2(-4, -height), Vector2(10, -height * 0.8), Vector2(22, -4), Vector2(16, 4), Vector2(-14, 5)]), Color8(72, 70, 63))
	_poly(PackedVector2Array([Vector2(-16, -height * 0.6), Vector2(-4, -height), Vector2(4, -height * 0.55), Vector2(-6, -4), Vector2(-15, 0)]), Color8(112, 108, 97))
	_poly(PackedVector2Array([Vector2(-4, -height), Vector2(10, -height * 0.8), Vector2(6, -height * 0.4), Vector2(0, -height * 0.62)]), Color8(146, 140, 126))
	draw_line(Vector2(-8, -height * 0.5), Vector2(-2, -8), Color8(52, 50, 45), 1.6)
	_ellipse(Vector2(12, -3), 5.0, 3.0, Color8(86, 104, 62))

func _draw_stump() -> void:
	_shadow(13.0, 5.0)
	_poly(PackedVector2Array([Vector2(-11, 2), Vector2(-10, -10), Vector2(10, -10), Vector2(11, 2)]), Color8(96, 68, 42))
	_ellipse(Vector2(0, -10), 10.0, 4.5, Color8(183, 145, 80))
	_ellipse(Vector2(0, -10), 6.0, 2.8, Color8(143, 103, 59))
	_ellipse(Vector2(0, -10), 2.6, 1.3, Color8(208, 171, 99))

func _draw_crystal() -> void:
	_shadow(16.0, 6.0)
	_poly(PackedVector2Array([Vector2(-14, 2), Vector2(-9, -22), Vector2(-3, -6), Vector2(0, -32), Vector2(5, -10), Vector2(11, -24), Vector2(15, 2)]), Color8(36, 84, 96))
	_poly(PackedVector2Array([Vector2(-9, -22), Vector2(-3, -6), Vector2(-6, 0)]), Color8(84, 160, 172))
	_poly(PackedVector2Array([Vector2(0, -32), Vector2(5, -10), Vector2(1, -2)]), Color8(140, 206, 200))
	_poly(PackedVector2Array([Vector2(11, -24), Vector2(15, 2), Vector2(8, -4)]), Color8(70, 139, 153))

func _draw_house() -> void:
	_shadow(34.0, 12.0, 0.36)
	# Iso walls: left (south-west) and right (south-east) faces.
	_poly(PackedVector2Array([Vector2(-30, -6), Vector2(0, 9), Vector2(0, -26), Vector2(-30, -41)]), Color8(150, 122, 88))
	_poly(PackedVector2Array([Vector2(30, -6), Vector2(0, 9), Vector2(0, -26), Vector2(30, -41)]), Color8(124, 99, 70))
	# Timber framing.
	for i in range(3):
		var t := float(i) / 2.0
		draw_line(Vector2(-30, -6).lerp(Vector2(0, 9), t), Vector2(-30, -41).lerp(Vector2(0, -26), t), Color8(92, 66, 40), 2.5)
		draw_line(Vector2(30, -6).lerp(Vector2(0, 9), t), Vector2(30, -41).lerp(Vector2(0, -26), t), Color8(80, 57, 35), 2.5)
	# Door + window on the right face, window on the left.
	_poly(PackedVector2Array([Vector2(7, 3), Vector2(17, -2), Vector2(17, -22), Vector2(7, -17)]), Color8(70, 48, 30))
	_poly(PackedVector2Array([Vector2(-20, -18), Vector2(-11, -13.5), Vector2(-11, -24), Vector2(-20, -28.5)]), Color8(240, 205, 120))
	_poly(PackedVector2Array([Vector2(20, -20), Vector2(27, -16.5), Vector2(27, -25), Vector2(20, -28.5)]), Color8(240, 205, 120))
	# Thatched roof prism.
	_poly(PackedVector2Array([Vector2(-36, -38), Vector2(0, -20), Vector2(0, -58), Vector2(-36, -76)]), Color8(112, 84, 46))
	_poly(PackedVector2Array([Vector2(36, -38), Vector2(0, -20), Vector2(0, -58), Vector2(36, -76)]), Color8(92, 68, 37))
	_poly(PackedVector2Array([Vector2(-36, -76), Vector2(0, -58), Vector2(36, -76), Vector2(0, -94)]), Color8(132, 100, 56))
	for i in range(4):
		var t := float(i + 1) / 5.0
		draw_line(Vector2(-36, -76).lerp(Vector2(0, -58), t), Vector2(-36, -38).lerp(Vector2(0, -20), t), Color(0, 0, 0, 0.16), 2.0)
		draw_line(Vector2(36, -76).lerp(Vector2(0, -58), t), Vector2(36, -38).lerp(Vector2(0, -20), t), Color(0, 0, 0, 0.16), 2.0)

func _draw_tower() -> void:
	_shadow(26.0, 10.0, 0.36)
	_poly(PackedVector2Array([Vector2(-20, 2), Vector2(0, 12), Vector2(0, -72), Vector2(-20, -82)]), Color8(128, 122, 110))
	_poly(PackedVector2Array([Vector2(20, 2), Vector2(0, 12), Vector2(0, -72), Vector2(20, -82)]), Color8(104, 98, 88))
	for row in range(5):
		var y := -14.0 - float(row) * 14.0
		draw_line(Vector2(-20, y - 10), Vector2(0, y), Color(0, 0, 0, 0.18), 1.6)
		draw_line(Vector2(20, y - 10), Vector2(0, y), Color(0, 0, 0, 0.18), 1.6)
	_poly(PackedVector2Array([Vector2(-5, -52), Vector2(3, -48), Vector2(3, -60), Vector2(-5, -64)]), Color8(44, 42, 40))
	# Crenellations + conical roof hint.
	_poly(PackedVector2Array([Vector2(-24, -80), Vector2(0, -68), Vector2(24, -80), Vector2(0, -92)]), Color8(140, 134, 120))
	_poly(PackedVector2Array([Vector2(-18, -86), Vector2(0, -118), Vector2(18, -86), Vector2(0, -78)]), Color8(96, 62, 52))

func _draw_ruin_wall() -> void:
	_shadow(26.0, 9.0)
	_poly(PackedVector2Array([Vector2(-28, 0), Vector2(4, 14), Vector2(4, -30), Vector2(-10, -38), Vector2(-20, -30), Vector2(-28, -36)]), Color8(118, 112, 100))
	_poly(PackedVector2Array([Vector2(28, -8), Vector2(4, 14), Vector2(4, -30), Vector2(16, -24), Vector2(28, -28)]), Color8(96, 90, 80))
	for row in range(3):
		var y := -8.0 - float(row) * 10.0
		draw_line(Vector2(-27, y - 6), Vector2(3, y + 8), Color(0, 0, 0, 0.20), 1.6)
	_ellipse(Vector2(-14, -2), 6.0, 3.0, Color8(86, 104, 62))

func _draw_pillar(obelisk: bool) -> void:
	_shadow(14.0, 6.0)
	var height := 62.0 if obelisk else 44.0
	_poly(PackedVector2Array([Vector2(-9, 2), Vector2(0, 7), Vector2(0, -height), Vector2(-9, -height - 5)]), Color8(132, 126, 112))
	_poly(PackedVector2Array([Vector2(9, 2), Vector2(0, 7), Vector2(0, -height), Vector2(9, -height - 5)]), Color8(106, 100, 88))
	if obelisk:
		_poly(PackedVector2Array([Vector2(-9, -height - 5), Vector2(0, -height - 18), Vector2(9, -height - 5), Vector2(0, -height)]), Color8(150, 144, 128))
		draw_circle(Vector2(0, -height * 0.62), 3.0, Color8(127, 198, 227))
	else:
		_poly(PackedVector2Array([Vector2(-12, -height - 4), Vector2(0, -height + 2), Vector2(12, -height - 4), Vector2(0, -height - 10)]), Color8(144, 138, 122))

func _draw_campfire() -> void:
	_shadow(14.0, 5.0, 0.25)
	_ellipse(Vector2(0, 0), 12.0, 5.5, Color8(52, 46, 40))
	for angle in [0.4, 2.2, 4.0]:
		var dir := Vector2(cos(angle), sin(angle) * 0.5)
		draw_line(-dir * 9.0, dir * 9.0, Color8(96, 64, 38), 3.5)
	_poly(PackedVector2Array([Vector2(-6, -2), Vector2(0, -20), Vector2(6, -2), Vector2(0, 2)]), Color8(232, 116, 40, 220))
	_poly(PackedVector2Array([Vector2(-3.5, -2), Vector2(0, -13), Vector2(3.5, -2), Vector2(0, 1)]), Color8(248, 190, 80, 235))
	draw_circle(Vector2(0, -4), 2.2, Color8(255, 240, 180))

func _draw_signpost() -> void:
	_shadow(8.0, 3.5, 0.25)
	draw_line(Vector2(0, 2), Vector2(0, -30), Color8(96, 68, 42), 4.0)
	_poly(PackedVector2Array([Vector2(-2, -30), Vector2(18, -26), Vector2(22, -21), Vector2(18, -17), Vector2(-2, -20)]), Color8(150, 114, 70))
	_poly(PackedVector2Array([Vector2(2, -18), Vector2(-16, -15), Vector2(-19, -11), Vector2(-16, -7), Vector2(2, -9)]), Color8(132, 99, 60))

func _draw_chest() -> void:
	_shadow(16.0, 6.0)
	_poly(PackedVector2Array([Vector2(-15, -2), Vector2(0, 6), Vector2(0, -10), Vector2(-15, -17)]), Color8(110, 76, 44))
	_poly(PackedVector2Array([Vector2(15, -2), Vector2(0, 6), Vector2(0, -10), Vector2(15, -17)]), Color8(92, 62, 36))
	_poly(PackedVector2Array([Vector2(-15, -17), Vector2(0, -10), Vector2(15, -17), Vector2(0, -25)]), Color8(130, 92, 54))
	draw_line(Vector2(0, -25), Vector2(0, 6), Color8(196, 164, 92), 3.0)
	draw_circle(Vector2(0, -8), 3.0, Color8(232, 200, 110))

func _draw_chest_open() -> void:
	_shadow(16.0, 6.0)
	_poly(PackedVector2Array([Vector2(-15, -2), Vector2(0, 6), Vector2(0, -8), Vector2(-15, -15)]), Color8(96, 66, 38))
	_poly(PackedVector2Array([Vector2(15, -2), Vector2(0, 6), Vector2(0, -8), Vector2(15, -15)]), Color8(80, 54, 32))
	_poly(PackedVector2Array([Vector2(-15, -15), Vector2(0, -8), Vector2(15, -15), Vector2(0, -21)]), Color8(52, 38, 26))
	_poly(PackedVector2Array([Vector2(-15, -15), Vector2(-19, -30), Vector2(-4, -34), Vector2(0, -21)]), Color8(130, 92, 54))

func _draw_well() -> void:
	_shadow(18.0, 7.0)
	_ellipse(Vector2(0, -4), 15.0, 7.5, Color8(116, 110, 98))
	_ellipse(Vector2(0, -7), 15.0, 7.5, Color8(136, 130, 116))
	_ellipse(Vector2(0, -7), 10.0, 5.0, Color8(33, 74, 92))
	draw_line(Vector2(-13, -8), Vector2(-13, -34), Color8(96, 68, 42), 3.5)
	draw_line(Vector2(13, -8), Vector2(13, -34), Color8(96, 68, 42), 3.5)
	_poly(PackedVector2Array([Vector2(-18, -32), Vector2(0, -44), Vector2(18, -32), Vector2(0, -26)]), Color8(112, 84, 46))

func _draw_haystack() -> void:
	_shadow(18.0, 7.0, 0.28)
	_poly(PackedVector2Array([Vector2(-18, 2), Vector2(-8, -26), Vector2(2, -34), Vector2(14, -20), Vector2(18, 2)]), Color8(196, 164, 92))
	_poly(PackedVector2Array([Vector2(-8, -26), Vector2(2, -34), Vector2(6, -8), Vector2(-4, 0)]), Color8(218, 188, 116))
	for i in range(4):
		draw_line(Vector2(-12 + i * 6, -4), Vector2(-8 + i * 6, -20), Color8(160, 128, 66), 1.6)

func _draw_gravestone() -> void:
	_shadow(10.0, 4.0, 0.28)
	_poly(PackedVector2Array([Vector2(-8, 2), Vector2(-8, -18), Vector2(-4, -24), Vector2(4, -24), Vector2(8, -18), Vector2(8, 2)]), Color8(128, 130, 124))
	_poly(PackedVector2Array([Vector2(-5, -4), Vector2(-5, -17), Vector2(0, -20), Vector2(5, -17), Vector2(5, -4)]), Color8(104, 106, 100))
	draw_line(Vector2(0, -16), Vector2(0, -8), Color8(70, 72, 68), 2.0)
	draw_line(Vector2(-3, -13), Vector2(3, -13), Color8(70, 72, 68), 2.0)

func _ellipse(center: Vector2, radius_x: float, radius_y: float, color: Color) -> void:
	var points := PackedVector2Array()
	for index in range(24):
		var angle := TAU * float(index) / 24.0
		points.append(center + Vector2(cos(angle) * radius_x, sin(angle) * radius_y))
	draw_colored_polygon(points, color)

func _poly(points: PackedVector2Array, color: Color) -> void:
	draw_colored_polygon(points, color)


func _draw_gate(is_open: bool) -> void:
	_shadow(26.0, 9.0)
	# Stone posts either side of the cell.
	for post_x in [-24.0, 18.0]:
		_poly(PackedVector2Array([Vector2(post_x, 2), Vector2(post_x + 9, 2), Vector2(post_x + 9, -44), Vector2(post_x, -48)]), Color8(116, 112, 108))
		_poly(PackedVector2Array([Vector2(post_x, -48), Vector2(post_x + 9, -44), Vector2(post_x + 11, -50), Vector2(post_x - 2, -54)]), Color8(140, 136, 130))
	if is_open:
		# Raised portcullis: bars bunched under the lintel.
		for bar_x in range(-14, 18, 6):
			draw_line(Vector2(bar_x, -46), Vector2(bar_x, -34), Color8(70, 68, 74), 3.0)
		draw_line(Vector2(-16, -35), Vector2(18, -35), Color8(84, 82, 88), 3.4)
	else:
		for bar_x in range(-14, 18, 6):
			draw_line(Vector2(bar_x, -46), Vector2(bar_x, -2), Color8(70, 68, 74), 3.0)
			_poly(PackedVector2Array([Vector2(bar_x - 2.4, -4), Vector2(bar_x + 2.4, -4), Vector2(bar_x, 2)]), Color8(88, 86, 92))
		for rail_y in [-36.0, -22.0, -9.0]:
			draw_line(Vector2(-16, rail_y), Vector2(18, rail_y), Color8(84, 82, 88), 3.4)
	draw_line(Vector2(-26, -50), Vector2(29, -46), Color8(96, 68, 42), 5.0)
