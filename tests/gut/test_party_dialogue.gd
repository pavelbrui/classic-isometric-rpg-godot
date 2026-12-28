extends GutTest

const MissionLoaderScript = preload("res://content/mission_loader.gd")
const MissionStateScript = preload("res://content/mission_state.gd")

func _mission(index: int) -> Variant:
	var loaded := MissionLoaderScript.load_fixture("res://content/fixtures/mission_%02d.json" % index)
	var mission = MissionStateScript.new()
	mission.configure(loaded.data)
	return mission

func test_party_size_scaling_two_heroes() -> void:
	var loaded := MissionLoaderScript.load_fixture("res://content/fixtures/mission_02.json")
	var base_hp := 0
	for unit in loaded.data.get("units", []):
		if str(unit.get("kind", "")) == "enemy":
			base_hp = int(unit.get("max_hp", 0))
			break
	var mission = _mission(2)
	assert_eq(mission.party_ids.size(), 2, "mission 2 has two heroes")
	for unit in mission.all_units_sorted():
		if unit.kind == "enemy":
			assert_lt(unit.max_hp, base_hp, "two-hero party scales enemy HP down")
			break

func test_dialogue_lines_queue() -> void:
	var mission = _mission(1)
	var dialogue = mission.dialogue_for_speaker("npc_tamsin")
	assert_not_null(dialogue, "tamsin dialogue exists")
	assert_eq(dialogue.lines.size(), 3, "multi-line dialogue queue")
	assert_eq(str(dialogue.lines[1].get("speaker_id", "")), "hero_lyra", "hero replies in queue")
