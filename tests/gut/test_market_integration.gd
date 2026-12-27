extends GutTest

const MissionLoaderScript = preload("res://content/mission_loader.gd")
const MissionStateScript = preload("res://content/mission_state.gd")
const ItemDefScript = preload("res://simulation/item_def.gd")
const TradeSystemScript = preload("res://simulation/trade_system.gd")
const PrivateUI = preload("res://presentation/private_local_original_ui.gd")

func test_market_categories_localize_and_keep_touch_sized_purchase_actions() -> void:
	var state = _configured_state()
	if state == null:
		return
	var original_locale := TranslationServer.get_locale()
	TranslationServer.set_locale("en")
	state.campaign.gold = 120
	var ui = PrivateUI.new()
	get_tree().root.add_child(ui)
	ui.setup(load("res://addons/pixel_ui_fantasy/themes/parchment.tres") as Theme)
	ui.current_gold = 120
	ui.refresh_localized_ui(state, null)
	assert_eq(ui.shop_stock_list.get_child_count(), 3, "all three fixture items remain listed with the All filter")
	assert_gte(ui.shop_category_picker.custom_minimum_size.y, 44.0, "category picker remains easy to tap")

	var armor_index := _category_index(ui.shop_category_picker, "armor")
	assert_true(armor_index >= 0, "armor category is available")
	if armor_index >= 0:
		ui.shop_category_picker.select(armor_index)
		ui.shop_category_picker.item_selected.emit(armor_index)
	await get_tree().process_frame
	assert_eq(ui.shop_stock_list.get_child_count(), 1, "armor filter shows only the armor stock row")
	var armor_price := ui.shop_stock_list.find_child("ShopItemPrice", true, false) as Label
	assert_true(armor_price != null, "filtered armor keeps its visible purchase price")
	if armor_price != null:
		assert_eq(armor_price.text, "Buy for 90 gold", "existing Iron Armor price is preserved")
	var buy_and_equip := ui.shop_stock_list.find_child("BuyAndEquip_item_iron_armor", true, false) as Button
	assert_true(buy_and_equip != null, "equipment stock offers a combined buy-and-equip action")
	if buy_and_equip != null:
		assert_false(buy_and_equip.disabled, "the action is enabled when the hero can afford the item")
		assert_gte(buy_and_equip.custom_minimum_size.y, 40.0, "buy-and-equip remains touch-sized")
		var requested: Array = []
		ui.buy_and_equip_requested.connect(func(owner_id: String, item_def_id: String): requested.append([owner_id, item_def_id]))
		buy_and_equip.pressed.emit()
		assert_eq(requested.size(), 1, "buy-and-equip button emits one action")
		assert_eq(requested[0][1], "item_iron_armor", "button targets the selected catalog item")

	TranslationServer.set_locale("ru")
	ui.refresh_localized_ui(state, null)
	await get_tree().process_frame
	assert_eq(ui.shop_category_picker.get_item_text(0), "Все товары", "category selector refreshes in Russian")
	assert_eq(ui.shop_category_picker.get_item_text(1), "Броня", "category names stay localized after filtering")
	TranslationServer.set_locale(original_locale.substr(0, 2))
	ui.queue_free()
	await get_tree().process_frame

func test_buy_and_equip_uses_stock_price_and_keeps_replaced_gear_in_inventory() -> void:
	var state = _configured_state()
	if state == null:
		return
	state.campaign.gold = 120
	var added: Dictionary = state.inventory.add_item("hero_bram", "item_iron_armor", "previous_armor_instance")
	assert_true(bool(added.get("ok", false)), "existing armor is placed in Bram's inventory")
	assert_true(state.inventory.equip("hero_bram", "previous_armor_instance"), "existing armor can be equipped before the transaction")
	var trade = TradeSystemScript.new()
	trade.configure(state.inventory, state.campaign, state.shop_stock)

	var result: Dictionary = trade.buy_and_equip("hero_bram", "item_iron_armor")
	assert_true(bool(result.get("ok", false)), "market can buy and equip listed armor")
	assert_eq(int(result.get("price", 0)), 90, "buy-and-equip uses the fixture's unchanged 90-gold price")
	assert_eq(int(state.campaign.gold), 30, "gold is charged exactly once")
	var snapshot: Dictionary = state.inventory.snapshot("hero_bram")
	var new_instance_id := str(result.get("instance_id", ""))
	assert_eq(str(snapshot.get("equipped", {}).get("armor", "")), new_instance_id, "purchased armor is equipped in its slot")
	var owned_ids: Array[String] = []
	for item_value in snapshot.get("items", []):
		owned_ids.append(str(item_value.get("id", "")))
	assert_true(owned_ids.has("previous_armor_instance"), "replaced armor remains in the hero inventory")
	assert_true(owned_ids.has(new_instance_id), "new armor remains owned after equipping")
	assert_eq(state.armor_bonus_for("hero_bram"), 4, "the equipped armor keeps its existing combat bonus")

func test_buy_and_equip_rejects_unwearable_stock_and_insufficient_gold_without_changes() -> void:
	var state = _configured_state()
	if state == null:
		return
	var ration = ItemDefScript.new()
	ration.id = "test_ration"
	ration.name_key = "item.moss_charm.name"
	state.item_defs_by_id[ration.id] = ration
	state.inventory.item_defs[ration.id] = ration
	var stock: Array = state.shop_stock.duplicate(true)
	stock.append({"item_def_id": ration.id, "buy_price": 10, "sell_price": 5})
	var trade = TradeSystemScript.new()
	trade.configure(state.inventory, state.campaign, stock)
	state.campaign.gold = 20
	var before_items: Array = state.inventory.snapshot("hero_bram").get("items", []).duplicate(true)
	var unaffordable: Dictionary = trade.buy_and_equip("hero_bram", "item_iron_armor")
	assert_false(bool(unaffordable.get("ok", false)), "insufficient funds reject the combined transaction")
	assert_eq(str(unaffordable.get("reason", "")), "not_enough_gold", "insufficient-funds reason is preserved")
	assert_eq(int(state.campaign.gold), 20, "failed purchase does not charge gold")
	assert_eq(state.inventory.snapshot("hero_bram").get("items", []), before_items, "failed purchase does not add inventory")
	var unwearable: Dictionary = trade.buy_and_equip("hero_bram", ration.id)
	assert_false(bool(unwearable.get("ok", false)), "non-equipment cannot use buy-and-equip")
	assert_eq(str(unwearable.get("reason", "")), "not_equippable", "unwearable item failure is identifiable")
	assert_eq(int(state.campaign.gold), 20, "unwearable stock does not charge gold")
	assert_eq(state.inventory.snapshot("hero_bram").get("items", []), before_items, "unwearable stock does not add an item")

func _configured_state() -> Variant:
	var loaded: Dictionary = MissionLoaderScript.load_fixture("res://content/fixtures/mission_01.json")
	assert_true(bool(loaded.get("ok", false)), "Mission 01 fixture loads for Market integration tests")
	if not bool(loaded.get("ok", false)):
		return null
	var state = MissionStateScript.new()
	var errors: Array[String] = state.configure(loaded.data)
	assert_eq(errors, [], "Mission 01 state configures for Market integration tests")
	return state

func _category_index(picker: OptionButton, category_id: String) -> int:
	for index in picker.item_count:
		if str(picker.get_item_metadata(index)) == category_id:
			return index
	return -1
