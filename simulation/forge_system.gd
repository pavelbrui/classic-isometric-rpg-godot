class_name ForgeSystem
extends RefCounted

const MAX_UPGRADE_LEVEL := 3
const BASE_UPGRADE_COST := 25
const MAX_GOLD := 1_000_000_000

var inventory: Variant
var campaign: Variant

func configure(inventory_value: Variant, campaign_value: Variant) -> void:
	inventory = inventory_value
	campaign = campaign_value

static func upgrade_cost(current_level: int) -> int:
	if current_level < 0 or current_level >= MAX_UPGRADE_LEVEL:
		return 0
	return BASE_UPGRADE_COST * (current_level + 1)

func upgrade_armor(owner_id: String, instance_id: String) -> Dictionary:
	if inventory == null or campaign == null:
		return _failure("forge_unavailable")
	var item_record := _item_record(owner_id, instance_id)
	if item_record.is_empty():
		return _failure("item_missing")
	var item_def_id := str(item_record.get("item_def_id", ""))
	var definition = inventory.item_defs.get(item_def_id)
	if definition == null or str(definition.equip_slot) != "armor":
		return _failure("not_armor")
	var current_level := int(item_record.get("upgrade_level", 0))
	if current_level >= MAX_UPGRADE_LEVEL:
		return _failure("max_level")
	var cost := upgrade_cost(current_level)
	if int(campaign.gold) < cost:
		return _failure("not_enough_gold")
	if int(campaign.gold) > MAX_GOLD:
		return _failure("gold_limit")
	var result: Dictionary = inventory.upgrade_armor(owner_id, instance_id, MAX_UPGRADE_LEVEL)
	if not bool(result.get("ok", false)):
		return _failure(str(result.get("reason", "forge_unavailable")))
	campaign.gold = int(campaign.gold) - cost
	return {"ok": true, "owner_id": owner_id, "instance_id": instance_id, "item_def_id": item_def_id, "upgrade_level": int(result.upgrade_level), "cost": cost, "gold": int(campaign.gold)}

func _item_record(owner_id: String, instance_id: String) -> Dictionary:
	for item_value in inventory.snapshot(owner_id).get("items", []):
		var item_record: Dictionary = item_value
		if str(item_record.get("id", "")) == instance_id:
			return item_record
	return {}

func _failure(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason}
