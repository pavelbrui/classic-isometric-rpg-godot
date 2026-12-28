class_name InventorySystem
extends RefCounted

signal inventory_changed(owner_id: String, snapshot: Dictionary, event: Dictionary)

const ItemInstanceScript = preload("res://simulation/item_instance.gd")

var item_defs: Dictionary = {}
var instances_by_owner: Dictionary = {}
var equipped_by_owner: Dictionary = {}

func configure(definitions: Dictionary, starting_records: Array = []) -> Array[String]:
	item_defs = definitions.duplicate()
	instances_by_owner.clear()
	equipped_by_owner.clear()
	var errors: Array[String] = []
	for record_value in starting_records:
		if typeof(record_value) != TYPE_DICTIONARY:
			errors.append("Starting inventory record must be an object.")
			continue
		var record: Dictionary = record_value
		var owner_id := str(record.get("owner_id", ""))
		var result := add_item(owner_id, str(record.get("item_def_id", "")), str(record.get("instance_id", "")), int(record.get("quantity", 1)), false)
		if not bool(result.get("ok", false)):
			errors.append(str(result.get("reason", "Invalid starting item.")))
		elif bool(record.get("equip", false)) and not equip(owner_id, str(record.get("instance_id", ""))):
			errors.append("Could not equip starting item '%s'." % str(record.get("instance_id", "")))
	return errors

func add_item(owner_id: String, item_def_id: String, instance_id: String, quantity: int = 1, emit_event: bool = true) -> Dictionary:
	if owner_id.is_empty() or instance_id.is_empty():
		return {"ok": false, "reason": "Owner and instance IDs are required."}
	if not item_defs.has(item_def_id):
		return {"ok": false, "reason": "Unknown item definition '%s'." % item_def_id}
	var definition = item_defs[item_def_id]
	if quantity < 1 or quantity > definition.max_stack or (not definition.stackable and quantity != 1):
		return {"ok": false, "reason": "Quantity exceeds the item stack rules."}
	for owner_value in instances_by_owner.values():
		for existing in owner_value:
			if existing.id == instance_id:
				return {"ok": false, "reason": "Duplicate item instance ID '%s'." % instance_id}
	var instance = ItemInstanceScript.new()
	instance.id = instance_id
	instance.item_def_id = item_def_id
	instance.quantity = quantity
	instance.durability = int(definition.durability_max) if int(definition.durability_max) > 0 else -1
	if not instances_by_owner.has(owner_id):
		instances_by_owner[owner_id] = []
	instances_by_owner[owner_id].append(instance)
	instances_by_owner[owner_id].sort_custom(func(a, b): return a.id < b.id)
	if emit_event:
		_emit_changed(owner_id, {"type": "item_added", "instance_id": instance_id, "item_def_id": item_def_id, "quantity": quantity})
	return {"ok": true, "instance_id": instance_id}

func remove_item(owner_id: String, instance_id: String, quantity: int = 1) -> bool:
	var items: Array = instances_by_owner.get(owner_id, [])
	for index in range(items.size()):
		var instance = items[index]
		if instance.id != instance_id:
			continue
		if quantity < 1 or quantity > instance.quantity:
			return false
		if quantity < instance.quantity:
			instance.quantity -= quantity
		else:
			for slot_value in equipped_by_owner.get(owner_id, {}).keys():
				if str(equipped_by_owner[owner_id][slot_value]) == instance_id:
					equipped_by_owner[owner_id].erase(slot_value)
			items.remove_at(index)
			instances_by_owner[owner_id] = items
		_emit_changed(owner_id, {"type": "item_removed", "instance_id": instance_id, "quantity": quantity})
		return true
	return false

func equip(owner_id: String, instance_id: String) -> bool:
	var instance = _find_instance(owner_id, instance_id)
	if instance == null or not item_defs.has(instance.item_def_id):
		return false
	var slot := str(item_defs[instance.item_def_id].equip_slot)
	if slot.is_empty():
		return false
	if not equipped_by_owner.has(owner_id):
		equipped_by_owner[owner_id] = {}
	var previous := str(equipped_by_owner[owner_id].get(slot, ""))
	equipped_by_owner[owner_id][slot] = instance_id
	_emit_changed(owner_id, {"type": "item_equipped", "instance_id": instance_id, "slot": slot, "replaced_instance_id": previous})
	return true

func upgrade_armor(owner_id: String, instance_id: String, max_level: int = 3) -> Dictionary:
	var instance = _find_instance(owner_id, instance_id)
	if instance == null or not item_defs.has(instance.item_def_id):
		return {"ok": false, "reason": "item_missing"}
	var definition = item_defs[instance.item_def_id]
	if str(definition.equip_slot) != "armor":
		return {"ok": false, "reason": "not_armor"}
	if instance.upgrade_level >= max_level:
		return {"ok": false, "reason": "max_level"}
	instance.upgrade_level += 1
	_emit_changed(owner_id, {"type": "armor_upgraded", "instance_id": instance_id, "upgrade_level": instance.upgrade_level})
	return {"ok": true, "upgrade_level": instance.upgrade_level}

## Wear the item equipped in `slot`; returns true when it just broke.
func wear_equipped(owner_id: String, slot: String, amount: int = 1) -> bool:
	var instance_id := str(equipped_by_owner.get(owner_id, {}).get(slot, ""))
	var instance = _find_instance(owner_id, instance_id)
	if instance == null or instance.durability <= 0 or amount < 1:
		return false
	instance.durability = maxi(0, instance.durability - amount)
	var broke: bool = instance.durability == 0
	_emit_changed(owner_id, {"type": "item_worn", "instance_id": instance_id, "slot": slot, "durability": instance.durability, "broke": broke})
	return broke

func repair(owner_id: String, instance_id: String) -> bool:
	var instance = _find_instance(owner_id, instance_id)
	if instance == null or not item_defs.has(instance.item_def_id):
		return false
	var durability_max := int(item_defs[instance.item_def_id].durability_max)
	if durability_max <= 0 or instance.durability >= durability_max:
		return false
	instance.durability = durability_max
	_emit_changed(owner_id, {"type": "item_repaired", "instance_id": instance_id, "durability": durability_max})
	return true

func unequip(owner_id: String, slot: String) -> bool:
	if slot.is_empty() or not equipped_by_owner.has(owner_id) or not equipped_by_owner[owner_id].has(slot):
		return false
	var instance_id := str(equipped_by_owner[owner_id][slot])
	equipped_by_owner[owner_id].erase(slot)
	_emit_changed(owner_id, {"type": "item_unequipped", "instance_id": instance_id, "slot": slot})
	return true

func snapshot(owner_id: String) -> Dictionary:
	var item_values: Array[Dictionary] = []
	for instance in instances_by_owner.get(owner_id, []):
		item_values.append(instance.to_dictionary())
	var equipped: Dictionary = equipped_by_owner.get(owner_id, {}).duplicate(true)
	return {"owner_id": owner_id, "items": item_values, "equipped": equipped}

func to_dictionary() -> Dictionary:
	var owners: Array = instances_by_owner.keys()
	owners.sort()
	var data := {"owners": {}}
	for owner_value in owners:
		var owner_id := str(owner_value)
		data.owners[owner_id] = snapshot(owner_id)
	return data

func restore(data: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	instances_by_owner.clear()
	equipped_by_owner.clear()
	var owners: Dictionary = data.get("owners", {})
	for owner_value in owners.keys():
		var owner_id := str(owner_value)
		var owner_data: Dictionary = owners[owner_value]
		for item_value in owner_data.get("items", []):
			var item_data: Dictionary = item_value
			var result := add_item(owner_id, str(item_data.get("item_def_id", "")), str(item_data.get("id", "")), int(item_data.get("quantity", 1)), false)
			if not bool(result.get("ok", false)):
				errors.append(str(result.get("reason", "Invalid saved inventory item.")))
				continue
			var upgrade_level := int(item_data.get("upgrade_level", 0))
			var item_instance = _find_instance(owner_id, str(item_data.get("id", "")))
			if upgrade_level < 0 or upgrade_level > 3 or (upgrade_level > 0 and str(item_defs[item_instance.item_def_id].equip_slot) != "armor"):
				errors.append("Saved item '%s' has an invalid armor upgrade level." % str(item_data.get("id", "")))
			else:
				item_instance.upgrade_level = upgrade_level
			var durability := int(item_data.get("durability", -1))
			var durability_max := int(item_defs[item_instance.item_def_id].durability_max)
			if durability < -1 or (durability_max > 0 and durability > durability_max) or (durability_max == 0 and durability > 0):
				errors.append("Saved item '%s' has invalid durability." % str(item_data.get("id", "")))
			elif durability >= 0:
				item_instance.durability = durability
			if typeof(item_data.get("enchantments", null)) == TYPE_ARRAY:
				item_instance.enchantments = item_data.enchantments.duplicate(true)
		for slot_value in owner_data.get("equipped", {}).keys():
			var instance_id := str(owner_data.equipped[slot_value])
			if not equip(owner_id, instance_id):
				errors.append("Saved equipment '%s' is invalid for owner '%s'." % [instance_id, owner_id])
	return errors

func _find_instance(owner_id: String, instance_id: String) -> Variant:
	for instance in instances_by_owner.get(owner_id, []):
		if instance.id == instance_id:
			return instance
	return null

func _emit_changed(owner_id: String, event: Dictionary) -> void:
	inventory_changed.emit(owner_id, snapshot(owner_id), event)
