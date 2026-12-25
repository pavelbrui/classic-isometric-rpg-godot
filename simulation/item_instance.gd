class_name ItemInstance
extends RefCounted

var id: String = ""
var item_def_id: String = ""
var quantity: int = 1

static func from_dictionary(data: Dictionary) -> ItemInstance:
	var instance := ItemInstance.new()
	instance.id = str(data.get("id", ""))
	instance.item_def_id = str(data.get("item_def_id", ""))
	instance.quantity = maxi(1, int(data.get("quantity", 1)))
	return instance

func to_dictionary() -> Dictionary:
	return {"id": id, "item_def_id": item_def_id, "quantity": quantity}
