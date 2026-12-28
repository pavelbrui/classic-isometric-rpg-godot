class_name EquipmentFigure
extends Control

## Paper-doll figure for the equipment page (batch 10 tail): draws the
## hero with procedural layers per equipped slot (material colors,
## weapon form silhouette, enchantment glow). Player doll layers in
## user://sprites/doll_<slot>.png replace the matching procedural
## layer; nothing third-party is committed.

const SpriteSlotsScript := preload("res://presentation/sprite_slots.gd")
const ActorScript := preload("res://presentation/original_actor.gd")

var hero_id: String = "hero_lyra"
var equipment: Dictionary = {}

func _init() -> void:
	custom_minimum_size = Vector2(150, 190)
	mouse_filter = MOUSE_FILTER_IGNORE

func set_figure(next_hero_id: String, next_equipment: Dictionary) -> void:
	if hero_id == next_hero_id and equipment == next_equipment:
		return
	hero_id = next_hero_id
	equipment = next_equipment.duplicate(true)
	queue_redraw()

func _color(slot: String, fallback: Color) -> Color:
	var record: Dictionary = equipment.get(slot, {})
	return ActorScript.MATERIAL_COLORS.get(str(record.get("material", "")), fallback)

func _form(slot: String) -> String:
	var record: Dictionary = equipment.get(slot, {})
	var form := str(record.get("form", ""))
	return form if not form.is_empty() else str(record.get("base", ""))

func _draw() -> void:
	var center := Vector2(size.x * 0.5, size.y - 14.0)
	var scale_factor := minf(size.y / 190.0, 1.6)
	# Local doll layers first: body/head/armor/weapon/shield slots.
	var drew_local := false
	for slot in ["doll_body", "doll_head", "doll_armor", "doll_weapon", "doll_shield"]:
		var texture := SpriteSlotsScript.load_local_sprite(slot)
		if texture == null:
			continue
		drew_local = true
		var tex_size := texture.get_size()
		var target_h := 168.0 * scale_factor
		var target_w := target_h * tex_size.x / maxf(tex_size.y, 1.0)
		draw_texture_rect(texture, Rect2(center + Vector2(-target_w * 0.5, -target_h), Vector2(target_w, target_h)), false)
	if drew_local:
		return
	var coat := Color8(57, 105, 111)
	var trim := Color8(190, 154, 83)
	var skin := Color8(203, 164, 127)
	var hair := Color8(82, 52, 36)
	match hero_id:
		"hero_lyra": coat = Color8(39, 91, 107); hair = Color8(78, 44, 31); skin = Color8(215, 171, 132)
		"hero_bram": coat = Color8(126, 77, 43); hair = Color8(101, 59, 32); skin = Color8(183, 139, 103)
		"hero_nyx": coat = Color8(67, 54, 91); hair = Color8(41, 35, 50); skin = Color8(186, 151, 126)
		"hero_sella": coat = Color8(66, 104, 58); hair = Color8(52, 38, 26); skin = Color8(198, 150, 110)
		"hero_mira": coat = Color8(168, 144, 92); hair = Color8(96, 64, 38); skin = Color8(222, 180, 140)
	var s := scale_factor
	# Shadow + legs + boots.
	draw_set_transform(center, 0.0, Vector2(s, s))
	draw_circle(Vector2(0, 2), 26.0, Color(0.02, 0.04, 0.02, 0.35))
	var boot := _color("boots", Color8(44, 36, 28)) if equipment.has("boots") else Color8(44, 36, 28)
	draw_line(Vector2(-8, -52), Vector2(-9, -4), coat.darkened(0.35), 11.0)
	draw_line(Vector2(8, -52), Vector2(9, -4), coat.darkened(0.45), 11.0)
	draw_rect(Rect2(-16, -8, 14, 8), boot)
	draw_rect(Rect2(3, -8, 14, 8), boot.darkened(0.12))
	# Cloak + torso (armor material) + belt + charm.
	draw_colored_polygon(PackedVector2Array([Vector2(-24, -112), Vector2(24, -112), Vector2(28, -18), Vector2(-28, -18)]), coat.darkened(0.4))
	var torso := _color("armor", coat) if equipment.has("armor") else coat
	draw_colored_polygon(PackedVector2Array([Vector2(-21, -118), Vector2(21, -118), Vector2(17, -48), Vector2(-17, -48)]), torso)
	draw_colored_polygon(PackedVector2Array([Vector2(0, -118), Vector2(21, -118), Vector2(17, -48), Vector2(0, -48)]), torso.darkened(0.14))
	if equipment.has("armor"):
		draw_line(Vector2(-19, -104), Vector2(19, -104), torso.lightened(0.3), 3.0)
		draw_line(Vector2(0, -118), Vector2(0, -50), torso.darkened(0.28), 2.5)
		if bool(equipment["armor"].get("enchanted", false)):
			draw_circle(Vector2(0, -88), 4.5, Color8(140, 220, 255))
	draw_line(Vector2(-18, -62), Vector2(18, -62), trim, 5.0)
	# Arms.
	draw_line(Vector2(-20, -112), Vector2(-28, -66), torso.darkened(0.08), 10.0)
	draw_line(Vector2(20, -112), Vector2(28, -66), torso.darkened(0.16), 10.0)
	draw_circle(Vector2(-28, -62), 6.0, skin)
	draw_circle(Vector2(28, -62), 6.0, skin)
	# Head, hair, helm.
	draw_circle(Vector2(0, -136), 15.0, skin)
	draw_colored_polygon(PackedVector2Array([Vector2(-15, -140), Vector2(-11, -154), Vector2(11, -154), Vector2(15, -140), Vector2(9, -145), Vector2(-9, -145)]), hair)
	draw_circle(Vector2(-5, -135), 1.8, Color8(36, 30, 26))
	draw_circle(Vector2(5, -135), 1.8, Color8(36, 30, 26))
	if equipment.has("helm"):
		var helm := _color("helm", Color8(140, 146, 152))
		draw_arc(Vector2(0, -140), 16.0, PI, TAU, 24, helm, 9.0)
		draw_line(Vector2(-16, -140), Vector2(16, -140), helm.darkened(0.2), 3.5)
		draw_line(Vector2(0, -158), Vector2(0, -144), helm.lightened(0.25), 4.0)
	if equipment.has("charm"):
		draw_circle(Vector2(0, -108), 5.0, Color8(120, 230, 200))
		draw_circle(Vector2(0, -108), 2.4, Color8(235, 255, 248))
	# Shield (left) and weapon (right) by form.
	if equipment.has("shield"):
		var shield := _color("shield", Color8(116, 124, 117))
		draw_circle(Vector2(-34, -84), 19.0, shield.darkened(0.15))
		draw_circle(Vector2(-34, -84), 14.0, shield)
		draw_circle(Vector2(-34, -84), 4.5, trim)
	if equipment.has("weapon"):
		var metal := _color("weapon", Color8(196, 200, 204))
		var hand := Vector2(28, -62)
		match _form("weapon"):
			"dagger":
				draw_line(hand, hand + Vector2(12, -24), metal, 5.0)
			"mace":
				draw_line(hand, hand + Vector2(9, -34), Color8(96, 68, 42), 6.0)
				draw_circle(hand + Vector2(11, -42), 10.0, metal)
			"axe":
				draw_line(hand, hand + Vector2(7, -40), Color8(96, 68, 42), 6.0)
				draw_colored_polygon(PackedVector2Array([hand + Vector2(7, -52), hand + Vector2(26, -44), hand + Vector2(23, -24), hand + Vector2(7, -30)]), metal)
			"pole", "spear", "halberd":
				draw_line(hand + Vector2(2, 22), hand + Vector2(12, -72), Color8(110, 80, 50), 5.5)
				draw_colored_polygon(PackedVector2Array([hand + Vector2(7, -72), hand + Vector2(17, -72), hand + Vector2(12, -92)]), metal)
			"bow":
				draw_arc(hand + Vector2(8, -16), 30.0, -1.25, 1.25, 24, Color8(96, 68, 42), 5.5)
				draw_line(hand + Vector2(-1, -44), hand + Vector2(-1, 12), Color8(220, 214, 196), 2.5)
			"crossbow":
				draw_line(hand + Vector2(-6, -10), hand + Vector2(24, -24), Color8(96, 68, 42), 7.0)
				draw_line(hand + Vector2(16, -40), hand + Vector2(16, -8), metal, 5.0)
			"staff":
				draw_line(hand + Vector2(2, 34), hand + Vector2(8, -74), Color8(102, 72, 44), 6.5)
				draw_circle(hand + Vector2(8, -82), 8.0, Color8(140, 220, 200))
			_:
				draw_line(hand, hand + Vector2(15, -44), metal, 6.5)
				draw_line(hand + Vector2(-5, -8), hand + Vector2(7, -3), trim, 4.0)
		if bool(equipment["weapon"].get("enchanted", false)):
			draw_circle(hand + Vector2(15, -48), 5.0, Color8(150, 225, 255, 200))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
