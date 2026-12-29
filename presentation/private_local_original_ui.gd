extends Control

signal close_requested
signal save_requested
signal load_requested
signal language_requested
signal open_page_requested(page: String)
signal buy_requested(owner_id: String, item_def_id: String)
signal buy_and_equip_requested(owner_id: String, item_def_id: String)
signal sell_requested(owner_id: String, instance_id: String)
signal equip_requested(owner_id: String, instance_id: String)
signal unequip_requested(owner_id: String, slot: String)
signal armor_upgrade_requested(owner_id: String, instance_id: String)
signal enchant_requested(owner_id: String, instance_id: String)
signal use_item_requested(owner_id: String, instance_id: String)
signal town_service_requested(service_id: String)
signal hire_mercenary_requested(merc_id: String)
signal town_quest_requested(giver_id: String)
signal setting_cycle_requested(setting_id: String)
signal camera_zoom_changed(value: float)
signal camera_zoom_reset_requested
signal simulation_speed_changed(value: float)
signal voice_preview_requested(hero_id: String)

const ORIGINAL_MENU_PATH := "/workspace/private-allods2-reference/extracted/a2-main/data/graphics/interface/mainmenu/menunew.png"
const ORIGINAL_INVENTORY_PATH := "/workspace/private-allods2-reference/reference-inventory-frame.png"
const ORIGINAL_SPELLBOOK_PATH := "/workspace/private-allods2-reference/reference-spellbook.png"
const ORIGINAL_INTERFACE_DIR := "/workspace/private-allods2-reference/extracted/a2-main/data/graphics/interface/"
const ORIGINAL_ARMOR_PATH := "/workspace/private-allods2-reference/decoded-tools/reference-ui/hili_armor_private.png"
const ORIGINAL_DOCK_MIN_SIZE := Vector2(1280.0, 650.0)
const CAMERA_ZOOM_DEFAULT := 0.82
const ForgeSystemScript = preload("res://simulation/forge_system.gd")
const TownHubWorldScript = preload("res://presentation/town_hub_world.gd")
const TownSystemScript = preload("res://simulation/town_system.gd")
const EquipmentFigureScript = preload("res://presentation/equipment_figure.gd")
const EnchantScript = preload("res://simulation/enchant.gd")
const UiMotionScript = preload("res://presentation/ui_motion.gd")
const SHOP_CATEGORY_IDS := ["all", "armor", "weapon", "charm", "other"]
const SHOP_CATEGORY_LABEL_KEYS := {
	"all": "ui.shop.category.all",
	"armor": "ui.shop.category.armor",
	"weapon": "ui.shop.category.weapon",
	"charm": "ui.shop.category.charm",
	"other": "ui.shop.category.other"
}

var ui_theme: Theme
var original_ui_dock: Control
var inventory_strip: TextureRect
var spellbook_strip: TextureRect
var inventory_dock_button: Button
var inventory_summary_label: Label
var spellbook_summary_label: Label
var menu_overlay: Control
var menu_background: TextureRect
var menu_window: PanelContainer
var pause_menu_column: VBoxContainer
var menu_title_label: Label
var continue_button: Button
var save_button: Button
var load_button: Button
var language_button: Button
var shop_button: Button
var equipment_button: Button
var settings_button: Button
var town_button: Button
var town_intro_label: Label
var town_market_button: Button
var town_forge_button: Button
var town_tavern_button: Button
var town_return_button: Button
var town_heal_button: Button
var town_repair_button: Button
var town_learn_button: Button
var town_storage_button: Button
var town_mercenary_buttons: Dictionary = {}
var town_quest_label: Label
var town_quest_button: Button
var town_train_buttons: Dictionary = {}
var town_contract_button: Button
var town_inn_button: Button
var town_inn_label: Label
var current_town_id: String = "plagat"
var town_actions_grid: GridContainer
var town_services_grid: GridContainer
var town_people_grid: GridContainer
var town_section_labels: Dictionary = {}
var shop_stock_title: Label
var settings_section_labels: Dictionary = {}
var town_viewport_container: SubViewportContainer
var town_viewport: SubViewport
var town_world: Variant
var original_menu_texture: Texture2D
var original_inventory_texture: Texture2D
var original_spellbook_texture: Texture2D
var original_shop_frame_texture: Texture2D
var original_shop_inventory_texture: Texture2D
var original_shop_table_texture: Texture2D
var original_shop_item_texture: Texture2D
var original_my_item_texture: Texture2D
var original_armor_texture: Texture2D
var original_inventory_slots_texture: Texture2D

var pages: Dictionary = {}
var page_titles: Dictionary = {}
var page_back_buttons: Dictionary = {}
var current_page_name: String = ""
var trade_owner_picker: OptionButton
var shop_category_picker: OptionButton
var equipment_owner_picker: OptionButton
var equipment_figure: Control
var trade_gold_label: Label
var shop_stock_list: Control
var shop_bag_list: Control
var equipment_slot_list: VBoxContainer
var equipment_item_list: VBoxContainer
var armor_value_label: Label
var settings_locale_button: Button
var settings_speed_slider: HSlider
var settings_speed_label: Label
var settings_zoom_slider: HSlider
var settings_zoom_label: Label
var settings_reset_button: Button
var settings_note_label: Label
var settings_cycle_buttons: Dictionary = {}
var settings_voice_diag_label: Label
var settings_voice_hint_label: Label
var settings_voice_preview_label: Label
var settings_voice_preview_buttons: Dictionary = {}
var selected_owner_id: String = "hero_lyra"
var current_state: Variant
var current_mission_view: Variant
var current_gold: int = 0
var current_zoom: float = CAMERA_ZOOM_DEFAULT
var current_simulation_speed: float = 1.0
var current_prices: Dictionary = {}
var selected_shop_category: String = "all"
var current_viewport_size: Vector2 = Vector2.ZERO
var is_phone_layout: bool = false

func setup(theme_value: Theme) -> void:
	# This root is sized to the whole viewport in layout(); with the
	# default MOUSE_FILTER_STOP it silently ate every map tap, pan
	# and pinch on the phone (only controls added after it in the
	# tree — order bar, minimap, spell row — still worked). The
	# root itself is scenery: only its real children (pause menu
	# overlay, dock buttons) may claim touches.
	name = "PrivateClassicUi"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_theme = theme_value
	original_menu_texture = _load_private_texture(ORIGINAL_MENU_PATH)
	original_inventory_texture = _load_private_texture(ORIGINAL_INVENTORY_PATH)
	original_spellbook_texture = _load_private_texture(ORIGINAL_SPELLBOOK_PATH)
	original_shop_frame_texture = _load_private_texture(ORIGINAL_INTERFACE_DIR + "shopframe.bmp", true)
	original_shop_inventory_texture = _load_private_texture(ORIGINAL_INTERFACE_DIR + "shopinv.bmp")
	original_shop_table_texture = _load_private_texture(ORIGINAL_INTERFACE_DIR + "shoptable.bmp")
	original_shop_item_texture = _load_private_texture(ORIGINAL_INTERFACE_DIR + "shopitem.bmp", true)
	original_my_item_texture = _load_private_texture(ORIGINAL_INTERFACE_DIR + "myitem.bmp", true)
	original_armor_texture = _load_private_texture(ORIGINAL_ARMOR_PATH)
	original_inventory_slots_texture = _load_private_texture(ORIGINAL_INTERFACE_DIR + "invframe.bmp")
	_build_reference_dock()
	_build_pause_menu()

func _build_reference_dock() -> void:
	original_ui_dock = Control.new()
	original_ui_dock.name = "OriginalReferenceDock"
	original_ui_dock.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	original_ui_dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(original_ui_dock)

	inventory_strip = _make_texture_rect(original_inventory_texture, "InventoryStrip")
	original_ui_dock.add_child(inventory_strip)
	spellbook_strip = _make_texture_rect(original_spellbook_texture, "SpellbookStrip")
	original_ui_dock.add_child(spellbook_strip)
	inventory_dock_button = Button.new()
	inventory_dock_button.name = "InventoryDockButton"
	inventory_dock_button.flat = true
	inventory_dock_button.visible = original_inventory_texture != null
	inventory_dock_button.add_theme_color_override("font_color", Color8(241, 214, 152))
	inventory_dock_button.add_theme_color_override("font_hover_color", Color8(255, 238, 187))
	inventory_dock_button.add_theme_color_override("font_shadow_color", Color8(25, 19, 13, 240))
	inventory_dock_button.add_theme_constant_override("shadow_offset_x", 1)
	inventory_dock_button.add_theme_constant_override("shadow_offset_y", 1)
	inventory_dock_button.pressed.connect(func(): open_page_requested.emit("equipment"))
	original_ui_dock.add_child(inventory_dock_button)

	inventory_summary_label = _make_reference_label("InventorySummary")
	inventory_summary_label.visible = original_inventory_texture != null
	original_ui_dock.add_child(inventory_summary_label)
	spellbook_summary_label = _make_reference_label("SpellbookSummary")
	spellbook_summary_label.visible = original_spellbook_texture != null
	original_ui_dock.add_child(spellbook_summary_label)

func _make_reference_label(node_name: String) -> Label:
	var label := Label.new()
	label.name = node_name
	label.add_theme_color_override("font_color", Color8(241, 214, 152))
	label.add_theme_color_override("font_shadow_color", Color8(25, 19, 13, 240))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 1)
	label.add_theme_font_size_override("font_size", 13)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label

func _build_pause_menu() -> void:
	menu_overlay = Control.new()
	menu_overlay.name = "OriginalPauseMenu"
	menu_overlay.z_index = 10
	menu_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	menu_overlay.visible = false
	add_child(menu_overlay)

	var scrim := ColorRect.new()
	scrim.name = "MenuScrim"
	scrim.color = Color(0.10, 0.07, 0.04, 0.62) # warm dusk, not a black void
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	menu_overlay.add_child(scrim)

	menu_background = _make_texture_rect(original_menu_texture, "OriginalMainMenuArtwork")
	menu_background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	menu_background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
	menu_overlay.add_child(menu_background)

	menu_window = PanelContainer.new()
	menu_window.name = "PauseMenuPanel"
	menu_window.custom_minimum_size = Vector2(330, 500)
	menu_window.theme = ui_theme
	menu_window.theme_type_variation = &"WindowPanel"
	menu_overlay.add_child(menu_window)

	var menu_margin := MarginContainer.new()
	menu_margin.add_theme_constant_override("margin_left", 20)
	menu_margin.add_theme_constant_override("margin_top", 18)
	menu_margin.add_theme_constant_override("margin_right", 20)
	menu_margin.add_theme_constant_override("margin_bottom", 18)
	menu_window.add_child(menu_margin)
	var menu_scroll := ScrollContainer.new()
	menu_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	menu_margin.add_child(menu_scroll)
	var column := VBoxContainer.new()
	pause_menu_column = column
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 8)
	menu_scroll.add_child(column)
	menu_title_label = Label.new()
	menu_title_label.theme_type_variation = &"Title"
	menu_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu_title_label.add_theme_font_size_override("font_size", 27)
	column.add_child(menu_title_label)
	column.add_child(HSeparator.new())

	continue_button = _make_menu_button("MenuContinue", true)
	continue_button.custom_minimum_size.y = 56
	continue_button.pressed.connect(func(): close_requested.emit())
	column.add_child(continue_button)
	town_button = _make_menu_button("MenuTown")
	town_button.pressed.connect(func(): open_page_requested.emit("town"))
	column.add_child(town_button)
	shop_button = _make_menu_button("MenuShop")
	shop_button.pressed.connect(func(): open_page_requested.emit("trade"))
	column.add_child(shop_button)
	equipment_button = _make_menu_button("MenuEquipment")
	equipment_button.pressed.connect(func(): open_page_requested.emit("equipment"))
	column.add_child(equipment_button)
	settings_button = _make_menu_button("MenuSettings")
	settings_button.pressed.connect(func(): open_page_requested.emit("settings"))
	column.add_child(settings_button)
	column.add_child(HSeparator.new())
	save_button = _make_menu_button("MenuSave")
	save_button.pressed.connect(func(): save_requested.emit())
	column.add_child(save_button)
	load_button = _make_menu_button("MenuLoad")
	load_button.pressed.connect(func(): load_requested.emit())
	column.add_child(load_button)
	language_button = _make_menu_button("MenuLanguage")
	language_button.pressed.connect(func(): language_requested.emit())
	column.add_child(language_button)

	_build_trade_page()
	_build_equipment_page()
	_build_town_page()
	_build_settings_page()

func _build_town_page() -> void:
	var page_column := _make_page("town", "ui.town.title", Vector2(960, 690))
	town_viewport_container = SubViewportContainer.new()
	town_viewport_container.name = "TownHub3D"
	town_viewport_container.stretch = false
	town_viewport_container.custom_minimum_size = Vector2(0, 170)
	town_viewport_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	town_viewport_container.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	town_viewport = SubViewport.new()
	town_viewport.name = "TownRenderViewport"
	town_viewport.size = Vector2i.ONE
	town_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	town_viewport_container.add_child(town_viewport)
	town_world = TownHubWorldScript.new()
	town_world.name = "TownHubWorld"
	town_world.process_mode = Node.PROCESS_MODE_PAUSABLE
	town_world.set_process(false)
	town_viewport.add_child(town_world)
	town_world.connect("location_changed", Callable(self, "_on_town_location_changed"))
	town_world.connect("hotspot_activated", Callable(self, "_on_town_hotspot"))
	town_viewport_container.resized.connect(_resize_town_viewport)
	page_column.add_child(town_viewport_container)
	town_intro_label = _make_body_label("TownIntro")
	page_column.add_child(town_intro_label)
	_add_town_section(page_column, "places", "ui.town.section.places")
	town_actions_grid = _make_town_grid("TownActions")
	page_column.add_child(town_actions_grid)
	_add_town_section(page_column, "services", "ui.town.section.services")
	town_services_grid = _make_town_grid("TownServices")
	page_column.add_child(town_services_grid)
	_add_town_section(page_column, "people", "ui.town.section.people")
	town_quest_label = _make_body_label("TownQuestText")
	page_column.add_child(town_quest_label)
	town_quest_button = _make_menu_button("TownQuest")
	town_quest_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	town_quest_button.pressed.connect(func():
		var giver: Dictionary = TownSystemScript.quest_giver_for_town(current_town_id)
		if not giver.is_empty():
			town_quest_requested.emit(str(giver.id)))
	page_column.add_child(town_quest_button)
	town_people_grid = _make_town_grid("TownPeople")
	page_column.add_child(town_people_grid)
	town_market_button = _make_menu_button("TownMarket", true)
	town_market_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	town_market_button.pressed.connect(func(): open_page_requested.emit("trade"))
	town_actions_grid.add_child(town_market_button)
	town_forge_button = _make_menu_button("TownForge")
	town_forge_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	town_forge_button.pressed.connect(func(): open_page_requested.emit("equipment"))
	town_actions_grid.add_child(town_forge_button)
	town_tavern_button = _make_menu_button("TownTavern")
	town_tavern_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	town_tavern_button.pressed.connect(_toggle_town_location)
	town_actions_grid.add_child(town_tavern_button)
	town_heal_button = _make_menu_button("TownHeal")
	town_heal_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	town_heal_button.pressed.connect(func(): town_service_requested.emit("heal_party"))
	town_services_grid.add_child(town_heal_button)
	town_repair_button = _make_menu_button("TownRepair")
	town_repair_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	town_repair_button.pressed.connect(func(): town_service_requested.emit("repair_all"))
	town_services_grid.add_child(town_repair_button)
	town_learn_button = _make_menu_button("TownLearn")
	town_learn_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	town_learn_button.pressed.connect(func(): town_service_requested.emit("learn_spell"))
	town_services_grid.add_child(town_learn_button)
	town_storage_button = _make_menu_button("TownStorage")
	town_storage_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	town_storage_button.pressed.connect(func(): town_service_requested.emit("storage"))
	town_services_grid.add_child(town_storage_button)
	for merc_id in ["merc_scout", "merc_guard", "merc_archer", "merc_mage", "merc_cleric", "merc_knight"]:
		var merc_button := _make_menu_button("Hire_" + merc_id)
		merc_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		merc_button.pressed.connect(func(): hire_mercenary_requested.emit(merc_id))
		town_people_grid.add_child(merc_button)
		town_mercenary_buttons[merc_id] = merc_button
	for attr in ["body", "reaction", "mind", "spirit"]:
		var train_button := _make_menu_button("TownTrain_" + attr)
		train_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var service_id: String = "train_" + str(attr)
		train_button.pressed.connect(func(): town_service_requested.emit(service_id))
		town_people_grid.add_child(train_button)
		town_train_buttons[attr] = train_button
	town_contract_button = _make_menu_button("TownContract")
	town_contract_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	town_contract_button.pressed.connect(func(): town_service_requested.emit("contract"))
	town_services_grid.add_child(town_contract_button)
	town_inn_button = _make_menu_button("TownInn")
	town_inn_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	town_inn_button.pressed.connect(func(): town_service_requested.emit("inn_quest"))
	town_services_grid.add_child(town_inn_button)
	town_return_button = _make_menu_button("TownReturn")
	town_return_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	town_return_button.pressed.connect(func(): close_requested.emit())
	town_actions_grid.add_child(town_return_button)
	_update_town_responsive_layout()
	_refresh_town_labels()

func _make_town_grid(grid_name: String) -> GridContainer:
	var grid := GridContainer.new()
	grid.name = grid_name
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	return grid

func _add_town_section(column: VBoxContainer, section_id: String, title_key: String) -> void:
	var label := _make_section_title("TownSection_" + section_id)
	label.text = tr(title_key)
	column.add_child(label)
	town_section_labels[section_id] = [label, title_key]

func _resize_town_viewport() -> void:
	if town_viewport_container == null or town_viewport == null or town_world == null:
		return
	var container_size := town_viewport_container.size
	if container_size.x < 2.0 or container_size.y < 2.0:
		return
	var target_size := Vector2i(maxi(1, roundi(container_size.x)), maxi(1, roundi(container_size.y)))
	if town_viewport.size != target_size:
		town_viewport.size = target_size
	town_world.call("set_viewport_aspect", float(target_size.x) / float(target_size.y))

## Buildings are the buttons (web package F idea): clicking the
## tavern/market/smithy/gate in the 3D plaza opens the same routes
## as the action grid below, which stays for touch/accessibility.
func _on_town_hotspot(hotspot_id: String) -> void:
	match hotspot_id:
		"tavern":
			_toggle_town_location()
		"market":
			open_page_requested.emit("trade")
		"smithy":
			open_page_requested.emit("equipment")
		"gate":
			close_requested.emit()

func _toggle_town_location() -> void:
	if town_world == null:
		return
	var next_location := "tavern" if str(town_world.call("get_location_id")) == "plaza" else "plaza"
	town_world.call("set_location", next_location)

func _on_town_location_changed(_location_id: String) -> void:
	_refresh_town_labels()

func _build_trade_page() -> void:
	var page_column := _make_page("trade", "ui.shop", Vector2(800, 570))
	trade_owner_picker = OptionButton.new()
	trade_owner_picker.custom_minimum_size = Vector2(190, 48)
	trade_owner_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	trade_owner_picker.item_selected.connect(_on_trade_owner_selected)
	page_column.add_child(trade_owner_picker)
	shop_category_picker = OptionButton.new()
	shop_category_picker.name = "ShopCategoryFilter"
	shop_category_picker.custom_minimum_size = Vector2(0, 48)
	shop_category_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shop_category_picker.add_theme_font_size_override("font_size", 16)
	shop_category_picker.item_selected.connect(_on_shop_category_selected)
	for category_id in SHOP_CATEGORY_IDS:
		var category_index := shop_category_picker.item_count
		shop_category_picker.add_item(tr(str(SHOP_CATEGORY_LABEL_KEYS[category_id])))
		shop_category_picker.set_item_metadata(category_index, category_id)
	shop_category_picker.select(0)
	page_column.add_child(shop_category_picker)
	trade_gold_label = _make_section_title("TradeGold")
	page_column.add_child(trade_gold_label)
	shop_stock_title = _make_section_title("ShopStockTitle")
	shop_stock_title.text = tr("ui.shop.stock")
	page_column.add_child(shop_stock_title)
	var body := VBoxContainer.new()
	body.name = "TradeBody"
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 6)
	page_column.add_child(body)
	shop_stock_list = Control.new()
	shop_stock_list.name = "ShopStockList"
	shop_stock_list.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	body.add_child(shop_stock_list)

	var bag_title := _make_section_title("ShopBagTitle")
	bag_title.text = tr("ui.inventory.title")
	body.add_child(bag_title)
	shop_bag_list = Control.new()
	shop_bag_list.name = "ShopBagList"
	shop_bag_list.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	body.add_child(shop_bag_list)

func _build_equipment_page() -> void:
	var page_column := _make_page("equipment", "ui.equipment", Vector2(700, 560))
	equipment_owner_picker = OptionButton.new()
	equipment_owner_picker.custom_minimum_size = Vector2(190, 48)
	equipment_owner_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	equipment_owner_picker.item_selected.connect(_on_equipment_owner_selected)
	page_column.add_child(equipment_owner_picker)
	var figure_card := PanelContainer.new()
	figure_card.name = "EquipmentFigureCard"
	figure_card.theme_type_variation = &"CardPanel"
	figure_card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	page_column.add_child(figure_card)
	equipment_figure = EquipmentFigureScript.new()
	equipment_figure.name = "EquipmentFigure"
	equipment_figure.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	figure_card.add_child(equipment_figure)
	var armor_header := HBoxContainer.new()
	armor_header.alignment = BoxContainer.ALIGNMENT_CENTER
	page_column.add_child(armor_header)
	var armor_icon := _make_texture_rect(original_armor_texture, "OriginalArmorCategory")
	armor_icon.custom_minimum_size = Vector2(42, 54)
	armor_header.add_child(armor_icon)
	armor_value_label = _make_body_label("TotalArmor")
	armor_value_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	armor_header.add_child(armor_value_label)
	var slots_title := _make_section_title("EquipmentSlotsTitle")
	slots_title.text = tr("ui.equipment")
	page_column.add_child(slots_title)
	var slots_scroll := ScrollContainer.new()
	slots_scroll.custom_minimum_size.y = 216
	slots_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	page_column.add_child(slots_scroll)
	equipment_slot_list = VBoxContainer.new()
	equipment_slot_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	equipment_slot_list.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	equipment_slot_list.add_theme_constant_override("separation", 6)
	slots_scroll.add_child(equipment_slot_list)
	var items_title := _make_section_title("EquipmentItemsTitle")
	items_title.text = tr("ui.inventory.title")
	page_column.add_child(items_title)
	var item_scroll := ScrollContainer.new()
	item_scroll.custom_minimum_size.y = 168
	item_scroll.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	item_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	page_column.add_child(item_scroll)
	equipment_item_list = VBoxContainer.new()
	equipment_item_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	equipment_item_list.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	equipment_item_list.add_theme_constant_override("separation", 4)
	item_scroll.add_child(equipment_item_list)
	var inventory_art := _make_texture_rect(original_inventory_slots_texture, "OriginalEquipmentSlots")
	inventory_art.custom_minimum_size = Vector2(240, 45)
	inventory_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
	inventory_art.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	page_column.add_child(inventory_art)

func _build_settings_page() -> void:
	var page_column := _make_page("settings", "ui.settings", Vector2(520, 390))
	settings_note_label = _make_body_label("SettingsNote")
	settings_note_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page_column.add_child(settings_note_label)
	_add_settings_section(page_column, "game", "ui.settings.section.game")
	settings_locale_button = _make_menu_button("SettingsLanguage")
	settings_locale_button.pressed.connect(func(): language_requested.emit())
	page_column.add_child(settings_locale_button)
	for setting_id in ["difficulty", "autocast", "hero_build", "dialogue_mode", "save_slot"]:
		_add_settings_cycle_button(page_column, setting_id)
	_add_settings_section(page_column, "display", "ui.settings.section.display")
	for setting_id in ["ui_scale", "high_contrast", "reduce_flashes", "reduce_motion"]:
		_add_settings_cycle_button(page_column, setting_id)
	settings_speed_label = _make_body_label("SettingsSpeedLabel")
	page_column.add_child(settings_speed_label)
	settings_speed_slider = HSlider.new()
	settings_speed_slider.name = "SimulationSpeedSlider"
	settings_speed_slider.min_value = 0.5
	settings_speed_slider.max_value = 2.0
	settings_speed_slider.step = 0.25
	settings_speed_slider.value = current_simulation_speed
	settings_speed_slider.custom_minimum_size.y = 48
	settings_speed_slider.value_changed.connect(_on_settings_speed_changed)
	page_column.add_child(settings_speed_slider)
	settings_zoom_label = _make_body_label("SettingsZoomLabel")
	page_column.add_child(settings_zoom_label)
	settings_zoom_slider = HSlider.new()
	settings_zoom_slider.name = "CameraZoomSlider"
	settings_zoom_slider.min_value = 0.3
	settings_zoom_slider.max_value = 3.0
	settings_zoom_slider.step = 0.01
	settings_zoom_slider.custom_minimum_size.y = 48
	settings_zoom_slider.value_changed.connect(_on_settings_zoom_changed)
	page_column.add_child(settings_zoom_slider)
	settings_reset_button = _make_menu_button("ResetCameraZoom")
	settings_reset_button.pressed.connect(func(): camera_zoom_reset_requested.emit())
	page_column.add_child(settings_reset_button)
	_add_settings_section(page_column, "sound", "ui.settings.section.sound")
	for setting_id in ["sound", "voice_gender"]:
		_add_settings_cycle_button(page_column, setting_id)
	# Voice diagnostic + per-hero preview (main fills the texts;
	# this page only owns the controls).
	settings_voice_diag_label = _make_body_label("SettingsVoiceDiag")
	page_column.add_child(settings_voice_diag_label)
	settings_voice_hint_label = _make_body_label("SettingsVoiceHint")
	page_column.add_child(settings_voice_hint_label)
	settings_voice_preview_label = _make_section_title("SettingsVoicePreviewTitle")
	page_column.add_child(settings_voice_preview_label)
	var preview_row := GridContainer.new()
	preview_row.name = "VoicePreviewRow"
	preview_row.columns = 3
	preview_row.add_theme_constant_override("h_separation", 4)
	preview_row.add_theme_constant_override("v_separation", 4)
	page_column.add_child(preview_row)
	for hero_id in ["hero_lyra", "hero_bram", "hero_nyx", "hero_sella", "hero_mira"]:
		var preview_button := _make_menu_button("VoicePreview_" + hero_id)
		preview_button.custom_minimum_size = Vector2(84, 48)
		preview_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		preview_button.add_theme_font_size_override("font_size", 15)
		preview_button.pressed.connect(_on_voice_preview_pressed.bind(hero_id))
		preview_row.add_child(preview_button)
		settings_voice_preview_buttons[hero_id] = preview_button

func _add_settings_section(column: VBoxContainer, section_id: String, title_key: String) -> void:
	var label := _make_section_title("SettingsSection_" + section_id)
	label.text = tr(title_key)
	column.add_child(label)
	settings_section_labels[section_id] = [label, title_key]

func _add_settings_cycle_button(column: VBoxContainer, setting_id: String) -> void:
	var cycle_button := _make_menu_button("Settings_" + setting_id)
	cycle_button.pressed.connect(func(): setting_cycle_requested.emit(setting_id))
	column.add_child(cycle_button)
	settings_cycle_buttons[setting_id] = cycle_button

func _make_page(page_name: String, title_key: String, minimum_size: Vector2) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.name = page_name.capitalize() + "Window"
	panel.custom_minimum_size = minimum_size
	panel.theme = ui_theme
	panel.theme_type_variation = &"WindowPanel"
	panel.visible = false
	menu_overlay.add_child(panel)
	pages[page_name] = panel
	var page_scroll := ScrollContainer.new()
	page_scroll.name = page_name.capitalize() + "PageScroll"
	page_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	page_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	panel.add_child(page_scroll)
	var page_margin := MarginContainer.new()
	page_margin.name = page_name.capitalize() + "PageMargin"
	page_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page_margin.add_theme_constant_override("margin_left", 18)
	page_margin.add_theme_constant_override("margin_top", 16)
	page_margin.add_theme_constant_override("margin_right", 18)
	page_margin.add_theme_constant_override("margin_bottom", 18)
	page_scroll.add_child(page_margin)
	var column := VBoxContainer.new()
	column.name = page_name.capitalize() + "PageContent"
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 10)
	page_margin.add_child(column)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	column.add_child(header)
	var title := Label.new()
	title.name = page_name.capitalize() + "Title"
	title.theme_type_variation = &"Title"
	title.add_theme_font_size_override("font_size", 26)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(title)
	page_titles[page_name] = title
	var back := _make_menu_button(page_name.capitalize() + "Back")
	back.custom_minimum_size = Vector2(96, 48)
	back.text = tr("ui.back")
	back.pressed.connect(func(): show_page("menu"))
	header.add_child(back)
	page_back_buttons[page_name] = back
	column.add_child(HSeparator.new())
	return column

func _make_menu_button(node_name: String, primary: bool = false) -> Button:
	var button := Button.new()
	button.name = node_name
	button.theme_type_variation = &"PrimaryButton" if primary else &"SecondaryButton"
	button.custom_minimum_size = Vector2(0, 48)
	button.add_theme_font_size_override("font_size", 17 if primary else 16)
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.clip_text = false
	UiMotionScript.add_press_feedback(button)
	return button

func _make_body_label(node_name: String) -> Label:
	var label := Label.new()
	label.name = node_name
	label.theme_type_variation = &"Ink"
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label

func _make_section_title(node_name: String) -> Label:
	var label := Label.new()
	label.name = node_name
	label.theme_type_variation = &"Ribbon"
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label

## Item/slot rows sit on inset parchment cards (CardPanel) with
## phone-friendly padding instead of floating on the sheet.
func _make_row_card(row: Control) -> PanelContainer:
	var card := PanelContainer.new()
	card.theme_type_variation = &"CardPanel"
	var style := (ui_theme.get_stylebox(&"panel", &"CardPanel") as StyleBoxFlat).duplicate() as StyleBoxFlat
	style.content_margin_left = 12.0
	style.content_margin_right = 12.0
	style.content_margin_top = 10.0
	style.content_margin_bottom = 10.0
	card.add_theme_stylebox_override("panel", style)
	card.add_child(row)
	return card

func _make_texture_rect(texture: Texture2D, node_name: String) -> TextureRect:
	var result := TextureRect.new()
	result.name = node_name
	result.texture = texture
	result.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	result.stretch_mode = TextureRect.STRETCH_SCALE
	result.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	result.visible = texture != null
	return result

func _load_private_texture(path: String, mask_black: bool = false) -> Texture2D:
	if OS.has_feature("web") or not FileAccess.file_exists(path):
		return null
	var image := Image.new()
	if image.load(path) != OK:
		return null
	if mask_black:
		for y in range(image.get_height()):
			for x in range(image.get_width()):
				var pixel := image.get_pixel(x, y)
				if pixel.r < 0.025 and pixel.g < 0.025 and pixel.b < 0.025:
					pixel.a = 0.0
					image.set_pixel(x, y, pixel)
	var texture := ImageTexture.create_from_image(image)
	return texture

func show_page(page_name: String) -> void:
	if menu_overlay == null:
		return
	current_page_name = page_name
	for key in pages.keys():
		pages[key].visible = str(key) == page_name
	_set_town_world_active(page_name == "town")
	_update_original_ui_dock_visibility()
	menu_window.visible = page_name == "menu"
	if page_name == "menu":
		UiMotionScript.animate_in(menu_window)
	if pages.has(page_name):
		UiMotionScript.animate_in(pages[page_name])
		call_deferred("_fit_open_page", page_name)
		if page_name == "town":
			call_deferred("_resize_town_viewport")

func _set_town_world_active(active: bool) -> void:
	if town_viewport != null:
		town_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if active else SubViewport.UPDATE_WHEN_VISIBLE
	if town_world != null:
		town_world.process_mode = Node.PROCESS_MODE_ALWAYS if active else Node.PROCESS_MODE_PAUSABLE
		town_world.set_process(active)

func _fit_open_page(page_name: String) -> void:
	if not pages.has(page_name):
		return
	await get_tree().process_frame
	var page: Control = pages[page_name]
	page.size = _desired_page_size(page_name)
	page.custom_minimum_size = page.size
	await get_tree().process_frame
	page.position = (current_viewport_size - page.size) * 0.5

func set_menu_open(open: bool) -> void:
	if menu_overlay != null:
		if open:
			show_page("menu")
		else:
			current_page_name = ""
			_set_town_world_active(false)
			_update_original_ui_dock_visibility()
		menu_overlay.visible = open

func _update_original_ui_dock_visibility() -> void:
	if original_ui_dock != null:
		original_ui_dock.visible = current_page_name != "town" and not is_phone_layout and current_viewport_size.x >= ORIGINAL_DOCK_MIN_SIZE.x and current_viewport_size.y >= ORIGINAL_DOCK_MIN_SIZE.y

func is_menu_open() -> bool:
	return menu_overlay != null and menu_overlay.visible

func layout(viewport_size: Vector2, is_phone: bool) -> void:
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return
	current_viewport_size = viewport_size
	size = viewport_size
	var layout_mode_changed := is_phone_layout != is_phone
	is_phone_layout = is_phone
	_update_town_responsive_layout()
	var compact_phone_landscape := is_phone and viewport_size.x > viewport_size.y
	if original_ui_dock != null:
		_update_original_ui_dock_visibility()
		var inventory_position := Vector2(450.0, viewport_size.y - 78.0)
		inventory_strip.position = inventory_position
		inventory_strip.size = Vector2(320.0, 60.0)
		inventory_dock_button.position = inventory_position
		inventory_dock_button.size = inventory_strip.size
		inventory_summary_label.position = Vector2(inventory_position.x, inventory_position.y - 23.0)
		inventory_summary_label.size = Vector2(320.0, 20.0)
		var spellbook_position := Vector2(viewport_size.x - 498.0, viewport_size.y - 103.0)
		spellbook_strip.position = spellbook_position
		spellbook_strip.size = Vector2(480.0, 85.0)
		spellbook_summary_label.position = Vector2(spellbook_position.x, spellbook_position.y - 23.0)
		spellbook_summary_label.size = Vector2(480.0, 20.0)
		if pause_menu_column != null:
			pause_menu_column.add_theme_constant_override("separation", 6 if compact_phone_landscape else 8)
			menu_title_label.add_theme_font_size_override("font_size", 22 if compact_phone_landscape else 27)
			var menu_button_height := 44.0 if compact_phone_landscape else 48.0
			for button in [town_button, shop_button, equipment_button, settings_button, save_button, load_button, language_button]:
				button.custom_minimum_size.y = menu_button_height
			continue_button.custom_minimum_size.y = 52.0 if compact_phone_landscape else 56.0
	if menu_overlay == null:
		return
	var fit_scale := minf((viewport_size.x - 32.0) / 640.0, (viewport_size.y - 32.0) / 480.0)
	fit_scale = clampf(fit_scale, 0.35, 1.5)
	menu_background.visible = original_menu_texture != null and not is_phone
	if not is_phone:
		var art_size := Vector2(640.0, 480.0) * fit_scale
		menu_background.position = (viewport_size - art_size) * 0.5
		menu_background.size = art_size
		menu_window.scale = Vector2.ONE * fit_scale
		menu_window.custom_minimum_size = Vector2(330, 500)
		menu_window.size = menu_window.custom_minimum_size
		menu_window.position = menu_background.position + Vector2(art_size.x * 0.58, art_size.y * 0.13)
	else:
		menu_window.scale = Vector2.ONE
		menu_window.custom_minimum_size = Vector2(minf(340.0, viewport_size.x - 24.0), minf(600.0, viewport_size.y - 24.0))
		menu_window.size = menu_window.custom_minimum_size
		menu_window.position = (viewport_size - menu_window.size) * 0.5
	for page_name_value in pages.keys():
		var page_name := str(page_name_value)
		var page: Control = pages[page_name]
		var page_size := _desired_page_size(page_name)
		page.custom_minimum_size = page_size
		page.size = page_size
		page.position = (viewport_size - page_size) * 0.5
		var page_scroll := page.get_child(0) as ScrollContainer
		if page_scroll != null:
			page_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
		if page.visible:
			call_deferred("_fit_open_page", page_name)
	if trade_owner_picker != null:
		trade_owner_picker.custom_minimum_size = Vector2(128 if is_phone else 190, 48)
	if equipment_owner_picker != null:
		equipment_owner_picker.custom_minimum_size = Vector2(128 if is_phone else 190, 48)
	for page_name in page_back_buttons.keys():
		page_back_buttons[page_name].custom_minimum_size = Vector2(96, 48)
		page_titles[page_name].add_theme_font_size_override("font_size", 22 if compact_phone_landscape else 26)
	if settings_zoom_slider != null:
		settings_zoom_slider.custom_minimum_size.y = 48
	if settings_speed_slider != null:
		settings_speed_slider.custom_minimum_size.y = 48
	if layout_mode_changed and current_state != null:
		_refresh_trade_and_equipment_lists()

func _update_town_responsive_layout() -> void:
	if town_viewport_container == null:
		return
	var compact_phone_landscape := is_phone_layout and current_viewport_size.x > current_viewport_size.y
	# The plaza is a friendly header, not the whole screen: places and
	# services stay reachable without a long scroll on phones.
	town_viewport_container.custom_minimum_size.y = 180.0 if compact_phone_landscape else 300.0 if is_phone_layout else 260.0
	var button_height := 52.0 if is_phone_layout else 48.0
	for grid in [town_actions_grid, town_services_grid, town_people_grid]:
		if grid != null:
			for child in grid.get_children():
				if child is Button:
					(child as Button).custom_minimum_size.y = button_height
	if town_quest_button != null:
		town_quest_button.custom_minimum_size.y = button_height

func _desired_page_size(page_name: String) -> Vector2:
	var base_size := Vector2(760, 540)
	match page_name:
		"trade": base_size = Vector2(800, 570)
		"equipment": base_size = Vector2(700, 560)
		"town": base_size = Vector2(960, 690)
		"settings": base_size = Vector2(520, 390)
	if is_phone_layout:
		base_size.x = maxf(280.0, current_viewport_size.x - 16.0)
		base_size.y = maxf(320.0, current_viewport_size.y - 16.0)
	return base_size

func _fill_owner_picker(picker: OptionButton, state: Variant, mission_view: Variant) -> void:
	if picker == null or state == null:
		return
	picker.clear()
	var selected_index := 0
	for owner_id_value in state.party_ids:
		var owner_id := str(owner_id_value)
		var owner = state.units_by_id.get(owner_id)
		var owner_name: String = mission_view.localized_unit_name(owner) if mission_view != null else owner_id
		var index := picker.item_count
		picker.add_item(owner_name)
		picker.set_item_metadata(index, owner_id)
		if owner_id == selected_owner_id:
			selected_index = index
	if picker.item_count > 0:
		picker.select(selected_index)
		selected_owner_id = str(picker.get_item_metadata(selected_index))

func _on_trade_owner_selected(index: int) -> void:
	if trade_owner_picker != null and index >= 0 and index < trade_owner_picker.item_count:
		selected_owner_id = str(trade_owner_picker.get_item_metadata(index))
		_refresh_trade_and_equipment_lists()

func _on_shop_category_selected(index: int) -> void:
	if shop_category_picker == null or index < 0 or index >= shop_category_picker.item_count:
		return
	selected_shop_category = str(shop_category_picker.get_item_metadata(index))
	_refresh_trade_lists()

func _refresh_shop_category_labels() -> void:
	if shop_category_picker == null:
		return
	for index in shop_category_picker.item_count:
		var category_id := str(shop_category_picker.get_item_metadata(index))
		shop_category_picker.set_item_text(index, tr(str(SHOP_CATEGORY_LABEL_KEYS.get(category_id, "ui.shop"))))

func _shop_category_for(definition: Variant) -> String:
	var slot := str(definition.equip_slot)
	return slot if slot in ["armor", "weapon", "charm"] else "armor" if slot in ["shield", "helm", "boots"] else "other"

func _shop_category_matches(definition: Variant) -> bool:
	return selected_shop_category == "all" or _shop_category_for(definition) == selected_shop_category

func _on_equipment_owner_selected(index: int) -> void:
	if equipment_owner_picker != null and index >= 0 and index < equipment_owner_picker.item_count:
		selected_owner_id = str(equipment_owner_picker.get_item_metadata(index))
		_refresh_trade_and_equipment_lists()

func set_equipment_owner(owner_id: String) -> void:
	if current_state == null or not current_state.party_ids.has(owner_id):
		return
	selected_owner_id = owner_id
	if equipment_owner_picker != null:
		for index in equipment_owner_picker.item_count:
			if str(equipment_owner_picker.get_item_metadata(index)) == owner_id:
				equipment_owner_picker.select(index)
				break
	_refresh_trade_and_equipment_lists()

func _refresh_trade_and_equipment_lists() -> void:
	if current_state == null:
		return
	_refresh_trade_lists()
	_refresh_equipment_lists()

func refresh_gameplay_windows(state: Variant, mission_view: Variant, gold: int, camera_zoom: float) -> void:
	current_state = state
	current_mission_view = mission_view
	current_gold = gold
	current_zoom = camera_zoom
	current_prices.clear()
	if state != null:
		for stock_value in state.shop_stock:
			var stock_record: Dictionary = stock_value
			current_prices[str(stock_record.get("item_def_id", ""))] = stock_record
		_fill_owner_picker(trade_owner_picker, state, mission_view)
		_fill_owner_picker(equipment_owner_picker, state, mission_view)
		_refresh_trade_and_equipment_lists()
	if trade_gold_label != null:
		trade_gold_label.text = tr("ui.gold") % current_gold
	if settings_zoom_slider != null:
		settings_zoom_slider.set_value_no_signal(current_zoom)
	_update_settings_labels()
	_refresh_town_labels()

func _refresh_trade_lists() -> void:
	if current_state == null or shop_stock_list == null:
		return
	_clear_children(shop_stock_list)
	shop_stock_list.custom_minimum_size.y = 0
	var stock_ids: Array = current_prices.keys()
	stock_ids.sort()
	var stock_row_index := 0
	for item_id_value in stock_ids:
		var item_id := str(item_id_value)
		var definition = current_state.item_defs_by_id.get(item_id)
		if definition == null or not _shop_category_matches(definition):
			continue
		var stock: Dictionary = current_prices[item_id]
		var card := VBoxContainer.new()
		card.add_theme_constant_override("separation", 2)
		var stock_row_height := 118 if is_phone_layout else 114
		card.custom_minimum_size.y = stock_row_height
		card.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		var details := HBoxContainer.new()
		details.add_theme_constant_override("separation", 4)
		var icon := _make_texture_rect(original_shop_item_texture, "ShopItemSlot")
		icon.custom_minimum_size = Vector2(36, 36) if is_phone_layout else Vector2(44, 44)
		details.add_child(icon)
		var text_column := VBoxContainer.new()
		text_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text_column.add_theme_constant_override("separation", 0)
		var name_label := _make_body_label("ShopItemName")
		name_label.text = tr(str(definition.name_key))
		name_label.add_theme_font_size_override("font_size", 14 if is_phone_layout else 16)
		text_column.add_child(name_label)
		var detail_label := _make_body_label("ShopItemDetails")
		var equip_slot := str(definition.equip_slot)
		if equip_slot == "weapon" and int(definition.damage_bonus) > 0:
			detail_label.text = tr("ui.shop.damage_bonus") % int(definition.damage_bonus)
		elif int(definition.heal_amount) > 0:
			detail_label.text = tr("ui.shop.heal_amount") % int(definition.heal_amount)
		elif int(definition.mana_amount) > 0:
			detail_label.text = tr("ui.shop.mana_amount") % int(definition.mana_amount)
		elif int(definition.armor_bonus) > 0:
			detail_label.text = tr("ui.shop.armor_bonus") % int(definition.armor_bonus)
		elif equip_slot in ["armor", "weapon", "charm"]:
			detail_label.text = tr("ui.shop.equipment_slot") % _slot_label(equip_slot)
		else:
			detail_label.text = tr("ui.shop.category.other")
		detail_label.add_theme_font_size_override("font_size", 12 if is_phone_layout else 13)
		text_column.add_child(detail_label)
		details.add_child(text_column)
		var price_label := _make_body_label("ShopItemPrice")
		price_label.text = tr("ui.item_price") % int(stock.buy_price)
		price_label.add_theme_font_size_override("font_size", 15)
		price_label.autowrap_mode = TextServer.AUTOWRAP_OFF
		price_label.custom_minimum_size.x = 96 if is_phone_layout else 130
		price_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		price_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		details.add_child(price_label)
		card.add_child(details)
		var actions := HBoxContainer.new()
		actions.add_theme_constant_override("separation", 4)
		var spacer := Control.new()
		spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		actions.add_child(spacer)
		var buy_button := _make_menu_button("Buy_" + item_id)
		buy_button.text = tr("ui.buy")
		buy_button.custom_minimum_size = Vector2(84, 48) if is_phone_layout else Vector2(92, 48)
		buy_button.disabled = current_gold < int(stock.buy_price)
		buy_button.pressed.connect(func(): buy_requested.emit(selected_owner_id, item_id))
		actions.add_child(buy_button)
		if not equip_slot.is_empty():
			var buy_and_equip_button := _make_menu_button("BuyAndEquip_" + item_id, true)
			buy_and_equip_button.text = tr("ui.buy_and_equip")
			buy_and_equip_button.custom_minimum_size = Vector2(136, 48) if is_phone_layout else Vector2(156, 48)
			buy_and_equip_button.add_theme_font_size_override("font_size", 15)
			buy_and_equip_button.disabled = current_gold < int(stock.buy_price)
			buy_and_equip_button.pressed.connect(func(): buy_and_equip_requested.emit(selected_owner_id, item_id))
			actions.add_child(buy_and_equip_button)
		card.add_child(actions)
		_add_fixed_list_row(shop_stock_list, _make_row_card(card), stock_row_index, stock_row_height)
		stock_row_index += 1
	if shop_stock_list.get_child_count() == 0:
		var empty_stock := _make_body_label("EmptyShopStock")
		empty_stock.text = tr("ui.shop.empty")
		_add_fixed_list_row(shop_stock_list, empty_stock, 0, 32)

	_clear_children(shop_bag_list)
	shop_bag_list.custom_minimum_size.y = 0
	var snapshot: Dictionary = current_state.inventory.snapshot(selected_owner_id)
	var items: Array = snapshot.get("items", []).duplicate(true)
	items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.get("id", "")) < str(b.get("id", "")))
	var bag_row_index := 0
	for item_value in items:
		var item_record: Dictionary = item_value
		var item_id := str(item_record.get("item_def_id", ""))
		var definition = current_state.item_defs_by_id.get(item_id)
		var stock: Dictionary = current_prices.get(item_id, {})
		if definition == null or int(stock.get("sell_price", 0)) <= 0 or not _shop_category_matches(definition):
			continue
		var instance_id := str(item_record.get("id", ""))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 3 if is_phone_layout else 4)
		row.custom_minimum_size.y = 52
		row.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		var icon := _make_texture_rect(original_my_item_texture, "OwnedItemSlot")
		icon.custom_minimum_size = Vector2(36, 36) if is_phone_layout else Vector2(44, 44)
		row.add_child(icon)
		var name_label := _make_body_label("OwnedItemName")
		name_label.text = "%s ×%d" % [tr(str(definition.name_key)), int(item_record.get("quantity", 1))]
		name_label.add_theme_font_size_override("font_size", 14 if is_phone_layout else 16)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name_label)
		var price_label := _make_body_label("SellPrice")
		price_label.text = tr("ui.item_sell_price") % int(stock.sell_price)
		price_label.add_theme_font_size_override("font_size", 15)
		price_label.autowrap_mode = TextServer.AUTOWRAP_OFF
		price_label.custom_minimum_size.x = 96 if is_phone_layout else 130
		price_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		price_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(price_label)
		var sell_button := _make_menu_button("Sell_" + instance_id)
		sell_button.text = tr("ui.sell")
		sell_button.custom_minimum_size = Vector2(84, 48) if is_phone_layout else Vector2(92, 48)
		sell_button.pressed.connect(func(): sell_requested.emit(selected_owner_id, instance_id))
		row.add_child(sell_button)
		_add_fixed_list_row(shop_bag_list, _make_row_card(row), bag_row_index, 72)
		bag_row_index += 1
	if shop_bag_list.get_child_count() == 0:
		var empty := _make_body_label("NoSellItems")
		empty.text = tr("ui.inventory.empty")
		_add_fixed_list_row(shop_bag_list, empty, 0, 28)

func _add_fixed_list_row(list: Control, row: Control, row_index: int, row_height: int) -> void:
	const ROW_GAP := 8.0
	var row_top := row_index * (row_height + ROW_GAP)
	row.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	row.offset_top = row_top
	row.offset_bottom = row_top + row_height
	list.add_child(row)
	list.custom_minimum_size.y = row_top + row_height

func _refresh_equipment_lists() -> void:
	if current_state == null or equipment_slot_list == null:
		return
	_clear_children(equipment_slot_list)
	var snapshot: Dictionary = current_state.inventory.snapshot(selected_owner_id)
	var items_by_id: Dictionary = {}
	for item_value in snapshot.get("items", []):
		items_by_id[str(item_value.get("id", ""))] = item_value
	var equipped: Dictionary = snapshot.get("equipped", {})
	var slots := ["weapon", "shield", "armor", "helm", "boots", "charm"]
	for slot in slots:
		var instance_id := str(equipped.get(slot, ""))
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 3 if is_phone_layout else 4)
		line.custom_minimum_size.y = 48
		line.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		var line_label := _make_body_label("Slot_" + slot)
		line_label.add_theme_font_size_override("font_size", 14 if is_phone_layout else 16)
		line_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if instance_id.is_empty() or not items_by_id.has(instance_id):
			line_label.text = "%s: —" % _slot_label(slot)
		else:
			var item_record: Dictionary = items_by_id[instance_id]
			var definition = current_state.item_defs_by_id.get(str(item_record.get("item_def_id", "")))
			var bonus := 0
			if definition != null and int(item_record.get("durability", -1)) != 0:
				bonus = int(definition.damage_bonus) if slot == "weapon" else int(definition.armor_bonus) + int(item_record.get("upgrade_level", 0))
			var item_name := tr(str(definition.name_key)) if definition != null else instance_id
			var broken := " [%s]" % tr("ui.item_broken") if int(item_record.get("durability", -1)) == 0 else ""
			var effects: Array = []
			if definition != null:
				effects.append_array(definition.enchantments)
			if typeof(item_record.get("enchantments", null)) == TYPE_ARRAY:
				effects.append_array(item_record.enchantments)
			var enchant_text := " ✦ " + EnchantScript.summary(effects) if not effects.is_empty() else ""
			line_label.text = "%s: %s%s%s%s" % [_slot_label(slot), item_name, " (+%d)" % bonus if bonus > 0 else "", broken, enchant_text]
		line.add_child(line_label)
		if not instance_id.is_empty():
			var remove_button := _make_menu_button("Unequip_" + slot)
			remove_button.text = tr("ui.unequip")
			remove_button.custom_minimum_size = Vector2(84, 48) if is_phone_layout else Vector2(108, 48)
			remove_button.pressed.connect(func(): unequip_requested.emit(selected_owner_id, slot))
			line.add_child(remove_button)
			var enchant_button := _make_menu_button("Enchant_" + slot)
			enchant_button.text = tr("ui.forge_enchant")
			enchant_button.custom_minimum_size = Vector2(84, 48) if is_phone_layout else Vector2(118, 48)
			enchant_button.add_theme_font_size_override("font_size", 15)
			enchant_button.pressed.connect(func(): enchant_requested.emit(selected_owner_id, instance_id))
			line.add_child(enchant_button)
			var slot_item_record: Dictionary = items_by_id.get(instance_id, {})
			var slot_definition = current_state.item_defs_by_id.get(str(slot_item_record.get("item_def_id", "")))
			if slot_definition != null and str(slot_definition.equip_slot) == "armor":
				var upgrade_level := int(slot_item_record.get("upgrade_level", 0))
				var upgrade_button := _make_menu_button("UpgradeArmor_" + instance_id)
				if upgrade_level >= ForgeSystemScript.MAX_UPGRADE_LEVEL:
					upgrade_button.text = tr("ui.forge_maxed")
					upgrade_button.disabled = true
				else:
					var upgrade_cost: int = ForgeSystemScript.upgrade_cost(upgrade_level)
					upgrade_button.text = tr("ui.forge_upgrade") % [upgrade_level + 1, upgrade_cost]
					upgrade_button.disabled = current_gold < upgrade_cost
				upgrade_button.pressed.connect(func(): armor_upgrade_requested.emit(selected_owner_id, instance_id))
				upgrade_button.custom_minimum_size = Vector2(104, 48) if is_phone_layout else Vector2(152, 48)
				upgrade_button.add_theme_font_size_override("font_size", 15)
				line.add_child(upgrade_button)
		equipment_slot_list.add_child(_make_row_card(line))
	if equipment_figure != null and equipment_figure.has_method("set_figure"):
		equipment_figure.set_figure(selected_owner_id, current_state.equipment_figure(selected_owner_id))
	armor_value_label.text = tr("ui.equipment_totals") % [current_state.armor_bonus_for(selected_owner_id), current_state.damage_bonus_for(selected_owner_id), String.num(current_state.carried_weight(selected_owner_id), 1)]

	_clear_children(equipment_item_list)
	var items: Array = snapshot.get("items", []).duplicate(true)
	items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.get("id", "")) < str(b.get("id", "")))
	var equipped_instance_ids: Dictionary = {}
	for equipped_instance_id_value in equipped.values():
		var equipped_instance_id := str(equipped_instance_id_value)
		if not equipped_instance_id.is_empty():
			equipped_instance_ids[equipped_instance_id] = true
	for item_value in items:
		var item_record: Dictionary = item_value
		var definition = current_state.item_defs_by_id.get(str(item_record.get("item_def_id", "")))
		if definition == null:
			continue
		var instance_id := str(item_record.get("id", ""))
		if equipped_instance_ids.has(instance_id):
			continue
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 3 if is_phone_layout else 4)
		row.custom_minimum_size.y = 50
		row.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		var icon := _make_texture_rect(original_inventory_texture, "InventoryItemFrame")
		icon.custom_minimum_size = Vector2(42, 34) if is_phone_layout else Vector2(64, 36)
		row.add_child(icon)
		var item_label := _make_body_label("InventoryItemName")
		item_label.text = "%s ×%d" % [tr(str(definition.name_key)), int(item_record.get("quantity", 1))]
		item_label.add_theme_font_size_override("font_size", 14 if is_phone_layout else 16)
		item_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(item_label)
		if definition.is_consumable():
			var use_button := _make_menu_button("Use_" + instance_id)
			use_button.text = tr("ui.use_item")
			use_button.custom_minimum_size = Vector2(84, 48) if is_phone_layout else Vector2(108, 48)
			use_button.pressed.connect(func(): use_item_requested.emit(selected_owner_id, instance_id))
			row.add_child(use_button)
		if not str(definition.equip_slot).is_empty():
			var equip_button := _make_menu_button("Equip_" + instance_id, true)
			equip_button.text = tr("ui.equip")
			equip_button.custom_minimum_size = Vector2(84, 48) if is_phone_layout else Vector2(108, 48)
			equip_button.pressed.connect(func(): equip_requested.emit(selected_owner_id, instance_id))
			row.add_child(equip_button)
		equipment_item_list.add_child(_make_row_card(row))
	if equipment_item_list.get_child_count() == 0:
		var empty := _make_body_label("EquipmentEmpty")
		empty.text = tr("ui.inventory.empty")
		equipment_item_list.add_child(empty)

func _slot_label(slot: String) -> String:
	match slot:
		"armor": return tr("ui.armor_slot")
		"weapon": return tr("ui.weapon_slot")
		"charm": return tr("ui.charm_slot")
		"shield": return tr("ui.shield_slot")
		"helm": return tr("ui.helm_slot")
		"boots": return tr("ui.boots_slot")
	return slot.capitalize()

func _clear_children(container: Node) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()

func _on_settings_zoom_changed(value: float) -> void:
	current_zoom = value
	_update_settings_labels()
	camera_zoom_changed.emit(value)

func _on_settings_speed_changed(value: float) -> void:
	current_simulation_speed = value
	_update_settings_labels()
	simulation_speed_changed.emit(value)

func set_simulation_speed(value: float) -> void:
	current_simulation_speed = clampf(value, 0.5, 2.0)
	if settings_speed_slider != null:
		settings_speed_slider.set_value_no_signal(current_simulation_speed)
	_update_settings_labels()

func set_setting_label(setting_id: String, text: String) -> void:
	if settings_cycle_buttons.has(setting_id):
		(settings_cycle_buttons[setting_id] as Button).text = text

## Voice diagnostic/hint texts and preview buttons for the heroes
## present in the party (labels: hero_id -> button text).
func _on_voice_preview_pressed(hero_id: String) -> void:
	voice_preview_requested.emit(hero_id)

func set_voice_diagnostic(diag_text: String, hint_text: String, preview_title: String, preview_labels: Dictionary) -> void:
	if settings_voice_diag_label != null:
		settings_voice_diag_label.text = diag_text
	if settings_voice_hint_label != null:
		settings_voice_hint_label.text = hint_text
		settings_voice_hint_label.visible = not hint_text.is_empty()
	if settings_voice_preview_label != null:
		settings_voice_preview_label.text = preview_title
	for hero_id in settings_voice_preview_buttons.keys():
		var button: Button = settings_voice_preview_buttons[hero_id]
		button.visible = preview_labels.has(hero_id)
		if preview_labels.has(hero_id):
			button.text = str(preview_labels[hero_id])

func _update_settings_labels() -> void:
	if settings_locale_button != null:
		var locale := TranslationServer.get_locale().substr(0, 2)
		settings_locale_button.text = "%s: %s" % [tr("ui.language"), "EN/RU" if locale == "en" else "RU/EN"]
	if settings_speed_label != null:
		settings_speed_label.text = tr("ui.simulation_speed") % [String.num(current_simulation_speed, 1)]
	if settings_zoom_label != null:
		settings_zoom_label.text = tr("ui.camera_zoom") % current_zoom
	if settings_note_label != null:
		settings_note_label.text = tr("ui.local_settings_note")
	if settings_reset_button != null:
		settings_reset_button.text = tr("ui.camera_zoom_reset")
	for section in settings_section_labels.values():
		(section[0] as Label).text = tr(str(section[1]))

func _refresh_town_labels() -> void:
	if town_intro_label == null:
		return
	for section in town_section_labels.values():
		(section[0] as Label).text = tr(str(section[1]))
	if shop_stock_title != null:
		shop_stock_title.text = tr("ui.shop.stock")
	var at_tavern := town_world != null and str(town_world.call("get_location_id")) == "tavern"
	town_intro_label.text = tr("ui.town.tavern_intro" if at_tavern else "ui.town.intro")
	town_market_button.text = tr("ui.town.market")
	town_forge_button.text = tr("ui.town.blacksmith")
	town_tavern_button.text = tr("ui.town.back_to_plaza" if at_tavern else "ui.town.visit_tavern")
	town_return_button.text = tr("ui.town.return")
	if town_heal_button != null:
		town_heal_button.text = tr("ui.town.heal_party")
	if town_repair_button != null:
		town_repair_button.text = tr("ui.town.repair_all")
	if town_learn_button != null:
		town_learn_button.text = tr("ui.town.learn_spell")
	var attr_keys := {"body": "ui.attr.body", "reaction": "ui.attr.reaction", "mind": "ui.attr.mind", "spirit": "ui.attr.spirit"}
	for attr in town_train_buttons.keys():
		(town_train_buttons[attr] as Button).text = tr("ui.town.train") % tr(str(attr_keys.get(attr, "ui.attr.body")))
	if town_contract_button != null:
		town_contract_button.text = tr("ui.town.contract")
	if town_inn_button != null:
		var active_inn := 0
		if current_state != null:
			active_inn = TownSystemScript.inn_active_count(current_state.campaign)
		town_inn_button.text = tr("ui.town.inn_quest") % active_inn
	if town_storage_button != null:
		var stored := 0
		if current_state != null:
			stored = current_state.campaign.storage_items.size()
		town_storage_button.text = tr("ui.town.storage") % stored
	var wages := {"merc_scout": 30, "merc_guard": 45, "merc_archer": 50, "merc_mage": 70, "merc_cleric": 65, "merc_knight": 95}
	for merc_id in town_mercenary_buttons.keys():
		var merc_button: Button = town_mercenary_buttons[merc_id]
		var hired: bool = current_state != null and current_state.campaign.hired_mercenaries.has(merc_id)
		merc_button.disabled = hired
		merc_button.text = tr("ui.town.hired") % tr("merc." + merc_id + ".name") if hired else tr("ui.town.hire") % [tr("merc." + merc_id + ".name"), int(wages[merc_id])]
	if town_quest_label != null and town_quest_button != null:
		var giver: Dictionary = TownSystemScript.quest_giver_for_town(current_town_id)
		if giver.is_empty() or current_state == null:
			town_quest_label.text = ""
			town_quest_button.disabled = true
			town_quest_button.text = tr("ui.town.quest_none")
		else:
			var giver_id := str(giver.id)
			var quest_state := TownSystemScript.town_quest_state(current_state.campaign, giver_id)
			town_quest_label.text = tr("town.quest." + giver_id + ".name") + ": " + tr("town.quest." + giver_id + "." + quest_state)
			match quest_state:
				"available":
					town_quest_button.disabled = false
					town_quest_button.text = tr("ui.town.quest_accept")
				"ready":
					town_quest_button.disabled = false
					town_quest_button.text = tr("ui.town.quest_turn_in") % int(giver.reward_gold)
				"claimed":
					town_quest_button.disabled = true
					town_quest_button.text = tr("ui.town.quest_claimed")
				_:
					town_quest_button.disabled = true
					town_quest_button.text = tr("ui.town.quest_active")
	if town_world != null:
		town_world.call("refresh_localized")

func refresh_localized_ui(state: Variant, mission_view: Variant) -> void:
	if inventory_dock_button != null:
		inventory_dock_button.text = tr("ui.equipment")
		inventory_dock_button.tooltip_text = tr("ui.equipment")
	if menu_title_label != null:
		menu_title_label.text = tr("ui.menu")
		continue_button.text = tr("ui.menu_continue")
		town_button.text = tr("ui.town.title")
		shop_button.text = tr("ui.shop")
		equipment_button.text = tr("ui.equipment")
		settings_button.text = tr("ui.settings")
		save_button.text = tr("ui.save")
		load_button.text = tr("ui.load")
		var locale := TranslationServer.get_locale().substr(0, 2)
		language_button.text = tr("ui.language") + ": " + ("EN/RU" if locale == "en" else "RU/EN")
		for page_name in page_titles.keys():
			page_titles[page_name].text = tr(str({"trade": "ui.shop", "equipment": "ui.equipment", "town": "ui.town.title", "settings": "ui.settings"}[page_name]))
		_refresh_town_labels()
	for back in page_back_buttons.values():
		back.text = tr("ui.back")
	_update_settings_labels()
	_refresh_shop_category_labels()
	if state == null:
		return
	if inventory_summary_label != null:
		var item_summaries: Array[String] = []
		for owner_id in state.party_ids:
			var owner = state.units_by_id.get(str(owner_id))
			var snapshot: Dictionary = state.inventory.snapshot(str(owner_id))
			for item_value in snapshot.get("items", []):
				var item_record: Dictionary = item_value
				var definition = state.item_defs_by_id.get(str(item_record.get("item_def_id", "")))
				if definition == null:
					continue
				var owner_name: String = mission_view.localized_unit_name(owner) if mission_view != null else str(owner_id)
				item_summaries.append("%s: %s ×%d" % [owner_name, tr(str(definition.name_key)), int(item_record.get("quantity", 1))])
		var contents := ", ".join(item_summaries) if not item_summaries.is_empty() else tr("ui.inventory.empty")
		inventory_summary_label.text = tr("ui.inventory.contents") % [contents]
	if spellbook_summary_label != null:
		var spark = state.abilities_by_id.get("spark")
		var frost = state.abilities_by_id.get("frost_nova")
		var lightning = state.abilities_by_id.get("lightning")
		var spark_cost := int(spark.resource_cost) if spark != null else 0
		var frost_cost := int(frost.resource_cost) if frost != null else 0
		var lightning_cost := int(lightning.resource_cost) if lightning != null else 0
		spellbook_summary_label.text = tr("ui.spellbook.contents") % [tr("ability.spark.name"), spark_cost, tr("ability.frost_nova.name"), frost_cost, tr("ability.lightning.name"), lightning_cost]
	refresh_gameplay_windows(state, mission_view, current_gold, current_zoom)
