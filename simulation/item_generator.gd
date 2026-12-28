class_name ItemGenerator
extends RefCounted

## Procedural items material x quality x affix (web parity tables, own names).

const MATERIALS := [
	{"id": "copper", "power": 1, "price": 20}, {"id": "bronze", "power": 2, "price": 35},
	{"id": "iron", "power": 3, "price": 55}, {"id": "steel", "power": 4, "price": 85},
	{"id": "silver", "power": 5, "price": 130}, {"id": "mithril", "power": 7, "price": 220},
	{"id": "adamantine", "power": 9, "price": 360},
]
const QUALITIES := [
	{"id": "crude", "mult": 0.8}, {"id": "common", "mult": 1.0}, {"id": "fine", "mult": 1.2},
	{"id": "masterwork", "mult": 1.45}, {"id": "legendary", "mult": 1.8},
]
const AFFIXES := [
	{"id": "none", "bonus": 0}, {"id": "of_the_bear", "bonus": 2}, {"id": "of_embers", "bonus": 3},
	{"id": "of_frost", "bonus": 3}, {"id": "of_storms", "bonus": 4}, {"id": "of_warding", "bonus": 4},
]
const SLOT_WEIGHTS := {"blade": 2.5, "armor": 9.0, "shield": 5.0, "helm": 2.0, "boots": 1.5, "charm": 0.3}
const BASES := [
	{"id": "blade", "slot": "weapon"}, {"id": "dagger", "slot": "weapon"},
	{"id": "mace", "slot": "weapon"}, {"id": "axe", "slot": "weapon"},
	{"id": "pole", "slot": "weapon"}, {"id": "bow", "slot": "weapon"},
	{"id": "crossbow", "slot": "weapon"}, {"id": "staff", "slot": "weapon"},
	{"id": "armor", "slot": "armor"}, {"id": "shield", "slot": "shield"},
	{"id": "helm", "slot": "helm"}, {"id": "boots", "slot": "boots"},
	{"id": "charm", "slot": "charm"},
]
const EnchantScript = preload("res://simulation/enchant.gd")

static func generate(seed_value: int, tier: int = 1) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var material: Dictionary = MATERIALS[clampi(rng.randi_range(0, 2 + tier), 0, MATERIALS.size() - 1)]
	var quality: Dictionary = QUALITIES[clampi(rng.randi_range(0, 1 + tier), 0, QUALITIES.size() - 1)]
	var affix: Dictionary = AFFIXES[rng.randi_range(0, AFFIXES.size() - 1)] if rng.randf() < 0.45 else AFFIXES[0]
	var base: Dictionary = BASES[rng.randi_range(0, BASES.size() - 1)]
	var power := int(round(float(material.power) * float(quality.mult))) + int(affix.bonus)
	var price := int(round(float(material.price) * float(quality.mult) * (1.0 + float(affix.bonus) * 0.25)))
	# MagCap enchanting (package B): better tiers enchant more often.
	var enchantments: Array = []
	if rng.randf() < 0.25 + float(tier) * 0.12:
		enchantments = EnchantScript.generate(seed_value * 31 + 7, str(material.id), str(quality.id), str(base.slot))
		price += EnchantScript.price_bonus(enchantments)
	return {
		"id": "gen_%s_%s_%s_%s" % [quality.id, material.id, base.id, affix.id],
		"material": material.id, "quality": quality.id, "affix": affix.id,
		"base": base.id, "form": base.id, "equip_slot": base.slot,
		"armor_bonus": power if base.slot in ["armor", "shield", "helm", "boots"] else 0,
		"damage_bonus": power if base.slot == "weapon" else 0,
		"weight": float(SLOT_WEIGHTS.get(str(base.slot), 1.0)),
		"durability_max": 40 + power * 8,
		"price": price,
		"enchantments": enchantments,
	}
