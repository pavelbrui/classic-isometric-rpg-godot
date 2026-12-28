extends GutTest

const RosterScript = preload("res://simulation/roster.gd")

func test_roster_by_chapter() -> void:
	assert_eq(RosterScript.heroes_for_chapter(1).size(), 2, "Lyra and Bram early")
	assert_true(RosterScript.heroes_for_chapter(3).has("hero_nyx"), "Nyx by chapter 3")
	assert_eq(RosterScript.joining_heroes(3), ["hero_nyx"], "Nyx joining scene chapter")
	assert_true(RosterScript.joining_heroes(1).is_empty(), "no joining scene at start")

func test_mission_gating_never_locks_saves_or_replays() -> void:
	var catalog := ["m1", "m2", "m3"]
	assert_true(RosterScript.mission_unlocked(0, catalog, [], "m1"), "first open")
	assert_false(RosterScript.mission_unlocked(1, catalog, [], "m1"), "second locked until first done")
	assert_true(RosterScript.mission_unlocked(1, catalog, ["m1"], "m1"), "second opens after first")
	assert_true(RosterScript.mission_unlocked(2, catalog, ["m3"], "m1"), "completed replay open")
	assert_true(RosterScript.mission_unlocked(2, catalog, [], "m3"), "selected from save stays open")

const MissionLoaderScript = preload("res://content/mission_loader.gd")
const MissionStateScript = preload("res://content/mission_state.gd")

func test_companions_join_at_chapters_7_and_11() -> void:
	assert_eq(RosterScript.joining_heroes(7), ["hero_sella"], "Sella joins in chapter 7")
	assert_eq(RosterScript.joining_heroes(11), ["hero_mira"], "Mira joins in chapter 11")
	assert_eq(RosterScript.heroes_for_chapter(6).size(), 3, "three heroes before chapter 7")
	assert_eq(RosterScript.heroes_for_chapter(7).size(), 4, "four heroes from chapter 7")
	assert_eq(RosterScript.heroes_for_chapter(11).size(), 5, "full party of five from chapter 11")
	assert_false(RosterScript.heroes_for_chapter(10).has("hero_mira"), "Mira not early")

func test_sella_is_in_missions_7_and_8_party() -> void:
	for path in ["res://content/fixtures/mission_07.json", "res://content/fixtures/mission_08.json"]:
		var loaded: Dictionary = MissionLoaderScript.load_fixture(path)
		assert_true(bool(loaded.get("ok", false)), path + " validates")
		var state = MissionStateScript.new()
		assert_eq(state.configure(loaded.data), [], path + " configures")
		assert_true(state.party_ids.has("hero_sella"), path + " party includes Sella")
		var sella = state.units_by_id["hero_sella"]
		assert_eq(sella.range_cells, 4, "Sella is the ranged companion")
		assert_true(sella.ability_ids.has("volley"), "Sella ranger technique, not magic")
		assert_false(sella.ability_ids.has("frost_shard"), "Sella knows no magic")
