extends Control

const MissionBriefingMapScript = preload("res://presentation/mission_briefing_map.gd")

signal start_requested
signal back_requested

var mission_state: Variant
var fixture_data: Dictionary = {}
var ui_theme: Theme
var mission_title_label: Label
var mission_subtitle_label: Label
var briefing_title_label: Label
var description_heading_label: Label
var description_label: Label
var preview_heading_label: Label
var objectives_heading_label: Label
var objectives_container: VBoxContainer
var objective_labels: Array[Label] = []
var chest_count_label: Label
var body_grid: GridContainer
var map_preview: Control
var scroll_container: ScrollContainer
var briefing_panel: PanelContainer
var back_button: Button
var start_button: Button
var _ready_for_layout: bool = false

func setup(state: Variant, fixture: Dictionary, theme: Theme, initially_visible: bool = true) -> void:
	mission_state = state
	fixture_data = fixture.duplicate(true)
	ui_theme = theme
	visible = initially_visible
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_interface()
	refresh_localized_ui("", "")
	_apply_responsive_layout()

func _ready() -> void:
	_ready_for_layout = true
	get_viewport().size_changed.connect(_apply_responsive_layout)
	_apply_responsive_layout()

func _build_interface() -> void:
	var dimmer := ColorRect.new()
	dimmer.name = "BriefingBackdrop"
	dimmer.color = Color(0.025, 0.04, 0.03, 0.78)
	dimmer.mouse_filter = Control.MOUSE_FILTER_STOP
	dimmer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dimmer)

	briefing_panel = PanelContainer.new()
	briefing_panel.name = "BriefingPanel"
	briefing_panel.theme = ui_theme
	briefing_panel.theme_type_variation = &"WindowPanel"
	briefing_panel.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	briefing_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(briefing_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_top", 15)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_bottom", 15)
	briefing_panel.add_child(margin)
	var layout := VBoxContainer.new()
	layout.name = "BriefingLayout"
	layout.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	layout.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_theme_constant_override("separation", 10)
	margin.add_child(layout)

	scroll_container = ScrollContainer.new()
	scroll_container.name = "BriefingScroll"
	scroll_container.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(scroll_container)

	var content := VBoxContainer.new()
	content.name = "BriefingContent"
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 10)
	scroll_container.add_child(content)

	briefing_title_label = Label.new()
	briefing_title_label.name = "BriefingTitle"
	briefing_title_label.theme_type_variation = &"Ribbon"
	briefing_title_label.add_theme_font_size_override("font_size", 16)
	content.add_child(briefing_title_label)

	mission_title_label = Label.new()
	mission_title_label.name = "BriefingMissionTitle"
	mission_title_label.theme_type_variation = &"Title"
	mission_title_label.add_theme_font_size_override("font_size", 26)
	mission_title_label.add_theme_color_override("font_color", Color8(66, 45, 26))
	mission_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(mission_title_label)

	mission_subtitle_label = Label.new()
	mission_subtitle_label.name = "BriefingSubtitle"
	mission_subtitle_label.theme_type_variation = &"Ink"
	mission_subtitle_label.add_theme_font_size_override("font_size", 15)
	content.add_child(mission_subtitle_label)

	var description_panel := PanelContainer.new()
	description_panel.name = "BriefingDescriptionPanel"
	description_panel.theme = ui_theme
	content.add_child(description_panel)
	var description_box := VBoxContainer.new()
	description_box.add_theme_constant_override("separation", 5)
	description_panel.add_child(description_box)
	description_heading_label = Label.new()
	description_heading_label.theme_type_variation = &"Ribbon"
	description_heading_label.add_theme_font_size_override("font_size", 15)
	description_box.add_child(description_heading_label)
	description_label = Label.new()
	description_label.name = "BriefingDescription"
	description_label.theme_type_variation = &"Ink"
	description_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description_label.add_theme_font_size_override("font_size", 16)
	description_box.add_child(description_label)

	body_grid = GridContainer.new()
	body_grid.name = "BriefingBody"
	body_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_grid.add_theme_constant_override("h_separation", 12)
	body_grid.add_theme_constant_override("v_separation", 10)
	content.add_child(body_grid)

	var preview_panel := PanelContainer.new()
	preview_panel.name = "TacticalPreviewPanel"
	preview_panel.theme = ui_theme
	preview_panel.custom_minimum_size = Vector2(320.0, 0.0)
	preview_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview_panel.size_flags_stretch_ratio = 1.15
	body_grid.add_child(preview_panel)
	var preview_box := VBoxContainer.new()
	preview_box.add_theme_constant_override("separation", 7)
	preview_panel.add_child(preview_box)
	preview_heading_label = Label.new()
	preview_heading_label.theme_type_variation = &"Ribbon"
	preview_heading_label.add_theme_font_size_override("font_size", 15)
	preview_box.add_child(preview_heading_label)
	map_preview = MissionBriefingMapScript.new()
	map_preview.name = "TacticalMapPreview"
	map_preview.configure(mission_state, fixture_data)
	map_preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_preview.custom_minimum_size = Vector2(0.0, 220.0)
	preview_box.add_child(map_preview)
	var legend := HFlowContainer.new()
	legend.name = "TacticalMapLegend"
	legend.add_theme_constant_override("h_separation", 9)
	legend.add_theme_constant_override("v_separation", 4)
	preview_box.add_child(legend)
	legend.add_child(_make_legend_item("S", "ui.briefing.legend.start", Color8(107, 217, 220)))
	legend.add_child(_make_legend_item("E", "ui.briefing.legend.enemy", Color8(207, 99, 83)))
	legend.add_child(_make_legend_item("B", "ui.briefing.legend.boss", Color8(255, 220, 104)))
	legend.add_child(_make_legend_item("N", "ui.briefing.legend.npc", Color8(231, 193, 99)))
	legend.add_child(_make_legend_item("C", "ui.briefing.legend.chest", Color8(236, 172, 76)))
	chest_count_label = Label.new()
	chest_count_label.name = "BriefingChestCount"
	chest_count_label.theme_type_variation = &"Ink"
	chest_count_label.add_theme_font_size_override("font_size", 13)
	preview_box.add_child(chest_count_label)

	var objectives_panel := PanelContainer.new()
	objectives_panel.name = "BriefingObjectivesPanel"
	objectives_panel.theme = ui_theme
	objectives_panel.custom_minimum_size = Vector2(300.0, 0.0)
	objectives_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	objectives_panel.size_flags_stretch_ratio = 0.95
	body_grid.add_child(objectives_panel)
	var objectives_box := VBoxContainer.new()
	objectives_box.add_theme_constant_override("separation", 8)
	objectives_panel.add_child(objectives_box)
	objectives_heading_label = Label.new()
	objectives_heading_label.theme_type_variation = &"Ribbon"
	objectives_heading_label.add_theme_font_size_override("font_size", 15)
	objectives_box.add_child(objectives_heading_label)
	objectives_container = VBoxContainer.new()
	objectives_container.name = "BriefingObjectives"
	objectives_container.add_theme_constant_override("separation", 8)
	objectives_box.add_child(objectives_container)

	var action_row := HBoxContainer.new()
	action_row.name = "BriefingActions"
	action_row.add_theme_constant_override("separation", 8)
	action_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	layout.add_child(action_row)
	back_button = Button.new()
	back_button.name = "BriefingBack"
	back_button.custom_minimum_size.y = 52.0
	back_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	back_button.add_theme_font_size_override("font_size", 16)
	_style_button(back_button, false)
	back_button.pressed.connect(func(): back_requested.emit())
	action_row.add_child(back_button)
	start_button = Button.new()
	start_button.name = "BriefingStart"
	start_button.custom_minimum_size.y = 56.0
	start_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	start_button.add_theme_font_size_override("font_size", 18)
	_style_button(start_button, true)
	start_button.pressed.connect(func(): start_requested.emit())
	action_row.add_child(start_button)

func _make_legend_item(symbol: String, key: String, color: Color) -> HBoxContainer:
	var item := HBoxContainer.new()
	item.add_theme_constant_override("separation", 4)
	var marker := Label.new()
	marker.text = symbol
	marker.add_theme_color_override("font_color", color)
	marker.add_theme_font_size_override("font_size", 14)
	item.add_child(marker)
	var label := Label.new()
	label.name = "Legend_%s" % key.get_file()
	label.set_meta("translation_key", key)
	label.theme_type_variation = &"Ink"
	label.add_theme_font_size_override("font_size", 13)
	item.add_child(label)
	return item

func _style_button(button: Button, featured: bool) -> void:
	button.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	button.add_theme_color_override("font_color", Color8(56, 38, 23))
	button.add_theme_color_override("font_hover_color", Color8(42, 28, 17))
	button.add_theme_color_override("font_pressed_color", Color8(56, 38, 23))
	button.add_theme_color_override("font_disabled_color", Color8(134, 121, 100))
	if featured:
		button.add_theme_font_size_override("font_size", 18)

func refresh_localized_ui(mission_title: String, mission_subtitle: String) -> void:
	if briefing_title_label == null:
		return
	briefing_title_label.text = tr("ui.briefing.title")
	mission_title_label.text = mission_title
	mission_subtitle_label.text = mission_subtitle
	description_heading_label.text = tr("ui.briefing.description")
	description_label.text = _mission_description()
	preview_heading_label.text = tr("ui.briefing.preview")
	objectives_heading_label.text = tr("ui.briefing.objectives")
	back_button.text = tr("ui.briefing.back")
	start_button.text = tr("ui.briefing.start")
	var counts: Dictionary = map_preview.get_marker_counts()
	chest_count_label.text = tr("ui.briefing.chest_count") % [int(counts.get("chests", 0))]
	for item in find_children("Legend_*", "Label", true, false):
		var key := str(item.get_meta("translation_key", ""))
		if not key.is_empty():
			item.text = tr(key)
	_refresh_objectives()

func _mission_description() -> String:
	var quests: Array = fixture_data.get("quests", [])
	var first_quest_id := ""
	var initial_stage := ""
	if not quests.is_empty():
		first_quest_id = str(quests[0].get("id", ""))
		initial_stage = str(quests[0].get("initial_stage", ""))
	var speaker_id := ""
	for trigger in fixture_data.get("triggers", []):
		if str(trigger.get("quest_id", "")) == first_quest_id and str(trigger.get("from_stage", "")) == initial_stage and str(trigger.get("event", "")) == "interaction":
			speaker_id = str(trigger.get("source_id", ""))
			break
	var dialogue_values: Array = fixture_data.get("dialogues", [])
	for dialogue in dialogue_values:
		if not speaker_id.is_empty() and str(dialogue.get("speaker_id", "")) == speaker_id:
			return tr(str(dialogue.get("text_key", "")))
	if not dialogue_values.is_empty():
		return tr(str(dialogue_values[0].get("text_key", "")))
	return tr("ui.briefing.description.empty")

func _refresh_objectives() -> void:
	for child in objectives_container.get_children():
		objectives_container.remove_child(child)
		child.queue_free()
	objective_labels.clear()
	var objectives := _objective_texts()
	if objectives.is_empty():
		var empty_label := Label.new()
		empty_label.text = tr("ui.briefing.objectives.empty")
		empty_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty_label.theme_type_variation = &"Ink"
		objectives_container.add_child(empty_label)
		objective_labels.append(empty_label)
		return
	for index in range(objectives.size()):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 7)
		var number := Label.new()
		number.text = "%d." % (index + 1)
		number.custom_minimum_size.x = 24.0
		number.theme_type_variation = &"Ribbon"
		row.add_child(number)
		var objective := Label.new()
		objective.text = objectives[index]
		objective.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		objective.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		objective.theme_type_variation = &"Ink"
		row.add_child(objective)
		objectives_container.add_child(row)
		objective_labels.append(objective)

func _objective_texts() -> Array[String]:
	var result: Array[String] = []
	for quest in fixture_data.get("quests", []):
		var quest_id := str(quest.get("id", ""))
		for stage_value in quest.get("stages", []):
			var stage := str(stage_value)
			var stage_trigger: Dictionary = {}
			for trigger in fixture_data.get("triggers", []):
				if str(trigger.get("quest_id", "")) == quest_id and str(trigger.get("from_stage", "")) == stage:
					stage_trigger = trigger
					break
			if stage_trigger.is_empty():
				continue
			var event_type := str(stage_trigger.get("event", ""))
			var target_id := str(stage_trigger.get("source_id", "")) if event_type == "interaction" else str(stage_trigger.get("target_id", ""))
			var target_name := _localized_unit_name(target_id)
			if event_type == "interaction":
				if str(stage_trigger.get("action", "")) == "open_gate":
					result.append(tr("ui.briefing.objective.pull_lever"))
				else:
					result.append(tr("ui.briefing.objective.meet") % [target_name])
			elif event_type == "enemy_defeated":
				result.append(tr("ui.briefing.objective.defeat") % [target_name])
			elif event_type == "caravan_arrived":
				result.append(tr("ui.briefing.objective.caravan") % [target_name])
			elif event_type == "escort_arrived":
				result.append(tr("ui.briefing.objective.escort") % [target_name])
	if result.is_empty():
		result.append(tr("ui.briefing.objectives.empty"))
	return result

func _localized_unit_name(unit_id: String) -> String:
	for unit_value in fixture_data.get("units", []):
		if str(unit_value.get("id", "")) != unit_id:
			continue
		var name_key := str(unit_value.get("name_key", ""))
		return tr(name_key) if not name_key.is_empty() else str(unit_value.get("name", unit_id))
	return unit_id

func show_briefing() -> void:
	visible = true
	if scroll_container != null:
		scroll_container.scroll_vertical = 0

func hide_briefing() -> void:
	visible = false

func _apply_responsive_layout(viewport_size: Vector2 = Vector2.ZERO) -> void:
	if not is_inside_tree() or briefing_panel == null:
		return
	var layout_size := viewport_size if viewport_size.x > 0.0 else get_viewport_rect().size
	if layout_size.x <= 0.0 or layout_size.y <= 0.0:
		return
	var portrait_readable := layout_size.x < 480.0 and layout_size.y > layout_size.x
	var margin := 12.0 if layout_size.x < 700.0 else 30.0
	var panel_size := Vector2(minf(980.0, layout_size.x - margin * 2.0), minf(760.0, layout_size.y - margin * 2.0))
	briefing_panel.size = panel_size
	briefing_panel.position = (layout_size - panel_size) * 0.5
	var single_column := layout_size.x < 760.0
	body_grid.columns = 1 if single_column else 2
	map_preview.custom_minimum_size.y = 160.0 if portrait_readable else 190.0 if single_column else 240.0
	briefing_title_label.add_theme_font_size_override("font_size", 18 if portrait_readable else 16)
	mission_title_label.add_theme_font_size_override("font_size", 28 if portrait_readable else 26)
	mission_subtitle_label.add_theme_font_size_override("font_size", 17 if portrait_readable else 15)
	description_heading_label.add_theme_font_size_override("font_size", 17 if portrait_readable else 15)
	description_label.add_theme_font_size_override("font_size", 19 if portrait_readable else 16)
	preview_heading_label.add_theme_font_size_override("font_size", 17 if portrait_readable else 15)
	objectives_heading_label.add_theme_font_size_override("font_size", 17 if portrait_readable else 15)
	chest_count_label.add_theme_font_size_override("font_size", 15 if portrait_readable else 13)
	for legend_label in find_children("Legend_*", "Label", true, false):
		legend_label.add_theme_font_size_override("font_size", 14 if portrait_readable else 13)
	for objective_label in objective_labels:
		objective_label.add_theme_font_size_override("font_size", 18 if portrait_readable else 16)
	for objective_row in objectives_container.get_children():
		if objective_row is HBoxContainer and objective_row.get_child_count() > 0:
			var objective_number := objective_row.get_child(0) as Label
			if objective_number != null:
				objective_number.add_theme_font_size_override("font_size", 17 if portrait_readable else 15)
	if single_column:
		back_button.custom_minimum_size.x = 0.0
		start_button.custom_minimum_size.x = 0.0
	else:
		back_button.custom_minimum_size.x = 150.0
		start_button.custom_minimum_size.x = 220.0
	back_button.custom_minimum_size.y = 60.0 if portrait_readable else 52.0
	start_button.custom_minimum_size.y = 62.0 if portrait_readable else 56.0
	back_button.add_theme_font_size_override("font_size", 17 if portrait_readable else 16)
	start_button.add_theme_font_size_override("font_size", 19 if portrait_readable else 18)
