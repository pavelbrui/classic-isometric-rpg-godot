class_name PackageA
extends RefCounted

## Web package A parity (fixes & consumables), adapted to Godot
## numbers: real crit x1.7 both ways, exponential attribute training
## with a level/chapter cap, separated potion effects, permanent
## +1 elixirs, spell scrolls (elven tier stronger/wider), and kill
## contracts that only count kills after acceptance (baseline).

const CRIT_MULTIPLIER := 1.7
const ATTRIBUTES := ["body", "reaction", "mind", "spirit"]

static func hero_crit_chance(reaction: int, mastery: float = 1.0, crit_bonus_percent: float = 0.0, dagger: bool = false) -> float:
	var chance := 0.06 + float(reaction) * 0.008 + (mastery - 1.0) * 0.014 + crit_bonus_percent / 100.0
	if dagger:
		chance += 0.06
	return clampf(chance, 0.06, 0.5)

static func enemy_crit_chance(grade: int, is_boss: bool = false) -> float:
	return minf(0.10, 0.05 + float(clampi(grade, 1, 5) - 1) * 0.01 + (0.02 if is_boss else 0.0))

static func crit_damage(base_damage: int, is_critical: bool) -> int:
	return int(round(float(base_damage) * CRIT_MULTIPLIER)) if is_critical else base_damage

## Exponential training price: grows with the attribute value and
## with how often this attribute was already trained for gold.
static func training_cost(value: int, trained_count: int) -> int:
	var raw := 90.0 * pow(1.24, float(maxi(0, value - 10))) * pow(1.22, float(maxi(0, trained_count)))
	return maxi(90, int(round(raw / 5.0)) * 5)

static func training_cap(level: int, chapter: int) -> int:
	return mini(45, 16 + 2 * maxi(1, level) + maxi(0, chapter - 1) / 2)

## Consumable catalog registered into every mission. heal/mana are
## instant; status_id/duration/magnitude carry the separated timed
## effects (20 ticks = 1 second). Prices are the web shelf prices.
const CONSUMABLES := [
	{"id": "potion_hp", "price": 35, "heal_amount": 95, "kind": "potion"},
	{"id": "potion_hp_big", "price": 75, "heal_amount": 210, "kind": "potion"},
	{"id": "potion_mp", "price": 40, "mana_amount": 80, "kind": "potion"},
	{"id": "potion_antipoison", "price": 45, "kind": "potion", "status_id": "antipoison", "status_ticks": 400, "status_magnitude": 1, "cures": "poisoned"},
	{"id": "potion_regen", "price": 85, "heal_amount": 60, "kind": "potion", "status_id": "regen", "status_ticks": 240, "status_magnitude": 7},
	{"id": "potion_fighter", "price": 90, "kind": "potion", "status_id": "fighter", "status_ticks": 600, "status_magnitude": 25},
	{"id": "potion_mage", "price": 90, "mana_amount": 55, "kind": "potion", "status_id": "mage_power", "status_ticks": 600, "status_magnitude": 25},
	{"id": "potion_mana_regen", "price": 70, "kind": "potion", "status_id": "mana_regen", "status_ticks": 400, "status_magnitude": 4},
	{"id": "elixir_body", "price": 0, "kind": "elixir", "elixir_attr": "body"},
	{"id": "elixir_mind", "price": 0, "kind": "elixir", "elixir_attr": "mind"},
	{"id": "elixir_reaction", "price": 0, "kind": "elixir", "elixir_attr": "reaction"},
	{"id": "elixir_spirit", "price": 0, "kind": "elixir", "elixir_attr": "spirit"},
]

## Scrolls: any hero reads them, no mana/cooldown/knowledge needed.
## Elven scrolls hit x1.75 and widen the area. chapter = shelf gate.
const SCROLLS := [
	{"id": "scroll_mend", "spell": "mend", "price": 65, "chapter": 2, "power": 1.0},
	{"id": "scroll_fireball", "spell": "fireball", "price": 85, "chapter": 3, "power": 1.0},
	{"id": "scroll_lightning", "spell": "lightning", "price": 95, "chapter": 5, "power": 1.0},
	{"id": "scroll_blessing", "spell": "blessing", "price": 80, "chapter": 4, "power": 1.0},
	{"id": "scroll_stoneskin", "spell": "stoneskin", "price": 80, "chapter": 4, "power": 1.0},
	{"id": "scroll_wall_of_earth", "spell": "wall_of_earth", "price": 150, "chapter": 8, "power": 1.0},
	{"id": "scroll_animate_dead", "spell": "animate_dead", "price": 190, "chapter": 9, "power": 1.0},
	{"id": "scroll_blizzard", "spell": "blizzard", "price": 210, "chapter": 10, "power": 1.0},
	{"id": "scroll_elven_mend", "spell": "mend", "price": 220, "chapter": 7, "power": 1.75},
	{"id": "scroll_elven_fireball", "spell": "fireball", "price": 240, "chapter": 8, "power": 1.75},
	{"id": "scroll_elven_lightning", "spell": "lightning", "price": 260, "chapter": 9, "power": 1.75},
	{"id": "scroll_elven_prismatic", "spell": "prismatic_spray", "price": 320, "chapter": 11, "power": 1.75},
]

static func consumable_defs() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for row in CONSUMABLES:
		result.append({
			"id": "item_" + str(row.id), "name_key": "item." + str(row.id) + ".name",
			"stackable": true, "max_stack": 9, "price": int(row.get("price", 0)),
			"heal_amount": int(row.get("heal_amount", 0)), "mana_amount": int(row.get("mana_amount", 0)),
			"consumable_kind": str(row.get("kind", "potion")),
			"status_id": str(row.get("status_id", "")), "status_ticks": int(row.get("status_ticks", 0)),
			"status_magnitude": int(row.get("status_magnitude", 0)),
			"cures": str(row.get("cures", "")), "elixir_attr": str(row.get("elixir_attr", "")),
			"weight": 0.3,
		})
	for row in SCROLLS:
		result.append({
			"id": "item_" + str(row.id), "name_key": "item." + str(row.id) + ".name",
			"stackable": true, "max_stack": 9, "price": int(row.price),
			"consumable_kind": "scroll", "scroll_spell": str(row.spell),
			"scroll_power": float(row.power), "chapter": int(row.chapter), "weight": 0.1,
		})
	return result

## Kill contracts offered in town: form -> {target, gold, chapter}.
const CONTRACTS := [
	{"id": "contract_wolves", "form": "wolf", "target": 5, "gold": 120, "chapter": 1},
	{"id": "contract_squirrels", "form": "squirrel", "target": 7, "gold": 130, "chapter": 2},
	{"id": "contract_spiders", "form": "spider", "target": 5, "gold": 170, "chapter": 3},
	{"id": "contract_skeletons", "form": "skeleton", "target": 8, "gold": 220, "chapter": 3},
	{"id": "contract_ghosts", "form": "ghost", "target": 5, "gold": 260, "chapter": 5},
	{"id": "contract_necromancers", "form": "necromancer", "target": 3, "gold": 340, "chapter": 7},
	{"id": "contract_succubi", "form": "succubus", "target": 3, "gold": 420, "chapter": 8},
]

static func contract(contract_id: String) -> Dictionary:
	for row in CONTRACTS:
		if str(row.id) == contract_id:
			return row
	return {}

## Progress counts only kills after acceptance: the baseline is
## frozen into the contract state when it is taken.
static func contract_progress(state: Dictionary, bestiary_kills: Dictionary) -> int:
	var row := contract(str(state.get("id", "")))
	if row.is_empty():
		return 0
	var total := int(bestiary_kills.get(str(row.form), 0))
	return clampi(total - int(state.get("baseline_kills", 0)), 0, int(row.target))

static func contract_complete(state: Dictionary, bestiary_kills: Dictionary) -> bool:
	var row := contract(str(state.get("id", "")))
	return not row.is_empty() and contract_progress(state, bestiary_kills) >= int(row.target)
