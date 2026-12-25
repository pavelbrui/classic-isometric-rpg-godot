class_name ItemDef
extends RefCounted

var id: String = ""
var name_key: String = ""
var stackable: bool = false
var max_stack: int = 1
var equip_slot: String = ""
var armor_bonus: int = 0

static func from_dictionary(data: Dictionary) -> ItemDef:
	var item := ItemDef.new()
	item.id = str(data.get("id", ""))
	item.name_key = str(data.get("name_key", ""))
	item.stackable = bool(data.get("stackable", false))
	item.max_stack = maxi(1, int(data.get("max_stack", 1)))
	item.equip_slot = str(data.get("equip_slot", ""))
	item.armor_bonus = maxi(0, int(data.get("armor_bonus", 0)))
	return item
