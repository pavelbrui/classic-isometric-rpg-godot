class_name SpellCatalog
extends RefCounted

## 31 spells in 6 schools (web parity after package C: cheap
## arrows, curse, and ultimates wall/blizzard/prismatic/animate).
## Fixture abilities (spark/frost_nova/lightning/fireball/stone_curse)
## keep their authored numbers; the catalog only fills the gaps so every
## mission knows the full book. Knowing a spell is still gated by each
## unit's ability_ids (spellbook learning builds on this).

# id, school, target_mode, range, cost, cooldown, aoe, damage, heal,
# status_id, status_ticks, status_magnitude
const SPELLS := [
	# Fire
	["ember_dart", "fire", "enemy_unit", 6, 8, 30, 0, 24, 0, "", 0, 0],
	["fireball", "fire", "ground_cell", 7, 22, 90, 1, 52, 0, "", 0, 0],
	["flame_wave", "fire", "enemy_unit", 3, 16, 70, 1, 30, 0, "burning", 60, 3],
	["immolate", "fire", "enemy_unit", 6, 14, 80, 0, 10, 0, "burning", 120, 5],
	# Frost
	["frost_shard", "frost", "enemy_unit", 6, 8, 30, 0, 22, 0, "chilled", 40, 1],
	["frost_nova", "frost", "enemy_unit", 3, 12, 60, 1, 8, 0, "chilled", 40, 1],
	["ice_lance", "frost", "enemy_unit", 7, 16, 70, 0, 40, 0, "chilled", 60, 1],
	["blizzard", "frost", "ground_cell", 7, 38, 320, 2, 14, 0, "slowed", 40, 1],
	# Storm
	["spark", "storm", "enemy_unit", 4, 5, 20, 0, 18, 0, "", 0, 0],
	["lightning", "storm", "enemy_unit", 7, 18, 80, 0, 48, 0, "", 0, 0],
	["chain_spark", "storm", "enemy_unit", 6, 15, 70, 0, 30, 0, "", 0, 0],
	["thunderclap", "storm", "enemy_unit", 2, 18, 90, 1, 36, 0, "", 0, 0],
	# Earth
	["rock_throw", "earth", "enemy_unit", 6, 9, 35, 0, 26, 0, "", 0, 0],
	["stone_curse", "earth", "enemy_unit", 7, 24, 160, 0, 0, 0, "petrified", 100, 0],
	["quake", "earth", "ground_cell", 6, 26, 120, 2, 38, 0, "", 0, 0],
	["stoneskin", "earth", "ally_unit", 6, 14, 200, 0, 0, 0, "armored", 300, 4],
	# Life
	["mend", "life", "ally_unit", 7, 12, 50, 0, 0, 55, "", 0, 0],
	["blessing", "life", "ally_unit", 7, 14, 200, 0, 0, 0, "blessed", 300, 4],
	["renewal", "life", "ground_cell", 6, 26, 140, 2, 0, 40, "", 0, 0],
	["sanctuary", "life", "ally_unit", 0, 20, 240, 0, 0, 35, "armored", 200, 6],
	# Shadow
	["shadow_bolt", "shadow", "enemy_unit", 6, 10, 35, 0, 28, 0, "", 0, 0],
	["drain_life", "shadow", "enemy_unit", 5, 16, 80, 0, 30, 0, "", 0, 0],
	["wither", "shadow", "enemy_unit", 6, 14, 90, 0, 12, 0, "burning", 100, 4],
	["void_nova", "shadow", "ground_cell", 6, 28, 130, 2, 44, 0, "", 0, 0],
	# Package C additions
	["mage_fire_arrow", "fire", "enemy_unit", 7, 3, 18, 0, 19, 0, "burning", 60, 2],
	["ice_missile", "frost", "enemy_unit", 7, 3, 18, 0, 17, 0, "slowed", 40, 1],
	["stone_missile", "earth", "enemy_unit", 7, 6, 32, 0, 30, 0, "", 0, 0],
	["curse", "shadow", "enemy_unit", 7, 16, 150, 1, 0, 0, "cursed", 160, 1],
	["wall_of_earth", "earth", "ground_cell", 7, 26, 280, 2, 0, 0, "", 0, 0],
	["prismatic_spray", "shadow", "enemy_unit", 7, 36, 300, 0, 48, 0, "", 0, 0],
	["animate_dead", "shadow", "ground_cell", 7, 30, 200, 1, 0, 0, "", 0, 0],
]
const ULTIMATES := ["wall_of_earth", "blizzard", "prismatic_spray", "animate_dead"]
const SPELL_TIERS := {"mage_fire_arrow": 2, "ice_missile": 2, "stone_missile": 3,
	"curse": 3, "wall_of_earth": 4, "blizzard": 4, "prismatic_spray": 5, "animate_dead": 4}
## Offensive autocast whitelist (package C): no wall/animate/heals.
const OFFENSIVE_AUTOCAST := ["mage_fire_arrow", "ice_missile", "stone_missile",
	"fireball", "frost_shard", "ice_lance", "lightning", "chain_spark",
	"ember_dart", "shadow_bolt", "drain_life", "curse", "blizzard", "prismatic_spray"]

static func schools() -> Array[String]:
	var result: Array[String] = []
	for row in SPELLS:
		if not result.has(str(row[1])):
			result.append(str(row[1]))
	return result

static func spell_ids() -> Array[String]:
	var result: Array[String] = []
	for row in SPELLS:
		result.append(str(row[0]))
	return result

## Fill mission ability/effect dictionaries with catalog entries that the
## fixture did not author itself. Returns how many spells were added.
static func register_into(abilities_by_id: Dictionary, effects_by_id: Dictionary, ability_script: Variant, effect_script: Variant) -> int:
	var added := 0
	for row in SPELLS:
		var spell_id := str(row[0])
		if abilities_by_id.has(spell_id):
			if str(abilities_by_id[spell_id].school).is_empty():
				abilities_by_id[spell_id].school = str(row[1])
			continue
		var effect_id := "effect_" + spell_id
		if not effects_by_id.has(effect_id):
			effects_by_id[effect_id] = effect_script.from_dictionary({
				"id": effect_id, "damage": int(row[7]), "heal": int(row[8]),
				"status_id": str(row[9]), "status_duration_ticks": int(row[10]),
				"boss_status_duration_ticks": int(row[10]) / 2 if str(row[9]) == "petrified" else 0,
				"status_magnitude": int(row[11]),
			})
		var ability_data := {
			"id": spell_id, "name": spell_id.capitalize(), "effect_id": effect_id,
			"school": str(row[1]), "target_mode": str(row[2]), "range": int(row[3]),
			"resource_cost": int(row[4]), "cooldown_ticks": int(row[5]),
			"aoe_radius": int(row[6]),
			"tier": int(SPELL_TIERS.get(spell_id, 1)),
			"ultimate": ULTIMATES.has(spell_id),
		}
		if spell_id == "chain_spark":
			ability_data["chain_radius_cells"] = 3.0
			ability_data["chain_damage_percent"] = 60
		abilities_by_id[spell_id] = ability_script.from_dictionary(ability_data)
		added += 1
	return added
