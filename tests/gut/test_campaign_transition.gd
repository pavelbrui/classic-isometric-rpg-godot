extends GutTest

const MissionLoaderScript = preload("res://content/mission_loader.gd")
const MissionStateScript = preload("res://content/mission_state.gd")
const ForgeSystemScript = preload("res://simulation/forge_system.gd")
const CampaignTransitionScript = preload("res://simulation/campaign_transition.gd")

func test_next_mission_carries_forged_armor_gold_rewards_and_valid_items() -> void:
	var first_loaded: Dictionary = MissionLoaderScript.load_fixture("res://content/fixtures/mission_01.json")
	var first = MissionStateScript.new()
	assert_eq(first.configure(first_loaded.data), [], "source mission configures")
	var armor: Dictionary = first.inventory.add_item("hero_bram", "item_iron_armor", "forged_armor")
	assert_true(bool(armor.get("ok", false)), "armor is acquired before transition")
	assert_true(first.inventory.equip("hero_bram", "forged_armor"), "acquired armor is equipped")
	first.campaign.gold = 120
	var forge := ForgeSystemScript.new()
	forge.configure(first.inventory, first.campaign)
	assert_true(bool(forge.upgrade_armor("hero_bram", "forged_armor").get("ok", false)), "armor is upgraded in town")
	first.campaign.complete_mission(first.id, first.reward_id)
	first.campaign.quest_progress["quest_green_march"] = {"stage_id": "complete", "complete": true}

	var second_loaded: Dictionary = MissionLoaderScript.load_fixture("res://content/fixtures/mission_02.json")
	var second = MissionStateScript.new()
	assert_eq(second.configure(second_loaded.data), [], "item-less next mission configures fresh")
	var transition_errors: Array[String] = CampaignTransitionScript.apply_payload(second, CampaignTransitionScript.build_payload(first))
	assert_eq(transition_errors, [], "valid transition carries without errors")
	assert_eq(second.campaign.gold, 95, "campaign gold carries after forge spending")
	assert_true(second.campaign.completed_mission_ids.has("green_march_01"), "completed mission progress carries")
	assert_true(second.campaign.claimed_reward_ids.has("reward_green_march"), "claimed reward carries")
	assert_eq(_upgrade_level(second, "hero_bram", "forged_armor"), 1, "armor upgrade level carries into item-less mission")
	assert_eq(second.armor_bonus_for("hero_bram"), 5, "carried equipped armor remains effective")
	assert_eq(second.quest_states_by_id["quest_last_lantern"].stage_id, "find_renn", "new mission objectives remain fresh")
	assert_eq(second.units_by_id["hero_lyra"].cell, Vector2i(3, 8), "new mission map uses fresh hero spawn")

func test_carried_definitions_and_inventory_survive_restart_and_unknown_items_are_skipped() -> void:
	var first_loaded: Dictionary = MissionLoaderScript.load_fixture("res://content/fixtures/mission_01.json")
	var first = MissionStateScript.new()
	first.configure(first_loaded.data)
	first.inventory.add_item("hero_bram", "item_iron_armor", "persistent_armor")
	first.inventory.equip("hero_bram", "persistent_armor")
	var payload := CampaignTransitionScript.build_payload(first)
	payload.campaign.inventory.owners.hero_bram.items.append({"id": "bad", "item_def_id": "removed_from_content", "quantity": 1})
	payload.campaign.inventory.owners.unknown_hero = {"items": [{"id": "bad2", "item_def_id": "item_iron_armor", "quantity": 1}], "equipped": {}}

	var second_loaded: Dictionary = MissionLoaderScript.load_fixture("res://content/fixtures/mission_02.json")
	var second = MissionStateScript.new()
	second.configure(second_loaded.data)
	CampaignTransitionScript.apply_payload(second, payload)
	var save_payload: Dictionary = second.to_save_dictionary()
	assert_true(save_payload.has("item_definitions") and save_payload.item_definitions.has("item_iron_armor"), "save persists carried item definitions")

	var restarted = MissionStateScript.new()
	restarted.configure(second_loaded.data)
	var restore_errors: Array[String] = restarted.restore_save_dictionary(save_payload)
	assert_eq(restore_errors, [], "restart restores a carried item-less mission save")
	assert_eq(_upgrade_level(restarted, "hero_bram", "persistent_armor"), 0, "unupgraded armor remains valid after restart")
	assert_true(restarted.inventory.snapshot("hero_bram").equipped.get("armor", "") == "persistent_armor", "equipped slot persists after restart")
	assert_false(restarted.inventory.snapshot("hero_bram").items.any(func(item): return str(item.get("id", "")) == "bad"), "unsupported item definition is omitted safely")

func _upgrade_level(state: Variant, owner_id: String, instance_id: String) -> int:
	for item in state.inventory.snapshot(owner_id).get("items", []):
		if str(item.get("id", "")) == instance_id:
			return int(item.get("upgrade_level", 0))
	return -1
