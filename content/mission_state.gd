class_name MissionState
extends RefCounted

const GridStateScript = preload("res://simulation/grid_state.gd")
const UnitStateScript = preload("res://simulation/unit_state.gd")
const AbilityDefScript = preload("res://simulation/ability_def.gd")
const EffectDefScript = preload("res://simulation/effect_def.gd")
const DialogueDefScript = preload("res://content/dialogue_def.gd")
const QuestStateScript = preload("res://simulation/quest_state.gd")
const ItemDefScript = preload("res://simulation/item_def.gd")
const InventorySystemScript = preload("res://simulation/inventory_system.gd")
const CampaignStateScript = preload("res://simulation/campaign_state.gd")
const SpellCatalogScript = preload("res://simulation/spell_catalog.gd")
const ImportedTriggerMachineScript = preload("res://simulation/imported_trigger_machine.gd")
const PackageAScript = preload("res://simulation/package_a.gd")
const AbilityResolverScript = preload("res://simulation/ability_resolver.gd")
const EnchantScript = preload("res://simulation/enchant.gd")
const PackageEScript = preload("res://simulation/package_e.gd")
const ItemGeneratorScript = preload("res://simulation/item_generator.gd")
const HeroClassesScript = preload("res://simulation/hero_classes.gd")
const PotionBeltScript = preload("res://simulation/potion_belt.gd")

var id: String = ""
var title: String = ""
var width: int = 0
var height: int = 0
var grid: GridState
var units_by_id: Dictionary = {}
var party_ids: Array[String] = []
var terrain_by_cell: Dictionary = {}
var decor_cells: Array[Vector2i] = []
## Authored map props: cell -> kind (trees, houses, ruins...). Blocking kinds
## are folded into grid blocked cells; bush/campfire/signpost are walkable.
var props_by_cell: Dictionary = {}
var abilities_by_id: Dictionary = {}
var effects_by_id: Dictionary = {}
var dialogues_by_id: Dictionary = {}
var quests_by_id: Dictionary = {}
var quest_states_by_id: Dictionary = {}
var triggers: Array[Dictionary] = []
var item_defs_by_id: Dictionary = {}
var shop_stock: Array[Dictionary] = []
var inventory: RefCounted
var campaign: RefCounted
var victory_rule: String = "eliminate_all_enemies"
var defeat_rule: String = "no_living_heroes"
var reward_id: String = ""
var terminal_state: String = "ongoing"
var difficulty: String = "normal"
var explored_indices: Array = []
var saved_tick: int = 0
## Mission mechanics (fixture "mechanics"): gates with levers, defence
## waves of pre-declared dormant units, caravan/escort routes. State is
## saved in mechanics_state; old saves without it get fixture defaults.
var gates_by_id: Dictionary = {}
var waves: Array[Dictionary] = []
var routes_by_unit_id: Dictionary = {}
var mechanics_fixture_party_ids: Array[String] = []
var saved_stance: String = "aggressive"
## Imported .alm script program + runtime (null for authored missions).
var imported_script: Dictionary = {}
var script_machine: Variant = null
var script_diagnostics: Array[String] = []
var script_unsupported: Array[String] = []
var music_head: Dictionary = {}
var music_zones: Array = []
## Package C runtime terrain/effects: earth-wall segments (blocking,
## destructible, timed), blizzard zones (timed ticks), summon counter.
var wall_cells: Dictionary = {}
var blizzard_zones: Array[Dictionary] = []
var summon_counter: int = 0
## Package E: treasure chests (cell -> record), opened state saved
## in mechanics_state; authored fixture chests + inn-quest caches.
var treasure_chests: Dictionary = {}

func configure(data: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	id = str(data.get("id", ""))
	difficulty = str(data.get("difficulty", "normal"))
	title = str(data.get("title", "Untitled Mission"))
	var map_data: Dictionary = data.get("map", {})
	width = int(map_data.get("width", 0))
	height = int(map_data.get("height", 0))
	var blocked: Array = map_data.get("blocked", []).duplicate(true)
	decor_cells.clear()
	for decor_value in map_data.get("decor", []):
		if typeof(decor_value) == TYPE_ARRAY and decor_value.size() >= 2:
			var decor_cell := Vector2i(int(decor_value[0]), int(decor_value[1]))
			decor_cells.append(decor_cell)
			blocked.append([decor_cell.x, decor_cell.y])
	props_by_cell.clear()
	for prop_value in map_data.get("props", []):
		if typeof(prop_value) != TYPE_DICTIONARY:
			continue
		var raw_prop_cell: Array = prop_value.get("cell", [])
		if raw_prop_cell.size() < 2:
			continue
		var prop_cell := Vector2i(int(raw_prop_cell[0]), int(raw_prop_cell[1]))
		var prop_kind := str(prop_value.get("kind", ""))
		props_by_cell[prop_cell] = prop_kind
		if prop_kind not in ["bush", "campfire", "signpost", "gate_open"]:
			blocked.append([prop_cell.x, prop_cell.y])
	var weights: Dictionary = {}
	terrain_by_cell.clear()
	for terrain_value in map_data.get("terrain", []):
		if typeof(terrain_value) != TYPE_DICTIONARY:
			continue
		var raw_cell: Array = terrain_value.get("cell", [])
		if raw_cell.size() < 2:
			continue
		var cell := Vector2i(int(raw_cell[0]), int(raw_cell[1]))
		var terrain_kind := str(terrain_value.get("kind", "grass"))
		terrain_by_cell[cell] = terrain_kind
		weights[cell] = _weight_for_terrain(terrain_kind)

	effects_by_id.clear()
	for effect_value in data.get("effects", []):
		if typeof(effect_value) == TYPE_DICTIONARY:
			var effect = EffectDefScript.from_dictionary(effect_value)
			effects_by_id[effect.id] = effect
	abilities_by_id.clear()
	for ability_value in data.get("abilities", []):
		if typeof(ability_value) == TYPE_DICTIONARY:
			var ability = AbilityDefScript.from_dictionary(ability_value)
			abilities_by_id[ability.id] = ability

	SpellCatalogScript.register_into(abilities_by_id, effects_by_id, AbilityDefScript, EffectDefScript)
	HeroClassesScript.register_techniques(abilities_by_id, effects_by_id, AbilityDefScript, EffectDefScript)
	grid = GridStateScript.new()
	grid.configure(width, height, blocked, weights)
	units_by_id.clear()
	for unit_value in data.get("units", []):
		if typeof(unit_value) != TYPE_DICTIONARY:
			continue
		var unit = UnitStateScript.from_dictionary(unit_value)
		units_by_id[unit.id] = unit
		if unit.is_alive() and not unit.off_map and not grid.place_unit(unit.id, unit.cell):
			errors.append("Could not place unit '%s' at %s." % [unit.id, unit.cell])

	party_ids.clear()
	for party_value in data.get("party", []):
		party_ids.append(str(party_value))
	campaign = CampaignStateScript.from_dictionary(data.get("campaign", {"campaign_id": "campaign_%s" % id}))
	campaign.party_member_ids = party_ids.duplicate()
	_apply_party_size_scaling()

	dialogues_by_id.clear()
	for dialogue_value in data.get("dialogues", []):
		if typeof(dialogue_value) == TYPE_DICTIONARY:
			var dialogue = DialogueDefScript.from_dictionary(dialogue_value)
			dialogues_by_id[dialogue.id] = dialogue

	quests_by_id.clear()
	quest_states_by_id.clear()
	for quest_value in data.get("quests", []):
		if typeof(quest_value) != TYPE_DICTIONARY:
			continue
		var quest_id := str(quest_value.get("id", ""))
		quests_by_id[quest_id] = quest_value.duplicate(true)
		var saved_progress: Dictionary = campaign.quest_progress.get(quest_id, {})
		quest_states_by_id[quest_id] = QuestStateScript.from_definition(quest_value, saved_progress)

	triggers.clear()
	for trigger_value in data.get("triggers", []):
		if typeof(trigger_value) == TYPE_DICTIONARY:
			triggers.append(trigger_value.duplicate(true))

	_configure_mechanics(data.get("mechanics", {}))
	mechanics_fixture_party_ids = party_ids.duplicate()

	item_defs_by_id.clear()
	for item_value in data.get("items", []):
		if typeof(item_value) == TYPE_DICTIONARY:
			var item_def = ItemDefScript.from_dictionary(item_value)
			item_defs_by_id[item_def.id] = item_def
	shop_stock.clear()
	for stock_value in data.get("shop_stock", []):
		if typeof(stock_value) == TYPE_DICTIONARY:
			shop_stock.append(stock_value.duplicate(true))
	inventory = InventorySystemScript.new()
	var inventory_errors: Array[String] = inventory.configure(item_defs_by_id, data.get("starting_inventory", []))
	errors.append_array(inventory_errors)

	_register_consumables()
	_register_special_items()
	_configure_treasure_chests(data)
	HeroClassesScript.sanitize_campaign_progression(campaign.hero_progression)
	_apply_hero_progression()
	# Class rules (web PR #26 parity): strip magic/mana from
	# non-casters in fixtures and old saves, grant techniques.
	HeroClassesScript.sanitize_units(units_by_id.values(), abilities_by_id)
	_configure_imported_script(data.get("imported_script", {}))
	var music_value: Variant = data.get("music_zones", {})
	if typeof(music_value) == TYPE_DICTIONARY:
		music_head = music_value.get("head", {}).duplicate(true) if typeof(music_value.get("head", {})) == TYPE_DICTIONARY else {}
		music_zones = music_value.get("zones", []).duplicate(true) if typeof(music_value.get("zones", [])) == TYPE_ARRAY else []
	else:
		music_head = {}
		music_zones = []
	var mission_rules: Dictionary = data.get("mission_rules", {})
	victory_rule = str(mission_rules.get("victory", "eliminate_all_enemies"))
	defeat_rule = str(mission_rules.get("defeat", "no_living_heroes"))
	reward_id = str(mission_rules.get("reward_id", ""))
	terminal_state = "ongoing"
	for unit in units_by_id.values():
		for ability_id in unit.ability_ids:
			if not abilities_by_id.has(ability_id):
				errors.append("Unit '%s' references missing ability '%s'." % [unit.id, ability_id])
	return errors

func _configure_imported_script(script_value: Variant) -> void:
	imported_script.clear()
	script_machine = null
	script_diagnostics.clear()
	script_unsupported.clear()
	if typeof(script_value) != TYPE_DICTIONARY or script_value.is_empty():
		return
	imported_script = script_value.duplicate(true)
	script_machine = ImportedTriggerMachineScript.new(imported_script, self)
	script_diagnostics = script_machine.diagnostics.duplicate()
	script_unsupported = script_machine.unsupported.duplicate()

## Web parity: enemies scale with party size so solo/small-party chapters
## stay fair (1 hero HP x0.55/dmg x0.6, 2 x0.75/x0.8, 3 x1, 4+ x1.25/x1.15),
## and grade 1-5 multiplies HP/damage (againrom-knowledge grade tables).
func _apply_party_size_scaling() -> void:
	var party_size := party_ids.size()
	var difficulty_hp := 0.8 if difficulty == "easy" else 1.25 if difficulty == "hard" else 1.0
	var difficulty_damage := 0.8 if difficulty == "easy" else 1.15 if difficulty == "hard" else 1.0
	var hp_scale := 0.55 if party_size <= 1 else 0.75 if party_size == 2 else 1.0 if party_size == 3 else 1.25
	var damage_scale := 0.6 if party_size <= 1 else 0.8 if party_size == 2 else 1.0 if party_size == 3 else 1.15
	var grade_hp := [1.0, 1.28, 1.62, 2.05, 2.6]
	var grade_damage := [1.0, 1.16, 1.34, 1.55, 1.8]
	for unit in units_by_id.values():
		if unit.kind != "enemy" or unit.exact_stats:
			continue
		if not unit.ability_ids.is_empty() and unit.max_resource_points <= 0:
			unit.max_resource_points = 60
			unit.resource_points = 60
		var grade_index := clampi(unit.grade, 1, 5) - 1
		unit.max_hp = maxi(1, int(round(float(unit.max_hp) * hp_scale * grade_hp[grade_index] * difficulty_hp)))
		unit.hp = unit.max_hp
		unit.damage = maxi(1, int(round(float(unit.damage) * damage_scale * grade_damage[grade_index] * difficulty_damage)))

func all_units_sorted() -> Array:
	var result: Array = units_by_id.values()
	result.sort_custom(func(a, b): return a.id < b.id)
	return result

func unit_at(cell: Vector2i) -> Variant:
	if not grid.occupied_cells.has(cell):
		return null
	return units_by_id.get(str(grid.occupied_cells[cell]))

func terrain_kind_at(cell: Vector2i) -> String:
	return str(terrain_by_cell.get(cell, "grass"))

func dialogue_for_speaker(speaker_id: String) -> Variant:
	var dialogue_ids: Array = dialogues_by_id.keys()
	dialogue_ids.sort()
	for dialogue_id in dialogue_ids:
		var dialogue = dialogues_by_id[dialogue_id]
		if dialogue.speaker_id == speaker_id:
			return dialogue
	return null

## Package A consumables/scrolls/elixirs exist in every mission so
## shop shelves, loot and saves can reference them by stable id.
func _register_consumables() -> void:
	for definition_data in PackageAScript.consumable_defs():
		var item_id := str(definition_data.id)
		if not item_defs_by_id.has(item_id):
			item_defs_by_id[item_id] = ItemDefScript.from_dictionary(definition_data)
	if inventory != null:
		inventory.item_defs = item_defs_by_id

## Unique/set item definitions exist in every mission (package E)
## so rewards, chests and saves can reference them by stable id.
func _register_special_items() -> void:
	for definition_data in PackageEScript.special_item_defs():
		var item_id := str(definition_data.id)
		if not item_defs_by_id.has(item_id):
			item_defs_by_id[item_id] = ItemDefScript.from_dictionary(definition_data)
	if inventory != null:
		inventory.item_defs = item_defs_by_id

func _configure_treasure_chests(data: Dictionary) -> void:
	treasure_chests.clear()
	var chest_values: Array = data.get("treasure_chests", [])
	if chest_values.is_empty() and typeof(data.get("map", null)) == TYPE_DICTIONARY:
		chest_values = data.map.get("treasure_chests", [])
	var index := 0
	for chest_value in chest_values:
		if typeof(chest_value) != TYPE_DICTIONARY:
			continue
		var cell_data: Array = chest_value.get("cell", [])
		if cell_data.size() < 2:
			continue
		var cell := Vector2i(int(cell_data[0]), int(cell_data[1]))
		if not grid.is_in_bounds(cell):
			continue
		index += 1
		treasure_chests[cell] = {
			"id": str(chest_value.get("id", "chest_%d" % index)),
			"cell": cell, "opened": false,
			"base_gold": int(chest_value.get("gold", 90)),
			"item_count": int(chest_value.get("item_count", 1)),
		}
		props_by_cell[cell] = "chest"
		grid.set_blocked(cell, true)

## Open a chest next to the hero: variance roll (package E), gold to
## campaign, procedural item (+bonus item on jackpot) to the opener.
func open_treasure_chest(owner_id: String, cell: Vector2i) -> Dictionary:
	var owner = units_by_id.get(owner_id)
	var chest: Dictionary = treasure_chests.get(cell, {})
	if owner == null or not owner.is_standing() or chest.is_empty():
		return {"ok": false, "reason": "no_chest"}
	if bool(chest.get("opened", false)):
		return {"ok": false, "reason": "already_open"}
	if GridMath.manhattan_distance(owner.cell, cell) > 1:
		return {"ok": false, "reason": "too_far"}
	var seed_value := int(hash("%s:%s:%d:%d" % [id, str(chest.id), cell.x, cell.y]))
	var roll := PackageEScript.treasure_roll(int(chest.base_gold), int(chest.item_count), seed_value)
	chest["opened"] = true
	treasure_chests[cell] = chest
	props_by_cell[cell] = "chest_open"
	grid.set_blocked(cell, false)
	campaign.gold = int(campaign.gold) + int(roll.gold)
	var items: Array[String] = []
	var item_total := int(chest.item_count) + (1 if bool(roll.bonus_item) else 0)
	for item_index in range(item_total):
		var generated := ItemGeneratorScript.generate(seed_value + item_index * 7919, 2)
		var item_id := "chest_%s_%d_%s" % [str(chest.id), item_index, str(generated.id)]
		if not item_defs_by_id.has(item_id):
			var definition_data := generated.duplicate(true)
			definition_data["id"] = item_id
			definition_data["name_key"] = "item.gen.%s.name" % str(generated.base)
			item_defs_by_id[item_id] = ItemDefScript.from_dictionary(definition_data)
			inventory.item_defs[item_id] = item_defs_by_id[item_id]
		var added: Dictionary = inventory.add_item(owner_id, item_id, item_id + "_inst", 1)
		if bool(added.get("ok", false)):
			items.append(item_id)
	return {"ok": true, "chest_id": str(chest.id), "gold": int(roll.gold),
		"tier": str(roll.tier), "items": items, "campaign_gold": int(campaign.gold)}

func chest_at(cell: Vector2i) -> Dictionary:
	return treasure_chests.get(cell, {})

## Equipped set piece counts + merged set bonuses (package E).
func set_counts(owner_id: String) -> Dictionary:
	var counts: Dictionary = {}
	if inventory == null:
		return counts
	var snapshot: Dictionary = inventory.snapshot(owner_id)
	var items_by_id: Dictionary = {}
	for item_value in snapshot.get("items", []):
		items_by_id[str(item_value.get("id", ""))] = item_value
	for instance_id_value in snapshot.get("equipped", {}).values():
		var record: Dictionary = items_by_id.get(str(instance_id_value), {})
		if int(record.get("durability", -1)) == 0:
			continue
		var definition = item_defs_by_id.get(str(record.get("item_def_id", "")))
		if definition != null and not str(definition.set_id).is_empty():
			counts[str(definition.set_id)] = int(counts.get(str(definition.set_id), 0)) + 1
	return counts

func set_totals(owner_id: String) -> Dictionary:
	return PackageEScript.set_bonus_totals(set_counts(owner_id))

## Downed heroes (package E): fall instead of dying, bleed out on a
## timer or at the death HP threshold; any heal above 0 revives.
func apply_hero_damage(unit: Variant, damage: int) -> String:
	unit.hp -= damage
	if unit.downed:
		unit.downed_ticks_left = maxi(4 * 20, unit.downed_ticks_left - 6 * 20)
		if unit.hp <= PackageEScript.downed_death_hp(unit.max_hp):
			unit.downed = false
			unit.downed_ticks_left = 0
			grid.remove_unit(unit.id, unit.cell)
			return "dead"
		return "downed"
	if unit.hp <= 0:
		if unit.hp <= PackageEScript.downed_death_hp(unit.max_hp):
			unit.hp = mini(unit.hp, 0)
			grid.remove_unit(unit.id, unit.cell)
			return "dead"
		unit.downed = true
		unit.downed_ticks_left = PackageEScript.DOWNED_TICKS
		unit.charmed_by = ""
		return "downed"
	return "alive"

func revive_if_healed(unit: Variant) -> bool:
	if unit.downed and unit.hp > 0:
		unit.downed = false
		unit.downed_ticks_left = 0
		return true
	return false

## Charm (package E): release helpers shared by AI/resolver/tactical.
func release_charm(unit: Variant) -> bool:
	if str(unit.charmed_by).is_empty():
		return false
	unit.charmed_by = ""
	unit.statuses_by_id.erase("charmed")
	return true

func standing_party_count() -> int:
	var count := 0
	for hero_id in party_ids:
		var hero = units_by_id.get(str(hero_id))
		if hero != null and hero.kind == "hero" and hero.is_standing() \
				and str(hero.summoned_by).is_empty():
			count += 1
	return count

## Campaign hero progression (trained/elixir attributes, learned
## spells, mastery) applies on top of fixture heroes every mission,
## so training survives transitions and saves (package A fix).
func _apply_hero_progression() -> void:
	if campaign == null:
		return
	for hero_id_value in campaign.hero_progression.keys():
		var hero_id := str(hero_id_value)
		var unit = units_by_id.get(hero_id)
		if unit == null or unit.kind != "hero":
			continue
		var record: Dictionary = campaign.hero_progression[hero_id_value]
		for attr in PackageAScript.ATTRIBUTES:
			var gain := int(record.get("attr_gain", {}).get(attr, 0))
			if gain != 0:
				unit.set_attribute(attr, unit.attribute(attr) + gain)
		unit.level = maxi(unit.level, int(record.get("level", unit.level)))
		for spell_value in record.get("learned_spells", []):
			var spell_id := str(spell_value)
			if abilities_by_id.has(spell_id) and HeroClassesScript.can_learn_spell(unit, spell_id) and not unit.ability_ids.has(spell_id):
				unit.ability_ids.append(spell_id)
		if typeof(record.get("mastery", {})) == TYPE_DICTIONARY:
			for skill in record.mastery.keys():
				unit.mastery[skill] = maxf(float(unit.mastery.get(skill, 1.0)), float(record.mastery[skill]))

func progression_record(hero_id: String) -> Dictionary:
	if not campaign.hero_progression.has(hero_id):
		campaign.hero_progression[hero_id] = {"attr_gain": {}, "trained": {}, "learned_spells": [], "mastery": {}, "level": 1}
	return campaign.hero_progression[hero_id]

## All enchantment effect lists from equipped, unbroken gear
## (definition effects + forge-added instance effects).
func enchant_totals(owner_id: String) -> Dictionary:
	var lists: Array = []
	if inventory == null:
		return EnchantScript.totals(lists)
	var snapshot: Dictionary = inventory.snapshot(owner_id)
	var items_by_id: Dictionary = {}
	for item_value in snapshot.get("items", []):
		items_by_id[str(item_value.get("id", ""))] = item_value
	for instance_id_value in snapshot.get("equipped", {}).values():
		var record: Dictionary = items_by_id.get(str(instance_id_value), {})
		if int(record.get("durability", -1)) == 0:
			continue
		var definition = item_defs_by_id.get(str(record.get("item_def_id", "")))
		var effects: Array = []
		if definition != null and not definition.enchantments.is_empty():
			effects.append_array(definition.enchantments)
		if typeof(record.get("enchantments", null)) == TYPE_ARRAY:
			effects.append_array(record.enchantments)
		if not effects.is_empty():
			lists.append(effects)
	var totals := EnchantScript.totals(lists)
	var set_bonus := set_totals(owner_id)
	for key in set_bonus.keys():
		if key == "resist":
			for element in set_bonus.resist.keys():
				totals.resist[element] = minf(75.0, float(totals.resist.get(element, 0.0)) + float(set_bonus.resist[element]))
		elif totals.has(key):
			totals[key] = float(totals[key]) + float(set_bonus[key])
		else:
			totals[key] = set_bonus[key]
	return totals

## teach_spell enchantments teach permanently on equip (package B).
func apply_teach_spells(owner_id: String) -> Array[String]:
	var learned: Array[String] = []
	var unit = units_by_id.get(owner_id)
	if unit == null:
		return learned
	for spell_value in enchant_totals(owner_id).get("teach_spells", []):
		var spell_id := str(spell_value)
		if abilities_by_id.has(spell_id) and HeroClassesScript.can_learn_spell(unit, spell_id) and not unit.ability_ids.has(spell_id):
			unit.ability_ids.append(spell_id)
			learned.append(spell_id)
			var progression := progression_record(owner_id)
			if not progression.learned_spells.has(spell_id):
				progression.learned_spells.append(spell_id)
	return learned

## --- Package C: wall / blizzard / animate -------------------------
func wall_line_cells(caster: Variant, target_cell: Vector2i) -> Array[Vector2i]:
	var delta: Vector2i = target_cell - caster.cell
	var horizontal := absi(delta.x) >= absi(delta.y)
	var cells: Array[Vector2i] = []
	for offset in range(-2, 3):
		var cell := target_cell + (Vector2i(0, offset) if horizontal else Vector2i(offset, 0))
		if grid.is_in_bounds(cell) and not grid.blocked_cells.has(cell) \
				and not grid.occupied_cells.has(cell) and not wall_cells.has(cell):
			cells.append(cell)
	return cells

func raise_wall(cells: Array, power: float) -> int:
	var raised := 0
	for cell_value in cells:
		var cell: Vector2i = cell_value
		if grid.set_blocked(cell, true):
			wall_cells[cell] = {"hp": int(round(90.0 * maxf(0.6, power))), "ticks_left": 180}
			props_by_cell[cell] = "earth_wall"
			raised += 1
	return raised

func damage_wall(cell: Vector2i, amount: int) -> bool:
	if not wall_cells.has(cell):
		return false
	var segment: Dictionary = wall_cells[cell]
	segment.hp = int(segment.hp) - amount
	if int(segment.hp) <= 0:
		remove_wall(cell)
		return true
	wall_cells[cell] = segment
	return false

func remove_wall(cell: Vector2i) -> void:
	wall_cells.erase(cell)
	props_by_cell.erase(cell)
	grid.set_blocked(cell, false)

func advance_walls_and_zones(tick: int) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	for cell_value in wall_cells.keys():
		var cell: Vector2i = cell_value
		var segment: Dictionary = wall_cells[cell]
		segment.ticks_left = int(segment.ticks_left) - 1
		if int(segment.ticks_left) <= 0:
			remove_wall(cell)
			events.append({"type": "wall_expired", "cell": cell, "tick": tick})
		else:
			wall_cells[cell] = segment
	var kept_zones: Array[Dictionary] = []
	for zone in blizzard_zones:
		zone.ticks_left = int(zone.ticks_left) - 1
		if tick >= int(zone.next_tick) and int(zone.ticks_left) > 0:
			zone.next_tick = tick + 16
			var center: Vector2i = zone.cell
			for unit in all_units_sorted():
				if unit.kind == "enemy" and unit.is_standing() and not unit.dormant and not unit.off_map \
						and GridMath.manhattan_distance(unit.cell, center) <= int(zone.radius):
					var falloff := 1.0 - 0.55 * float(GridMath.manhattan_distance(unit.cell, center)) / float(maxi(1, int(zone.radius)))
					var damage := maxi(1, int(round(float(zone.damage) * falloff)))
					unit.hp = maxi(0, unit.hp - damage)
					unit.apply_status("slowed", 40, 1)
					events.append({"type": "ability_hit", "actor_id": str(zone.caster_id), "target_id": unit.id,
						"ability_id": "blizzard", "damage": damage, "hp": unit.hp, "max_hp": unit.max_hp, "tick": tick})
					if not unit.is_alive():
						grid.remove_unit(unit.id, unit.cell)
						events.append({"type": "enemy_defeated", "actor_id": str(zone.caster_id), "target_id": unit.id, "ability_id": "blizzard", "tick": tick})
			for cell_value in wall_cells.keys():
				if GridMath.manhattan_distance(cell_value, center) <= int(zone.radius):
					damage_wall(cell_value, int(round(float(zone.damage) * 0.6)))
		if int(zone.ticks_left) > 0:
			kept_zones.append(zone)
	blizzard_zones = kept_zones
	# Summoned units expire and crumble.
	for unit in all_units_sorted():
		if str(unit.summoned_by).is_empty() or not unit.is_alive():
			continue
		unit.summon_ticks_left -= 1
		if unit.summon_ticks_left <= 0:
			unit.hp = 0
			grid.remove_unit(unit.id, unit.cell)
			events.append({"type": "summon_expired", "target_id": unit.id, "tick": tick})
	return events

func summon_cap(caster: Variant) -> int:
	return mini(5, 1 + int(caster.mind) / 6)

func active_summons(caster_id: String) -> int:
	var count := 0
	for unit in all_units_sorted():
		if unit.summoned_by == caster_id and unit.is_alive():
			count += 1
	return count

## Animate Dead: nearest unused enemy corpse near the target cell.
## Fresh corpses rise as zombies, old bones as ghosts; enemy
## necromancers raise skeletons. Heroes/dragons never rise.
func animate_dead(caster: Variant, target_cell: Vector2i, tick: int, power: float = 1.0) -> Dictionary:
	if active_summons(caster.id) >= summon_cap(caster):
		return {"ok": false, "reason": "summon_cap"}
	var corpse: Variant = null
	var best_distance := 99
	for unit in all_units_sorted():
		if unit.kind != "enemy" or unit.is_alive() or unit.corpse_used or unit.off_map:
			continue
		if str(unit.form).contains("dragon"):
			continue
		var distance := GridMath.manhattan_distance(unit.cell, target_cell)
		if distance <= 2 and distance < best_distance:
			corpse = unit
			best_distance = distance
	if corpse == null:
		return {"ok": false, "reason": "no_corpse"}
	var spawn_cell := grid.find_nearest_walkable(corpse.cell, 3, "")
	if spawn_cell == Vector2i(-1, -1):
		return {"ok": false, "reason": "no_room"}
	corpse.corpse_used = true
	summon_counter += 1
	var fresh: bool = corpse.died_tick >= 0 and tick - corpse.died_tick <= 500
	var form := "skeleton" if caster.kind == "enemy" else ("zombie" if fresh else "ghost")
	var stats: Array = {"zombie": [0.75, 0.8, 680], "skeleton": [0.62, 0.85, 760], "ghost": [0.55, 0.7, 840]}[form]
	var summon = UnitStateScript.from_dictionary({
		"id": "summon_%d" % summon_counter, "name": form.capitalize(),
		"kind": caster.kind, "faction": caster.faction, "cell": [spawn_cell.x, spawn_cell.y],
		"max_hp": maxi(24, int(round(float(corpse.max_hp) * float(stats[0]) * power))),
		"damage": maxi(4, int(round(float(corpse.damage) * float(stats[1])))),
		"range": 1, "form": form, "grade": corpse.grade,
		"aggro_range": 9.0, "leash_range": 14.0,
	})
	summon.summoned_by = caster.id
	summon.summon_ticks_left = int(round(float(stats[2]) * clampf(power, 0.7, 1.5)))
	summon.alerted = true
	units_by_id[summon.id] = summon
	grid.place_unit(summon.id, spawn_cell)
	if caster.kind == "hero" and not party_ids.has(summon.id):
		party_ids.append(summon.id)
	return {"ok": true, "summon_id": summon.id, "form": form, "cell": spawn_cell}

## Defence-axis equipment rating (package D): shield/boots/helm
## mostly deflect, body armor mostly absorbs.
func equipment_defence(owner_id: String) -> float:
	if inventory == null:
		return 0.0
	var shares := {"shield": 0.85, "boots": 0.55, "helm": 0.4, "armor": 0.3, "weapon": 0.0, "charm": 0.4}
	var snapshot: Dictionary = inventory.snapshot(owner_id)
	var items_by_id: Dictionary = {}
	for item_value in snapshot.get("items", []):
		items_by_id[str(item_value.get("id", ""))] = item_value
	var total := 0.0
	for slot_value in snapshot.get("equipped", {}).keys():
		var slot := str(slot_value)
		var record: Dictionary = items_by_id.get(str(snapshot.equipped[slot_value]), {})
		if int(record.get("durability", -1)) == 0:
			continue
		var definition = item_defs_by_id.get(str(record.get("item_def_id", "")))
		if definition != null:
			total += float(definition.armor_bonus) * float(shares.get(slot, 0.4)) * 2.2
	return total

func has_shield(owner_id: String) -> bool:
	if inventory == null:
		return false
	return inventory.snapshot(owner_id).get("equipped", {}).has("shield")

func weapon_form_for(owner_id: String) -> String:
	var unit = units_by_id.get(owner_id)
	if inventory != null:
		var snapshot: Dictionary = inventory.snapshot(owner_id)
		var instance_id := str(snapshot.get("equipped", {}).get("weapon", ""))
		if not instance_id.is_empty():
			for item_value in snapshot.get("items", []):
				if str(item_value.get("id", "")) == instance_id:
					var definition = item_defs_by_id.get(str(item_value.get("item_def_id", "")))
					if definition != null and not str(definition.form).is_empty():
						return str(definition.form)
	if unit != null and not str(unit.weapon_form).is_empty():
		return str(unit.weapon_form)
	if unit != null and unit.kind == "hero":
		return "bow" if unit.range_cells > 2 else "blade"
	return "natural"

func armor_bonus_for(owner_id: String) -> int:
	var unit = units_by_id.get(owner_id)
	var script_armor := int(unit.get("script_armor_bonus")) if unit != null else 0
	return _equipped_bonus(owner_id, "armor_bonus") + _status_magnitude(owner_id, "armored") + script_armor \
		+ int(round(float(enchant_totals(owner_id).get("armor", 0.0))))

## Weapon (and any damage-bearing gear) bonus added to basic attacks.
func damage_bonus_for(owner_id: String) -> int:
	return _equipped_bonus(owner_id, "damage_bonus") + _status_magnitude(owner_id, "blessed") \
		+ int(round(float(enchant_totals(owner_id).get("damage", 0.0))))

func _status_magnitude(owner_id: String, status_id: String) -> int:
	var unit = units_by_id.get(owner_id)
	if unit == null or not unit.has_status(status_id):
		return 0
	return int(unit.statuses_by_id.get(status_id, {}).get("magnitude", 0))

func _equipped_bonus(owner_id: String, field: String) -> int:
	if inventory == null:
		return 0
	var snapshot: Dictionary = inventory.snapshot(owner_id)
	var items_by_id: Dictionary = {}
	for item_value in snapshot.get("items", []):
		items_by_id[str(item_value.get("id", ""))] = item_value
	var total := 0
	for instance_id_value in snapshot.get("equipped", {}).values():
		var item_record: Dictionary = items_by_id.get(str(instance_id_value), {})
		if int(item_record.get("durability", -1)) == 0:
			continue  # broken gear gives no bonus until repaired
		var definition = item_defs_by_id.get(str(item_record.get("item_def_id", "")))
		if definition != null:
			total += int(definition.get(field))
			if field == "armor_bonus" and str(definition.equip_slot) == "armor":
				total += int(item_record.get("upgrade_level", 0))
	return total

## Equipped-gear snapshot for the actor figure / paper doll:
## slot -> {material, quality, form, base, armor_bonus,
## damage_bonus, enchanted, broken}. Missing def fields degrade to
## the authored signature look instead of erroring.
func equipment_figure(owner_id: String) -> Dictionary:
	var figure: Dictionary = {}
	if inventory == null:
		return figure
	var snapshot: Dictionary = inventory.snapshot(owner_id)
	var items_by_id: Dictionary = {}
	for item_value in snapshot.get("items", []):
		items_by_id[str(item_value.get("id", ""))] = item_value
	for slot_value in snapshot.get("equipped", {}).keys():
		var slot := str(slot_value)
		var record: Dictionary = items_by_id.get(str(snapshot.equipped[slot_value]), {})
		var definition = item_defs_by_id.get(str(record.get("item_def_id", "")))
		if definition == null:
			continue
		var enchantments: Array = []
		if definition.get("enchantments") != null:
			enchantments = definition.enchantments
		if record.get("enchantments") != null and not record.enchantments.is_empty():
			enchantments = record.enchantments
		figure[slot] = {
			"material": str(definition.get("material")) if definition.get("material") != null else "",
			"quality": str(definition.get("quality")) if definition.get("quality") != null else "",
			"form": str(definition.get("form")) if definition.get("form") != null else "",
			"base": str(definition.get("base")) if definition.get("base") != null else slot,
			"armor_bonus": int(definition.armor_bonus),
			"damage_bonus": int(definition.damage_bonus),
			"enchanted": not enchantments.is_empty(),
			"broken": int(record.get("durability", -1)) == 0,
			"upgrade_level": int(record.get("upgrade_level", 0)),
		}
	return figure

func carried_weight(owner_id: String) -> float:
	if inventory == null:
		return 0.0
	var total := 0.0
	for item_value in inventory.snapshot(owner_id).get("items", []):
		var definition = item_defs_by_id.get(str(item_value.get("item_def_id", "")))
		if definition != null:
			total += float(definition.weight) * int(item_value.get("quantity", 1))
	return total

## Drink/use a consumable from the owner's bag (package A: separated
## potion effects, permanent elixirs; scrolls need a target cell and
## go through use_scroll_at). Fails closed and never wastes the item:
## dead owner, non-consumable, mana potion for a non-caster, or
## nothing to restore/apply.
func use_consumable(owner_id: String, instance_id: String) -> Dictionary:
	var unit = units_by_id.get(owner_id)
	if unit == null or (not unit.is_alive() and not unit.downed):
		return {"ok": false, "reason": "owner_unavailable"}
	var record: Dictionary = {}
	for item_value in inventory.snapshot(owner_id).get("items", []):
		if str(item_value.get("id", "")) == instance_id:
			record = item_value
	var definition = item_defs_by_id.get(str(record.get("item_def_id", "")))
	if definition == null or not definition.is_consumable():
		return {"ok": false, "reason": "not_consumable"}
	if definition.consumable_kind == "scroll":
		return {"ok": false, "reason": "scroll_needs_target", "scroll_spell": definition.scroll_spell,
			"scroll_power": definition.scroll_power, "instance_id": instance_id}
	var result := _apply_consumable(unit, definition, owner_id, instance_id)
	result["owner_id"] = owner_id
	result["target_id"] = owner_id
	result["item_def_id"] = str(definition.id)
	return result

## Potion belt: pooled party stock, drunk by the chosen target.
## The item may sit in another hero's bag; it is removed from the
## holder and applied to the target. Same fail-closed rules.
func belt_counts() -> Dictionary:
	var snapshots: Array = []
	for hero_id in party_ids:
		snapshots.append(inventory.snapshot(str(hero_id)))
	return PotionBeltScript.counts_from_snapshots(snapshots)

func party_units() -> Array:
	var result: Array = []
	for hero_id in party_ids:
		var unit = units_by_id.get(str(hero_id))
		if unit != null:
			result.append(unit)
	return result

func use_belt_potion(slot_id: String, selected_ids: Array) -> Dictionary:
	var target = PotionBeltScript.choose_target(slot_id, party_units(), selected_ids)
	if target == null:
		return {"ok": false, "reason": "no_target", "slot_id": slot_id}
	for item_def_id in PotionBeltScript.item_def_ids(slot_id):
		for hero_id_value in party_ids:
			var holder_id := str(hero_id_value)
			for item_value in inventory.snapshot(holder_id).get("items", []):
				if str(item_value.get("item_def_id", "")) != item_def_id or int(item_value.get("quantity", 0)) <= 0:
					continue
				var definition = item_defs_by_id.get(item_def_id)
				if definition == null:
					continue
				var result := _apply_consumable(target, definition, holder_id, str(item_value.get("id", "")))
				result["slot_id"] = slot_id
				result["owner_id"] = holder_id
				result["target_id"] = str(target.id)
				result["item_def_id"] = item_def_id
				return result
	return {"ok": false, "reason": "item_missing", "slot_id": slot_id, "target_id": str(target.id)}

func _apply_consumable(unit: Variant, definition: Variant, holder_id: String, instance_id: String) -> Dictionary:
	if HeroClassesScript.is_fixed_non_caster(unit) and HeroClassesScript.is_mana_potion(definition):
		return {"ok": false, "reason": "mana_potion_non_caster", "reason_key": "ui.belt.mana_non_caster"}
	var healed := mini(int(definition.heal_amount), unit.max_hp - unit.hp)
	var restored := mini(int(definition.mana_amount), HeroClassesScript.effective_max_resource(unit) - HeroClassesScript.effective_resource(unit))
	var applies_status: bool = not definition.status_id.is_empty() and definition.status_ticks > 0
	var cures_status: bool = not definition.cures.is_empty() and unit.has_status(definition.cures)
	var is_elixir: bool = definition.consumable_kind == "elixir" and not definition.elixir_attr.is_empty()
	if healed <= 0 and restored <= 0 and not applies_status and not cures_status and not is_elixir:
		return {"ok": false, "reason": "nothing_to_restore"}
	if not inventory.remove_item(holder_id, instance_id, 1):
		return {"ok": false, "reason": "item_missing"}
	unit.hp += healed
	unit.resource_points += restored
	if unit.downed and unit.hp > 0:
		unit.downed = false
		unit.downed_ticks_left = 0
	if cures_status:
		unit.statuses_by_id.erase(definition.cures)
	if applies_status:
		# Refresh, never stack: apply_status keeps max duration/magnitude.
		unit.apply_status(definition.status_id, definition.status_ticks, definition.status_magnitude)
	var result := {"ok": true, "healed": healed, "mana_restored": restored, "hp": unit.hp,
		"resource_points": unit.resource_points, "status_id": definition.status_id}
	if is_elixir:
		unit.set_attribute(definition.elixir_attr, unit.attribute(definition.elixir_attr) + 1)
		var progression := progression_record(str(unit.id))
		progression.attr_gain[definition.elixir_attr] = int(progression.attr_gain.get(definition.elixir_attr, 0)) + 1
		result["elixir_attr"] = definition.elixir_attr
		result["attribute_value"] = unit.attribute(definition.elixir_attr)
	return result

## Read a scroll at a target cell (package A): any hero, no mana,
## cooldown or spell knowledge; elven power scales the effect and
## widens the area. The scroll is spent only on a successful cast,
## so an invalid target keeps it (and the AoE preview) alive.
func use_scroll_at(owner_id: String, instance_id: String, target_cell: Vector2i, tick: int = 0) -> Dictionary:
	var unit = units_by_id.get(owner_id)
	if unit == null or not unit.is_standing():
		return {"ok": false, "reason": "owner_unavailable"}
	var record: Dictionary = {}
	for item_value in inventory.snapshot(owner_id).get("items", []):
		if str(item_value.get("id", "")) == instance_id:
			record = item_value
	var definition = item_defs_by_id.get(str(record.get("item_def_id", "")))
	if definition == null or definition.consumable_kind != "scroll":
		return {"ok": false, "reason": "not_a_scroll"}
	var preview: Dictionary = AbilityResolverScript.preview(self, owner_id, definition.scroll_spell, target_cell, {"from_scroll": true, "power": definition.scroll_power})
	if not bool(preview.get("ok", false)):
		return {"ok": false, "reason": str(preview.get("reason_key", "ability.error.invalid_target")), "preview": preview}
	var resolved: Dictionary = AbilityResolverScript.resolve(self, owner_id, definition.scroll_spell, target_cell, tick, {"from_scroll": true, "power": definition.scroll_power})
	if not bool(resolved.get("ok", false)):
		return {"ok": false, "reason": str(resolved.get("reason_key", "ability.error.invalid_target")), "preview": preview}
	inventory.remove_item(owner_id, instance_id, 1)
	resolved["scroll_spell"] = definition.scroll_spell
	resolved["preview"] = preview
	return resolved

func apply_triggers(event: Dictionary) -> Array[Dictionary]:
	var generated: Array[Dictionary] = []
	for trigger in triggers:
		if str(trigger.get("event", "")) != str(event.get("type", "")):
			continue
		var source_id := str(trigger.get("source_id", ""))
		var target_id := str(trigger.get("target_id", ""))
		if not source_id.is_empty() and source_id != str(event.get("target_unit_id", event.get("source_id", ""))):
			continue
		if not target_id.is_empty() and target_id != str(event.get("target_id", "")):
			continue
		var action := str(trigger.get("action", ""))
		if action in ["open_gate", "close_gate"]:
			var gate_id := str(trigger.get("gate_id", ""))
			if set_gate_open(gate_id, action == "open_gate"):
				generated.append({"type": "gate_opened" if action == "open_gate" else "gate_closed", "gate_id": gate_id})
		var quest_id := str(trigger.get("quest_id", ""))
		var quest = quest_states_by_id.get(quest_id)
		if quest == null:
			continue
		var from_stage := str(trigger.get("from_stage", ""))
		var to_stage := str(trigger.get("to_stage", ""))
		if quest.advance(from_stage, to_stage):
			campaign.quest_progress[quest_id] = quest.to_dictionary()
			generated.append({"type": "quest_stage_changed", "quest_id": quest_id, "from_stage": from_stage, "to_stage": to_stage, "complete": quest.complete})
	return generated

## --- Mission mechanics -------------------------------------------------

func _configure_mechanics(mechanics_value: Variant) -> void:
	gates_by_id.clear()
	waves.clear()
	routes_by_unit_id.clear()
	if typeof(mechanics_value) != TYPE_DICTIONARY:
		return
	var mechanics: Dictionary = mechanics_value
	for gate_value in mechanics.get("gates", []):
		if typeof(gate_value) != TYPE_DICTIONARY:
			continue
		var gate_id := str(gate_value.get("id", ""))
		var cell_data: Array = gate_value.get("cell", [])
		if gate_id.is_empty() or cell_data.size() < 2:
			continue
		var cell := Vector2i(int(cell_data[0]), int(cell_data[1]))
		var is_open := bool(gate_value.get("open", false))
		gates_by_id[gate_id] = {"cell": cell, "open": is_open, "lever_id": str(gate_value.get("lever_id", ""))}
		props_by_cell[cell] = "gate_open" if is_open else "gate_closed"
		if grid != null:
			grid.set_blocked(cell, not is_open)
	for wave_value in mechanics.get("waves", []):
		if typeof(wave_value) != TYPE_DICTIONARY:
			continue
		var unit_ids: Array[String] = []
		for unit_id_value in wave_value.get("unit_ids", []):
			unit_ids.append(str(unit_id_value))
		waves.append({
			"id": str(wave_value.get("id", "")),
			"at_tick": maxi(0, int(wave_value.get("at_tick", 0))),
			"unit_ids": unit_ids,
			"fired": false,
		})
	for route_key in ["caravan", "escort"]:
		var route_value: Variant = mechanics.get(route_key, {})
		if typeof(route_value) != TYPE_DICTIONARY or route_value.is_empty():
			continue
		var unit_id := str(route_value.get("unit_id", ""))
		if unit_id.is_empty():
			continue
		var waypoints: Array[Vector2i] = []
		for waypoint_value in route_value.get("waypoints", []):
			if typeof(waypoint_value) == TYPE_ARRAY and waypoint_value.size() >= 2:
				waypoints.append(Vector2i(int(waypoint_value[0]), int(waypoint_value[1])))
		routes_by_unit_id[unit_id] = {
			"kind": route_key,
			"waypoints": waypoints,
			"waypoint_index": 0,
			"arrived": false,
			"started": false,
			"start_radius": float(route_value.get("start_radius", 5.0)),
			"move_every_actions": maxi(1, int(route_value.get("move_every_actions", 1))),
		}

func set_gate_open(gate_id: String, is_open: bool) -> bool:
	var gate: Dictionary = gates_by_id.get(gate_id, {})
	if gate.is_empty() or bool(gate.get("open", false)) == is_open:
		return false
	var cell: Vector2i = gate.cell
	if not is_open and grid.occupied_cells.has(cell):
		return false  # never close a gate on a unit (web parity)
	gate["open"] = is_open
	gates_by_id[gate_id] = gate
	props_by_cell[cell] = "gate_open" if is_open else "gate_closed"
	grid.set_blocked(cell, not is_open)
	return true

func gate_is_open(gate_id: String) -> bool:
	return bool(gates_by_id.get(gate_id, {}).get("open", false))

func pending_wave_count() -> int:
	var count := 0
	for wave in waves:
		if not bool(wave.get("fired", false)):
			count += 1
	return count

## Wake due defence waves. Returns event dictionaries for the simulation
## to emit (pings/objective text live in the presentation layer).
func advance_waves(tick: int) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	for wave in waves:
		if bool(wave.get("fired", false)) or tick < int(wave.get("at_tick", 0)):
			continue
		wave["fired"] = true
		var woken: Array[String] = []
		for unit_id in wave.get("unit_ids", []):
			var unit = units_by_id.get(str(unit_id))
			if unit != null and unit.is_alive() and unit.dormant:
				unit.dormant = false
				unit.alerted = true
				unit.home_cell = unit.cell
				woken.append(unit.id)
		events.append({"type": "wave_arrived", "wave_id": str(wave.get("id", "")), "unit_ids": woken})
	return events

func route_arrived(kind: String) -> bool:
	for unit_id in routes_by_unit_id.keys():
		var route: Dictionary = routes_by_unit_id[unit_id]
		if str(route.get("kind", "")) == kind:
			return bool(route.get("arrived", false))
	return false

func protected_unit_dead() -> bool:
	for unit_id in routes_by_unit_id.keys():
		var unit = units_by_id.get(str(unit_id))
		if unit != null and not unit.is_alive():
			return true
	return false

func mechanics_to_dictionary() -> Dictionary:
	var gates: Dictionary = {}
	for gate_id in gates_by_id.keys():
		gates[gate_id] = bool(gates_by_id[gate_id].get("open", false))
	var fired: Array[String] = []
	for wave in waves:
		if bool(wave.get("fired", false)):
			fired.append(str(wave.get("id", "")))
	var routes: Dictionary = {}
	for unit_id in routes_by_unit_id.keys():
		var route: Dictionary = routes_by_unit_id[unit_id]
		routes[unit_id] = {
			"waypoint_index": int(route.get("waypoint_index", 0)),
			"arrived": bool(route.get("arrived", false)),
			"started": bool(route.get("started", false)),
		}
	var walls: Array = []
	for cell_value in wall_cells.keys():
		var cell: Vector2i = cell_value
		walls.append({"cell": [cell.x, cell.y], "hp": int(wall_cells[cell].hp), "ticks_left": int(wall_cells[cell].ticks_left)})
	var zones: Array = []
	for zone in blizzard_zones:
		var center: Vector2i = zone.cell
		zones.append({"cell": [center.x, center.y], "radius": int(zone.radius), "ticks_left": int(zone.ticks_left),
			"next_tick": int(zone.next_tick), "damage": int(zone.damage), "caster_id": str(zone.caster_id)})
	var opened_chests: Array[String] = []
	for chest_value in treasure_chests.values():
		if bool(chest_value.get("opened", false)):
			opened_chests.append(str(chest_value.get("id", "")))
	return {"gates": gates, "waves_fired": fired, "routes": routes, "walls": walls, "blizzard_zones": zones, "summon_counter": summon_counter, "opened_chests": opened_chests}

func mechanics_restore(data: Variant) -> Array[String]:
	var errors: Array[String] = []
	if data == null:
		return errors  # pre-mechanics save: fixture defaults stand
	if typeof(data) != TYPE_DICTIONARY:
		return ["Saved mechanics_state must be an object."]
	var gates_value: Variant = data.get("gates", {})
	if typeof(gates_value) != TYPE_DICTIONARY:
		errors.append("Saved mechanics gates must be an object.")
	else:
		for gate_id_value in gates_value.keys():
			var gate_id := str(gate_id_value)
			if gates_by_id.has(gate_id):
				# Apply directly: a saved-open gate may have a unit on it.
				var gate: Dictionary = gates_by_id[gate_id]
				var is_open := bool(gates_value[gate_id_value])
				gate["open"] = is_open
				gates_by_id[gate_id] = gate
				props_by_cell[gate.cell] = "gate_open" if is_open else "gate_closed"
				grid.set_blocked(gate.cell, not is_open)
	var fired_value: Variant = data.get("waves_fired", [])
	if typeof(fired_value) != TYPE_ARRAY:
		errors.append("Saved mechanics waves_fired must be an array.")
	else:
		for wave in waves:
			if fired_value.has(str(wave.get("id", ""))):
				wave["fired"] = true
	var routes_value: Variant = data.get("routes", {})
	if typeof(routes_value) != TYPE_DICTIONARY:
		errors.append("Saved mechanics routes must be an object.")
	else:
		for unit_id_value in routes_value.keys():
			var unit_id := str(unit_id_value)
			if routes_by_unit_id.has(unit_id) and typeof(routes_value[unit_id_value]) == TYPE_DICTIONARY:
				var route: Dictionary = routes_by_unit_id[unit_id]
				var saved_route: Dictionary = routes_value[unit_id_value]
				route["waypoint_index"] = clampi(int(saved_route.get("waypoint_index", 0)), 0, route.waypoints.size())
				route["arrived"] = bool(saved_route.get("arrived", false))
				route["started"] = bool(saved_route.get("started", false))
				routes_by_unit_id[unit_id] = route
	# Package C walls/zones (optional in old saves).
	for wall_value in data.get("walls", []):
		if typeof(wall_value) != TYPE_DICTIONARY:
			continue
		var cell_data: Array = wall_value.get("cell", [])
		if cell_data.size() < 2:
			continue
		var cell := Vector2i(int(cell_data[0]), int(cell_data[1]))
		if grid.is_in_bounds(cell) and not grid.occupied_cells.has(cell):
			grid.set_blocked(cell, true)
			wall_cells[cell] = {"hp": maxi(1, int(wall_value.get("hp", 90))), "ticks_left": maxi(1, int(wall_value.get("ticks_left", 180)))}
			props_by_cell[cell] = "earth_wall"
	blizzard_zones.clear()
	for zone_value in data.get("blizzard_zones", []):
		if typeof(zone_value) != TYPE_DICTIONARY:
			continue
		var zone_cell: Array = zone_value.get("cell", [])
		if zone_cell.size() < 2:
			continue
		blizzard_zones.append({"cell": Vector2i(int(zone_cell[0]), int(zone_cell[1])),
			"radius": maxi(1, int(zone_value.get("radius", 2))), "ticks_left": maxi(1, int(zone_value.get("ticks_left", 100))),
			"next_tick": int(zone_value.get("next_tick", 0)), "damage": maxi(1, int(zone_value.get("damage", 14))),
			"caster_id": str(zone_value.get("caster_id", ""))})
	summon_counter = maxi(summon_counter, int(data.get("summon_counter", 0)))
	for chest_id_value in data.get("opened_chests", []):
		for cell_value in treasure_chests.keys():
			var chest: Dictionary = treasure_chests[cell_value]
			if str(chest.get("id", "")) == str(chest_id_value):
				chest["opened"] = true
				treasure_chests[cell_value] = chest
				props_by_cell[cell_value] = "chest_open"
				grid.set_blocked(cell_value, false)
	return errors


func campaign_snapshot() -> Dictionary:
	HeroClassesScript.sanitize_campaign_progression(campaign.hero_progression)
	var progress: Dictionary = {}
	for quest_id_value in quest_states_by_id.keys():
		progress[str(quest_id_value)] = quest_states_by_id[quest_id_value].to_dictionary()
	campaign.quest_progress = progress
	campaign.party_state.clear()
	for party_id in party_ids:
		var party_unit = units_by_id.get(party_id)
		if party_unit != null:
			campaign.party_state[party_id] = party_unit.to_save_dictionary()
	campaign.inventory_snapshot = inventory.to_dictionary()
	var result: Dictionary = campaign.to_dictionary()
	result["item_definitions"] = _item_definitions_to_dictionary()
	return result

func to_save_dictionary() -> Dictionary:
	var result := campaign_snapshot()
	result["mission_id"] = id
	result["terminal_state"] = terminal_state
	result["difficulty"] = difficulty
	result["explored_indices"] = explored_indices.duplicate()
	result["tick_count"] = saved_tick
	result["party_stance"] = saved_stance
	var unit_snapshots: Array[Dictionary] = []
	for unit in all_units_sorted():
		unit_snapshots.append(unit.to_save_dictionary())
	result["units"] = unit_snapshots
	result["mechanics_state"] = mechanics_to_dictionary()
	if script_machine != null:
		result["script_state"] = script_machine.snapshot()
	return result

func restore_save_dictionary(data: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	if str(data.get("difficulty", difficulty)) in ["easy", "normal", "hard"]:
		difficulty = str(data.get("difficulty", difficulty))
	if typeof(data.get("explored_indices", [])) == TYPE_ARRAY:
		explored_indices = data.get("explored_indices", []).duplicate()
	saved_tick = maxi(0, int(data.get("tick_count", 0)))
	if str(data.get("party_stance", "aggressive")) in ["aggressive", "defensive", "hold"]:
		saved_stance = str(data.get("party_stance", "aggressive"))
	if str(data.get("mission_id", "")) != id:
		return ["Save mission ID does not match the loaded mission."]
	var saved_units_value: Variant = data.get("units", null)
	if typeof(saved_units_value) != TYPE_ARRAY:
		return ["Save units must be an array."]
	var saved_units: Dictionary = {}
	var living_cells: Dictionary = {}
	for saved_value in saved_units_value:
		if typeof(saved_value) != TYPE_DICTIONARY:
			errors.append("Saved unit state must be an object.")
			continue
		var saved_unit: Dictionary = saved_value
		var unit_id := str(saved_unit.get("id", ""))
		if not units_by_id.has(unit_id):
			# Summoned units (package C) are runtime-created: rebuild
			# them from their saved snapshot instead of rejecting.
			if unit_id.begins_with("summon_") and not str(saved_unit.get("summoned_by", "")).is_empty():
				var cell_data: Array = saved_unit.get("cell", [0, 0])
				var summon = UnitStateScript.from_dictionary({
					"id": unit_id, "name": str(saved_unit.get("name", "Summon")),
					"kind": str(saved_unit.get("kind", "hero")), "faction": str(saved_unit.get("faction", "")),
					"cell": cell_data, "max_hp": int(saved_unit.get("max_hp", 50)),
					"hp": int(saved_unit.get("hp", 50)), "damage": int(saved_unit.get("damage", 8)),
					"range": int(saved_unit.get("range", 1)), "form": str(saved_unit.get("form", "zombie")),
					"grade": int(saved_unit.get("grade", 1)),
				})
				summon.summoned_by = str(saved_unit.get("summoned_by", ""))
				summon.summon_ticks_left = maxi(0, int(saved_unit.get("summon_ticks_left", 0)))
				units_by_id[unit_id] = summon
				if summon.kind == "hero" and not party_ids.has(unit_id):
					party_ids.append(unit_id)
			else:
				errors.append("Save references missing unit definition '%s'." % unit_id)
				continue
		if saved_units.has(unit_id):
			errors.append("Save contains duplicate unit state '%s'." % unit_id)
			continue
		var cell_value: Variant = saved_unit.get("cell", [])
		if typeof(cell_value) != TYPE_ARRAY or cell_value.size() < 2:
			errors.append("Saved unit '%s' has an invalid cell." % unit_id)
			continue
		var cell := Vector2i(int(cell_value[0]), int(cell_value[1]))
		var unit = units_by_id[unit_id]
		var saved_hp := int(saved_unit.get("hp", -1))
		var saved_resource := int(saved_unit.get("resource_points", unit.resource_points))
		if not grid.is_in_bounds(cell) or grid.blocked_cells.has(cell):
			errors.append("Saved unit '%s' is outside the playable map." % unit_id)
		if saved_hp < -maxi(20, int(round(float(unit.max_hp) * 0.35))) or saved_hp > unit.max_hp + 200:
			errors.append("Saved unit '%s' HP is outside its definition bounds." % unit_id)
		if HeroClassesScript.is_fixed_non_caster(unit):
			saved_resource = 0  # pre-class save: mana silently dropped
		elif saved_resource < 0 or saved_resource > unit.max_resource_points:
			errors.append("Saved unit '%s' resource is outside its definition bounds." % unit_id)
		var saved_off_map := bool(saved_unit.get("off_map", unit.off_map))
		if saved_hp > 0 and not saved_off_map:
			if living_cells.has(cell):
				errors.append("Saved living units '%s' and '%s' share a cell." % [str(living_cells[cell]), unit_id])
			living_cells[cell] = unit_id
		var saved_script_items: Variant = saved_unit.get("script_items", unit.script_items)
		if typeof(saved_script_items) != TYPE_ARRAY:
			errors.append("Saved unit '%s' script_items must be an array." % unit_id)
			saved_script_items = []
		var saved_kind := str(saved_unit.get("kind", unit.kind))
		if saved_kind not in ["hero", "npc", "enemy"]:
			errors.append("Saved unit '%s' has an unsupported kind." % unit_id)
			saved_kind = unit.kind
		var cooldowns: Variant = saved_unit.get("cooldowns_by_ability", {})
		var statuses: Variant = saved_unit.get("statuses_by_id", {})
		var validated_cooldowns: Dictionary = {}
		if typeof(cooldowns) != TYPE_DICTIONARY or typeof(statuses) != TYPE_DICTIONARY:
			errors.append("Saved timed state for unit '%s' must be objects." % unit_id)
		else:
			for ability_id_value in cooldowns.keys():
				var cooldown_id := str(ability_id_value)
				var is_declared_ability: bool = unit.ability_ids.has(cooldown_id) or abilities_by_id.has(cooldown_id)
				var is_basic_attack: bool = unit.kind in ["hero", "enemy"] and cooldown_id in ["basic_attack", "cast_on_hit", "charm"]
				var cooldown_value: Variant = cooldowns[ability_id_value]
				var is_numeric_cooldown: bool = typeof(cooldown_value) == TYPE_INT or typeof(cooldown_value) == TYPE_FLOAT
				var cooldown_number: float = float(cooldown_value) if is_numeric_cooldown else -1.0
				if (not is_declared_ability and not is_basic_attack) or not is_numeric_cooldown or not is_finite(cooldown_number) or cooldown_number < 0.0 or cooldown_number > 2147483647.0 or not is_equal_approx(cooldown_number, roundf(cooldown_number)):
					errors.append("Saved unit '%s' has an invalid ability cooldown." % unit_id)
				else:
					validated_cooldowns[cooldown_id] = int(roundf(cooldown_number))
		var saved_order := str(saved_unit.get("script_order", ""))
		if saved_order not in ["", "guard", "hold", "move", "attack_move", "patrol", "attack", "defend", "follow", "formation"]:
			saved_order = ""
		var saved_order_cell_value: Variant = saved_unit.get("script_order_cell", [-1, -1])
		var saved_order_cell := Vector2i(-1, -1)
		if typeof(saved_order_cell_value) == TYPE_ARRAY and saved_order_cell_value.size() >= 2:
			saved_order_cell = Vector2i(clampi(int(saved_order_cell_value[0]), -1, width - 1), clampi(int(saved_order_cell_value[1]), -1, height - 1))
		saved_units[unit_id] = {"extra": saved_unit, "script_order": saved_order, "script_order_cell": saved_order_cell, "script_order_target_id": str(saved_unit.get("script_order_target_id", "")), "script_guard_range": clampi(int(saved_unit.get("script_guard_range", 0)), 0, 64), "cell": cell, "hp": saved_hp, "resource_points": saved_resource, "cooldowns_by_ability": validated_cooldowns if typeof(cooldowns) == TYPE_DICTIONARY else {}, "statuses_by_id": statuses, "dormant": bool(saved_unit.get("dormant", unit.dormant)), "alerted": bool(saved_unit.get("alerted", false)), "off_map": saved_off_map, "script_items": saved_script_items, "script_armor_bonus": maxi(0, int(saved_unit.get("script_armor_bonus", unit.script_armor_bonus))), "script_owner": int(saved_unit.get("script_owner", unit.script_owner)), "kind": saved_kind, "faction": str(saved_unit.get("faction", unit.faction))}
	# Migration: a save written before a companion/mechanic unit was added
	# to this fixture is a strict subset — missing units keep their
	# fixture state instead of invalidating the save. Unknown extra IDs
	# above still fail closed.
	if saved_units.size() > units_by_id.size():
		errors.append("Save unit roster does not match this mission's stable unit IDs.")

	var saved_party_value: Variant = data.get("party_member_ids", null)
	if typeof(saved_party_value) != TYPE_ARRAY:
		errors.append("Save party_member_ids must be an array.")
	else:
		var seen_party_ids: Dictionary = {}
		for party_id_value in saved_party_value:
			var party_id := str(party_id_value)
			if seen_party_ids.has(party_id):
				errors.append("Save contains duplicate party ID '%s'." % party_id)
			seen_party_ids[party_id] = true
			if not units_by_id.has(party_id) or units_by_id[party_id].kind != "hero":
				errors.append("Save party ID '%s' does not resolve to a hero." % party_id)
	var saved_progress: Variant = data.get("quest_progress", {})
	if typeof(saved_progress) != TYPE_DICTIONARY:
		errors.append("Saved quest_progress must be an object.")
	else:
		for quest_id_value in saved_progress.keys():
			var quest_id := str(quest_id_value)
			if not quest_states_by_id.has(quest_id):
				errors.append("Save references missing quest definition '%s'." % quest_id)
				continue
			if typeof(saved_progress[quest_id_value]) != TYPE_DICTIONARY:
				errors.append("Saved quest state '%s' must be an object." % quest_id)
				continue
			var saved_quest: Dictionary = saved_progress[quest_id_value]
			var stage_id := str(saved_quest.get("stage_id", ""))
			var definition: Dictionary = quests_by_id[quest_id]
			var known_stages: Array = definition.get("stages", [])
			if stage_id != "complete" and not known_stages.has(stage_id):
				errors.append("Save references missing stage '%s' for quest '%s'." % [stage_id, quest_id])
	var requested_terminal_state := str(data.get("terminal_state", "ongoing"))
	if not ["ongoing", "victory", "defeat"].has(requested_terminal_state):
		errors.append("Save has an unsupported mission terminal state.")
	var saved_gold: Variant = data.get("gold", 120)
	var gold_is_numeric: bool = typeof(saved_gold) == TYPE_INT or typeof(saved_gold) == TYPE_FLOAT
	if not gold_is_numeric or float(saved_gold) < 0.0 or float(saved_gold) > 1_000_000_000.0 or not is_equal_approx(float(saved_gold), roundf(float(saved_gold))):
		errors.append("Save gold balance must be a whole number from 0 to 1000000000.")
	var saved_inventory: Variant = data.get("inventory", {"owners": {}})
	if typeof(saved_inventory) != TYPE_DICTIONARY:
		errors.append("Saved inventory must be an object.")
	var candidate_item_defs: Dictionary = item_defs_by_id.duplicate()
	var saved_definitions: Variant = data.get("item_definitions", {})
	if typeof(saved_definitions) == TYPE_DICTIONARY:
		for item_id_value in saved_definitions.keys():
			var item_id := str(item_id_value)
			if candidate_item_defs.has(item_id) or typeof(saved_definitions[item_id_value]) != TYPE_DICTIONARY:
				continue
			var definition_data: Dictionary = saved_definitions[item_id_value]
			if str(definition_data.get("id", item_id)) != item_id or item_id.is_empty():
				continue
			candidate_item_defs[item_id] = ItemDefScript.from_dictionary(definition_data)
	var candidate_inventory = InventorySystemScript.new()
	candidate_inventory.configure(candidate_item_defs)
	if typeof(saved_inventory) == TYPE_DICTIONARY:
		var inventory_errors: Array[String] = candidate_inventory.restore(saved_inventory)
		errors.append_array(inventory_errors)
	if not errors.is_empty():
		return errors

	var mechanics_value: Variant = data.get("mechanics_state", null)
	if mechanics_value != null and typeof(mechanics_value) != TYPE_DICTIONARY:
		errors.append("Saved mechanics_state must be an object.")
	elif typeof(mechanics_value) == TYPE_DICTIONARY:
		if typeof(mechanics_value.get("gates", {})) != TYPE_DICTIONARY:
			errors.append("Saved mechanics gates must be an object.")
		if typeof(mechanics_value.get("waves_fired", [])) != TYPE_ARRAY:
			errors.append("Saved mechanics waves_fired must be an array.")
		if typeof(mechanics_value.get("routes", {})) != TYPE_DICTIONARY:
			errors.append("Saved mechanics routes must be an object.")
	var script_state_value: Variant = data.get("script_state", null)
	if script_state_value != null and script_machine == null:
		errors.append("Save contains script_state but this mission has no imported script.")
	elif script_machine != null and script_state_value != null:
		# Validate on a throwaway machine so a bad save mutates nothing.
		var probe = ImportedTriggerMachineScript.new(imported_script, self)
		errors.append_array(probe.restore(script_state_value))
	if not errors.is_empty():
		return errors
	var candidate_campaign = CampaignStateScript.from_dictionary(data)
	party_ids.clear()
	for party_value in data.get("party_member_ids", []):
		party_ids.append(str(party_value))
	candidate_campaign.party_member_ids = party_ids.duplicate()
	campaign = candidate_campaign
	item_defs_by_id = candidate_item_defs
	inventory = candidate_inventory
	campaign.inventory_snapshot = inventory.to_dictionary()
	# Fixture party heroes missing from an older save (companion added to
	# the mission later) join the restored party at fixture strength.
	for fixture_hero_id in mechanics_fixture_party_ids:
		if not party_ids.has(fixture_hero_id) and units_by_id.has(fixture_hero_id):
			party_ids.append(fixture_hero_id)
	candidate_campaign.party_member_ids = party_ids.duplicate()
	grid.occupied_cells.clear()
	for unit in all_units_sorted():
		if saved_units.has(unit.id):
			var snapshot: Dictionary = saved_units[unit.id]
			unit.cell = snapshot.cell
			unit.hp = int(snapshot.hp)
			unit.resource_points = int(snapshot.resource_points)
			unit.cooldowns_by_ability = snapshot.cooldowns_by_ability.duplicate(true)
			unit.statuses_by_id = snapshot.statuses_by_id.duplicate(true)
			unit.dormant = bool(snapshot.get("dormant", unit.dormant))
			unit.alerted = bool(snapshot.get("alerted", false))
			unit.off_map = bool(snapshot.get("off_map", unit.off_map))
			unit.script_items.clear()
			for item_value in snapshot.get("script_items", []):
				unit.script_items.append(int(item_value))
			unit.script_armor_bonus = int(snapshot.get("script_armor_bonus", unit.script_armor_bonus))
			unit.script_owner = int(snapshot.get("script_owner", unit.script_owner))
			unit.script_order = str(snapshot.get("script_order", ""))
			unit.script_order_cell = snapshot.get("script_order_cell", Vector2i(-1, -1))
			unit.script_order_target_id = str(snapshot.get("script_order_target_id", ""))
			unit.script_guard_range = int(snapshot.get("script_guard_range", 0))
			unit.kind = str(snapshot.get("kind", unit.kind))
			unit.faction = str(snapshot.get("faction", unit.faction))
			var extra: Dictionary = snapshot.get("extra", {})
			for attr in ["body", "reaction", "mind", "spirit"]:
				if extra.has(attr):
					unit.set_attribute(attr, int(extra[attr]))
			unit.level = clampi(int(extra.get("level", unit.level)), 1, 30)
			unit.weapon_form = str(extra.get("weapon_form", unit.weapon_form))
			if typeof(extra.get("mastery", {})) == TYPE_DICTIONARY:
				unit.mastery = extra.mastery.duplicate(true)
			unit.downed = bool(extra.get("downed", false))
			unit.downed_ticks_left = maxi(0, int(extra.get("downed_ticks_left", 0)))
			unit.charmed_by = str(extra.get("charmed_by", ""))
			unit.summoned_by = str(extra.get("summoned_by", ""))
			unit.summon_ticks_left = maxi(0, int(extra.get("summon_ticks_left", 0)))
			if typeof(extra.get("ability_ids", [])) == TYPE_ARRAY:
				for spell_value in extra.ability_ids:
					var spell_id := str(spell_value)
					if abilities_by_id.has(spell_id) and not unit.ability_ids.has(spell_id):
						unit.ability_ids.append(spell_id)
		if unit.is_alive() and not unit.off_map and not grid.place_unit(unit.id, unit.cell):
			# Migrated unit's fixture cell is taken in the save: nudge it
			# to the nearest free cell rather than dropping the unit.
			var free_cell: Vector2i = grid.find_nearest_walkable(unit.cell, 6, unit.id)
			if free_cell != Vector2i(-1, -1):
				unit.cell = free_cell
				grid.place_unit(unit.id, unit.cell)
	HeroClassesScript.sanitize_campaign_progression(campaign.hero_progression)
	HeroClassesScript.sanitize_units(units_by_id.values(), abilities_by_id)
	campaign.party_state.clear()
	for party_id in party_ids:
		var party_unit = units_by_id.get(party_id)
		if party_unit != null:
			campaign.party_state[party_id] = party_unit.to_save_dictionary()
	for quest_id in quest_states_by_id.keys():
		var quest_definition: Dictionary = quests_by_id[quest_id]
		var quest_saved: Dictionary = campaign.quest_progress.get(quest_id, {})
		quest_states_by_id[quest_id] = QuestStateScript.from_definition(quest_definition, quest_saved)
	errors.append_array(mechanics_restore(data.get("mechanics_state", null)))
	if script_machine != null:
		errors.append_array(script_machine.restore(data.get("script_state", null)))
	if not errors.is_empty():
		return errors
	terminal_state = requested_terminal_state
	return []

func _item_definitions_to_dictionary() -> Dictionary:
	var result: Dictionary = {}
	for item_id_value in item_defs_by_id.keys():
		var item_id := str(item_id_value)
		var definition = item_defs_by_id[item_id_value]
		result[item_id] = definition.to_dictionary()
	return result

static func _weight_for_terrain(kind: String) -> float:
	match kind:
		"path", "bridge":
			return 0.8
		"moss", "sand":
			return 1.15
		"swamp":
			return 1.65
		"shallow":
			return 1.3
		"water", "rock":
			return 2.0
		_:
			return 1.0
