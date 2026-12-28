extends GutTest

const AutocastScript = preload("res://simulation/autocast.gd")
const TownSystemScript = preload("res://simulation/town_system.gd")
const SpriteSlotsScript = preload("res://presentation/sprite_slots.gd")
const AlmImporterScript = preload("res://content/alm_importer.gd")
const UnitStateScript = preload("res://simulation/unit_state.gd")

func _hero(id: String, hp: int, max_hp: int, mana: int) -> Variant:
	# Autocast is casters-only now: fake casters know mend.
	return UnitStateScript.from_dictionary({"id": id, "kind": "hero", "cell": [0, 0],
		"hp": hp, "max_hp": max_hp, "resource": mana, "max_resource": 100,
		"abilities": ["mend"]})

func test_autocast_thresholds_and_reserve() -> void:
	var caster = _hero("hero_a", 100, 100, 100)
	var hurt = _hero("hero_b", 40, 100, 100)
	assert_true(AutocastScript.decide(caster, [hurt], "min", 10).is_empty(), "min waits below 35%")
	assert_false(AutocastScript.decide(caster, [hurt], "avg", 10).is_empty(), "avg heals at 40%")
	var low_mana = _hero("hero_c", 100, 100, 30)
	assert_true(AutocastScript.decide(low_mana, [hurt], "max", 10).is_empty(), "mana reserve blocks cast")

func test_town_shelves_finite_and_buyback() -> void:
	var shelf := TownSystemScript.shelf("plagat", 1337)
	assert_eq(shelf.size(), 8, "finite shelf")
	assert_eq(TownSystemScript.shelf("plagat", 1337)[0].id, shelf[0].id, "seeded shelf stable")
	assert_lt(TownSystemScript.buyback_price(shelf[0]), int(shelf[0].price), "buyback below price")
	assert_eq(TownSystemScript.MERCENARIES.size(), 6, "six mercenaries")

func test_sprite_slots_and_alm_guard() -> void:
	assert_true("dragon_ancient" in SpriteSlotsScript.SLOTS, "dragon slot present")
	assert_false(SpriteSlotsScript.has_local_sprite("dragon"), "no local sprite on this machine")
	assert_false(AlmImporterScript.inspect_bytes(PackedByteArray([1, 2, 3])).ok, "tiny file rejected")
	var bytes := PackedByteArray()
	bytes.append_array("M7R".to_ascii_buffer())
	bytes.resize(64)
	assert_true(AlmImporterScript.inspect_bytes(bytes).ok, "M7R header accepted")
