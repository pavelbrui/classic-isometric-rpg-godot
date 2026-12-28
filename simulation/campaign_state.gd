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
var reputation: Dictionary = {}
var hired_mercenaries: Array[String] = []
var storage_items: Array[Dictionary] = []
var seen_joining_scenes: Array[String] = []
## Town quest-giver progress: giver_id -> "active"|"claimed". Kept apart
## from quest_progress, which mission snapshots overwrite per mission.
var town_quest_progress: Dictionary = {}
## Packages A/E: hero progression (trained counts, attribute and
## spell gains that must survive missions), kill contracts with
## acceptance baselines, bestiary kill totals, inn quest board.
var hero_progression: Dictionary = {}
var bestiary_kills: Dictionary = {}
var contracts: Dictionary = {}
var inn_quests: Array = []
var town_day: int = 1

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
	if typeof(data.get("town_quest_progress", null)) == TYPE_DICTIONARY:
		campaign.town_quest_progress = data.get("town_quest_progress", {}).duplicate(true)
	if typeof(data.get("hero_progression", null)) == TYPE_DICTIONARY:
		campaign.hero_progression = data.hero_progression.duplicate(true)
	if typeof(data.get("bestiary_kills", null)) == TYPE_DICTIONARY:
		campaign.bestiary_kills = data.bestiary_kills.duplicate(true)
	if typeof(data.get("contracts", null)) == TYPE_DICTIONARY:
		campaign.contracts = data.contracts.duplicate(true)
	if typeof(data.get("inn_quests", null)) == TYPE_ARRAY:
		campaign.inn_quests = data.inn_quests.duplicate(true)
	campaign.town_day = maxi(1, int(data.get("town_day", 1)))
	if typeof(data.get("reputation", null)) == TYPE_DICTIONARY:
		campaign.reputation = data.get("reputation", {}).duplicate(true)
	for value in data.get("hired_mercenaries", []):
		if not campaign.hired_mercenaries.has(str(value)):
			campaign.hired_mercenaries.append(str(value))
	for value in data.get("seen_joining_scenes", []):
		if not campaign.seen_joining_scenes.has(str(value)):
			campaign.seen_joining_scenes.append(str(value))
	for value in data.get("storage_items", []):
		if typeof(value) == TYPE_DICTIONARY:
			campaign.storage_items.append(value.duplicate(true))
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
		"gold": gold,
		"reputation": reputation.duplicate(true),
		"hired_mercenaries": _sorted_copy(hired_mercenaries),
		"storage_items": storage_items.duplicate(true),
		"seen_joining_scenes": _sorted_copy(seen_joining_scenes),
		"town_quest_progress": town_quest_progress.duplicate(true),
		"hero_progression": hero_progression.duplicate(true),
		"bestiary_kills": bestiary_kills.duplicate(true),
		"contracts": contracts.duplicate(true),
		"inn_quests": inn_quests.duplicate(true),
		"town_day": town_day
	}

func _sorted_copy(values: Array[String]) -> Array[String]:
	var result := values.duplicate()
	result.sort()
	return result
