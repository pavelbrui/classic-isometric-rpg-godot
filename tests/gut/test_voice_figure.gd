extends GutTest

const AudioDirectorScript = preload("res://presentation/audio_director.gd")
const OriginalActorScript = preload("res://presentation/original_actor.gd")
const EquipmentFigureScript = preload("res://presentation/equipment_figure.gd")
const MissionLoaderScript = preload("res://content/mission_loader.gd")
const MissionStateScript = preload("res://content/mission_state.gd")

func test_voice_slots_and_cooldowns() -> void:
	assert_eq(AudioDirectorScript.voice_slot("hero_lyra", "move"), "voice_lyra_move")
	assert_eq(AudioDirectorScript.voice_short_name("merc_1"), "1")
	var director = AudioDirectorScript.new()
	add_child_autofree(director)
	await get_tree().process_frame
	assert_true(director.play_voice("hero_lyra", "move", "On my way.", 100000), "first line sounds")
	assert_eq(str(director.last_voice.get("via", "")), "procedural", "no local file -> procedural")
	assert_false(director.play_voice("hero_bram", "attack", "", 100400), "global gap suppresses")
	assert_false(director.play_voice("hero_lyra", "move", "", 102000), "per-event cooldown suppresses")
	assert_true(director.play_voice("hero_lyra", "move", "", 104000), "after cooldown sounds again")
	assert_false(director.play_voice("hero_lyra", "bogus", "", 200000), "unknown event rejected")
	director.set_enabled(false)
	assert_false(director.play_voice("hero_lyra", "join", "", 300000), "disabled sound stays silent")

func test_voice_procedural_streams_differ_by_hero() -> void:
	var director = AudioDirectorScript.new()
	add_child_autofree(director)
	await get_tree().process_frame
	var lyra: AudioStreamWAV = director._voice_stream_for("hero_lyra", "attack")
	var bram: AudioStreamWAV = director._voice_stream_for("hero_bram", "attack")
	assert_gt(lyra.data.size(), 4000, "voice has samples")
	assert_ne(lyra.data, bram.data, "pitch differs per hero")

func test_equipment_figure_snapshot_and_actor() -> void:
	var loader = MissionLoaderScript.new()
	var loaded: Dictionary = loader.load_fixture("res://content/fixtures/mission_01.json")
	assert_true(bool(loaded.get("ok", false)), "fixture loads")
	var state = MissionStateScript.new()
	assert_eq(state.configure(loaded.get("data", {})), [], "mission configures")
	var figure: Dictionary = state.equipment_figure("hero_lyra")
	assert_true(figure is Dictionary, "figure snapshot is a dictionary")
	var actor = OriginalActorScript.new()
	add_child_autofree(actor)
	actor.configure({"id": "hero_bram", "kind": "hero", "form": ""})
	assert_false(actor.equipment_known, "signature look before equipment known")
	actor.set_equipment({
		"weapon": {"material": "steel", "form": "mace", "enchanted": true},
		"armor": {"material": "mithril", "form": "armor", "enchanted": false},
		"shield": {"material": "iron", "form": "shield"},
		"helm": {"material": "silver", "form": "helm"},
		"boots": {"material": "leather", "form": "boots"},
		"charm": {"material": "crystal", "form": "charm"},
	})
	assert_true(actor.equipment_known, "equipment known after set")
	assert_eq(actor._gear_form("weapon"), "mace", "weapon form kept")
	assert_eq(actor._gear_color("armor", Color.BLACK), OriginalActorScript.MATERIAL_COLORS["mithril"], "material color")
	var doll = EquipmentFigureScript.new()
	add_child_autofree(doll)
	doll.set_figure("hero_bram", actor.equipment)
	assert_eq(doll.hero_id, "hero_bram", "doll hero set")
	assert_eq(doll._form("weapon"), "mace", "doll weapon form")
