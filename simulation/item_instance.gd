class_name ItemInstance
extends RefCounted

var id: String = ""
var item_def_id: String = ""
var quantity: int = 1
var upgrade_level: int = 0

static func from_dictionary(data: Dictionary) -> ItemInstance:
	var instance := ItemInstance.new()
	instance.id = str(data.get("id", ""))
	instance.item_def_id = str(data.get("item_def_id", ""))
	instance.quantity = maxi(1, int(data.get("quantity", 1)))
	instance.upgrade_level = clampi(int(data.get("upgrade_level", 0)), 0, 3)
	return instance

func to_dictionary() -> Dictionary:
	var data := {"id": id, "item_def_id": item_def_id, "quantity": quantity}
	if upgrade_level > 0:
		data["upgrade_level"] = upgrade_level
	return data
