extends GutTest

const PrivateOriginalUIScript = preload("res://presentation/private_local_original_ui.gd")
const UiThemeScript = preload("res://presentation/ui_theme.gd")

func _make_ui() -> Variant:
	var ui: Variant = PrivateOriginalUIScript.new()
	ui.call("setup", UiThemeScript.build_theme())
	get_tree().root.add_child(ui)
	return ui

func test_menu_and_pages_keep_touch_targets_and_hierarchy() -> void:
	var ui: Variant = await _ready_ui()
	ui.call("layout", Vector2(390.0, 844.0), true)
	ui.call("set_menu_open", true)
	await get_tree().process_frame
	var continue_button: Button = ui.get("continue_button")
	assert_eq(str(continue_button.theme_type_variation), "PrimaryButton", "Continue is the menu's one primary action")
	assert_true(continue_button.custom_minimum_size.y >= 52.0, "Continue stays a large touch target")
	for button in [ui.get("town_button"), ui.get("shop_button"), ui.get("equipment_button"),
			ui.get("settings_button"), ui.get("save_button"), ui.get("load_button"), ui.get("language_button")]:
		assert_true((button as Button).custom_minimum_size.y >= 44.0, "%s keeps a 44px tap target on phones" % (button as Button).name)
	for page_name in ["town", "trade", "equipment", "settings"]:
		ui.call("show_page", page_name)
		await get_tree().process_frame
		var back: Button = ui.get("page_back_buttons").get(page_name)
		assert_true(back.custom_minimum_size.y >= 44.0, "%s back button keeps a 44px tap target" % page_name)
		assert_true(back.custom_minimum_size.x >= 44.0, "%s back button is wide enough to tap" % page_name)
	assert_eq(str((ui.get("town_market_button") as Button).theme_type_variation), "PrimaryButton",
		"Market is the town's primary action")
	assert_true(ui.get("town_services_grid") != null and ui.get("town_people_grid") != null,
		"town services and people are grouped in their own sections")
	assert_eq((ui.get("settings_section_labels") as Dictionary).size(), 3,
		"settings are grouped into game/display/sound sections")
	ui.queue_free()
	await get_tree().process_frame

func _ready_ui() -> Variant:
	var ui: Variant = _make_ui()
	await get_tree().process_frame
	return ui
