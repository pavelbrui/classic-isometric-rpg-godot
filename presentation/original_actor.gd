class_name OriginalActor
extends Node2D

var unit_id: String = ""
var unit_kind: String = "hero"

func configure(unit: Variant) -> void:
	unit_id = str(unit.get("id"))
	unit_kind = str(unit.get("kind"))
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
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
	var skin := Color8(203, 164, 127)
	var broad := false
	match unit_id:
		"hero_lyra":
			coat = Color8(39, 91, 107)
			trim = Color8(215, 181, 97)
			hair = Color8(78, 44, 31)
			cloth = Color8(54, 64, 69)
			accent = Color8(95, 166, 171)
			skin = Color8(215, 171, 132)
		"hero_bram":
			coat = Color8(126, 77, 43)
			trim = Color8(205, 167, 82)
			hair = Color8(101, 59, 32)
			cloth = Color8(81, 83, 71)
			accent = Color8(157, 153, 126)
			skin = Color8(183, 139, 103)
			broad = true
		"hero_nyx":
			coat = Color8(67, 54, 91)
			trim = Color8(169, 142, 204)
			hair = Color8(41, 35, 50)
			cloth = Color8(55, 48, 65)
			accent = Color8(135, 109, 181)
			skin = Color8(186, 151, 126)
		"npc_tamsin":
			coat = Color8(108, 111, 58)
			trim = Color8(204, 183, 101)
			hair = Color8(133, 73, 39)
			cloth = Color8(80, 83, 55)
			accent = Color8(171, 157, 88)
			skin = Color8(211, 166, 119)
		"npc_milo":
			coat = Color8(126, 66, 48)
			trim = Color8(210, 170, 98)
			hair = Color8(80, 51, 38)
			cloth = Color8(91, 81, 59)
			accent = Color8(188, 138, 67)
			skin = Color8(201, 157, 116)

	_ellipse(Vector2(0, 3), 11.0 if broad else 9.0, 4.5, Color(0.025, 0.035, 0.03, 0.56))
	# Cloak and shoulders are laid out as a plan view: head at north, boots at south.
	var body_width := 8.0 if broad else 6.8
	_poly(PackedVector2Array([
		Vector2(-body_width, -3), Vector2(-body_width + 1, -8), Vector2(-3, -12),
		Vector2(3, -12), Vector2(body_width - 1, -8), Vector2(body_width, -3),
		Vector2(5, 5), Vector2(-5, 5)
	]), Color8(32, 36, 34))
	_poly(PackedVector2Array([
		Vector2(-body_width + 1, -3), Vector2(-body_width, -7), Vector2(-3, -10),
		Vector2(3, -10), Vector2(body_width, -6), Vector2(body_width - 1, -2),
		Vector2(4, 4), Vector2(-4, 4)
	]), coat)
	_poly(PackedVector2Array([Vector2(-4, -4), Vector2(-2, -8), Vector2(2, -8), Vector2(4, -4), Vector2(3, 3), Vector2(-3, 3)]), cloth)
	_poly(PackedVector2Array([Vector2(-2, -7), Vector2(0, -9), Vector2(2, -7), Vector2(1, 0), Vector2(-1, 0)]), accent.darkened(0.10))
	# Short arm/gear marks read as limbs and equipment without showing a frontal pose.
	_poly(PackedVector2Array([Vector2(-body_width, -6), Vector2(-body_width - 3, -3), Vector2(-5, 0), Vector2(-4, -3)]), coat.darkened(0.22))
	_poly(PackedVector2Array([Vector2(body_width, -6), Vector2(body_width + 3, -3), Vector2(5, 0), Vector2(4, -3)]), coat.lightened(0.08))
	_poly(PackedVector2Array([Vector2(-4, 4), Vector2(-1, 4), Vector2(-2, 8), Vector2(-5, 8)]), Color8(44, 38, 33))
	_poly(PackedVector2Array([Vector2(1, 4), Vector2(4, 4), Vector2(5, 8), Vector2(2, 8)]), Color8(44, 38, 33))
	_poly(PackedVector2Array([Vector2(-2, -2), Vector2(0, -3), Vector2(2, -2), Vector2(0, 1)]), trim)
	_poly(PackedVector2Array([Vector2(-3, -8), Vector2(0, -10), Vector2(3, -8), Vector2(2, -6), Vector2(-2, -6)]), skin.darkened(0.08))
	_ellipse(Vector2(0, -9), 4.2, 3.6, hair)
	_ellipse(Vector2(0, -8), 2.3, 1.5, skin)
	_poly(PackedVector2Array([Vector2(-3, -10), Vector2(-2, -12), Vector2(2, -12), Vector2(3, -10), Vector2(1, -9), Vector2(-2, -9)]), hair.lightened(0.05))
	if unit_id == "hero_bram":
		_ellipse(Vector2(-7, -3), 3.2, 3.2, Color8(116, 124, 117))
		_ellipse(Vector2(-7, -3), 1.8, 1.8, Color8(196, 188, 149))
	elif unit_id == "hero_lyra" or unit_id == "npc_tamsin":
		_poly(PackedVector2Array([Vector2(7, -8), Vector2(10, -10), Vector2(11, 7), Vector2(9, 8)]), Color8(102, 72, 44))
		_ellipse(Vector2(10, -10), 2.0, 2.0, accent.lightened(0.20))
	elif unit_id == "hero_nyx":
		_ellipse(Vector2(7, -4), 3.2, 3.2, Color8(100, 72, 134))
		_ellipse(Vector2(7, -4), 1.4, 1.4, Color8(223, 198, 244))
	elif unit_id == "npc_milo":
		_poly(PackedVector2Array([Vector2(-8, -1), Vector2(-11, 0), Vector2(-10, 5), Vector2(-6, 4)]), Color8(104, 70, 44))
		_poly(PackedVector2Array([Vector2(-9, 0), Vector2(-10, 1), Vector2(-9, 3), Vector2(-8, 1)]), trim)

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
	_ellipse(Vector2(0, 3), 13.0, 5.0, Color(0.025, 0.035, 0.03, 0.60))
	_ellipse(Vector2(0, -1), 10.5, 7.0, Color8(54, 37, 30))
	_ellipse(Vector2(0, -1), 8.0, 5.2, Color8(139, 73, 41))
	_ellipse(Vector2(0, -7), 5.2, 4.4, Color8(176, 96, 48))
	_poly(PackedVector2Array([Vector2(-2, -10), Vector2(-5, -14), Vector2(-3, -7)]), Color8(55, 39, 32))
	_poly(PackedVector2Array([Vector2(2, -10), Vector2(5, -14), Vector2(3, -7)]), Color8(55, 39, 32))
	for paw in [Vector2(-7, -3), Vector2(7, -3), Vector2(-6, 4), Vector2(6, 4)]:
		_ellipse(paw, 2.7, 2.0, Color8(75, 51, 37))
	_ellipse(Vector2(-2, -8), 1.0, 0.8, Color8(245, 193, 83))
	_ellipse(Vector2(2, -8), 1.0, 0.8, Color8(245, 193, 83))
	_poly(PackedVector2Array([Vector2(-2, -5), Vector2(0, -3), Vector2(2, -5)]), Color8(56, 35, 29))

func _draw_mossling() -> void:
	_ellipse(Vector2(0, 3), 11.0, 4.6, Color(0.025, 0.04, 0.03, 0.58))
	_ellipse(Vector2(0, 0), 9.0, 8.5, Color8(39, 70, 42))
	_ellipse(Vector2(0, -1), 7.2, 6.8, Color8(79, 126, 57))
	_ellipse(Vector2(0, -2), 4.6, 4.0, Color8(111, 151, 63))
	for mark in [Vector2(-4, -4), Vector2(3, -5), Vector2(5, 1), Vector2(-3, 3)]:
		_ellipse(mark, 1.5, 1.1, Color8(151, 176, 86))
	_ellipse(Vector2(-2, 6), 1.4, 1.5, Color8(61, 98, 49))
	_ellipse(Vector2(3, 6), 1.4, 1.5, Color8(61, 98, 49))
	_ellipse(Vector2(-2, 2), 0.9, 0.9, Color8(247, 205, 95))
	_ellipse(Vector2(2, 2), 0.9, 0.9, Color8(247, 205, 95))

func _draw_wisp() -> void:
	_ellipse(Vector2(0, 2), 11.0, 4.5, Color(0.035, 0.07, 0.09, 0.43))
	_ellipse(Vector2(0, 0), 10.0, 8.5, Color(0.17, 0.50, 0.64, 0.35))
	_ellipse(Vector2(0, -1), 7.0, 6.0, Color8(48, 119, 150))
	_ellipse(Vector2(0, -1), 4.3, 3.6, Color8(102, 178, 183))
	_ellipse(Vector2(-2, -3), 1.4, 1.1, Color8(205, 230, 199))
	_ellipse(Vector2(3, 2), 1.1, 1.0, Color8(185, 224, 206))
	for mote in [Vector2(-11, -5), Vector2(10, -7), Vector2(-9, 8), Vector2(9, 7)]:
		_ellipse(mote, 1.1, 1.1, Color8(137, 214, 205))

func _draw_briar_guard() -> void:
	_ellipse(Vector2(0, 3), 12.0, 5.0, Color(0.025, 0.035, 0.03, 0.60))
	_ellipse(Vector2(0, 0), 10.0, 8.5, Color8(39, 54, 35))
	_ellipse(Vector2(0, -1), 7.0, 6.2, Color8(96, 104, 57))
	_ellipse(Vector2(0, 1), 3.5, 3.2, Color8(125, 131, 67))
	for thorn in [Vector2(-10, -5), Vector2(10, -5), Vector2(-8, 7), Vector2(8, 7), Vector2(0, -10)]:
		_poly(PackedVector2Array([thorn, thorn + Vector2(-1.5, -3.0), thorn + Vector2(2.0, -1.0)]), Color8(56, 71, 40))
	_ellipse(Vector2(-2, -2), 1.0, 0.9, Color8(245, 207, 91))
	_ellipse(Vector2(2, -2), 1.0, 0.9, Color8(245, 207, 91))
	_poly(PackedVector2Array([Vector2(-1, 2), Vector2(1, 2), Vector2(0, 5)]), Color8(190, 113, 63))

func _ellipse(center: Vector2, radius_x: float, radius_y: float, color: Color) -> void:
	var points := PackedVector2Array()
	for index in range(24):
		var angle := TAU * float(index) / 24.0
		points.append(center + Vector2(cos(angle) * radius_x, sin(angle) * radius_y))
	draw_colored_polygon(points, color)

func _poly(points: PackedVector2Array, color: Color) -> void:
	draw_colored_polygon(points, color)
