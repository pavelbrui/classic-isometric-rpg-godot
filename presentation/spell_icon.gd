class_name SpellIcon
extends Control

## Stone-tablet spell/technique icons (web PR #26 parity), drawn
## procedurally: earthy school-gradient stone, uneven seams,
## deterministic speckles, pigment glow from below, a bold motif
## silhouette with a dark outline, warm lantern light from the
## top-left, grain, vignette, and a brass frame with corner rivets.
## Motifs are primitive lists (poly/circle/ring/line/rect in unit
## space) so the Control _draw path and the ImageTexture getter
## render exactly the same tablet.

const SpellCatalogScript = preload("res://simulation/spell_catalog.gd")
const HeroClassesScript = preload("res://simulation/hero_classes.gd")

## ability_id -> unique motif id. Every catalog spell and every
## martial technique has its own silhouette.
const MOTIFS := {
	"ember_dart": "ember_dart", "fireball": "flame_orb",
	"flame_wave": "flame_wave", "immolate": "burning_figure",
	"frost_shard": "ice_shard", "frost_nova": "snowflake_burst",
	"ice_lance": "ice_lance", "blizzard": "blizzard_cloud",
	"spark": "spark_star", "lightning": "lightning_bolt",
	"chain_spark": "chain_arcs", "thunderclap": "thunder_rings",
	"rock_throw": "thrown_rock", "stone_curse": "stone_statue",
	"quake": "quake_cracks", "stoneskin": "shield_slab",
	"mend": "mend_heart", "blessing": "blessing_sun",
	"renewal": "renewal_circle", "sanctuary": "sanctuary_dome",
	"shadow_bolt": "shadow_bolt", "drain_life": "drain_heart",
	"wither": "wither_vine", "void_nova": "void_nova",
	"mage_fire_arrow": "fire_arrow_mage", "ice_missile": "ice_missile",
	"stone_missile": "stone_missile", "curse": "curse_eye",
	"wall_of_earth": "wall_bricks", "prismatic_spray": "prism_fan",
	"animate_dead": "grave_hand",
	"power_strike": "sword_strike", "volley": "arrow_volley",
	"fire_arrow": "fire_arrow_bow",
}

## school -> [stone top, stone bottom, pigment main, pigment light]
const PALETTES := {
	"fire": ["#2e1a12", "#140b07", "#b65324", "#d98a4a"],
	"frost": ["#1a2b30", "#0b1417", "#4a7d8c", "#8fb4b8"],
	"storm": ["#262631", "#121218", "#6d7194", "#a8abc0"],
	"earth": ["#2a2a1c", "#14140d", "#707a45", "#a9ad7d"],
	"life": ["#2b2a16", "#141207", "#7d9448", "#d9c46a"],
	"shadow": ["#2b1d30", "#130c17", "#7d548c", "#b08fb5"],
	"martial": ["#30281c", "#171209", "#a07d4c", "#cbb083"],
}
const OUTLINE := Color(10.0 / 255.0, 6.0 / 255.0, 3.0 / 255.0, 0.85)
const BRASS := ["#a8874f", "#6e5736", "#8a6d3b", "#4c3a20"]

static var _texture_cache: Dictionary = {}

var ability_id: String = ""
var school: String = ""
var icon_disabled: bool = false
var icon_highlighted: bool = false

func setup(p_ability_id: String, p_school: String = "", p_disabled: bool = false, p_highlighted: bool = false) -> void:
	ability_id = p_ability_id
	school = p_school if not p_school.is_empty() else school_for(p_ability_id)
	icon_disabled = p_disabled
	icon_highlighted = p_highlighted
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	queue_redraw()

func set_icon_state(p_disabled: bool, p_highlighted: bool) -> void:
	if icon_disabled != p_disabled or icon_highlighted != p_highlighted:
		icon_disabled = p_disabled
		icon_highlighted = p_highlighted
		queue_redraw()

static func motif_for(p_ability_id: String) -> String:
	return str(MOTIFS.get(p_ability_id, ""))

static func all_ability_ids() -> Array[String]:
	var result: Array[String] = []
	for spell_id in SpellCatalogScript.spell_ids():
		result.append(spell_id)
	for technique_id in HeroClassesScript.TECHNIQUE_IDS:
		result.append(str(technique_id))
	return result

static func school_for(p_ability_id: String) -> String:
	if HeroClassesScript.is_technique(p_ability_id):
		return "martial"
	for row in SpellCatalogScript.SPELLS:
		if str(row[0]) == p_ability_id:
			return str(row[1])
	return "storm"

static func palette_for(p_school: String, disabled: bool = false) -> Dictionary:
	var row: Array = PALETTES.get(p_school, PALETTES["storm"])
	var palette := {
		"top": Color.html(str(row[0])), "bottom": Color.html(str(row[1])),
		"main": Color.html(str(row[2])), "light": Color.html(str(row[3])),
	}
	palette["pale"] = (palette["light"] as Color).lerp(Color.WHITE, 0.45)
	palette["deep"] = (palette["main"] as Color).lerp(palette["bottom"], 0.55)
	if disabled:
		for key in palette.keys():
			palette[key] = _desaturate(palette[key])
	return palette

static func _desaturate(color: Color) -> Color:
	var gray := color.r * 0.35 + color.g * 0.5 + color.b * 0.15
	var muted := Color(gray, gray, gray, color.a).lerp(color, 0.25)
	return Color(muted.r * 0.62, muted.g * 0.62, muted.b * 0.62, color.a)

static func _seed_for(p_ability_id: String) -> int:
	var seed_value := 2166136261
	for i in range(p_ability_id.length()):
		seed_value = int((seed_value ^ p_ability_id.unicode_at(i)) * 16777619) & 0x7fffffff
	return seed_value

static func _hash01(seed_value: int, index: int) -> float:
	var value := int((seed_value + index * 2654435761) & 0x7fffffff)
	value = int((value ^ (value >> 13)) * 1274126177) & 0x7fffffff
	return float(value % 10000) / 10000.0

# --- motif primitives -------------------------------------------------

static func _poly(points: Array, color: Color) -> Dictionary:
	var packed := PackedVector2Array()
	for point in points:
		packed.append(point)
	return {"kind": "poly", "points": packed, "color": color}

static func _circ(x: float, y: float, r: float, color: Color) -> Dictionary:
	return {"kind": "circle", "center": Vector2(x, y), "r": r, "color": color}

static func _ring(x: float, y: float, r: float, width: float, color: Color) -> Dictionary:
	return {"kind": "ring", "center": Vector2(x, y), "r": r, "width": width, "color": color}

static func _line(a: Vector2, b: Vector2, width: float, color: Color) -> Dictionary:
	return {"kind": "line", "a": a, "b": b, "width": width, "color": color}

static func _rect(x: float, y: float, w: float, h: float, color: Color) -> Dictionary:
	return {"kind": "rect", "rect": Rect2(x, y, w, h), "color": color}

static func _flame(cx: float, cy: float, s: float, color: Color) -> Dictionary:
	return _poly([
		Vector2(cx, cy - s), Vector2(cx + s * 0.34, cy - s * 0.38),
		Vector2(cx + s * 0.62, cy - s * 0.05), Vector2(cx + s * 0.5, cy + s * 0.55),
		Vector2(cx + s * 0.18, cy + s * 0.82), Vector2(cx - s * 0.2, cy + s * 0.82),
		Vector2(cx - s * 0.52, cy + s * 0.5), Vector2(cx - s * 0.58, cy - s * 0.02),
		Vector2(cx - s * 0.3, cy - s * 0.34), Vector2(cx - s * 0.08, cy - s * 0.62),
	], color)

static func _heart(cx: float, cy: float, s: float, color: Color) -> Dictionary:
	return _poly([
		Vector2(cx, cy + s * 0.85), Vector2(cx - s * 0.85, cy + s * 0.05),
		Vector2(cx - s * 0.8, cy - s * 0.45), Vector2(cx - s * 0.42, cy - s * 0.72),
		Vector2(cx - s * 0.08, cy - s * 0.45), Vector2(cx, cy - s * 0.3),
		Vector2(cx + s * 0.08, cy - s * 0.45), Vector2(cx + s * 0.42, cy - s * 0.72),
		Vector2(cx + s * 0.8, cy - s * 0.45), Vector2(cx + s * 0.85, cy + s * 0.05),
	], color)

static func _arrow(a: Vector2, b: Vector2, color: Color, width: float = 0.055) -> Array:
	var dir := (b - a).normalized()
	var side := Vector2(-dir.y, dir.x)
	return [
		_line(a, b, width, color),
		_poly([b + dir * 0.09, b - dir * 0.05 + side * 0.09, b - dir * 0.05 - side * 0.09], color),
		_poly([a, a + dir * 0.16 + side * 0.1, a + dir * 0.2, a + dir * 0.16 - side * 0.1], color),
	]

static func _bolt(cx: float, cy: float, s: float, color: Color) -> Dictionary:
	return _poly([
		Vector2(cx + s * 0.28, cy - s), Vector2(cx - s * 0.42, cy + s * 0.18),
		Vector2(cx - s * 0.02, cy + s * 0.18), Vector2(cx - s * 0.3, cy + s),
		Vector2(cx + s * 0.46, cy - s * 0.22), Vector2(cx + s * 0.04, cy - s * 0.22),
	], color)

static func _star(cx: float, cy: float, s: float, color: Color, points: int = 4) -> Dictionary:
	var packed: Array = []
	for i in range(points * 2):
		var angle := -PI / 2.0 + float(i) * PI / float(points)
		var radius := s if i % 2 == 0 else s * 0.34
		packed.append(Vector2(cx + cos(angle) * radius, cy + sin(angle) * radius))
	return _poly(packed, color)

static func motif_primitives(motif: String, palette: Dictionary) -> Array:
	var main: Color = palette["main"]
	var light: Color = palette["light"]
	var pale: Color = palette["pale"]
	var deep: Color = palette["deep"]
	var prims: Array = []
	match motif:
		"ember_dart":
			prims.append_array(_arrow(Vector2(0.22, 0.78), Vector2(0.68, 0.32), main))
			prims.append(_flame(0.74, 0.28, 0.2, light))
			prims.append(_circ(0.3, 0.7, 0.05, pale))
		"flame_orb":
			prims.append(_circ(0.5, 0.55, 0.3, main))
			prims.append(_flame(0.5, 0.42, 0.34, light))
			prims.append(_flame(0.5, 0.52, 0.18, pale))
		"flame_wave":
			for i in range(3):
				prims.append(_flame(0.26 + float(i) * 0.24, 0.58 - float(i % 2) * 0.1, 0.3, main if i != 1 else light))
			prims.append(_rect(0.14, 0.78, 0.72, 0.09, deep))
		"burning_figure":
			prims.append(_flame(0.5, 0.42, 0.42, main))
			prims.append(_circ(0.5, 0.34, 0.11, deep))
			prims.append(_poly([Vector2(0.36, 0.86), Vector2(0.42, 0.5), Vector2(0.58, 0.5), Vector2(0.64, 0.86)], deep))
			prims.append(_flame(0.5, 0.6, 0.16, pale))
		"ice_shard":
			prims.append(_poly([Vector2(0.5, 0.1), Vector2(0.68, 0.42), Vector2(0.58, 0.9), Vector2(0.42, 0.9), Vector2(0.32, 0.42)], light))
			prims.append(_poly([Vector2(0.5, 0.1), Vector2(0.58, 0.9), Vector2(0.42, 0.9)], pale))
			prims.append(_line(Vector2(0.2, 0.8), Vector2(0.34, 0.62), 0.045, main))
			prims.append(_line(Vector2(0.8, 0.8), Vector2(0.66, 0.62), 0.045, main))
		"snowflake_burst":
			for i in range(6):
				var angle := float(i) * PI / 3.0
				var tip := Vector2(0.5, 0.5) + Vector2(cos(angle), sin(angle)) * 0.36
				prims.append(_line(Vector2(0.5, 0.5), tip, 0.055, light))
				var mid := Vector2(0.5, 0.5) + Vector2(cos(angle), sin(angle)) * 0.24
				for turn in [-0.7, 0.7]:
					prims.append(_line(mid, mid + Vector2(cos(angle + turn), sin(angle + turn)) * 0.13, 0.04, pale))
			prims.append(_circ(0.5, 0.5, 0.09, pale))
		"ice_lance":
			prims.append(_poly([Vector2(0.82, 0.16), Vector2(0.6, 0.3), Vector2(0.3, 0.72), Vector2(0.2, 0.62), Vector2(0.48, 0.24)], light))
			prims.append(_line(Vector2(0.2, 0.84), Vector2(0.42, 0.58), 0.07, main))
			prims.append(_star(0.76, 0.72, 0.13, pale, 4))
		"blizzard_cloud":
			prims.append(_circ(0.36, 0.42, 0.2, main))
			prims.append(_circ(0.56, 0.34, 0.24, light))
			prims.append(_circ(0.7, 0.46, 0.17, main))
			prims.append(_rect(0.2, 0.42, 0.62, 0.16, light))
			for i in range(5):
				var x := 0.24 + float(i) * 0.13
				prims.append(_line(Vector2(x, 0.66), Vector2(x - 0.06, 0.86), 0.045, pale))
		"spark_star":
			prims.append(_star(0.5, 0.5, 0.4, light, 4))
			prims.append(_circ(0.5, 0.5, 0.1, pale))
			prims.append(_circ(0.2, 0.22, 0.045, main))
			prims.append(_circ(0.82, 0.78, 0.045, main))
		"lightning_bolt":
			prims.append(_bolt(0.5, 0.5, 0.42, light))
			prims.append(_bolt(0.52, 0.52, 0.26, pale))
		"chain_arcs":
			prims.append(_circ(0.24, 0.3, 0.1, light))
			prims.append(_circ(0.78, 0.36, 0.1, light))
			prims.append(_circ(0.5, 0.78, 0.1, light))
			prims.append(_line(Vector2(0.3, 0.34), Vector2(0.46, 0.24), 0.05, pale))
			prims.append(_line(Vector2(0.56, 0.26), Vector2(0.72, 0.34), 0.05, pale))
			prims.append(_line(Vector2(0.72, 0.44), Vector2(0.56, 0.68), 0.05, pale))
			prims.append(_line(Vector2(0.3, 0.38), Vector2(0.44, 0.68), 0.05, main))
		"thunder_rings":
			prims.append(_ring(0.5, 0.52, 0.38, 0.07, main))
			prims.append(_ring(0.5, 0.52, 0.26, 0.06, light))
			prims.append(_bolt(0.5, 0.5, 0.2, pale))
		"thrown_rock":
			prims.append(_poly([Vector2(0.34, 0.3), Vector2(0.62, 0.2), Vector2(0.82, 0.42), Vector2(0.74, 0.72), Vector2(0.44, 0.82), Vector2(0.22, 0.58)], main))
			prims.append(_poly([Vector2(0.34, 0.3), Vector2(0.62, 0.2), Vector2(0.56, 0.5), Vector2(0.3, 0.56)], light))
			prims.append(_line(Vector2(0.14, 0.2), Vector2(0.3, 0.3), 0.05, pale))
			prims.append(_line(Vector2(0.1, 0.42), Vector2(0.24, 0.48), 0.05, pale))
		"stone_statue":
			prims.append(_circ(0.5, 0.26, 0.14, light))
			prims.append(_poly([Vector2(0.34, 0.86), Vector2(0.38, 0.44), Vector2(0.62, 0.44), Vector2(0.66, 0.86)], main))
			prims.append(_line(Vector2(0.38, 0.52), Vector2(0.2, 0.68), 0.09, main))
			prims.append(_line(Vector2(0.62, 0.52), Vector2(0.8, 0.4), 0.09, main))
			prims.append(_line(Vector2(0.44, 0.3), Vector2(0.56, 0.62), 0.035, deep))
			prims.append(_circ(0.45, 0.25, 0.025, deep))
			prims.append(_circ(0.55, 0.25, 0.025, deep))
		"quake_cracks":
			prims.append(_poly([Vector2(0.12, 0.44), Vector2(0.3, 0.26), Vector2(0.52, 0.34), Vector2(0.7, 0.24), Vector2(0.88, 0.44)], main))
			prims.append(_poly([Vector2(0.48, 0.44), Vector2(0.56, 0.44), Vector2(0.46, 0.62), Vector2(0.58, 0.62), Vector2(0.44, 0.9), Vector2(0.4, 0.66), Vector2(0.3, 0.66), Vector2(0.42, 0.52)], light))
			prims.append(_line(Vector2(0.2, 0.62), Vector2(0.36, 0.74), 0.045, pale))
			prims.append(_line(Vector2(0.8, 0.62), Vector2(0.64, 0.74), 0.045, pale))
		"shield_slab":
			prims.append(_poly([Vector2(0.5, 0.12), Vector2(0.78, 0.24), Vector2(0.74, 0.58), Vector2(0.5, 0.9), Vector2(0.26, 0.58), Vector2(0.22, 0.24)], main))
			prims.append(_poly([Vector2(0.5, 0.22), Vector2(0.68, 0.3), Vector2(0.65, 0.55), Vector2(0.5, 0.78), Vector2(0.35, 0.55), Vector2(0.32, 0.3)], light))
			prims.append(_line(Vector2(0.5, 0.3), Vector2(0.5, 0.68), 0.05, deep))
		"mend_heart":
			prims.append(_heart(0.5, 0.52, 0.38, main))
			prims.append(_rect(0.45, 0.34, 0.1, 0.34, pale))
			prims.append(_rect(0.33, 0.46, 0.34, 0.1, pale))
			prims.append(_poly([Vector2(0.74, 0.2), Vector2(0.88, 0.12), Vector2(0.86, 0.3), Vector2(0.74, 0.34)], light))
		"blessing_sun":
			prims.append(_circ(0.5, 0.42, 0.2, light))
			for i in range(8):
				var angle := float(i) * PI / 4.0
				prims.append(_line(Vector2(0.5, 0.42) + Vector2(cos(angle), sin(angle)) * 0.26,
					Vector2(0.5, 0.42) + Vector2(cos(angle), sin(angle)) * 0.38, 0.055, main))
			prims.append(_poly([Vector2(0.2, 0.9), Vector2(0.3, 0.66), Vector2(0.42, 0.78), Vector2(0.5, 0.7), Vector2(0.58, 0.78), Vector2(0.7, 0.66), Vector2(0.8, 0.9)], pale))
		"renewal_circle":
			prims.append(_ring(0.5, 0.5, 0.34, 0.09, main))
			prims.append(_poly([Vector2(0.82, 0.3), Vector2(0.9, 0.52), Vector2(0.66, 0.46)], light))
			prims.append(_poly([Vector2(0.5, 0.72), Vector2(0.5, 0.42), Vector2(0.66, 0.3), Vector2(0.68, 0.52), Vector2(0.54, 0.6)], light))
			prims.append(_poly([Vector2(0.5, 0.72), Vector2(0.5, 0.48), Vector2(0.36, 0.38), Vector2(0.34, 0.58), Vector2(0.46, 0.62)], pale))
		"sanctuary_dome":
			prims.append(_poly([Vector2(0.18, 0.78), Vector2(0.22, 0.48), Vector2(0.36, 0.28), Vector2(0.5, 0.2), Vector2(0.64, 0.28), Vector2(0.78, 0.48), Vector2(0.82, 0.78)], main))
			prims.append(_poly([Vector2(0.3, 0.78), Vector2(0.34, 0.52), Vector2(0.5, 0.34), Vector2(0.66, 0.52), Vector2(0.7, 0.78)], light))
			prims.append(_rect(0.46, 0.52, 0.08, 0.26, pale))
			prims.append(_rect(0.14, 0.78, 0.72, 0.08, deep))
			prims.append(_star(0.5, 0.14, 0.09, pale, 4))
		"shadow_bolt":
			prims.append(_poly([Vector2(0.72, 0.14), Vector2(0.34, 0.52), Vector2(0.52, 0.54), Vector2(0.28, 0.88), Vector2(0.7, 0.44), Vector2(0.5, 0.42)], main))
			prims.append(_circ(0.24, 0.24, 0.06, light))
			prims.append(_circ(0.82, 0.74, 0.05, light))
		"drain_heart":
			prims.append(_heart(0.42, 0.5, 0.34, main))
			prims.append_array(_arrow(Vector2(0.52, 0.5), Vector2(0.84, 0.5), light, 0.07))
			prims.append(_circ(0.86, 0.28, 0.07, pale))
		"wither_vine":
			prims.append(_line(Vector2(0.5, 0.9), Vector2(0.44, 0.62), 0.07, main))
			prims.append(_line(Vector2(0.44, 0.62), Vector2(0.58, 0.4), 0.06, main))
			prims.append(_line(Vector2(0.58, 0.4), Vector2(0.46, 0.18), 0.05, light))
			prims.append(_poly([Vector2(0.46, 0.62), Vector2(0.22, 0.52), Vector2(0.26, 0.72), Vector2(0.44, 0.74)], deep))
			prims.append(_poly([Vector2(0.56, 0.44), Vector2(0.8, 0.5), Vector2(0.72, 0.66), Vector2(0.56, 0.58)], deep))
			prims.append(_circ(0.46, 0.14, 0.08, light))
		"void_nova":
			prims.append(_star(0.5, 0.5, 0.42, main, 8))
			prims.append(_circ(0.5, 0.5, 0.2, deep))
			prims.append(_ring(0.5, 0.5, 0.2, 0.05, light))
			prims.append(_circ(0.5, 0.5, 0.07, pale))
		"fire_arrow_mage":
			prims.append_array(_arrow(Vector2(0.18, 0.82), Vector2(0.66, 0.34), light))
			prims.append(_flame(0.74, 0.28, 0.24, main))
			prims.append(_flame(0.74, 0.32, 0.12, pale))
		"ice_missile":
			prims.append_array(_arrow(Vector2(0.18, 0.82), Vector2(0.64, 0.36), main))
			prims.append(_poly([Vector2(0.86, 0.14), Vector2(0.66, 0.24), Vector2(0.6, 0.44), Vector2(0.76, 0.4)], pale))
			prims.append(_star(0.3, 0.34, 0.1, light, 4))
		"stone_missile":
			prims.append_array(_arrow(Vector2(0.18, 0.82), Vector2(0.6, 0.4), deep))
			prims.append(_poly([Vector2(0.66, 0.18), Vector2(0.86, 0.26), Vector2(0.84, 0.48), Vector2(0.62, 0.46), Vector2(0.56, 0.3)], main))
			prims.append(_poly([Vector2(0.66, 0.18), Vector2(0.86, 0.26), Vector2(0.72, 0.36), Vector2(0.58, 0.3)], light))
		"curse_eye":
			prims.append(_poly([Vector2(0.12, 0.5), Vector2(0.32, 0.28), Vector2(0.68, 0.28), Vector2(0.88, 0.5), Vector2(0.68, 0.72), Vector2(0.32, 0.72)], light))
			prims.append(_circ(0.5, 0.5, 0.17, main))
			prims.append(_circ(0.5, 0.5, 0.08, deep))
			for i in range(3):
				var x := 0.32 + float(i) * 0.18
				prims.append(_line(Vector2(x, 0.24), Vector2(x - 0.04, 0.12), 0.045, main))
		"wall_bricks":
			for row_index in range(3):
				var y := 0.26 + float(row_index) * 0.2
				var offset := 0.12 if row_index % 2 == 1 else 0.0
				for col_index in range(3):
					var x := 0.14 + offset + float(col_index) * 0.24
					if x + 0.2 <= 0.9:
						prims.append(_rect(x, y, 0.2, 0.16, main if (row_index + col_index) % 2 == 0 else light))
			prims.append(_rect(0.12, 0.86, 0.76, 0.07, deep))
		"prism_fan":
			prims.append(_poly([Vector2(0.5, 0.86), Vector2(0.16, 0.3), Vector2(0.34, 0.2)], main))
			prims.append(_poly([Vector2(0.5, 0.86), Vector2(0.34, 0.2), Vector2(0.5, 0.14)], light))
			prims.append(_poly([Vector2(0.5, 0.86), Vector2(0.5, 0.14), Vector2(0.66, 0.2)], pale))
			prims.append(_poly([Vector2(0.5, 0.86), Vector2(0.66, 0.2), Vector2(0.84, 0.3)], main))
			prims.append(_circ(0.5, 0.86, 0.07, pale))
		"grave_hand":
			prims.append(_rect(0.16, 0.82, 0.68, 0.1, deep))
			prims.append(_poly([Vector2(0.38, 0.84), Vector2(0.4, 0.52), Vector2(0.6, 0.52), Vector2(0.62, 0.84)], light))
			for i in range(4):
				var x := 0.4 + float(i) * 0.07
				var top := 0.2 + absf(float(i) - 1.5) * 0.06
				prims.append(_line(Vector2(x, 0.56), Vector2(x + (float(i) - 1.5) * 0.03, top), 0.055, light))
			prims.append(_line(Vector2(0.6, 0.62), Vector2(0.76, 0.5), 0.055, light))
			prims.append(_circ(0.24, 0.68, 0.05, main))
			prims.append(_circ(0.78, 0.76, 0.04, main))
		"sword_strike":
			prims.append(_poly([Vector2(0.8, 0.14), Vector2(0.62, 0.2), Vector2(0.34, 0.56), Vector2(0.44, 0.66), Vector2(0.72, 0.3)], pale))
			prims.append(_line(Vector2(0.3, 0.52), Vector2(0.52, 0.74), 0.08, main))
			prims.append(_line(Vector2(0.4, 0.64), Vector2(0.2, 0.84), 0.09, deep))
			prims.append(_circ(0.18, 0.86, 0.06, light))
			prims.append(_line(Vector2(0.62, 0.66), Vector2(0.84, 0.84), 0.05, light))
			prims.append(_line(Vector2(0.78, 0.6), Vector2(0.88, 0.78), 0.045, main))
		"arrow_volley":
			for i in range(3):
				var x := 0.28 + float(i) * 0.22
				prims.append_array(_arrow(Vector2(x - 0.1, 0.86), Vector2(x + 0.08, 0.24), main if i != 1 else light))
		"fire_arrow_bow":
			prims.append(_line(Vector2(0.3, 0.14), Vector2(0.52, 0.5), 0.07, main))
			prims.append(_line(Vector2(0.52, 0.5), Vector2(0.3, 0.86), 0.07, main))
			prims.append(_line(Vector2(0.3, 0.14), Vector2(0.3, 0.86), 0.03, pale))
			prims.append_array(_arrow(Vector2(0.3, 0.5), Vector2(0.72, 0.5), light))
			prims.append(_flame(0.8, 0.48, 0.18, Color.html("#b65324")))
		_:
			prims.append(_star(0.5, 0.5, 0.36, light, 4))
	return prims

static func _with_outline(prims: Array) -> Array:
	var result: Array = []
	for prim in prims:
		var copy: Dictionary = prim.duplicate()
		copy["color"] = OUTLINE
		match str(prim.kind):
			"poly":
				var centroid := Vector2.ZERO
				for point in prim.points:
					centroid += point
				centroid /= maxf(float(prim.points.size()), 1.0)
				var grown := PackedVector2Array()
				for point in prim.points:
					grown.append(centroid + (point - centroid) * 1.14 + Vector2(0.0, 0.012))
				copy["points"] = grown
			"circle":
				copy["r"] = float(prim.r) * 1.16 + 0.012
			"ring", "line":
				copy["width"] = float(prim.width) + 0.035
			"rect":
				copy["rect"] = (prim.rect as Rect2).grow(0.018)
		result.append(copy)
	result.append_array(prims)
	return result

# --- Control drawing ----------------------------------------------------

func _draw() -> void:
	if ability_id.is_empty() or size.x < 4.0 or size.y < 4.0:
		return
	var palette := palette_for(school, icon_disabled)
	var rect := Rect2(Vector2.ZERO, size)
	var frame := maxf(2.0, minf(size.x, size.y) * 0.075)
	# Brass frame gradient (diagonal strips) + inner dark line.
	var brass: Array[Color] = []
	for hex in BRASS:
		var color := Color.html(str(hex))
		brass.append(_desaturate(color) if icon_disabled else color)
	if icon_highlighted:
		brass[0] = brass[0].lerp(Color.html("#ffe9a8"), 0.55)
	draw_rect(rect, brass[3])
	var strips := 12
	for i in range(strips):
		var t := float(i) / float(strips - 1)
		var color := brass[0].lerp(brass[1], t) if t < 0.5 else brass[2].lerp(brass[3], (t - 0.5) * 2.0)
		draw_rect(Rect2(rect.position.x + rect.size.x * float(i) / strips, rect.position.y,
			rect.size.x / strips + 1.0, frame), color)
		draw_rect(Rect2(rect.position.x, rect.position.y + rect.size.y * float(i) / strips,
			frame, rect.size.y / strips + 1.0), color)
	draw_rect(rect.grow(-frame * 0.55), brass[1], false, maxf(1.0, frame * 0.3))
	var stone := rect.grow(-frame)
	# Stone gradient.
	var rows := 18
	for i in range(rows):
		var t := float(i) / float(rows - 1)
		draw_rect(Rect2(stone.position.x, stone.position.y + stone.size.y * float(i) / rows,
			stone.size.x, stone.size.y / rows + 1.0),
			(palette["top"] as Color).lerp(palette["bottom"], t))
	# Pigment glow rising from the bottom.
	for i in range(8):
		var t := float(i) / 7.0
		var glow: Color = palette["main"]
		glow.a = 0.05 + t * 0.3
		var glow_height := stone.size.y * 0.42 * (1.0 - t * 0.55)
		draw_rect(Rect2(stone.position.x, stone.end.y - glow_height, stone.size.x, glow_height), glow)
	_draw_seams_and_speckles(stone, palette)
	# Motif.
	var motif_rect := stone.grow(-minf(stone.size.x, stone.size.y) * 0.07)
	for prim in _with_outline(motif_primitives(motif_for(ability_id), palette)):
		_draw_prim(prim, motif_rect)
	# Lantern light top-left, grain, vignette.
	for i in range(5):
		var warm := Color(1.0, 0.82, 0.55, 0.1 - float(i) * 0.018)
		draw_circle(stone.position + stone.size * Vector2(0.16, 0.12),
			minf(stone.size.x, stone.size.y) * (0.16 + float(i) * 0.13), warm)
	_draw_speckles(stone, 26, Color(1, 1, 1, 0.07), 500)
	for i in range(4):
		draw_rect(stone.grow(-float(i) * 2.0), Color(0, 0, 0, 0.16 - float(i) * 0.035), false, 2.0)
	draw_rect(stone, Color(0, 0, 0, 0.75), false, maxf(1.0, frame * 0.35))
	# Corner rivets with highlight.
	var rivet := maxf(1.6, frame * 0.34)
	for corner in [rect.position + Vector2(frame * 0.5, frame * 0.5),
			Vector2(rect.end.x - frame * 0.5, rect.position.y + frame * 0.5),
			Vector2(rect.position.x + frame * 0.5, rect.end.y - frame * 0.5),
			rect.end - Vector2(frame * 0.5, frame * 0.5)]:
		draw_circle(corner, rivet, brass[0])
		draw_circle(corner - Vector2(rivet * 0.35, rivet * 0.35), rivet * 0.38, Color(1, 0.95, 0.8, 0.9))
	if icon_highlighted:
		draw_rect(rect.grow(-1.0), Color.html("#ffdf8a"), false, 2.0)

func _draw_seams_and_speckles(stone: Rect2, palette: Dictionary) -> void:
	var seed_value := _seed_for(ability_id)
	var seam_dark := Color(0, 0, 0, 0.45)
	var seam_light := (palette["light"] as Color)
	seam_light.a = 0.28
	# Two uneven horizontal seams with a light lower edge.
	for seam_index in range(2):
		var base_y := stone.position.y + stone.size.y * (0.36 if seam_index == 0 else 0.68)
		var segments := 5
		var previous := Vector2(stone.position.x, base_y + (_hash01(seed_value, seam_index * 17) - 0.5) * stone.size.y * 0.05)
		for i in range(1, segments + 1):
			var point := Vector2(stone.position.x + stone.size.x * float(i) / segments,
				base_y + (_hash01(seed_value, seam_index * 17 + i) - 0.5) * stone.size.y * 0.05)
			draw_line(previous, point, seam_dark, maxf(1.0, stone.size.y * 0.018))
			draw_line(previous + Vector2(0, 1.5), point + Vector2(0, 1.5), seam_light, 1.0)
			previous = point
	# Vertical seams, offset per stone band.
	for band in range(3):
		var x := stone.position.x + stone.size.x * (0.3 + _hash01(seed_value, 90 + band) * 0.42)
		var y0: float = stone.position.y + stone.size.y * float([0.0, 0.36, 0.68][band])
		var y1: float = stone.position.y + stone.size.y * float([0.36, 0.68, 1.0][band])
		draw_line(Vector2(x, y0), Vector2(x + (_hash01(seed_value, 120 + band) - 0.5) * 4.0, y1),
			seam_dark, maxf(1.0, stone.size.x * 0.016))
		draw_line(Vector2(x + 1.5, y0), Vector2(x + 1.5, y1), seam_light, 1.0)
	_draw_speckles(stone, 64, Color(1, 1, 1, 0.09), 0)
	_draw_speckles(stone, 48, Color(0, 0, 0, 0.16), 200)

func _draw_speckles(stone: Rect2, count: int, color: Color, offset: int) -> void:
	var seed_value := _seed_for(ability_id)
	for i in range(count):
		var point := stone.position + Vector2(_hash01(seed_value, offset + i * 2),
			_hash01(seed_value, offset + i * 2 + 1)) * stone.size
		draw_circle(point, maxf(0.7, stone.size.x * 0.012 * (0.5 + _hash01(seed_value, offset + 900 + i))), color)

func _draw_prim(prim: Dictionary, rect: Rect2) -> void:
	var color: Color = prim["color"]
	match str(prim.kind):
		"poly":
			var points := PackedVector2Array()
			for point in prim.points:
				points.append(rect.position + point * rect.size)
			draw_colored_polygon(points, color)
		"circle":
			draw_circle(rect.position + (prim.center as Vector2) * rect.size,
				float(prim.r) * minf(rect.size.x, rect.size.y), color)
		"ring":
			draw_arc(rect.position + (prim.center as Vector2) * rect.size,
				float(prim.r) * minf(rect.size.x, rect.size.y), 0.0, TAU, 48, color,
				float(prim.width) * minf(rect.size.x, rect.size.y), true)
		"line":
			draw_line(rect.position + (prim.a as Vector2) * rect.size,
				rect.position + (prim.b as Vector2) * rect.size,
				color, float(prim.width) * minf(rect.size.x, rect.size.y), true)
		"rect":
			var unit: Rect2 = prim.rect
			draw_rect(Rect2(rect.position + unit.position * rect.size, unit.size * rect.size), color)

# --- texture getter (same primitives, rasterised) -----------------------

static func texture_for(p_ability_id: String, pixel_size: int = 96, disabled: bool = false, highlighted: bool = false) -> ImageTexture:
	var key := "%s|%d|%s|%s" % [p_ability_id, pixel_size, disabled, highlighted]
	if _texture_cache.has(key):
		return _texture_cache[key]
	var icon := SpellIcon.new()
	icon.setup(p_ability_id, "", disabled, highlighted)
	var image := icon.render_to_image(pixel_size)
	icon.free()
	var texture := ImageTexture.create_from_image(image)
	_texture_cache[key] = texture
	return texture

func render_to_image(pixel_size: int) -> Image:
	var image := Image.create(pixel_size, pixel_size, false, Image.FORMAT_RGBA8)
	var palette := palette_for(school, icon_disabled)
	var frame := maxi(3, int(round(float(pixel_size) * 0.075)))
	var brass: Array[Color] = []
	for hex in BRASS:
		var color := Color.html(str(hex))
		brass.append(_desaturate(color) if icon_disabled else color)
	if icon_highlighted:
		brass[0] = brass[0].lerp(Color.html("#ffe9a8"), 0.55)
	for y in range(pixel_size):
		for x in range(pixel_size):
			var color: Color
			if x < frame or y < frame or x >= pixel_size - frame or y >= pixel_size - frame:
				var t := float(x + y) / float(maxi(pixel_size * 2 - 2, 1))
				color = brass[0].lerp(brass[1], t * 2.0) if t < 0.5 else brass[2].lerp(brass[3], (t - 0.5) * 2.0)
			else:
				var t := float(y - frame) / float(maxi(pixel_size - frame * 2 - 1, 1))
				color = (palette["top"] as Color).lerp(palette["bottom"], t)
				if t > 0.58:
					var glow: Color = palette["main"]
					glow.a = (t - 0.58) / 0.42 * 0.38
					color = color.blend(glow)
				var lantern := clampf(1.0 - Vector2(x, y).distance_to(Vector2(pixel_size * 0.16, pixel_size * 0.12)) / (float(pixel_size) * 0.75), 0.0, 1.0)
				color = color.blend(Color(1.0, 0.82, 0.55, lantern * 0.16))
			image.set_pixel(x, y, color)
	# Seams + speckles.
	var seed_value := _seed_for(ability_id)
	for seam_y in [0.36, 0.68]:
		var y := int(float(pixel_size) * seam_y)
		for x in range(frame, pixel_size - frame):
			var jitter := int(round((_hash01(seed_value, x / 12 + int(seam_y * 100.0)) - 0.5) * float(pixel_size) * 0.04))
			_blend_pixel(image, x, clampi(y + jitter, frame, pixel_size - frame - 1), Color(0, 0, 0, 0.45))
			_blend_pixel(image, x, clampi(y + jitter + 1, frame, pixel_size - frame - 1), Color(1, 1, 1, 0.12))
	for i in range(110):
		var x := frame + int(_hash01(seed_value, i * 2) * float(pixel_size - frame * 2))
		var y := frame + int(_hash01(seed_value, i * 2 + 1) * float(pixel_size - frame * 2))
		_blend_pixel(image, x, y, Color(1, 1, 1, 0.1) if i % 2 == 0 else Color(0, 0, 0, 0.18))
	# Motif primitives.
	var inset := float(frame) + float(pixel_size) * 0.055
	var motif_rect := Rect2(inset, inset, float(pixel_size) - inset * 2.0, float(pixel_size) - inset * 2.0)
	for prim in _with_outline(motif_primitives(motif_for(ability_id), palette)):
		_raster_prim(image, prim, motif_rect)
	# Vignette + inner dark line + rivets.
	for y in range(frame, pixel_size - frame):
		for x in range(frame, pixel_size - frame):
			var edge := mini(mini(x - frame, y - frame), mini(pixel_size - frame - 1 - x, pixel_size - frame - 1 - y))
			if edge < 3:
				_blend_pixel(image, x, y, Color(0, 0, 0, 0.34 - float(edge) * 0.09))
	var rivet := maxf(1.6, float(frame) * 0.34)
	for corner in [Vector2(frame * 0.5, frame * 0.5), Vector2(pixel_size - frame * 0.5, frame * 0.5),
			Vector2(frame * 0.5, pixel_size - frame * 0.5), Vector2(pixel_size - frame * 0.5, pixel_size - frame * 0.5)]:
		_raster_circle(image, corner, rivet, brass[0])
		_raster_circle(image, corner - Vector2(rivet * 0.35, rivet * 0.35), rivet * 0.38, Color(1, 0.95, 0.8, 0.9))
	if icon_highlighted:
		for i in range(pixel_size):
			_blend_pixel(image, i, 0, Color.html("#ffdf8a"))
			_blend_pixel(image, i, pixel_size - 1, Color.html("#ffdf8a"))
			_blend_pixel(image, 0, i, Color.html("#ffdf8a"))
			_blend_pixel(image, pixel_size - 1, i, Color.html("#ffdf8a"))
	return image

static func _blend_pixel(image: Image, x: int, y: int, color: Color) -> void:
	if x < 0 or y < 0 or x >= image.get_width() or y >= image.get_height():
		return
	image.set_pixel(x, y, image.get_pixel(x, y).blend(color))

static func _raster_circle(image: Image, center: Vector2, radius: float, color: Color) -> void:
	var x0 := maxi(0, int(floor(center.x - radius)))
	var x1 := mini(image.get_width() - 1, int(ceil(center.x + radius)))
	var y0 := maxi(0, int(floor(center.y - radius)))
	var y1 := mini(image.get_height() - 1, int(ceil(center.y + radius)))
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			if Vector2(x, y).distance_to(center) <= radius:
				_blend_pixel(image, x, y, color)

static func _raster_prim(image: Image, prim: Dictionary, rect: Rect2) -> void:
	var color: Color = prim["color"]
	var unit := minf(rect.size.x, rect.size.y)
	match str(prim.kind):
		"rect":
			var r: Rect2 = prim.rect
			var pixel_rect := Rect2(rect.position + r.position * rect.size, r.size * rect.size)
			for y in range(maxi(0, int(pixel_rect.position.y)), mini(image.get_height(), int(ceil(pixel_rect.end.y)))):
				for x in range(maxi(0, int(pixel_rect.position.x)), mini(image.get_width(), int(ceil(pixel_rect.end.x)))):
					_blend_pixel(image, x, y, color)
		"circle":
			_raster_circle(image, rect.position + (prim.center as Vector2) * rect.size, float(prim.r) * unit, color)
		"ring":
			var center: Vector2 = rect.position + (prim.center as Vector2) * rect.size
			var radius := float(prim.r) * unit
			var half := float(prim.width) * unit * 0.5
			var extent := radius + half + 1.0
			for y in range(maxi(0, int(center.y - extent)), mini(image.get_height(), int(center.y + extent) + 1)):
				for x in range(maxi(0, int(center.x - extent)), mini(image.get_width(), int(center.x + extent) + 1)):
					if absf(Vector2(x, y).distance_to(center) - radius) <= half:
						_blend_pixel(image, x, y, color)
		"line":
			var a: Vector2 = rect.position + (prim.a as Vector2) * rect.size
			var b: Vector2 = rect.position + (prim.b as Vector2) * rect.size
			var half := float(prim.width) * unit * 0.5
			var bounds := Rect2(a, Vector2.ZERO).expand(b).grow(half + 1.0)
			for y in range(maxi(0, int(bounds.position.y)), mini(image.get_height(), int(ceil(bounds.end.y)))):
				for x in range(maxi(0, int(bounds.position.x)), mini(image.get_width(), int(ceil(bounds.end.x)))):
					if _distance_to_segment(Vector2(x, y), a, b) <= half:
						_blend_pixel(image, x, y, color)
		"poly":
			var points := PackedVector2Array()
			var bounds := Rect2()
			for i in range(prim.points.size()):
				var point: Vector2 = rect.position + (prim.points[i] as Vector2) * rect.size
				points.append(point)
				bounds = Rect2(point, Vector2.ZERO) if i == 0 else bounds.expand(point)
			for y in range(maxi(0, int(bounds.position.y)), mini(image.get_height(), int(ceil(bounds.end.y)))):
				for x in range(maxi(0, int(bounds.position.x)), mini(image.get_width(), int(ceil(bounds.end.x)))):
					if Geometry2D.is_point_in_polygon(Vector2(x, y), points):
						_blend_pixel(image, x, y, color)

static func _distance_to_segment(point: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := 0.0 if ab.length_squared() <= 0.0 else clampf((point - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	return point.distance_to(a + ab * t)
