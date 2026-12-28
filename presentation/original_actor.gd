class_name OriginalActor
extends Node2D

## Large top-down figures seen from above-and-slightly-behind, in
## the pre-rendered spirit of the original Allods, drawn from code
## (original art). Origin = feet. `facing` flips the figure,
## `walk_phase` (0..1, -1 idle) bobs and swings legs/arms and
## billows the cloak so movement reads as walking instead of
## sliding; idle figures breathe and stir so nobody stands like a
## statue. Monsters stay evil and natural: no gore, no toy cuteness.

var unit_id: String = ""
var unit_kind: String = "hero"
var unit_form: String = ""
var facing: float = 1.0
## Eight-way heading (screen space, snapped): the figure is seen
## from above-and-behind, so heading decides cloak trail, head
## turn and whether the face or the back of the hood shows.
## Restores the pre-eea3e67 top-down viewpoint (3ac2022 plan-view
## cloak figure) at the current scale/animation instead of the
## frontal doll that replaced it.
var move_dir: Vector2 = Vector2(0, -1)
var walk_phase: float = -1.0
var attack_phase: float = -1.0
var local_texture: Texture2D = null
var shadow_texture: Texture2D = null
var contour_texture: Texture2D = null
var is_selected: bool = false
## Equipped gear by slot -> {material, quality, form, base,
## armor_bonus, damage_bonus, enchanted}. Empty = signature hero
## gear (authored look); once set_equipment() runs, the figure
## mirrors the real inventory (batch 10 tail).
var equipment: Dictionary = {}
var equipment_known: bool = false
## Figure scale for the 64px top-down cell: heroes stand ~66px tall,
## clearly readable with cloak, head and weapon.
const FIGURE_SCALE := 1.35
const LOCAL_SPRITE_HEIGHT := 73.0
var _idle_time: float = 0.0
var _idle_redraw_accum: float = 0.0

const MATERIAL_COLORS := {
	"copper": Color8(176, 102, 62), "bronze": Color8(150, 110, 62),
	"iron": Color8(128, 134, 140), "steel": Color8(172, 182, 192),
	"silver": Color8(205, 212, 220), "mithril": Color8(150, 205, 215),
	"adamantine": Color8(96, 88, 120), "gold": Color8(214, 178, 84),
	"leather": Color8(122, 84, 52), "wood": Color8(120, 86, 52),
	"cloth": Color8(110, 104, 120), "bone": Color8(216, 206, 182),
	"crystal": Color8(170, 225, 240), "obsidian": Color8(52, 48, 66),
	"dragon_leather": Color8(96, 140, 92), "magic_wood": Color8(140, 104, 160),
	"meteor": Color8(150, 96, 80),
}

const SpriteSlotsScript := preload("res://presentation/sprite_slots.gd")

func configure(unit: Variant) -> void:
	unit_id = str(unit.get("id"))
	unit_kind = str(unit.get("kind"))
	unit_form = str(unit.get("form"))
	# Player's own extracted sprite for this form, when present under
	# user://sprites; procedural drawing remains the fallback.
	local_texture = null
	shadow_texture = null
	contour_texture = null
	if unit_kind in ["enemy", "npc"]:
		var slot := SpriteSlotsScript.slot_for_form(unit_form)
		if not slot.is_empty():
			var owner := int(unit.get("script_owner")) if unit.get("script_owner") != null else 0
			var grade := int(unit.get("grade")) if unit.get("grade") != null else 1
			local_texture = SpriteSlotsScript.load_local_sprite_recolored(slot, owner, grade)
			if local_texture != null:
				shadow_texture = SpriteSlotsScript.silhouette_texture(slot, owner, grade, "shadow")
				contour_texture = SpriteSlotsScript.silhouette_texture(slot, owner, grade, "contour")
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	queue_redraw()

func set_equipment(next_equipment: Dictionary) -> void:
	if equipment_known and equipment == next_equipment:
		return
	equipment = next_equipment.duplicate(true)
	equipment_known = true
	queue_redraw()

func _gear_color(slot: String, fallback: Color) -> Color:
	var record: Dictionary = equipment.get(slot, {})
	return MATERIAL_COLORS.get(str(record.get("material", "")), fallback)

func _gear_form(slot: String) -> String:
	var record: Dictionary = equipment.get(slot, {})
	var form := str(record.get("form", ""))
	return form if not form.is_empty() else str(record.get("base", ""))

func set_selected(next_selected: bool) -> void:
	if is_selected != next_selected:
		is_selected = next_selected
		queue_redraw()

func _process(delta: float) -> void:
	# Idle life: breathing/stirring redraws at a modest rate; while
	# walking, pose changes already drive redraws every step.
	_idle_time += delta
	if attack_phase >= 0.0:
		attack_phase += delta / 0.38
		if attack_phase >= 1.0:
			attack_phase = -1.0
		queue_redraw()
	if walk_phase >= 0.0:
		return
	_idle_redraw_accum += delta
	if _idle_redraw_accum >= 0.09:
		_idle_redraw_accum = 0.0
		queue_redraw()

func _idle_phase() -> float:
	# Per-figure offset so a party does not breathe in unison.
	return _idle_time * 2.1 + float(posmod(hash(unit_id), 628)) / 100.0

func set_pose(next_facing: float, next_walk_phase: float) -> void:
	set_pose_dir(Vector2(signf(next_facing) if next_facing != 0.0 else 1.0, move_dir.y).normalized(), next_walk_phase)

func set_pose_dir(next_dir: Vector2, next_walk_phase: float) -> void:
	var snapped := _snap_dir(next_dir)
	var changed := snapped != move_dir or not is_equal_approx(walk_phase, next_walk_phase)
	move_dir = snapped
	if absf(snapped.x) > 0.01:
		facing = signf(snapped.x)
	walk_phase = next_walk_phase
	if changed:
		queue_redraw()

## Snap any heading to the nearest of 8 directions.
static func _snap_dir(dir: Vector2) -> Vector2:
	if dir.length() < 0.01:
		return Vector2(0, -1)
	var step := roundf(dir.angle() / (TAU / 8.0)) * (TAU / 8.0)
	return Vector2(cos(step), sin(step)).normalized()

## Attack/cast lunge toward the target heading.
func play_attack(dir: Vector2) -> void:
	move_dir = _snap_dir(dir)
	if absf(move_dir.x) > 0.01:
		facing = signf(move_dir.x)
	attack_phase = 0.0
	queue_redraw()

func _attack_curve() -> float:
	return sin(clampf(attack_phase, 0.0, 1.0) * PI) if attack_phase >= 0.0 else 0.0

func _bob() -> float:
	if walk_phase < 0.0:
		# Gentle breathing rise/fall while standing.
		return sin(_idle_phase()) * 0.9
	return -absf(sin(walk_phase * TAU)) * 3.0

func _swing() -> float:
	if walk_phase < 0.0:
		return sin(_idle_phase() * 0.7) * 0.8
	return sin(walk_phase * TAU) * 7.0

## Cloak hem sway: lags against the step while walking (the cloth
## trails the body), drifts softly in idle air.
func _cloak_sway() -> float:
	if walk_phase < 0.0:
		return sin(_idle_phase() * 0.8 + 0.6) * 1.6
	return -sin(walk_phase * TAU) * 5.5

func _figure_scale() -> float:
	if unit_form == "caravan":
		return 1.18
	if unit_form.contains("dragon"):
		return 1.22
	return FIGURE_SCALE

func _draw() -> void:
	# Soft contact shadow, wider under the larger figure.
	_ellipse(Vector2(3, 3), 19.0, 7.5, Color(0.02, 0.04, 0.02, 0.30))
	_ellipse(Vector2(2, 2), 14.0, 5.5, Color(0.02, 0.04, 0.02, 0.38))
	if local_texture != null:
		var size := local_texture.get_size()
		var target_height := LOCAL_SPRITE_HEIGHT
		var target_width := target_height * size.x / maxf(size.y, 1.0)
		var rect := Rect2(Vector2(-target_width * 0.5, -target_height + _bob()), Vector2(target_width, target_height))
		if shadow_texture != null:
			var shadow_size := shadow_texture.get_size()
			var shadow_width := target_height * shadow_size.x / maxf(shadow_size.y, 1.0)
			# Sheared silhouette anchored at the feet row.
			draw_texture_rect(shadow_texture, Rect2(Vector2(-target_width * 0.5, -target_height), Vector2(shadow_width, target_height)), false, Color.WHITE, facing < 0.0)
		if is_selected and contour_texture != null:
			draw_texture_rect(contour_texture, rect, false, Color.WHITE, facing < 0.0)
		draw_texture_rect(local_texture, rect, false, Color.WHITE, facing < 0.0)
		return
	var figure_scale := _figure_scale()
	draw_set_transform(move_dir * _attack_curve() * 5.0, 0.0, Vector2(figure_scale, figure_scale))
	if unit_form == "caravan":
		_draw_caravan()
	elif unit_form == "lever":
		_draw_lever()
	elif unit_kind == "enemy":
		_draw_enemy()
	else:
		_draw_humanoid()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _palette() -> Dictionary:
	var p := {"coat": Color8(57, 105, 111), "trim": Color8(190, 154, 83), "hair": Color8(82, 52, 36),
		"cloth": Color8(72, 57, 47), "accent": Color8(129, 167, 152), "skin": Color8(203, 164, 127), "broad": false, "cloak": Color8(44, 82, 96)}
	match unit_id:
		"hero_lyra":
			p.merge({"coat": Color8(39, 91, 107), "trim": Color8(215, 181, 97), "hair": Color8(78, 44, 31), "cloth": Color8(54, 64, 69), "accent": Color8(95, 166, 171), "skin": Color8(215, 171, 132), "cloak": Color8(36, 84, 152)}, true)
		"hero_bram":
			p.merge({"coat": Color8(126, 77, 43), "trim": Color8(205, 167, 82), "hair": Color8(101, 59, 32), "cloth": Color8(81, 83, 71), "accent": Color8(157, 153, 126), "skin": Color8(183, 139, 103), "broad": true, "cloak": Color8(192, 86, 34)}, true)
		"hero_nyx":
			p.merge({"coat": Color8(67, 54, 91), "trim": Color8(169, 142, 204), "hair": Color8(41, 35, 50), "cloth": Color8(55, 48, 65), "accent": Color8(135, 109, 181), "skin": Color8(186, 151, 126), "cloak": Color8(64, 54, 112)}, true)
		"hero_sella":
			p.merge({"coat": Color8(66, 104, 58), "trim": Color8(196, 164, 92), "hair": Color8(52, 38, 26), "cloth": Color8(62, 66, 50), "accent": Color8(148, 196, 104), "skin": Color8(198, 150, 110), "cloak": Color8(62, 102, 54)}, true)
		"hero_mira":
			p.merge({"coat": Color8(168, 144, 92), "trim": Color8(240, 220, 160), "hair": Color8(96, 64, 38), "cloth": Color8(120, 104, 76), "accent": Color8(250, 232, 170), "skin": Color8(222, 180, 140), "cloak": Color8(176, 138, 72)}, true)
		"npc_tamsin":
			p.merge({"coat": Color8(108, 111, 58), "trim": Color8(204, 183, 101), "hair": Color8(133, 73, 39), "cloth": Color8(80, 83, 55), "accent": Color8(171, 157, 88), "skin": Color8(211, 166, 119), "cloak": Color8(46, 88, 170)}, true)
		"npc_milo":
			p.merge({"coat": Color8(126, 66, 48), "trim": Color8(210, 170, 98), "hair": Color8(80, 51, 38), "cloth": Color8(91, 81, 59), "accent": Color8(188, 138, 67), "skin": Color8(201, 157, 116), "cloak": Color8(150, 78, 44)}, true)
	return p

func _draw_humanoid() -> void:
	var p := _palette()
	var bob := _bob()
	var swing := _swing()
	var broad: bool = p["broad"]
	var d := move_dir
	var away := d.y < -0.3  # back to camera: cloak covers the torso
	var toward := d.y > 0.3  # face visible under the hood
	# Profile headings read narrower than front/back ones.
	var half_w := (9.5 if broad else 7.5) * (0.8 if absf(d.x) > 0.9 else 1.0)
	var head_shift := Vector2(d.x * 3.0, d.y * 1.5)
	# Legs step along the heading, boots recolor when worn.
	var leg_color: Color = p["cloth"].darkened(0.15)
	var boot_color := _gear_color("boots", Color8(44, 36, 28)) if equipment.has("boots") else Color8(44, 36, 28)
	for side in [-1.0, 1.0]:
		var hip: Vector2 = Vector2(side * 3.5, -15 + bob)
		var foot: Vector2 = Vector2(side * 3.5, 0) + d * swing * side
		foot.y = clampf(foot.y, -6.0, 4.0)
		draw_line(hip, foot, leg_color if side < 0.0 else leg_color.darkened(0.12), 5.0)
		_ellipse(foot, 3.4, 1.8, boot_color if side < 0.0 else boot_color.darkened(0.12))
	# Long cloak, the signature of the reference: from the shoulders
	# almost to the ground, trailing opposite the heading, hem
	# swinging against the step and flaring on the attack lunge.
	var sway := _cloak_sway()
	var hem := -d * 6.5 + Vector2(sway, 0)
	var cloak_hw := half_w + 3.0 + _attack_curve() * 2.5
	var shoulder_y := -36.0 + bob + d.y * 1.5
	var cloak_color: Color = p["cloak"]
	var cloak_points := PackedVector2Array([
		Vector2(-cloak_hw + head_shift.x, shoulder_y), Vector2(cloak_hw + head_shift.x, shoulder_y),
		Vector2(cloak_hw + 4.5 + hem.x, -2.0 + hem.y * 0.35),
		Vector2(hem.x * 0.8, -5.5 + hem.y * 0.35),
		Vector2(-cloak_hw - 4.5 + hem.x, -2.0 + hem.y * 0.35)])
	var draw_cloak := func() -> void:
		# Dark outline pass slightly wider, so the silhouette reads
		# against the grainy ground like the pre-rendered reference.
		var outline := PackedVector2Array()
		for pt in cloak_points:
			outline.append(pt + Vector2(signf(pt.x - head_shift.x) * 1.1, 0.8 if pt.y > shoulder_y + 4.0 else -0.6))
		_poly(outline, cloak_color.darkened(0.45))
		_poly(cloak_points, cloak_color)
		# Fold shading: darker trailing half, lit center fold.
		_poly(PackedVector2Array([Vector2(head_shift.x, shoulder_y), cloak_points[1], cloak_points[2], cloak_points[3]]), cloak_color.darkened(0.18))
		# Vertical cloth folds fanning from the shoulders to the hem:
		# alternating shadow/light bands, not a flat cone.
		for i in range(-3, 4):
			if i == 0:
				continue
			var t := float(i) / 3.0
			var top := Vector2(head_shift.x + t * cloak_hw * 0.72, shoulder_y + 3.0)
			var bottom := cloak_points[3] + Vector2(t * (cloak_hw + 3.5), -1.0 + absf(t) * 2.2)
			var fold_color := cloak_color.darkened(0.30) if i % 2 == 0 else cloak_color.lightened(0.16)
			draw_line(top, bottom, Color(fold_color, 0.55), 2.6 - absf(t) * 0.9)
		# Woven speckle: deterministic short strokes over the cloth.
		for i in range(26):
			var fx := float(posmod(hash(unit_id) + i * 37, 100)) / 100.0
			var fy := float(posmod(hash(unit_id) + i * 61, 100)) / 100.0
			var px := lerpf(-cloak_hw, cloak_hw, fx) * (0.55 + fy * 0.55) + head_shift.x + hem.x * fy
			var py := lerpf(shoulder_y + 5.0, -6.0, fy)
			var speck := cloak_color.lightened(0.20) if i % 3 == 0 else cloak_color.darkened(0.22)
			draw_line(Vector2(px, py), Vector2(px + 1.6, py + 2.4), Color(speck, 0.5), 1.3)
		# Shoulder cape: a lit band under the hood collar.
		_poly(PackedVector2Array([
			Vector2(-cloak_hw + head_shift.x, shoulder_y), Vector2(cloak_hw + head_shift.x, shoulder_y),
			Vector2(cloak_hw - 2.0 + head_shift.x, shoulder_y + 7.5),
			Vector2(head_shift.x, shoulder_y + 10.0),
			Vector2(-cloak_hw + 2.0 + head_shift.x, shoulder_y + 7.5)]), cloak_color.lightened(0.13))
		draw_line(Vector2(head_shift.x, shoulder_y + 2), cloak_points[3], cloak_color.lightened(0.22), 2.0)
		# Hem shadow above the trim, so cloth meets ground with weight.
		draw_line(cloak_points[4] + Vector2(1.5, -3.2), cloak_points[3] + Vector2(0, -3.2), Color(cloak_color.darkened(0.38), 0.65), 2.6)
		draw_line(cloak_points[3] + Vector2(0, -3.2), cloak_points[2] + Vector2(-1.5, -3.2), Color(cloak_color.darkened(0.42), 0.65), 2.6)
		draw_line(cloak_points[4], cloak_points[3], p["trim"].darkened(0.15), 1.8)
		draw_line(cloak_points[3], cloak_points[2], p["trim"].darkened(0.3), 1.8)
	if not away:
		draw_cloak.call()
	# Torso: worn armor replaces the coat color with its material.
	var torso_color: Color = _gear_color("armor", p["coat"]) if equipment.has("armor") else p["coat"]
	_poly(PackedVector2Array([Vector2(-half_w + head_shift.x, -36 + bob), Vector2(half_w + head_shift.x, -36 + bob), Vector2(half_w - 1.5, -15 + bob), Vector2(-half_w + 1.5, -15 + bob)]), torso_color)
	_poly(PackedVector2Array([Vector2(head_shift.x, -36 + bob), Vector2(half_w + head_shift.x, -36 + bob), Vector2(half_w - 1.5, -15 + bob), Vector2(0, -15 + bob)]), torso_color.darkened(0.14))
	if equipment.has("armor"):
		draw_line(Vector2(-half_w + 1, -31 + bob), Vector2(half_w - 1, -31 + bob), torso_color.lightened(0.3), 1.6)
		if bool(equipment["armor"].get("enchanted", false)):
			draw_circle(Vector2(head_shift.x, -27 + bob), 2.0, Color8(140, 220, 255))
	_ellipse(Vector2(-half_w + 1 + head_shift.x, -35 + bob), 4.6, 3.6, torso_color.lightened(0.16))
	_ellipse(Vector2(half_w - 1 + head_shift.x, -35 + bob), 4.6, 3.6, torso_color.darkened(0.05))
	draw_line(Vector2(-half_w + 1, -20 + bob), Vector2(half_w - 1, -20 + bob), p["trim"], 2.6)
	if toward:
		_poly(PackedVector2Array([Vector2(-3 + head_shift.x, -36 + bob), Vector2(3 + head_shift.x, -36 + bob), Vector2(head_shift.x, -27 + bob)]), p["accent"])
	# Arms swing against the opposite leg; the weapon arm strikes
	# toward the heading on attack.
	var arm_color: Color = p["coat"].darkened(0.08)
	var strike := _attack_curve()
	for side in [-1.0, 1.0]:
		var shoulder: Vector2 = Vector2(side * half_w + head_shift.x, -34 + bob)
		var hand: Vector2 = Vector2(side * (half_w + 3.5), -19 + bob + swing * 0.85 * side) + d * 2.0
		if side > 0.0 and strike > 0.0:
			hand += d * 9.0 * strike + Vector2(0, -7.0 * strike)
		draw_line(shoulder, hand, arm_color if side < 0.0 else arm_color.darkened(0.1), 5.4)
		draw_circle(hand, 2.7, p["skin"])
	if away:
		draw_cloak.call()
	# Shoulder clasp over the cloak.
	draw_circle(Vector2(head_shift.x, shoulder_y + 1.5), 2.3, p["trim"])
	draw_circle(Vector2(head_shift.x, shoulder_y + 1.5), 1.1, p["accent"].lightened(0.3))
	# Head from above-behind: hood collar, hair mass; the face only
	# shows when heading toward the camera, one eye in profile.
	var head := Vector2(head_shift.x, -42.5 + bob + head_shift.y)
	# Hood: cloak-colored cowl ring around the head, lit on top.
	_ellipse(head + Vector2(0, 3.5), 9.5, 7.0, cloak_color.darkened(0.3))
	_ellipse(head + Vector2(0, 0.8), 8.6, 8.4, cloak_color.darkened(0.22))
	_ellipse(head + Vector2(-1.5, -2.2), 6.4, 5.6, cloak_color.lightened(0.10))
	if away:
		_ellipse(head + Vector2(0, 0.6), 6.2, 6.6, p["hair"])
		_ellipse(head + Vector2(-1.6, -1.8), 3.6, 3.2, p["hair"].lightened(0.22))
		_ellipse(head + Vector2(0, 4.8), 5.2, 3.8, p["hair"].darkened(0.18))
		# Hair strands over the cowl.
		for i in range(-2, 3):
			draw_line(head + Vector2(float(i) * 2.4, -4.6), head + Vector2(float(i) * 3.0, 4.4),
				Color(p["hair"].darkened(0.25), 0.55), 1.2)
	elif toward:
		draw_circle(head, 7.1, p["skin"])
		_poly(PackedVector2Array([head + Vector2(-7.3, -1), head + Vector2(-5.5, -8), head + Vector2(5.5, -8), head + Vector2(7.3, -1), head + Vector2(4.4, -3.7), head + Vector2(-4.4, -3.7)]), p["hair"])
		draw_circle(head + Vector2(-2.4, 0.5), 1.0, Color8(36, 30, 26))
		draw_circle(head + Vector2(2.4, 0.5), 1.0, Color8(36, 30, 26))
	else:
		draw_circle(head, 7.1, p["skin"])
		_ellipse(head + Vector2(-d.x * 2.5, -1.5), 6.2, 6.6, p["hair"])
		draw_circle(head + Vector2(d.x * 4.2, 0.5), 1.0, Color8(36, 30, 26))
	if equipment.has("helm"):
		var helm_color := _gear_color("helm", Color8(140, 146, 152))
		draw_arc(head + Vector2(0, -0.5), 6.8, PI, TAU, 16, helm_color, 4.2)
		draw_line(head + Vector2(-6.8, -0.5), head + Vector2(6.8, -0.5), helm_color.darkened(0.2), 1.8)
		draw_line(head + Vector2(0, -7.5), head + Vector2(0, -1.5), helm_color.lightened(0.25), 2.0)
	if equipment.has("charm"):
		draw_circle(Vector2(head_shift.x, -33 + bob), 2.4, Color8(120, 230, 200))
		draw_circle(Vector2(head_shift.x, -33 + bob), 1.1, Color8(235, 255, 248))
	if equipment_known and not equipment.is_empty():
		_draw_equipment_gear(half_w, bob, p)
		return
	# Gear by hero (signature look until real equipment is known).
	match unit_id:
		"hero_bram":
			_ellipse(Vector2(-half_w - 5, -26 + bob), 6.5, 8.5, Color8(116, 124, 117))
			_ellipse(Vector2(-half_w - 5, -26 + bob), 4.0, 5.5, Color8(150, 142, 116))
			draw_line(Vector2(half_w + 3, -18 + bob), Vector2(half_w + 9, -34 + bob), Color8(196, 200, 204), 3.0)
		"hero_lyra", "npc_tamsin":
			draw_line(Vector2(half_w + 4, -6 + bob), Vector2(half_w + 6, -44 + bob), Color8(102, 72, 44), 3.2)
			draw_circle(Vector2(half_w + 6, -46 + bob), 3.2, p["accent"].lightened(0.25))
		"hero_sella":
			draw_arc(Vector2(half_w + 6, -24 + bob), 11.0, -1.25, 1.25, 14, Color8(96, 68, 42), 2.6)
			draw_line(Vector2(half_w + 2.6, -34.5 + bob), Vector2(half_w + 2.6, -13.5 + bob), Color8(220, 214, 196), 1.2)
		"hero_mira":
			draw_line(Vector2(half_w + 4, -6 + bob), Vector2(half_w + 6, -40 + bob), Color8(150, 124, 72), 3.0)
			draw_circle(Vector2(half_w + 6, -43 + bob), 4.4, Color8(250, 232, 170))
			draw_circle(Vector2(half_w + 6, -43 + bob), 2.0, Color8(255, 250, 220))
		"hero_nyx":
			draw_circle(Vector2(half_w + 5, -24 + bob), 4.6, Color8(100, 72, 134))
			draw_circle(Vector2(half_w + 5, -24 + bob), 2.2, Color8(223, 198, 244))
		"npc_milo":
			_poly(PackedVector2Array([Vector2(-half_w - 8, -26 + bob), Vector2(-half_w - 1, -28 + bob), Vector2(-half_w - 1, -16 + bob), Vector2(-half_w - 8, -14 + bob)]), Color8(104, 70, 44))

## Weapon/shield layers from the real inventory: form decides the
## silhouette (blade/dagger/mace/axe/pole/bow/crossbow/staff),
## material the color, enchantment a glow tip.
func _draw_equipment_gear(half_w: float, bob: float, p: Dictionary) -> void:
	if equipment.has("shield"):
		var shield_color := _gear_color("shield", Color8(116, 124, 117))
		_ellipse(Vector2(-half_w - 5, -26 + bob), 6.5, 8.5, shield_color.darkened(0.15))
		_ellipse(Vector2(-half_w - 5, -26 + bob), 4.2, 5.8, shield_color)
		draw_circle(Vector2(-half_w - 5, -26 + bob), 1.8, p["trim"])
	if not equipment.has("weapon"):
		return
	var weapon: Dictionary = equipment["weapon"]
	var metal := _gear_color("weapon", Color8(196, 200, 204))
	var hand: Vector2 = Vector2(half_w + 3, -18 + bob)
	match _gear_form("weapon"):
		"dagger":
			draw_line(hand, hand + Vector2(5, -10), metal, 2.4)
		"mace":
			draw_line(hand, hand + Vector2(4, -13), Color8(96, 68, 42), 2.8)
			draw_circle(hand + Vector2(5, -16), 4.2, metal)
		"axe":
			draw_line(hand, hand + Vector2(3, -15), Color8(96, 68, 42), 2.8)
			_poly(PackedVector2Array([hand + Vector2(3, -19), hand + Vector2(10, -16), hand + Vector2(9, -9), hand + Vector2(3, -11)]), metal)
		"pole", "spear", "halberd":
			draw_line(hand + Vector2(1, 8), hand + Vector2(5, -26), Color8(110, 80, 50), 2.6)
			_poly(PackedVector2Array([hand + Vector2(3, -26), hand + Vector2(7, -26), hand + Vector2(5, -33)]), metal)
		"bow":
			draw_arc(hand + Vector2(3, -6), 11.0, -1.25, 1.25, 14, Color8(96, 68, 42), 2.6)
			draw_line(hand + Vector2(-0.4, -16.5), hand + Vector2(-0.4, 4.5), Color8(220, 214, 196), 1.2)
		"crossbow":
			draw_line(hand + Vector2(-2, -4), hand + Vector2(9, -9), Color8(96, 68, 42), 3.0)
			draw_line(hand + Vector2(6, -15), hand + Vector2(6, -3), metal, 2.2)
		"staff":
			draw_line(hand + Vector2(1, 12), hand + Vector2(3, -26), Color8(102, 72, 44), 3.2)
			draw_circle(hand + Vector2(3, -29), 3.4, p["accent"].lightened(0.25))
		_:  # blade / sword and anything unclassified
			draw_line(hand, hand + Vector2(6, -16), metal, 3.0)
			draw_line(hand + Vector2(-2, -3), hand + Vector2(3, -1), p["trim"], 2.0)
	if bool(weapon.get("enchanted", false)):
		draw_circle(hand + Vector2(6, -18), 2.2, Color8(150, 225, 255, 200))

func _draw_caravan() -> void:
	var bob := _bob()
	# Wagon bed, canvas hood, crates and two big wheels.
	_poly(PackedVector2Array([Vector2(-20, -16 + bob), Vector2(18, -16 + bob), Vector2(15, -6 + bob), Vector2(-17, -6 + bob)]), Color8(110, 78, 48))
	_poly(PackedVector2Array([Vector2(-17, -16 + bob), Vector2(-12, -34 + bob), Vector2(8, -36 + bob), Vector2(16, -16 + bob)]), Color8(196, 178, 138))
	_poly(PackedVector2Array([Vector2(-12, -34 + bob), Vector2(8, -36 + bob), Vector2(10, -28 + bob), Vector2(-9, -27 + bob)]), Color8(214, 198, 160))
	draw_line(Vector2(-14, -17 + bob), Vector2(-10, -33 + bob), Color8(140, 118, 84), 2.0)
	draw_line(Vector2(12, -17 + bob), Vector2(7, -35 + bob), Color8(140, 118, 84), 2.0)
	_poly(PackedVector2Array([Vector2(10, -24 + bob), Vector2(20, -24 + bob), Vector2(20, -15 + bob), Vector2(10, -15 + bob)]), Color8(128, 92, 56))
	draw_circle(Vector2(-12, -3), 7.0, Color8(74, 54, 36))
	draw_circle(Vector2(-12, -3), 3.0, Color8(150, 118, 76))
	draw_circle(Vector2(12, -3), 7.0, Color8(74, 54, 36))
	draw_circle(Vector2(12, -3), 3.0, Color8(150, 118, 76))
	draw_line(Vector2(18, -12 + bob), Vector2(30, -8), Color8(96, 68, 42), 3.0)

func _draw_lever() -> void:
	_poly(PackedVector2Array([Vector2(-7, 0), Vector2(7, 0), Vector2(5, -10), Vector2(-5, -10)]), Color8(104, 100, 96))
	_poly(PackedVector2Array([Vector2(-5, -10), Vector2(5, -10), Vector2(3, -16), Vector2(-3, -16)]), Color8(128, 124, 118))
	draw_line(Vector2(0, -14), Vector2(9, -30), Color8(96, 68, 42), 4.0)
	draw_circle(Vector2(10, -32), 4.6, Color8(178, 52, 44))
	draw_circle(Vector2(8.6, -33.6), 1.6, Color8(232, 130, 116))

func _draw_enemy() -> void:
	var form := unit_form if not unit_form.is_empty() else unit_id
	if form.contains("dragon"):
		_draw_dragon(form)
	elif form.contains("spider"):
		_draw_spider()
	elif form.contains("ghost") or form.contains("skeleton") or form.contains("zombie"):
		_draw_undead(form)
	elif form.contains("bat") or form.contains("bee"):
		_draw_flyer(form)
	elif form.contains("turtle"):
		_draw_turtle()
	elif form.contains("squirrel"):
		_draw_beast(Color8(150, 96, 52), Color8(176, 118, 66), Color8(40, 30, 20))
	elif form.contains("succubus"):
		_draw_succubus()
	elif form.contains("shaman") or form.contains("druid") or form.contains("necromancer"):
		_draw_caster(form)
	elif unit_id.contains("wisp"):
		_draw_wisp()
	elif unit_id.contains("wolf") or unit_id.contains("hound") or unit_id.contains("ashfang"):
		_draw_beast(Color8(139, 73, 41), Color8(176, 96, 48), Color8(245, 193, 83))
	elif unit_id.contains("mossling") or unit_id.contains("briar") or unit_id.contains("reed"):
		_draw_mossling()
	elif unit_id.contains("troll") or unit_id.contains("ogre") or unit_id.contains("keeper") or unit_id.contains("sage"):
		_draw_brute(Color8(96, 110, 78), Color8(70, 84, 58))
	elif unit_id.contains("orc") or unit_id.contains("captain") or unit_id.contains("chief") or unit_id.contains("raider"):
		_draw_brute(Color8(88, 116, 62), Color8(62, 74, 52))
	elif unit_id.contains("goblin") or unit_id.contains("scout") or unit_id.contains("archer"):
		_draw_goblin()
	else:
		_draw_brute(Color8(110, 84, 66), Color8(80, 62, 48))

func _draw_beast(body: Color, head: Color, eye: Color) -> void:
	var bob := _bob()
	var swing := _swing()
	for leg in [Vector2(-11, -8), Vector2(-5, -8), Vector2(7, -8), Vector2(12, -8)]:
		draw_line(leg + Vector2(0, bob), leg + Vector2(swing * 0.6 * signf(leg.x), 8), body.darkened(0.3), 4.0)
	_ellipse(Vector2(0, -14 + bob), 16.0, 9.0, body.darkened(0.18))
	_ellipse(Vector2(-2, -16 + bob), 13.0, 7.5, body)
	var head_pos := Vector2(15.0 * facing, -20 + bob)
	_ellipse(head_pos, 8.0, 6.5, head)
	_poly(PackedVector2Array([head_pos + Vector2(4 * facing, -3), head_pos + Vector2(13 * facing, 1), head_pos + Vector2(4 * facing, 4)]), head.darkened(0.15))
	_poly(PackedVector2Array([head_pos + Vector2(-4, -6), head_pos + Vector2(-7, -13), head_pos + Vector2(0, -7)]), body.darkened(0.35))
	_poly(PackedVector2Array([head_pos + Vector2(2, -6), head_pos + Vector2(1, -13), head_pos + Vector2(6, -7)]), body.darkened(0.35))
	draw_circle(head_pos + Vector2(3 * facing, -2), 1.4, eye)
	draw_line(Vector2(-15, -18 + bob), Vector2(-24, -10 + bob + swing), body.darkened(0.25), 4.0)

func _draw_mossling() -> void:
	var bob := _bob()
	_ellipse(Vector2(0, -12 + bob), 13.0, 12.0, Color8(46, 82, 48))
	_ellipse(Vector2(-2, -16 + bob), 10.0, 9.0, Color8(79, 126, 57))
	_ellipse(Vector2(-3, -20 + bob), 6.5, 5.5, Color8(111, 151, 63))
	for mark in [Vector2(-8, -18), Vector2(5, -22), Vector2(8, -10), Vector2(-6, -6)]:
		_ellipse(mark + Vector2(0, bob), 2.6, 1.9, Color8(151, 176, 86))
	for thorn in [Vector2(-13, -16), Vector2(12, -18), Vector2(0, -28)]:
		_poly(PackedVector2Array([thorn + Vector2(0, bob), thorn + Vector2(-2, -7 + bob), thorn + Vector2(3, -5 + bob)]), Color8(56, 71, 40))
	draw_circle(Vector2(-3.5, -14 + bob), 1.7, Color8(247, 205, 95))
	draw_circle(Vector2(3.5, -14 + bob), 1.7, Color8(247, 205, 95))
	_ellipse(Vector2(-6, -1), 3.4, 2.0, Color8(61, 98, 49))
	_ellipse(Vector2(6, -1), 3.4, 2.0, Color8(61, 98, 49))

func _draw_wisp() -> void:
	var bob := sin(walk_phase * TAU) * 2.6 if walk_phase >= 0.0 else sin(_idle_phase() * 1.6) * 2.2
	_ellipse(Vector2(0, -20 + bob), 12.0, 11.0, Color(0.17, 0.50, 0.64, 0.35))
	_ellipse(Vector2(0, -21 + bob), 8.5, 8.0, Color8(48, 119, 150, 220))
	_ellipse(Vector2(-1, -24 + bob), 5.0, 4.6, Color8(102, 178, 183))
	_poly(PackedVector2Array([Vector2(-6, -13 + bob), Vector2(0, -4 + bob), Vector2(6, -13 + bob)]), Color(0.3, 0.65, 0.72, 0.5))
	draw_circle(Vector2(-3, -22 + bob), 1.6, Color8(230, 248, 220))
	draw_circle(Vector2(3, -22 + bob), 1.6, Color8(230, 248, 220))
	for mote in [Vector2(-14, -26), Vector2(13, -30), Vector2(-11, -12), Vector2(12, -14)]:
		draw_circle(mote + Vector2(0, bob), 1.6, Color8(137, 214, 205, 200))

func _draw_brute(skin: Color, cloth: Color) -> void:
	var bob := _bob()
	var swing := _swing()
	draw_line(Vector2(-5, -18 + bob), Vector2(-5 + swing, 0), cloth.darkened(0.2), 6.5)
	draw_line(Vector2(5, -18 + bob), Vector2(5 - swing, 0), cloth.darkened(0.3), 6.5)
	_poly(PackedVector2Array([Vector2(-12, -42 + bob), Vector2(12, -42 + bob), Vector2(9, -16 + bob), Vector2(-9, -16 + bob)]), cloth)
	_poly(PackedVector2Array([Vector2(-12, -42 + bob), Vector2(0, -42 + bob), Vector2(0, -16 + bob), Vector2(-9, -16 + bob)]), cloth.lightened(0.1))
	draw_line(Vector2(-12, -40 + bob), Vector2(-17, -20 + bob - swing * 0.7), skin, 6.0)
	draw_line(Vector2(12, -40 + bob), Vector2(17, -20 + bob + swing * 0.7), skin.darkened(0.12), 6.0)
	draw_line(Vector2(17, -20 + bob), Vector2(23, -38 + bob), Color8(96, 68, 42), 4.5)
	_ellipse(Vector2(24, -40 + bob), 4.5, 3.5, Color8(120, 116, 108))
	draw_circle(Vector2(0, -49 + bob), 7.6, skin)
	_poly(PackedVector2Array([Vector2(-7.6, -50 + bob), Vector2(-4, -57 + bob), Vector2(4, -57 + bob), Vector2(7.6, -50 + bob), Vector2(4, -52.5 + bob), Vector2(-4, -52.5 + bob)]), Color8(42, 38, 34))
	draw_circle(Vector2(-2.6, -48 + bob), 1.1, Color8(240, 90, 60))
	draw_circle(Vector2(2.6, -48 + bob), 1.1, Color8(240, 90, 60))
	_poly(PackedVector2Array([Vector2(-4, -43 + bob), Vector2(-2.5, -39 + bob), Vector2(-1, -43 + bob)]), Color8(238, 232, 210))
	_poly(PackedVector2Array([Vector2(1, -43 + bob), Vector2(2.5, -39 + bob), Vector2(4, -43 + bob)]), Color8(238, 232, 210))

func _draw_goblin() -> void:
	var bob := _bob()
	var swing := _swing()
	var skin := Color8(104, 140, 70)
	draw_line(Vector2(-3, -13 + bob), Vector2(-3 + swing, 0), Color8(84, 66, 48), 4.2)
	draw_line(Vector2(3, -13 + bob), Vector2(3 - swing, 0), Color8(74, 58, 42), 4.2)
	_poly(PackedVector2Array([Vector2(-7.5, -30 + bob), Vector2(7.5, -30 + bob), Vector2(6, -12 + bob), Vector2(-6, -12 + bob)]), Color8(110, 84, 54))
	draw_line(Vector2(-7.5, -28 + bob), Vector2(-12, -15 + bob - swing * 0.7), skin, 4.2)
	draw_line(Vector2(7.5, -28 + bob), Vector2(12, -15 + bob + swing * 0.7), skin.darkened(0.1), 4.2)
	if unit_id.contains("archer"):
		draw_arc(Vector2(13, -22 + bob), 9.0, -1.2, 1.2, 12, Color8(96, 68, 42), 2.4)
	else:
		draw_line(Vector2(12, -15 + bob), Vector2(17, -27 + bob), Color8(190, 194, 198), 2.6)
	draw_circle(Vector2(0, -36 + bob), 6.2, skin)
	_poly(PackedVector2Array([Vector2(-6, -38 + bob), Vector2(-14, -42 + bob), Vector2(-6, -33 + bob)]), skin.darkened(0.08))
	_poly(PackedVector2Array([Vector2(6, -38 + bob), Vector2(14, -42 + bob), Vector2(6, -33 + bob)]), skin.darkened(0.08))
	draw_circle(Vector2(-2.2, -35.5 + bob), 1.0, Color8(245, 193, 83))
	draw_circle(Vector2(2.2, -35.5 + bob), 1.0, Color8(245, 193, 83))

func _draw_dragon(form: String) -> void:
	var bob := _bob()
	var body := Color8(146, 62, 44)
	var wing := Color8(196, 96, 52)
	if form.contains("frost"):
		body = Color8(92, 138, 168); wing = Color8(150, 196, 220)
	elif form.contains("bone"):
		body = Color8(196, 188, 164); wing = Color8(168, 158, 132)
	elif form.contains("green"):
		body = Color8(76, 128, 66); wing = Color8(112, 168, 84)
	elif form.contains("ancient"):
		body = Color8(104, 78, 120); wing = Color8(148, 112, 172)
	# Wings behind body, flapping with walk phase.
	var flap := sin(walk_phase * TAU) * 5.0 if walk_phase >= 0.0 else sin(_idle_phase() * 1.4) * 2.2
	_poly(PackedVector2Array([Vector2(-4, -34 + bob), Vector2(-34, -52 + bob + flap), Vector2(-26, -30 + bob), Vector2(-36, -22 + bob + flap), Vector2(-8, -22 + bob)]), wing.darkened(0.15))
	_poly(PackedVector2Array([Vector2(4, -34 + bob), Vector2(34, -52 + bob + flap), Vector2(26, -30 + bob), Vector2(36, -22 + bob + flap), Vector2(8, -22 + bob)]), wing)
	# Tail + body + neck/head.
	draw_line(Vector2(-12, -14 + bob), Vector2(-30, -6 + bob), body.darkened(0.25), 6.0)
	_ellipse(Vector2(0, -18 + bob), 17.0, 12.0, body)
	_ellipse(Vector2(0, -14 + bob), 11.0, 8.0, body.lightened(0.22))
	for leg in [Vector2(-10, -8), Vector2(10, -8)]:
		draw_line(leg + Vector2(0, bob), leg + Vector2(0, 8), body.darkened(0.3), 5.5)
	var head := Vector2(16.0 * facing, -38 + bob)
	draw_line(Vector2(8, -26 + bob), head, body, 9.0)
	_ellipse(head, 9.0, 7.0, body.lightened(0.08))
	_poly(PackedVector2Array([head + Vector2(5 * facing, -3), head + Vector2(16 * facing, 0), head + Vector2(5 * facing, 4)]), body.darkened(0.1))
	for horn in [-1.0, 1.0]:
		_poly(PackedVector2Array([head + Vector2(horn * 4, -6), head + Vector2(horn * 8, -14), head + Vector2(horn * 1, -7)]), Color8(232, 224, 196))
	draw_circle(head + Vector2(3 * facing, -2), 1.6, Color8(255, 190, 60))
	for spike in range(4):
		var sx := -8.0 + float(spike) * 6.0
		_poly(PackedVector2Array([Vector2(sx, -28 + bob), Vector2(sx + 3, -36 + bob), Vector2(sx + 6, -28 + bob)]), wing.darkened(0.3))

func _draw_spider() -> void:
	var bob := _bob()
	var leg_phase := walk_phase * TAU if walk_phase >= 0.0 else _idle_phase() * 0.9
	for side in [-1.0, 1.0]:
		for i in range(4):
			var step := sin(leg_phase + float(i) * 1.7 + (0.0 if side > 0.0 else PI)) * (3.2 if walk_phase >= 0.0 else 1.1)
			var hip: Vector2 = Vector2(side * 8, -14 + bob + float(i) * 2.0)
			var knee := Vector2(side * (18 + i * 2), -22 + bob + float(i) * 3.0 - absf(step) * 0.5)
			var foot: Vector2 = Vector2(side * (24 + i * 2), -2 + step * 0.35)
			draw_line(hip, knee, Color8(52, 44, 58), 3.2)
			draw_line(knee, foot, Color8(52, 44, 58), 2.6)
	_ellipse(Vector2(-4, -16 + bob), 13.0, 10.0, Color8(74, 60, 88))
	_ellipse(Vector2(8, -14 + bob), 8.0, 7.0, Color8(92, 74, 108))
	draw_circle(Vector2(11, -16 + bob), 1.4, Color8(255, 80, 70))
	draw_circle(Vector2(14, -14 + bob), 1.4, Color8(255, 80, 70))

func _draw_undead(form: String) -> void:
	var bob := _bob() - 3.0
	if form.contains("ghost"):
		_ellipse(Vector2(0, -26 + bob), 11.0, 15.0, Color(0.75, 0.85, 0.9, 0.55))
		_poly(PackedVector2Array([Vector2(-11, -18 + bob), Vector2(-6, -6 + bob), Vector2(0, -14 + bob), Vector2(6, -6 + bob), Vector2(11, -18 + bob)]), Color(0.75, 0.85, 0.9, 0.45))
		draw_circle(Vector2(-3.5, -30 + bob), 1.8, Color8(30, 40, 60))
		draw_circle(Vector2(3.5, -30 + bob), 1.8, Color8(30, 40, 60))
		return
	var bone := Color8(222, 216, 196) if form.contains("skeleton") else Color8(128, 148, 104)
	draw_line(Vector2(-4, -16 + bob), Vector2(-4, 0), bone.darkened(0.2), 4.5)
	draw_line(Vector2(4, -16 + bob), Vector2(4, 0), bone.darkened(0.3), 4.5)
	for rib in range(3):
		draw_arc(Vector2(0, -30 + bob + float(rib) * 5.0), 8.0, 0.2, PI - 0.2, 12, bone, 2.4)
	draw_line(Vector2(-8, -34 + bob), Vector2(-14, -20 + bob), bone, 4.0)
	draw_line(Vector2(8, -34 + bob), Vector2(15, -24 + bob), bone.darkened(0.1), 4.0)
	draw_circle(Vector2(0, -42 + bob), 6.8, bone.lightened(0.08))
	draw_circle(Vector2(-2.4, -42 + bob), 1.5, Color8(40, 36, 30))
	draw_circle(Vector2(2.4, -42 + bob), 1.5, Color8(40, 36, 30))

func _draw_flyer(form: String) -> void:
	var bob := sin(walk_phase * TAU) * 3.4 if walk_phase >= 0.0 else -2.0 + sin(_idle_phase() * 1.8) * 1.8
	var body := Color8(84, 70, 96) if form.contains("bat") else Color8(226, 178, 52)
	var flap := sin(walk_phase * TAU * 2.0) * 7.0 if walk_phase >= 0.0 else sin(_idle_phase() * 2.6) * 3.4
	_poly(PackedVector2Array([Vector2(-3, -26 + bob), Vector2(-24, -36 + bob + flap), Vector2(-18, -22 + bob), Vector2(-24, -16 + bob + flap), Vector2(-4, -18 + bob)]), body.darkened(0.2))
	_poly(PackedVector2Array([Vector2(3, -26 + bob), Vector2(24, -36 + bob + flap), Vector2(18, -22 + bob), Vector2(24, -16 + bob + flap), Vector2(4, -18 + bob)]), body.darkened(0.05))
	_ellipse(Vector2(0, -22 + bob), 8.0, 7.0, body)
	if form.contains("bee"):
		draw_line(Vector2(-3, -28 + bob), Vector2(-3, -16 + bob), Color8(48, 40, 28), 3.0)
		draw_line(Vector2(3, -28 + bob), Vector2(3, -16 + bob), Color8(48, 40, 28), 3.0)
	draw_circle(Vector2(-2.5, -24 + bob), 1.3, Color8(255, 90, 80))
	draw_circle(Vector2(2.5, -24 + bob), 1.3, Color8(255, 90, 80))

func _draw_turtle() -> void:
	var bob := _bob()
	for leg in [Vector2(-12, -6), Vector2(12, -6)]:
		_ellipse(leg, 4.5, 3.0, Color8(96, 118, 78))
	_ellipse(Vector2(0, -14 + bob), 18.0, 11.0, Color8(84, 112, 70))
	_ellipse(Vector2(0, -17 + bob), 13.0, 8.0, Color8(110, 140, 84))
	for mark in [Vector2(-7, -18), Vector2(0, -21), Vector2(7, -18), Vector2(0, -13)]:
		_ellipse(mark + Vector2(0, bob), 3.6, 2.6, Color8(76, 100, 60))
	var head := Vector2(19.0 * facing, -14 + bob)
	draw_circle(head, 5.0, Color8(128, 152, 96))
	draw_circle(head + Vector2(2 * facing, -1), 1.1, Color8(36, 34, 26))

func _draw_succubus() -> void:
	var bob := _bob()
	# Bat wings, horns, tail: reads instantly as the charmer (package E).
	for side in [-1.0, 1.0]:
		_poly(PackedVector2Array([Vector2(4 * side, -34 + bob), Vector2(26 * side, -48 + bob),
			Vector2(20 * side, -30 + bob), Vector2(27 * side, -22 + bob), Vector2(8 * side, -18 + bob)]),
			Color8(92, 44, 66))
	draw_line(Vector2(0, -14 + bob), Vector2(10 * facing, -2), Color8(150, 70, 90), 3.0)
	_poly(PackedVector2Array([Vector2(10 * facing, -2), Vector2(16 * facing, -6), Vector2(15 * facing, 2)]), Color8(190, 90, 110))
	_poly(PackedVector2Array([Vector2(-8, -36 + bob), Vector2(8, -36 + bob), Vector2(11, -6 + bob), Vector2(-11, -6 + bob)]), Color8(128, 52, 78))
	draw_circle(Vector2(0, -43 + bob), 6.2, Color8(226, 178, 160))
	for side in [-1.0, 1.0]:
		draw_arc(Vector2(5 * side, -48 + bob), 4.5, -0.4, 2.4, 10, Color8(60, 36, 44), 2.4)
	draw_circle(Vector2(2.2 * facing, -42 + bob), 1.1, Color8(220, 60, 90))
	draw_circle(Vector2(0, -30 + bob), 2.6, Color8(255, 150, 190))

func _draw_caster(form: String) -> void:
	var bob := _bob()
	var robe := Color8(88, 64, 104)
	if form.contains("druid"):
		robe = Color8(74, 104, 62)
	elif form.contains("shaman"):
		robe = Color8(122, 82, 52)
	_poly(PackedVector2Array([Vector2(-9, -36 + bob), Vector2(9, -36 + bob), Vector2(12, -2 + bob), Vector2(-12, -2 + bob)]), robe)
	_poly(PackedVector2Array([Vector2(0, -36 + bob), Vector2(9, -36 + bob), Vector2(12, -2 + bob), Vector2(0, -2 + bob)]), robe.darkened(0.16))
	draw_line(Vector2(11, -4 + bob), Vector2(13, -46 + bob), Color8(96, 68, 42), 3.4)
	draw_circle(Vector2(13, -48 + bob), 4.2, robe.lightened(0.45))
	draw_circle(Vector2(0, -43 + bob), 6.4, Color8(168, 138, 104))
	_poly(PackedVector2Array([Vector2(-7, -44 + bob), Vector2(0, -56 + bob), Vector2(7, -44 + bob), Vector2(4, -46 + bob), Vector2(-4, -46 + bob)]), robe.darkened(0.25))
	draw_circle(Vector2(-2.2, -42 + bob), 1.1, Color8(255, 170, 70))
	draw_circle(Vector2(2.2, -42 + bob), 1.1, Color8(255, 170, 70))

func _ellipse(center: Vector2, radius_x: float, radius_y: float, color: Color) -> void:
	var points := PackedVector2Array()
	for index in range(24):
		var angle := TAU * float(index) / 24.0
		points.append(center + Vector2(cos(angle) * radius_x, sin(angle) * radius_y))
	draw_colored_polygon(points, color)

func _poly(points: PackedVector2Array, color: Color) -> void:
	draw_colored_polygon(points, color)
