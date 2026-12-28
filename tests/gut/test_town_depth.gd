extends GutTest

const MissionLoaderScript = preload("res://content/mission_loader.gd")
const MissionStateScript = preload("res://content/mission_state.gd")
const TownSystemScript = preload("res://simulation/town_system.gd")
const TradeSystemScript = preload("res://simulation/trade_system.gd")
const CampaignTransitionScript = preload("res://simulation/campaign_transition.gd")
const CampaignStateScript = preload("res://simulation/campaign_state.gd")

func _mission_one() -> Variant:
	var loaded: Dictionary = MissionLoaderScript.load_fixture("res://content/fixtures/mission_01.json")
	var state = MissionStateScript.new()
	assert_eq(state.configure(loaded.data), [], "mission 1 configures")
	return state

func test_shelf_is_finite_and_buyable_once() -> void:
	var state = _mission_one()
	var added: int = TownSystemScript.apply_shelf(state, "plagat", 1337)
	assert_gte(added, 8, "plagat shelf has 8 gear items plus package A consumables")
	assert_eq(TownSystemScript.apply_shelf(state, "plagat", 1337), 0, "shelf does not duplicate")
	var trade = TradeSystemScript.new()
	trade.configure(state.inventory, state.campaign, state.shop_stock)
	state.campaign.gold = 100000
	var shelf_id := ""
	for stock in state.shop_stock:
		if str(stock.get("item_def_id", "")).begins_with("shelf_"):
			shelf_id = str(stock.item_def_id)
			break
	assert_false(shelf_id.is_empty(), "shelf item in stock")
	assert_true(bool(trade.buy("hero_lyra", shelf_id).get("ok", false)), "first buy works")
	assert_false(bool(trade.buy("hero_lyra", shelf_id).get("ok", true)), "finite shelf: second buy fails")

func test_reputation_discount_and_mercenary_hire() -> void:
	assert_lt(TownSystemScript.price_with_reputation(100, 100), 100, "good rep discounts")
	assert_gt(TownSystemScript.price_with_reputation(100, -50), 100, "bad rep surcharges")
	var state = _mission_one()
	state.campaign.gold = 100
	var hired: Dictionary = TownSystemScript.hire_mercenary(state.campaign, "merc_scout")
	assert_true(bool(hired.get("ok", false)), "scout hired")
	assert_eq(state.campaign.gold, 70, "wage paid")
	assert_false(bool(TownSystemScript.hire_mercenary(state.campaign, "merc_scout").get("ok", true)), "no double hire")
	assert_true(TownSystemScript.dismiss_mercenary(state.campaign, "merc_scout"), "dismiss works")

func test_heal_repair_learn_and_storage() -> void:
	var state = _mission_one()
	state.campaign.gold = 1000
	var bram = state.units_by_id["hero_bram"]
	bram.hp = bram.max_hp - 30
	var healed: Dictionary = TownSystemScript.heal_party(state)
	assert_true(bool(healed.get("ok", false)), "temple heals")
	assert_eq(bram.hp, bram.max_hp, "full HP")
	assert_eq(int(healed.get("cost", 0)), 30, "priced by missing HP")
	state.inventory.add_item("hero_bram", "item_copper_blade", "blade_town")
	state.inventory.equip("hero_bram", "blade_town")
	for i in range(10):
		state.inventory.wear_equipped("hero_bram", "weapon")
	var repaired: Dictionary = TownSystemScript.repair_all(state)
	assert_true(bool(repaired.get("ok", false)), "forge repairs")
	assert_eq(state.damage_bonus_for("hero_bram"), 4, "blade whole again")
	var learned: Dictionary = TownSystemScript.learn_spell(state, "hero_nyx", "ember_dart")
	assert_true(bool(learned.get("ok", false)), "school teaches a caster")
	assert_true(state.units_by_id["hero_nyx"].ability_ids.has("ember_dart"), "spell known")
	assert_false(bool(TownSystemScript.learn_spell(state, "hero_bram", "mend").get("ok", true)),
		"school refuses a warrior")
	assert_true(bool(TownSystemScript.storage_deposit(state, "hero_bram", "blade_town").get("ok", false)), "deposit")
	assert_eq(state.campaign.storage_items.size(), 1, "stored on campaign")
	# Storage survives a campaign transition (the inventory-owner trap).
	var loaded2: Dictionary = MissionLoaderScript.load_fixture("res://content/fixtures/mission_02.json")
	var second = MissionStateScript.new()
	second.configure(loaded2.data)
	CampaignTransitionScript.apply_payload(second, CampaignTransitionScript.build_payload(state))
	assert_eq(second.campaign.storage_items.size(), 1, "storage carried to next mission")
	assert_true(bool(TownSystemScript.storage_withdraw(second, "hero_bram", "blade_town").get("ok", false)), "withdraw after transition")

func test_hired_mercenaries_spawn_as_party() -> void:
	var loaded: Dictionary = MissionLoaderScript.load_fixture("res://content/fixtures/mission_01.json")
	var state = MissionStateScript.new()
	assert_eq(state.configure(loaded.data), [])
	state.campaign.gold = 500
	assert_true(bool(TownSystemScript.hire_mercenary(state.campaign, "merc_knight").ok))
	assert_true(bool(TownSystemScript.hire_mercenary(state.campaign, "merc_cleric").ok))
	assert_eq(TownSystemScript.spawn_mercenaries(state), 2)
	assert_true(state.party_ids.has("merc_knight"))
	assert_eq(state.units_by_id["merc_knight"].kind, "hero")
	assert_true(state.units_by_id["merc_cleric"].ability_ids.has("mend"))
	assert_eq(TownSystemScript.spawn_mercenaries(state), 0, "idempotent")

func test_town_quest_giver_flow_and_reputation() -> void:
	var state = _mission_one()
	var campaign = state.campaign
	assert_eq(TownSystemScript.quest_giver_for_town("plagat").id, "giver_abel")
	assert_eq(TownSystemScript.town_quest_state(campaign, "giver_abel"), "available")
	assert_false(bool(TownSystemScript.turn_in_town_quest(campaign, "giver_abel").ok),
		"cannot turn in before accepting")
	assert_true(bool(TownSystemScript.accept_town_quest(campaign, "giver_abel").ok))
	assert_false(bool(TownSystemScript.accept_town_quest(campaign, "giver_abel").ok),
		"no double accept")
	assert_eq(TownSystemScript.town_quest_state(campaign, "giver_abel"), "active")
	assert_false(bool(TownSystemScript.turn_in_town_quest(campaign, "giver_abel").ok),
		"objective not done yet")
	campaign.complete_mission("green_march_01", "reward_test")
	assert_eq(TownSystemScript.town_quest_state(campaign, "giver_abel"), "ready")
	var gold_before: int = campaign.gold
	var result: Dictionary = TownSystemScript.turn_in_town_quest(campaign, "giver_abel")
	assert_true(bool(result.ok))
	assert_eq(campaign.gold, gold_before + 60, "gold reward paid once")
	assert_eq(TownSystemScript.reputation(campaign, "plagat"), 15, "reputation wakes up")
	assert_false(bool(TownSystemScript.turn_in_town_quest(campaign, "giver_abel").ok),
		"no double reward")
	# Progress survives campaign snapshot/transition shape and old saves.
	var snapshot: Dictionary = state.campaign_snapshot()
	assert_eq(str(snapshot.town_quest_progress.get("giver_abel", "")), "claimed",
		"town quest progress is not eaten by mission quest_progress snapshot")
	var restored_campaign = CampaignStateScript.from_dictionary(snapshot)
	assert_eq(TownSystemScript.town_quest_state(restored_campaign, "giver_abel"), "claimed")
	var legacy = CampaignStateScript.from_dictionary({"campaign_id": "campaign_old"})
	assert_eq(TownSystemScript.town_quest_state(legacy, "giver_marta"), "available",
		"pre-quest-giver saves default to available")
