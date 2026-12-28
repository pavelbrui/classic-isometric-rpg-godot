class_name OvalPortrait
extends Control

## Oval hero portrait in a brass frame, as in the original games:
## painted backdrop, simple bust in role colours, brass rim with a
## top rivet. Drawn procedurally; no original assets.

var hero_id: String = ""
var display_name: String = ""
var robe: Color = Color8(96, 64, 120)
var skin: Color = Color8(232, 196, 160)
var hair: Color = Color8(70, 48, 30)
var backdrop: Color = Color8(74, 92, 84)


func configure(id: String, name_text: String) -> void:
	hero_id = id
	display_name = name_text
	match id:
		"hero_lyra":
			robe = Color8(52, 84, 140); hair = Color8(120, 84, 44); backdrop = Color8(84, 96, 110)
		"hero_bram":
			robe = Color8(122, 44, 36); hair = Color8(52, 38, 26); backdrop = Color8(96, 84, 66)
		"hero_nyx":
			robe = Color8(74, 48, 104); hair = Color8(34, 30, 40); backdrop = Color8(62, 66, 92)
		"hero_sella":
			robe = Color8(70, 104, 58); hair = Color8(146, 104, 58); backdrop = Color8(76, 104, 72)
		"hero_mira":
			robe = Color8(196, 178, 140); hair = Color8(96, 64, 40); backdrop = Color8(110, 96, 72)
		_:
			var h: int = absi(hash(id)) % 5
			robe = [Color8(96, 64, 120), Color8(122, 44, 36), Color8(52, 84, 140),
				Color8(70, 104, 58), Color8(150, 108, 48)][h]
	queue_redraw()


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	var centre := rect.get_center()
	var radii := Vector2(size.x * 0.46, size.y * 0.48)
	# Brass rim + dark inner line.
	draw_set_transform(centre, 0.0, Vector2(radii.x, radii.y))
	draw_circle(Vector2.ZERO, 1.0, Color8(198, 154, 74))
	draw_circle(Vector2.ZERO, 0.94, Color8(84, 60, 28))
	draw_circle(Vector2.ZERO, 0.90, backdrop)
	# Painted backdrop light.
	draw_circle(Vector2(-0.25, -0.35), 0.55, backdrop.lightened(0.22))
	# Bust: shoulders/robe, neck, head, hair cap.
	draw_circle(Vector2(0.0, 0.78), 0.62, robe)
	draw_circle(Vector2(0.0, 0.72), 0.50, robe.lightened(0.10))
	draw_rect(Rect2(-0.13, 0.08, 0.26, 0.34), skin.darkened(0.08))
	draw_circle(Vector2(0.0, -0.18), 0.34, skin)
	draw_arc(Vector2(0.0, -0.24), 0.35, PI * 0.95, PI * 2.05, 24, hair, 0.30)
	draw_circle(Vector2(-0.34, -0.02), 0.13, hair)
	draw_circle(Vector2(0.34, -0.02), 0.13, hair)
	# Collar clasp.
	draw_circle(Vector2(0.0, 0.42), 0.09, Color8(227, 185, 89))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# Top rivet on the rim.
	draw_circle(Vector2(centre.x, centre.y - radii.y), 3.0, Color8(84, 60, 28))
