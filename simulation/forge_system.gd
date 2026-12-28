class_name ForgeSystem
extends RefCounted

const EnchantScript = preload("res://simulation/enchant.gd")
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

## Forge enchanting (package B): add one generated effect to an
## item, bounded by its MagCap budget (material x quality) minus
## what is already spent. Cost scales with the effect budget used.
func enchant_item(owner_id: String, instance_id: String, seed_value: int = 0) -> Dictionary:
	if inventory == null or campaign == null:
		return _failure("forge_unavailable")
	var item_record := _item_record(owner_id, instance_id)
	if item_record.is_empty():
		return _failure("item_missing")
	var definition = inventory.item_defs.get(str(item_record.get("item_def_id", "")))
	if definition == null or str(definition.equip_slot).is_empty():
		return _failure("not_equipment")
	var existing: Array = []
	existing.append_array(definition.enchantments)
	if typeof(item_record.get("enchantments", null)) == TYPE_ARRAY:
		existing.append_array(item_record.enchantments)
	var budget_value := EnchantScript.budget(str(definition.material), str(definition.quality))
	var remaining := budget_value - EnchantScript.spent(existing)
	if remaining < 8 or existing.size() >= 3:
		return _failure("budget_spent")
	var generated: Array = EnchantScript.generate(seed_value if seed_value != 0 else hash(instance_id), str(definition.material), str(definition.quality), str(definition.equip_slot))
	var chosen: Dictionary = {}
	for effect_value in generated:
		if int(effect_value.get("cost", 999)) <= remaining:
			chosen = effect_value
			break
	if chosen.is_empty():
		return _failure("budget_spent")
	var cost := 40 + int(round(float(chosen.cost) * 2.4))
	if int(campaign.gold) < cost:
		return _failure("not_enough_gold")
	var instance = inventory._find_instance(owner_id, instance_id)
	if instance == null:
		return _failure("item_missing")
	instance.enchantments.append(chosen.duplicate(true))
	campaign.gold = int(campaign.gold) - cost
	return {"ok": true, "owner_id": owner_id, "instance_id": instance_id,
		"effect": chosen, "cost": cost, "gold": int(campaign.gold),
		"budget": budget_value, "spent": EnchantScript.spent(existing) + int(chosen.cost)}

func _item_record(owner_id: String, instance_id: String) -> Dictionary:
	for item_value in inventory.snapshot(owner_id).get("items", []):
		var item_record: Dictionary = item_value
		if str(item_record.get("id", "")) == instance_id:
			return item_record
	return {}

func _failure(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason}
