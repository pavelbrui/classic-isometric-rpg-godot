extends GutTest

const MissionLoaderScript = preload("res://content/mission_loader.gd")
const MissionStateScript = preload("res://content/mission_state.gd")
const ItemDefScript = preload("res://simulation/item_def.gd")
const InventorySystemScript = preload("res://simulation/inventory_system.gd")
const CampaignStateScript = preload("res://simulation/campaign_state.gd")
const ForgeSystemScript = preload("res://simulation/forge_system.gd")
const PrivateUI = preload("res://presentation/private_local_original_ui.gd")

func test_armor_upgrade_changes_combat_bonus_and_round_trips_in_saves() -> void:
	var loaded: Dictionary = MissionLoaderScript.load_fixture("res://content/fixtures/mission_01.json")
	assert_true(bool(loaded.get("ok", false)), "fixture loads for the forge integration test")
	var state = MissionStateScript.new()
	var errors: Array[String] = state.configure(loaded.data)
	assert_eq(errors.size(), 0, "mission state configures without errors")

	var armor_def = ItemDefScript.new()
	armor_def.id = "test_forged_armor"
	armor_def.name_key = "item.iron_armor.name"
	armor_def.equip_slot = "armor"
	armor_def.armor_bonus = 3
	state.item_defs_by_id[armor_def.id] = armor_def
	state.inventory.item_defs[armor_def.id] = armor_def
	var added: Dictionary = state.inventory.add_item("hero_bram", armor_def.id, "test_armor_instance")
	assert_true(bool(added.get("ok", false)), "test armor is added to the hero inventory")
	assert_true(state.inventory.equip("hero_bram", "test_armor_instance"), "test armor equips")
	assert_eq(state.armor_bonus_for("hero_bram"), 4, "equipped base armor adds to existing charm protection")

	state.campaign.gold = 120
	var forge = ForgeSystemScript.new()
	forge.configure(state.inventory, state.campaign)
	var upgraded: Dictionary = forge.upgrade_armor("hero_bram", "test_armor_instance")
	assert_true(bool(upgraded.get("ok", false)), "forge accepts equipped armor")
	assert_eq(int(upgraded.get("cost", 0)), 25, "first armor upgrade uses the documented base cost")
	assert_eq(state.campaign.gold, 95, "gold is charged once after a successful upgrade")
	assert_eq(state.armor_bonus_for("hero_bram"), 5, "one forge level adds one point of actual armor")

	var restored_inventory = InventorySystemScript.new()
	assert_eq(restored_inventory.configure(state.item_defs_by_id), [], "definitions configure for save restore")
	assert_eq(restored_inventory.restore(state.inventory.to_dictionary()), [], "upgraded inventory restores without errors")
	state.inventory = restored_inventory
	assert_eq(state.armor_bonus_for("hero_bram"), 5, "armor bonus survives an inventory save round trip")
	assert_eq(_item_upgrade_level(state.inventory, "hero_bram", "test_armor_instance"), 1, "the upgraded level is persisted on its own item instance")

func test_forge_rejects_non_armor_and_enforces_three_level_cap() -> void:
	var armor_def = ItemDefScript.new()
	armor_def.id = "armor"
	armor_def.name_key = "item.iron_armor.name"
	armor_def.equip_slot = "armor"
	armor_def.armor_bonus = 2
	var weapon_def = ItemDefScript.new()
	weapon_def.id = "weapon"
	weapon_def.name_key = "item.copper_blade.name"
	weapon_def.equip_slot = "weapon"
	var inventory = InventorySystemScript.new()
	var errors: Array[String] = inventory.configure({"armor": armor_def, "weapon": weapon_def}, [
		{"owner_id": "hero", "item_def_id": "armor", "instance_id": "armor_instance"},
		{"owner_id": "hero", "item_def_id": "weapon", "instance_id": "weapon_instance"}
	])
	assert_eq(errors.size(), 0, "test items configure")
	var campaign = CampaignStateScript.new()
	campaign.gold = 1000
	var forge = ForgeSystemScript.new()
	forge.configure(inventory, campaign)

	var non_armor: Dictionary = forge.upgrade_armor("hero", "weapon_instance")
	assert_false(bool(non_armor.get("ok", false)), "weapons cannot use the armor forge")
	assert_eq(campaign.gold, 1000, "invalid forge targets do not spend gold")
	for level in range(ForgeSystemScript.MAX_UPGRADE_LEVEL):
		var result: Dictionary = forge.upgrade_armor("hero", "armor_instance")
		assert_true(bool(result.get("ok", false)), "each of the three armor ranks is reachable")
	assert_eq(_item_upgrade_level(inventory, "hero", "armor_instance"), 3, "armor stops at rank three")
	var capped: Dictionary = forge.upgrade_armor("hero", "armor_instance")
	assert_false(bool(capped.get("ok", false)), "a fourth upgrade is rejected")
	assert_eq(str(capped.get("reason", "")), "max_level", "cap failure is identifiable by the UI")

func test_town_hub_links_market_and_equipment_actions() -> void:
	var ui = PrivateUI.new()
	ui.setup(load("res://addons/pixel_ui_fantasy/themes/parchment.tres") as Theme)
	assert_true(ui.pages.has("town"), "pause UI exposes a town hub page")
	var opened_pages: Array[String] = []
	ui.open_page_requested.connect(func(page: String): opened_pages.append(page))
	ui.town_market_button.pressed.emit()
	ui.town_forge_button.pressed.emit()
	assert_eq(opened_pages, ["trade", "equipment"], "hub buttons open the existing market and equipment pages")
	ui.free()

func _item_upgrade_level(inventory: Variant, owner_id: String, instance_id: String) -> int:
	for item_value in inventory.snapshot(owner_id).get("items", []):
		var item_record: Dictionary = item_value
		if str(item_record.get("id", "")) == instance_id:
			return int(item_record.get("upgrade_level", 0))
	return -1
