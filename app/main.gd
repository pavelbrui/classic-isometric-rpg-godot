extends Node2D

const MissionLoaderScript = preload("res://content/mission_loader.gd")
const MissionStateScript = preload("res://content/mission_state.gd")
const TacticalSimulationScript = preload("res://simulation/tactical_simulation.gd")
const MissionViewScript = preload("res://presentation/mission_view.gd")
const GridMathScript = preload("res://simulation/grid_math.gd")
const InputRouterScript = preload("res://input/input_router.gd")
const SaveServiceScript = preload("res://persistence/save_service.gd")
const TradeSystemScript = preload("res://simulation/trade_system.gd")
const PrivateLocalOriginalUIScript = preload("res://presentation/private_local_original_ui.gd")
const PrivateLocalOriginalWorldScript = preload("res://presentation/private_local_original_world.gd")

const BASE_CAMERA_ZOOM := Vector2(0.82, 0.82)
const CAMERA_ZOOM_MIN := 0.42
const CAMERA_ZOOM_MAX := 1.15

var mission_state: Variant
var simulation: Variant
var mission_view: Variant
var selected_label: Label
var health_bar: ProgressBar
var event_log_label: Label
var status_label: Label
var event_messages: Array[Dictionary] = []
var status_record: Dictionary = {}
var camera: Camera2D
var input_router: Node
var save_service: RefCounted
var trade_system: Variant
var known_item_def_ids: Array[String] = []
var startup_message: String = ""
var is_simulation_running: bool = false
var resume_after_menu: bool = false
var mission_panel: PanelContainer
var start_pause_button: Button
var menu_content: VBoxContainer
var language_button: Button
var quest_title_label: Label
var subtitle_label: Label
var help_label: Label
var menu_button: Button
var spark_button: Button
var talk_button: Button
var focus_button: Button
var frost_button: Button
var ability_row: HBoxContainer
var private_classic_ui: Variant
var private_original_world: Variant
var private_map_button: Button
var map_switch_dialog: ConfirmationDialog
var save_button: Button
var load_button: Button
var has_started: bool = false
var settings_camera_zoom: float = BASE_CAMERA_ZOOM.x
const USER_SETTINGS_PATH := "user://classic_isometric_rpg_settings.cfg"

func _ready() -> void:
	_load_user_settings()
	startup_message = "ui.mission_ready"
	var root_window := get_tree().root
	var private_map_index := int(root_window.get_meta("private_local_map_index", 0))
	var map_switch_reset := bool(root_window.get_meta("private_local_map_switch_reset", false))
	var map_switch_label := str(root_window.get_meta("private_local_map_switch_label", ""))
	if root_window.has_meta("private_local_map_switch_reset"):
		root_window.remove_meta("private_local_map_switch_reset")
	if root_window.has_meta("private_local_map_switch_label"):
		root_window.remove_meta("private_local_map_switch_label")
	var loaded := MissionLoaderScript.load_fixture("res://content/fixtures/mission_01.json")
	if not bool(loaded.get("ok", false)):
		push_error("Mission load failed: %s" % str(loaded.get("errors", [])))
		return
	var private_world_candidate = PrivateLocalOriginalWorldScript.new()
	private_world_candidate.select_map(private_map_index)
	if private_world_candidate.is_available() and private_world_candidate.get_world_texture() != null:
		var private_map_data: Dictionary = private_world_candidate.apply_map_to_mission(loaded.data)
		var private_map_validation: Dictionary = MissionLoaderScript.validate(private_map_data)
		if bool(private_map_validation.get("ok", false)):
			loaded = private_map_validation
			private_original_world = private_world_candidate
			print("Private local %s crop active; the mission rules, dialogue, and quests remain synthetic." % private_original_world.source_map_name())
		else:
			push_warning("Private original map did not validate; using the synthetic map: %s" % str(private_map_validation.get("errors", [])))

	mission_state = MissionStateScript.new()
	var state_errors: Array[String] = mission_state.configure(loaded.data)
	if not state_errors.is_empty():
		push_error("Mission state failed validation: %s" % str(state_errors))
		return
	save_service = SaveServiceScript.new()
	for item_id in mission_state.item_defs_by_id.keys():
		known_item_def_ids.append(str(item_id))
	if FileAccess.file_exists(SaveServiceScript.DEFAULT_SAVE_PATH) and not map_switch_reset:
		var saved: Dictionary = save_service.load_state(SaveServiceScript.DEFAULT_SAVE_PATH, known_item_def_ids)
		if bool(saved.get("ok", false)):
			var restore_errors: Array[String] = mission_state.restore_save_dictionary(saved.data)
			if restore_errors.is_empty():
				startup_message = "ui.mission_loaded"
			else:
				push_warning("Saved mission state was not applied: %s" % str(restore_errors))
		else:
			push_warning("Saved game could not be loaded: %s" % str(saved.get("errors", [])))
	trade_system = TradeSystemScript.new()
	trade_system.configure(mission_state.inventory, mission_state.campaign, mission_state.shop_stock)

	simulation = TacticalSimulationScript.new(mission_state)
	mission_view = MissionViewScript.new()
	mission_view.name = "MissionView"
	add_child(mission_view)
	mission_view.setup(mission_state, simulation, private_original_world)
	mission_view.selection_changed.connect(_on_selection_changed)
	mission_view.feedback_changed.connect(_on_feedback_changed)
	mission_view.simulation_event.connect(_on_simulation_event)

	camera = Camera2D.new()
	camera.name = "Camera2D"
	var initial_hero = mission_state.units_by_id.get("hero_lyra")
	# Keep the party visible beside the HUD while showing nearby terrain.
	var map_center := GridMathScript.map_center(mission_state.width, mission_state.height)
	var hero_position := GridMathScript.cell_to_local(initial_hero.cell) if initial_hero != null else map_center
	camera.position = hero_position.lerp(map_center, 0.30)
	camera.zoom = Vector2(settings_camera_zoom, settings_camera_zoom)
	camera.enabled = true
	add_child(camera)
	camera.make_current()

	input_router = InputRouterScript.new()
	input_router.name = "InputRouter"
	add_child(input_router)
	input_router.world_tapped.connect(mission_view.handle_world_tap)
	input_router.camera_pan_requested.connect(_on_camera_pan_requested)
	input_router.camera_zoom_requested.connect(_on_camera_zoom_requested)
	input_router.camera_center_requested.connect(_center_camera_on_selected)
	input_router.camera_reset_requested.connect(_reset_camera_to_overview)
	input_router.ability_requested.connect(mission_view.try_cast_nearest_enemy)
	input_router.interact_requested.connect(mission_view.try_interact_nearest_npc)

	_build_mission_ui()
	get_viewport().size_changed.connect(_apply_responsive_layout)
	_apply_responsive_layout()
	mission_view.select_unit("hero_lyra")
	_on_feedback_changed(startup_message, [])
	if map_switch_reset:
		_on_feedback_changed("ui.map_switch_reset", [map_switch_label])

func _process(delta: float) -> void:
	if simulation != null and is_simulation_running:
		simulation.advance(delta)
	if mission_view != null:
		mission_view.sync_view(delta, is_simulation_running)

func _build_mission_ui() -> void:
	var canvas := CanvasLayer.new()
	canvas.name = "MissionUI"
	var ui_theme := load("res://addons/pixel_ui_fantasy/themes/parchment.tres") as Theme
	if ui_theme != null:
		ui_theme = ui_theme.duplicate(true)
		# The pack's bitmap font is Latin-1 only; keep the engine fallback for Russian.
		ui_theme.default_font = ThemeDB.fallback_font
		ui_theme.default_font_size = 16
	add_child(canvas)

	mission_panel = PanelContainer.new()
	mission_panel.name = "MissionPanel"
	mission_panel.position = Vector2(18, 18)
	mission_panel.custom_minimum_size = Vector2(332, 0)
	mission_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	mission_panel.theme = ui_theme
	mission_panel.theme_type_variation = &"WindowPanel"
	mission_panel.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	canvas.add_child(mission_panel)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 7)
	mission_panel.add_child(column)

	var header := HBoxContainer.new()
	column.add_child(header)
	quest_title_label = Label.new()
	quest_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quest_title_label.theme_type_variation = &"Title"
	quest_title_label.add_theme_color_override("font_color", Color8(66, 45, 26))
	quest_title_label.add_theme_font_size_override("font_size", 22)
	header.add_child(quest_title_label)
	language_button = Button.new()
	language_button.custom_minimum_size = Vector2(58, 60)
	language_button.add_theme_font_size_override("font_size", 17)
	_style_classic_button(language_button, true)
	language_button.pressed.connect(_toggle_locale)
	header.add_child(language_button)
	menu_button = Button.new()
	menu_button.custom_minimum_size = Vector2(70, 60)
	menu_button.add_theme_font_size_override("font_size", 19)
	_style_classic_button(menu_button, true)
	menu_button.pressed.connect(_toggle_menu)
	header.add_child(menu_button)
	var divider := HSeparator.new()
	divider.custom_minimum_size.y = 7
	column.add_child(divider)

	menu_content = VBoxContainer.new()
	menu_content.add_theme_constant_override("separation", 5)
	column.add_child(menu_content)

	subtitle_label = Label.new()
	subtitle_label.theme_type_variation = &"Ribbon"
	subtitle_label.add_theme_font_size_override("font_size", 16)
	menu_content.add_child(subtitle_label)

	private_map_button = Button.new()
	private_map_button.name = "PrivateMapSelector"
	private_map_button.custom_minimum_size.y = 42
	private_map_button.add_theme_font_size_override("font_size", 15)
	_style_classic_button(private_map_button)
	private_map_button.pressed.connect(_cycle_private_map)
	menu_content.add_child(private_map_button)
	map_switch_dialog = ConfirmationDialog.new()
	map_switch_dialog.name = "MapSwitchConfirmation"
	map_switch_dialog.confirmed.connect(_confirm_private_map_switch)
	canvas.add_child(map_switch_dialog)

	help_label = Label.new()
	help_label.theme_type_variation = &"Ink"
	help_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help_label.custom_minimum_size.x = 320
	help_label.add_theme_font_size_override("font_size", 15)
	menu_content.add_child(help_label)

	selected_label = Label.new()
	selected_label.name = "SelectedUnit"
	selected_label.text = ""
	selected_label.theme_type_variation = &"Nameplate"
	selected_label.add_theme_font_size_override("font_size", 17)
	menu_content.add_child(selected_label)

	health_bar = ProgressBar.new()
	health_bar.name = "SelectedHealth"
	health_bar.custom_minimum_size.y = 12
	health_bar.show_percentage = false
	health_bar.theme_type_variation = &"RedBar"
	menu_content.add_child(health_bar)

	start_pause_button = Button.new()
	start_pause_button.name = "StartPause"
	start_pause_button.text = tr("ui.start")
	start_pause_button.icon = load("res://addons/pixel_ui_fantasy/icons/sword.png") as Texture2D
	start_pause_button.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	start_pause_button.expand_icon = false
	start_pause_button.custom_minimum_size.y = 56
	start_pause_button.add_theme_font_size_override("font_size", 19)
	_style_classic_button(start_pause_button, true)
	start_pause_button.pressed.connect(_toggle_simulation)
	menu_content.add_child(start_pause_button)

	var button_row := HBoxContainer.new()
	menu_content.add_child(button_row)
	spark_button = Button.new()
	spark_button.icon = load("res://addons/pixel_ui_fantasy/icons/gem.png") as Texture2D
	spark_button.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	spark_button.expand_icon = false
	spark_button.custom_minimum_size.y = 54
	spark_button.add_theme_font_size_override("font_size", 17)
	spark_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_classic_button(spark_button)
	spark_button.pressed.connect(mission_view.try_cast_nearest_enemy)
	button_row.add_child(spark_button)
	talk_button = Button.new()
	talk_button.icon = load("res://addons/pixel_ui_fantasy/icons/scroll.png") as Texture2D
	talk_button.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	talk_button.expand_icon = false
	talk_button.custom_minimum_size.y = 54
	talk_button.add_theme_font_size_override("font_size", 17)
	talk_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_classic_button(talk_button)
	talk_button.pressed.connect(mission_view.try_interact_nearest_npc)
	button_row.add_child(talk_button)
	focus_button = Button.new()
	focus_button.icon = load("res://addons/pixel_ui_fantasy/icons/helmet.png") as Texture2D
	focus_button.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	focus_button.expand_icon = false
	focus_button.custom_minimum_size.y = 54
	focus_button.add_theme_font_size_override("font_size", 17)
	focus_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_classic_button(focus_button)
	focus_button.pressed.connect(_center_camera_on_selected)
	button_row.add_child(focus_button)

	ability_row = HBoxContainer.new()
	ability_row.name = "SpellActions"
	menu_content.add_child(ability_row)
	frost_button = Button.new()
	frost_button.name = "FrostNova"
	frost_button.icon = load("res://addons/pixel_ui_fantasy/icons/potion_blue.png") as Texture2D
	frost_button.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	frost_button.expand_icon = false
	frost_button.custom_minimum_size.y = 54
	frost_button.add_theme_font_size_override("font_size", 17)
	frost_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_classic_button(frost_button)
	frost_button.pressed.connect(mission_view.try_cast_ability.bind("frost_nova"))
	ability_row.add_child(frost_button)

	var save_row := HBoxContainer.new()
	menu_content.add_child(save_row)
	save_button = Button.new()
	save_button.icon = load("res://addons/pixel_ui_fantasy/icons/scroll.png") as Texture2D
	save_button.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	save_button.expand_icon = false
	save_button.custom_minimum_size.y = 50
	save_button.add_theme_font_size_override("font_size", 16)
	save_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_classic_button(save_button)
	save_button.pressed.connect(_save_game)
	save_row.add_child(save_button)
	load_button = Button.new()
	load_button.icon = load("res://addons/pixel_ui_fantasy/icons/chest.png") as Texture2D
	load_button.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	load_button.expand_icon = false
	load_button.custom_minimum_size.y = 50
	load_button.add_theme_font_size_override("font_size", 16)
	load_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_classic_button(load_button)
	load_button.pressed.connect(_load_game)
	save_row.add_child(load_button)

	status_label = Label.new()
	status_label.name = "Status"
	status_label.text = tr("ui.ready")
	status_label.theme_type_variation = &"Ink"
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.custom_minimum_size = Vector2(320, 30)
	status_label.add_theme_font_size_override("font_size", 15)
	menu_content.add_child(status_label)

	event_log_label = Label.new()
	event_log_label.name = "EventLog"
	event_log_label.text = ""
	event_log_label.theme_type_variation = &"Ink"
	event_log_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	event_log_label.custom_minimum_size = Vector2(320, 0)
	event_log_label.add_theme_font_size_override("font_size", 12)
	menu_content.add_child(event_log_label)
	private_classic_ui = PrivateLocalOriginalUIScript.new()
	private_classic_ui.setup(ui_theme)
	private_classic_ui.close_requested.connect(_toggle_menu)
	private_classic_ui.save_requested.connect(_save_game)
	private_classic_ui.load_requested.connect(_load_game)
	private_classic_ui.language_requested.connect(_toggle_locale)
	private_classic_ui.open_page_requested.connect(_open_gameplay_page)
	private_classic_ui.buy_requested.connect(_buy_shop_item)
	private_classic_ui.sell_requested.connect(_sell_inventory_item)
	private_classic_ui.equip_requested.connect(_equip_inventory_item)
	private_classic_ui.unequip_requested.connect(_unequip_inventory_item)
	private_classic_ui.camera_zoom_changed.connect(_set_camera_zoom)
	private_classic_ui.camera_zoom_reset_requested.connect(_reset_camera_zoom_setting)
	canvas.add_child(private_classic_ui)
	_refresh_localized_ui()

func _style_classic_button(button: Button, featured: bool = false) -> void:
	# The shared theme supplies textured normal/hover/pressed states and keeps icons crisp.
	button.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	button.add_theme_color_override("font_color", Color8(56, 38, 23))
	button.add_theme_color_override("font_hover_color", Color8(42, 28, 17))
	button.add_theme_color_override("font_pressed_color", Color8(56, 38, 23))
	button.add_theme_color_override("font_disabled_color", Color8(134, 121, 100))
	button.add_theme_color_override("font_focus_color", Color8(42, 28, 17))
	if featured:
		button.add_theme_font_size_override("font_size", 19)

func _apply_responsive_layout(viewport_size: Vector2 = Vector2.ZERO) -> void:
	if mission_panel == null:
		return
	var effective_size := viewport_size if viewport_size.x > 0.0 else get_viewport_rect().size
	if effective_size.x <= 0.0 or effective_size.y <= 0.0:
		return
	var display_size := DisplayServer.window_get_size()
	var small_display := display_size.x > 0 and display_size.y > 0 and mini(display_size.x, display_size.y) < 700
	var is_phone := OS.has_feature("mobile") or minf(effective_size.x, effective_size.y) < 700.0 or small_display
	var compact_landscape := is_phone and effective_size.x > effective_size.y
	var panel_width := 355.0 if compact_landscape else minf(550.0, maxf(220.0, effective_size.x - 36.0)) if is_phone else 332.0
	var content_width := panel_width - 36.0 if is_phone else 320.0
	mission_panel.custom_minimum_size.x = panel_width
	subtitle_label.visible = not compact_landscape
	help_label.visible = not compact_landscape
	event_log_label.visible = not compact_landscape
	help_label.custom_minimum_size.x = content_width
	selected_label.custom_minimum_size.x = content_width if is_phone else 0.0
	selected_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if is_phone else TextServer.AUTOWRAP_OFF
	status_label.custom_minimum_size = Vector2(content_width, 30.0 if compact_landscape else 40.0 if is_phone else 34.0)
	event_log_label.custom_minimum_size.x = content_width
	quest_title_label.add_theme_font_size_override("font_size", 20 if compact_landscape else 22 if is_phone else 22)
	language_button.custom_minimum_size = Vector2(54, 50) if compact_landscape else Vector2(56, 54) if is_phone else Vector2(58, 60)
	language_button.add_theme_font_size_override("font_size", 16 if compact_landscape else 17 if is_phone else 17)
	menu_button.custom_minimum_size = Vector2(66, 50) if compact_landscape else Vector2(66, 54) if is_phone else Vector2(70, 60)
	menu_button.add_theme_font_size_override("font_size", 17 if compact_landscape else 18 if is_phone else 19)
	subtitle_label.add_theme_font_size_override("font_size", 17 if is_phone else 16)
	private_map_button.custom_minimum_size.y = 42 if compact_landscape else 48 if is_phone else 42
	private_map_button.add_theme_font_size_override("font_size", 16 if compact_landscape else 17 if is_phone else 15)
	help_label.add_theme_font_size_override("font_size", 17 if compact_landscape or is_phone else 15)
	selected_label.add_theme_font_size_override("font_size", 19 if compact_landscape else 20 if is_phone else 17)
	var mobile_action_height := 48.0 if compact_landscape else 64.0 if is_phone else 54.0
	start_pause_button.custom_minimum_size.y = 48 if compact_landscape else 64 if is_phone else 56
	start_pause_button.add_theme_font_size_override("font_size", 19 if compact_landscape else 20 if is_phone else 19)
	spark_button.custom_minimum_size.y = mobile_action_height
	spark_button.add_theme_font_size_override("font_size", 18 if compact_landscape else 19 if is_phone else 17)
	talk_button.custom_minimum_size.y = mobile_action_height
	talk_button.add_theme_font_size_override("font_size", 18 if compact_landscape else 19 if is_phone else 17)
	focus_button.custom_minimum_size.y = mobile_action_height
	focus_button.add_theme_font_size_override("font_size", 18 if compact_landscape else 19 if is_phone else 17)
	save_button.custom_minimum_size.y = 48 if compact_landscape else 60 if is_phone else 50
	save_button.add_theme_font_size_override("font_size", 17 if compact_landscape else 18 if is_phone else 16)
	load_button.custom_minimum_size.y = 48 if compact_landscape else 60 if is_phone else 50
	load_button.add_theme_font_size_override("font_size", 17 if compact_landscape else 18 if is_phone else 16)
	frost_button.custom_minimum_size.y = mobile_action_height
	frost_button.add_theme_font_size_override("font_size", 18 if compact_landscape else 19 if is_phone else 17)
	ability_row.visible = not compact_landscape
	status_label.add_theme_font_size_override("font_size", 17 if compact_landscape else 18 if is_phone else 15)
	event_log_label.add_theme_font_size_override("font_size", 14 if is_phone else 12)
	menu_content.add_theme_constant_override("separation", 4 if compact_landscape else 5 if is_phone else 5)
	mission_panel.reset_size()
	private_classic_ui.layout(effective_size, is_phone)

func _toggle_locale() -> void:
	var current := TranslationServer.get_locale().substr(0, 2)
	var next_locale := "ru" if current == "en" else "en"
	TranslationServer.set_locale(next_locale)
	_save_user_settings()
	_refresh_localized_ui()

func _load_user_settings() -> void:
	var config := ConfigFile.new()
	if config.load(USER_SETTINGS_PATH) != OK:
		return
	var locale := str(config.get_value("display", "locale", "en"))
	if locale in ["en", "ru"]:
		TranslationServer.set_locale(locale)
	var saved_zoom := float(config.get_value("display", "camera_zoom", BASE_CAMERA_ZOOM.x))
	if is_finite(saved_zoom):
		settings_camera_zoom = clampf(saved_zoom, CAMERA_ZOOM_MIN, CAMERA_ZOOM_MAX)

func _save_user_settings() -> void:
	var config := ConfigFile.new()
	config.set_value("display", "locale", TranslationServer.get_locale().substr(0, 2))
	config.set_value("display", "camera_zoom", settings_camera_zoom)
	var error := config.save(USER_SETTINGS_PATH)
	if error != OK:
		push_warning("Local display settings could not be saved: %s" % error_string(error))

func _open_gameplay_page(page_name: String) -> void:
	if private_classic_ui == null or page_name not in ["trade", "equipment", "settings"]:
		return
	private_classic_ui.refresh_gameplay_windows(mission_state, mission_view, int(mission_state.campaign.gold), settings_camera_zoom)
	private_classic_ui.show_page(page_name)
	private_classic_ui.layout(get_viewport_rect().size, private_classic_ui.is_phone_layout)

func _refresh_gameplay_windows() -> void:
	if private_classic_ui != null and mission_state != null:
		private_classic_ui.refresh_gameplay_windows(mission_state, mission_view, int(mission_state.campaign.gold), settings_camera_zoom)

func _buy_shop_item(owner_id: String, item_def_id: String) -> void:
	var result: Dictionary = trade_system.buy(owner_id, item_def_id)
	if not bool(result.get("ok", false)):
		var failure_key := "ui.not_enough_gold" if str(result.get("reason", "")) == "not_enough_gold" else "ui.shop_unavailable"
		_on_feedback_changed(failure_key, [])
		return
	_refresh_gameplay_windows()
	var definition = mission_state.item_defs_by_id.get(item_def_id)
	var item_name := tr(str(definition.name_key)) if definition != null else item_def_id
	_on_feedback_changed("ui.purchase_complete", [item_name, int(result.price)])

func _sell_inventory_item(owner_id: String, instance_id: String) -> void:
	var instance_record := _inventory_item_record(owner_id, instance_id)
	var result: Dictionary = trade_system.sell(owner_id, instance_id)
	if not bool(result.get("ok", false)):
		_on_feedback_changed("ui.shop_unavailable", [])
		return
	_refresh_gameplay_windows()
	var definition = mission_state.item_defs_by_id.get(str(instance_record.get("item_def_id", "")))
	var item_name := tr(str(definition.name_key)) if definition != null else str(instance_record.get("item_def_id", ""))
	_on_feedback_changed("ui.sale_complete", [item_name, int(result.price)])

func _equip_inventory_item(owner_id: String, instance_id: String) -> void:
	var instance_record := _inventory_item_record(owner_id, instance_id)
	if not mission_state.inventory.equip(owner_id, instance_id):
		_on_feedback_changed("ui.shop_unavailable", [])
		return
	_refresh_gameplay_windows()
	var definition = mission_state.item_defs_by_id.get(str(instance_record.get("item_def_id", "")))
	var item_name := tr(str(definition.name_key)) if definition != null else str(instance_record.get("item_def_id", ""))
	_on_feedback_changed("ui.equip_complete", [item_name])
	_on_selection_changed(owner_id)

func _unequip_inventory_item(owner_id: String, slot: String) -> void:
	var instance_id := str(mission_state.inventory.snapshot(owner_id).get("equipped", {}).get(slot, ""))
	var instance_record := _inventory_item_record(owner_id, instance_id)
	if not mission_state.inventory.unequip(owner_id, slot):
		_on_feedback_changed("ui.shop_unavailable", [])
		return
	_refresh_gameplay_windows()
	var definition = mission_state.item_defs_by_id.get(str(instance_record.get("item_def_id", "")))
	var item_name := tr(str(definition.name_key)) if definition != null else str(instance_record.get("item_def_id", ""))
	_on_feedback_changed("ui.unequip_complete", [item_name])
	_on_selection_changed(owner_id)

func _inventory_item_record(owner_id: String, instance_id: String) -> Dictionary:
	for item_value in mission_state.inventory.snapshot(owner_id).get("items", []):
		if str(item_value.get("id", "")) == instance_id:
			return item_value
	return {}

func _set_camera_zoom(value: float) -> void:
	if not is_finite(value):
		return
	settings_camera_zoom = clampf(value, CAMERA_ZOOM_MIN, CAMERA_ZOOM_MAX)
	if camera != null:
		camera.zoom = Vector2(settings_camera_zoom, settings_camera_zoom)
	_save_user_settings()

func _reset_camera_zoom_setting() -> void:
	_set_camera_zoom(BASE_CAMERA_ZOOM.x)
	_reset_camera_to_overview()

func _cycle_private_map() -> void:
	if private_original_world == null or private_original_world.map_count() < 2:
		return
	var labels: Array[String] = private_original_world.map_labels()
	var next_index := posmod(private_original_world.selected_map_index() + 1, labels.size())
	map_switch_dialog.title = tr("ui.map_switch_action")
	map_switch_dialog.dialog_text = tr("ui.map_switch_confirm") % [labels[next_index]]
	map_switch_dialog.ok_button_text = tr("ui.map_switch_action")
	map_switch_dialog.cancel_button_text = tr("ui.cancel")
	map_switch_dialog.popup_centered()

func _confirm_private_map_switch() -> void:
	if private_original_world == null or private_original_world.map_count() < 2:
		return
	if not private_original_world.cycle_map():
		return
	var root_window := get_tree().root
	root_window.set_meta("private_local_map_index", private_original_world.selected_map_index())
	root_window.set_meta("private_local_map_switch_reset", true)
	root_window.set_meta("private_local_map_switch_label", private_original_world.selected_map_label())
	get_tree().reload_current_scene()

func _refresh_localized_ui() -> void:
	if quest_title_label == null:
		return
	quest_title_label.text = tr("quest.green_march.title")
	menu_button.text = tr("ui.menu")
	subtitle_label.text = tr("ui.prototype")
	private_map_button.visible = private_original_world != null and private_original_world.map_count() > 1
	if private_map_button.visible:
		private_map_button.text = tr("ui.map_switch") % [private_original_world.selected_map_label()]
	help_label.text = tr("ui.help").replace("\\n", "\n")
	start_pause_button.text = tr("ui.pause") if is_simulation_running else tr("ui.resume") if has_started else tr("ui.start")
	spark_button.text = tr("ability.spark.name")
	frost_button.text = tr("ability.frost_nova.name")
	talk_button.text = tr("ui.talk")
	focus_button.text = tr("ui.focus_hero")
	save_button.text = tr("ui.save")
	load_button.text = tr("ui.load")
	var locale := TranslationServer.get_locale().substr(0, 2)
	language_button.text = "EN/RU" if locale == "en" else "RU/EN"
	if mission_view != null:
		mission_view.refresh_localized_view()
		_on_selection_changed(str(mission_view.selected_unit_id))
	if private_classic_ui != null:
		private_classic_ui.refresh_localized_ui(mission_state, mission_view)
	if not status_record.is_empty() and status_label != null:
		status_label.text = _format_message(status_record)
	_refresh_event_log()

func _format_message(record: Dictionary) -> String:
	var key := str(record.get("key", ""))
	if key.is_empty():
		return ""
	var message := tr(key)
	if message == key:
		return key
	var args: Array = []
	if record.has("event"):
		args = _simulation_event_args(key, record.event)
	else:
		for value in record.get("args", []):
			if value is Dictionary and value.has("unit_id"):
				args.append(_localized_unit_name(str(value.unit_id)))
			else:
				args.append(value)
	if not args.is_empty():
		message = message % args
	return message

func _refresh_event_log() -> void:
	if event_log_label == null:
		return
	var rendered: Array[String] = []
	for record in event_messages:
		rendered.append(_format_message(record))
	event_log_label.text = "\n".join(rendered)

func _toggle_menu() -> void:
	if private_classic_ui == null:
		menu_content.visible = not menu_content.visible
		return
	var opening: bool = not private_classic_ui.is_menu_open()
	if opening:
		resume_after_menu = is_simulation_running
		if resume_after_menu:
			is_simulation_running = false
			start_pause_button.text = tr("ui.resume")
			_on_feedback_changed("ui.simulation_paused", [])
	elif resume_after_menu:
		is_simulation_running = true
		resume_after_menu = false
		start_pause_button.text = tr("ui.pause")
		_on_feedback_changed("ui.simulation_running", [])
	private_classic_ui.set_menu_open(opening)
	menu_content.visible = not opening

func _toggle_simulation() -> void:
	is_simulation_running = not is_simulation_running
	if is_simulation_running:
		has_started = true
	start_pause_button.text = tr("ui.pause") if is_simulation_running else tr("ui.resume")
	_on_feedback_changed("ui.simulation_running" if is_simulation_running else "ui.simulation_paused", [])

func _on_selection_changed(unit_id: String) -> void:
	var unit = mission_state.units_by_id.get(unit_id)
	if unit != null and selected_label != null:
		selected_label.text = tr("ui.selected") % [mission_view.localized_unit_name(unit), unit.hp, unit.max_hp]
		health_bar.max_value = maxf(float(unit.max_hp), 1.0)
		health_bar.value = float(unit.hp)
		if frost_button != null:
			frost_button.disabled = not unit.ability_ids.has("frost_nova")

func _on_feedback_changed(message_key: String, message_args: Array) -> void:
	if status_label == null or message_key.is_empty():
		return
	_record_message({"key": message_key, "args": message_args.duplicate(true)})

func _record_message(record: Dictionary) -> void:
	status_record = record.duplicate(true)
	status_label.text = _format_message(status_record)
	event_messages.push_front(status_record.duplicate(true))
	while event_messages.size() > 3:
		event_messages.pop_back()
	_refresh_event_log()

func _on_simulation_event(event: Dictionary) -> void:
	if str(event.get("type", "")) == "ai_profile":
		return
	var key := str(event.get("message_key", ""))
	if not key.is_empty():
		_record_message({"key": key, "event": event.duplicate(true)})
		_on_selection_changed(str(mission_view.selected_unit_id))

func _simulation_event_args(key: String, event: Dictionary) -> Array:
	var actor_id := str(event.get("actor_id", event.get("unit_id", "")))
	var target_id := str(event.get("target_id", event.get("target_unit_id", "")))
	var actor_name := _localized_unit_name(actor_id)
	var target_name := _localized_unit_name(target_id)
	match key:
		"event.command_unknown":
			return [str(event.get("command_type", ""))]
		"event.move_no_path":
			return [str(event.get("target_cell", ""))]
		"event.move_already_there", "event.move_stopped", "event.move_arrived":
			return [actor_name]
		"event.move_started", "event.unit_moved":
			return [actor_name, str(event.get("target_cell", event.get("cell", "")))]
		"event.ability_rejected":
			return [tr(str(event.get("reason_key", "ability.error.invalid_target")))]
		"event.ability_hit":
			return [actor_name, target_name, int(event.get("damage", 0)), int(event.get("hp", 0)), int(event.get("max_hp", 0))]
		"event.status_applied":
			return [target_name, tr("status." + str(event.get("status_id", "unknown")))]
		"event.enemy_defeated":
			return [actor_name, target_name]
		"event.interaction_move_adjacent", "event.interaction_no_dialogue":
			return [self._localized_unit_name(str(event.get("target_unit_id", "")))]
		"event.interaction_dialogue":
			return [self._localized_unit_name(str(event.get("target_unit_id", ""))), tr(str(event.get("text_key", "")))]
		"event.ai_wait":
			return [actor_name]
		"event.ai_advance":
			return [actor_name, target_name]
		"event.ai_attack":
			return [actor_name, target_name, int(event.get("damage", 0))]
		"event.ai_target_defeated":
			return [target_name, actor_name]
	return []

func _localized_unit_name(unit_id: String) -> String:
	if unit_id.is_empty() or mission_state == null:
		return unit_id
	return mission_view.localized_unit_name(mission_state.units_by_id.get(unit_id))

func _center_camera_on_selected() -> void:
	if camera == null or mission_view == null or mission_state == null:
		return
	var selected_unit = mission_state.units_by_id.get(str(mission_view.selected_unit_id))
	if selected_unit != null:
		camera.position = GridMathScript.cell_to_local(selected_unit.cell)

func _reset_camera_to_overview() -> void:
	if camera == null or mission_state == null:
		return
	var map_center := GridMathScript.map_center(mission_state.width, mission_state.height)
	var initial_hero = mission_state.units_by_id.get("hero_lyra")
	var hero_position := GridMathScript.cell_to_local(initial_hero.cell) if initial_hero != null else map_center
	camera.position = hero_position.lerp(map_center, 0.30)
	settings_camera_zoom = BASE_CAMERA_ZOOM.x
	camera.zoom = Vector2(settings_camera_zoom, settings_camera_zoom)
	_save_user_settings()

func _save_game() -> void:
	var result: Dictionary = save_service.save_state(mission_state.to_save_dictionary())
	if bool(result.get("ok", false)):
		_on_feedback_changed("ui.saved", [])
	else:
		_on_feedback_changed("ui.save_failed", ["; ".join(result.get("errors", []))])

func _load_game() -> void:
	if not FileAccess.file_exists(SaveServiceScript.DEFAULT_SAVE_PATH):
		_on_feedback_changed("ui.no_save", [])
		return
	var result: Dictionary = save_service.load_state(SaveServiceScript.DEFAULT_SAVE_PATH, known_item_def_ids)
	if not bool(result.get("ok", false)):
		_on_feedback_changed("ui.load_failed", ["; ".join(result.get("errors", []))])
		return
	get_tree().reload_current_scene()

func _on_camera_pan_requested(screen_delta: Vector2) -> void:
	if camera != null:
		camera.position -= screen_delta / camera.zoom

func _on_camera_zoom_requested(scale: float, screen_anchor: Vector2) -> void:
	if camera == null or not is_finite(scale) or scale <= 0.0:
		return
	var viewport_center := get_viewport_rect().size * 0.5
	var world_before := camera.position + (screen_anchor - viewport_center) / camera.zoom
	var next_zoom := clampf(camera.zoom.x * scale, CAMERA_ZOOM_MIN, CAMERA_ZOOM_MAX)
	camera.zoom = Vector2(next_zoom, next_zoom)
	settings_camera_zoom = next_zoom
	_save_user_settings()
	var world_after := camera.position + (screen_anchor - viewport_center) / camera.zoom
	camera.position += world_before - world_after
