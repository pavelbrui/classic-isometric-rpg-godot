extends Control

const UiMotionScript = preload("res://presentation/ui_motion.gd")

signal action_requested(action: String)
signal dismiss_requested

var ui_theme: Theme
var mission_state: Variant
var mission_id: String = ""
var mission_title: String = ""
var outcome: String = ""
var next_mission_id: String = ""
var next_mission_title: String = ""
var action_kind: String = ""
var summary_title_label: Label
var outcome_label: Label
var mission_title_label: Label
var enemy_count_label: Label
var quest_count_label: Label
var campaign_note_label: Label
var primary_button: Button
var close_button: Button
var summary_panel: PanelContainer

func setup(theme: Theme) -> void:
	ui_theme = theme
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_interface()
	refresh_localized_ui()
	_apply_responsive_layout()

func _ready() -> void:
	get_viewport().size_changed.connect(_apply_responsive_layout)
	_apply_responsive_layout()

func _build_interface() -> void:
	var dimmer := ColorRect.new()
	dimmer.name = "MissionSummaryBackdrop"
	dimmer.color = Color(0.10, 0.07, 0.04, 0.62) # warm dusk, not a black void
	dimmer.mouse_filter = Control.MOUSE_FILTER_STOP
	dimmer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dimmer)

	summary_panel = PanelContainer.new()
	summary_panel.name = "MissionSummaryPanel"
	summary_panel.theme = ui_theme
	summary_panel.theme_type_variation = &"WindowPanel"
	summary_panel.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	summary_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(summary_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_bottom", 18)
	summary_panel.add_child(margin)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 12)
	margin.add_child(content)

	summary_title_label = Label.new()
	summary_title_label.name = "SummaryHeading"
	summary_title_label.theme_type_variation = &"Ribbon"
	summary_title_label.add_theme_font_size_override("font_size", 16)
	content.add_child(summary_title_label)

	outcome_label = Label.new()
	outcome_label.name = "SummaryOutcome"
	outcome_label.theme_type_variation = &"Title"
	outcome_label.add_theme_font_size_override("font_size", 30)
	outcome_label.add_theme_color_override("font_color", Color8(66, 45, 26))
	outcome_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(outcome_label)

	mission_title_label = Label.new()
	mission_title_label.name = "SummaryMissionTitle"
	mission_title_label.theme_type_variation = &"Ink"
	mission_title_label.theme_type_variation = &"Heading"
	mission_title_label.add_theme_font_size_override("font_size", 20)
	mission_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(mission_title_label)

	var divider := HSeparator.new()
	content.add_child(divider)

	var stats_card := PanelContainer.new()
	stats_card.name = "SummaryStatsCard"
	stats_card.theme_type_variation = &"CardPanel"
	content.add_child(stats_card)
	var stats_column := VBoxContainer.new()
	stats_column.add_theme_constant_override("separation", 8)
	stats_card.add_child(stats_column)
	enemy_count_label = Label.new()
	enemy_count_label.name = "SummaryEnemyCount"
	enemy_count_label.theme_type_variation = &"Ink"
	enemy_count_label.add_theme_font_size_override("font_size", 18)
	stats_column.add_child(enemy_count_label)

	quest_count_label = Label.new()
	quest_count_label.name = "SummaryQuestCount"
	quest_count_label.theme_type_variation = &"Ink"
	quest_count_label.add_theme_font_size_override("font_size", 18)
	stats_column.add_child(quest_count_label)

	campaign_note_label = Label.new()
	campaign_note_label.name = "SummaryCampaignNote"
	campaign_note_label.theme_type_variation = &"Ink"
	campaign_note_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	campaign_note_label.add_theme_font_size_override("font_size", 16)
	content.add_child(campaign_note_label)

	var action_row := HBoxContainer.new()
	action_row.name = "SummaryActions"
	action_row.add_theme_constant_override("separation", 10)
	content.add_child(action_row)

	close_button = Button.new()
	close_button.name = "SummaryClose"
	close_button.custom_minimum_size.y = 56.0
	close_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	close_button.add_theme_font_size_override("font_size", 16)
	_style_button(close_button, false)
	close_button.pressed.connect(func(): dismiss_requested.emit())
	action_row.add_child(close_button)

	primary_button = Button.new()
	primary_button.name = "SummaryPrimaryAction"
	primary_button.custom_minimum_size.y = 58.0
	primary_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	primary_button.add_theme_font_size_override("font_size", 18)
	_style_button(primary_button, true)
	primary_button.pressed.connect(func(): action_requested.emit(action_kind))
	action_row.add_child(primary_button)

func _style_button(button: Button, featured: bool) -> void:
	# One lantern-gold primary action; Close stays quiet parchment.
	button.theme_type_variation = &"PrimaryButton" if featured else &"SecondaryButton"
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.clip_text = false
	UiMotionScript.add_press_feedback(button)
	if featured:
		button.add_theme_font_size_override("font_size", 17)

func show_summary(state: Variant, current_mission_id: String, current_mission_title: String, result: String, upcoming_mission_id: String = "", upcoming_mission_title: String = "") -> void:
	mission_state = state
	mission_id = current_mission_id
	mission_title = current_mission_title
	outcome = "victory" if result == "victory" else "defeat"
	next_mission_id = upcoming_mission_id
	next_mission_title = upcoming_mission_title
	refresh_localized_ui()
	visible = true
	if summary_panel != null:
		UiMotionScript.animate_in(summary_panel)

func hide_summary() -> void:
	visible = false

func refresh_localized_ui() -> void:
	if summary_title_label == null:
		return
	summary_title_label.text = tr("ui.summary.title")
	close_button.text = tr("ui.summary.close")
	var victory := outcome == "victory"
	outcome_label.text = tr("ui.summary.victory") if victory else tr("ui.summary.defeat")
	outcome_label.add_theme_color_override("font_color", Color8(79, 107, 47) if victory else Color8(166, 68, 54))
	mission_title_label.text = mission_title
	var statistics := _mission_statistics()
	enemy_count_label.text = tr("ui.summary.enemies") % [int(statistics.get("enemies_defeated", 0)), int(statistics.get("enemies_total", 0))]
	quest_count_label.text = tr("ui.summary.quests") % [int(statistics.get("quests_complete", 0)), int(statistics.get("quests_total", 0))]
	campaign_note_label.visible = victory and next_mission_id.is_empty()
	campaign_note_label.text = tr("ui.summary.campaign_complete") if campaign_note_label.visible else ""
	if victory and not next_mission_id.is_empty():
		action_kind = "next"
		primary_button.text = tr("ui.summary.next") % [next_mission_title]
		close_button.visible = true
	elif victory:
		action_kind = "finish"
		primary_button.text = tr("ui.summary.finish")
		close_button.visible = false
	else:
		action_kind = "retry"
		primary_button.text = tr("ui.summary.retry")
		close_button.visible = true

func _mission_statistics() -> Dictionary:
	var enemies_total := 0
	var enemies_defeated := 0
	if mission_state != null:
		for unit in mission_state.units_by_id.values():
			if str(unit.kind) != "enemy":
				continue
			enemies_total += 1
			if not unit.is_alive():
				enemies_defeated += 1
	var quests_total := 0
	var quests_complete := 0
	if mission_state != null:
		quests_total = mission_state.quest_states_by_id.size()
		for quest in mission_state.quest_states_by_id.values():
			if quest != null and bool(quest.complete):
				quests_complete += 1
	return {
		"enemies_total": enemies_total,
		"enemies_defeated": enemies_defeated,
		"quests_total": quests_total,
		"quests_complete": quests_complete
	}

func _apply_responsive_layout() -> void:
	if not is_inside_tree() or summary_panel == null:
		return
	var viewport_size := get_viewport_rect().size
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return
	var margin := 12.0 if viewport_size.x < 700.0 else 28.0
	var panel_size := Vector2(minf(640.0, viewport_size.x - margin * 2.0), minf(480.0, viewport_size.y - margin * 2.0))
	summary_panel.size = panel_size
	summary_panel.position = (viewport_size - panel_size) * 0.5
	close_button.custom_minimum_size.x = 0.0 if viewport_size.x < 700.0 else 150.0
	primary_button.custom_minimum_size.x = 0.0 if viewport_size.x < 700.0 else 240.0
