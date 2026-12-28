class_name CampaignTransition
extends RefCounted

const ItemDefScript = preload("res://simulation/item_def.gd")
const InventorySystemScript = preload("res://simulation/inventory_system.gd")
const CampaignStateScript = preload("res://simulation/campaign_state.gd")
const HeroClassesScript = preload("res://simulation/hero_classes.gd")

static func build_payload(state: Variant) -> Dictionary:
	var definitions: Dictionary = {}
	for item_id_value in state.item_defs_by_id.keys():
		var item_id := str(item_id_value)
		var definition = state.item_defs_by_id[item_id_value]
		definitions[item_id] = definition.to_dictionary()
	return {
		"campaign": state.campaign_snapshot(),
		"item_definitions": definitions
	}

static func apply_payload(state: Variant, payload: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	var raw_campaign: Variant = payload.get("campaign", {})
	if typeof(raw_campaign) != TYPE_DICTIONARY:
		return ["Campaign transition payload is invalid."]
	var incoming: Dictionary = raw_campaign
	var target_party: Array[String] = state.party_ids.duplicate()
	var merged_campaign = CampaignStateScript.from_dictionary(incoming)
	merged_campaign.party_member_ids = target_party.duplicate()
	HeroClassesScript.sanitize_campaign_progression(merged_campaign.hero_progression)
	state.campaign = merged_campaign

	var merged_defs: Dictionary = state.item_defs_by_id.duplicate()
	var raw_defs: Variant = payload.get("item_definitions", {})
	if typeof(raw_defs) == TYPE_DICTIONARY:
		for item_id_value in raw_defs.keys():
			var item_id := str(item_id_value)
			if merged_defs.has(item_id):
				continue
			if typeof(raw_defs[item_id_value]) != TYPE_DICTIONARY:
				continue
			var definition_data: Dictionary = raw_defs[item_id_value]
			if str(definition_data.get("id", item_id)) != item_id or item_id.is_empty():
				continue
			merged_defs[item_id] = ItemDefScript.from_dictionary(definition_data)
	state.item_defs_by_id = merged_defs

	var candidate = InventorySystemScript.new()
	candidate.configure(merged_defs)
	var filtered := _filter_inventory(incoming.get("inventory", {}), merged_defs, target_party)
	var restore_errors: Array[String] = candidate.restore(filtered)
	# A malformed/unsupported item must not abort a mission transition. It is omitted,
	# while the campaign, gold, rewards, and valid items remain usable.
	if not restore_errors.is_empty():
		errors.append_array(restore_errors)
	state.inventory = candidate
	state.campaign.inventory_snapshot = candidate.to_dictionary()
	return errors

static func _filter_inventory(raw_inventory: Variant, definitions: Dictionary, target_party: Array[String]) -> Dictionary:
	var result := {"owners": {}}
	if typeof(raw_inventory) != TYPE_DICTIONARY:
		return result
	var owners: Variant = raw_inventory.get("owners", {})
	if typeof(owners) != TYPE_DICTIONARY:
		return result
	var seen_instances: Dictionary = {}
	for owner_value in owners.keys():
		var owner_id := str(owner_value)
		if not target_party.has(owner_id) or typeof(owners[owner_value]) != TYPE_DICTIONARY:
			continue
		var owner_data: Dictionary = owners[owner_value]
		var items: Array = []
		for item_value in owner_data.get("items", []):
			if typeof(item_value) != TYPE_DICTIONARY:
				continue
			var item: Dictionary = item_value
			var item_id := str(item.get("id", ""))
			var def_id := str(item.get("item_def_id", ""))
			if item_id.is_empty() or seen_instances.has(item_id) or not definitions.has(def_id):
				continue
			var definition = definitions[def_id]
			var quantity := int(item.get("quantity", 1))
			if quantity < 1 or quantity > int(definition.max_stack) or (not definition.stackable and quantity != 1):
				continue
			var upgrade_level := int(item.get("upgrade_level", 0))
			if upgrade_level < 0 or upgrade_level > 3 or (upgrade_level > 0 and str(definition.equip_slot) != "armor"):
				continue
			var clean := {"id": item_id, "item_def_id": def_id, "quantity": quantity}
			if upgrade_level > 0:
				clean["upgrade_level"] = upgrade_level
			var durability := int(item.get("durability", -1))
			if durability >= 0 and durability <= int(definition.durability_max):
				clean["durability"] = durability
			if typeof(item.get("enchantments", null)) == TYPE_ARRAY:
				clean["enchantments"] = item.enchantments.duplicate(true)
			items.append(clean)
			seen_instances[item_id] = true
		var equipped: Dictionary = {}
		for slot_value in owner_data.get("equipped", {}).keys():
			var slot := str(slot_value)
			var instance_id := str(owner_data.equipped[slot_value])
			for item_record in items:
				if str(item_record.id) != instance_id:
					continue
				var definition = definitions[str(item_record.item_def_id)]
				if str(definition.equip_slot) == slot:
					equipped[slot] = instance_id
				break
		if not items.is_empty() or not equipped.is_empty():
			result.owners[owner_id] = {"owner_id": owner_id, "items": items, "equipped": equipped}
	return result
