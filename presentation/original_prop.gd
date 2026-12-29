class_name OriginalProp
extends Node2D

## Top-down props seen from above-and-slightly-behind, drawn from
## code + the project-owned tree PNGs, sized for the 64px cell:
## trees tower over the ~66px heroes, houses/towers/ruins read at a
## glance. Kinds match content/mission_loader.gd prop validation
## ("sapling" is visual-only undergrowth from mission_view scatter).
## The node origin is the cell centre (the unit's feet), so y-sort
## gives correct depth: a hero north of a tree is partly hidden
## behind its crown, as in the reference forest.
##
## Trees are the full project sprites (crown, trunk, roots) with
## NEAREST filtering, as before 3ac2022 cropped them to 38px
## overhead canopies and eea3e67 switched to blurry LINEAR.

const TREE_TEXTURES := {
	"oak": preload("res://assets/original/trees/oak.png"),
	"pine": preload("res://assets/original/trees/pine.png"),
	"willow": preload("res://assets/original/trees/willow.png"),
	"autumn": preload("res://assets/original/trees/autumn.png"),
}

var prop_kind: String = "oak"
var variant: int = 0
## Non-tree props are authored at the old scale and drawn this much
## larger so they hold their own beside 64px cells and big heroes.
const PROP_SCALE := 1.3

func configure(kind: String, variant_index: int = 0) -> void:
	prop_kind = kind
	variant = posmod(variant_index, 4)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	queue_redraw()

func _draw() -> void:
	if prop_kind in ["oak", "pine", "willow", "autumn"]:
		_draw_tree(prop_kind, 1.0)
		return
	if prop_kind == "sapling":
		_draw_tree(["oak", "pine", "willow", "oak"][variant], 0.52)
		return
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(PROP_SCALE, PROP_SCALE))
	match prop_kind:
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
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _draw_earth_wall() -> void:
	_shadow(26.0, 10.0)
	var rock := Color8(116, 92, 66)
	draw_colored_polygon(PackedVector2Array([Vector2(-26, 0), Vector2(-20, -34), Vector2(-6, -44), Vector2(10, -40), Vector2(24, -28), Vector2(26, 0)]), rock)
	draw_colored_polygon(PackedVector2Array([Vector2(0, -42), Vector2(10, -40), Vector2(24, -28), Vector2(26, 0), Vector2(0, 0)]), rock.darkened(0.18))
	draw_line(Vector2(-18, -18), Vector2(-4, -26), rock.lightened(0.25), 2.5)
	draw_line(Vector2(4, -30), Vector2(16, -14), rock.darkened(0.3), 2.5)
	draw_circle(Vector2(-10, -34), 3.0, Color8(140, 160, 90))

func _shadow(radius_x: float, radius_y: float, alpha: float = 0.32) -> void:
	# Two soft layers: a wide faint halo and a firmer contact core.
	_ellipse(Vector2(4, 3), radius_x * 1.35, radius_y * 1.4, Color(0.02, 0.04, 0.02, alpha * 0.45))
	_ellipse(Vector2(3, 2), radius_x, radius_y, Color(0.02, 0.04, 0.02, alpha))

func _draw_tree(kind: String, size_scale: float) -> void:
	_shadow(42.0 * size_scale, 14.0 * size_scale)
	var image: Texture2D = TREE_TEXTURES[kind]
	var size := image.get_size()
	# Reference-scale crowns: a full tree stands ~3.2 cells tall
	# (crown + trunk + roots), crowns overlap neighbours into a
	# continuous canopy, per-tree size/flip variation so a grove
	# never reads as stamped copies.
	var height := 198.0 + float(variant) * 11.0
	if kind == "pine":
		height = 218.0 + float(variant) * 10.0
	elif kind == "willow":
		height = 188.0 + float(variant) * 10.0
	var roll := float(posmod(hash("tree:%d:%d" % [int(position.x), int(position.y)]), 100)) / 100.0
	height *= size_scale * (0.90 + roll * 0.28)
	var width := height * size.x / maxf(size.y, 1.0)
	var flip := -1.0 if roll < 0.5 else 1.0
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(flip, 1.0))
	draw_texture_rect(image, Rect2(Vector2(-width * 0.5, 8.0 - height), Vector2(width, height)), false)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _draw_dead_tree() -> void:
	_shadow(16.0, 6.0)
	var bark := Color8(74, 62, 52)
	draw_line(Vector2(0, 2), Vector2(-2, -58), bark, 5.5)
	draw_line(Vector2(-2, -30), Vector2(-18, -48), bark, 3.0)
	draw_line(Vector2(-2, -38), Vector2(14, -56), bark, 3.0)
	draw_line(Vector2(-2, -58), Vector2(-7, -80), bark, 2.5)
	draw_line(Vector2(14, -56), Vector2(22, -62), bark, 2.0)
	draw_line(Vector2(-18, -48), Vector2(-26, -52), bark, 2.0)

func _draw_bush() -> void:
	# Undergrowth from a cropped tree crown (NEAREST grain) instead
	# of flat vector ellipses, matching the painterly forest floor.
	_shadow(24.0, 9.0, 0.28)
	var image: Texture2D = TREE_TEXTURES[["willow", "oak", "willow", "oak"][variant]]
	var size := image.get_size()
	var width := 96.0 + float(variant) * 8.0
	var height := width * 0.62
	var roll := float(posmod(hash("bush:%d:%d" % [int(position.x), int(position.y)]), 100)) / 100.0
	var flip := -1.0 if roll < 0.5 else 1.0
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(flip, 1.0))
	draw_texture_rect_region(image, Rect2(Vector2(-width * 0.5, 6.0 - height), Vector2(width, height)),
		Rect2(0.0, 0.0, size.x, size.y * 0.58))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	for berry in [Vector2(-14, -18), Vector2(6, -26), Vector2(18, -12)]:
		draw_circle(berry, 1.8, Color8(178, 64, 58))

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
	_shadow(36.0, 13.0, 0.36)
	# Front wall (south face) under a big pitched roof that fills
	# most of the silhouette from above, original-style.
	_poly(PackedVector2Array([Vector2(-30, 4), Vector2(30, 4), Vector2(30, -30), Vector2(-30, -30)]), Color8(156, 128, 92))
	_poly(PackedVector2Array([Vector2(0, 4), Vector2(30, 4), Vector2(30, -30), Vector2(0, -30)]), Color8(140, 113, 79))
	# Timber framing.
	for frame_x in [-30.0, -10.0, 10.0, 30.0]:
		draw_line(Vector2(frame_x, 4), Vector2(frame_x, -30), Color8(92, 66, 40), 2.6)
	draw_line(Vector2(-30, -13), Vector2(30, -13), Color8(92, 66, 40), 2.2)
	# Door with warm light slit + two glowing windows.
	_poly(PackedVector2Array([Vector2(-6, 4), Vector2(6, 4), Vector2(6, -20), Vector2(-6, -20)]), Color8(70, 48, 30))
	draw_line(Vector2(0, 4), Vector2(0, -20), Color8(240, 190, 110), 1.6)
	draw_circle(Vector2(3.5, -9), 1.4, Color8(220, 180, 100))
	for window_x in [-20.0, 20.0]:
		_poly(PackedVector2Array([Vector2(window_x - 5, -24), Vector2(window_x + 5, -24), Vector2(window_x + 5, -15), Vector2(window_x - 5, -15)]), Color8(244, 210, 128))
		draw_line(Vector2(window_x, -24), Vector2(window_x, -15), Color8(92, 66, 40), 1.6)
	# Pitched thatch roof: two slopes meeting at the ridge, gable
	# triangles at both ends, eaves overhanging the walls.
	_poly(PackedVector2Array([Vector2(-37, -28), Vector2(37, -28), Vector2(26, -62), Vector2(-26, -62)]), Color8(118, 88, 48))
	_poly(PackedVector2Array([Vector2(0, -28), Vector2(37, -28), Vector2(26, -62), Vector2(0, -62)]), Color8(100, 73, 40))
	_poly(PackedVector2Array([Vector2(-26, -62), Vector2(26, -62), Vector2(20, -70), Vector2(-20, -70)]), Color8(138, 104, 58))
	draw_line(Vector2(-37, -28), Vector2(37, -28), Color8(70, 50, 28), 3.0)
	for i in range(6):
		var t := float(i + 1) / 7.0
		var top_x := lerpf(-26.0, 26.0, t)
		var bottom_x := lerpf(-37.0, 37.0, t)
		draw_line(Vector2(top_x, -62), Vector2(bottom_x, -29), Color(0, 0, 0, 0.15), 2.0)
	# Chimney with a pale smoke wisp.
	_poly(PackedVector2Array([Vector2(14, -66), Vector2(22, -66), Vector2(22, -52), Vector2(14, -52)]), Color8(128, 118, 108))
	_ellipse(Vector2(20, -74), 5.0, 3.4, Color(0.9, 0.92, 0.94, 0.35))
	_ellipse(Vector2(24, -82), 7.0, 4.4, Color(0.9, 0.92, 0.94, 0.22))

func _draw_tower() -> void:
	_shadow(28.0, 11.0, 0.36)
	# Round-ish stone shaft: lit left flank, shaded right flank.
	_poly(PackedVector2Array([Vector2(-19, 4), Vector2(19, 4), Vector2(17, -74), Vector2(-17, -74)]), Color8(132, 126, 112))
	_poly(PackedVector2Array([Vector2(0, 4), Vector2(19, 4), Vector2(17, -74), Vector2(0, -74)]), Color8(108, 102, 90))
	for row in range(6):
		var y := -12.0 - float(row) * 11.0
		draw_line(Vector2(-18, y), Vector2(18, y), Color(0, 0, 0, 0.16), 1.6)
		var joint_x := -9.0 if row % 2 == 0 else 4.0
		draw_line(Vector2(joint_x, y), Vector2(joint_x, y - 11), Color(0, 0, 0, 0.14), 1.4)
	# Arrow slit + small door at the foot.
	_poly(PackedVector2Array([Vector2(-3, -58), Vector2(3, -58), Vector2(3, -46), Vector2(-3, -46)]), Color8(40, 38, 36))
	draw_line(Vector2(0, -58), Vector2(0, -46), Color8(244, 210, 128), 1.4)
	_poly(PackedVector2Array([Vector2(-6, 4), Vector2(6, 4), Vector2(6, -16), Vector2(-6, -16)]), Color8(64, 44, 28))
	# Crenellated crown under a conical roof.
	_poly(PackedVector2Array([Vector2(-22, -74), Vector2(22, -74), Vector2(20, -84), Vector2(-20, -84)]), Color8(146, 140, 124))
	for merlon_x in [-19.0, -7.0, 5.0, 15.0]:
		_poly(PackedVector2Array([Vector2(merlon_x, -84), Vector2(merlon_x + 7, -84), Vector2(merlon_x + 7, -91), Vector2(merlon_x, -91)]), Color8(146, 140, 124))
	_poly(PackedVector2Array([Vector2(-19, -88), Vector2(19, -88), Vector2(0, -122)]), Color8(104, 66, 54))
	_poly(PackedVector2Array([Vector2(0, -88), Vector2(19, -88), Vector2(0, -122)]), Color8(88, 55, 45))
	draw_line(Vector2(0, -122), Vector2(0, -132), Color8(70, 52, 36), 2.4)
	_poly(PackedVector2Array([Vector2(0, -132), Vector2(11, -128), Vector2(0, -124)]), Color8(178, 62, 50))

func _draw_ruin_wall() -> void:
	_shadow(28.0, 10.0)
	# Broken curtain wall, front face to the south, jagged top.
	_poly(PackedVector2Array([
		Vector2(-30, 4), Vector2(30, 4), Vector2(30, -22), Vector2(18, -30),
		Vector2(8, -24), Vector2(-2, -38), Vector2(-14, -32), Vector2(-22, -42),
		Vector2(-30, -34)]), Color8(122, 116, 102))
	_poly(PackedVector2Array([
		Vector2(0, 4), Vector2(30, 4), Vector2(30, -22), Vector2(18, -30),
		Vector2(8, -24), Vector2(0, -30)]), Color8(100, 94, 82))
	for row in range(3):
		var y := -8.0 - float(row) * 10.0
		draw_line(Vector2(-29, y), Vector2(29, y), Color(0, 0, 0, 0.18), 1.6)
	# Dark window breach + moss and fallen rubble at the foot.
	_poly(PackedVector2Array([Vector2(-16, -14), Vector2(-7, -14), Vector2(-7, -26), Vector2(-11, -30), Vector2(-16, -26)]), Color8(42, 40, 36))
	_ellipse(Vector2(-20, -2), 8.0, 3.6, Color8(86, 104, 62))
	_ellipse(Vector2(16, 2), 6.0, 3.0, Color8(76, 94, 56))
	_poly(PackedVector2Array([Vector2(20, 6), Vector2(28, 0), Vector2(33, 6)]), Color8(110, 104, 92))
	_poly(PackedVector2Array([Vector2(-34, 6), Vector2(-27, 1), Vector2(-22, 6)]), Color8(118, 112, 98))

func _draw_pillar(obelisk: bool) -> void:
	_shadow(15.0, 6.0)
	var height := 66.0 if obelisk else 48.0
	_poly(PackedVector2Array([Vector2(-9, 4), Vector2(9, 4), Vector2(7, -height), Vector2(-7, -height)]), Color8(134, 128, 114))
	_poly(PackedVector2Array([Vector2(0, 4), Vector2(9, 4), Vector2(7, -height), Vector2(0, -height)]), Color8(108, 102, 90))
	_poly(PackedVector2Array([Vector2(-12, 6), Vector2(12, 6), Vector2(10, -2), Vector2(-10, -2)]), Color8(118, 112, 98))
	if obelisk:
		_poly(PackedVector2Array([Vector2(-7, -height), Vector2(7, -height), Vector2(0, -height - 16)]), Color8(152, 146, 130))
		draw_circle(Vector2(0, -height * 0.62), 3.2, Color8(127, 198, 227))
		draw_circle(Vector2(0, -height * 0.62), 1.5, Color8(220, 246, 255))
	else:
		_poly(PackedVector2Array([Vector2(-12, -height), Vector2(12, -height), Vector2(9, -height - 7), Vector2(-9, -height - 7)]), Color8(146, 140, 124))
		draw_line(Vector2(-4, -height + 6), Vector2(2, -height * 0.4), Color(0, 0, 0, 0.22), 1.6)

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
