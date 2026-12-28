extends GutTest

const AudioDirectorScript = preload("res://presentation/audio_director.gd")
const OriginalActorScript = preload("res://presentation/original_actor.gd")

func test_music_zones() -> void:
	assert_eq(AudioDirectorScript.zone_for(true, false), "town", "town zone")
	assert_eq(AudioDirectorScript.zone_for(false, false), "mission", "mission zone")
	assert_eq(AudioDirectorScript.zone_for(true, true), "boss", "boss overrides")

func test_procedural_streams_generated() -> void:
	var director = AudioDirectorScript.new()
	add_child_autofree(director)
	await get_tree().process_frame
	for slot in ["attack", "cast", "heal", "death", "order"]:
		var stream: AudioStream = director._stream_for(slot)
		assert_true(stream is AudioStreamWAV, slot + " generated")
		assert_gt((stream as AudioStreamWAV).data.size(), 1000, slot + " has samples")
	var music: AudioStream = director._stream_for("music_town")
	assert_eq((music as AudioStreamWAV).loop_mode, AudioStreamWAV.LOOP_FORWARD, "music loops")

func test_enemy_forms_configure() -> void:
	for form in ["dragon_fire", "dragon_frost", "spider", "ghost", "bat", "turtle", "goblin_shaman"]:
		var actor = OriginalActorScript.new()
		add_child_autofree(actor)
		actor.configure({"id": "enemy_" + form, "kind": "enemy", "form": form})
		assert_eq(actor.unit_form, form, form + " form kept")
