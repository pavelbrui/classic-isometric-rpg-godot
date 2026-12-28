class_name PotionBelt
extends RefCounted

## Potion belt (web parity): one-tap belt slots over the party's
## pooled potion stock. Pure slot/target logic lives here so it is
## unit-testable; MissionState.use_belt_potion does the drinking
## (item may sit in another hero's bag) and app/main.gd draws it.
## Health is always visible; the rest appear when count > 0, and
## mana slots only while a caster is in the party.

const HeroClassesScript = preload("res://simulation/hero_classes.gd")

## slot_id, item def ids in drink order, label key, mana slot?
const SLOTS := [
	["health", ["item_potion_hp", "item_potion_hp_big"], "ui.belt.health", false],
	["regen", ["item_potion_regen"], "ui.belt.regen", false],
	["antidote", ["item_potion_antipoison"], "ui.belt.antidote", false],
	["fighter", ["item_potion_fighter"], "ui.belt.fighter", false],
	["mana", ["item_potion_mp"], "ui.belt.mana", true],
	["mage", ["item_potion_mage"], "ui.belt.mage", true],
	["mana_flow", ["item_potion_mana_regen"], "ui.belt.mana_flow", true],
]

static func slot_ids() -> Array[String]:
	var result: Array[String] = []
	for row in SLOTS:
		result.append(str(row[0]))
	return result

static func slot_row(slot_id: String) -> Array:
	for row in SLOTS:
		if str(row[0]) == slot_id:
			return row
	return []

static func item_def_ids(slot_id: String) -> Array[String]:
	var result: Array[String] = []
	var row := slot_row(slot_id)
	if not row.is_empty():
		for item_id in row[1]:
			result.append(str(item_id))
	return result

static func is_mana_slot(slot_id: String) -> bool:
	var row := slot_row(slot_id)
	return not row.is_empty() and bool(row[3])

## Count belt potions across party inventory snapshots
## (InventorySystem.snapshot dictionaries).
static func counts_from_snapshots(snapshots: Array) -> Dictionary:
	var counts := {}
	for slot_id in slot_ids():
		counts[slot_id] = 0
	var slot_by_item := {}
	for row in SLOTS:
		for item_id in row[1]:
			slot_by_item[str(item_id)] = str(row[0])
	for snapshot_value in snapshots:
		if typeof(snapshot_value) != TYPE_DICTIONARY:
			continue
		for item_value in snapshot_value.get("items", []):
			if typeof(item_value) != TYPE_DICTIONARY:
				continue
			var slot_id := str(slot_by_item.get(str(item_value.get("item_def_id", "")), ""))
			if not slot_id.is_empty():
				counts[slot_id] = int(counts[slot_id]) + maxi(0, int(item_value.get("quantity", 0)))
	return counts

static func party_has_caster(party_units: Array) -> bool:
	for unit in party_units:
		if unit != null and unit.is_alive() and HeroClassesScript.is_caster(unit):
			return true
	return false

## Visible slots in belt order: [{slot_id, count, label_key, mana}].
static func visible_slots(counts: Dictionary, has_caster: bool) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for row in SLOTS:
		var slot_id := str(row[0])
		var count := int(counts.get(slot_id, 0))
		if bool(row[3]) and not has_caster:
			continue
		if slot_id != "health" and count <= 0:
			continue
		result.append({"slot_id": slot_id, "count": count,
			"label_key": str(row[2]), "mana": bool(row[3])})
	return result

## Who drinks when a belt slot is tapped.
## Health: a downed ally first (least bleed-out time left), else
## the most wounded selected hero, else the most wounded party
## member. Other slots: first selected living hero (for mana
## slots, first selected living caster), else first living party
## member (caster for mana slots). Returns null when nobody fits.
static func choose_target(slot_id: String, party_units: Array, selected_ids: Array) -> Variant:
	if slot_id == "health":
		var downed: Variant = null
		for unit in party_units:
			if unit == null or not unit.downed:
				continue
			if downed == null or int(unit.downed_ticks_left) < int(downed.downed_ticks_left):
				downed = unit
		if downed != null:
			return downed
		var wounded: Variant = _most_wounded(party_units, selected_ids)
		if wounded != null:
			return wounded
		return _most_wounded(party_units, [])
	var mana := is_mana_slot(slot_id)
	for hero_id_value in selected_ids:
		for unit in party_units:
			if unit != null and str(unit.id) == str(hero_id_value) and unit.is_standing() \
					and (not mana or HeroClassesScript.is_caster(unit)):
				return unit
	for unit in party_units:
		if unit != null and unit.is_standing() and (not mana or HeroClassesScript.is_caster(unit)):
			return unit
	return null

static func _most_wounded(party_units: Array, only_ids: Array) -> Variant:
	var best: Variant = null
	for unit in party_units:
		if unit == null or not unit.is_alive() or int(unit.hp) >= int(unit.max_hp):
			continue
		if not only_ids.is_empty() and not only_ids.has(str(unit.id)):
			continue
		if best == null or unit.health_fraction() < best.health_fraction():
			best = unit
	return best
