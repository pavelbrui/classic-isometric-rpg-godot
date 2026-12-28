class_name EffectDef
extends RefCounted

var id: String = ""
var damage: int = 0
var heal: int = 0
var status_id: String = ""
var status_duration_ticks: int = 0
var boss_status_duration_ticks: int = 0
var status_magnitude: int = 0

static func from_dictionary(data: Dictionary) -> EffectDef:
	var effect := EffectDef.new()
	effect.id = str(data.get("id", ""))
	effect.damage = maxi(0, int(data.get("damage", 0)))
	effect.heal = maxi(0, int(data.get("heal", 0)))
	effect.status_id = str(data.get("status_id", ""))
	effect.status_duration_ticks = maxi(0, int(data.get("status_duration_ticks", 0)))
	effect.boss_status_duration_ticks = maxi(0, int(data.get("boss_status_duration_ticks", 0)))
	effect.status_magnitude = maxi(0, int(data.get("status_magnitude", 0)))
	return effect
