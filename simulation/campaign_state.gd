class_name CampaignState
extends RefCounted

var campaign_id: String = "campaign_green_march"
var completed_mission_ids: Array[String] = []
var claimed_reward_ids: Array[String] = []
var party_member_ids: Array[String] = []
var party_state: Dictionary = {}
var quest_progress: Dictionary = {}
var inventory_snapshot: Dictionary = {"owners": {}}
var gold: int = 120

static func from_dictionary(data: Dictionary) -> CampaignState:
	var campaign := CampaignState.new()
	campaign.campaign_id = str(data.get("campaign_id", campaign.campaign_id))
	for value in data.get("completed_mission_ids", []):
		campaign.completed_mission_ids.append(str(value))
	for value in data.get("claimed_reward_ids", []):
		campaign.claimed_reward_ids.append(str(value))
	for value in data.get("party_member_ids", []):
		campaign.party_member_ids.append(str(value))
	campaign.party_state = data.get("party_state", {}).duplicate(true)
	campaign.quest_progress = data.get("quest_progress", {}).duplicate(true)
	campaign.inventory_snapshot = data.get("inventory", {"owners": {}}).duplicate(true)
	campaign.gold = clampi(int(data.get("gold", 120)), 0, 1_000_000_000)
	return campaign

func complete_mission(mission_id: String, reward_id: String = "") -> Dictionary:
	if mission_id.is_empty() or completed_mission_ids.has(mission_id):
		return {"completed_now": false, "reward_granted": false}
	completed_mission_ids.append(mission_id)
	completed_mission_ids.sort()
	var reward_granted := false
	if not reward_id.is_empty() and not claimed_reward_ids.has(reward_id):
		claimed_reward_ids.append(reward_id)
		claimed_reward_ids.sort()
		reward_granted = true
	return {"completed_now": true, "reward_granted": reward_granted, "mission_id": mission_id, "reward_id": reward_id}

func to_dictionary() -> Dictionary:
	return {
		"campaign_id": campaign_id,
		"completed_mission_ids": _sorted_copy(completed_mission_ids),
			"claimed_reward_ids": _sorted_copy(claimed_reward_ids),
			"party_member_ids": _sorted_copy(party_member_ids),
		"party_state": party_state.duplicate(true),
		"quest_progress": quest_progress.duplicate(true),
		"inventory": inventory_snapshot.duplicate(true),
		"gold": gold
	}

func _sorted_copy(values: Array[String]) -> Array[String]:
	var result := values.duplicate()
	result.sort()
	return result
