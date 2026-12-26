class_name OriginalProp
extends Node2D

# Original tree sprites generated and refined specifically for this project.
# Their ground anchor remains the decor cell; they do not affect collision/pathfinding.
const TREE_TEXTURES := [
	preload("res://assets/original/trees/oak.png"),
	preload("res://assets/original/trees/pine.png"),
	preload("res://assets/original/trees/willow.png"),
	preload("res://assets/original/trees/autumn.png"),
]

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
	# The broad, low shadow is visual only; sprite feet stay on the cell origin.
	draw_colored_polygon(PackedVector2Array([
		Vector2(-26, -1), Vector2(-16, -6), Vector2(12, -7),
		Vector2(28, -2), Vector2(18, 3), Vector2(-12, 4)
	]), Color(0.025, 0.035, 0.02, 0.25))
	var image: Texture2D = TREE_TEXTURES[variant]
	var image_size := image.get_size()
	draw_texture(image, Vector2(-floorf(image_size.x / 2.0), -image_size.y))

func _draw_obstacle() -> void:
	_pixel(-13, -3, 26, 4, Color(0.035, 0.045, 0.04, 0.45))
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
	_pixel(-9, -12, 18, 10, Color8(52, 61, 55))
	_pixel(-7, -17, 14, 8, Color8(62, 72, 63))
	_pixel(-4, -20, 9, 5, Color8(72, 82, 69))
	_pixel(-6, -16, 10, 7, Color8(135, 143, 113))
	_pixel(-3, -19, 6, 4, Color8(164, 165, 128))
	_pixel(4, -12, 5, 4, Color8(79, 93, 69))
	_pixel(-9, -5, 6, 2, Color8(42, 52, 47))

func _draw_stone_pile() -> void:
	_pixel(-12, -8, 10, 7, Color8(57, 66, 57))
	_pixel(-9, -13, 7, 7, Color8(80, 91, 77))
	_pixel(-2, -8, 11, 7, Color8(54, 62, 54))
	_pixel(1, -15, 9, 9, Color8(70, 81, 68))
	_pixel(-5, -17, 8, 8, Color8(93, 103, 84))
	_pixel(-8, -12, 4, 2, Color8(161, 164, 127))
	_pixel(2, -14, 3, 2, Color8(151, 157, 120))

func _draw_stump() -> void:
	_pixel(-9, -7, 18, 6, Color8(62, 45, 32))
	_pixel(-7, -15, 14, 9, Color8(93, 63, 38))
	_pixel(-5, -19, 10, 5, Color8(112, 76, 42))
	_pixel(-4, -18, 7, 2, Color8(176, 142, 78))
	_pixel(-2, -15, 5, 6, Color8(124, 83, 45))
	_pixel(-11, -7, 4, 3, Color8(77, 54, 33))
	_pixel(7, -8, 5, 4, Color8(77, 54, 33))
	_pixel(5, -20, 3, 3, Color8(39, 83, 47))
	_pixel(-8, -16, 3, 3, Color8(47, 93, 50))

func _draw_crystal() -> void:
	_pixel(-9, -5, 18, 3, Color8(47, 57, 54))
	_pixel(-10, -13, 7, 9, Color8(47, 111, 126))
	_pixel(-8, -20, 5, 8, Color8(63, 145, 160))
	_pixel(-6, -24, 3, 5, Color8(137, 200, 194))
	_pixel(-2, -14, 8, 10, Color8(44, 100, 119))
	_pixel(0, -21, 5, 8, Color8(83, 168, 178))
	_pixel(2, -24, 2, 4, Color8(181, 220, 205))
	_pixel(6, -9, 5, 6, Color8(52, 122, 134))
	_pixel(-9, -17, 2, 5, Color8(118, 188, 190))

func _pixel(x: int, y: int, width: int, height: int, color: Color) -> void:
	draw_rect(Rect2(Vector2(x, y), Vector2(width, height)), color)
