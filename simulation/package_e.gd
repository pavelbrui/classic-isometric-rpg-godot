class_name PackageE
extends RefCounted

## Living-world rules (web package E), adapted to Godot: inn quest
## board, treasure variance, succubus charm, downed heroes, unique
## items and equipment sets. Pure data/formulas; TownSystem and
## MissionState own the state transitions.

const INN_TYPES := {
	"delivery": {"base": 85, "per_chapter": 13, "days": 3},
	"caravan": {"base": 125, "per_chapter": 19, "days": 4},
	"defense": {"base": 115, "per_chapter": 17, "days": 4},
	"escort": {"base": 115, "per_chapter": 18, "days": 4},
	"nest": {"base": 70, "per_chapter": 16, "days": 4},
	"lost": {"base": 80, "per_chapter": 15, "days": 4},
}
const NEST_FORMS := [
	[1, "wolf", 5], [2, "spider", 5], [3, "skeleton", 6], [5, "ghost", 4],
	[7, "necromancer", 3], [8, "succubus", 3], [10, "ogre", 3],
]
const DOWNED_TICKS := 900 # 45 s at 20 ticks/s
const CHARM_TICKS := 120 # 6 s
const CHARM_BOSS_TICKS := 160 # 8 s
const CHARM_COOLDOWN_TICKS := 280 # 14 s

static func inn_board(town_id: String, chapter: int, day: int) -> Array[Dictionary]:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(hash("inn:%s:ch%d:day%d" % [town_id, chapter, day]))
	var types: Array = INN_TYPES.keys()
	# Fisher-Yates with the seeded RNG: distinct kinds on one board.
	for i in range(types.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = types[i]
		types[i] = types[j]
		types[j] = tmp
	var board: Array[Dictionary] = []
	for index in range(3):
		var kind := str(types[index])
		var row: Dictionary = INN_TYPES[kind]
		var jitter := rng.randf_range(0.88, 1.12)
		var gold := mini(90 + 24 * chapter,
			int(round(float(int(row.base) + int(row.per_chapter) * chapter) * jitter)))
		var quest := {
			"id": "inn_%s_d%d_%s" % [town_id, day, kind],
			"town_id": town_id, "type": kind, "chapter": chapter,
			"state": "available", "gold": gold,
			"accepted_day": 0, "deadline_day": day + int(row.days),
			"form": "", "target": 0, "baseline_kills": 0,
		}
		if kind == "nest":
			var nest := _nest_for_chapter(chapter, rng)
			quest["form"] = str(nest[0])
			quest["target"] = int(nest[1])
		board.append(quest)
	return board

static func _nest_for_chapter(chapter: int, rng: RandomNumberGenerator) -> Array:
	var eligible: Array = []
	for row in NEST_FORMS:
		if int(row[0]) <= chapter:
			eligible.append(row)
	if eligible.is_empty():
		eligible.append(NEST_FORMS[0])
	var picked: Array = eligible[rng.randi_range(0, eligible.size() - 1)]
	return [str(picked[1]), int(picked[2])]

## Treasure variance: EV stays near the authored base while single
## chests swing from nearly empty to a jackpot with a bonus item.
static func treasure_roll(base_gold: int, item_count: int, seed_value: int) -> Dictionary:
	var effective := base_gold + 12 * item_count
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var roll := rng.randf()
	var tier := "normal"
	var gold := 0
	var bonus_item := false
	if roll < 0.10:
		tier = "empty"
		gold = int(round(float(effective) * rng.randf_range(0.0, 0.08)))
	elif roll < 0.82:
		gold = int(round(float(effective) * rng.randf_range(0.65, 1.25)))
	elif roll < 0.96:
		tier = "rich"
		gold = int(round(float(effective) * rng.randf_range(1.45, 2.0)))
	else:
		tier = "jackpot"
		gold = int(round(float(effective) * rng.randf_range(2.6, 3.5))) + 40
		bonus_item = true
	return {"gold": maxi(0, gold), "tier": tier, "bonus_item": bonus_item,
		"effective_base": effective}

static func charm_chance(spirit: int, astral_resist_percent: float = 0.0, boss: bool = false) -> float:
	var resist := clampf(astral_resist_percent / 100.0, -0.5, 0.75)
	return clampf(0.72 - float(maxi(0, spirit - 8)) * 0.025 - resist * 0.55 \
		+ (0.12 if boss else 0.0), 0.12, 0.85)

static func downed_death_hp(max_hp: int) -> int:
	return -maxi(20, int(round(float(max_hp) * 0.35)))

## Unique items: never sold (price 0, no shelf), strong fixed
## enchantments. Set pieces share set_id; bonuses stack 2+3.
static func special_item_defs() -> Array[Dictionary]:
	return [
		{"id": "unique_quiet_road_blade", "name_key": "item.unique.quiet_road_blade.name",
			"equip_slot": "weapon", "form": "blade", "base": "blade", "material": "mithril",
			"quality": "legendary", "damage_bonus": 9, "weight": 2.2, "durability_max": 120,
			"price": 0, "unique_id": "quiet_road_blade",
			"enchantments": [{"kind": "crit", "power": 8.0}, {"kind": "to_hit", "power": 6.0},
				{"kind": "elem_damage", "power": 5.0, "element": "astral"}]},
		{"id": "unique_vesel_wall_shield", "name_key": "item.unique.vesel_wall_shield.name",
			"equip_slot": "shield", "form": "shield", "base": "shield", "material": "steel",
			"quality": "legendary", "armor_bonus": 8, "weight": 5.5, "durability_max": 140,
			"price": 0, "unique_id": "vesel_wall_shield",
			"enchantments": [{"kind": "max_hp", "power": 45.0}, {"kind": "resist", "power": 20.0, "element": "fire"}]},
		{"id": "unique_ash_dawn_bow", "name_key": "item.unique.ash_dawn_bow.name",
			"equip_slot": "weapon", "form": "bow", "base": "bow", "material": "magic_wood",
			"quality": "legendary", "damage_bonus": 8, "weight": 1.4, "durability_max": 100,
			"price": 0, "unique_id": "ash_dawn_bow",
			"enchantments": [{"kind": "crit", "power": 10.0},
				{"kind": "elem_damage", "power": 6.0, "element": "fire"}]},
		{"id": "unique_seven_roads_amulet", "name_key": "item.unique.seven_roads_amulet.name",
			"equip_slot": "charm", "form": "charm", "base": "charm", "material": "crystal",
			"quality": "legendary", "weight": 0.3, "durability_max": 90,
			"price": 0, "unique_id": "seven_roads_amulet",
			"enchantments": [{"kind": "attr_spirit", "power": 2.0}, {"kind": "magic_power", "power": 12.0},
				{"kind": "resist", "power": 25.0, "element": "astral"}]},
		{"id": "set_roadwarden_helm", "name_key": "item.set.roadwarden_helm.name",
			"equip_slot": "helm", "form": "helm", "base": "helm", "material": "steel",
			"quality": "fine", "armor_bonus": 3, "weight": 2.0, "durability_max": 80,
			"price": 0, "set_id": "roadwarden"},
		{"id": "set_roadwarden_mail", "name_key": "item.set.roadwarden_mail.name",
			"equip_slot": "armor", "form": "armor", "base": "armor", "material": "steel",
			"quality": "fine", "armor_bonus": 6, "weight": 9.0, "durability_max": 100,
			"price": 0, "set_id": "roadwarden"},
		{"id": "set_roadwarden_boots", "name_key": "item.set.roadwarden_boots.name",
			"equip_slot": "boots", "form": "boots", "base": "boots", "material": "leather",
			"quality": "fine", "armor_bonus": 2, "weight": 1.5, "durability_max": 70,
			"price": 0, "set_id": "roadwarden"},
		{"id": "set_quiet_dawn_robe", "name_key": "item.set.quiet_dawn_robe.name",
			"equip_slot": "armor", "form": "armor", "base": "armor", "material": "cloth",
			"quality": "fine", "armor_bonus": 3, "weight": 3.0, "durability_max": 70,
			"price": 0, "set_id": "quiet_dawn"},
		{"id": "set_quiet_dawn_hood", "name_key": "item.set.quiet_dawn_hood.name",
			"equip_slot": "helm", "form": "helm", "base": "helm", "material": "cloth",
			"quality": "fine", "weight": 0.8, "durability_max": 70,
			"price": 0, "set_id": "quiet_dawn"},
		{"id": "set_quiet_dawn_ring", "name_key": "item.set.quiet_dawn_ring.name",
			"equip_slot": "charm", "form": "charm", "base": "charm", "material": "silver",
			"quality": "fine", "weight": 0.2, "durability_max": 90,
			"price": 0, "set_id": "quiet_dawn"},
	]

## Set bonuses by equipped piece count per set (2- and 3-piece stack).
## Keys mirror Enchant.totals so MissionState can merge them.
static func set_bonus_totals(counts: Dictionary) -> Dictionary:
	var result := {"armor": 0.0, "max_hp": 0.0, "max_mp": 0.0, "magic_power": 0.0,
		"mp_regen": 0.0, "attr_reaction": 0.0, "attr_mind": 0.0, "attr_spirit": 0.0,
		"speed_percent": 0.0, "resist": {}}
	var roadwarden := int(counts.get("roadwarden", 0))
	if roadwarden >= 2:
		result.armor = float(result.armor) + 2.0
		result.max_hp = float(result.max_hp) + 35.0
	if roadwarden >= 3:
		result.speed_percent = 14.0
		result.attr_reaction = float(result.attr_reaction) + 1.0
		result.resist["earth"] = 15.0
	var dawn := int(counts.get("quiet_dawn", 0))
	if dawn >= 2:
		result.max_mp = float(result.max_mp) + 45.0
		result.attr_mind = float(result.attr_mind) + 1.0
	if dawn >= 3:
		result.magic_power = float(result.magic_power) + 10.0
		result.mp_regen = float(result.mp_regen) + 1.2
		result.attr_spirit = float(result.attr_spirit) + 1.0
	return result
