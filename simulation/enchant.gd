class_name Enchant
extends RefCounted

## MagCap enchanting (web package B): an item's material x quality
## sets a magic budget; 1-3 effects are generated inside it, never
## above it. Two or more effects of one element resonate (+25%
## power, teach_spell excluded). Cast-on-hit weapons proc a spell
## on physical hits. Generated loot arrives enchanted; the forge
## can add one effect to an existing item within its budget.

const MATERIAL_MAGCAP := {
	"cloth": 14, "wood": 10, "leather": 8, "bone": 16, "bronze": 12,
	"copper": 12, "iron": 9, "steel": 14, "obsidian": 26, "silver": 38,
	"gold": 46, "magic_wood": 42, "dragon_leather": 34, "mithril": 44,
	"adamantine": 40, "adamant": 40, "meteor": 58, "crystal": 72,
}
const QUALITY_MULT := {
	"crude": 0.5, "bad": 0.5, "common": 1.0, "uncommon": 1.4,
	"fine": 1.9, "good": 1.9, "rare": 2.6, "masterwork": 2.6,
	"very_rare": 3.6, "legendary": 3.6, "elven": 5.0,
}
const ELEMENTS := ["fire", "frost", "storm", "earth", "shadow"]
const CAST_ON_HIT_SPELLS := {
	"fire": "fireball", "frost": "ice_lance", "storm": "lightning",
	"earth": "rock_throw", "shadow": "drain_life",
}
const TEACH_SPELLS := ["blessing", "stoneskin", "mend", "wall_of_earth"]

## kind: [cost_per_power, min_cost, max_power, weight, slots]
const EFFECT_POOL := {
	"attr_body": [16.0, 16, 6.0, 6], "attr_reaction": [16.0, 16, 6.0, 6],
	"attr_mind": [16.0, 16, 6.0, 6], "attr_spirit": [14.0, 14, 6.0, 5],
	"max_hp": [0.55, 8, 160.0, 7], "max_mp": [0.6, 8, 140.0, 6],
	"hp_regen": [9.0, 12, 9.0, 4], "mp_regen": [8.0, 10, 8.0, 4],
	"damage": [4.5, 14, 36.0, 8], "armor": [5.0, 10, 18.0, 7],
	"crit": [4.0, 12, 16.0, 5], "to_hit": [3.0, 10, 14.0, 4],
	"lifesteal": [6.0, 18, 18.0, 3], "magic_power": [1.6, 8, 60.0, 6],
	"resist": [1.5, 8, 45.0, 4], "elem_damage": [3.4, 12, 30.0, 6],
	"cast_on_hit": [55.0, 55, 2.2, 5], "teach_spell": [90.0, 90, 1.0, 1],
}

static func budget(material: String, quality: String) -> int:
	var cap := int(MATERIAL_MAGCAP.get(material, 10))
	var mult := float(QUALITY_MULT.get(quality, 1.0))
	return maxi(4, int(round(float(cap) * mult)))

static func effect_cost(kind: String, power: float) -> int:
	var row: Array = EFFECT_POOL.get(kind, [10.0, 10, 10.0, 1])
	return maxi(int(row[1]), int(round(float(row[0]) * power)))

static func spent(effects: Array) -> int:
	var total := 0
	for effect_value in effects:
		var effect: Dictionary = effect_value
		total += int(effect.get("cost", effect_cost(str(effect.get("kind", "")), float(effect.get("power", 0.0)))))
	return total

static func effect_count_for_budget(budget_value: int, rng: RandomNumberGenerator) -> int:
	var count := 1 + (1 if rng.randf() < 0.5 else 0) + (1 if rng.randf() < 0.25 else 0)
	if budget_value < 30:
		count = mini(count, 1)
	elif budget_value < 70:
		count = mini(count, 2)
	return count

static func _allowed_kinds(slot: String) -> Array[String]:
	var kinds: Array[String] = ["attr_body", "attr_reaction", "attr_mind", "attr_spirit",
		"max_hp", "max_mp", "hp_regen", "mp_regen", "crit", "to_hit", "magic_power", "resist"]
	if slot in ["weapon", "charm"]:
		kinds.append("damage")
		kinds.append("elem_damage")
	if slot == "weapon":
		kinds.append("lifesteal")
		kinds.append("cast_on_hit")
	if slot in ["armor", "shield", "helm", "boots"]:
		kinds.append("armor")
	if slot in ["weapon", "charm"]:
		kinds.append("teach_spell")
	return kinds

## Generate 1-3 effects inside the budget. Deterministic per seed.
static func generate(seed_value: int, material: String, quality: String, slot: String) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var budget_value := budget(material, quality)
	var count := effect_count_for_budget(budget_value, rng)
	var allowed := _allowed_kinds(slot)
	var shares: Array[float] = []
	var share_total := 0.0
	for i in range(count):
		var share := 0.35 + rng.randf()
		shares.append(share)
		share_total += share
	var effects: Array = []
	var used: Dictionary = {}
	var remaining := budget_value
	for i in range(count):
		var kind := ""
		for attempt in range(24):
			var candidate := str(allowed[rng.randi_range(0, allowed.size() - 1)])
			var element := ""
			if candidate in ["resist", "elem_damage", "cast_on_hit"]:
				element = str(ELEMENTS[rng.randi_range(0, ELEMENTS.size() - 1)])
			var key := candidate + ":" + element
			if used.has(key):
				continue
			if candidate in ["cast_on_hit", "teach_spell"] and used.has(candidate + ":any"):
				continue
			kind = candidate
			used[key] = true
			used[candidate + ":any"] = true
			var row: Array = EFFECT_POOL[kind]
			var share_budget := int(round(float(budget_value) * shares[i] / share_total))
			share_budget = mini(share_budget, remaining - (count - i - 1) * 8)
			if share_budget < int(row[1]):
				kind = ""
				continue
			var power := minf(float(row[2]), float(share_budget) / float(row[0]))
			if kind == "cast_on_hit":
				power = clampf(power, 0.7, 2.2)
			elif kind == "teach_spell":
				power = 1.0
			else:
				power = maxf(1.0, floor(power))
			var cost := effect_cost(kind, power)
			if cost > remaining:
				kind = ""
				continue
			var effect := {"kind": kind, "power": power, "cost": cost}
			if not element.is_empty():
				effect["element"] = element
			if kind == "cast_on_hit":
				effect["spell"] = str(CAST_ON_HIT_SPELLS.get(element, "fireball"))
			if kind == "teach_spell":
				effect["spell"] = str(TEACH_SPELLS[rng.randi_range(0, TEACH_SPELLS.size() - 1)])
			effects.append(effect)
			remaining -= cost
			break
	return effects

## Resonance: >=2 effects sharing an element gain +25% power
## (teach_spell excluded, never stacks beyond x1.25).
static func resonance_elements(effects: Array) -> Array[String]:
	var counts: Dictionary = {}
	for effect_value in effects:
		var element := str(effect_value.get("element", ""))
		if not element.is_empty():
			counts[element] = int(counts.get(element, 0)) + 1
	var result: Array[String] = []
	for element in counts.keys():
		if int(counts[element]) >= 2:
			result.append(str(element))
	return result

static func effective_power(effect: Dictionary, effects: Array) -> float:
	var power := float(effect.get("power", 0.0))
	var element := str(effect.get("element", ""))
	if str(effect.get("kind", "")) != "teach_spell" and not element.is_empty() \
			and resonance_elements(effects).has(element):
		power *= 1.25
	return power

## Sum equipped enchantments into combat totals. elem_damage takes
## the strongest per element (same element sums), resists cap 75%.
static func totals(effect_lists: Array) -> Dictionary:
	var result := {"damage": 0.0, "armor": 0.0, "crit": 0.0, "to_hit": 0.0,
		"lifesteal": 0.0, "magic_power": 0.0, "max_hp": 0.0, "max_mp": 0.0,
		"hp_regen": 0.0, "mp_regen": 0.0, "attr_body": 0.0, "attr_reaction": 0.0,
		"attr_mind": 0.0, "attr_spirit": 0.0, "resist": {}, "elem_damage": {},
		"cast_on_hit": {}, "teach_spells": []}
	for effects_value in effect_lists:
		var effects: Array = effects_value
		for effect_value in effects:
			var effect: Dictionary = effect_value
			var kind := str(effect.get("kind", ""))
			var power := effective_power(effect, effects)
			match kind:
				"resist":
					var element := str(effect.get("element", ""))
					result.resist[element] = minf(75.0, float(result.resist.get(element, 0.0)) + power)
				"elem_damage":
					var element := str(effect.get("element", ""))
					result.elem_damage[element] = float(result.elem_damage.get(element, 0.0)) + power
				"cast_on_hit":
					if result.cast_on_hit.is_empty():
						result.cast_on_hit = {"spell": str(effect.get("spell", "fireball")), "power": power}
				"teach_spell":
					if not result.teach_spells.has(str(effect.get("spell", ""))):
						result.teach_spells.append(str(effect.get("spell", "")))
				_:
					if result.has(kind):
						result[kind] = float(result[kind]) + power
	return result

static func cast_on_hit_chance(power: float) -> float:
	return minf(0.4, 0.14 + 0.08 * power)

static func price_bonus(effects: Array) -> int:
	return int(round(float(spent(effects)) * 2.4))

static func summary(effects: Array) -> String:
	var parts: Array[String] = []
	for effect_value in effects:
		var effect: Dictionary = effect_value
		var label := str(effect.get("kind", ""))
		if effect.has("element"):
			label += " " + str(effect.element)
		parts.append("%s +%s" % [label, String.num(effective_power(effect, effects), 1)])
	return ", ".join(parts)
