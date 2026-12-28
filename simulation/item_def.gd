class_name ItemDef
extends RefCounted

var id: String = ""
var name_key: String = ""
var stackable: bool = false
var max_stack: int = 1
var equip_slot: String = ""
var armor_bonus: int = 0
var damage_bonus: int = 0
var heal_amount: int = 0
var mana_amount: int = 0
var weight: float = 0.0
var durability_max: int = 0
## Generator identity kept on the definition (was dropped before
## packages A/B/E): material/quality/affix/base/form drive the
## figure, MagCap budget, weapon class and set/unique rules.
var material: String = ""
var quality: String = ""
var affix: String = ""
var base: String = ""
var form: String = ""
var weapon_class: String = ""
var price: int = 0
var chapter: int = 0
## Enchantment effects: [{kind, power, element, spell}] (package B).
var enchantments: Array = []
var unique_id: String = ""
var set_id: String = ""
## Consumables (package A): potion|elixir|scroll + timed status.
var consumable_kind: String = ""
var status_id: String = ""
var status_ticks: int = 0
var status_magnitude: int = 0
var cures: String = ""
var elixir_attr: String = ""
var scroll_spell: String = ""
var scroll_power: float = 1.0

static func from_dictionary(data: Dictionary) -> ItemDef:
	var item := ItemDef.new()
	item.id = str(data.get("id", ""))
	item.name_key = str(data.get("name_key", ""))
	item.stackable = bool(data.get("stackable", false))
	item.max_stack = maxi(1, int(data.get("max_stack", 1)))
	item.equip_slot = str(data.get("equip_slot", ""))
	item.armor_bonus = maxi(0, int(data.get("armor_bonus", 0)))
	item.damage_bonus = maxi(0, int(data.get("damage_bonus", 0)))
	item.heal_amount = maxi(0, int(data.get("heal_amount", 0)))
	item.mana_amount = maxi(0, int(data.get("mana_amount", 0)))
	item.weight = maxf(0.0, float(data.get("weight", 0.0)))
	item.durability_max = maxi(0, int(data.get("durability_max", 0)))
	item.material = str(data.get("material", ""))
	item.quality = str(data.get("quality", ""))
	item.affix = str(data.get("affix", ""))
	item.base = str(data.get("base", ""))
	item.form = str(data.get("form", item.base))
	item.weapon_class = str(data.get("weapon_class", ""))
	item.price = maxi(0, int(data.get("price", 0)))
	item.chapter = maxi(0, int(data.get("chapter", 0)))
	if typeof(data.get("enchantments", null)) == TYPE_ARRAY:
		item.enchantments = data.enchantments.duplicate(true)
	item.unique_id = str(data.get("unique_id", ""))
	item.set_id = str(data.get("set_id", ""))
	item.consumable_kind = str(data.get("consumable_kind", ""))
	item.status_id = str(data.get("status_id", ""))
	item.status_ticks = maxi(0, int(data.get("status_ticks", 0)))
	item.status_magnitude = int(data.get("status_magnitude", 0))
	item.cures = str(data.get("cures", ""))
	item.elixir_attr = str(data.get("elixir_attr", ""))
	item.scroll_spell = str(data.get("scroll_spell", ""))
	item.scroll_power = clampf(float(data.get("scroll_power", 1.0)), 0.5, 3.0)
	return item

func is_consumable() -> bool:
	return heal_amount > 0 or mana_amount > 0 or consumable_kind in ["potion", "elixir", "scroll"]

func to_dictionary() -> Dictionary:
	var data := {"id": id, "name_key": name_key, "stackable": stackable,
		"max_stack": max_stack, "equip_slot": equip_slot,
		"armor_bonus": armor_bonus, "damage_bonus": damage_bonus,
		"heal_amount": heal_amount, "mana_amount": mana_amount,
		"weight": weight, "durability_max": durability_max}
	if not material.is_empty(): data["material"] = material
	if not quality.is_empty(): data["quality"] = quality
	if not affix.is_empty(): data["affix"] = affix
	if not base.is_empty(): data["base"] = base
	if not form.is_empty(): data["form"] = form
	if not weapon_class.is_empty(): data["weapon_class"] = weapon_class
	if price > 0: data["price"] = price
	if chapter > 0: data["chapter"] = chapter
	if not enchantments.is_empty(): data["enchantments"] = enchantments.duplicate(true)
	if not unique_id.is_empty(): data["unique_id"] = unique_id
	if not set_id.is_empty(): data["set_id"] = set_id
	if not consumable_kind.is_empty(): data["consumable_kind"] = consumable_kind
	if not status_id.is_empty():
		data["status_id"] = status_id
		data["status_ticks"] = status_ticks
		data["status_magnitude"] = status_magnitude
	if not cures.is_empty(): data["cures"] = cures
	if not elixir_attr.is_empty(): data["elixir_attr"] = elixir_attr
	if not scroll_spell.is_empty():
		data["scroll_spell"] = scroll_spell
		data["scroll_power"] = scroll_power
	return data
