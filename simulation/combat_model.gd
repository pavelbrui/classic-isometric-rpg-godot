class_name CombatModel
extends RefCounted

## Two-axis combat (web package D): opposed attack-vs-defence roll,
## defence rating + absorption as separate axes, damage ranges
## (Bless = max, Curse = min), monster resistances by weapon class,
## and weapon-form signatures. Pure functions; EnemyAI applies them.

const FORM_ATTACK := {"blade": 2, "sword": 2, "dagger": 5, "axe": -2, "mace": 0,
	"pole": 3, "spear": 3, "halberd": 3, "bow": 2, "crossbow": -2, "staff": 0, "natural": 0}
const FORM_SPREAD := {"dagger": 0.35, "axe": 0.25, "mace": 0.2, "bow": 0.2,
	"blade": 0.15, "sword": 0.15, "pole": 0.15, "spear": 0.15, "halberd": 0.15,
	"staff": 0.15, "natural": 0.15, "crossbow": 0.1}
const FORM_CLASS := {"blade": "blade", "sword": "blade", "dagger": "blade",
	"axe": "axe", "mace": "blunt", "pole": "pole", "spear": "pole", "halberd": "pole",
	"bow": "shooting", "crossbow": "shooting", "staff": "staff", "natural": "natural"}
const FORM_SKILL := {"blade": "sword", "sword": "sword", "dagger": "sword",
	"axe": "axe", "mace": "blunt", "pole": "pole", "spear": "pole", "halberd": "pole",
	"bow": "bow", "crossbow": "bow", "staff": "staff", "natural": "sword"}
const KIND_DEFENCE := {"ghost": 14, "squirrel": 11, "bat": 9, "bee": 8, "wolf": 8,
	"succubus": 7, "spider": 6, "goblin": 3, "dragon_fire": 2, "dragon_frost": 2,
	"dragon_green": 2, "dragon": 2, "dragon_ancient": 3, "necromancer": 2,
	"turtle": -2, "dino": -3, "ogre": -4, "troll": -5, "zombie": -6}
## Weapon-class resistances by monster form (fraction, web table).
const CLASS_RESISTS := {
	"skeleton": {"blade": 0.25, "shooting": 0.35, "pole": 0.10, "blunt": -0.30, "axe": -0.10},
	"zombie": {"blade": 0.10, "shooting": 0.20, "blunt": -0.20, "axe": -0.10},
	"ghost": {"blade": 0.35, "axe": 0.35, "blunt": 0.35, "pole": 0.35, "shooting": 0.40, "staff": 0.35, "natural": 0.35},
	"turtle": {"shooting": 0.35, "blade": 0.20, "blunt": -0.15, "pole": -0.10},
	"troll": {"blunt": 0.20, "blade": -0.10},
	"ogre": {"blunt": 0.15, "pole": -0.15},
	"dino": {"shooting": 0.20, "pole": -0.20},
	"orc": {"axe": 0.10, "pole": -0.10},
	"dragon": {"shooting": 0.25, "pole": -0.10},
	"dragon_green": {"shooting": 0.25, "pole": -0.10},
	"dragon_fire": {"shooting": 0.25},
	"dragon_frost": {"shooting": 0.25},
	"dragon_ancient": {"shooting": 0.30, "blade": 0.15, "pole": -0.10},
	"dragon_bone": {"blade": 0.25, "shooting": 0.35, "blunt": -0.30},
	"spider": {"blunt": -0.20, "shooting": 0.10},
	"wolf": {"pole": -0.15},
	"bat": {"blunt": -0.15, "shooting": 0.15},
	"bee": {"blunt": -0.10},
	"druid": {"blunt": -0.10},
	"necromancer": {"blunt": -0.10},
	"succubus": {"blade": 0.10},
	"squirrel": {"shooting": 0.10},
}
const UNDEAD := ["skeleton", "zombie", "ghost", "dragon_bone", "necromancer"]

static func weapon_class(form: String) -> String:
	return str(FORM_CLASS.get(form, "natural"))

static func skill_for_form(form: String) -> String:
	return str(FORM_SKILL.get(form, "sword"))

static func attack_rating(unit: Variant, form: String, to_hit_bonus: float = 0.0) -> int:
	var base := 82.0 if unit.kind == "hero" else 76.0
	var mastery := float(unit.mastery.get(skill_for_form(form), 1.0))
	var rating := base + float(unit.reaction) * 1.1 + (mastery - 1.0) * 5.0 \
		+ float(maxi(0, unit.level - 1)) * 1.2 + to_hit_bonus \
		+ float(maxi(0, unit.grade - 1)) * 3.0 + (5.0 if unit.is_boss else 0.0) \
		+ float(FORM_ATTACK.get(form, 0))
	return int(round(rating))

static func defence_rating(unit: Variant, equipment_defence: float = 0.0, has_shield: bool = false, weapon_form: String = "") -> int:
	var rating := 42.0 + float(unit.reaction) + float(maxi(0, unit.level - 1)) * 0.8 \
		+ equipment_defence + float(maxi(0, unit.grade - 1)) * 3.0 \
		+ (6.0 if unit.is_boss else 0.0) + float(KIND_DEFENCE.get(str(unit.form), 0))
	if has_shield:
		rating += (float(unit.mastery.get("shield", 1.0)) - 1.0) * 4.0
	if weapon_form in ["pole", "spear", "halberd"]:
		rating += 7.0
	if unit.has_status("armored"):
		rating += 6.0
	if unit.has_status("cursed"):
		rating -= 8.0
	return int(round(rating))

static func hit_chance(attack: int, defence: int) -> float:
	return clampf(0.5 + float(attack - defence) / 150.0, 0.35, 0.96)

static func damage_range(center: int, form: String) -> Vector2i:
	var spread := float(FORM_SPREAD.get(form, 0.15))
	return Vector2i(maxi(1, int(round(float(center) * (1.0 - spread)))),
		maxi(1, int(round(float(center) * (1.0 + spread)))))

static func roll_damage(center: int, form: String, rng: RandomNumberGenerator, blessed: bool = false, cursed: bool = false) -> int:
	var bounds := damage_range(center, form)
	if blessed and not cursed:
		return bounds.y
	if cursed and not blessed:
		return bounds.x
	return rng.randi_range(bounds.x, bounds.y)

static func class_resist(form: String, weapon_form: String) -> float:
	var table: Dictionary = CLASS_RESISTS.get(form, {})
	return clampf(float(table.get(weapon_class(weapon_form), 0.0)), -0.5, 0.75)

## Signature multiplier + absorption-ignore fraction per form.
static func signature(form: String, target: Variant, target_absorption: int, backstab: bool = false) -> Dictionary:
	match form:
		"dagger":
			return {"mult": 1.25 if backstab else 1.0, "ignore": 0.20 if backstab else 0.10}
		"mace":
			return {"mult": 1.35 if str(target.form) in UNDEAD else 1.0, "ignore": 0.45}
		"pole", "spear", "halberd":
			return {"mult": 1.05, "ignore": 0.10}
		"crossbow":
			return {"mult": 1.0, "ignore": 0.55}
		"axe":
			return {"mult": 1.18 if target_absorption >= 6 else 1.0, "ignore": 0.15 if target_absorption >= 6 else 0.05}
		"bow":
			return {"mult": 1.2 if target_absorption <= 2 else 1.0, "ignore": 0.0}
	return {"mult": 1.0, "ignore": 0.0}

static func absorption_from_armor(armor_total: int, cursed: bool = false) -> int:
	return int(round(float(maxi(0, armor_total - (3 if cursed else 0))) * 0.65))

static func enemy_armor(unit: Variant) -> int:
	var shell := 0
	match str(unit.form):
		"turtle": shell = 8
		"dragon", "dragon_fire", "dragon_frost", "dragon_green": shell = 7
		"dragon_ancient", "dragon_bone": shell = 9
		"skeleton", "zombie": shell = 2
		"ogre", "troll", "dino": shell = 4
		"ghost", "bat", "bee", "squirrel": shell = 0
		_: shell = 2
	return shell + maxi(0, unit.grade - 1) * 2 + (3 if unit.is_boss else 0) + int(unit.script_armor_bonus)

## Analytic expected damage per swing for DPS/EHP balance tests.
static func expected_damage(attack: int, defence: int, center: int, form: String,
		crit_chance: float, absorption: int, target: Variant, blessed: bool = false, cursed: bool = false) -> float:
	var bounds := damage_range(center, form)
	var rolled := float(bounds.y) if blessed and not cursed else float(bounds.x) if cursed and not blessed else float(center)
	var sig := signature(form, target, absorption)
	var raw := rolled * (1.0 + crit_chance * 0.7) * float(sig.mult) * (1.0 - class_resist(str(target.form), form))
	var dealt := maxf(1.0, raw - float(absorption) * (1.0 - float(sig.ignore)))
	return hit_chance(attack, defence) * dealt
