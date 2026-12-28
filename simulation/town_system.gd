class_name TownSystem
extends RefCounted

## 3 towns, finite seeded shelves, buyback, mercenaries, services,
## reputation and shared storage (web parity). Storage lives on the
## campaign (not as an inventory owner) so campaign transitions, which
## filter inventory owners to the party, cannot eat stored items.

const ItemGeneratorScript = preload("res://simulation/item_generator.gd")
const ItemDefScript = preload("res://simulation/item_def.gd")
const UnitStateScript = preload("res://simulation/unit_state.gd")
const PackageAScript = preload("res://simulation/package_a.gd")
const HeroClassesScript = preload("res://simulation/hero_classes.gd")
const TOWNS := [
	{"id": "plagat", "tier": 1, "shelf_size": 8},
	{"id": "riverwatch", "tier": 2, "shelf_size": 10},
	{"id": "cinderward", "tier": 3, "shelf_size": 12},
]
const MERCENARIES := [
	{"id": "merc_scout", "wage": 30, "damage": 6, "max_hp": 70},
	{"id": "merc_guard", "wage": 45, "damage": 8, "max_hp": 120},
	{"id": "merc_archer", "wage": 50, "damage": 9, "max_hp": 80},
	{"id": "merc_mage", "wage": 70, "damage": 11, "max_hp": 65},
	{"id": "merc_cleric", "wage": 65, "damage": 5, "max_hp": 90},
	{"id": "merc_knight", "wage": 95, "damage": 13, "max_hp": 150},
]
## One quest giver per town. The objective is a campaign fact (a mission
## completed), so no fixture triggers are involved and old saves stay
## valid; progress lives on campaign.town_quest_progress.
const QUEST_GIVERS := [
	{"id": "giver_abel", "town_id": "plagat", "required_mission_id": "green_march_01",
		"reward_gold": 60, "reward_reputation": 15},
	{"id": "giver_marta", "town_id": "riverwatch", "required_mission_id": "riverwatch_03",
		"reward_gold": 90, "reward_reputation": 15},
	{"id": "giver_osric", "town_id": "cinderward", "required_mission_id": "cinderward_08",
		"reward_gold": 140, "reward_reputation": 20},
]
const HEAL_COST_PER_HP := 1
const REPAIR_COST_PER_POINT := 1
const LEARN_SPELL_COST := 80

static func town(town_id: String) -> Dictionary:
	for candidate in TOWNS:
		if candidate.id == town_id:
			return candidate
	return {}

static func shelf(town_id: String, seed_value: int) -> Array[Dictionary]:
	var town_data := town(town_id)
	if town_data.is_empty():
		return []
	var result: Array[Dictionary] = []
	for i in range(int(town_data.shelf_size)):
		result.append(ItemGeneratorScript.generate(seed_value + i * 997, int(town_data.tier)))
	return result

static func buyback_price(item: Dictionary) -> int:
	return maxi(1, int(round(float(item.get("price", 0)) * 0.4)))

## Register a finite shelf into a mission: generated items become real
## item definitions + shop stock with quantity 1 (buying removes them).
static func apply_shelf(state: Variant, town_id: String, seed_value: int) -> int:
	var added := 0
	var shelf_items := shelf(town_id, seed_value)
	for index in range(shelf_items.size()):
		var item: Dictionary = shelf_items[index]
		var item_id := "shelf_%s_%d_%s" % [town_id, index, str(item.id)]
		if state.item_defs_by_id.has(item_id):
			continue
		var definition_data := item.duplicate(true)
		definition_data["id"] = item_id
		definition_data["name_key"] = "item.gen.%s.name" % str(item.base)
		definition_data["stackable"] = false
		definition_data["max_stack"] = 1
		state.item_defs_by_id[item_id] = ItemDefScript.from_dictionary(definition_data)
		state.inventory.item_defs[item_id] = state.item_defs_by_id[item_id]
		state.shop_stock.append({
			"item_def_id": item_id,
			"buy_price": price_with_reputation(int(item.price), reputation(state.campaign, town_id)),
			"sell_price": buyback_price(item),
			"quantity": 1,
		})
		added += 1
	# Package A shelf: separated potions everywhere, scrolls gated
	# by town tier (chapter proxy); elixirs are never sold.
	var tier := int(town(town_id).get("tier", 1))
	for definition_data in PackageAScript.consumable_defs():
		var item_id := str(definition_data.id)
		if int(definition_data.get("price", 0)) <= 0:
			continue
		if str(definition_data.get("consumable_kind", "")) == "scroll" and int(definition_data.get("chapter", 0)) > tier * 4:
			continue
		var already := false
		for stock_value in state.shop_stock:
			if str(stock_value.get("item_def_id", "")) == item_id:
				already = true
		if already:
			continue
		if not state.item_defs_by_id.has(item_id):
			state.item_defs_by_id[item_id] = ItemDefScript.from_dictionary(definition_data)
			state.inventory.item_defs[item_id] = state.item_defs_by_id[item_id]
		state.shop_stock.append({
			"item_def_id": item_id,
			"buy_price": price_with_reputation(int(definition_data.price), reputation(state.campaign, town_id)),
			"sell_price": maxi(1, int(round(float(definition_data.price) * 0.4))),
			"quantity": 3,
		})
		added += 1
	return added

static func reputation(campaign: Variant, town_id: String) -> int:
	return int(campaign.reputation.get(town_id, 0))

static func add_reputation(campaign: Variant, town_id: String, amount: int) -> int:
	var value := clampi(reputation(campaign, town_id) + amount, -50, 100)
	campaign.reputation[town_id] = value
	return value

## Reputation discounts: +100 rep = 20% off, -50 = 10% surcharge.
static func price_with_reputation(price: int, rep: int) -> int:
	var factor := 1.0 - float(clampi(rep, -50, 100)) * 0.002
	return maxi(1, int(round(float(price) * factor)))

static func mercenary(merc_id: String) -> Dictionary:
	for candidate in MERCENARIES:
		if candidate.id == merc_id:
			return candidate
	return {}

static func hire_mercenary(campaign: Variant, merc_id: String) -> Dictionary:
	var merc := mercenary(merc_id)
	if merc.is_empty():
		return {"ok": false, "reason": "unknown_mercenary"}
	if campaign.hired_mercenaries.has(merc_id):
		return {"ok": false, "reason": "already_hired"}
	if int(campaign.gold) < int(merc.wage):
		return {"ok": false, "reason": "not_enough_gold"}
	campaign.gold = int(campaign.gold) - int(merc.wage)
	campaign.hired_mercenaries.append(merc_id)
	return {"ok": true, "merc_id": merc_id, "wage": int(merc.wage), "gold": int(campaign.gold)}

static func dismiss_mercenary(campaign: Variant, merc_id: String) -> bool:
	if not campaign.hired_mercenaries.has(merc_id):
		return false
	campaign.hired_mercenaries.erase(merc_id)
	return true

## Spawn hired mercenaries as party members next to the heroes.
## Idempotent: already-spawned mercenaries are skipped. They join
## party_ids, so party AI, selection, enemy targeting and saves treat
## them like heroes.
static func spawn_mercenaries(state: Variant) -> int:
	var spawned := 0
	var anchor := Vector2i(2, 2)
	for hero_id in state.party_ids:
		var hero = state.units_by_id.get(str(hero_id))
		if hero != null and hero.is_alive():
			anchor = hero.cell
			break
	for merc_id_value in state.campaign.hired_mercenaries:
		var merc_id := str(merc_id_value)
		if state.units_by_id.has(merc_id):
			continue
		var merc := mercenary(merc_id)
		if merc.is_empty():
			continue
		var cell: Vector2i = state.grid.find_nearest_walkable(anchor + Vector2i(spawned + 1, 1), 6, merc_id)
		if cell == Vector2i(-1, -1):
			continue
		var abilities: Array = []
		var range_cells := 1
		var max_resource := 0
		match merc_id:
			"merc_archer", "merc_scout":
				range_cells = 4
			"merc_mage":
				abilities = ["spark", "frost_shard"]
				max_resource = 60
				range_cells = 5
			"merc_cleric":
				abilities = ["mend", "blessing"]
				max_resource = 60
				range_cells = 4
		var unit = UnitStateScript.from_dictionary({
			"id": merc_id, "name": merc_id, "name_key": "merc." + merc_id + ".name",
			"kind": "hero", "faction": "party", "cell": [cell.x, cell.y],
			"max_hp": int(merc.max_hp), "damage": int(merc.damage),
			"range": range_cells, "abilities": abilities,
			"max_resource": max_resource, "resource": max_resource,
			"form": "knight" if merc_id == "merc_knight" else "caster" if merc_id in ["merc_mage", "merc_cleric"] else "",
		})
		HeroClassesScript.sanitize_unit(unit, state.abilities_by_id)
		state.units_by_id[merc_id] = unit
		state.grid.place_unit(merc_id, cell)
		if not state.party_ids.has(merc_id):
			state.party_ids.append(merc_id)
		spawned += 1
	return spawned

## Temple service: full heal + mana for the living party, priced by HP.
static func heal_party(state: Variant) -> Dictionary:
	var missing := 0
	for hero_id in state.party_ids:
		var hero = state.units_by_id.get(str(hero_id))
		if hero != null and hero.is_alive():
			missing += hero.max_hp - hero.hp
	var cost := missing * HEAL_COST_PER_HP
	if missing <= 0:
		return {"ok": false, "reason": "nothing_to_heal", "cost": 0}
	if int(state.campaign.gold) < cost:
		return {"ok": false, "reason": "not_enough_gold", "cost": cost}
	state.campaign.gold = int(state.campaign.gold) - cost
	for hero_id in state.party_ids:
		var hero = state.units_by_id.get(str(hero_id))
		if hero != null and hero.is_alive():
			hero.hp = hero.max_hp
			hero.resource_points = hero.max_resource_points
	return {"ok": true, "healed": missing, "cost": cost, "gold": int(state.campaign.gold)}

## Forge service: repair every party item, priced by missing durability.
static func repair_all(state: Variant) -> Dictionary:
	var missing := 0
	var targets: Array = []
	for hero_id in state.party_ids:
		for item_value in state.inventory.snapshot(str(hero_id)).get("items", []):
			var definition = state.item_defs_by_id.get(str(item_value.get("item_def_id", "")))
			if definition == null or int(definition.durability_max) <= 0:
				continue
			var durability := int(item_value.get("durability", -1))
			if durability >= 0 and durability < int(definition.durability_max):
				missing += int(definition.durability_max) - durability
				targets.append([str(hero_id), str(item_value.get("id", ""))])
	var cost := missing * REPAIR_COST_PER_POINT
	if missing <= 0:
		return {"ok": false, "reason": "nothing_to_repair", "cost": 0}
	if int(state.campaign.gold) < cost:
		return {"ok": false, "reason": "not_enough_gold", "cost": cost}
	state.campaign.gold = int(state.campaign.gold) - cost
	for target in targets:
		state.inventory.repair(str(target[0]), str(target[1]))
	return {"ok": true, "repaired_points": missing, "items": targets.size(), "cost": cost, "gold": int(state.campaign.gold)}

## Magic school: learn a catalog spell for a hero.
static func learn_spell(state: Variant, hero_id: String, spell_id: String) -> Dictionary:
	var hero = state.units_by_id.get(hero_id)
	if hero == null or hero.kind != "hero" or not state.abilities_by_id.has(spell_id):
		return {"ok": false, "reason": "unknown_spell"}
	if not HeroClassesScript.can_learn_spell(hero, spell_id):
		return {"ok": false, "reason": "not_a_caster"}
	if hero.ability_ids.has(spell_id):
		return {"ok": false, "reason": "already_known"}
	if int(state.campaign.gold) < LEARN_SPELL_COST:
		return {"ok": false, "reason": "not_enough_gold", "cost": LEARN_SPELL_COST}
	state.campaign.gold = int(state.campaign.gold) - LEARN_SPELL_COST
	hero.ability_ids.append(spell_id)
	var progression: Dictionary = state.progression_record(hero_id)
	if not progression.learned_spells.has(spell_id):
		progression.learned_spells.append(spell_id)
	return {"ok": true, "hero_id": hero_id, "spell_id": spell_id, "cost": LEARN_SPELL_COST, "gold": int(state.campaign.gold)}

## Attribute training (package A): exponential price, level/chapter
## cap; gains persist in campaign hero progression. Elixirs bypass
## the cap (they are not training).
static func train_attribute(state: Variant, hero_id: String, attr: String, chapter: int = 1) -> Dictionary:
	var hero = state.units_by_id.get(hero_id)
	if hero == null or hero.kind != "hero" or attr not in PackageAScript.ATTRIBUTES:
		return {"ok": false, "reason": "unknown_hero"}
	var progression: Dictionary = state.progression_record(hero_id)
	var value := int(hero.attribute(attr))
	var cap := PackageAScript.training_cap(int(hero.level), chapter)
	if value >= cap:
		return {"ok": false, "reason": "at_cap", "value": value, "cap": cap}
	var trained := int(progression.trained.get(attr, 0))
	var cost := PackageAScript.training_cost(value, trained)
	if int(state.campaign.gold) < cost:
		return {"ok": false, "reason": "not_enough_gold", "cost": cost}
	state.campaign.gold = int(state.campaign.gold) - cost
	hero.set_attribute(attr, value + 1)
	progression.trained[attr] = trained + 1
	progression.attr_gain[attr] = int(progression.attr_gain.get(attr, 0)) + 1
	return {"ok": true, "hero_id": hero_id, "attr": attr, "value": value + 1, "cap": cap,
		"cost": cost, "gold": int(state.campaign.gold)}

## Kill contracts (package A): baseline kills freeze at acceptance,
## so earlier kills never count; one claim, gold reward.
static func contract_state(campaign: Variant, contract_id: String) -> String:
	var record: Dictionary = campaign.contracts.get(contract_id, {})
	if record.is_empty():
		return "available"
	if bool(record.get("claimed", false)):
		return "claimed"
	return "ready" if PackageAScript.contract_complete(record, campaign.bestiary_kills) else "active"

static func accept_contract(campaign: Variant, contract_id: String) -> Dictionary:
	var row := PackageAScript.contract(contract_id)
	if row.is_empty() or contract_state(campaign, contract_id) != "available":
		return {"ok": false, "reason": "not_available"}
	campaign.contracts[contract_id] = {"id": contract_id,
		"baseline_kills": int(campaign.bestiary_kills.get(str(row.form), 0)), "claimed": false}
	return {"ok": true, "contract_id": contract_id, "target": int(row.target)}

static func claim_contract(campaign: Variant, contract_id: String) -> Dictionary:
	if contract_state(campaign, contract_id) != "ready":
		return {"ok": false, "reason": "not_ready"}
	var row := PackageAScript.contract(contract_id)
	campaign.contracts[contract_id]["claimed"] = true
	campaign.gold = int(campaign.gold) + int(row.gold)
	return {"ok": true, "contract_id": contract_id, "reward_gold": int(row.gold), "gold": int(campaign.gold)}

## Shared storage on the campaign: deposit/withdraw whole item records.
static func storage_deposit(state: Variant, owner_id: String, instance_id: String) -> Dictionary:
	var record: Dictionary = {}
	for item_value in state.inventory.snapshot(owner_id).get("items", []):
		if str(item_value.get("id", "")) == instance_id:
			record = item_value.duplicate(true)
	if record.is_empty():
		return {"ok": false, "reason": "item_missing"}
	if not state.inventory.remove_item(owner_id, instance_id, int(record.get("quantity", 1))):
		return {"ok": false, "reason": "item_missing"}
	state.campaign.storage_items.append(record)
	return {"ok": true, "instance_id": instance_id, "stored": state.campaign.storage_items.size()}

static func storage_withdraw(state: Variant, owner_id: String, instance_id: String) -> Dictionary:
	for index in range(state.campaign.storage_items.size()):
		var record: Dictionary = state.campaign.storage_items[index]
		if str(record.get("id", "")) != instance_id:
			continue
		var added: Dictionary = state.inventory.add_item(owner_id, str(record.get("item_def_id", "")), instance_id, int(record.get("quantity", 1)))
		if not bool(added.get("ok", false)):
			return {"ok": false, "reason": str(added.get("reason", "inventory_full"))}
		var restored = state.inventory._find_instance(owner_id, instance_id)
		if restored != null:
			restored.upgrade_level = clampi(int(record.get("upgrade_level", 0)), 0, 3)
			restored.durability = int(record.get("durability", -1))
			if typeof(record.get("enchantments", [])) == TYPE_ARRAY:
				restored.enchantments = record.get("enchantments", []).duplicate(true)
		state.campaign.storage_items.remove_at(index)
		return {"ok": true, "instance_id": instance_id, "stored": state.campaign.storage_items.size()}
	return {"ok": false, "reason": "item_missing"}


static func quest_giver(giver_id: String) -> Dictionary:
	for candidate in QUEST_GIVERS:
		if candidate.id == giver_id:
			return candidate
	return {}

static func quest_giver_for_town(town_id: String) -> Dictionary:
	for candidate in QUEST_GIVERS:
		if candidate.town_id == town_id:
			return candidate
	return {}

## available -> active -> ready (objective done) -> claimed.
static func town_quest_state(campaign: Variant, giver_id: String) -> String:
	var giver := quest_giver(giver_id)
	if giver.is_empty():
		return "unknown"
	var progress := str(campaign.town_quest_progress.get(giver_id, ""))
	if progress == "claimed":
		return "claimed"
	if progress != "active":
		return "available"
	if campaign.completed_mission_ids.has(str(giver.required_mission_id)):
		return "ready"
	return "active"

static func accept_town_quest(campaign: Variant, giver_id: String) -> Dictionary:
	if town_quest_state(campaign, giver_id) != "available":
		return {"ok": false, "reason": "not_available"}
	campaign.town_quest_progress[giver_id] = "active"
	return {"ok": true, "giver_id": giver_id,
		"state": town_quest_state(campaign, giver_id)}

static func turn_in_town_quest(campaign: Variant, giver_id: String) -> Dictionary:
	var giver := quest_giver(giver_id)
	if giver.is_empty() or town_quest_state(campaign, giver_id) != "ready":
		return {"ok": false, "reason": "not_ready"}
	campaign.town_quest_progress[giver_id] = "claimed"
	campaign.gold = int(campaign.gold) + int(giver.reward_gold)
	var rep := add_reputation(campaign, str(giver.town_id), int(giver.reward_reputation))
	return {"ok": true, "giver_id": giver_id, "reward_gold": int(giver.reward_gold),
		"reward_reputation": int(giver.reward_reputation), "reputation": rep,
		"gold": int(campaign.gold)}

## --- Inn quest board (package E) -----------------------------------
## campaign.inn_quests holds accepted/finished quests; the daily
## board itself is deterministic from town+chapter+day, so it needs
## no storage. Max 2 active, deadlines fail quests, reward choice
## gold / reputation+half gold / special item.
const PackageEScript = preload("res://simulation/package_e.gd")

static func inn_board(campaign: Variant, town_id: String, chapter: int) -> Array[Dictionary]:
	var board: Array[Dictionary] = []
	for offer in PackageEScript.inn_board(town_id, chapter, int(campaign.town_day)):
		var taken := false
		for record_value in campaign.inn_quests:
			if str(record_value.get("id", "")) == str(offer.id):
				taken = true
		if not taken:
			board.append(offer)
	return board

static func inn_active_count(campaign: Variant) -> int:
	var count := 0
	for record_value in campaign.inn_quests:
		if str(record_value.get("state", "")) == "active":
			count += 1
	return count

static func accept_inn_quest(campaign: Variant, town_id: String, chapter: int, quest_id: String) -> Dictionary:
	if inn_active_count(campaign) >= 2:
		return {"ok": false, "reason": "inn_full"}
	for offer in inn_board(campaign, town_id, chapter):
		if str(offer.id) != quest_id:
			continue
		var record := offer.duplicate(true)
		record["state"] = "active"
		record["accepted_day"] = int(campaign.town_day)
		if str(record.type) == "nest":
			record["baseline_kills"] = int(campaign.bestiary_kills.get(str(record.form), 0))
		campaign.inn_quests.append(record)
		return {"ok": true, "quest": record.duplicate(true)}
	return {"ok": false, "reason": "not_available"}

static func inn_quest_ready(campaign: Variant, record: Dictionary) -> bool:
	if str(record.get("state", "")) != "active":
		return false
	match str(record.get("type", "")):
		"nest":
			return int(campaign.bestiary_kills.get(str(record.get("form", "")), 0)) \
				- int(record.get("baseline_kills", 0)) >= int(record.get("target", 0))
		"delivery", "lost":
			# Completed by surviving the next mission (flag set on victory).
			return bool(record.get("objective_done", false))
		_:
			return bool(record.get("objective_done", false))

## Mark active inn objectives done after a mission victory; nest
## quests complete by kills instead. Returns completed quest ids.
static func inn_objectives_on_victory(campaign: Variant) -> Array[String]:
	var done: Array[String] = []
	for record_value in campaign.inn_quests:
		if str(record_value.get("state", "")) == "active" and str(record_value.get("type", "")) != "nest":
			record_value["objective_done"] = true
			done.append(str(record_value.get("id", "")))
	return done

static func abandon_inn_quest(campaign: Variant, quest_id: String) -> Dictionary:
	for record_value in campaign.inn_quests:
		if str(record_value.get("id", "")) == quest_id and str(record_value.get("state", "")) == "active":
			record_value["state"] = "abandoned"
			add_reputation(campaign, str(record_value.get("town_id", "")), -1)
			return {"ok": true, "quest_id": quest_id}
	return {"ok": false, "reason": "not_active"}

## Advance the town clock; overdue active quests fail with a
## reputation hit (escort/caravan failures hurt more).
static func advance_town_day(campaign: Variant, days: int = 1) -> Dictionary:
	campaign.town_day = int(campaign.town_day) + maxi(1, days)
	var failed: Array[String] = []
	for record_value in campaign.inn_quests:
		if str(record_value.get("state", "")) == "active" \
				and int(campaign.town_day) > int(record_value.get("deadline_day", 0)):
			record_value["state"] = "failed"
			var penalty := -4 if str(record_value.get("type", "")) in ["escort", "caravan"] else -3
			add_reputation(campaign, str(record_value.get("town_id", "")), penalty)
			failed.append(str(record_value.get("id", "")))
	return {"ok": true, "day": int(campaign.town_day), "failed": failed}

## Turn in a ready quest. choice: gold | reputation | item.
## Item reward grants a unique/set piece the party does not own yet
## (procedural fallback handled by caller when all are owned).
static func turn_in_inn_quest(state: Variant, quest_id: String, choice: String = "gold", owner_id: String = "") -> Dictionary:
	var campaign = state.campaign
	for record_value in campaign.inn_quests:
		if str(record_value.get("id", "")) != quest_id:
			continue
		if not inn_quest_ready(campaign, record_value):
			return {"ok": false, "reason": "not_ready"}
		record_value["state"] = "claimed"
		var town_id := str(record_value.get("town_id", ""))
		var gold := int(record_value.get("gold", 0))
		var result := {"ok": true, "quest_id": quest_id, "choice": choice}
		match choice:
			"reputation":
				campaign.gold = int(campaign.gold) + gold / 2
				result["reward_gold"] = gold / 2
				result["reputation"] = add_reputation(campaign, town_id, 12)
			"item":
				var granted := grant_special_item(state, owner_id)
				if granted.is_empty():
					campaign.gold = int(campaign.gold) + gold
					result["reward_gold"] = gold
				else:
					result["item_def_id"] = granted
				result["reputation"] = add_reputation(campaign, town_id, 6)
			_:
				campaign.gold = int(campaign.gold) + gold
				result["reward_gold"] = gold
				result["reputation"] = add_reputation(campaign, town_id, 6)
		result["gold"] = int(campaign.gold)
		return result
	return {"ok": false, "reason": "unknown_quest"}

## Grant the first unique/set piece no party member owns. Returns
## the item def id, or "" when everything is already owned.
static func grant_special_item(state: Variant, owner_id: String) -> String:
	var owner := owner_id
	if owner.is_empty() and not state.party_ids.is_empty():
		owner = str(state.party_ids[0])
	if owner.is_empty():
		return ""
	var owned: Dictionary = {}
	for hero_id in state.party_ids:
		for item_value in state.inventory.snapshot(str(hero_id)).get("items", []):
			owned[str(item_value.get("item_def_id", ""))] = true
	for definition_data in PackageEScript.special_item_defs():
		var item_id := str(definition_data.id)
		if owned.has(item_id):
			continue
		if not state.item_defs_by_id.has(item_id):
			state.item_defs_by_id[item_id] = ItemDefScript.from_dictionary(definition_data)
			state.inventory.item_defs[item_id] = state.item_defs_by_id[item_id]
		var added: Dictionary = state.inventory.add_item(owner, item_id, "special_" + item_id, 1)
		if bool(added.get("ok", false)):
			return item_id
	return ""
