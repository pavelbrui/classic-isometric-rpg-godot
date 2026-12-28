class_name TradeSystem
extends RefCounted

const MAX_GOLD := 1_000_000_000

var inventory: Variant
var campaign: Variant
var stock_by_definition: Dictionary = {}
var next_instance_index: int = 1

func configure(inventory_value: Variant, campaign_value: Variant, stock: Array) -> void:
	inventory = inventory_value
	campaign = campaign_value
	stock_by_definition.clear()
	for stock_value in stock:
		if typeof(stock_value) != TYPE_DICTIONARY:
			continue
		var record: Dictionary = stock_value
		var definition_id := str(record.get("item_def_id", ""))
		if definition_id.is_empty():
			continue
		stock_by_definition[definition_id] = {
				"buy_price": maxi(0, int(record.get("buy_price", 0))),
				"sell_price": maxi(0, int(record.get("sell_price", 0))),
				"quantity": int(record.get("quantity", -1))
			}

func buy(owner_id: String, item_def_id: String) -> Dictionary:
	if inventory == null or campaign == null:
		return _failure("trade_unavailable")
	if not stock_by_definition.has(item_def_id) or not inventory.item_defs.has(item_def_id):
		return _failure("item_unavailable")
	if int(stock_by_definition[item_def_id].get("quantity", -1)) == 0:
		return _failure("item_unavailable")
	var price := int(stock_by_definition[item_def_id].buy_price)
	if price <= 0:
		return _failure("item_unavailable")
	if int(campaign.gold) < price:
		return _failure("not_enough_gold")
	var instance_id := _next_instance_id(item_def_id)
	var added: Dictionary = inventory.add_item(owner_id, item_def_id, instance_id, 1)
	if not bool(added.get("ok", false)):
		return _failure("inventory_full")
	campaign.gold = int(campaign.gold) - price
	if int(stock_by_definition[item_def_id].get("quantity", -1)) > 0:
		stock_by_definition[item_def_id]["quantity"] = int(stock_by_definition[item_def_id]["quantity"]) - 1
	return {"ok": true, "item_def_id": item_def_id, "instance_id": instance_id, "price": price, "gold": int(campaign.gold)}

func buy_and_equip(owner_id: String, item_def_id: String) -> Dictionary:
	if inventory == null or campaign == null or not inventory.item_defs.has(item_def_id):
		return _failure("item_unavailable")
	var definition = inventory.item_defs[item_def_id]
	if str(definition.equip_slot).is_empty():
		return _failure("not_equippable")
	var result := buy(owner_id, item_def_id)
	if not bool(result.get("ok", false)):
		return result
	var instance_id := str(result.get("instance_id", ""))
	if not inventory.equip(owner_id, instance_id):
		inventory.remove_item(owner_id, instance_id)
		campaign.gold = int(campaign.gold) + int(result.get("price", 0))
		return _failure("equip_failed")
	result["equipped"] = true
	return result

func sell(owner_id: String, instance_id: String) -> Dictionary:
	if inventory == null or campaign == null:
		return _failure("trade_unavailable")
	var instance: Dictionary = {}
	for item_value in inventory.snapshot(owner_id).get("items", []):
		if str(item_value.get("id", "")) == instance_id:
			instance = item_value
			break
	if instance.is_empty():
		return _failure("item_missing")
	var item_def_id := str(instance.get("item_def_id", ""))
	var definition = inventory.item_defs.get(item_def_id)
	if definition != null and (not str(definition.unique_id).is_empty() or not str(definition.set_id).is_empty()):
		return _failure("item_unavailable")  # uniques/sets are never sold (package E)
	if not stock_by_definition.has(item_def_id):
		return _failure("item_unavailable")
	var price := int(stock_by_definition[item_def_id].sell_price)
	if price <= 0:
		return _failure("item_unavailable")
	if int(campaign.gold) > MAX_GOLD - price:
		return _failure("gold_limit")
	if not inventory.remove_item(owner_id, instance_id, int(instance.get("quantity", 1))):
		return _failure("item_missing")
	campaign.gold = int(campaign.gold) + price
	return {"ok": true, "item_def_id": item_def_id, "instance_id": instance_id, "price": price, "gold": int(campaign.gold)}

func _next_instance_id(item_def_id: String) -> String:
	var candidate := "shop_%s_%06d" % [item_def_id, next_instance_index]
	while _instance_exists(candidate):
		next_instance_index += 1
		candidate = "shop_%s_%06d" % [item_def_id, next_instance_index]
	next_instance_index += 1
	return candidate

func _instance_exists(instance_id: String) -> bool:
	for owner_id_value in inventory.instances_by_owner.keys():
		for instance in inventory.instances_by_owner[owner_id_value]:
			if str(instance.id) == instance_id:
				return true
	return false

func _failure(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason}
