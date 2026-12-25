class_name OriginalProp
extends Node2D

var prop_kind: String = "tree"
var variant: int = 0

func configure(kind: String, variant_index: int) -> void:
	prop_kind = kind
	variant = posmod(variant_index, 4)
	queue_redraw()

func _draw() -> void:
	if prop_kind == "tree":
		_draw_tree()
	else:
		_draw_obstacle()

func _draw_tree() -> void:
	_pixel(-15, -3, 30, 4, Color(0.035, 0.06, 0.035, 0.40))
	match variant:
		0:
			_draw_round_tree()
		1:
			_draw_conifer()
		2:
			_draw_willow()
		_:
			_draw_broad_tree()
	_draw_roots()

func _draw_round_tree() -> void:
	_pixel(-5, -16, 10, 15, Color8(62, 43, 31))
	_pixel(-3, -17, 3, 14, Color8(126, 83, 47))
	_pixel(1, -14, 2, 11, Color8(78, 54, 34))
	_pixel(-8, -14, 4, 3, Color8(82, 58, 36))
	# Stepped crown silhouette, then separated leaf planes for a layered canopy.
	_pixel(-7, -39, 14, 7, Color8(24, 59, 35))
	_pixel(-12, -34, 24, 8, Color8(24, 59, 35))
	_pixel(-17, -28, 34, 9, Color8(24, 59, 35))
	_pixel(-14, -21, 28, 9, Color8(24, 59, 35))
	_pixel(-8, -16, 16, 6, Color8(24, 59, 35))
	_pixel(-8, -37, 9, 5, Color8(48, 103, 55))
	_pixel(-12, -32, 12, 6, Color8(59, 119, 60))
	_pixel(1, -30, 12, 7, Color8(47, 99, 52))
	_pixel(-14, -25, 11, 6, Color8(53, 110, 57))
	_pixel(3, -23, 14, 7, Color8(48, 99, 50))
	_pixel(-7, -19, 13, 5, Color8(62, 116, 56))
	_pixel(-6, -34, 3, 2, Color8(140, 165, 91))
	_pixel(8, -27, 3, 2, Color8(129, 158, 81))
	_pixel(-11, -22, 3, 2, Color8(120, 153, 76))
	_pixel(2, -18, 3, 2, Color8(128, 156, 78))

func _draw_conifer() -> void:
	_pixel(-4, -15, 8, 14, Color8(65, 45, 30))
	_pixel(-2, -14, 3, 12, Color8(135, 91, 49))
	for layer in range(5):
		var y := -39 + layer * 5
		var half_width := 6 + layer * 3
		_pixel(-half_width - 1, y + 1, half_width * 2 + 2, 5, Color8(22, 53, 34))
		_pixel(-half_width, y, half_width * 2, 4, Color8(32, 83 + layer * 3, 47))
		_pixel(-half_width + 3, y + 1, 5, 2, Color8(68, 126, 63))
	_pixel(-3, -37, 3, 2, Color8(125, 160, 84))
	_pixel(5, -22, 3, 2, Color8(106, 145, 70))

func _draw_willow() -> void:
	_pixel(-4, -20, 8, 19, Color8(65, 48, 33))
	_pixel(-2, -19, 3, 17, Color8(135, 92, 50))
	_pixel(-11, -34, 22, 8, Color8(25, 57, 34))
	_pixel(-15, -29, 30, 9, Color8(25, 57, 34))
	_pixel(-13, -23, 26, 7, Color8(25, 57, 34))
	_pixel(-8, -36, 16, 6, Color8(62, 116, 61))
	_pixel(-13, -31, 13, 6, Color8(74, 128, 65))
	_pixel(1, -30, 12, 6, Color8(50, 102, 55))
	_pixel(-10, -24, 10, 5, Color8(64, 117, 58))
	_pixel(4, -25, 8, 5, Color8(57, 108, 54))
	# Hanging leaf strands make this silhouette distinct from the round crown.
	_pixel(-13, -23, 2, 10, Color8(55, 101, 50))
	_pixel(-8, -21, 2, 12, Color8(82, 129, 58))
	_pixel(5, -21, 2, 11, Color8(61, 110, 50))
	_pixel(10, -22, 2, 9, Color8(81, 125, 56))

func _draw_broad_tree() -> void:
	_pixel(-6, -17, 12, 16, Color8(67, 47, 32))
	_pixel(-3, -16, 3, 14, Color8(136, 94, 52))
	_pixel(-12, -35, 24, 9, Color8(23, 57, 34))
	_pixel(-18, -29, 36, 10, Color8(23, 57, 34))
	_pixel(-16, -22, 32, 8, Color8(23, 57, 34))
	_pixel(-11, -34, 12, 6, Color8(62, 115, 58))
	_pixel(2, -32, 12, 7, Color8(49, 101, 51))
	_pixel(-15, -26, 12, 6, Color8(72, 127, 64))
	_pixel(3, -24, 15, 6, Color8(55, 109, 54))
	_pixel(-7, -20, 13, 4, Color8(70, 125, 60))
	_pixel(-12, -30, 3, 2, Color8(149, 171, 92))
	_pixel(9, -27, 3, 2, Color8(127, 156, 79))

func _draw_roots() -> void:
	_pixel(-8, -3, 6, 2, Color8(87, 59, 35))
	_pixel(2, -3, 7, 2, Color8(87, 59, 35))
	_pixel(-9, -2, 5, 1, Color8(113, 79, 43))
	_pixel(4, -2, 5, 1, Color8(113, 79, 43))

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
