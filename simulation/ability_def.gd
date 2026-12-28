class_name AbilityDef
extends RefCounted

var id: String = ""
var display_name: String = ""
var effect_id: String = ""
var range_cells: int = 1
var resource_cost: int = 0
var cooldown_ticks: int = 0
var aoe_radius: int = 0
var chain_radius_cells: float = 0.0
var chain_damage_percent: int = 0
var requires_line_of_sight: bool = true
var target_mode: String = "enemy_unit"
var school: String = ""
var tier: int = 1
var ultimate: bool = false

static func from_dictionary(data: Dictionary) -> AbilityDef:
	var ability := AbilityDef.new()
	ability.id = str(data.get("id", ""))
	ability.display_name = str(data.get("name", ability.id))
	ability.effect_id = str(data.get("effect_id", ""))
	ability.range_cells = int(data.get("range", 1))
	ability.resource_cost = int(data.get("resource_cost", 0))
	ability.cooldown_ticks = int(data.get("cooldown_ticks", 0))
	ability.aoe_radius = int(data.get("aoe_radius", 0))
	ability.chain_radius_cells = maxf(0.0, float(data.get("chain_radius_cells", 0.0)))
	ability.chain_damage_percent = clampi(int(data.get("chain_damage_percent", 0)), 0, 100)
	ability.requires_line_of_sight = bool(data.get("requires_line_of_sight", true))
	ability.target_mode = str(data.get("target_mode", "enemy_unit"))
	ability.school = str(data.get("school", ""))
	ability.tier = clampi(int(data.get("tier", 1)), 1, 5)
	ability.ultimate = bool(data.get("ultimate", false))
	return ability
