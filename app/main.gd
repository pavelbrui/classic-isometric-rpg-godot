extends Node2D

const MissionLoaderScript = preload("res://content/mission_loader.gd")
const MissionStateScript = preload("res://content/mission_state.gd")
const TacticalSimulationScript = preload("res://simulation/tactical_simulation.gd")
const MissionViewScript = preload("res://presentation/mission_view.gd")
const GridMathScript = preload("res://simulation/grid_math.gd")
const InputRouterScript = preload("res://input/input_router.gd")
const SaveServiceScript = preload("res://persistence/save_service.gd")

var mission_state: Variant
var simulation: Variant
var mission_view: Variant
var selected_label: Label
var event_log_label: Label
var status_label: Label
var event_messages: Array[String] = []
var camera: Camera2D
var input_router: Node
var save_service: RefCounted
var known_item_def_ids: Array[String] = []
var startup_message: String = ""
var is_simulation_running: bool = false
var start_pause_button: Button
var menu_content: VBoxContainer

func _ready() -> void:
	startup_message = tr("ui.mission_ready")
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
				startup_message = tr("ui.mission_loaded")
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
	camera.position = GridMathScript.cell_to_local(initial_hero.cell) if initial_hero != null else GridMathScript.map_center(mission_state.width, mission_state.height)
	camera.zoom = Vector2(0.9, 0.9)
	camera.enabled = true
	add_child(camera)
	camera.make_current()

	input_router = InputRouterScript.new()
	input_router.name = "InputRouter"
	add_child(input_router)
	input_router.world_tapped.connect(mission_view.handle_world_tap)
	input_router.camera_pan_requested.connect(_on_camera_pan_requested)
	input_router.camera_zoom_requested.connect(_on_camera_zoom_requested)
	input_router.ability_requested.connect(mission_view.try_cast_nearest_enemy)
	input_router.interact_requested.connect(mission_view.try_interact_nearest_npc)

	_build_mission_ui()
	mission_view.select_unit("hero_lyra")
	_on_feedback_changed(startup_message)

func _process(delta: float) -> void:
	if simulation != null and is_simulation_running:
		simulation.advance(delta)
	if mission_view != null:
		mission_view.sync_view()

func _build_mission_ui() -> void:
	var canvas := CanvasLayer.new()
	canvas.name = "MissionUI"
	add_child(canvas)

	var panel := PanelContainer.new()
	panel.name = "MissionPanel"
	panel.position = Vector2(12, 12)
	panel.custom_minimum_size = Vector2(350, 0)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.055, 0.09, 0.085, 0.94)
	style.border_color = Color(0.42, 0.58, 0.45, 0.9)
	style.set_border_width_all(1)
	style.set_corner_radius_all(7)
	style.content_margin_left = 12.0
	style.content_margin_right = 12.0
	style.content_margin_top = 10.0
	style.content_margin_bottom = 10.0
	panel.add_theme_stylebox_override("panel", style)
	canvas.add_child(panel)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 7)
	panel.add_child(column)

	var header := HBoxContainer.new()
	column.add_child(header)
	var title := Label.new()
	title.text = tr("quest.green_march.title")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 23)
	title.add_theme_color_override("font_color", Color(0.88, 0.82, 0.58))
	header.add_child(title)
	var menu_button := Button.new()
	menu_button.text = tr("ui.menu")
	menu_button.custom_minimum_size = Vector2(70, 60)
	menu_button.add_theme_font_size_override("font_size", 19)
	menu_button.pressed.connect(_toggle_menu)
	header.add_child(menu_button)

	menu_content = VBoxContainer.new()
	menu_content.add_theme_constant_override("separation", 6)
	column.add_child(menu_content)

	var subtitle := Label.new()
	subtitle.text = tr("ui.prototype")
	subtitle.add_theme_font_size_override("font_size", 16)
	subtitle.add_theme_color_override("font_color", Color(0.68, 0.78, 0.70))
	menu_content.add_child(subtitle)

	var help := Label.new()
	help.text = tr("ui.help").replace("\\n", "\n")
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help.custom_minimum_size.x = 320
	help.add_theme_font_size_override("font_size", 17)
	menu_content.add_child(help)

	selected_label = Label.new()
	selected_label.name = "SelectedUnit"
	selected_label.text = ""
	selected_label.add_theme_font_size_override("font_size", 19)
	selected_label.add_theme_color_override("font_color", Color(0.56, 0.82, 0.93))
	menu_content.add_child(selected_label)

	start_pause_button = Button.new()
	start_pause_button.name = "StartPause"
	start_pause_button.text = tr("ui.start")
	start_pause_button.custom_minimum_size.y = 66
	start_pause_button.add_theme_font_size_override("font_size", 21)
	start_pause_button.pressed.connect(_toggle_simulation)
	menu_content.add_child(start_pause_button)

	var button_row := HBoxContainer.new()
	menu_content.add_child(button_row)
	var spark_button := Button.new()
	spark_button.text = tr("ability.spark.name") + " [F]"
	spark_button.custom_minimum_size.y = 66
	spark_button.add_theme_font_size_override("font_size", 19)
	spark_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spark_button.pressed.connect(mission_view.try_cast_nearest_enemy)
	button_row.add_child(spark_button)
	var talk_button := Button.new()
	talk_button.text = tr("ui.talk") + " [E]"
	talk_button.custom_minimum_size.y = 66
	talk_button.add_theme_font_size_override("font_size", 19)
	talk_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	talk_button.pressed.connect(mission_view.try_interact_nearest_npc)
	button_row.add_child(talk_button)

	var save_row := HBoxContainer.new()
	menu_content.add_child(save_row)
	var save_button := Button.new()
	save_button.text = tr("ui.save")
	save_button.custom_minimum_size.y = 66
	save_button.add_theme_font_size_override("font_size", 19)
	save_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save_button.pressed.connect(_save_game)
	save_row.add_child(save_button)
	var load_button := Button.new()
	load_button.text = tr("ui.load")
	load_button.custom_minimum_size.y = 66
	load_button.add_theme_font_size_override("font_size", 19)
	load_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	load_button.pressed.connect(_load_game)
	save_row.add_child(load_button)

	status_label = Label.new()
	status_label.name = "Status"
	status_label.text = "Ready."
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.custom_minimum_size = Vector2(320, 34)
	status_label.add_theme_font_size_override("font_size", 17)
	status_label.add_theme_color_override("font_color", Color(0.91, 0.88, 0.75))
	menu_content.add_child(status_label)

	event_log_label = Label.new()
	event_log_label.name = "EventLog"
	event_log_label.text = ""
	event_log_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	event_log_label.custom_minimum_size = Vector2(320, 0)
	event_log_label.add_theme_font_size_override("font_size", 14)
	event_log_label.add_theme_color_override("font_color", Color(0.67, 0.75, 0.68))
	menu_content.add_child(event_log_label)

func _toggle_menu() -> void:
	menu_content.visible = not menu_content.visible

func _toggle_simulation() -> void:
	is_simulation_running = not is_simulation_running
	start_pause_button.text = tr("ui.pause") if is_simulation_running else tr("ui.resume")
	_on_feedback_changed(tr("ui.simulation_running") if is_simulation_running else tr("ui.simulation_paused"))

func _on_selection_changed(unit_id: String) -> void:
	var unit = mission_state.units_by_id.get(unit_id)
	if unit != null and selected_label != null:
		selected_label.text = tr("ui.selected") % [unit.display_name, unit.hp, unit.max_hp]

func _on_feedback_changed(message: String) -> void:
	if status_label == null or message.is_empty():
		return
	status_label.text = message
	event_messages.push_front(message)
	while event_messages.size() > 3:
		event_messages.pop_back()
	if event_log_label != null:
		event_log_label.text = "\n".join(event_messages)

func _on_simulation_event(event: Dictionary) -> void:
	_on_feedback_changed(str(event.get("message", "")))

func _save_game() -> void:
	var result: Dictionary = save_service.save_state(mission_state.to_save_dictionary())
	if bool(result.get("ok", false)):
		_on_feedback_changed(tr("ui.saved"))
	else:
		_on_feedback_changed("Save failed: %s" % "; ".join(result.get("errors", [])))

func _load_game() -> void:
	if not FileAccess.file_exists(SaveServiceScript.DEFAULT_SAVE_PATH):
		_on_feedback_changed(tr("ui.no_save"))
		return
	var result: Dictionary = save_service.load_state(SaveServiceScript.DEFAULT_SAVE_PATH, known_item_def_ids)
	if not bool(result.get("ok", false)):
		_on_feedback_changed("Load failed: %s" % "; ".join(result.get("errors", [])))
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
	var next_zoom := clampf(camera.zoom.x * scale, 0.45, 1.4)
	camera.zoom = Vector2.ONE * next_zoom
	var world_after := camera.position + (screen_anchor - viewport_center) / camera.zoom
	camera.position += world_before - world_after
