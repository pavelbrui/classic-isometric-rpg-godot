class_name HeroClasses
extends RefCounted

## Hero classes (web AllodisWorld PR #26 parity, adapted to the Godot
## roster — names/ids unchanged). Lyra and Nyx are mages, Bram is a
## warrior/knight, Sella is a ranger/archer and Mira is a cleric who
## casts like a mage. Non-casters know no magic and hold no mana;
## instead Bram/Sella get martial techniques (no mana, cooldown only,
## school "martial", kept out of the spellbook). Scrolls stay usable
## by everyone. Mercenaries have fixed roles too; enemy/unknown
## casters are inferred from the spells they know so imported and
## authored enemy casters keep working untouched.

const SpellCatalogScript = preload("res://simulation/spell_catalog.gd")

## hero_id -> role / gender / caster / techniques.
const ROLES := {
	"hero_lyra": {"role": "mage", "gender": "female", "caster": true, "techniques": []},
	"hero_bram": {"role": "warrior", "gender": "male", "caster": false, "techniques": ["power_strike"]},
	"hero_nyx": {"role": "mage", "gender": "female", "caster": true, "techniques": []},
	"hero_sella": {"role": "ranger", "gender": "female", "caster": false, "techniques": ["volley", "fire_arrow"]},
	"hero_mira": {"role": "cleric", "gender": "female", "caster": true, "techniques": []},
	"merc_scout": {"role": "ranger", "gender": "", "caster": false, "techniques": []},
	"merc_guard": {"role": "warrior", "gender": "", "caster": false, "techniques": []},
	"merc_archer": {"role": "ranger", "gender": "", "caster": false, "techniques": []},
	"merc_mage": {"role": "mage", "gender": "", "caster": true, "techniques": []},
	"merc_cleric": {"role": "cleric", "gender": "", "caster": true, "techniques": []},
	"merc_knight": {"role": "warrior", "gender": "", "caster": false, "techniques": []},
}

const TECHNIQUE_IDS := ["power_strike", "volley", "fire_arrow"]

## Technique definitions registered into every mission next to the
## spell catalog, so targeting / walk-and-cast machinery just works.
## id, target_mode, range, cooldown_ticks, aoe_radius, damage,
## status_id, status_ticks, status_magnitude. Cost is always 0.
const TECHNIQUES := [
	["power_strike", "enemy_unit", 1, 160, 1, 55, "", 0, 0],
	["volley", "ground_cell", 7, 180, 1, 34, "", 0, 0],
	["fire_arrow", "ally_unit", 0, 240, 0, 0, "fire_arrows", 400, 4],
]

static func has_fixed_role(hero_id: String) -> bool:
	return ROLES.has(hero_id)

static func role_for(hero_id: String) -> String:
	return str(ROLES.get(hero_id, {}).get("role", ""))

static func gender_for(hero_id: String) -> String:
	return str(ROLES.get(hero_id, {}).get("gender", ""))

static func techniques_for(hero_id: String) -> Array[String]:
	var result: Array[String] = []
	for technique_id in ROLES.get(hero_id, {}).get("techniques", []):
		result.append(str(technique_id))
	return result

static func is_technique(ability_id: String) -> bool:
	return TECHNIQUE_IDS.has(ability_id)

## Magic = a catalog spell, or any ability whose school is a real
## magic school. Martial techniques are never magic; unknown
## fixture abilities with an empty school that are not in the
## catalog are treated as magic for fixed-role heroes (so old
## content cannot sneak spells onto Bram), but callers that pass
## the AbilityDef get the school-based answer.
static func is_magic_ability(ability_id: String, ability: Variant = null) -> bool:
	if is_technique(ability_id):
		return false
	if ability != null:
		var school := str(ability.get("school"))
		if school == "martial":
			return false
		if not school.is_empty():
			return true
	return SpellCatalogScript.spell_ids().has(ability_id) or ability != null

static func _unit_id(unit_or_id: Variant) -> String:
	if typeof(unit_or_id) == TYPE_STRING:
		return str(unit_or_id)
	if unit_or_id != null:
		return str(unit_or_id.get("id"))
	return ""

## Caster check for a hero id, a unit, or an unknown/enemy unit.
## Fixed roles answer directly; everyone else is inferred: a
## "caster" form, a caster-ish id, or knowing any magic spell.
static func is_caster(unit_or_id: Variant) -> bool:
	var unit_id := _unit_id(unit_or_id)
	if ROLES.has(unit_id):
		return bool(ROLES[unit_id].get("caster", false))
	if typeof(unit_or_id) == TYPE_STRING or unit_or_id == null:
		return false
	if str(unit_or_id.get("form")) == "caster":
		return true
	for marker in ["mage", "cleric", "necromancer", "warlock", "shaman", "druid", "priest", "sorcer"]:
		if unit_id.contains(marker):
			return true
	for ability_id_value in unit_or_id.get("ability_ids"):
		# Any known non-technique ability marks an inferred caster,
		# including fixture/imported spells outside the catalog.
		if not is_technique(str(ability_id_value)):
			return true
	return false

static func is_fixed_non_caster(unit_or_id: Variant) -> bool:
	var unit_id := _unit_id(unit_or_id)
	return ROLES.has(unit_id) and not bool(ROLES[unit_id].get("caster", false))

## May this unit use this ability at all (class rules only; range,
## cooldown and mana are the resolver's business)? Scrolls bypass
## class rules for everyone, exactly like before.
static func can_use_ability(unit: Variant, ability_id: String, ability: Variant = null, from_scroll: bool = false) -> bool:
	if from_scroll:
		return true
	if unit == null:
		return false
	if is_technique(ability_id):
		return techniques_for(str(unit.get("id"))).has(ability_id)
	if is_magic_ability(ability_id, ability):
		return is_caster(unit)
	return true

static func can_learn_spell(unit_or_id: Variant, spell_id: String) -> bool:
	if is_technique(spell_id):
		return techniques_for(_unit_id(unit_or_id)).has(spell_id)
	return is_caster(unit_or_id)

## Mana potions (instant mana, mage power, mana flow) are refused
## for fixed non-casters: they have no mana to restore or amplify.
static func is_mana_potion(definition: Variant) -> bool:
	if definition == null:
		return false
	if int(definition.get("mana_amount")) > 0:
		return true
	return str(definition.get("status_id")) in ["mage_power", "mana_regen"]

static func effective_max_resource(unit: Variant) -> int:
	if unit == null or is_fixed_non_caster(unit):
		return 0
	return int(unit.get("max_resource_points"))

static func effective_resource(unit: Variant) -> int:
	if unit == null or is_fixed_non_caster(unit):
		return 0
	return int(unit.get("resource_points"))

## Register technique ability/effect definitions (idempotent; a
## fixture-authored definition of the same id wins, but its school
## and cost are forced to martial/0 so class rules cannot drift).
static func register_techniques(abilities_by_id: Dictionary, effects_by_id: Dictionary, ability_script: Variant, effect_script: Variant) -> int:
	var added := 0
	for row in TECHNIQUES:
		var technique_id := str(row[0])
		if abilities_by_id.has(technique_id):
			abilities_by_id[technique_id].school = "martial"
			abilities_by_id[technique_id].resource_cost = 0
			continue
		var effect_id := "effect_" + technique_id
		if not effects_by_id.has(effect_id):
			effects_by_id[effect_id] = effect_script.from_dictionary({
				"id": effect_id, "damage": int(row[5]), "heal": 0,
				"status_id": str(row[6]), "status_duration_ticks": int(row[7]),
				"status_magnitude": int(row[8]),
			})
		abilities_by_id[technique_id] = ability_script.from_dictionary({
			"id": technique_id, "name": technique_id.capitalize(),
			"effect_id": effect_id, "school": "martial",
			"target_mode": str(row[1]), "range": int(row[2]),
			"resource_cost": 0, "cooldown_ticks": int(row[3]),
			"aoe_radius": int(row[4]), "tier": 1, "ultimate": false,
		})
		added += 1
	return added

## Silently bring one fixed-role hero in line with their class:
## strip magic from non-casters (old saves/fixtures), strip other
## heroes' techniques, grant the hero's own techniques, and zero
## mana for non-casters. Unknown/enemy units are left alone.
## Returns the removed ability ids.
static func sanitize_unit(unit: Variant, abilities_by_id: Dictionary = {}) -> Array[String]:
	var removed: Array[String] = []
	if unit == null or not ROLES.has(str(unit.get("id"))):
		return removed
	var own_techniques := techniques_for(str(unit.get("id")))
	var caster := is_caster(unit)
	var kept: Array[String] = []
	for ability_id_value in unit.get("ability_ids"):
		var ability_id := str(ability_id_value)
		var ability: Variant = abilities_by_id.get(ability_id)
		var allowed := true
		if is_technique(ability_id):
			allowed = own_techniques.has(ability_id)
		elif is_magic_ability(ability_id, ability):
			allowed = caster
		if allowed:
			if not kept.has(ability_id):
				kept.append(ability_id)
		else:
			removed.append(ability_id)
			unit.cooldowns_by_ability.erase(ability_id)
	for technique_id in own_techniques:
		if not kept.has(technique_id):
			kept.append(technique_id)
	unit.ability_ids = kept
	if not caster:
		unit.max_resource_points = 0
		unit.resource_points = 0
		unit.statuses_by_id.erase("mage_power")
		unit.statuses_by_id.erase("mana_regen")
	return removed

static func sanitize_units(units: Array, abilities_by_id: Dictionary = {}) -> void:
	for unit in units:
		sanitize_unit(unit, abilities_by_id)

## Strip magic a non-caster somehow learned in an old save from the
## campaign progression record itself, so it cannot come back on
## the next mission transition.
static func sanitize_campaign_progression(hero_progression: Dictionary) -> void:
	for hero_id_value in hero_progression.keys():
		var hero_id := str(hero_id_value)
		if not is_fixed_non_caster(hero_id):
			continue
		var record: Variant = hero_progression[hero_id_value]
		if typeof(record) != TYPE_DICTIONARY:
			continue
		var learned: Array = []
		for spell_value in record.get("learned_spells", []):
			if not is_magic_ability(str(spell_value)):
				learned.append(spell_value)
		record["learned_spells"] = learned
		hero_progression[hero_id_value] = record

## Quick-cast preference for the legacy spark button / use_ability
## command: spark when known, else the hero's first technique,
## else their first known ability.
static func preferred_quick_ability(unit: Variant) -> String:
	if unit == null:
		return ""
	if unit.get("ability_ids").has("spark") and can_use_ability(unit, "spark"):
		return "spark"
	for technique_id in techniques_for(str(unit.get("id"))):
		if unit.get("ability_ids").has(technique_id):
			return technique_id
	for ability_id_value in unit.get("ability_ids"):
		var ability_id := str(ability_id_value)
		if can_use_ability(unit, ability_id):
			return ability_id
	return ""
