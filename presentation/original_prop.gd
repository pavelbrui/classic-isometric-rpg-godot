class_name OriginalProp
extends Node2D

# These project-owned tree sprites are reused as foliage texture, cropped before
# the visible trunk so the map reads as a canopy from directly overhead.
const TREE_TEXTURES := [
	preload("res://assets/original/trees/oak.png"),
	preload("res://assets/original/trees/pine.png"),
	preload("res://assets/original/trees/willow.png"),
	preload("res://assets/original/trees/autumn.png"),
]
const CANOPY_FRACTIONS := [0.56, 0.66, 0.55, 0.56]

var prop_kind: String = "tree"
var variant: int = 0

func configure(kind: String, variant_index: int) -> void:
	prop_kind = kind
	variant = posmod(variant_index, 4)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	queue_redraw()

func _draw() -> void:
	if prop_kind == "tree":
		_draw_tree()
	else:
		_draw_obstacle()

func _draw_tree() -> void:
	_ellipse(Vector2(1, 3), 19.0, 13.0, Color(0.025, 0.035, 0.02, 0.34))
	var image: Texture2D = TREE_TEXTURES[variant]
	var image_size := image.get_size()
	var source_height := floorf(image_size.y * float(CANOPY_FRACTIONS[variant]))
	var canopy_size := Vector2(38.0, 33.0) if variant != 1 else Vector2(31.0, 36.0)
	draw_texture_rect_region(image, Rect2(-canopy_size * 0.5, canopy_size), Rect2(0.0, 0.0, image_size.x, source_height), Color.WHITE, false, true)
	# A tiny central knot anchors the crown without exposing a side-view trunk.
	_ellipse(Vector2(0, 3), 2.4, 1.8, Color(0.035, 0.065, 0.035, 0.55))
	_ellipse(Vector2(-0.7, 2.4), 0.9, 0.7, Color8(111, 99, 57, 190))

func _draw_obstacle() -> void:
	_ellipse(Vector2(1, 3), 14.0, 8.0, Color(0.035, 0.045, 0.04, 0.38))
	match variant:
		0:
			_draw_boulder()
		1:
			_draw_stone_pile()
		2:
			_draw_stump()
		_:
			_draw_crystal()

func _draw_boulder() -> void:
	_poly(PackedVector2Array([
		Vector2(-11, -2), Vector2(-8, -8), Vector2(-2, -10), Vector2(5, -8),
		Vector2(10, -3), Vector2(8, 5), Vector2(2, 8), Vector2(-7, 6)
	]), Color8(47, 57, 51))
	_poly(PackedVector2Array([
		Vector2(-8, -2), Vector2(-6, -7), Vector2(-1, -8), Vector2(4, -6),
		Vector2(7, -2), Vector2(5, 3), Vector2(0, 6), Vector2(-5, 4)
	]), Color8(112, 125, 101))
	_poly(PackedVector2Array([Vector2(-6, -3), Vector2(-4, -6), Vector2(1, -7), Vector2(3, -4), Vector2(-1, -2)]), Color8(157, 163, 126))

func _draw_stone_pile() -> void:
	_ellipse(Vector2(-6, 0), 6.0, 4.5, Color8(73, 84, 73))
	_ellipse(Vector2(3, 2), 7.0, 4.8, Color8(55, 65, 57))
	_ellipse(Vector2(-1, -4), 6.5, 5.0, Color8(94, 105, 86))
	_ellipse(Vector2(-2, -5), 2.2, 1.3, Color8(161, 164, 127))
	_ellipse(Vector2(5, -1), 1.6, 1.0, Color8(148, 157, 121))

func _draw_stump() -> void:
	_ellipse(Vector2(0, 2), 9.0, 7.0, Color8(65, 47, 34))
	_ellipse(Vector2(-1, 0), 7.5, 6.0, Color8(126, 85, 48))
	_ellipse(Vector2(-1, -1), 5.8, 4.6, Color8(183, 145, 80))
	_ellipse(Vector2(-1, -1), 3.7, 2.8, Color8(143, 103, 59))
	_ellipse(Vector2(-2, -2), 1.5, 1.1, Color8(208, 171, 99))
	_poly(PackedVector2Array([Vector2(6, -7), Vector2(10, -5), Vector2(7, -2)]), Color8(50, 92, 50))

func _draw_crystal() -> void:
	_poly(PackedVector2Array([Vector2(-12, 1), Vector2(-8, -8), Vector2(-4, -3), Vector2(-2, -12), Vector2(2, -5), Vector2(8, -9), Vector2(11, 1), Vector2(5, 7), Vector2(-5, 7)]), Color8(36, 77, 87))
	_poly(PackedVector2Array([Vector2(-9, 0), Vector2(-7, -6), Vector2(-5, -2), Vector2(-3, 2)]), Color8(74, 151, 164))
	_poly(PackedVector2Array([Vector2(-1, -1), Vector2(-2, -9), Vector2(1, -5), Vector2(3, 4)]), Color8(132, 198, 192))
	_poly(PackedVector2Array([Vector2(4, -1), Vector2(8, -6), Vector2(9, 0), Vector2(5, 4)]), Color8(70, 139, 153))
	_poly(PackedVector2Array([Vector2(-2, -7), Vector2(-1, -10), Vector2(0, -7)]), Color8(207, 229, 201))

func _ellipse(center: Vector2, radius_x: float, radius_y: float, color: Color) -> void:
	var points := PackedVector2Array()
	for index in range(24):
		var angle := TAU * float(index) / 24.0
		points.append(center + Vector2(cos(angle) * radius_x, sin(angle) * radius_y))
	draw_colored_polygon(points, color)

func _poly(points: PackedVector2Array, color: Color) -> void:
	draw_colored_polygon(points, color)
