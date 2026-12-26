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

# Every mark is deliberately made from integer rectangles: this keeps the
# sprites crisp at the 64x32 isometric tile scale and leaves the origin at the
# actor's feet (y = 0).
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

	_pixel(-9, -1, 18, 4, Color(0.025, 0.035, 0.04, 0.62))
	_pixel(-6, 0, 5, 2, Color(0.02, 0.025, 0.025, 0.35))
	_pixel(3, 0, 5, 2, Color(0.02, 0.025, 0.025, 0.35))

	# Back silhouette: cape, satchel, or shoulder roll gives each body a
	# readable asymmetry without expanding beyond a small tile footprint.
	if unit_id == "hero_lyra" or unit_id == "hero_nyx":
		_pixel(-8, -26, 16, 17, Color8(29, 36, 43))
		_pixel(-10, -17, 3, 10, Color8(30, 39, 43))
		_pixel(-7, -25, 12, 14, coat.darkened(0.28))
		_pixel(-5, -24, 3, 12, coat.lightened(0.12))
		_pixel(5, -22, 3, 13, coat.darkened(0.18))
		_pixel(-7, -11, 14, 3, coat.darkened(0.40))
	elif unit_id == "npc_milo":
		_pixel(4, -25, 8, 16, Color8(70, 48, 34))
		_pixel(5, -27, 6, 7, Color8(155, 112, 62))
		_pixel(6, -25, 4, 4, Color8(197, 143, 73))
		_pixel(4, -11, 8, 3, Color8(57, 43, 35))
	elif unit_id == "hero_bram":
		_pixel(-11, -22, 6, 13, Color8(91, 55, 37))
		_pixel(-10, -23, 5, 8, Color8(161, 129, 78))
		_pixel(-9, -21, 3, 5, Color8(196, 158, 87))

	# Boots and separated legs establish the same grounded stance for every
	# humanoid, with a heavier stance for Bram.
	var leg_left := -7 if broad else -6
	var leg_right := 2 if broad else 2
	_pixel(leg_left, -10, 6, 9, Color8(39, 37, 36))
	_pixel(leg_left + 1, -9, 4, 7, cloth.darkened(0.18))
	_pixel(leg_right, -10, 6, 9, Color8(39, 37, 36))
	_pixel(leg_right + 1, -9, 4, 7, cloth.darkened(0.28))
	_pixel(leg_left - 1, -3, 8, 4, Color8(43, 35, 31))
	_pixel(leg_right - 1, -3, 8, 4, Color8(43, 35, 31))
	_pixel(leg_left, -3, 5, 1, cloth.lightened(0.12))
	_pixel(leg_right, -3, 5, 1, cloth.lightened(0.08))

	# Dark outline, tunic volume, waist seam, and layered chest panels.
	var body_x := -9 if broad else -8
	var body_w := 18 if broad else 16
	_pixel(body_x, -26, body_w, 18, Color8(34, 35, 35))
	_pixel(body_x + 2, -24, body_w - 4, 15, coat)
	_pixel(body_x + 3, -23, 4, 12, coat.lightened(0.17))
	_pixel(body_x + body_w - 6, -22, 3, 11, coat.darkened(0.16))
	_pixel(body_x + 2, -12, body_w - 4, 3, coat.darkened(0.34))
	_pixel(body_x + 1, -11, body_w - 2, 2, trim.darkened(0.22))
	_pixel(-2, -24, 4, 12, Color8(42, 46, 45))
	_pixel(-1, -23, 2, 10, coat.darkened(0.18))
	_pixel(-6, -21, 4, 6, accent.darkened(0.12))
	_pixel(3, -21, 4, 6, coat.lightened(0.08))
	_pixel(-5, -16, 10, 2, trim)
	_pixel(-2, -15, 4, 3, trim.lightened(0.10))
	_pixel(-7, -25, 5, 7, Color8(42, 43, 42))
	_pixel(3, -25, 5, 7, Color8(42, 43, 42))
	_pixel(-6, -24, 3, 5, accent)
	_pixel(4, -24, 3, 5, coat.lightened(0.13))
	if broad:
		_pixel(-10, -25, 5, 7, Color8(111, 121, 116))
		_pixel(-9, -24, 3, 3, Color8(197, 190, 148))
		_pixel(6, -24, 4, 6, Color8(72, 73, 67))
	else:
		_pixel(-7, -24, 14, 2, trim.darkened(0.18))
		_pixel(-6, -23, 12, 1, trim.lightened(0.08))

	# Head has a stepped outline, ears, face planes, eyes, and a distinct
	# hairstyle/headpiece for each named person.
	_pixel(-5, -35, 11, 11, Color8(37, 34, 34))
	_pixel(-6, -31, 2, 5, skin.darkened(0.18))
	_pixel(6, -31, 2, 5, skin.darkened(0.25))
	_pixel(-4, -33, 9, 9, skin)
	_pixel(-3, -32, 7, 6, skin.lightened(0.06))
	_pixel(-3, -27, 7, 3, skin.darkened(0.10))
	_pixel(-2, -27, 5, 1, Color8(143, 91, 70))
	_pixel(-3, -30, 1, 2, Color8(57, 46, 43))
	_pixel(3, -30, 1, 2, Color8(57, 46, 43))
	_pixel(-4, -34, 9, 3, hair)
	_pixel(-5, -32, 2, 6, hair.darkened(0.12))
	_pixel(4, -32, 2, 5, hair.darkened(0.18))
	_pixel(-2, -34, 4, 1, hair.lightened(0.14))
	if unit_id == "hero_nyx":
		_pixel(-6, -36, 13, 4, Color8(43, 35, 65))
		_pixel(-7, -33, 3, 8, Color8(43, 35, 65))
		_pixel(3, -35, 5, 4, Color8(43, 35, 65))
		_pixel(-2, -37, 5, 2, Color8(91, 70, 129))
		_pixel(-2, -29, 1, 1, Color8(217, 188, 244))
	elif unit_id == "hero_lyra":
		_pixel(-5, -36, 11, 4, Color8(39, 63, 69))
		_pixel(-7, -33, 3, 8, Color8(39, 63, 69))
		_pixel(2, -35, 6, 4, Color8(39, 63, 69))
		_pixel(-2, -37, 4, 2, trim)
		_pixel(4, -34, 2, 3, Color8(87, 131, 130))
	elif unit_id == "hero_bram":
		_pixel(-6, -35, 12, 4, Color8(91, 59, 38))
		_pixel(-6, -32, 3, 7, Color8(91, 59, 38))
		_pixel(2, -32, 4, 7, Color8(91, 59, 38))
		_pixel(-6, -37, 12, 2, Color8(145, 142, 119))
		_pixel(-4, -36, 8, 1, Color8(197, 184, 139))
		_pixel(4, -30, 2, 2, hair.lightened(0.08))
	elif unit_id == "npc_tamsin":
		_pixel(-7, -36, 14, 4, Color8(132, 101, 52))
		_pixel(-5, -39, 10, 4, Color8(165, 127, 65))
		_pixel(-4, -40, 8, 2, Color8(205, 175, 106))
		_pixel(-1, -36, 3, 2, trim)
		_pixel(5, -34, 2, 3, hair.lightened(0.12))
	elif unit_id == "npc_milo":
		_pixel(-6, -36, 12, 4, Color8(96, 53, 40))
		_pixel(-5, -38, 10, 3, Color8(155, 93, 53))
		_pixel(-2, -39, 5, 2, Color8(202, 157, 78))
		_pixel(4, -33, 2, 3, hair.darkened(0.12))

	_draw_held_item(trim, accent)

func _draw_held_item(trim: Color, accent: Color) -> void:
	match unit_id:
		"hero_lyra":
			_pixel(9, -24, 2, 26, Color8(80, 58, 39))
			_pixel(8, -27, 4, 5, Color8(100, 188, 198))
			_pixel(9, -31, 2, 4, Color8(221, 233, 197))
			_pixel(8, -3, 4, 2, trim)
			_pixel(10, -26, 1, 22, Color8(170, 115, 64))
		"hero_bram":
			_pixel(10, -27, 2, 25, Color8(106, 113, 109))
			_pixel(8, -30, 6, 4, Color8(183, 181, 148))
			_pixel(9, -29, 4, 2, Color8(222, 214, 166))
			_pixel(-13, -18, 5, 11, Color8(102, 62, 39))
			_pixel(-12, -17, 3, 8, trim)
			_pixel(-11, -15, 2, 5, Color8(230, 200, 119))
		"hero_nyx":
			_pixel(9, -21, 2, 18, Color8(173, 166, 175))
			_pixel(8, -24, 4, 4, accent)
			_pixel(9, -28, 2, 4, Color8(209, 196, 223))
			_pixel(-11, -18, 2, 14, Color8(145, 135, 159))
			_pixel(-12, -20, 4, 3, Color8(192, 162, 222))
		"npc_tamsin":
			_pixel(10, -32, 2, 33, Color8(91, 68, 43))
			_pixel(9, -35, 4, 4, Color8(163, 186, 114))
			_pixel(10, -36, 2, 2, Color8(215, 205, 125))
			_pixel(8, -21, 6, 4, trim)
			_pixel(10, -20, 2, 18, Color8(143, 100, 57))
		"npc_milo":
			_pixel(-11, -22, 4, 12, Color8(105, 75, 46))
			_pixel(-12, -24, 7, 4, Color8(193, 161, 87))
			_pixel(-10, -25, 3, 2, Color8(230, 200, 121))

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
	_pixel(-13, -1, 26, 5, Color(0.025, 0.035, 0.04, 0.65))
	# Low, broad jackal-like body with a separate snout and plated shoulders.
	_pixel(-11, -18, 22, 17, Color8(45, 32, 29))
	_pixel(-9, -17, 18, 14, Color8(128, 66, 39))
	_pixel(-6, -22, 13, 12, Color8(164, 88, 47))
	_pixel(-9, -14, 8, 6, Color8(111, 55, 36))
	_pixel(5, -18, 8, 8, Color8(102, 51, 34))
	_pixel(-6, -20, 8, 4, Color8(196, 111, 53))
	_pixel(1, -18, 7, 4, Color8(143, 69, 40))
	_pixel(-9, -7, 5, 8, Color8(70, 49, 36))
	_pixel(-2, -7, 5, 8, Color8(70, 49, 36))
	_pixel(6, -8, 5, 9, Color8(70, 49, 36))
	_pixel(-8, -18, 4, 4, Color8(207, 127, 59))
	_pixel(5, -18, 5, 3, Color8(195, 137, 71))
	# Long ears, brow, and muzzle make the creature read at small scale.
	_pixel(-7, -27, 5, 10, Color8(42, 36, 32))
	_pixel(-6, -31, 3, 6, Color8(177, 157, 111))
	_pixel(3, -26, 5, 8, Color8(42, 36, 32))
	_pixel(4, -29, 3, 6, Color8(177, 157, 111))
	_pixel(-7, -18, 14, 5, Color8(184, 89, 42))
	_pixel(-2, -17, 8, 5, Color8(205, 112, 52))
	_pixel(6, -16, 5, 4, Color8(66, 38, 31))
	_pixel(7, -15, 2, 2, Color8(243, 196, 92))
	_pixel(10, -14, 3, 3, Color8(81, 43, 32))
	_pixel(-5, -18, 2, 2, Color8(45, 31, 29))
	_pixel(1, -18, 2, 2, Color8(45, 31, 29))
	_pixel(-9, -2, 5, 2, Color8(205, 183, 132))
	_pixel(7, -2, 4, 2, Color8(205, 183, 132))
	_pixel(-4, -11, 7, 2, Color8(238, 174, 91))

func _draw_mossling() -> void:
	_pixel(-10, -1, 20, 4, Color(0.025, 0.04, 0.03, 0.6))
	# Mushroom-like forest creature: feet, bulbous body, cap, gills, and moss.
	_pixel(-9, -16, 18, 16, Color8(31, 52, 37))
	_pixel(-8, -16, 16, 13, Color8(80, 125, 57))
	_pixel(-5, -13, 10, 9, Color8(111, 151, 63))
	_pixel(-7, -8, 5, 8, Color8(61, 99, 49))
	_pixel(3, -9, 5, 9, Color8(61, 99, 49))
	_pixel(-9, -21, 18, 6, Color8(39, 73, 43))
	_pixel(-11, -25, 22, 7, Color8(40, 80, 46))
	_pixel(-7, -29, 14, 5, Color8(52, 99, 53))
	_pixel(-3, -32, 7, 5, Color8(60, 112, 58))
	_pixel(-8, -24, 4, 3, Color8(103, 144, 65))
	_pixel(3, -27, 5, 3, Color8(117, 156, 70))
	_pixel(-3, -13, 2, 2, Color8(247, 205, 95))
	_pixel(3, -13, 2, 2, Color8(247, 205, 95))
	_pixel(-2, -9, 5, 2, Color8(54, 83, 46))
	_pixel(-13, -9, 5, 2, Color8(98, 133, 66))
	_pixel(8, -11, 5, 2, Color8(98, 133, 66))
	_pixel(-6, -28, 3, 3, Color8(139, 165, 81))
	_pixel(3, -24, 3, 2, Color8(146, 174, 85))
	_pixel(-5, -5, 3, 3, Color8(150, 171, 79))
	_pixel(3, -5, 3, 3, Color8(144, 164, 73))

func _draw_wisp() -> void:
	_pixel(-13, -1, 26, 5, Color(0.035, 0.07, 0.09, 0.46))
	_pixel(-10, -29, 20, 22, Color(0.22, 0.66, 0.77, 0.13))
	# Layered flame body with floating motes makes the ghost silhouette legible.
	_pixel(-7, -26, 14, 18, Color8(35, 91, 126))
	_pixel(-5, -28, 10, 17, Color8(66, 151, 174))
	_pixel(-3, -32, 7, 9, Color8(128, 195, 190))
	_pixel(-5, -21, 10, 10, Color8(166, 210, 191))
	_pixel(-3, -17, 7, 6, Color8(219, 224, 180))
	_pixel(-1, -18, 3, 3, Color8(243, 232, 181))
	_pixel(-2, -26, 2, 2, Color8(38, 68, 84))
	_pixel(2, -26, 2, 2, Color8(38, 68, 84))
	_pixel(-7, -22, 3, 2, Color8(104, 205, 198))
	_pixel(4, -21, 4, 3, Color8(119, 205, 197))
	_pixel(-11, -24, 3, 3, Color8(73, 167, 188))
	_pixel(9, -15, 3, 3, Color8(119, 205, 197))
	_pixel(-9, -12, 2, 2, Color8(166, 222, 197))
	_pixel(7, -30, 2, 2, Color8(151, 224, 207))
	_pixel(-1, -36, 2, 3, Color8(189, 230, 199))

func _draw_briar_guard() -> void:
	_pixel(-12, -1, 24, 5, Color(0.025, 0.035, 0.03, 0.65))
	# Stout thorn guardian: shielded trunk, glowing face, branch antlers.
	_pixel(-8, -25, 16, 25, Color8(34, 47, 36))
	_pixel(-6, -23, 12, 20, Color8(91, 95, 53))
	_pixel(-8, -22, 5, 11, Color8(67, 83, 47))
	_pixel(4, -20, 5, 10, Color8(67, 83, 47))
	_pixel(-4, -29, 8, 10, Color8(71, 80, 52))
	_pixel(-2, -27, 4, 5, Color8(149, 151, 89))
	_pixel(-4, -16, 8, 7, Color8(116, 119, 63))
	_pixel(-2, -14, 4, 4, Color8(78, 84, 47))
	_pixel(-3, -27, 2, 2, Color8(245, 207, 91))
	_pixel(3, -27, 2, 2, Color8(245, 207, 91))
	_pixel(-9, -9, 5, 9, Color8(68, 72, 45))
	_pixel(4, -8, 5, 9, Color8(68, 72, 45))
	_pixel(-10, -4, 5, 3, Color8(178, 144, 73))
	_pixel(5, -3, 5, 3, Color8(178, 144, 73))
	_pixel(-8, -34, 3, 11, Color8(54, 69, 40))
	_pixel(-12, -38, 5, 7, Color8(115, 119, 70))
	_pixel(-11, -36, 3, 3, Color8(164, 146, 75))
	_pixel(5, -35, 3, 12, Color8(54, 69, 40))
	_pixel(7, -40, 5, 8, Color8(115, 119, 70))
	_pixel(8, -38, 3, 3, Color8(164, 146, 75))
	_pixel(1, -19, 2, 5, Color8(191, 115, 63))
	_pixel(-6, -15, 3, 5, Color8(125, 135, 72))
	_pixel(4, -13, 3, 4, Color8(133, 139, 74))

func _pixel(x: int, y: int, width: int, height: int, color: Color) -> void:
	draw_rect(Rect2(Vector2(x, y), Vector2(width, height)), color)
