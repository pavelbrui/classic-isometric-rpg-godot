extends GutTest

const MissionLoaderScript = preload("res://content/mission_loader.gd")
const MissionStateScript = preload("res://content/mission_state.gd")
const ForgeSystemScript = preload("res://simulation/forge_system.gd")
const CampaignTransitionScript = preload("res://simulation/campaign_transition.gd")
const SaveServiceScript = preload("res://persistence/save_service.gd")

const SAVE_PREFIX := "user://campaign_progression_e2e_"
const ACTIVE_PATH := "user://campaign_progression_e2e_active.cfg"

func test_real_main_scene_next_reload_persists_and_cold_boot_restores_mission() -> void:
	var root := get_tree().root
	root.set_meta("mission_save_path_prefix_override", SAVE_PREFIX)
	root.set_meta("active_mission_path_override", ACTIVE_PATH)
	root.set_meta("selected_mission_id", "green_march_01")
	root.set_meta("summary_start_fresh", true)
	root.set_meta("mission_switch_reset", true)

	var first_loaded: Dictionary = MissionLoaderScript.load_fixture("res://content/fixtures/mission_01.json")
	var first = MissionStateScript.new()
	assert_eq(first.configure(first_loaded.data), [], "source fixture configures for the real-scene transition")
	var armor: Dictionary = first.inventory.add_item("hero_bram", "item_iron_armor", "e2e_armor")
	assert_true(bool(armor.get("ok", false)), "source scene payload contains acquired armor")
	assert_true(first.inventory.equip("hero_bram", "e2e_armor"), "source scene payload equips armor")
	first.campaign.gold = 120
	var forge := ForgeSystemScript.new()
	forge.configure(first.inventory, first.campaign)
	assert_true(bool(forge.upgrade_armor("hero_bram", "e2e_armor").get("ok", false)), "source scene payload contains upgraded armor")
	first.campaign.complete_mission(first.id, first.reward_id)
	first.campaign.quest_progress["quest_green_march"] = {"stage_id": "complete", "complete": true}
	var transition_payload := CampaignTransitionScript.build_payload(first)

	var scene := load("res://scenes/main.tscn") as PackedScene
	assert_not_null(scene, "the actual app main scene is loadable")
	if scene == null:
		_cleanup(root)
		return
	var main := scene.instantiate()
	root.add_child(main)
	get_tree().set_current_scene(main)
	await get_tree().process_frame
	assert_eq(main.get("selected_mission_id"), "green_march_01", "the real app starts on mission one")
	assert_eq(CampaignTransitionScript.apply_payload(main.get("mission_state"), transition_payload), [], "the real app receives the forged campaign state before Next")
	root.set_meta("active_mission_path_override", "user://campaign_progression_missing_directory/active.cfg")
	assert_false(main.call("_save_transition_state", "last_lantern_02", transition_payload), "transition fails if the active mission selection cannot be saved")
	root.set_meta("active_mission_path_override", ACTIVE_PATH)
	main.call("_on_mission_summary_action", "next")
	await get_tree().process_frame
	await get_tree().process_frame

	var next_main: Node = root.get_node_or_null("Main")
	assert_not_null(next_main, "Next action reloads the actual Main scene")
	if next_main == null:
		_cleanup(root)
		return
	assert_eq(next_main.get("selected_mission_id"), "last_lantern_02", "Next reload opens mission two")
	assert_eq(next_main.get("mission_state").campaign.gold, 95, "Next reload carries campaign gold")
	assert_eq(_upgrade_level(next_main.get("mission_state"), "hero_bram", "e2e_armor"), 1, "Next reload carries the upgraded armor")
	assert_eq(next_main.get("mission_state").inventory.snapshot("hero_bram").equipped.get("armor", ""), "e2e_armor", "Next reload carries equipment")
	assert_true(FileAccess.file_exists(SAVE_PREFIX + "last_lantern_02.json"), "Next action leaves a durable mission-two save")

	# A retry is also a true scene reload and must not fall back to mission one.
	var previous_scene_id := next_main.get_instance_id()
	next_main.call("_on_mission_summary_action", "retry")
	await get_tree().process_frame
	await get_tree().process_frame
	var retry_main: Node = root.get_node_or_null("Main")
	assert_not_null(retry_main, "Retry reloads the actual Main scene")
	if retry_main != null:
		assert_ne(retry_main.get_instance_id(), previous_scene_id, "Retry creates a fresh scene")
		assert_eq(retry_main.get("selected_mission_id"), "last_lantern_02", "Retry keeps the deliberate mission selection")
		assert_eq(retry_main.get("mission_state").campaign.gold, 95, "Retry preserves campaign gold")
		assert_eq(_upgrade_level(retry_main.get("mission_state"), "hero_bram", "e2e_armor"), 1, "Retry preserves the armor upgrade")
		assert_eq(retry_main.get("mission_state").inventory.snapshot("hero_bram").equipped.get("armor", ""), "e2e_armor", "Retry preserves equipped armor")

	# Simulate a cold app boot: no root metadata, but the durable active mission remains.
	root.remove_meta("selected_mission_id")
	root.remove_meta("summary_start_fresh")
	root.remove_meta("mission_switch_reset")
	root.remove_meta("campaign_transition")
	if retry_main != null:
		retry_main.queue_free()
	await get_tree().process_frame
	var cold_main := scene.instantiate()
	root.add_child(cold_main)
	get_tree().set_current_scene(cold_main)
	await get_tree().process_frame
	assert_eq(cold_main.get("selected_mission_id"), "last_lantern_02", "cold boot restores the durably active mission")
	assert_eq(cold_main.get("mission_state").campaign.gold, 95, "cold boot restores the durable campaign state")
	assert_eq(_upgrade_level(cold_main.get("mission_state"), "hero_bram", "e2e_armor"), 1, "cold boot restores the armor upgrade")
	assert_eq(cold_main.get("mission_state").inventory.snapshot("hero_bram").equipped.get("armor", ""), "e2e_armor", "cold boot restores equipped armor")

	cold_main.queue_free()
	await get_tree().process_frame
	_cleanup(root)

func _cleanup(root: Node) -> void:
	for path in [ACTIVE_PATH, SAVE_PREFIX + "green_march_01.json", SAVE_PREFIX + "last_lantern_02.json"]:
		for suffix in ["", ".bak", ".tmp"]:
			var full_path: String = path + suffix
			if FileAccess.file_exists(full_path):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(full_path))
	for key in ["mission_save_path_prefix_override", "active_mission_path_override", "selected_mission_id", "summary_start_fresh", "mission_switch_reset", "campaign_transition"]:
		if root.has_meta(key):
			root.remove_meta(key)

func _upgrade_level(state: Variant, owner_id: String, instance_id: String) -> int:
	for item in state.inventory.snapshot(owner_id).get("items", []):
		if str(item.get("id", "")) == instance_id:
			return int(item.get("upgrade_level", 0))
	return -1
