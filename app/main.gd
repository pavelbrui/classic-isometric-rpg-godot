extends Node2D

const MissionLoaderScript = preload("res://content/mission_loader.gd")
const MissionStateScript = preload("res://content/mission_state.gd")
const TacticalSimulationScript = preload("res://simulation/tactical_simulation.gd")
const MissionViewScript = preload("res://presentation/mission_view.gd")
const GridMathScript = preload("res://simulation/grid_math.gd")
const InputRouterScript = preload("res://input/input_router.gd")
const SaveServiceScript = preload("res://persistence/save_service.gd")

const BASE_CAMERA_ZOOM := Vector2(0.66, 0.76)
const CAMERA_ZOOM_MIN := 0.42
const CAMERA_ZOOM_MAX := 1.15

var mission_state: Variant
var simulation: Variant
var mission_view: Variant
var selected_label: Label
var event_log_label: Label
var status_label: Label
var event_messages: Array[Dictionary] = []
var status_record: Dictionary = {}
var camera: Camera2D
var input_router: Node
var save_service: RefCounted
var known_item_def_ids: Array[String] = []
var startup_message: String = ""
var is_simulation_running: bool = false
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
var save_button: Button
var load_button: Button
var has_started: bool = false

func _ready() -> void:
	startup_message = "ui.mission_ready"
	var loaded := MissionLoaderScript.load_fixture("res://content/fixtures/mission_01.json")
	if not bool(loaded.get("ok", false)):
		push_error("Mission load failed: %s" % str(loaded.get("errors", [])))
		return

	mission_state = MissionStateScript.new()
	var state_errors: Array[String] = mission_state.configure(loaded.data)
	if not state_errors.is_empty():
		push_error("Mission state failed validation: %s" % str(state_errors))
		return
	save_service = SaveServiceScript.new()
	for item_id in mission_state.item_defs_by_id.keys():
		known_item_def_ids.append(str(item_id))
	if FileAccess.file_exists(SaveServiceScript.DEFAULT_SAVE_PATH):
		var saved: Dictionary = save_service.load_state(SaveServiceScript.DEFAULT_SAVE_PATH, known_item_def_ids)
		if bool(saved.get("ok", false)):
			var restore_errors: Array[String] = mission_state.restore_save_dictionary(saved.data)
			if restore_errors.is_empty():
					startup_message = "ui.mission_loaded"
			else:
				push_warning("Saved mission state was not applied: %s" % str(restore_errors))
		else:
			push_warning("Saved game could not be loaded: %s" % str(saved.get("errors", [])))

	simulation = TacticalSimulationScript.new(mission_state)
	mission_view = MissionViewScript.new()
	mission_view.name = "MissionView"
	add_child(mission_view)
	mission_view.setup(mission_state, simulation)
	mission_view.selection_changed.connect(_on_selection_changed)
	mission_view.feedback_changed.connect(_on_feedback_changed)
	mission_view.simulation_event.connect(_on_simulation_event)

	camera = Camera2D.new()
	camera.name = "Camera2D"
	var initial_hero = mission_state.units_by_id.get("hero_lyra")
	# Bias the opening toward the party so the left HUD does not hide it.
	# The camera can still be freely panned and zoomed across the whole map.
	var map_center := GridMathScript.map_center(mission_state.width, mission_state.height)
	var hero_position := GridMathScript.cell_to_local(initial_hero.cell) if initial_hero != null else map_center
	camera.position = map_center.lerp(hero_position, 0.65)
	camera.zoom = BASE_CAMERA_ZOOM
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

func _process(delta: float) -> void:
	if simulation != null and is_simulation_running:
		simulation.advance(delta)
	if mission_view != null:
		mission_view.sync_view()

func _build_mission_ui() -> void:
	var canvas := CanvasLayer.new()
	canvas.name = "MissionUI"
	add_child(canvas)

	mission_panel = PanelContainer.new()
	mission_panel.name = "MissionPanel"
	mission_panel.position = Vector2(18, 18)
	mission_panel.custom_minimum_size = Vector2(332, 0)
	mission_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var style := StyleBoxFlat.new()
	style.bg_color = Color8(25, 24, 22, 232)
	style.border_color = Color8(145, 119, 72, 235)
	style.set_border_width_all(2)
	style.set_corner_radius_all(3)
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.50)
	style.shadow_size = 7
	style.content_margin_left = 11.0
	style.content_margin_right = 11.0
	style.content_margin_top = 9.0
	style.content_margin_bottom = 9.0
	mission_panel.add_theme_stylebox_override("panel", style)
	canvas.add_child(mission_panel)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 7)
	mission_panel.add_child(column)

	var header := HBoxContainer.new()
	column.add_child(header)
	quest_title_label = Label.new()
	quest_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quest_title_label.add_theme_font_size_override("font_size", 22)
	quest_title_label.add_theme_color_override("font_color", Color8(224, 197, 132))
	quest_title_label.add_theme_constant_override("outline_size", 1)
	quest_title_label.add_theme_color_override("font_outline_color", Color8(24, 20, 16))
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
	var divider := ColorRect.new()
	divider.custom_minimum_size.y = 1
	divider.color = Color8(139, 108, 57, 190)
	column.add_child(divider)

	menu_content = VBoxContainer.new()
	menu_content.add_theme_constant_override("separation", 5)
	column.add_child(menu_content)

	subtitle_label = Label.new()
	subtitle_label.add_theme_font_size_override("font_size", 16)
	subtitle_label.add_theme_color_override("font_color", Color8(157, 171, 143))
	menu_content.add_child(subtitle_label)

	help_label = Label.new()
	help_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help_label.custom_minimum_size.x = 320
	help_label.add_theme_font_size_override("font_size", 15)
	menu_content.add_child(help_label)

	selected_label = Label.new()
	selected_label.name = "SelectedUnit"
	selected_label.text = ""
	selected_label.add_theme_font_size_override("font_size", 17)
	selected_label.add_theme_color_override("font_color", Color(0.56, 0.82, 0.93))
	menu_content.add_child(selected_label)

	start_pause_button = Button.new()
	start_pause_button.name = "StartPause"
	start_pause_button.text = tr("ui.start")
	start_pause_button.custom_minimum_size.y = 56
	start_pause_button.add_theme_font_size_override("font_size", 19)
	_style_classic_button(start_pause_button, true)
	start_pause_button.pressed.connect(_toggle_simulation)
	menu_content.add_child(start_pause_button)

	var button_row := HBoxContainer.new()
	menu_content.add_child(button_row)
	spark_button = Button.new()
	spark_button.custom_minimum_size.y = 54
	spark_button.add_theme_font_size_override("font_size", 17)
	spark_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_classic_button(spark_button)
	spark_button.pressed.connect(mission_view.try_cast_nearest_enemy)
	button_row.add_child(spark_button)
	talk_button = Button.new()
	talk_button.custom_minimum_size.y = 54
	talk_button.add_theme_font_size_override("font_size", 17)
	talk_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_classic_button(talk_button)
	talk_button.pressed.connect(mission_view.try_interact_nearest_npc)
	button_row.add_child(talk_button)
	focus_button = Button.new()
	focus_button.custom_minimum_size.y = 54
	focus_button.add_theme_font_size_override("font_size", 17)
	focus_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_classic_button(focus_button)
	focus_button.pressed.connect(_center_camera_on_selected)
	button_row.add_child(focus_button)

	var save_row := HBoxContainer.new()
	menu_content.add_child(save_row)
	save_button = Button.new()
	save_button.custom_minimum_size.y = 50
	save_button.add_theme_font_size_override("font_size", 16)
	save_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_classic_button(save_button)
	save_button.pressed.connect(_save_game)
	save_row.add_child(save_button)
	load_button = Button.new()
	load_button.custom_minimum_size.y = 50
	load_button.add_theme_font_size_override("font_size", 16)
	load_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_classic_button(load_button)
	load_button.pressed.connect(_load_game)
	save_row.add_child(load_button)

	status_label = Label.new()
	status_label.name = "Status"
	status_label.text = tr("ui.ready")
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.custom_minimum_size = Vector2(320, 30)
	status_label.add_theme_font_size_override("font_size", 15)
	status_label.add_theme_color_override("font_color", Color8(231, 218, 183))
	menu_content.add_child(status_label)

	event_log_label = Label.new()
	event_log_label.name = "EventLog"
	event_log_label.text = ""
	event_log_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	event_log_label.custom_minimum_size = Vector2(320, 0)
	event_log_label.add_theme_font_size_override("font_size", 12)
	event_log_label.add_theme_color_override("font_color", Color8(177, 169, 143))
	menu_content.add_child(event_log_label)
	_refresh_localized_ui()

func _style_classic_button(button: Button, featured: bool = false) -> void:
	var base_fill := Color8(48, 44, 37) if not featured else Color8(64, 55, 38)
	var base_border := Color8(111, 99, 72) if not featured else Color8(179, 143, 77)
	button.add_theme_stylebox_override("normal", _button_style(base_fill, base_border))
	button.add_theme_stylebox_override("hover", _button_style(Color8(82, 67, 42), Color8(210, 174, 94)))
	button.add_theme_stylebox_override("pressed", _button_style(Color8(38, 57, 44), Color8(188, 151, 78)))
	button.add_theme_stylebox_override("disabled", _button_style(Color8(48, 42, 34), Color8(84, 73, 53)))
	button.add_theme_stylebox_override("focus", _button_style(Color8(67, 54, 36), Color8(226, 194, 116)))
	button.add_theme_color_override("font_color", Color8(231, 218, 183))
	button.add_theme_color_override("font_hover_color", Color8(255, 237, 188))
	button.add_theme_color_override("font_pressed_color", Color8(222, 201, 148))
	button.add_theme_color_override("font_disabled_color", Color8(134, 125, 105))
	button.add_theme_color_override("font_focus_color", Color8(255, 237, 188))

func _button_style(fill: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(2)
	style.content_margin_left = 7.0
	style.content_margin_right = 7.0
	style.content_margin_top = 4.0
	style.content_margin_bottom = 4.0
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.24)
	style.shadow_size = 2
	return style

func _apply_responsive_layout(viewport_size: Vector2 = Vector2.ZERO) -> void:
	if mission_panel == null:
		return
	var effective_size := viewport_size if viewport_size.x > 0.0 else get_viewport_rect().size
	if effective_size.x <= 0.0 or effective_size.y <= 0.0:
		return
	var is_phone := minf(effective_size.x, effective_size.y) < 700.0
	var compact_landscape := is_phone and effective_size.x > effective_size.y
	var panel_width := 355.0 if compact_landscape else 550.0 if is_phone else 332.0
	var content_width := panel_width - 36.0 if is_phone else 320.0
	mission_panel.custom_minimum_size.x = panel_width
	subtitle_label.visible = not compact_landscape
	help_label.visible = not compact_landscape
	event_log_label.visible = not compact_landscape
	help_label.custom_minimum_size.x = content_width
	selected_label.custom_minimum_size.x = content_width if is_phone else 0.0
	selected_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if is_phone else TextServer.AUTOWRAP_OFF
	status_label.custom_minimum_size = Vector2(content_width, 40.0 if is_phone else 34.0)
	event_log_label.custom_minimum_size.x = content_width
	quest_title_label.add_theme_font_size_override("font_size", 27 if is_phone else 22)
	language_button.custom_minimum_size = Vector2(64, 64) if is_phone else Vector2(58, 60)
	language_button.add_theme_font_size_override("font_size", 19 if is_phone else 17)
	menu_button.custom_minimum_size = Vector2(74, 64) if is_phone else Vector2(70, 60)
	menu_button.add_theme_font_size_override("font_size", 20 if is_phone else 19)
	subtitle_label.add_theme_font_size_override("font_size", 18 if is_phone else 16)
	help_label.add_theme_font_size_override("font_size", 20 if is_phone else 15)
	selected_label.add_theme_font_size_override("font_size", 22 if is_phone else 17)
	start_pause_button.custom_minimum_size.y = 72 if is_phone else 56
	start_pause_button.add_theme_font_size_override("font_size", 23 if is_phone else 19)
	spark_button.custom_minimum_size.y = 72 if is_phone else 54
	spark_button.add_theme_font_size_override("font_size", 21 if is_phone else 17)
	talk_button.custom_minimum_size.y = 72 if is_phone else 54
	talk_button.add_theme_font_size_override("font_size", 21 if is_phone else 17)
	focus_button.custom_minimum_size.y = 72 if is_phone else 54
	focus_button.add_theme_font_size_override("font_size", 21 if is_phone else 17)
	save_button.custom_minimum_size.y = 72 if is_phone else 50
	save_button.add_theme_font_size_override("font_size", 21 if is_phone else 16)
	load_button.custom_minimum_size.y = 72 if is_phone else 50
	load_button.add_theme_font_size_override("font_size", 21 if is_phone else 16)
	status_label.add_theme_font_size_override("font_size", 20 if is_phone else 15)
	event_log_label.add_theme_font_size_override("font_size", 16 if is_phone else 12)
	menu_content.add_theme_constant_override("separation", 8 if is_phone else 5)

func _toggle_locale() -> void:
	var current := TranslationServer.get_locale().substr(0, 2)
	TranslationServer.set_locale("ru" if current == "en" else "en")
	_refresh_localized_ui()

func _refresh_localized_ui() -> void:
	if quest_title_label == null:
		return
	quest_title_label.text = tr("quest.green_march.title")
	menu_button.text = tr("ui.menu")
	subtitle_label.text = tr("ui.prototype")
	help_label.text = tr("ui.help").replace("\\n", "\n")
	start_pause_button.text = tr("ui.pause") if is_simulation_running else tr("ui.resume") if has_started else tr("ui.start")
	spark_button.text = tr("ability.spark.name")
	talk_button.text = tr("ui.talk")
	focus_button.text = tr("ui.focus_hero")
	save_button.text = tr("ui.save")
	load_button.text = tr("ui.load")
	var locale := TranslationServer.get_locale().substr(0, 2)
	language_button.text = "EN/RU" if locale == "en" else "RU/EN"
	if mission_view != null:
		mission_view.refresh_localized_view()
		_on_selection_changed(str(mission_view.selected_unit_id))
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
	menu_content.visible = not menu_content.visible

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
	camera.position = map_center.lerp(hero_position, 0.65)
	camera.zoom = BASE_CAMERA_ZOOM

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
	var next_zoom_x := clampf(camera.zoom.x * scale, CAMERA_ZOOM_MIN, CAMERA_ZOOM_MAX)
	var zoom_ratio := BASE_CAMERA_ZOOM.y / BASE_CAMERA_ZOOM.x
	camera.zoom = Vector2(next_zoom_x, next_zoom_x * zoom_ratio)
	var world_after := camera.position + (screen_anchor - viewport_center) / camera.zoom
	camera.position += world_before - world_after
