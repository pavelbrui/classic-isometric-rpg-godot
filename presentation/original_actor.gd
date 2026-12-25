class_name OriginalActor
extends Node2D

var unit_id: String = ""
var unit_kind: String = "hero"

func configure(unit: Variant) -> void:
	unit_id = str(unit.get("id"))
	unit_kind = str(unit.get("kind"))
	queue_redraw()

func _draw() -> void:
	if unit_kind == "enemy":
		_draw_enemy()
	else:
		_draw_humanoid()

func _draw_humanoid() -> void:
	var coat := Color8(57, 105, 111)
	var trim := Color8(190, 154, 83)
	var hair := Color8(82, 52, 36)
	var cloth := Color8(72, 57, 47)
	var accent := Color8(129, 167, 152)
	var broad := false
	match unit_id:
		"hero_lyra":
			coat = Color8(39, 91, 107)
			trim = Color8(215, 181, 97)
			hair = Color8(78, 44, 31)
			cloth = Color8(54, 64, 69)
			accent = Color8(95, 166, 171)
		"hero_bram":
			coat = Color8(126, 77, 43)
			trim = Color8(205, 167, 82)
			hair = Color8(101, 59, 32)
			cloth = Color8(81, 83, 71)
			accent = Color8(157, 153, 126)
			broad = true
		"hero_nyx":
			coat = Color8(67, 54, 91)
			trim = Color8(169, 142, 204)
			hair = Color8(41, 35, 50)
			cloth = Color8(55, 48, 65)
			accent = Color8(135, 109, 181)
		"npc_tamsin":
			coat = Color8(108, 111, 58)
			trim = Color8(204, 183, 101)
			hair = Color8(133, 73, 39)
			cloth = Color8(80, 83, 55)
			accent = Color8(171, 157, 88)
		"npc_milo":
			coat = Color8(126, 66, 48)
			trim = Color8(210, 170, 98)
			hair = Color8(80, 51, 38)
			cloth = Color8(91, 81, 59)
			accent = Color8(188, 138, 67)

	_pixel(-8, 0, 16, 4, Color(0.035, 0.05, 0.045, 0.55))
	# Cloak or pack silhouette sits behind the figure.
	if unit_id == "hero_lyra" or unit_id == "hero_nyx":
		_pixel(-7, -25, 14, 16, Color8(35, 47, 53))
		_pixel(-9, -14, 18, 6, coat.darkened(0.22))
		_pixel(-6, -24, 2, 14, coat.lightened(0.10))
	elif unit_id == "npc_milo":
		_pixel(4, -25, 7, 15, Color8(93, 62, 37))
		_pixel(5, -27, 6, 7, Color8(155, 112, 62))
	elif unit_id == "hero_bram":
		_pixel(-10, -22, 5, 12, Color8(111, 70, 43))
		_pixel(-9, -23, 4, 7, Color8(161, 129, 78))

	# Boots, legs and an outlined coat form a readable, compact sprite silhouette.
	_pixel(-6, -8, 5, 7, cloth.darkened(0.23))
	_pixel(2, -8, 5, 7, cloth.darkened(0.23))
	_pixel(-7, -3, 7, 4, Color8(48, 39, 33))
	_pixel(1, -3, 7, 4, Color8(48, 39, 33))
	_pixel(-8 if broad else -7, -25, 16 if broad else 14, 18, Color8(39, 38, 34))
	_pixel(-6 if broad else -5, -23, 12 if broad else 10, 14, coat)
	_pixel(-5, -22, 3, 11, coat.lightened(0.15))
	_pixel(2, -21, 3, 9, coat.darkened(0.12))
	_pixel(-5, -12, 10, 2, trim.darkened(0.12))
	_pixel(-1, -13, 3, 3, trim)
	_pixel(-8, -23, 4, 7, Color8(45, 42, 38))
	_pixel(4, -23, 4, 7, Color8(45, 42, 38))
	_pixel(-7, -22, 3, 5, accent)
	_pixel(5, -22, 2, 5, coat.lightened(0.12))
	if broad:
		_pixel(-9, -24, 6, 6, Color8(132, 143, 139))
		_pixel(-8, -23, 3, 2, Color8(197, 190, 148))
	else:
		_pixel(-6, -23, 12, 2, trim.darkened(0.18))

	# Face, hair and hood/cap use different silhouettes for each named character.
	_pixel(-4, -32, 9, 9, Color8(43, 38, 34))
	_pixel(-3, -31, 7, 7, Color8(203, 164, 127))
	_pixel(-3, -31, 7, 2, hair)
	_pixel(-4, -30, 2, 6, hair)
	_pixel(3, -29, 2, 4, hair.darkened(0.10))
	_pixel(-2, -26, 1, 1, Color8(55, 45, 38))
	_pixel(2, -26, 1, 1, Color8(55, 45, 38))
	_pixel(-2, -24, 4, 1, Color8(146, 94, 73))
	if unit_id == "hero_nyx":
		_pixel(-5, -33, 12, 4, Color8(48, 40, 68))
		_pixel(-6, -30, 3, 7, Color8(48, 40, 68))
		_pixel(2, -31, 6, 3, Color8(48, 40, 68))
		_pixel(-2, -27, 1, 1, Color8(189, 166, 234))
	elif unit_id == "hero_lyra":
		_pixel(-4, -34, 10, 4, Color8(45, 68, 74))
		_pixel(-6, -31, 3, 8, Color8(45, 68, 74))
		_pixel(1, -33, 7, 3, Color8(45, 68, 74))
		_pixel(-1, -34, 3, 2, trim)
	elif unit_id == "hero_bram":
		_pixel(-5, -33, 11, 4, Color8(102, 66, 41))
		_pixel(-5, -30, 2, 7, Color8(102, 66, 41))
		_pixel(2, -30, 3, 7, Color8(102, 66, 41))
		_pixel(-5, -34, 11, 2, Color8(147, 143, 119))
	elif unit_id == "npc_tamsin":
		_pixel(-6, -34, 13, 4, Color8(140, 109, 55))
		_pixel(-4, -37, 9, 4, Color8(165, 127, 65))
		_pixel(-4, -38, 8, 2, Color8(205, 175, 106))
		_pixel(0, -33, 2, 2, trim)
	elif unit_id == "npc_milo":
		_pixel(-5, -34, 11, 4, Color8(103, 57, 42))
		_pixel(-4, -36, 9, 3, Color8(155, 93, 53))
		_pixel(-2, -37, 5, 2, Color8(202, 157, 78))

	_draw_held_item(trim, accent)

func _draw_held_item(trim: Color, accent: Color) -> void:
	match unit_id:
		"hero_lyra":
			_pixel(9, -23, 2, 26, Color8(105, 76, 48))
			_pixel(8, -28, 4, 6, Color8(123, 207, 212))
			_pixel(9, -30, 2, 3, Color8(221, 233, 197))
			_pixel(8, -3, 4, 2, trim)
		"hero_bram":
			_pixel(9, -26, 2, 23, Color8(118, 126, 119))
			_pixel(7, -29, 6, 4, Color8(183, 181, 148))
			_pixel(-12, -17, 5, 10, Color8(115, 71, 40))
			_pixel(-11, -16, 3, 7, trim)
		"hero_nyx":
			_pixel(9, -20, 2, 16, Color8(184, 178, 183))
			_pixel(8, -23, 4, 4, accent)
			_pixel(-10, -17, 2, 13, Color8(164, 156, 176))
		"npc_tamsin":
			_pixel(9, -31, 2, 34, Color8(103, 76, 48))
			_pixel(8, -34, 4, 4, Color8(163, 186, 114))
			_pixel(7, -20, 6, 4, trim)
		"npc_milo":
			_pixel(-10, -21, 4, 11, Color8(117, 88, 51))
			_pixel(-11, -23, 7, 4, Color8(193, 161, 87))

func _draw_enemy() -> void:
	match unit_id:
		"enemy_ashfang":
			_draw_ashfang()
		"enemy_mossling":
			_draw_mossling()
		"enemy_wisp":
			_draw_wisp()
		_:
			_draw_briar_guard()

func _draw_ashfang() -> void:
	_pixel(-12, 0, 24, 4, Color(0.035, 0.05, 0.045, 0.6))
	_pixel(-10, -16, 20, 13, Color8(51, 38, 32))
	_pixel(-8, -19, 16, 14, Color8(128, 66, 39))
	_pixel(-5, -22, 12, 11, Color8(164, 88, 47))
	_pixel(-12, -14, 7, 6, Color8(111, 55, 36))
	_pixel(5, -17, 8, 7, Color8(102, 51, 34))
	_pixel(-10, -5, 5, 8, Color8(70, 49, 36))
	_pixel(-2, -5, 5, 8, Color8(70, 49, 36))
	_pixel(6, -6, 5, 8, Color8(70, 49, 36))
	_pixel(-8, -18, 5, 4, Color8(191, 118, 57))
	_pixel(-3, -18, 6, 4, Color8(140, 68, 41))
	_pixel(5, -17, 5, 3, Color8(195, 137, 71))
	_pixel(-6, -26, 4, 9, Color8(44, 39, 33))
	_pixel(-5, -29, 3, 5, Color8(188, 179, 137))
	_pixel(3, -25, 4, 7, Color8(44, 39, 33))
	_pixel(4, -28, 3, 5, Color8(188, 179, 137))
	_pixel(7, -15, 3, 2, Color8(243, 196, 92))
	_pixel(11, -14, 3, 3, Color8(81, 43, 32))
	_pixel(-9, -2, 4, 2, Color8(205, 183, 132))
	_pixel(7, -2, 4, 2, Color8(205, 183, 132))

func _draw_mossling() -> void:
	_pixel(-9, 0, 18, 3, Color(0.035, 0.05, 0.045, 0.55))
	_pixel(-8, -16, 16, 15, Color8(36, 60, 41))
	_pixel(-7, -15, 14, 12, Color8(80, 125, 57))
	_pixel(-5, -12, 10, 8, Color8(111, 151, 63))
	_pixel(-8, -20, 16, 5, Color8(39, 73, 43))
	_pixel(-10, -24, 20, 7, Color8(40, 80, 46))
	_pixel(-6, -27, 12, 5, Color8(52, 99, 53))
	_pixel(-3, -30, 6, 5, Color8(60, 112, 58))
	_pixel(-3, -12, 2, 2, Color8(247, 205, 95))
	_pixel(3, -12, 2, 2, Color8(247, 205, 95))
	_pixel(-2, -8, 5, 2, Color8(54, 83, 46))
	_pixel(-13, -8, 5, 2, Color8(98, 133, 66))
	_pixel(8, -10, 5, 2, Color8(98, 133, 66))
	_pixel(-7, -28, 3, 3, Color8(139, 165, 81))
	_pixel(3, -24, 3, 2, Color8(146, 174, 85))

func _draw_wisp() -> void:
	_pixel(-12, -1, 24, 4, Color(0.04, 0.08, 0.10, 0.42))
	_pixel(-8, -28, 16, 20, Color(0.22, 0.66, 0.77, 0.14))
	_pixel(-6, -25, 12, 15, Color8(43, 115, 149))
	_pixel(-4, -27, 8, 16, Color8(82, 169, 183))
	_pixel(-2, -30, 5, 7, Color8(152, 206, 195))
	_pixel(-3, -20, 7, 7, Color8(205, 221, 185))
	_pixel(-1, -18, 3, 3, Color8(243, 232, 181))
	_pixel(-2, -25, 1, 2, Color8(42, 72, 87))
	_pixel(2, -25, 1, 2, Color8(42, 72, 87))
	_pixel(-12, -23, 3, 3, Color8(73, 167, 188))
	_pixel(10, -15, 3, 3, Color8(119, 205, 197))
	_pixel(-9, -12, 2, 2, Color8(166, 222, 197))
	_pixel(7, -29, 2, 2, Color8(151, 224, 207))
	_pixel(-1, -34, 2, 3, Color8(189, 230, 199))

func _draw_briar_guard() -> void:
	_pixel(-11, 0, 22, 4, Color(0.035, 0.05, 0.045, 0.6))
	_pixel(-7, -24, 14, 24, Color8(38, 53, 39))
	_pixel(-5, -22, 10, 19, Color8(91, 95, 53))
	_pixel(-8, -22, 5, 10, Color8(67, 83, 47))
	_pixel(4, -19, 5, 9, Color8(67, 83, 47))
	_pixel(-4, -30, 8, 9, Color8(71, 80, 52))
	_pixel(-2, -28, 4, 5, Color8(149, 151, 89))
	_pixel(-3, -26, 2, 2, Color8(245, 207, 91))
	_pixel(3, -26, 2, 2, Color8(245, 207, 91))
	_pixel(-8, -33, 3, 10, Color8(54, 69, 40))
	_pixel(-11, -36, 4, 6, Color8(115, 119, 70))
	_pixel(5, -34, 3, 11, Color8(54, 69, 40))
	_pixel(7, -38, 4, 7, Color8(115, 119, 70))
	_pixel(-9, -8, 5, 9, Color8(68, 72, 45))
	_pixel(4, -7, 5, 8, Color8(68, 72, 45))
	_pixel(-10, -4, 5, 3, Color8(178, 144, 73))
	_pixel(5, -3, 5, 3, Color8(178, 144, 73))
	_pixel(1, -18, 2, 5, Color8(191, 115, 63))
	_pixel(-6, -14, 3, 5, Color8(125, 135, 72))

func _pixel(x: int, y: int, width: int, height: int, color: Color) -> void:
	draw_rect(Rect2(Vector2(x, y), Vector2(width, height)), color)
