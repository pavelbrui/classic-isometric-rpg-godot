extends Node2D

const MissionLoaderScript = preload("res://content/mission_loader.gd")
const MissionStateScript = preload("res://content/mission_state.gd")
const TacticalSimulationScript = preload("res://simulation/tactical_simulation.gd")
const MissionViewScript = preload("res://presentation/mission_view.gd")
const GridMathScript = preload("res://simulation/grid_math.gd")
const InputRouterScript = preload("res://input/input_router.gd")
const SaveServiceScript = preload("res://persistence/save_service.gd")
const TradeSystemScript = preload("res://simulation/trade_system.gd")
const OriginalActorScript = preload("res://presentation/original_actor.gd")
const OvalPortraitScript = preload("res://presentation/oval_portrait.gd")
const ForgeSystemScript = preload("res://simulation/forge_system.gd")
const CampaignTransitionScript = preload("res://simulation/campaign_transition.gd")
const TownSystemScript = preload("res://simulation/town_system.gd")
const SettingsServiceScript = preload("res://persistence/settings_service.gd")
const RosterScript = preload("res://simulation/roster.gd")
const AudioDirectorScript = preload("res://presentation/audio_director.gd")
const PrivateLocalOriginalUIScript = preload("res://presentation/private_local_original_ui.gd")
const PrivateLocalOriginalWorldScript = preload("res://presentation/private_local_original_world.gd")
const MissionBriefingScreenScript = preload("res://presentation/mission_briefing_screen.gd")
const MissionSummaryScreenScript = preload("res://presentation/mission_summary_screen.gd")
const MinimapScript = preload("res://presentation/minimap.gd")
const AlmImporterScript = preload("res://content/alm_importer.gd")
const RomFormatsScript = preload("res://content/rom_formats.gd")
const PackageAScript = preload("res://simulation/package_a.gd")
const SpellCatalogScript = preload("res://simulation/spell_catalog.gd")
const HeroClassesScript = preload("res://simulation/hero_classes.gd")
const PotionBeltScript = preload("res://simulation/potion_belt.gd")
const SpellIconScript = preload("res://presentation/spell_icon.gd")
const SpellbookOverlayScript = preload("res://presentation/spellbook_overlay.gd")
const DialogueFlowScript = preload("res://presentation/dialogue_flow.gd")
const UiThemeScript = preload("res://presentation/ui_theme.gd")
const UiMotionScript = preload("res://presentation/ui_motion.gd")

## Camera zoom: the player owns it. Layout never resets zoom or
## position; only explicit actions do (pinch/wheel/slider, center
## on hero, Home = whole-map overview, settings reset = default).
## Until the player zooms explicitly, the opening zoom is the
## device default: close on the party on a phone, wider on desktop.
const CAMERA_ZOOM_MIN := 0.3
const CAMERA_ZOOM_MAX := 3.0
# Reference frame (Pavel prototype shot): ~10 tiles across a
# 390pt phone, hero about one tile tall. Zoom 1.6 showed ~6
# tiles — heroes and trees loomed, forest read sparse.
const CAMERA_ZOOM_DEFAULT_PHONE := 0.95
const CAMERA_ZOOM_DEFAULT_DESKTOP := 1.15
## World-space breathing room allowed past the map rectangle when
## clamping the camera (about 1.5 tiles), so edges can be framed
## without drifting into black void.
# Apron forest is 9 cells deep; a 4.5-cell margin lets a tall
# phone frame the party instead of locking to the map center
# with a dark unexplored band below (reference zoom).
const CAMERA_CLAMP_MARGIN := 288.0
const RESPONSIVE_LAYOUT_POLL_SECONDS := 0.25
const LOW_HEALTH_AUTO_PAUSE_FRACTION := 0.35
const SIMULATION_SPEED_MIN := 0.5
const SIMULATION_SPEED_MAX := 3.0
const MISSION_CATALOG := [
	{"id": "green_march_01", "path": "res://content/fixtures/mission_01.json", "title_key": "quest.green_march.title"},
	{"id": "last_lantern_02", "path": "res://content/fixtures/mission_02.json", "title_key": "quest.last_lantern.title"},
	{"id": "riverwatch_03", "path": "res://content/fixtures/mission_03.json", "title_key": "quest.riverwatch.title"},
	{"id": "stonegate_04", "path": "res://content/fixtures/mission_04.json", "title_key": "quest.stonegate.title"},
	{"id": "three_spans_05", "path": "res://content/fixtures/mission_05.json", "title_key": "quest.three_spans.title"},
	{"id": "reedbed_06", "path": "res://content/fixtures/mission_06.json", "title_key": "quest.reedbed.title"},
	{"id": "hollow_watch_07", "path": "res://content/fixtures/mission_07.json", "title_key": "quest.hollow_watch.title"},
	{"id": "cinderward_08", "path": "res://content/fixtures/mission_08.json", "title_key": "quest.cinderward.title"},
	{"id": "bandit_treasure_09", "path": "res://content/fixtures/mission_09.json", "title_key": "quest.bandit_treasure.title"},
	{"id": "adamantine_mines_10", "path": "res://content/fixtures/mission_10.json", "title_key": "quest.adamantine_mines.title"},
	{"id": "lost_caravan_11", "path": "res://content/fixtures/mission_11.json", "title_key": "quest.lost_caravan.title"},
	{"id": "squirrel_attack_12", "path": "res://content/fixtures/mission_12.json", "title_key": "quest.squirrel_attack.title"},
	{"id": "stone_web_13", "path": "res://content/fixtures/mission_13.json", "title_key": "quest.stone_web.title"},
	{"id": "dragon_slayer_14", "path": "res://content/fixtures/mission_14.json", "title_key": "quest.dragon_slayer.title"},
	{"id": "druid_grove_15", "path": "res://content/fixtures/mission_15.json", "title_key": "quest.druid_grove.title"},
	{"id": "medicine_hamlet_16", "path": "res://content/fixtures/mission_16.json", "title_key": "quest.medicine_hamlet.title"},
	{"id": "mire_guide_17", "path": "res://content/fixtures/mission_17.json", "title_key": "quest.mire_guide.title"},
	{"id": "astrologer_18", "path": "res://content/fixtures/mission_18.json", "title_key": "quest.astrologer.title"},
	{"id": "amulet_riddle_19", "path": "res://content/fixtures/mission_19.json", "title_key": "quest.amulet_riddle.title"},
	{"id": "oracle_20", "path": "res://content/fixtures/mission_20.json", "title_key": "quest.oracle.title"},
	{"id": "sword_chase_21", "path": "res://content/fixtures/mission_21.json", "title_key": "quest.sword_chase.title"}
]

var mission_state: Variant
var simulation: Variant
var mission_view: Variant
var selected_label: Label
var health_bar: ProgressBar
var party_heading: Label
var party_row: HBoxContainer
var party_panel: PanelContainer
var party_select_all_button: Button
var party_inspect_button: Button
var party_buttons: Dictionary = {}
var party_name_labels: Dictionary = {}
var party_stat_labels: Dictionary = {}
var party_health_bars: Dictionary = {}
var party_resource_bars: Dictionary = {}
var event_log_label: Label
var status_label: Label
var event_messages: Array[Dictionary] = []
var status_record: Dictionary = {}
var critical_health_pause_seen: Dictionary = {}
var camera: Camera2D
var input_router: Node
var save_service: RefCounted
var trade_system: Variant
var mission_fixture_data: Dictionary = {}
var forge_system: Variant
var known_item_def_ids: Array[String] = []
var startup_message: String = ""
var is_simulation_running: bool = false
var resume_after_menu: bool = false
var mission_panel: PanelContainer
var start_pause_button: Button
var menu_content: VBoxContainer
var mission_select_row: HBoxContainer
var mission_select_label: Label
var mission_selector: OptionButton
var mission_switch_dialog: ConfirmationDialog
var selected_mission_id: String = "green_march_01"
var imported_catalog_entries: Array[Dictionary] = []
var local_import_summary: Dictionary = {}
var _music_zone_key: String = ""
var _music_zone_theme: int = -1
var imported_mission_summary: Dictionary = {}
var pending_mission_id: String = ""
var save_row: HBoxContainer
var quest_title_label: Label
var subtitle_label: Label
var help_label: Label
var menu_button: Button
var spark_button: Button
var talk_button: Button
var focus_button: Button
var frost_button: Button
## Bottom combat ability row (stone icons) + spellbook overlay.
## spellbook_panel/grid keep their historic names: the panel is now
## the combat row, the grid its single row of ability buttons.
var spellbook_panel: PanelContainer
var spellbook_scroll: ScrollContainer
var spellbook_grid: GridContainer
var spellbook_cancel_button: Button
var spellbook_overlay: Variant
var book_button: Button
var combat_collapse_button: Button
var combat_pause_button: Button
var combat_row_collapsed: bool = false
var _combat_signature: String = ""
var _combat_buttons: Dictionary = {}
var belt_panel: PanelContainer
var belt_row: HBoxContainer
var belt_buttons: Dictionary = {}
var _belt_signature: String = ""
var ability_row: HBoxContainer
var main_action_row: HBoxContainer
var portrait_hud_button: Button
var portrait_hud_expanded: bool = false
var minimap: Variant
var order_bar: PanelContainer
var order_buttons: Dictionary = {}
var objective_panel: Panel
var objective_label: Label
var objective_caption_label: Label
var dialogue_panel: Panel
var dialogue_speaker_label: Label
var dialogue_portrait: Panel
var dialogue_portrait_label: Label
var dialogue_text_label: Label
var dialogue_next_button: Button
var dialogue_queue: Array[Dictionary] = []
var dialogue_index: int = 0
var dialogue_was_running: bool = false
## Dialogue pacing (DialogueFlow): scene pauses, flow runs over live
## play, slow runs at x0.35. Pending dialogues queue behind the open
## one instead of replacing it.
var dialogue_mode: String = "flow"
var dialogue_pending: Array[Dictionary] = []
var _dialogue_user_paused: bool = false
var _dialogue_line_elapsed: float = 0.0
var joining_scene_checked: bool = false
var _dialogue_typewriter_chars: float = 0.0
var _dialogue_full_text: String = ""
var _minimap_elapsed: float = 0.0
var mission_briefing_screen: Variant
var _briefing_open: bool = false
var mission_summary_screen: Variant
var _responsive_layout_elapsed: float = 0.0
var _last_responsive_viewport_size := Vector2.ZERO
var _last_responsive_window_size := Vector2.ZERO
## Narrow (phone-width) layout from the last responsive pass; HUD
## refreshers key off this instead of re-reading the viewport, so
## an explicit layout size and the live window agree.
var _layout_narrow: bool = false
var _layout_phone: bool = false
var _last_layout_size := Vector2.ZERO
var _settings_save_pending: bool = false
var _settings_save_elapsed: float = 0.0
var town_hub_active: bool = false
var current_town_id: String = "plagat"
var town_hub_saved_visibility: Array[Dictionary] = []
var private_classic_ui: Variant
var private_original_world: Variant
var private_map_button: Button
var map_switch_dialog: ConfirmationDialog
var save_button: Button
var load_button: Button
var has_started: bool = false
var settings_camera_zoom: float = CAMERA_ZOOM_DEFAULT_DESKTOP
var settings_camera_zoom_user_set: bool = false
var settings_simulation_speed: float = 1.0
var settings_difficulty: String = "normal"
var settings_autocast_mode: String = "avg"
var settings_ui_scale: float = 1.0
var settings_high_contrast: bool = false
var settings_reduce_flashes: bool = false
var settings_reduce_motion: bool = false
var settings_save_slot: int = 1
var settings_sound: bool = true
var settings_hero_build: String = "balanced"
var settings_voice_gender: String = "auto"
var settings_dialogue_mode: String = "auto"
var _ack_counter: int = 0
var audio_director: Variant
const USER_SETTINGS_PATH := "user://classic_isometric_rpg_settings.cfg"
const ACTIVE_MISSION_PATH := "user://classic_isometric_rpg_active_mission.cfg"

func _ready() -> void:
	_load_user_settings()
	audio_director = AudioDirectorScript.new()
	audio_director.name = "AudioDirector"
	add_child(audio_director)
	audio_director.set_enabled(settings_sound)
	audio_director.voice_gender_setting = settings_voice_gender
	startup_message = "ui.mission_ready"
	_scan_imported_catalog()
	var root_window := get_tree().root
	var private_map_index := int(root_window.get_meta("private_local_map_index", 0))
	var map_switch_reset := bool(root_window.get_meta("private_local_map_switch_reset", false))
	var map_switch_label := str(root_window.get_meta("private_local_map_switch_label", ""))
	var mission_switch_reset := bool(root_window.get_meta("mission_switch_reset", false))
	var mission_switch_label := str(root_window.get_meta("mission_switch_label", ""))
	var summary_start_fresh := bool(root_window.get_meta("summary_start_fresh", false))
	var campaign_transition: Variant = root_window.get_meta("campaign_transition") if root_window.has_meta("campaign_transition") else null
	if root_window.has_meta("summary_start_fresh"):
		root_window.remove_meta("summary_start_fresh")
	if root_window.has_meta("private_local_map_switch_reset"):
		root_window.remove_meta("private_local_map_switch_reset")
	if root_window.has_meta("private_local_map_switch_label"):
		root_window.remove_meta("private_local_map_switch_label")
	if root_window.has_meta("mission_switch_reset"):
		root_window.remove_meta("mission_switch_reset")
	if root_window.has_meta("mission_switch_label"):
		root_window.remove_meta("mission_switch_label")
	if root_window.has_meta("campaign_transition"):
		root_window.remove_meta("campaign_transition")
	var has_explicit_mission_selection := root_window.has_meta("selected_mission_id")
	selected_mission_id = str(root_window.get_meta("selected_mission_id", "")) if has_explicit_mission_selection else _load_last_active_mission_id()
	if selected_mission_id.is_empty():
		selected_mission_id = "green_march_01"
	if _mission_catalog_entry(selected_mission_id).is_empty():
		selected_mission_id = "green_march_01"
	root_window.set_meta("selected_mission_id", selected_mission_id)
	var selected_mission: Dictionary = _mission_catalog_entry(selected_mission_id)
	var loaded := _load_mission_entry(selected_mission)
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

	mission_fixture_data = loaded.data.duplicate(true)
	imported_mission_summary = loaded.data.get("import_summary", {})
	loaded.data["difficulty"] = settings_difficulty
	mission_state = MissionStateScript.new()
	var state_errors: Array[String] = mission_state.configure(loaded.data)
	if not state_errors.is_empty():
		push_error("Mission state failed validation: %s" % str(state_errors))
		return
	if typeof(campaign_transition) == TYPE_DICTIONARY:
		var transition_errors: Array[String] = CampaignTransitionScript.apply_payload(mission_state, campaign_transition)
		if not transition_errors.is_empty():
			push_warning("Some unsupported transition inventory was skipped: %s" % str(transition_errors))
	var town_index := 0
	for catalog_index in range(MISSION_CATALOG.size()):
		if str(MISSION_CATALOG[catalog_index].id) == selected_mission_id:
			town_index = catalog_index
	var town_id := "plagat" if town_index < 2 else "riverwatch" if town_index < 5 else "cinderward"
	current_town_id = town_id
	if not _is_imported_mission(selected_mission_id):
		TownSystemScript.apply_shelf(mission_state, town_id, 1337 + town_index * 101)
		TownSystemScript.spawn_mercenaries(mission_state)
	_apply_hero_build()
	save_service = SaveServiceScript.new()
	for item_id in mission_state.item_defs_by_id.keys():
		known_item_def_ids.append(str(item_id))
	var mission_save_path := _mission_save_path(selected_mission_id)
	if FileAccess.file_exists(mission_save_path) and not map_switch_reset and not summary_start_fresh:
		var saved: Dictionary = save_service.load_state(mission_save_path, known_item_def_ids)
		if bool(saved.get("ok", false)):
			var restore_errors: Array[String] = mission_state.restore_save_dictionary(saved.data)
			if restore_errors.is_empty():
				startup_message = "ui.mission_loaded"
				has_started = true
			else:
				push_warning("Saved mission state was not applied: %s" % str(restore_errors))
		else:
			push_warning("Saved game could not be loaded: %s" % str(saved.get("errors", [])))
	trade_system = TradeSystemScript.new()
	trade_system.configure(mission_state.inventory, mission_state.campaign, mission_state.shop_stock)
	forge_system = ForgeSystemScript.new()
	forge_system.configure(mission_state.inventory, mission_state.campaign)

	simulation = TacticalSimulationScript.new(mission_state)
	simulation.autocast_mode = settings_autocast_mode
	simulation.tick_count = mission_state.saved_tick
	simulation.party_stance = mission_state.saved_stance
	mission_view = MissionViewScript.new()
	mission_view.name = "MissionView"
	add_child(mission_view)
	mission_view.setup(mission_state, simulation, private_original_world)
	mission_view.high_contrast = settings_high_contrast
	mission_view.reduce_flashes = settings_reduce_flashes
	if mission_view.fog != null and not mission_state.explored_indices.is_empty():
		mission_view.fog.restore_explored(mission_state.explored_indices)
	mission_view.selection_changed.connect(_on_selection_changed)
	mission_view.spell_selection_changed.connect(_refresh_spellbook)
	mission_view.feedback_changed.connect(_on_feedback_changed)
	mission_view.preview_changed.connect(_on_preview_changed)
	mission_view.simulation_event.connect(_on_simulation_event)

	camera = Camera2D.new()
	camera.name = "Camera2D"
	# Open close on the party, not fitted to the whole map. An
	# explicitly chosen zoom from settings wins; otherwise the
	# device default applies and the stale saved value is ignored.
	var opening_zoom := settings_camera_zoom if settings_camera_zoom_user_set else _default_camera_zoom()
	camera.zoom = Vector2(opening_zoom, opening_zoom)
	camera.position = _party_camera_position()
	_clamp_camera()
	camera.enabled = true
	add_child(camera)
	camera.make_current()

	input_router = InputRouterScript.new()
	input_router.name = "InputRouter"
	add_child(input_router)
	input_router.world_tapped.connect(mission_view.handle_world_tap)
	input_router.world_selected.connect(mission_view.handle_select_click)
	input_router.world_ordered.connect(mission_view.handle_order_click)
	input_router.box_select_changed.connect(mission_view.set_box_select)
	input_router.box_selected.connect(mission_view.handle_box_select)
	input_router.world_hovered.connect(mission_view.handle_world_hover)
	input_router.pause_requested.connect(_toggle_simulation)
	input_router.speed_requested.connect(_step_simulation_speed)
	input_router.hero_select_requested.connect(_select_hero_by_index)
	input_router.select_all_requested.connect(mission_view.toggle_all_party_selection)
	input_router.attack_move_requested.connect(mission_view.arm_attack_move)
	input_router.stop_requested.connect(mission_view.stop_selected)
	input_router.hold_requested.connect(_toggle_hold_stance)
	input_router.cancel_requested.connect(_cancel_current_mode)
	input_router.camera_pan_requested.connect(_on_camera_pan_requested)
	input_router.camera_zoom_requested.connect(_on_camera_zoom_requested)
	input_router.camera_center_requested.connect(_center_camera_on_selected)
	input_router.camera_reset_requested.connect(_reset_camera_to_overview)
	input_router.ability_requested.connect(mission_view.try_cast_nearest_enemy)
	input_router.interact_requested.connect(mission_view.try_interact_nearest_npc)

	_build_mission_ui()
	get_viewport().size_changed.connect(_apply_responsive_layout)
	_apply_responsive_layout()
	if _briefing_open and mission_briefing_screen != null:
		mission_briefing_screen.play_entrance()
	mission_view.select_unit("hero_lyra")
	_on_feedback_changed(startup_message, [])
	if mission_switch_reset:
		_on_feedback_changed("ui.mission_switch_reset", [mission_switch_label if not mission_switch_label.is_empty() else _mission_title_for_id(selected_mission_id)])
	elif map_switch_reset:
		_on_feedback_changed("ui.map_switch_reset", [map_switch_label])
	if mission_state.terminal_state != "ongoing":
		_show_mission_summary(mission_state.terminal_state)

func _maybe_play_joining_scene() -> void:
	if joining_scene_checked or mission_state == null or not has_started:
		return
	joining_scene_checked = true
	var chapter := 1
	for index in range(MISSION_CATALOG.size()):
		if str(MISSION_CATALOG[index].id) == selected_mission_id:
			chapter = index + 1
	for hero_id in RosterScript.joining_heroes(chapter):
		if mission_state.campaign.seen_joining_scenes.has(hero_id):
			continue
		mission_state.campaign.seen_joining_scenes.append(hero_id)
		if audio_director != null:
			audio_director.play_voice(hero_id, "join", tr("ui.voice.join"))
		var short_name := hero_id.trim_prefix("hero_")
		_start_dialogue_lines([
			{"speaker_id": hero_id, "text_key": "dialogue.joining." + short_name + ".1", "text": ""},
			{"speaker_id": "hero_lyra", "text_key": "dialogue.joining." + short_name + ".2", "text": ""},
			{"speaker_id": hero_id, "text_key": "dialogue.joining." + short_name + ".3", "text": ""},
		], "scene", true)
		return

func _process(delta: float) -> void:
	_maybe_play_joining_scene()
	if audio_director != null and mission_state != null:
		var boss_alive := false
		for unit in mission_state.all_units_sorted():
			if unit.kind == "enemy" and unit.is_boss and unit.is_alive() and unit.alerted:
				boss_alive = true
		# Imported maps carry type-12 music areas: nearest area around
		# the lead hero picks the theme; boss/town zones still win.
		var music_theme := -1
		if not town_hub_active and not boss_alive and (not mission_state.music_zones.is_empty() or not mission_state.music_head.is_empty()):
			var lead = mission_state.units_by_id.get(str(mission_state.party_ids[0])) if not mission_state.party_ids.is_empty() else null
			if lead != null:
				var zone := AudioDirectorScript.select_music_zone(mission_state.music_head, mission_state.music_zones, Vector2(lead.cell))
				if not zone.is_empty():
					var zone_key := "%d,%d,%d" % [int(zone.get("x", 0)), int(zone.get("y", 0)), int(zone.get("radius", 0))]
					if zone_key != _music_zone_key:
						_music_zone_key = zone_key
						_music_zone_theme = AudioDirectorScript.pick_music_theme(zone)
					music_theme = _music_zone_theme
		if music_theme >= 0:
			audio_director.set_music_theme(music_theme)
		else:
			_music_zone_key = ""
			audio_director.set_music_zone(AudioDirectorScript.zone_for(town_hub_active, boss_alive))
	if _settings_save_pending:
		# Pinch/wheel zoom streams many values; persist once the
		# gesture settles instead of writing the file every frame.
		_settings_save_elapsed += maxf(delta, 0.0)
		if _settings_save_elapsed >= 0.5:
			_settings_save_pending = false
			_settings_save_elapsed = 0.0
			_save_user_settings()
	_responsive_layout_elapsed += maxf(delta, 0.0)
	if _responsive_layout_elapsed >= RESPONSIVE_LAYOUT_POLL_SECONDS:
		_responsive_layout_elapsed = fmod(_responsive_layout_elapsed, RESPONSIVE_LAYOUT_POLL_SECONDS)
		_poll_responsive_layout()
	if simulation != null:
		if is_simulation_running:
			var dialogue_factor := DialogueFlowScript.speed_factor(dialogue_mode) if dialogue_panel != null and dialogue_panel.visible else 1.0
			simulation.advance(delta * settings_simulation_speed * dialogue_factor)
		else:
			simulation.resolve_paused_commands()
	if mission_view != null:
		mission_view.sync_view(delta, is_simulation_running)
	if dialogue_panel != null and dialogue_panel.visible:
		if _dialogue_typewriter_chars < float(_dialogue_full_text.length()):
			_dialogue_typewriter_chars += delta * 55.0
			dialogue_text_label.text = _dialogue_full_text.substr(0, int(_dialogue_typewriter_chars))
		_dialogue_line_elapsed += delta
		if DialogueFlowScript.auto_advances(dialogue_mode) and _dialogue_typewriter_chars >= float(_dialogue_full_text.length()) and _dialogue_line_elapsed >= DialogueFlowScript.reading_seconds(_dialogue_full_text):
			_advance_dialogue()
	_minimap_elapsed += delta
	if _minimap_elapsed >= 0.2:
		_minimap_elapsed = 0.0
		_refresh_minimap()
		_refresh_order_bar()
		_refresh_potion_belt()
		_refresh_spellbook()
		if spellbook_overlay != null and spellbook_overlay.is_open():
			spellbook_overlay.update_dynamic()
	_refresh_party_status()

func _poll_responsive_layout() -> void:
	var viewport_size := get_viewport_rect().size
	var window_size := DisplayServer.window_get_size()
	if (viewport_size - _last_responsive_viewport_size).length() > 1.0 or (Vector2(window_size) - _last_responsive_window_size).length() > 1.0:
		_apply_responsive_layout()

func _build_mission_ui() -> void:
	var canvas := CanvasLayer.new()
	canvas.name = "MissionUI"
	# One design system for every screen (docs/UI_DESIGN.md); applied
	# to the root window so HUD controls outside themed panels and
	# dialogs inherit it too.
	var ui_theme := UiThemeScript.build_theme()
	get_tree().root.theme = ui_theme
	add_child(canvas)
	# Theme owner for every HUD control: a CanvasLayer does not pass
	# the window theme down, so all UI lives under this full-rect root.
	var ui_root := Control.new()
	ui_root.name = "UiRoot"
	ui_root.theme = ui_theme
	ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	canvas.add_child(ui_root)

	mission_panel = PanelContainer.new()
	mission_panel.name = "MissionPanel"
	mission_panel.position = Vector2(18, 18)
	mission_panel.custom_minimum_size = Vector2(332, 0)
	mission_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mission_panel.theme = ui_theme
	mission_panel.theme_type_variation = &"WindowPanel"
	ui_root.add_child(mission_panel)
	_build_party_panel(ui_root, ui_theme)

	var mission_margin := MarginContainer.new()
	mission_margin.add_theme_constant_override("margin_left", 16)
	mission_margin.add_theme_constant_override("margin_top", 14)
	mission_margin.add_theme_constant_override("margin_right", 16)
	mission_margin.add_theme_constant_override("margin_bottom", 14)
	mission_panel.add_child(mission_margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	mission_margin.add_child(column)

	var header := HBoxContainer.new()
	column.add_child(header)
	quest_title_label = Label.new()
	quest_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quest_title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	quest_title_label.theme_type_variation = &"Title"
	quest_title_label.add_theme_color_override("font_color", Color8(66, 45, 26))
	quest_title_label.add_theme_font_size_override("font_size", 22)
	header.add_child(quest_title_label)
	menu_button = Button.new()
	menu_button.name = "SettingsMenuEntry"
	menu_button.text = "≡"
	menu_button.tooltip_text = tr("ui.menu")
	menu_button.custom_minimum_size = Vector2(48, 48)
	menu_button.theme_type_variation = &"IconButton"
	menu_button.add_theme_font_size_override("font_size", 26)
	menu_button.z_index = 2
	_add_press_feedback(menu_button)
	menu_button.pressed.connect(_toggle_menu)
	ui_root.add_child(menu_button)
	portrait_hud_button = Button.new()
	portrait_hud_button.name = "PortraitHudToggle"
	portrait_hud_button.text = "+"
	portrait_hud_button.visible = false
	portrait_hud_button.custom_minimum_size = Vector2(44, 44)
	portrait_hud_button.add_theme_font_size_override("font_size", 20)
	_style_classic_button(portrait_hud_button, true)
	portrait_hud_button.pressed.connect(_toggle_portrait_hud)
	header.add_child(portrait_hud_button)
	var divider := HSeparator.new()
	divider.custom_minimum_size.y = 7
	column.add_child(divider)

	menu_content = VBoxContainer.new()
	menu_content.add_theme_constant_override("separation", 8)
	column.add_child(menu_content)

	subtitle_label = Label.new()
	subtitle_label.theme_type_variation = &"Ribbon"
	subtitle_label.add_theme_font_size_override("font_size", 16)
	menu_content.add_child(subtitle_label)

	mission_select_row = HBoxContainer.new()
	mission_select_row.name = "MissionSelectRow"
	mission_select_row.add_theme_constant_override("separation", 6)
	menu_content.add_child(mission_select_row)
	mission_select_label = Label.new()
	mission_select_label.name = "MissionSelectLabel"
	mission_select_label.custom_minimum_size.x = 66
	mission_select_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	mission_select_label.theme_type_variation = &"Ink"
	mission_select_row.add_child(mission_select_label)
	mission_selector = OptionButton.new()
	mission_selector.name = "MissionSelector"
	mission_selector.custom_minimum_size.y = 48
	mission_selector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mission_selector.add_theme_font_size_override("font_size", 16)
	_add_press_feedback(mission_selector)
	mission_selector.item_selected.connect(_on_mission_selected)
	mission_select_row.add_child(mission_selector)
	mission_switch_dialog = ConfirmationDialog.new()
	mission_switch_dialog.name = "MissionSwitchConfirmation"
	mission_switch_dialog.confirmed.connect(_confirm_mission_switch)
	mission_switch_dialog.canceled.connect(_cancel_mission_switch)
	ui_root.add_child(mission_switch_dialog)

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
	ui_root.add_child(map_switch_dialog)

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
	_build_party_status()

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

	main_action_row = HBoxContainer.new()
	main_action_row.name = "MainActions"
	menu_content.add_child(main_action_row)
	spark_button = Button.new()
	spark_button.icon = load("res://addons/pixel_ui_fantasy/icons/gem.png") as Texture2D
	spark_button.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	spark_button.expand_icon = false
	spark_button.custom_minimum_size.y = 54
	spark_button.add_theme_font_size_override("font_size", 17)
	spark_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_classic_button(spark_button)
	spark_button.pressed.connect(mission_view.try_cast_nearest_enemy)
	main_action_row.add_child(spark_button)
	talk_button = Button.new()
	talk_button.icon = load("res://addons/pixel_ui_fantasy/icons/scroll.png") as Texture2D
	talk_button.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	talk_button.expand_icon = false
	talk_button.custom_minimum_size.y = 54
	talk_button.add_theme_font_size_override("font_size", 17)
	talk_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_classic_button(talk_button)
	talk_button.pressed.connect(mission_view.try_interact_nearest_npc)
	main_action_row.add_child(talk_button)
	focus_button = Button.new()
	focus_button.icon = load("res://addons/pixel_ui_fantasy/icons/helmet.png") as Texture2D
	focus_button.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	focus_button.expand_icon = false
	focus_button.custom_minimum_size.y = 54
	focus_button.add_theme_font_size_override("font_size", 17)
	focus_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_classic_button(focus_button)
	focus_button.pressed.connect(_center_camera_on_selected)
	main_action_row.add_child(focus_button)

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

	save_row = HBoxContainer.new()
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
	private_classic_ui.set_simulation_speed(settings_simulation_speed)
	private_classic_ui.close_requested.connect(_toggle_menu)
	private_classic_ui.save_requested.connect(_save_game)
	private_classic_ui.load_requested.connect(_load_game)
	private_classic_ui.language_requested.connect(_toggle_locale)
	private_classic_ui.open_page_requested.connect(_open_gameplay_page)
	private_classic_ui.buy_requested.connect(_buy_shop_item)
	private_classic_ui.buy_and_equip_requested.connect(_buy_and_equip_shop_item)
	private_classic_ui.sell_requested.connect(_sell_inventory_item)
	private_classic_ui.equip_requested.connect(_equip_inventory_item)
	private_classic_ui.unequip_requested.connect(_unequip_inventory_item)
	private_classic_ui.armor_upgrade_requested.connect(_upgrade_armor)
	private_classic_ui.enchant_requested.connect(_enchant_item)
	private_classic_ui.use_item_requested.connect(_use_inventory_item)
	private_classic_ui.town_service_requested.connect(_town_service)
	private_classic_ui.town_quest_requested.connect(_town_quest)
	private_classic_ui.hire_mercenary_requested.connect(_hire_mercenary)
	private_classic_ui.setting_cycle_requested.connect(_cycle_setting)
	private_classic_ui.voice_preview_requested.connect(_preview_hero_voice)
	private_classic_ui.camera_zoom_changed.connect(_set_camera_zoom)
	private_classic_ui.camera_zoom_reset_requested.connect(_reset_camera_zoom_setting)
	private_classic_ui.simulation_speed_changed.connect(_set_simulation_speed)
	ui_root.add_child(private_classic_ui)
	_build_spellbook(ui_root, ui_theme)
	_build_hud_extras(ui_root, ui_theme)
	mission_briefing_screen = MissionBriefingScreenScript.new()
	mission_briefing_screen.name = "MissionBriefingScreen"
	mission_briefing_screen.setup(mission_state, mission_fixture_data, ui_theme, not has_started)
	mission_briefing_screen.start_requested.connect(_start_briefing_mission)
	mission_briefing_screen.back_requested.connect(_close_briefing)
	ui_root.add_child(mission_briefing_screen)
	mission_summary_screen = MissionSummaryScreenScript.new()
	mission_summary_screen.name = "MissionSummaryScreen"
	mission_summary_screen.setup(ui_theme)
	mission_summary_screen.action_requested.connect(_on_mission_summary_action)
	mission_summary_screen.dismiss_requested.connect(_close_mission_summary)
	ui_root.add_child(mission_summary_screen)
	if spellbook_overlay != null:
		ui_root.move_child(spellbook_overlay, -1)
	# HUD panels are scenery, not input blockers: pan/pinch/tap pass
	# through panel backgrounds and labels to the map; only real
	# controls (buttons, selector, scroll row) claim touches.
	for hud_panel in [mission_panel, party_panel, order_bar, belt_panel, spellbook_panel, objective_panel]:
		_make_hud_pass_through(hud_panel)
	_set_briefing_open(not has_started)
	_refresh_localized_ui()

func _slim_hud_plate(panel: PanelContainer, slim: bool) -> void:
	if panel == null:
		return
	if not slim:
		panel.remove_theme_stylebox_override("panel")
		return
	var plate := panel.get_theme_stylebox("panel", "HudPanel").duplicate() as StyleBox
	plate.content_margin_left = 8.0
	plate.content_margin_right = 8.0
	plate.content_margin_top = 6.0
	plate.content_margin_bottom = 6.0
	panel.add_theme_stylebox_override("panel", plate)

func _make_hud_pass_through(root: Control) -> void:
	if root == null:
		return
	var interactive := root is BaseButton or root is HSlider or root is VSlider \
		or root is LineEdit or root is TextEdit or root is ScrollContainer
	if not interactive:
		root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in root.get_children():
		if child is Control:
			_make_hud_pass_through(child as Control)


## Compact parchment plate for the bottom command stack.
func _apply_parchment_plate(panel: PanelContainer) -> void:
	var plate := StyleBoxFlat.new()
	plate.bg_color = Color8(238, 216, 170, 242)
	plate.border_color = Color8(146, 106, 44)
	plate.set_border_width_all(2)
	plate.set_corner_radius_all(4)
	plate.shadow_color = Color(0.16, 0.10, 0.04, 0.38)
	plate.shadow_size = 5
	plate.shadow_offset = Vector2(0, 2)
	plate.content_margin_left = 6.0
	plate.content_margin_right = 6.0
	plate.content_margin_top = 5.0
	plate.content_margin_bottom = 5.0
	panel.add_theme_stylebox_override("panel", plate)

func _build_hud_extras(ui_root: Control, ui_theme: Theme) -> void:
	minimap = MinimapScript.new()
	minimap.name = "Minimap"
	minimap.setup(mission_state, mission_view.fog)
	minimap.camera_move_requested.connect(_on_minimap_camera_move)
	ui_root.add_child(minimap)
	order_bar = PanelContainer.new()
	order_bar.name = "OrderBar"
	order_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	order_bar.theme = ui_theme
	order_bar.theme_type_variation = &"HudPanel"
	_apply_parchment_plate(order_bar)
	order_bar.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ui_root.add_child(order_bar)
	var row := GridContainer.new()
	row.name = "OrderGrid"
	row.columns = 7
	row.add_theme_constant_override("h_separation", 6)
	row.add_theme_constant_override("v_separation", 6)
	order_bar.add_child(row)
	var definitions := [
		["attack_move", mission_view.arm_attack_move],
		["stop", mission_view.stop_selected],
		["hold", _toggle_hold_stance],
		["pause", _toggle_simulation],
		["speed", _cycle_simulation_speed],
		["autocast", _cycle_autocast_mode],
		["offensive", _cycle_offensive_autocast],
	]
	for definition in definitions:
		var button := Button.new()
		button.name = "Order_" + str(definition[0])
		button.custom_minimum_size = Vector2(102, 46)
		button.add_theme_font_size_override("font_size", 14)
		_style_classic_button(button)
		_add_press_feedback(button)
		button.pressed.connect(definition[1])
		row.add_child(button)
		order_buttons[str(definition[0])] = button
	# Potion belt: stone/brass row above the order bar.
	belt_panel = PanelContainer.new()
	belt_panel.name = "PotionBelt"
	belt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	belt_panel.theme = ui_theme
	belt_panel.theme_type_variation = &"HudPanel"
	_apply_parchment_plate(belt_panel)
	ui_root.add_child(belt_panel)
	belt_row = HBoxContainer.new()
	belt_row.name = "PotionBeltRow"
	belt_row.add_theme_constant_override("separation", 6)
	belt_panel.add_child(belt_row)
	objective_panel = Panel.new()
	objective_panel.name = "ObjectiveTracker"
	objective_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	objective_panel.theme = ui_theme
	# Dark plate with a gold frame, like the reference objective
	# panel: small gold caption over the current goal, left-aligned.
	var objective_style := StyleBoxFlat.new()
	objective_style.bg_color = Color8(26, 20, 14, 238)
	objective_style.border_color = Color8(198, 154, 74)
	objective_style.set_border_width_all(2)
	objective_style.set_corner_radius_all(3)
	objective_style.shadow_color = Color(0, 0, 0, 0.45)
	objective_style.shadow_size = 6
	objective_style.shadow_offset = Vector2(0, 3)
	objective_panel.add_theme_stylebox_override("panel", objective_style)
	ui_root.add_child(objective_panel)
	objective_caption_label = Label.new()
	objective_caption_label.name = "ObjectiveCaption"
	objective_caption_label.add_theme_color_override("font_color", Color8(227, 185, 89))
	objective_caption_label.add_theme_font_size_override("font_size", 11)
	objective_caption_label.position = Vector2(12, 4)
	objective_panel.add_child(objective_caption_label)
	objective_label = Label.new()
	objective_label.theme_type_variation = &"OnDark"
	objective_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	objective_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	objective_label.add_theme_font_size_override("font_size", 15)
	objective_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	objective_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	objective_label.offset_left = 12.0
	objective_label.offset_right = -12.0
	objective_label.offset_top = 20.0
	objective_label.offset_bottom = -4.0
	objective_panel.add_child(objective_label)
	dialogue_panel = Panel.new()
	dialogue_panel.name = "DialoguePanel"
	dialogue_panel.visible = false
	dialogue_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	dialogue_panel.theme = ui_theme
	dialogue_panel.theme_type_variation = &"ParchmentPanel"
	ui_root.add_child(dialogue_panel)
	dialogue_speaker_label = Label.new()
	dialogue_speaker_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dialogue_speaker_label.theme_type_variation = &"Heading"
	dialogue_speaker_label.add_theme_color_override("font_color", Color8(146, 106, 44))
	dialogue_speaker_label.add_theme_font_size_override("font_size", 18)
	dialogue_portrait = Panel.new()
	dialogue_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dialogue_portrait.name = "DialoguePortrait"
	dialogue_portrait.position = Vector2(14, 14)
	dialogue_portrait.size = Vector2(72, 72)
	dialogue_panel.add_child(dialogue_portrait)
	dialogue_portrait_label = Label.new()
	dialogue_portrait_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	dialogue_portrait_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dialogue_portrait_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	dialogue_portrait_label.add_theme_font_size_override("font_size", 34)
	dialogue_portrait_label.add_theme_color_override("font_color", Color8(255, 240, 210))
	dialogue_portrait.add_child(dialogue_portrait_label)
	dialogue_speaker_label.position = Vector2(100, 10)
	dialogue_panel.add_child(dialogue_speaker_label)
	dialogue_text_label = Label.new()
	dialogue_text_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dialogue_text_label.theme_type_variation = &"Ink"
	dialogue_text_label.add_theme_font_size_override("font_size", 17)
	dialogue_text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dialogue_text_label.position = Vector2(100, 38)
	dialogue_panel.add_child(dialogue_text_label)
	dialogue_next_button = Button.new()
	dialogue_next_button.name = "DialogueNext"
	dialogue_next_button.custom_minimum_size = Vector2(132, 52)
	dialogue_next_button.add_theme_font_size_override("font_size", 16)
	dialogue_next_button.theme_type_variation = &"PrimaryButton"
	_add_press_feedback(dialogue_next_button)
	dialogue_next_button.pressed.connect(_advance_dialogue)
	dialogue_panel.add_child(dialogue_next_button)
	_refresh_order_bar()
	_refresh_objective()

func _layout_hud_extras(effective_size: Vector2) -> void:
	if minimap == null or order_bar == null or objective_panel == null:
		return
	var show_hud := has_started and not town_hub_active and not _briefing_open
	# Collapsing the combat row folds the whole bottom stack (orders
	# + belt + abilities) down to a slim bar; the map gets the room.
	var show_bottom_stack := show_hud and not combat_row_collapsed
	minimap.visible = show_hud
	order_bar.visible = show_bottom_stack
	objective_panel.visible = show_hud
	if belt_panel != null:
		belt_panel.visible = show_bottom_stack and (dialogue_panel == null or not dialogue_panel.visible or dialogue_mode != "scene")
	if not show_hud:
		return
	var narrow := effective_size.x < 760.0
	var map_aspect := float(mission_state.height) / maxf(float(mission_state.width), 1.0)
	var minimap_width := 104.0 if narrow else clampf(effective_size.x * 0.15, 160.0, 208.0)
	minimap.custom_minimum_size = Vector2(minimap_width, minimap_width * map_aspect)
	minimap.size = minimap.custom_minimum_size
	# Order bar: always one row of seven. On narrow screens the
	# buttons shrink to fit the width with short labels instead of
	# wrapping into a second row that eats the map.
	var order_grid := order_bar.get_child(0) as GridContainer
	if order_grid != null:
		order_grid.columns = 7
	var order_button_width := 102.0
	if narrow:
		order_button_width = clampf((effective_size.x - 24.0 - 16.0 - 36.0) / 7.0, 44.0, 86.0)
	for order_button_value in order_buttons.values():
		var order_button := order_button_value as Button
		order_button.custom_minimum_size = Vector2(order_button_width, 44.0 if narrow else 46.0)
		order_button.clip_text = narrow
		order_button.add_theme_font_size_override("font_size", 11 if narrow else 14)
	_refresh_order_bar()
	order_bar.reset_size()
	order_bar.size = order_bar.get_combined_minimum_size()
	var order_x := maxf(12.0, (effective_size.x - order_bar.size.x) * 0.5) if narrow else maxf(12.0, (effective_size.x - minimap.size.x - 24.0 - order_bar.size.x) * 0.5)
	order_bar.position = Vector2(order_x, effective_size.y - order_bar.size.y - 12.0)
	if belt_panel != null:
		_refresh_potion_belt()
		belt_panel.reset_size()
		belt_panel.size = belt_panel.get_combined_minimum_size()
		var belt_anchor_y := order_bar.position.y if order_bar.visible else effective_size.y - 12.0
		belt_panel.position = Vector2(12.0, belt_anchor_y - belt_panel.size.y - 8.0)
	if narrow:
		# Minimap lives top-right under the menu button on phones,
		# so the bottom stack stays slim and the map fills the rest.
		minimap.position = Vector2(effective_size.x - minimap.size.x - 12.0, 68.0)
	else:
		minimap.position = Vector2(effective_size.x - minimap.size.x - 12.0, effective_size.y - minimap.size.y - 12.0)
	# Objective tracker: a slim line; centered on desktop, under the
	# party panel on narrow screens so the two never overlap.
	var objective_width := minf(effective_size.x - 24.0, 480.0) if narrow else clampf(effective_size.x * 0.36, 320.0, 500.0)
	objective_panel.size = Vector2(objective_width, 54.0 if narrow else 58.0)
	objective_label.add_theme_font_size_override("font_size", 14 if narrow else 16)
	if objective_caption_label != null:
		objective_caption_label.size = Vector2(objective_width - 24.0, 16.0)
	var objective_y := 16.0
	if narrow and party_panel != null:
		objective_y = party_panel.position.y + party_panel.size.y + 8.0
	objective_panel.position = Vector2((effective_size.x - objective_width) * 0.5, objective_y)
	if dialogue_panel != null:
		var dialogue_width := effective_size.x - 24.0 if narrow else clampf(effective_size.x * 0.72, 560.0, 860.0)
		var dialogue_height := 176.0 if narrow else 156.0
		dialogue_panel.size = Vector2(dialogue_width, dialogue_height)
		var dialogue_y := effective_size.y - dialogue_height - 118.0 if dialogue_mode == "scene" else objective_y + objective_panel.size.y + 10.0
		dialogue_panel.position = Vector2((effective_size.x - dialogue_width) * 0.5, dialogue_y)
		dialogue_portrait.position = Vector2(14, 14)
		dialogue_portrait.size = Vector2(64, 64) if narrow else Vector2(72, 72)
		var text_x := 92.0 if narrow else 100.0
		dialogue_speaker_label.position = Vector2(text_x, 12)
		dialogue_speaker_label.size = Vector2(dialogue_width - text_x - 16.0, 26)
		dialogue_text_label.position = Vector2(text_x, 42)
		dialogue_text_label.size = Vector2(dialogue_width - text_x - 16.0, dialogue_height - 106.0)
		dialogue_next_button.size = Vector2(132, 52)
		dialogue_next_button.position = Vector2(dialogue_width - 148.0, dialogue_height - 64.0)
	_refresh_minimap()

func _refresh_minimap() -> void:
	if minimap == null or camera == null or mission_state == null:
		return
	var viewport_size := get_viewport_rect().size
	var half_view := viewport_size * 0.5 / camera.zoom
	var corners := [
		GridMathScript.local_to_grid(camera.position + Vector2(-half_view.x, -half_view.y)),
		GridMathScript.local_to_grid(camera.position + Vector2(half_view.x, -half_view.y)),
		GridMathScript.local_to_grid(camera.position + Vector2(-half_view.x, half_view.y)),
		GridMathScript.local_to_grid(camera.position + Vector2(half_view.x, half_view.y)),
	]
	var view_rect := Rect2(corners[0], Vector2.ZERO)
	for corner in corners:
		view_rect = view_rect.expand(corner)
	minimap.view_cell_rect = view_rect
	minimap.queue_redraw()

func _on_minimap_camera_move(world_position: Vector2) -> void:
	if camera == null:
		return
	camera.position = world_position
	_clamp_camera()
	_refresh_minimap()

func _cycle_simulation_speed() -> void:
	if settings_simulation_speed >= SIMULATION_SPEED_MAX - 0.01:
		_set_simulation_speed(SIMULATION_SPEED_MIN)
	else:
		_step_simulation_speed(1)
	_refresh_order_bar()

func _refresh_order_bar() -> void:
	if order_buttons.is_empty():
		return
	var narrow := _layout_narrow
	var suffix := "_short" if narrow else ""
	(order_buttons["attack_move"] as Button).text = tr("ui.order.attack_move" + suffix)
	(order_buttons["attack_move"] as Button).tooltip_text = tr("ui.order.attack_move")
	(order_buttons["stop"] as Button).text = tr("ui.order.stop" + suffix)
	(order_buttons["stop"] as Button).tooltip_text = tr("ui.order.stop")
	var hold_button := order_buttons["hold"] as Button
	hold_button.text = tr("ui.order.hold" + suffix)
	hold_button.tooltip_text = tr("ui.order.hold")
	hold_button.modulate = Color8(255, 225, 150) if simulation != null and simulation.party_stance == "hold" else Color.WHITE
	(order_buttons["pause"] as Button).text = tr("ui.pause_short" if narrow else "ui.pause") if is_simulation_running else tr("ui.resume_short" if narrow else "ui.resume")
	(order_buttons["pause"] as Button).tooltip_text = tr("ui.pause") if is_simulation_running else tr("ui.resume")
	if combat_pause_button != null:
		combat_pause_button.text = tr("ui.pause_short") if is_simulation_running else tr("ui.resume_short")
		combat_pause_button.tooltip_text = tr("ui.pause") if is_simulation_running else tr("ui.resume")
	if order_buttons.has("autocast"):
		var autocast_button := order_buttons["autocast"] as Button
		autocast_button.text = (tr("ui.order.autocast_short") if narrow else tr("ui.order.autocast") % str(simulation.autocast_mode if simulation != null else "avg"))
		autocast_button.tooltip_text = tr("ui.order.autocast") % str(simulation.autocast_mode if simulation != null else "avg")
	var has_caster := _party_has_caster()
	if order_buttons.has("autocast"):
		(order_buttons["autocast"] as Button).disabled = not has_caster
	if order_buttons.has("offensive"):
		var offensive_button := order_buttons["offensive"] as Button
		offensive_button.disabled = not has_caster
		var offensive_label := "off"
		if simulation != null and not str(simulation.offensive_autocast_spell).is_empty():
			offensive_label = "%s≥%d" % [mission_view.localized_ability_name(str(simulation.offensive_autocast_spell)), int(simulation.offensive_autocast_min_targets)]
		offensive_button.text = tr("ui.order.offensive_short") if narrow else tr("ui.order.offensive") % offensive_label
		offensive_button.tooltip_text = tr("ui.order.offensive") % offensive_label
	var speed_template := tr("ui.order.speed_short") if narrow else tr("ui.order.speed")
	(order_buttons["speed"] as Button).text = speed_template % [_format_speed(settings_simulation_speed)]
	(order_buttons["speed"] as Button).tooltip_text = tr("ui.order.speed") % [_format_speed(settings_simulation_speed)]

## Potion belt HUD: rebuild only when visible slots/counts/locale
## change. Health always shows (disabled at 0); mana slots only
## while a caster is in the party.
func _refresh_potion_belt() -> void:
	if belt_panel == null or belt_row == null or mission_state == null:
		return
	var counts: Dictionary = mission_state.belt_counts()
	var has_caster := PotionBeltScript.party_has_caster(mission_state.party_units())
	var slots: Array[Dictionary] = PotionBeltScript.visible_slots(counts, has_caster)
	var signature_parts: Array[String] = [TranslationServer.get_locale(), str(_layout_narrow)]
	for slot in slots:
		signature_parts.append("%s:%d" % [str(slot.slot_id), int(slot.count)])
	var signature := "|".join(signature_parts)
	if signature == _belt_signature and belt_row.get_child_count() == slots.size():
		return
	_belt_signature = signature
	for child in belt_row.get_children():
		belt_row.remove_child(child)
		child.free()
	belt_buttons.clear()
	var icons := {"health": "potion_red", "regen": "heart", "antidote": "cross",
		"fighter": "sword", "mana": "potion_blue", "mage": "gem", "mana_flow": "mana"}
	for slot in slots:
		var slot_id := str(slot.slot_id)
		var button := Button.new()
		button.name = "Belt_" + slot_id
		button.set_meta("slot_id", slot_id)
		button.custom_minimum_size = Vector2(48, 50) if _layout_narrow else Vector2(60, 62)
		button.add_theme_font_size_override("font_size", 10 if _layout_narrow else 12)
		button.clip_text = true
		var belt_icon := TextureRect.new()
		belt_icon.name = "Icon"
		belt_icon.texture = load("res://addons/pixel_ui_fantasy/icons/%s.png" % str(icons.get(slot_id, "potion_red"))) as Texture2D
		belt_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		belt_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		belt_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		belt_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var belt_icon_size := 24.0 if _layout_narrow else 28.0
		belt_icon.position = Vector2((button.custom_minimum_size.x - belt_icon_size) * 0.5, 3.0)
		belt_icon.size = Vector2(belt_icon_size, belt_icon_size)
		button.add_child(belt_icon)
		button.text = ("\n×%d" % int(slot.count)) if _layout_narrow else ("\n%s ×%d" % [tr(str(slot.label_key)), int(slot.count)])
		button.tooltip_text = tr("ui.belt.tooltip") % [tr(str(slot.label_key)), int(slot.count)]
		button.disabled = int(slot.count) <= 0
		_style_belt_button(button, bool(slot.mana))
		_add_press_feedback(button)
		button.pressed.connect(_on_belt_slot_pressed.bind(slot_id))
		belt_row.add_child(button)
		belt_buttons[slot_id] = button

func _style_belt_button(button: Button, mana_slot: bool) -> void:
	button.theme_type_variation = &"IconButton"
	if mana_slot:
		button.add_theme_color_override("font_color", Color8(168, 210, 240))

func _on_belt_slot_pressed(slot_id: String) -> void:
	if mission_state == null or mission_view == null:
		return
	var result: Dictionary = mission_state.use_belt_potion(slot_id, mission_view.selected_unit_ids)
	if not bool(result.get("ok", false)):
		var reason := str(result.get("reason", ""))
		if reason == "mana_potion_non_caster":
			_on_feedback_changed("ui.belt.mana_non_caster", [])
		elif reason == "no_target":
			_on_feedback_changed("ui.belt.no_target", [])
		else:
			_on_feedback_changed("ui.belt.nothing", [])
		_refresh_potion_belt()
		return
	var definition = mission_state.item_defs_by_id.get(str(result.get("item_def_id", "")))
	var item_name := tr(str(definition.name_key)) if definition != null else slot_id
	_on_feedback_changed("ui.belt.used", [item_name, _localized_unit_name(str(result.get("target_id", "")))])
	if audio_director != null:
		audio_director.play_sfx("heal")
	_belt_signature = ""
	_refresh_potion_belt()
	_refresh_party_status()
	_apply_responsive_layout()

func _format_speed(value: float) -> String:
	return str(int(value)) if is_equal_approx(value, roundf(value)) else str(value)

func _refresh_objective() -> void:
	if objective_label == null or mission_state == null:
		return
	if objective_caption_label != null:
		objective_caption_label.text = tr("ui.objective.current")
	objective_label.text = _current_objective_text()

func _current_objective_text() -> String:
	if mission_state.victory_rule == "script":
		return tr("ui.briefing.objective.script")
	for quest_id_value in mission_state.quest_states_by_id.keys():
		var quest_id := str(quest_id_value)
		var quest_state = mission_state.quest_states_by_id[quest_id]
		if quest_state.complete:
			continue
		for trigger in mission_fixture_data.get("triggers", []):
			if str(trigger.get("quest_id", "")) != quest_id or str(trigger.get("from_stage", "")) != str(quest_state.stage_id):
				continue
			var event_type := str(trigger.get("event", ""))
			var target_id := str(trigger.get("source_id", "")) if event_type == "interaction" else str(trigger.get("target_id", ""))
			var target_name := _localized_unit_name(target_id)
			if event_type == "interaction":
				if str(trigger.get("action", "")) == "open_gate":
					return tr("ui.briefing.objective.pull_lever")
				return tr("ui.briefing.objective.meet") % [target_name]
			if event_type == "enemy_defeated":
				return tr("ui.briefing.objective.defeat") % [target_name]
			if event_type == "caravan_arrived":
				return tr("ui.briefing.objective.caravan") % [target_name]
			if event_type == "escort_arrived":
				return tr("ui.briefing.objective.escort") % [target_name]
	return tr("ui.objective.complete")


func _start_dialogue(dialogue_id: String) -> void:
	var dialogue = mission_state.dialogues_by_id.get(dialogue_id)
	if dialogue == null or dialogue_panel == null:
		return
	_start_dialogue_lines(dialogue.lines, str(dialogue.mode))

## Combat is active while any living enemy is aggroed (alerted).
func _combat_active() -> bool:
	if mission_state == null:
		return false
	for unit in mission_state.all_units_sorted():
		if unit.kind == "enemy" and unit.is_alive() and unit.alerted:
			return true
	return false

func _dialogue_is_boss_intro(lines: Array) -> bool:
	if mission_state == null:
		return false
	for line in lines:
		if typeof(line) != TYPE_DICTIONARY:
			continue
		var speaker = mission_state.units_by_id.get(str(line.get("speaker_id", "")))
		if speaker != null and speaker.kind == "enemy" and speaker.is_boss:
			return true
	return false

## Open a dialogue in its classified mode (see DialogueFlow). If one
## is already open the new dialogue queues behind it, in order.
func _start_dialogue_lines(lines: Array, requested_mode: String = "", joining: bool = false) -> void:
	if dialogue_panel == null or lines.is_empty():
		return
	if dialogue_panel.visible:
		dialogue_pending.append({"lines": lines.duplicate(true), "mode": requested_mode, "joining": joining})
		return
	dialogue_queue.clear()
	for line in lines:
		dialogue_queue.append(line.duplicate(true))
	dialogue_index = 0
	dialogue_mode = DialogueFlowScript.classify(settings_dialogue_mode, requested_mode, joining, _dialogue_is_boss_intro(lines), _combat_active())
	dialogue_was_running = is_simulation_running
	_dialogue_user_paused = false
	if DialogueFlowScript.pauses_simulation(dialogue_mode):
		is_simulation_running = false
	# Flow/slow panels are non-modal: orders pass through everything
	# except the Next button, which always stays tappable.
	dialogue_panel.mouse_filter = Control.MOUSE_FILTER_STOP if dialogue_mode == "scene" else Control.MOUSE_FILTER_PASS
	dialogue_panel.visible = true
	UiMotionScript.animate_in(dialogue_panel, 0.18)
	_layout_hud_extras(get_viewport_rect().size)
	_show_dialogue_line()

func _show_dialogue_line() -> void:
	if dialogue_index < 0 or dialogue_index >= dialogue_queue.size():
		_close_dialogue()
		return
	var line: Dictionary = dialogue_queue[dialogue_index]
	var speaker_id := str(line.get("speaker_id", ""))
	dialogue_speaker_label.text = _localized_unit_name(speaker_id)
	if dialogue_portrait != null:
		# Oval portrait in a brass frame on parchment, original-style.
		var portrait_style := StyleBoxEmpty.new()
		dialogue_portrait.add_theme_stylebox_override("panel", portrait_style)
		var oval := dialogue_portrait.get_node_or_null("OvalPortrait")
		if oval == null:
			oval = OvalPortraitScript.new()
			oval.name = "OvalPortrait"
			oval.set_anchors_preset(Control.PRESET_FULL_RECT)
			oval.mouse_filter = Control.MOUSE_FILTER_IGNORE
			dialogue_portrait.add_child(oval)
		oval.configure(speaker_id, dialogue_speaker_label.text)
		dialogue_portrait_label.text = ""
	var text_key := str(line.get("text_key", ""))
	var localized := tr(text_key) if not text_key.is_empty() else ""
	_dialogue_full_text = localized if not localized.is_empty() and localized != text_key else str(line.get("text", ""))
	_dialogue_typewriter_chars = 0.0
	_dialogue_line_elapsed = 0.0
	dialogue_text_label.text = ""
	dialogue_next_button.text = tr("ui.dialogue.next") if dialogue_index + 1 < dialogue_queue.size() else tr("ui.dialogue.close")
	# Hero lines are voiced in flow/slow too; speaking never blocks
	# orders (audio director cooldowns still apply).
	if dialogue_mode != "scene" and audio_director != null and speaker_id.begins_with("hero_"):
		audio_director.play_voice(speaker_id, "dialogue", _dialogue_full_text)

func _advance_dialogue() -> void:
	if _dialogue_typewriter_chars < float(_dialogue_full_text.length()):
		_dialogue_typewriter_chars = float(_dialogue_full_text.length())
		dialogue_text_label.text = _dialogue_full_text
		return
	dialogue_index += 1
	if dialogue_index >= dialogue_queue.size():
		_close_dialogue()
	else:
		_show_dialogue_line()

func _close_dialogue() -> void:
	if dialogue_panel != null:
		dialogue_panel.visible = false
	dialogue_queue.clear()
	dialogue_index = 0
	var terminal_ongoing: bool = mission_state != null and mission_state.terminal_state == "ongoing"
	is_simulation_running = DialogueFlowScript.restore_running(dialogue_mode, dialogue_was_running, _dialogue_user_paused, is_simulation_running, terminal_ongoing)
	dialogue_was_running = false
	_dialogue_user_paused = false
	_dialogue_line_elapsed = 0.0
	if start_pause_button != null and has_started:
		start_pause_button.text = tr("ui.pause") if is_simulation_running else tr("ui.resume")
	_layout_hud_extras(get_viewport_rect().size)
	if not dialogue_pending.is_empty() and terminal_ongoing:
		var next: Dictionary = dialogue_pending.pop_front()
		_start_dialogue_lines(next.get("lines", []), str(next.get("mode", "")), bool(next.get("joining", false)))
	elif not terminal_ongoing:
		dialogue_pending.clear()

## Bottom combat ability row for the selected hero (spells +
## techniques with stone-tablet icons) plus the spellbook overlay.
## The «Книга» button exists only while a caster is in the party;
## collapsing the row is session-only and keeps Book/belt/orders.
func _build_spellbook(ui_root: Control, ui_theme: Theme) -> void:
	spellbook_panel = PanelContainer.new()
	spellbook_panel.name = "CombatAbilityRow"
	spellbook_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spellbook_panel.clip_contents = true
	spellbook_panel.theme = ui_theme
	spellbook_panel.theme_type_variation = &"HudPanel"
	ui_root.add_child(spellbook_panel)
	var row := HBoxContainer.new()
	row.name = "CombatRow"
	row.add_theme_constant_override("separation", 6)
	spellbook_panel.add_child(row)
	spellbook_scroll = ScrollContainer.new()
	spellbook_scroll.name = "CombatRowScroll"
	spellbook_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	spellbook_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	spellbook_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spellbook_scroll)
	spellbook_grid = GridContainer.new()
	spellbook_grid.name = "CombatAbilities"
	spellbook_grid.columns = 1
	spellbook_grid.add_theme_constant_override("h_separation", 4)
	spellbook_grid.add_theme_constant_override("v_separation", 0)
	spellbook_scroll.add_child(spellbook_grid)
	spellbook_cancel_button = Button.new()
	spellbook_cancel_button.name = "CancelSpellTargeting"
	spellbook_cancel_button.custom_minimum_size = Vector2(62, 74)
	spellbook_cancel_button.add_theme_font_size_override("font_size", 13)
	_style_combat_side_button(spellbook_cancel_button)
	spellbook_cancel_button.pressed.connect(mission_view.cancel_spell_targeting)
	row.add_child(spellbook_cancel_button)
	book_button = Button.new()
	book_button.name = "SpellbookBookButton"
	book_button.custom_minimum_size = Vector2(60, 74)
	book_button.add_theme_font_size_override("font_size", 14)
	_style_combat_side_button(book_button)
	book_button.pressed.connect(_toggle_spellbook)
	row.add_child(book_button)
	combat_collapse_button = Button.new()
	combat_collapse_button.name = "CombatRowCollapse"
	combat_collapse_button.custom_minimum_size = Vector2(56, 74)
	combat_collapse_button.add_theme_font_size_override("font_size", 12)
	_style_combat_side_button(combat_collapse_button)
	combat_collapse_button.pressed.connect(_toggle_combat_row_collapsed)
	row.add_child(combat_collapse_button)
	# Pause stays reachable while the bottom stack is folded away.
	combat_pause_button = Button.new()
	combat_pause_button.name = "CombatPause"
	combat_pause_button.visible = false
	combat_pause_button.custom_minimum_size = Vector2(56, 74)
	combat_pause_button.add_theme_font_size_override("font_size", 13)
	_style_combat_side_button(combat_pause_button)
	combat_pause_button.pressed.connect(_toggle_simulation)
	row.add_child(combat_pause_button)
	spellbook_overlay = SpellbookOverlayScript.new()
	spellbook_overlay.setup(mission_state, mission_view, simulation)
	spellbook_overlay.cast_requested.connect(_on_spellbook_cast_requested)
	spellbook_overlay.autocast_mode_requested.connect(_cycle_autocast_mode)
	spellbook_overlay.offensive_autocast_requested.connect(_cycle_offensive_autocast)
	ui_root.add_child(spellbook_overlay)
	_refresh_spellbook()

func _style_combat_side_button(button: Button) -> void:
	_add_press_feedback(button)
	button.theme_type_variation = &"IconButton"
	button.autowrap_mode = TextServer.AUTOWRAP_OFF
	button.clip_text = true

func _combat_hero() -> Variant:
	if mission_state == null or mission_view == null:
		return null
	var hero = mission_state.units_by_id.get(str(mission_view.selected_unit_id))
	if hero != null and hero.kind == "hero":
		return hero
	for hero_id in mission_view.selected_unit_ids:
		hero = mission_state.units_by_id.get(str(hero_id))
		if hero != null and hero.kind == "hero":
			return hero
	return null

## Selected hero's row: known catalog spells in catalog order, then
## any other known magic, then martial techniques.
func _combat_ability_ids(hero: Variant) -> Array[String]:
	var result: Array[String] = []
	if hero == null:
		return result
	for spell_id in SpellCatalogScript.spell_ids():
		if hero.ability_ids.has(spell_id) and mission_state.abilities_by_id.has(spell_id) \
				and HeroClassesScript.can_use_ability(hero, spell_id, mission_state.abilities_by_id[spell_id]):
			result.append(spell_id)
	for ability_id_value in hero.ability_ids:
		var ability_id := str(ability_id_value)
		if result.has(ability_id) or HeroClassesScript.is_technique(ability_id):
			continue
		if mission_state.abilities_by_id.has(ability_id) \
				and HeroClassesScript.can_use_ability(hero, ability_id, mission_state.abilities_by_id[ability_id]):
			result.append(ability_id)
	for technique_id in HeroClassesScript.techniques_for(str(hero.id)):
		if hero.ability_ids.has(technique_id) and mission_state.abilities_by_id.has(technique_id):
			result.append(technique_id)
	return result

## Long ability names wrap to two lines instead of clipping
## ("Frost Nova", "Stone Curse", «Ледяная волна»).
func _two_line_ability_name(ability_name: String) -> String:
	if ability_name.length() > 9 and " " in ability_name:
		return ability_name.replacen(" ", "\n")
	return ability_name

func _toggle_combat_row_collapsed() -> void:
	combat_row_collapsed = not combat_row_collapsed
	_combat_signature = ""
	_refresh_spellbook()
	_apply_responsive_layout()

func _toggle_spellbook() -> void:
	if spellbook_overlay == null:
		return
	if spellbook_overlay.is_open():
		spellbook_overlay.close_book()
		return
	var selected_id := str(mission_view.selected_unit_id) if mission_view != null else ""
	if spellbook_overlay.open_book(selected_id):
		spellbook_overlay.layout_book(get_viewport_rect().size)
		spellbook_overlay.refresh()

func _on_spellbook_cast_requested(hero_id: String, spell_id: String) -> void:
	if spellbook_overlay != null:
		spellbook_overlay.close_book()
	# Existing targeting: select that hero, arm the spell; the
	# range ring and walk-and-cast take over from here.
	mission_view.select_unit(hero_id)
	if str(mission_view.selected_ability_id) == spell_id:
		mission_view.cancel_spell_targeting()
	mission_view.select_spell(spell_id)
	_refresh_spellbook()

## While the book is open combat hotkeys must not fire: swallow
## keys here (before the input router), Esc/backquote close it.
func _input(event: InputEvent) -> void:
	if spellbook_overlay == null or not spellbook_overlay.is_open():
		return
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo and key.keycode in [KEY_ESCAPE, KEY_QUOTELEFT]:
			spellbook_overlay.close_book()
		get_viewport().set_input_as_handled()

func _refresh_spellbook(_ability_id: String = "") -> void:
	if spellbook_panel == null or mission_view == null or mission_state == null:
		return
	var hero = _combat_hero()
	var ability_ids := _combat_ability_ids(hero)
	var has_caster := SpellbookOverlayScript.party_has_caster(mission_state.party_units())
	var targeting: bool = not str(mission_view.selected_ability_id).is_empty()
	var state: Dictionary = SpellbookOverlayScript.combat_row_state(
		combat_row_collapsed, has_caster, targeting)
	var narrow := _layout_narrow
	# Locale and narrow width are not in the signature: names and
	# sizes refresh in place below so neither a locale switch nor a
	# rotation/resize ever frees a live button.
	var signature := "|".join([
		str(hero.id) if hero != null else "", ",".join(ability_ids),
		str(combat_row_collapsed), str(has_caster)])
	var button_size := Vector2(52, 62) if narrow else Vector2(66, 76)
	var icon_size := 36.0 if narrow else 44.0
	if signature != _combat_signature:
		_combat_signature = signature
		for child in spellbook_grid.get_children():
			spellbook_grid.remove_child(child)
			child.free()
		_combat_buttons.clear()
		spellbook_grid.columns = maxi(1, ability_ids.size())
		for ability_id in ability_ids:
			var ability = mission_state.abilities_by_id.get(ability_id)
			var button := Button.new()
			button.name = ("Technique_" if HeroClassesScript.is_technique(ability_id) else "Spell_") + ability_id
			button.set_meta("ability_id", ability_id)
			button.toggle_mode = true
			button.custom_minimum_size = button_size
			button.tooltip_text = mission_view.localized_ability_name(ability_id)
			var icon = SpellIconScript.new()
			icon.name = "Icon"
			icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			icon.position = Vector2((button_size.x - icon_size) * 0.5, 2)
			icon.size = Vector2(icon_size, icon_size)
			icon.setup(ability_id, str(ability.school) if ability != null else "")
			button.add_child(icon)
			var badge := Label.new()
			badge.name = "Badge"
			badge.position = Vector2(button_size.x - 27.0, 1)
			badge.size = Vector2(26, 18)
			badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
			badge.add_theme_font_size_override("font_size", 11)
			var badge_style := StyleBoxFlat.new()
			badge_style.bg_color = Color8(24, 18, 12, 225)
			badge_style.border_color = Color8(168, 135, 79)
			badge_style.set_border_width_all(1)
			badge_style.set_corner_radius_all(6)
			badge.add_theme_stylebox_override("normal", badge_style)
			button.add_child(badge)
			var name_label := Label.new()
			name_label.name = "Name"
			name_label.text = _two_line_ability_name(mission_view.localized_ability_name(ability_id))
			name_label.position = Vector2(1, button_size.y - 24.0)
			name_label.size = Vector2(button_size.x - 2.0, 23)
			name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			name_label.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
			name_label.clip_text = false
			name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			name_label.add_theme_font_size_override("font_size", 10 if narrow else 12)
			name_label.add_theme_constant_override("line_spacing", 0)
			name_label.add_theme_color_override("font_color", Color8(245, 232, 200))
			button.add_child(name_label)
			_add_press_feedback(button)
			button.pressed.connect(mission_view.select_spell.bind(ability_id))
			spellbook_grid.add_child(button)
			_combat_buttons[ability_id] = button
	# In-place dynamic state: badges, cooldowns, targeting highlight.
	for ability_id in _combat_buttons.keys():
		var button: Button = _combat_buttons[ability_id]
		button.custom_minimum_size = button_size
		var resize_icon = button.get_node_or_null("Icon")
		if resize_icon != null:
			resize_icon.position = Vector2((button_size.x - icon_size) * 0.5, 2)
			resize_icon.size = Vector2(icon_size, icon_size)
		var resize_badge = button.get_node_or_null("Badge")
		if resize_badge != null:
			resize_badge.position = Vector2(button_size.x - 27.0, 1)
		var resize_name := button.get_node_or_null("Name") as Label
		if resize_name != null:
			resize_name.position = Vector2(1, button_size.y - 24.0)
			resize_name.size = Vector2(button_size.x - 2.0, 23)
			resize_name.add_theme_font_size_override("font_size", 10 if narrow else 12)
		var ability = mission_state.abilities_by_id.get(str(ability_id))
		if ability == null or hero == null:
			continue
		var cooldown := int(hero.cooldowns_by_ability.get(str(ability_id), 0))
		var is_technique := HeroClassesScript.is_technique(str(ability_id))
		var insufficient := not is_technique \
			and HeroClassesScript.effective_resource(hero) < int(ability.resource_cost)
		var active: bool = str(ability_id) == str(mission_view.selected_ability_id)
		button.button_pressed = active
		button.disabled = cooldown > 0 or not hero.is_alive()
		button.tooltip_text = mission_view.localized_ability_name(str(ability_id))
		var name_label := button.get_node_or_null("Name") as Label
		if name_label != null:
			name_label.text = _two_line_ability_name(mission_view.localized_ability_name(str(ability_id)))
		var badge := button.get_node_or_null("Badge") as Label
		if badge != null:
			if cooldown > 0:
				badge.text = tr("ui.spellbook.seconds") % SpellbookOverlayScript.cooldown_seconds(cooldown)
			elif is_technique:
				badge.text = tr("ui.spellbook.seconds") % SpellbookOverlayScript.cooldown_seconds(int(ability.cooldown_ticks))
			else:
				badge.text = str(int(ability.resource_cost))
			badge.add_theme_color_override("font_color",
				Color8(255, 110, 90) if insufficient else Color8(245, 232, 200))
		var icon = button.get_node_or_null("Icon")
		if icon != null:
			icon.set_icon_state(cooldown > 0 or insufficient or not hero.is_alive(), active)
		var style := StyleBoxFlat.new()
		style.bg_color = Color8(74, 58, 34) if active else Color8(43, 34, 24)
		style.border_color = Color8(255, 223, 138) if active else Color8(110, 87, 54)
		style.set_border_width_all(3 if active else 2)
		style.set_corner_radius_all(12)
		style.anti_aliasing = true
		button.add_theme_stylebox_override("normal", style)
		var pressed_style: StyleBoxFlat = style.duplicate()
		pressed_style.bg_color = Color8(96, 74, 42)
		button.add_theme_stylebox_override("pressed", pressed_style)
		button.add_theme_stylebox_override("hover", pressed_style)
		var disabled_style: StyleBoxFlat = style.duplicate()
		disabled_style.bg_color = Color8(34, 28, 22)
		button.add_theme_stylebox_override("disabled", disabled_style)
	spellbook_scroll.visible = bool(state.abilities_visible)
	spellbook_cancel_button.visible = bool(state.cancel_visible)
	spellbook_cancel_button.text = tr("ui.cancel")
	book_button.visible = bool(state.book_visible)
	book_button.text = tr("ui.spellbook.book")
	book_button.tooltip_text = tr("ui.spellbook.title")
	combat_collapse_button.text = tr(str(state.collapse_label_key))
	if combat_pause_button != null:
		combat_pause_button.visible = combat_row_collapsed
		combat_pause_button.text = tr("ui.pause_short") if is_simulation_running else tr("ui.resume_short")
		combat_pause_button.tooltip_text = tr("ui.pause") if is_simulation_running else tr("ui.resume")
	spellbook_panel.visible = has_started and not town_hub_active and not _briefing_open
	var viewport_size := _last_layout_size if _last_layout_size.x > 0.0 else get_viewport_rect().size
	if viewport_size.x > 0.0 and viewport_size.y > 0.0:
		_layout_spellbook(viewport_size)

func _add_press_feedback(button: Button) -> void:
	UiMotionScript.add_press_feedback(button)

func _style_classic_button(button: Button, featured: bool = false) -> void:
	_add_press_feedback(button)
	# Design-system variants only (docs/UI_DESIGN.md): featured is the
	# one lantern-gold primary action, the rest are parchment.
	button.theme_type_variation = &"PrimaryButton" if featured else &"SecondaryButton"
	if featured:
		button.add_theme_font_size_override("font_size", 19)

func _build_party_panel(ui_root: Control, ui_theme: Theme) -> void:
	party_panel = PanelContainer.new()
	party_panel.name = "PartyPortraitPanel"
	party_panel.position = Vector2(18, 18)
	party_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	party_panel.theme = ui_theme
	party_panel.theme_type_variation = &"HudPanel"
	party_panel.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ui_root.add_child(party_panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 3)
	party_panel.add_child(column)
	var toolbar := HBoxContainer.new()
	toolbar.add_theme_constant_override("separation", 4)
	column.add_child(toolbar)
	party_heading = Label.new()
	party_heading.name = "PartyHeading"
	party_heading.text = tr("ui.party")
	_refresh_order_bar()
	_refresh_objective()
	party_heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	party_heading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	party_heading.theme_type_variation = &"OnDark"
	party_heading.add_theme_font_size_override("font_size", 15)
	toolbar.add_child(party_heading)
	party_select_all_button = Button.new()
	party_select_all_button.name = "SelectAllParty"
	party_select_all_button.custom_minimum_size = Vector2(56, 44)
	party_select_all_button.add_theme_font_size_override("font_size", 14)
	_style_classic_button(party_select_all_button)
	_add_press_feedback(party_select_all_button)
	party_select_all_button.pressed.connect(_on_party_select_all_pressed)
	toolbar.add_child(party_select_all_button)
	party_inspect_button = Button.new()
	party_inspect_button.name = "InspectSelectedHero"
	party_inspect_button.custom_minimum_size = Vector2(88, 44)
	party_inspect_button.add_theme_font_size_override("font_size", 13)
	_style_classic_button(party_inspect_button)
	_add_press_feedback(party_inspect_button)
	party_inspect_button.pressed.connect(_open_selected_hero_equipment)
	toolbar.add_child(party_inspect_button)
	party_row = HBoxContainer.new()
	party_row.name = "PartyStatus"
	party_row.add_theme_constant_override("separation", 4)
	column.add_child(party_row)
	_refresh_party_toolbar()

func _build_party_status() -> void:
	party_buttons.clear()
	party_name_labels.clear()
	party_stat_labels.clear()
	party_health_bars.clear()
	party_resource_bars.clear()
	for unit in mission_state.all_units_sorted():
		if unit.kind != "hero":
			continue
		var hero_id := str(unit.id)
		var card := VBoxContainer.new()
		card.name = "PartyCard_%s" % hero_id
		card.custom_minimum_size.x = 66
		card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		card.add_theme_constant_override("separation", 1)
		party_row.add_child(card)
		var hero_button := Button.new()
		hero_button.name = "Select_%s" % hero_id
		hero_button.text = ""
		hero_button.tooltip_text = mission_view.localized_unit_name(unit)
		hero_button.custom_minimum_size = Vector2(62, 62)
		hero_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		hero_button.clip_contents = true
		_style_classic_button(hero_button)
		var portrait := OvalPortraitScript.new()
		portrait.name = "PortraitArt"
		portrait.set_anchors_preset(Control.PRESET_FULL_RECT)
		portrait.offset_left = 4
		portrait.offset_top = 2
		portrait.offset_right = -4
		portrait.offset_bottom = -2
		portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
		portrait.configure(hero_id, mission_view.localized_unit_name(unit))
		hero_button.add_child(portrait)
		_add_press_feedback(hero_button)
		hero_button.pressed.connect(_on_party_hero_pressed.bind(hero_id))
		card.add_child(hero_button)
		var name_label := Label.new()
		name_label.name = "HeroName"
		name_label.text = mission_view.localized_unit_name(unit)
		name_label.clip_text = true
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_label.add_theme_font_size_override("font_size", 12)
		name_label.add_theme_color_override("font_color", Color8(239, 225, 199))
		name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(name_label)
		var stats := Label.new()
		stats.name = "Vitals"
		stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		stats.add_theme_font_size_override("font_size", 11)
		stats.add_theme_color_override("font_color", Color8(224, 213, 190))
		stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(stats)
		var health := _make_party_meter(Color8(183, 55, 48))
		health.name = "Health"
		card.add_child(health)
		var resource := _make_party_meter(Color8(69, 139, 203))
		resource.name = "Resource"
		card.add_child(resource)
		party_buttons[hero_id] = hero_button
		party_name_labels[hero_id] = name_label
		party_stat_labels[hero_id] = stats
		party_health_bars[hero_id] = health
		party_resource_bars[hero_id] = resource
	_refresh_party_status()

func _make_party_meter(fill_color: Color) -> ProgressBar:
	var meter := ProgressBar.new()
	meter.show_percentage = false
	meter.custom_minimum_size = Vector2(0, 7)
	meter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var background := StyleBoxFlat.new()
	background.bg_color = Color8(27, 22, 17)
	background.set_corner_radius_all(4)
	background.anti_aliasing = true
	meter.add_theme_stylebox_override("background", background)
	var fill := StyleBoxFlat.new()
	fill.bg_color = fill_color
	fill.set_corner_radius_all(4)
	fill.anti_aliasing = true
	meter.add_theme_stylebox_override("fill", fill)
	return meter

func _on_party_hero_pressed(hero_id: String) -> void:
	if mission_view != null:
		mission_view.toggle_unit_selection(hero_id)

func _on_party_select_all_pressed() -> void:
	if mission_view != null:
		mission_view.toggle_all_party_selection()

func _refresh_party_toolbar() -> void:
	if party_select_all_button == null or party_inspect_button == null:
		return
	party_select_all_button.text = tr("ui.party_select_all")
	party_select_all_button.tooltip_text = tr("ui.party_select_all_tooltip")
	party_inspect_button.text = tr("ui.hero_inspect")
	party_inspect_button.tooltip_text = tr("ui.hero_inspect_tooltip")
	var selected_id := str(mission_view.selected_unit_id) if mission_view != null else ""
	var selected = mission_state.units_by_id.get(selected_id) if mission_state != null else null
	party_inspect_button.disabled = selected == null or not selected.is_alive()
	var active_ids: Array = mission_view.selected_unit_ids if mission_view != null else []
	var all_living_active: bool = not mission_state.party_ids.is_empty() if mission_state != null else false
	if mission_state != null:
		for hero_id_value in mission_state.party_ids:
			var hero = mission_state.units_by_id.get(str(hero_id_value))
			if hero != null and hero.is_alive() and not active_ids.has(str(hero_id_value)):
				all_living_active = false
		party_select_all_button.add_theme_color_override("font_color", Color8(146, 106, 44) if all_living_active else Color8(61, 43, 24))
	party_select_all_button.tooltip_text = tr("ui.party_clear_all_tooltip") if all_living_active else tr("ui.party_select_all_tooltip")

func _apply_party_portrait_style(button: Button, is_active: bool, is_focus: bool) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = Color8(54, 43, 32, 248) if is_active else Color8(31, 29, 27, 238)
	style.border_width_left = 3 if is_active else 1
	style.border_width_top = 3 if is_active else 1
	style.border_width_right = 3 if is_active else 1
	style.border_width_bottom = 3 if is_active else 1
	style.border_color = Color8(255, 217, 122) if is_focus else Color8(140, 199, 120) if is_active else Color8(120, 100, 74)
	style.set_corner_radius_all(12)
	style.anti_aliasing = true
	style.shadow_color = Color(0.16, 0.10, 0.04, 0.35)
	style.shadow_size = 4
	style.shadow_offset = Vector2(0.0, 2.0)
	style.content_margin_left = 1.0
	style.content_margin_top = 1.0
	style.content_margin_right = 1.0
	style.content_margin_bottom = 1.0
	button.add_theme_stylebox_override("normal", style)
	button.add_theme_stylebox_override("pressed", style)
	button.add_theme_stylebox_override("focus", style)
	var hover_style := style.duplicate() as StyleBoxFlat
	hover_style.bg_color = hover_style.bg_color.lightened(0.16)
	button.add_theme_stylebox_override("hover", hover_style)
	button.add_theme_stylebox_override("disabled", style)

func _open_selected_hero_equipment() -> void:
	if private_classic_ui == null or mission_view == null or mission_view.selected_unit_id.is_empty():
		return
	var hero = mission_state.units_by_id.get(str(mission_view.selected_unit_id))
	if hero == null or not hero.is_alive():
		return
	if not private_classic_ui.is_menu_open():
		_toggle_menu()
	private_classic_ui.refresh_gameplay_windows(mission_state, mission_view, int(mission_state.campaign.gold), _live_camera_zoom())
	private_classic_ui.set_equipment_owner(str(hero.id))
	private_classic_ui.show_page("equipment")
	private_classic_ui.layout(get_viewport_rect().size, private_classic_ui.is_phone_layout)

func _refresh_party_status() -> void:
	if party_buttons.is_empty() or mission_state == null:
		return
	for hero_id_value in party_buttons.keys():
		var hero_id := str(hero_id_value)
		var unit = mission_state.units_by_id.get(hero_id)
		if unit == null:
			continue
		var current_hp := int(unit.hp)
		var maximum_hp := maxi(int(unit.max_hp), 1)
		if unit.health_fraction() > LOW_HEALTH_AUTO_PAUSE_FRACTION:
			critical_health_pause_seen.erase(hero_id)
		var is_caster := HeroClassesScript.is_caster(unit)
		var current_resource := HeroClassesScript.effective_resource(unit)
		var maximum_resource := HeroClassesScript.effective_max_resource(unit)
		var hero_name: String = mission_view.localized_unit_name(unit)
		var hero_button: Button = party_buttons[hero_id]
		var is_active: bool = mission_view.selected_unit_ids.has(hero_id) and unit.is_alive()
		var is_focus: bool = hero_id == str(mission_view.selected_unit_id)
		hero_button.disabled = not unit.is_alive()
		_apply_party_portrait_style(hero_button, is_active, is_focus)
		var role_id := HeroClassesScript.role_for(hero_id)
		var role_text := tr("ui." + "role." + role_id) if not role_id.is_empty() else ""
		hero_button.tooltip_text = "%s · %s%s\n%s %d/%d" % [hero_name, tr("ui.party_active" if is_active else "ui.party_inactive"), (" · " + role_text) if not role_text.is_empty() else "", tr("ui.party_health"), current_hp, maximum_hp]
		if is_caster:
			hero_button.tooltip_text += " · %s %d/%d" % [tr("ui.party_resource"), current_resource, maximum_resource]
		var name_label: Label = party_name_labels[hero_id]
		name_label.text = hero_name
		name_label.add_theme_color_override("font_color", Color8(255, 230, 160) if is_focus else Color8(239, 225, 199) if is_active else Color8(162, 151, 137))
		var stats: Label = party_stat_labels[hero_id]
		stats.text = "%d/%d" % [current_hp, maximum_hp]
		var health: ProgressBar = party_health_bars[hero_id]
		health.max_value = maximum_hp
		health.value = current_hp
		var resource: ProgressBar = party_resource_bars[hero_id]
		resource.visible = is_caster
		resource.max_value = maxi(maximum_resource, 1)
		resource.value = current_resource
	_refresh_party_toolbar()

func _apply_responsive_layout(viewport_size: Vector2 = Vector2.ZERO) -> void:
	if mission_panel == null:
		return
	var effective_size := viewport_size if viewport_size.x > 0.0 else get_viewport_rect().size
	if effective_size.x <= 0.0 or effective_size.y <= 0.0:
		return
	var display_size := DisplayServer.window_get_size()
	_last_responsive_viewport_size = get_viewport_rect().size
	_last_responsive_window_size = display_size
	var small_display := display_size.x > 0 and display_size.y > 0 and mini(display_size.x, display_size.y) < 700
	var is_phone := OS.has_feature("mobile") or minf(effective_size.x, effective_size.y) < 700.0 or small_display
	var is_landscape := effective_size.x > effective_size.y
	if viewport_size == Vector2.ZERO and is_phone and display_size.x > 0 and display_size.y > 0:
		is_landscape = display_size.x > display_size.y
	_layout_phone = is_phone
	_layout_narrow = effective_size.x < 760.0
	_last_layout_size = effective_size
	var compact_landscape := is_phone and is_landscape
	var portrait_phone := is_phone and not is_landscape
	var portrait_compact := portrait_phone and not portrait_hud_expanded
	var short_desktop := not is_phone and effective_size.y < 800.0
	var compact_landscape_hud := compact_landscape or short_desktop
	# Slim plate margins on phones so the frame does not eat the
	# map; desktop keeps the full carved frame.
	for hud_plate in [party_panel, order_bar, belt_panel, spellbook_panel]:
		_slim_hud_plate(hud_plate, _layout_narrow)
	var panel_width := 314.0 if short_desktop else 355.0 if compact_landscape else minf(550.0, maxf(220.0, effective_size.x - 36.0)) if is_phone else 332.0
	var content_width := panel_width - 36.0 if is_phone or short_desktop else 320.0
	mission_panel.custom_minimum_size.x = panel_width
	portrait_hud_button.visible = portrait_phone and not has_started
	portrait_hud_button.custom_minimum_size = Vector2(44, 44) if portrait_phone else Vector2(54, 50)
	private_map_button.visible = private_original_world != null and private_original_world.map_count() > 1 and not portrait_compact and not compact_landscape_hud
	# Keep portrait HUD within the viewport: the mission title/status already carry the key context.
	subtitle_label.visible = not compact_landscape and not portrait_phone and not short_desktop
	help_label.visible = not compact_landscape_hud and not portrait_compact
	event_log_label.visible = not compact_landscape_hud and not portrait_phone
	help_label.custom_minimum_size.x = content_width
	selected_label.custom_minimum_size.x = content_width if is_phone else 0.0
	selected_label.custom_minimum_size.y = 22.0 if portrait_compact else 0.0
	selected_label.autowrap_mode = TextServer.AUTOWRAP_OFF if portrait_compact else TextServer.AUTOWRAP_WORD_SMART if is_phone else TextServer.AUTOWRAP_OFF
	status_label.custom_minimum_size = Vector2(content_width, 26.0 if portrait_compact else 28.0 if compact_landscape_hud else 30.0 if portrait_phone else 40.0 if is_phone else 34.0)
	status_label.autowrap_mode = TextServer.AUTOWRAP_OFF if portrait_compact or short_desktop else TextServer.AUTOWRAP_WORD_SMART
	status_label.clip_text = portrait_compact or short_desktop
	event_log_label.custom_minimum_size.x = content_width
	quest_title_label.clip_text = portrait_phone
	quest_title_label.add_theme_font_size_override("font_size", 17 if portrait_phone else 18 if compact_landscape_hud else 20 if is_phone else 22)
	portrait_hud_button.add_theme_font_size_override("font_size", 20 if portrait_phone else 18)
	_refresh_portrait_hud_button()
	subtitle_label.add_theme_font_size_override("font_size", 17 if is_phone else 16)
	private_map_button.custom_minimum_size.y = 42 if compact_landscape_hud else 48 if is_phone else 42
	private_map_button.add_theme_font_size_override("font_size", 16 if compact_landscape_hud else 17 if is_phone else 15)
	mission_select_row.visible = not portrait_compact
	mission_panel.visible = not has_started and not _briefing_open
	party_panel.visible = not _briefing_open
	party_row.visible = true
	# Compact party strip on phones: smaller portraits, no heading
	# or HP numbers (bars + tooltips carry it), slim toolbar.
	party_heading.visible = not _layout_narrow
	if party_select_all_button != null:
		party_select_all_button.custom_minimum_size = Vector2(48, 44) if _layout_narrow else Vector2(56, 44)
	if party_inspect_button != null:
		party_inspect_button.custom_minimum_size = Vector2(64, 44) if _layout_narrow else Vector2(88, 44)
		party_inspect_button.add_theme_font_size_override("font_size", 12 if _layout_narrow else 13)
	for hero_id_value in party_buttons.keys():
		var party_button := party_buttons[hero_id_value] as Button
		party_button.custom_minimum_size = Vector2(50, 50) if _layout_narrow else Vector2(62, 62)
		var card := party_button.get_parent() as Control
		if card != null:
			card.custom_minimum_size.x = 54.0 if _layout_narrow else 66.0
		var party_name := party_name_labels.get(hero_id_value) as Label
		if party_name != null:
			party_name.add_theme_font_size_override("font_size", 11 if _layout_narrow else 12)
		var party_stats := party_stat_labels.get(hero_id_value) as Label
		if party_stats != null:
			party_stats.visible = not _layout_narrow
		var party_health := party_health_bars.get(hero_id_value) as ProgressBar
		if party_health != null:
			party_health.custom_minimum_size.y = 5.0 if _layout_narrow else 7.0
		var party_resource := party_resource_bars.get(hero_id_value) as ProgressBar
		if party_resource != null:
			party_resource.custom_minimum_size.y = 5.0 if _layout_narrow else 7.0
	mission_selector.custom_minimum_size.y = 44 if portrait_phone else 48
	mission_selector.add_theme_font_size_override("font_size", 17 if is_phone else 14 if short_desktop else 15)
	mission_select_label.add_theme_font_size_override("font_size", 15 if is_phone else 13 if short_desktop else 14)
	help_label.add_theme_font_size_override("font_size", 15 if portrait_phone else 17 if compact_landscape or is_phone else 15)
	selected_label.add_theme_font_size_override("font_size", 15 if portrait_compact else 17 if compact_landscape_hud or portrait_phone else 20 if is_phone else 17)
	var mobile_action_height := 44.0 if portrait_compact or compact_landscape_hud else 48.0 if portrait_phone else 64.0 if is_phone else 54.0
	start_pause_button.custom_minimum_size.y = 46 if portrait_compact else 44 if short_desktop else 48 if compact_landscape else 52 if portrait_phone else 64 if is_phone else 56
	start_pause_button.add_theme_font_size_override("font_size", 16 if portrait_compact or compact_landscape_hud else 20 if is_phone else 19)
	spark_button.custom_minimum_size.y = mobile_action_height
	spark_button.add_theme_font_size_override("font_size", 16 if short_desktop else 18 if compact_landscape else 19 if is_phone else 17)
	talk_button.custom_minimum_size.y = mobile_action_height
	talk_button.add_theme_font_size_override("font_size", 16 if short_desktop else 18 if compact_landscape else 19 if is_phone else 17)
	focus_button.custom_minimum_size.y = mobile_action_height
	focus_button.add_theme_font_size_override("font_size", 15 if portrait_compact else 16 if short_desktop else 18 if compact_landscape else 19 if is_phone else 17)
	save_button.custom_minimum_size.y = 48 if compact_landscape or portrait_phone else 60 if is_phone else 50
	save_button.add_theme_font_size_override("font_size", 17 if compact_landscape else 18 if is_phone else 16)
	load_button.custom_minimum_size.y = 48 if compact_landscape or portrait_phone else 60 if is_phone else 50
	load_button.add_theme_font_size_override("font_size", 17 if compact_landscape else 18 if is_phone else 16)
	frost_button.custom_minimum_size.y = mobile_action_height
	frost_button.add_theme_font_size_override("font_size", 15 if portrait_compact else 16 if short_desktop else 18 if compact_landscape else 19 if is_phone else 17)
	health_bar.custom_minimum_size.y = 10 if portrait_compact or short_desktop else 12
	start_pause_button.visible = not has_started
	# Pre-start on a portrait phone: one compact line (title +
	# status) and Start. Spark/Talk/Hero/Frost Nova and the
	# selected-unit block wait behind the "+" expand toggle; after
	# Start the combat row/belt/orders take over anyway.
	main_action_row.visible = not has_started and not portrait_compact
	ability_row.visible = not has_started and not portrait_compact
	selected_label.visible = not portrait_compact
	health_bar.visible = not portrait_compact
	save_row.visible = not has_started and not compact_landscape_hud and not portrait_compact
	status_label.add_theme_font_size_override("font_size", 13 if portrait_compact else 14 if short_desktop else 17 if compact_landscape else 18 if is_phone else 15)
	event_log_label.add_theme_font_size_override("font_size", 14 if is_phone else 12)
	menu_content.add_theme_constant_override("separation", 3 if portrait_phone or short_desktop else 4 if compact_landscape else 5)
	mission_panel.reset_size()
	party_panel.reset_size()
	party_panel.size = party_panel.get_combined_minimum_size()
	party_panel.position = Vector2(12.0, 12.0)
	if portrait_phone:
		mission_panel.position = Vector2(18.0, maxf(8.0, effective_size.y - mission_panel.get_combined_minimum_size().y - 8.0))
	elif effective_size.x >= party_panel.size.x + panel_width + 48.0:
		mission_panel.position = Vector2(party_panel.position.x + party_panel.size.x + 10.0, 18.0)
	else:
		mission_panel.position = Vector2(18.0, party_panel.position.y + party_panel.size.y + 8.0)
	private_classic_ui.layout(effective_size, is_phone)
	# Order/belt first so the combat row can stack above them.
	# Layout deliberately never touches the camera or mission_view:
	# zoom/position belong to the player (pinch/pan/center/overview
	# only), in portrait and landscape alike.
	# Before the mission starts, a never-adjusted camera still
	# follows the device default (the window may only learn it is a
	# phone after boot, e.g. web canvas sizing). Once the player
	# zooms explicitly or the mission starts, layout never touches
	# the camera again.
	if not has_started and not settings_camera_zoom_user_set and camera != null:
		var desired_zoom := _default_camera_zoom(effective_size)
		if not is_equal_approx(camera.zoom.x, desired_zoom):
			camera.zoom = Vector2(desired_zoom, desired_zoom)
			camera.position = _party_camera_position()
			_clamp_camera()
	_layout_hud_extras(effective_size)
	_refresh_spellbook()
	_layout_spellbook(effective_size)
	_layout_menu_button(effective_size)

## Combat row sits above the potion belt/orders; on narrow
## screens the minimap is top-right, so the bottom stack is just
## orders + belt + row and folds to a slim bar on collapse.
func _layout_spellbook(effective_size: Vector2) -> void:
	if spellbook_panel == null:
		return
	var narrow := effective_size.x < 760.0
	# Compact side buttons on phones; the row itself is one slim
	# strip above the belt (or docked to the bottom when folded).
	var side_height := 62.0 if narrow else 74.0
	if book_button != null:
		book_button.custom_minimum_size = Vector2(60.0 if narrow else 60.0, side_height)
	if combat_collapse_button != null:
		combat_collapse_button.custom_minimum_size = Vector2(56.0 if narrow else 56.0, side_height)
	if combat_pause_button != null:
		combat_pause_button.custom_minimum_size = Vector2(60.0 if narrow else 56.0, side_height)
	if spellbook_cancel_button != null:
		spellbook_cancel_button.custom_minimum_size = Vector2(62.0 if narrow else 62.0, side_height)
	for side_button in [book_button, combat_collapse_button, combat_pause_button, spellbook_cancel_button]:
		if side_button != null:
			side_button.add_theme_font_size_override("font_size", 12 if narrow else 13)
	# The scroll area must claim the abilities' width (a
	# ScrollContainer reports ~0 minimum on its own), capped so
	# the side buttons always stay on screen. On narrow screens
	# the minimap is top-right, so the row may use the full width.
	var right_limit0 := effective_size.x - 12.0
	if not narrow and minimap != null and minimap.visible:
		right_limit0 = minimap.position.x - 12.0
	var side_width := (60.0 + 56.0 + 28.0) if narrow else (60.0 + 56.0 + 28.0)
	if combat_row_collapsed:
		side_width += 66.0 if narrow else 62.0
	if spellbook_cancel_button != null and spellbook_cancel_button.visible:
		side_width += 68.0 if narrow else 68.0
	if book_button != null and not book_button.visible:
		side_width -= 66.0 if narrow else 66.0
	var grid_width := spellbook_grid.get_combined_minimum_size().x if spellbook_grid != null else 0.0
	spellbook_scroll.custom_minimum_size.x = 0.0 if combat_row_collapsed else clampf(
		grid_width, 0.0, maxf(60.0, right_limit0 - 12.0 - side_width))
	spellbook_panel.reset_size()
	var content_size := spellbook_panel.get_combined_minimum_size()
	# Stack above the belt/orders; folded (or pre-start) the slim
	# row docks straight to the bottom edge.
	var belt_top := effective_size.y - 4.0
	if belt_panel != null and belt_panel.visible:
		belt_top = belt_panel.position.y
	elif order_bar != null and order_bar.visible:
		belt_top = order_bar.position.y
	var right_limit := effective_size.x - 12.0
	if not narrow and minimap != null and minimap.visible:
		right_limit = minimap.position.x - 12.0
	var available_width := maxf(150.0, right_limit - 12.0)
	var width := minf(content_size.x, available_width)
	if combat_row_collapsed:
		width = minf(content_size.x, available_width)
	spellbook_panel.size = Vector2(width, content_size.y)
	spellbook_panel.position = Vector2(12.0, belt_top - content_size.y - 8.0)
	if spellbook_overlay != null and spellbook_overlay.is_open():
		spellbook_overlay.layout_book(effective_size)

func _layout_menu_button(effective_size: Vector2) -> void:
	if menu_button == null or party_panel == null:
		return
	menu_button.size = Vector2(48, 48)
	# Top-right corner; the combat row lives at the bottom now.
	var x := maxf(8.0, effective_size.x - menu_button.size.x - 12.0)
	var y := 12.0
	if x < party_panel.position.x + party_panel.size.x + 8.0:
		y = party_panel.position.y + party_panel.size.y + 8.0
	menu_button.position = Vector2(x, y)

func _battlefield_world_bounds() -> Rect2:
	if mission_state == null:
		return Rect2()
	if private_original_world != null and private_original_world.is_available():
		var map_texture: Texture2D = private_original_world.get_world_texture()
		if map_texture != null:
			return Rect2(Vector2.ZERO, map_texture.get_size())
	return GridMathScript.map_bounds(mission_state.width, mission_state.height)

func _toggle_locale() -> void:
	var current := TranslationServer.get_locale().substr(0, 2)
	var next_locale := "ru" if current == "en" else "en"
	TranslationServer.set_locale(next_locale)
	_save_user_settings()
	_refresh_localized_ui()
	_refresh_setting_labels()
	_belt_signature = ""
	_refresh_potion_belt()

func _set_simulation_speed(value: float) -> void:
	settings_simulation_speed = clampf(value, SIMULATION_SPEED_MIN, SIMULATION_SPEED_MAX)
	if private_classic_ui != null:
		private_classic_ui.set_simulation_speed(settings_simulation_speed)
	_save_user_settings()

func _toggle_portrait_hud() -> void:
	portrait_hud_expanded = not portrait_hud_expanded
	_refresh_portrait_hud_button()
	_apply_responsive_layout(get_viewport_rect().size)

func _refresh_portrait_hud_button() -> void:
	if portrait_hud_button == null:
		return
	portrait_hud_button.text = "−" if portrait_hud_expanded else "+"
	portrait_hud_button.tooltip_text = tr("ui.hud_collapse") if portrait_hud_expanded else tr("ui.hud_expand")

func _load_user_settings() -> void:
	var settings: Dictionary = SettingsServiceScript.load_settings(USER_SETTINGS_PATH)
	TranslationServer.set_locale(str(settings.locale))
	settings_camera_zoom = clampf(float(settings.camera_zoom), CAMERA_ZOOM_MIN, CAMERA_ZOOM_MAX)
	settings_camera_zoom_user_set = bool(settings.get("camera_zoom_user_set", false))
	settings_simulation_speed = clampf(float(settings.simulation_speed), SIMULATION_SPEED_MIN, SIMULATION_SPEED_MAX)
	settings_difficulty = str(settings.difficulty)
	settings_autocast_mode = str(settings.autocast_mode)
	settings_ui_scale = float(settings.ui_scale)
	settings_high_contrast = bool(settings.high_contrast)
	settings_reduce_flashes = bool(settings.reduce_flashes)
	settings_reduce_motion = bool(settings.get("reduce_motion", false))
	UiMotionScript.set_reduce_motion(settings_reduce_motion)
	settings_save_slot = int(settings.save_slot)
	settings_sound = bool(settings.get("sound", true))
	settings_hero_build = str(settings.get("hero_build", "balanced"))
	settings_voice_gender = str(settings.get("voice_gender", "auto"))
	settings_dialogue_mode = str(settings.get("dialogue_mode", "auto"))
	get_tree().root.content_scale_factor = settings_ui_scale

func _save_user_settings() -> void:
	var settings := {
		"locale": TranslationServer.get_locale().substr(0, 2),
		"camera_zoom": settings_camera_zoom,
		"camera_zoom_user_set": settings_camera_zoom_user_set,
		"simulation_speed": settings_simulation_speed,
		"difficulty": settings_difficulty,
		"autocast_mode": settings_autocast_mode,
		"ui_scale": settings_ui_scale,
		"high_contrast": settings_high_contrast,
		"reduce_flashes": settings_reduce_flashes,
		"reduce_motion": settings_reduce_motion,
		"save_slot": settings_save_slot,
		"sound": settings_sound,
		"hero_build": settings_hero_build,
		"voice_gender": settings_voice_gender,
		"dialogue_mode": settings_dialogue_mode,
	}
	if not SettingsServiceScript.save_settings(USER_SETTINGS_PATH, settings):
		push_warning("Local settings could not be saved.")

func _open_gameplay_page(page_name: String) -> void:
	if private_classic_ui == null or page_name not in ["trade", "equipment", "settings", "town"]:
		return
	if not private_classic_ui.is_menu_open():
		_toggle_menu()
	_set_town_hub_active(page_name == "town")
	private_classic_ui.current_town_id = current_town_id
	private_classic_ui.refresh_gameplay_windows(mission_state, mission_view, int(mission_state.campaign.gold), _live_camera_zoom())
	_refresh_setting_labels()
	private_classic_ui.show_page(page_name)
	private_classic_ui.layout(get_viewport_rect().size, private_classic_ui.is_phone_layout)

func _set_town_hub_active(active: bool) -> void:
	if town_hub_active == active:
		return
	town_hub_active = active
	if active:
		town_hub_saved_visibility.clear()
		for item in [mission_view, mission_panel, party_panel, spellbook_panel, spellbook_overlay, menu_button, minimap, order_bar, objective_panel, dialogue_panel, belt_panel]:
			if item is CanvasItem:
				town_hub_saved_visibility.append({"item": item, "visible": item.visible})
				item.visible = false
		return
	for saved_state in town_hub_saved_visibility:
		var item: Variant = saved_state.get("item")
		if item is CanvasItem and is_instance_valid(item):
			item.visible = bool(saved_state.get("visible", true))
	town_hub_saved_visibility.clear()

func _refresh_gameplay_windows() -> void:
	if private_classic_ui != null:
		private_classic_ui.current_town_id = current_town_id
	if private_classic_ui != null and mission_state != null:
		private_classic_ui.refresh_gameplay_windows(mission_state, mission_view, int(mission_state.campaign.gold), _live_camera_zoom())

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

func _buy_and_equip_shop_item(owner_id: String, item_def_id: String) -> void:
	var result: Dictionary = trade_system.buy_and_equip(owner_id, item_def_id)
	if not bool(result.get("ok", false)):
		var failure_key := "ui.not_enough_gold" if str(result.get("reason", "")) == "not_enough_gold" else "ui.shop_unavailable"
		_on_feedback_changed(failure_key, [])
		return
	_refresh_gameplay_windows()
	var definition = mission_state.item_defs_by_id.get(item_def_id)
	var item_name := tr(str(definition.name_key)) if definition != null else item_def_id
	_on_feedback_changed("ui.purchase_equip_complete", [item_name, int(result.price)])
	_on_selection_changed(owner_id)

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

func _enchant_item(owner_id: String, instance_id: String) -> void:
	forge_system.configure(mission_state.inventory, mission_state.campaign)
	var result: Dictionary = forge_system.enchant_item(owner_id, instance_id, int(Time.get_ticks_msec() % 100000))
	if not bool(result.get("ok", false)):
		_on_feedback_changed("ui.not_enough_gold" if str(result.get("reason", "")) == "not_enough_gold" else "ui.forge_enchant_failed", [])
		return
	mission_state.apply_teach_spells(owner_id)
	_refresh_gameplay_windows()
	_on_feedback_changed("ui.forge_enchanted", [str(result.effect.get("kind", "")), int(result.cost)])

func _equip_inventory_item(owner_id: String, instance_id: String) -> void:
	var instance_record := _inventory_item_record(owner_id, instance_id)
	if not mission_state.inventory.equip(owner_id, instance_id):
		_on_feedback_changed("ui.shop_unavailable", [])
		return
	mission_state.apply_teach_spells(owner_id)
	_refresh_gameplay_windows()
	var definition = mission_state.item_defs_by_id.get(str(instance_record.get("item_def_id", "")))
	var item_name := tr(str(definition.name_key)) if definition != null else str(instance_record.get("item_def_id", ""))
	_on_feedback_changed("ui.equip_complete", [item_name])
	_on_selection_changed(owner_id)

func _use_inventory_item(owner_id: String, instance_id: String) -> void:
	var instance_record := _inventory_item_record(owner_id, instance_id)
	var result: Dictionary = mission_state.use_consumable(owner_id, instance_id)
	if not bool(result.get("ok", false)):
		if str(result.get("reason", "")) == "scroll_needs_target" and mission_view != null:
			mission_view.select_unit(owner_id)
			mission_view.arm_scroll(owner_id, instance_id, str(result.scroll_spell), float(result.scroll_power))
			_on_feedback_changed("ui.scroll_target_hint", [mission_view.localized_ability_name(str(result.scroll_spell))])
			return
		if str(result.get("reason", "")) == "mana_potion_non_caster":
			_on_feedback_changed("ui.belt.mana_non_caster", [])
		else:
			_on_feedback_changed("ui.item_use_failed", [])
		return
	var definition = mission_state.item_defs_by_id.get(str(instance_record.get("item_def_id", "")))
	var item_name := tr(str(definition.name_key)) if definition != null else instance_id
	_refresh_gameplay_windows()
	_on_feedback_changed("ui.item_used", [item_name, int(result.get("healed", 0)) + int(result.get("mana_restored", 0))])
	_on_selection_changed(owner_id)

func _refresh_setting_labels() -> void:
	if private_classic_ui == null:
		return
	private_classic_ui.set_setting_label("difficulty", tr("ui.settings.difficulty") % tr("ui." + "difficulty." + settings_difficulty))
	private_classic_ui.set_setting_label("autocast", tr("ui.settings.autocast") % settings_autocast_mode)
	private_classic_ui.set_setting_label("ui_scale", tr("ui.settings.ui_scale") % String.num(settings_ui_scale, 2))
	private_classic_ui.set_setting_label("high_contrast", tr("ui.settings.high_contrast") % tr("ui.on" if settings_high_contrast else "ui.off"))
	private_classic_ui.set_setting_label("reduce_flashes", tr("ui.settings.reduce_flashes") % tr("ui.on" if settings_reduce_flashes else "ui.off"))
	private_classic_ui.set_setting_label("reduce_motion", tr("ui.settings.reduce_motion") % tr("ui.on" if settings_reduce_motion else "ui.off"))
	private_classic_ui.set_setting_label("save_slot", tr("ui.settings.save_slot") % settings_save_slot)
	private_classic_ui.set_setting_label("sound", tr("ui.settings.sound") % tr("ui.on" if settings_sound else "ui.off"))
	private_classic_ui.set_setting_label("hero_build", tr("ui.settings.hero_build") % tr("ui." + "build." + settings_hero_build))
	private_classic_ui.set_setting_label("voice_gender", tr("ui.settings.voice_gender") % tr("ui." + "voice_gender." + settings_voice_gender))
	private_classic_ui.set_setting_label("dialogue_mode", tr("ui.settings.dialogue_mode") % tr("ui." + "dialogue_mode." + settings_dialogue_mode))
	_refresh_voice_diagnostic()
	var slot_state := tr("ui.settings.slot_saved") if SaveServiceScript.slot_exists(selected_mission_id, settings_save_slot) else tr("ui.settings.slot_empty")
	private_classic_ui.set_setting_label("save_slot", tr("ui.settings.save_slot") % settings_save_slot + " (" + slot_state + ")")

## Settings voice diagnostic: chosen male/female voice names for
## the UI language, a download hint when no male voice exists,
## and preview buttons for the heroes present in the party.
func _refresh_voice_diagnostic() -> void:
	if private_classic_ui == null or audio_director == null:
		return
	var diag: Dictionary = audio_director.voice_diagnostic()
	var male_name := str(diag.get("male", {}).get("name", ""))
	var female_name := str(diag.get("female", {}).get("name", ""))
	var diag_text := tr("ui.settings.voice_diag") % [male_name if not male_name.is_empty() else "—", female_name if not female_name.is_empty() else "—"]
	var hint := ""
	if not bool(diag.get("has_any", false)):
		hint = tr("ui.settings.voice_none_hint")
	elif not bool(diag.get("has_male", false)):
		hint = tr("ui.settings.voice_no_male_hint")
	var preview_labels := {}
	if mission_state != null:
		for hero_id_value in mission_state.party_ids:
			var hero_id := str(hero_id_value)
			if hero_id in ["hero_lyra", "hero_bram", "hero_nyx", "hero_sella", "hero_mira"]:
				preview_labels[hero_id] = "▶ " + _localized_unit_name(hero_id)
	private_classic_ui.set_voice_diagnostic(diag_text, hint, tr("ui.settings.voice_preview"), preview_labels)

func _preview_hero_voice(hero_id: String) -> void:
	if audio_director == null:
		return
	var short_name := hero_id.trim_prefix("hero_")
	audio_director.preview_voice(hero_id, tr("ui." + "voice.preview." + short_name))

func _cycle_setting(setting_id: String) -> void:
	match setting_id:
		"difficulty":
			settings_difficulty = SettingsServiceScript.cycle(settings_difficulty, ["easy", "normal", "hard"])
		"autocast":
			settings_autocast_mode = SettingsServiceScript.cycle(settings_autocast_mode, ["off", "min", "avg", "max"])
			if simulation != null:
				simulation.autocast_mode = settings_autocast_mode
		"ui_scale":
			settings_ui_scale = 1.25 if settings_ui_scale < 1.1 else 1.5 if settings_ui_scale < 1.35 else 0.9 if settings_ui_scale > 1.4 else 1.0
			get_tree().root.content_scale_factor = settings_ui_scale
		"high_contrast":
			settings_high_contrast = not settings_high_contrast
			if mission_view != null:
				mission_view.high_contrast = settings_high_contrast
		"reduce_flashes":
			settings_reduce_flashes = not settings_reduce_flashes
			if mission_view != null:
				mission_view.reduce_flashes = settings_reduce_flashes
		"reduce_motion":
			settings_reduce_motion = not settings_reduce_motion
			UiMotionScript.set_reduce_motion(settings_reduce_motion)
		"save_slot":
			settings_save_slot = settings_save_slot % 3 + 1
		"hero_build":
			settings_hero_build = SettingsServiceScript.cycle(settings_hero_build, ["balanced", "warrior", "mage", "scout"])
		"sound":
			settings_sound = not settings_sound
			if audio_director != null:
				audio_director.set_enabled(settings_sound)
		"voice_gender":
			settings_voice_gender = SettingsServiceScript.cycle(settings_voice_gender, ["auto", "male", "female"])
			if audio_director != null:
				audio_director.voice_gender_setting = settings_voice_gender
		"dialogue_mode":
			settings_dialogue_mode = SettingsServiceScript.cycle(settings_dialogue_mode, ["auto", "always_pause", "never_pause"])
	_save_user_settings()
	_refresh_setting_labels()
	_refresh_order_bar()

## Chargen-lite: lead hero build chosen in settings, applied fresh on
## every mission load from fixture base stats (no stacking).
func _apply_hero_build() -> void:
	var hero = mission_state.units_by_id.get("hero_lyra")
	if hero == null:
		return
	match settings_hero_build:
		"warrior":
			hero.max_hp += 30
			hero.hp += 30
			hero.damage += 3
		"mage":
			hero.max_hp = maxi(20, hero.max_hp - 10)
			hero.hp = mini(hero.hp, hero.max_hp)
			hero.max_resource_points += 40
			hero.resource_points += 40
			for spell_id in ["fireball", "frost_nova"]:
				if not hero.ability_ids.has(spell_id):
					hero.ability_ids.append(spell_id)
		"scout":
			hero.range_cells += 1
			hero.damage += 2

func _town_service(service_id: String) -> void:
	var result: Dictionary
	match service_id:
		"heal_party":
			result = TownSystemScript.heal_party(mission_state)
		"learn_spell":
			result = _learn_next_spell()
		"storage":
			result = _storage_toggle()
		"train_body", "train_reaction", "train_mind", "train_spirit":
			result = TownSystemScript.train_attribute(mission_state, _first_party_hero_id(), service_id.trim_prefix("train_"), _current_chapter())
		"contract":
			result = _contract_toggle()
		"inn_quest":
			result = _inn_quest_toggle()
		_:
			result = TownSystemScript.repair_all(mission_state)
	if not bool(result.get("ok", false)):
		_on_feedback_changed("ui.not_enough_gold" if str(result.get("reason", "")) == "not_enough_gold" else "ui.town.service_failed", [])
		return
	_refresh_gameplay_windows()
	_on_feedback_changed("ui.town.service_done", [int(result.get("cost", 0))])

func _first_party_hero_id() -> String:
	for hero_id_value in mission_state.party_ids:
		return str(hero_id_value)
	return ""

func _current_chapter() -> int:
	for index in range(MISSION_CATALOG.size()):
		if str(MISSION_CATALOG[index].id) == selected_mission_id:
			return index + 1
	return 1

## Contract board: claim a ready contract, else accept the first
## available one for this chapter (baseline freezes at acceptance).
func _contract_toggle() -> Dictionary:
	for row in PackageAScript.CONTRACTS:
		if TownSystemScript.contract_state(mission_state.campaign, str(row.id)) == "ready":
			return TownSystemScript.claim_contract(mission_state.campaign, str(row.id))
	for row in PackageAScript.CONTRACTS:
		if int(row.chapter) <= _current_chapter() and TownSystemScript.contract_state(mission_state.campaign, str(row.id)) == "available":
			var accepted := TownSystemScript.accept_contract(mission_state.campaign, str(row.id))
			accepted["cost"] = 0
			return accepted
	return {"ok": false, "reason": "no_contract"}

## Inn board (package E): turn in a ready quest for gold, else
## accept the first offer on today's deterministic board.
func _inn_quest_toggle() -> Dictionary:
	for record_value in mission_state.campaign.inn_quests:
		if TownSystemScript.inn_quest_ready(mission_state.campaign, record_value):
			var turned := TownSystemScript.turn_in_inn_quest(mission_state, str(record_value.get("id", "")), "gold", _first_party_hero_id())
			turned["cost"] = 0
			return turned
	for offer in TownSystemScript.inn_board(mission_state.campaign, current_town_id, _current_chapter()):
		var accepted := TownSystemScript.accept_inn_quest(mission_state.campaign, current_town_id, _current_chapter(), str(offer.id))
		if bool(accepted.get("ok", false)):
			accepted["cost"] = 0
			return accepted
	return {"ok": false, "reason": "no_inn_quest"}

## Magic school button: teach the first hero the first catalog spell
## they do not know yet (deterministic order).
func _learn_next_spell() -> Dictionary:
	var catalog_order := ["ember_dart", "frost_shard", "spark", "rock_throw", "mend", "shadow_bolt", "fireball", "frost_nova", "lightning", "blessing", "drain_life", "flame_wave", "ice_lance", "chain_spark", "quake", "renewal", "wither", "immolate", "blizzard", "thunderclap", "stoneskin", "sanctuary", "void_nova", "stone_curse", "mage_fire_arrow", "ice_missile", "stone_missile", "curse", "wall_of_earth", "animate_dead", "prismatic_spray"]
	for hero_id_value in mission_state.party_ids:
		var hero = mission_state.units_by_id.get(str(hero_id_value))
		if hero == null or hero.kind != "hero" or not HeroClassesScript.is_caster(hero):
			continue
		for spell_id in catalog_order:
			if not hero.ability_ids.has(spell_id):
				return TownSystemScript.learn_spell(mission_state, hero.id, spell_id)
	return {"ok": false, "reason": "all_known"}

## Storage button: withdraw the first stored item to the first hero,
## or deposit their first unequipped item when storage is empty.
func _storage_toggle() -> Dictionary:
	var hero_id := ""
	for hero_id_value in mission_state.party_ids:
		hero_id = str(hero_id_value)
		break
	if hero_id.is_empty():
		return {"ok": false, "reason": "no_hero"}
	if not mission_state.campaign.storage_items.is_empty():
		var record: Dictionary = mission_state.campaign.storage_items[0]
		return TownSystemScript.storage_withdraw(mission_state, hero_id, str(record.get("id", "")))
	var snapshot: Dictionary = mission_state.inventory.snapshot(hero_id)
	var equipped_ids: Array = snapshot.get("equipped", {}).values()
	for item_value in snapshot.get("items", []):
		if not equipped_ids.has(str(item_value.get("id", ""))):
			return TownSystemScript.storage_deposit(mission_state, hero_id, str(item_value.get("id", "")))
	return {"ok": false, "reason": "nothing_to_store"}

func _hire_mercenary(merc_id: String) -> void:
	var result: Dictionary = TownSystemScript.hire_mercenary(mission_state.campaign, merc_id)
	if bool(result.get("ok", false)):
		TownSystemScript.spawn_mercenaries(mission_state)
	if not bool(result.get("ok", false)):
		_on_feedback_changed("ui.not_enough_gold" if str(result.get("reason", "")) == "not_enough_gold" else "ui.town.service_failed", [])
		return
	_refresh_gameplay_windows()
	_on_feedback_changed("ui.town.service_done", [int(result.get("wage", 0))])

## Town quest giver button: accept when available, turn in when ready.
func _town_quest(giver_id: String) -> void:
	var state_name := TownSystemScript.town_quest_state(mission_state.campaign, giver_id)
	var result: Dictionary
	if state_name == "available":
		result = TownSystemScript.accept_town_quest(mission_state.campaign, giver_id)
		if bool(result.get("ok", false)):
			_refresh_gameplay_windows()
			_on_feedback_changed("ui.town.quest_accepted", [])
			return
	elif state_name == "ready":
		result = TownSystemScript.turn_in_town_quest(mission_state.campaign, giver_id)
		if bool(result.get("ok", false)):
			_refresh_gameplay_windows()
			_on_feedback_changed("ui.town.quest_reward", [int(result.get("reward_gold", 0))])
			return
	_on_feedback_changed("ui.town.quest_not_ready", [])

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

func _upgrade_armor(owner_id: String, instance_id: String) -> void:
	var result: Dictionary = forge_system.upgrade_armor(owner_id, instance_id)
	if not bool(result.get("ok", false)):
		var failure_key := "ui.not_enough_gold" if str(result.get("reason", "")) == "not_enough_gold" else "ui.forge_maxed" if str(result.get("reason", "")) == "max_level" else "ui.forge_unavailable"
		_on_feedback_changed(failure_key, [])
		return
	_refresh_gameplay_windows()
	var definition = mission_state.item_defs_by_id.get(str(result.get("item_def_id", "")))
	var item_name := tr(str(definition.name_key)) if definition != null else str(result.get("item_def_id", ""))
	_on_feedback_changed("ui.forge_success", [item_name, int(result.get("upgrade_level", 0)), int(result.get("cost", 0))])
	_on_selection_changed(owner_id)

func _inventory_item_record(owner_id: String, instance_id: String) -> Dictionary:
	for item_value in mission_state.inventory.snapshot(owner_id).get("items", []):
		if str(item_value.get("id", "")) == instance_id:
			return item_value
	return {}

## Explicit zoom from the settings slider: becomes the saved
## preference and applies immediately around the current center.
func _set_camera_zoom(value: float) -> void:
	if not is_finite(value):
		return
	settings_camera_zoom = clampf(value, CAMERA_ZOOM_MIN, CAMERA_ZOOM_MAX)
	settings_camera_zoom_user_set = true
	if camera != null:
		camera.zoom = Vector2(settings_camera_zoom, settings_camera_zoom)
		_clamp_camera()
	_save_user_settings()

## Settings "Reset zoom": back to the device default, centered on
## the party, and future openings use the default again.
func _reset_camera_zoom_setting() -> void:
	settings_camera_zoom = _default_camera_zoom()
	settings_camera_zoom_user_set = false
	if camera != null:
		camera.zoom = Vector2(settings_camera_zoom, settings_camera_zoom)
		camera.position = _party_camera_position()
		_clamp_camera()
	_save_user_settings()
	_refresh_gameplay_windows()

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


func _is_imported_mission(mission_id: String) -> bool:
	for entry in imported_catalog_entries:
		if str(entry.get("id", "")) == mission_id:
			return true
	return false

func _scan_imported_catalog() -> void:
	imported_catalog_entries.clear()
	# Extract registry/slot sprites + data.bin stats from the player's
	# own user://import files (never from the repository tree).
	if DirAccess.open("user://import") != null:
		local_import_summary = RomFormatsScript.extract_local_imports("user://import", "user://sprites")
		for diagnostic in local_import_summary.get("diagnostics", []):
			push_warning("Local import: %s" % str(diagnostic))
	var used_ids: Dictionary = {}
	for map_info in AlmImporterScript.scan_local_maps("user://maps"):
		if not bool(map_info.get("ok", false)):
			push_warning("Local map %s skipped: %s" % [str(map_info.file_name), str(map_info.error)])
			continue
		var stem := str(map_info.file_name).get_basename().to_lower()
		var sanitized := ""
		for i in range(stem.length()):
			var ch := stem[i]
			sanitized += ch if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") else "_"
		var mission_id := "imported_" + sanitized
		var suffix := 2
		while used_ids.has(mission_id):
			mission_id = "imported_%s_%d" % [sanitized, suffix]
			suffix += 1
		used_ids[mission_id] = true
		imported_catalog_entries.append({
			"id": mission_id,
			"imported_path": str(map_info.path),
			"file_name": str(map_info.file_name),
			"title": str(map_info.file_name),
		})

func _load_mission_entry(entry: Dictionary) -> Dictionary:
	if entry.is_empty():
		return {"ok": false, "errors": ["Unknown mission."]}
	var imported_path := str(entry.get("imported_path", ""))
	if imported_path.is_empty():
		return MissionLoaderScript.load_fixture(str(entry.get("path", "")))
	var parsed := AlmImporterScript.parse_bytes(FileAccess.get_file_as_bytes(imported_path))
	if not bool(parsed.get("ok", false)):
		return {"ok": false, "errors": ["Imported map failed to parse: %s %s" % [str(parsed.get("error", "")), str(parsed.get("detail", ""))]]}
	var template_loaded := MissionLoaderScript.load_fixture("res://content/fixtures/mission_15.json")
	if not bool(template_loaded.get("ok", false)):
		return template_loaded
	var party_template: Array = []
	var party_ids: Array = template_loaded.data.get("party", [])
	for unit_value in template_loaded.data.get("units", []):
		if party_ids.has(str(unit_value.get("id", ""))):
			party_template.append(unit_value.duplicate(true))
	var mission_data := AlmImporterScript.to_mission_data(parsed, party_template, {
		"mission_id": str(entry.get("id", "imported_alm")),
		"data_bin_units": local_import_summary.get("data_bin_units", {}),
	})
	if mission_data.is_empty():
		return {"ok": false, "errors": ["Imported map conversion failed."]}
	return MissionLoaderScript.validate(mission_data)

func _mission_catalog_entry(mission_id: String) -> Dictionary:
	for entry_value in MISSION_CATALOG:
		var entry: Dictionary = entry_value
		if str(entry.get("id", "")) == mission_id:
			return entry
	for entry in imported_catalog_entries:
		if str(entry.get("id", "")) == mission_id:
			return entry
	return {}

func _mission_title_for_id(mission_id: String) -> String:
	var entry := _mission_catalog_entry(mission_id)
	var title_key := str(entry.get("title_key", ""))
	if not title_key.is_empty():
		return tr(title_key)
	var title := str(entry.get("title", ""))
	return tr("ui.imported_mission_title") % title if not title.is_empty() else mission_id

func _mission_index_for_id(mission_id: String) -> int:
	for index in range(MISSION_CATALOG.size()):
		if str(MISSION_CATALOG[index].get("id", "")) == mission_id:
			return index
	return -1

func _next_mission_entry(mission_id: String) -> Dictionary:
	var mission_index := _mission_index_for_id(mission_id)
	if mission_index < 0 or mission_index + 1 >= MISSION_CATALOG.size():
		return {}
	var entry: Dictionary = MISSION_CATALOG[mission_index + 1]
	return entry.duplicate(true)

func _prepare_mission_transition(mission_id: String) -> bool:
	if _mission_catalog_entry(mission_id).is_empty():
		return false
	var root_window := get_tree().root
	root_window.set_meta("selected_mission_id", mission_id)
	root_window.set_meta("mission_switch_reset", true)
	root_window.set_meta("mission_switch_label", _mission_title_for_id(mission_id))
	root_window.set_meta("summary_start_fresh", true)
	return true

func _show_mission_summary(result: String) -> void:
	if mission_summary_screen == null:
		return
	var upcoming := {}
	if result == "victory":
		upcoming = _next_mission_entry(selected_mission_id)
	var upcoming_id := str(upcoming.get("id", ""))
	var upcoming_title := _mission_title_for_id(upcoming_id) if not upcoming_id.is_empty() else ""
	mission_summary_screen.show_summary(mission_state, selected_mission_id, _mission_title_for_id(selected_mission_id), result, upcoming_id, upcoming_title)

func _on_mission_summary_action(action: String) -> void:
	if action == "finish":
		_close_mission_summary()
		return
	var target_mission_id := selected_mission_id
	if action == "next":
		var upcoming := _next_mission_entry(selected_mission_id)
		if upcoming.is_empty():
			return
		target_mission_id = str(upcoming.get("id", ""))
	elif action != "retry":
		return
	var transition_payload := CampaignTransitionScript.build_payload(mission_state)
	if not _save_transition_state(target_mission_id, transition_payload):
		return
	if not _prepare_mission_transition(target_mission_id):
		return
	get_tree().root.set_meta("campaign_transition", transition_payload)
	get_tree().reload_current_scene()

func _load_last_active_mission_id() -> String:
	var config := ConfigFile.new()
	if config.load(_active_mission_path()) != OK:
		return ""
	var mission_id := str(config.get_value("campaign", "active_mission_id", ""))
	return mission_id if not _mission_catalog_entry(mission_id).is_empty() else ""

func _persist_last_active_mission_id(mission_id: String) -> bool:
	if _mission_catalog_entry(mission_id).is_empty():
		return false
	var config := ConfigFile.new()
	config.set_value("campaign", "active_mission_id", mission_id)
	return config.save(_active_mission_path()) == OK

func _active_mission_path() -> String:
	var override_path := str(get_tree().root.get_meta("active_mission_path_override", ""))
	return override_path if not override_path.is_empty() else ACTIVE_MISSION_PATH

func _save_transition_state(target_mission_id: String, transition_payload: Dictionary) -> bool:
	var entry := _mission_catalog_entry(target_mission_id)
	var loaded := _load_mission_entry(entry)
	if not bool(loaded.get("ok", false)):
		_on_feedback_changed("ui.save_failed", ["; ".join(loaded.get("errors", []))])
		return false
	var target_state = MissionStateScript.new()
	var configure_errors: Array[String] = target_state.configure(loaded.data)
	if not configure_errors.is_empty():
		_on_feedback_changed("ui.save_failed", ["; ".join(configure_errors)])
		return false
	var transition_errors: Array[String] = CampaignTransitionScript.apply_payload(target_state, transition_payload)
	if not transition_errors.is_empty():
		push_warning("Some unsupported transition inventory was skipped before durable save: %s" % str(transition_errors))
	var result: Dictionary = save_service.save_state(target_state.to_save_dictionary(), _mission_save_path(target_mission_id))
	if not bool(result.get("ok", false)):
		_on_feedback_changed("ui.save_failed", ["; ".join(result.get("errors", []))])
		return false
	if not _persist_last_active_mission_id(target_mission_id):
		_on_feedback_changed("ui.save_failed", ["Could not save the active mission selection."])
		return false
	return true

func _close_mission_summary() -> void:
	if mission_summary_screen != null:
		mission_summary_screen.hide_summary()

func _mission_save_path(mission_id: String) -> String:
	var prefix := str(get_tree().root.get_meta("mission_save_path_prefix_override", ""))
	if not prefix.is_empty():
		return prefix + mission_id + ".json"
	return SaveServiceScript.slot_path(mission_id, settings_save_slot)

func _refresh_mission_selector() -> void:
	if mission_selector == null:
		return
	mission_selector.clear()
	var selected_index := 0
	var catalog_ids: Array = []
	for entry in MISSION_CATALOG:
		catalog_ids.append(str(entry.get("id", "")))
	var completed_ids: Array = mission_state.campaign.completed_mission_ids if mission_state != null else []
	for index in range(MISSION_CATALOG.size()):
		var entry: Dictionary = MISSION_CATALOG[index]
		var unlocked: bool = RosterScript.mission_unlocked(index, catalog_ids, completed_ids, selected_mission_id)
		var title := _mission_title_for_id(str(entry.get("id", "")))
		mission_selector.add_item(title if unlocked else tr("ui.mission_locked") % title)
		mission_selector.set_item_metadata(index, str(entry.get("id", "")))
		mission_selector.set_item_disabled(index, not unlocked)
		if str(entry.get("id", "")) == selected_mission_id:
			selected_index = index
	for entry in imported_catalog_entries:
		mission_selector.add_item(_mission_title_for_id(str(entry.get("id", ""))))
		var item_index := mission_selector.item_count - 1
		mission_selector.set_item_metadata(item_index, str(entry.get("id", "")))
		if str(entry.get("id", "")) == selected_mission_id:
			selected_index = item_index
	mission_selector.select(selected_index)
	mission_select_label.text = tr("ui.mission_picker")

func _on_mission_selected(index: int) -> void:
	if index < 0 or index >= mission_selector.item_count:
		return
	var mission_id := str(mission_selector.get_item_metadata(index))
	if mission_id.is_empty() or mission_id == selected_mission_id:
		return
	if _mission_catalog_entry(mission_id).is_empty():
		_refresh_mission_selector()
		return
	pending_mission_id = mission_id
	var mission_title := _mission_title_for_id(mission_id)
	mission_switch_dialog.title = tr("ui.mission_switch_action")
	mission_switch_dialog.dialog_text = tr("ui.mission_switch_confirm") % [mission_title]
	mission_switch_dialog.ok_button_text = tr("ui.mission_switch_action")
	mission_switch_dialog.cancel_button_text = tr("ui.cancel")
	mission_switch_dialog.popup_centered()

func _confirm_mission_switch() -> void:
	if pending_mission_id.is_empty() or _mission_catalog_entry(pending_mission_id).is_empty():
		_cancel_mission_switch()
		return
	var mission_title := _mission_title_for_id(pending_mission_id)
	var root_window := get_tree().root
	root_window.set_meta("selected_mission_id", pending_mission_id)
	root_window.set_meta("mission_switch_reset", true)
	root_window.set_meta("mission_switch_label", mission_title)
	get_tree().reload_current_scene()

func _cancel_mission_switch() -> void:
	pending_mission_id = ""
	_refresh_mission_selector()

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
	quest_title_label.text = _mission_title_for_id(selected_mission_id)
	menu_button.text = "≡"
	menu_button.tooltip_text = tr("ui.menu")
	var mission_index := _mission_index_for_id(selected_mission_id)
	if _is_imported_mission(selected_mission_id):
		subtitle_label.text = tr("ui.imported_mission_subtitle") % [str(_mission_catalog_entry(selected_mission_id).get("file_name", ""))]
	else:
		subtitle_label.text = tr("ui.mission_subtitle") % [mission_index + 1, MISSION_CATALOG.size()]
	_refresh_mission_selector()
	if mission_briefing_screen != null:
		mission_briefing_screen.refresh_localized_ui(_mission_title_for_id(selected_mission_id), subtitle_label.text)
	if mission_summary_screen != null:
		mission_summary_screen.refresh_localized_ui()
	private_map_button.visible = private_original_world != null and private_original_world.map_count() > 1
	if private_map_button.visible:
		private_map_button.text = tr("ui.map_switch") % [private_original_world.selected_map_label()]
	help_label.text = tr("ui.help").replace("\\n", "\n")
	var terminal_state := str(mission_state.terminal_state) if mission_state != null else "ongoing"
	start_pause_button.disabled = false
	if terminal_state == "victory":
		start_pause_button.text = tr("ui.summary.victory")
	elif terminal_state == "defeat":
		start_pause_button.text = tr("ui.summary.defeat")
	else:
		start_pause_button.text = tr("ui.briefing.open") if not has_started else (tr("ui.pause") if is_simulation_running else tr("ui.resume"))
	spark_button.text = tr("ability.spark.name")
	frost_button.text = tr("ability.frost_nova.name")
	talk_button.text = tr("ui.talk")
	focus_button.text = tr("ui.focus_hero")
	save_button.text = tr("ui.save")
	load_button.text = tr("ui.load")
	_refresh_portrait_hud_button()
	party_heading.text = tr("ui.party")
	_refresh_order_bar()
	_refresh_objective()
	_refresh_party_status()
	_combat_signature = ""
	_refresh_spellbook()
	if spellbook_overlay != null and spellbook_overlay.is_open():
		spellbook_overlay.refresh()
	if mission_view != null:
		mission_view.refresh_localized_view()
		_on_selection_changed(str(mission_view.selected_unit_id))
		if private_classic_ui != null:
			private_classic_ui.refresh_localized_ui(mission_state, mission_view)
			private_classic_ui.set_simulation_speed(settings_simulation_speed)
	if not status_record.is_empty() and status_label != null:
		status_label.text = _format_message(status_record)
	_refresh_event_log()
	_apply_responsive_layout()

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
	_set_town_hub_active(false)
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
	if dialogue_panel != null and dialogue_panel.visible and dialogue_mode == "scene":
		_dialogue_user_paused = not _dialogue_user_paused
		_on_feedback_changed("ui.simulation_paused" if _dialogue_user_paused else "ui.simulation_running", [])
		return
	if mission_state != null and mission_state.terminal_state != "ongoing":
		_show_mission_summary(mission_state.terminal_state)
		return
	if not has_started:
		_open_briefing()
		return
	if not is_simulation_running:
		var critical_hero = _first_critical_party_hero()
		if critical_hero != null and not critical_health_pause_seen.has(str(critical_hero.id)):
			_trigger_critical_health_pause(str(critical_hero.id))
			return
	is_simulation_running = not is_simulation_running
	start_pause_button.text = tr("ui.pause") if is_simulation_running else tr("ui.resume")
	_on_feedback_changed("ui.simulation_running" if is_simulation_running else "ui.simulation_paused", [])

func _open_briefing() -> void:
	if has_started or mission_briefing_screen == null:
		return
	mission_briefing_screen.show_briefing()
	_set_briefing_open(true)

func _close_briefing() -> void:
	if mission_briefing_screen != null:
		mission_briefing_screen.hide_briefing()
	_set_briefing_open(false)
	_apply_responsive_layout()

## While the briefing sheet is up the combat HUD is fully hidden
## (not just dimmed), so nothing shows through behind it.
func _set_briefing_open(open: bool) -> void:
	_briefing_open = open
	for item in [party_panel, mission_panel, menu_button, spellbook_panel,
			belt_panel, order_bar, minimap, objective_panel]:
		if item is CanvasItem:
			item.visible = not open
	if not open:
		_layout_hud_extras(get_viewport_rect().size)
		_refresh_spellbook()

func _start_briefing_mission() -> void:
	if has_started:
		return
	has_started = true
	is_simulation_running = true
	if mission_briefing_screen != null:
		mission_briefing_screen.hide_briefing()
	_set_briefing_open(false)
	start_pause_button.text = tr("ui.pause")
	_on_feedback_changed("ui.simulation_running", [])
	_apply_responsive_layout()

func _on_selection_changed(unit_id: String) -> void:
	_refresh_spellbook()
	if audio_director != null and mission_state != null:
		var selected_unit = mission_state.units_by_id.get(unit_id)
		if selected_unit != null and selected_unit.kind == "hero" and selected_unit.is_alive():
			audio_director.play_voice(unit_id, "select", tr("ui.voice.select"))
	var unit = mission_state.units_by_id.get(unit_id)
	if unit == null:
		selected_label.text = tr("ui.no_active_heroes")
		health_bar.max_value = 1.0
		health_bar.value = 0.0
		if frost_button != null:
			frost_button.disabled = true
		_refresh_party_status()
		return
	selected_label.text = tr("ui.selected") % [mission_view.localized_unit_name(unit), unit.hp, unit.max_hp]
	health_bar.max_value = maxf(float(unit.max_hp), 1.0)
	health_bar.value = float(unit.hp)
	_refresh_party_status()
	if spark_button != null:
		var quick_id := HeroClassesScript.preferred_quick_ability(unit)
		spark_button.text = mission_view.localized_ability_name(quick_id) if not quick_id.is_empty() else tr("ability.spark.name")
		spark_button.disabled = quick_id.is_empty()
	if frost_button != null:
		frost_button.disabled = not unit.ability_ids.has("frost_nova")

func _on_preview_changed(message_key: String, message_args: Array) -> void:
	if status_label == null or message_key.is_empty():
		return
	var message := tr(message_key)
	if not message_args.is_empty():
		message = message % message_args
	status_label.text = message

func _on_feedback_changed(message_key: String, message_args: Array) -> void:
	if status_label == null or message_key.is_empty():
		return
	var record := {"key": message_key, "args": message_args.duplicate(true)}
	if message_key == "ui.mission_ready":
		status_record = record.duplicate(true)
		status_label.text = _format_message(status_record)
		return
	_record_message(record)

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
		var event_record := {"key": key, "event": event.duplicate(true)}
		var current_status_key := str(status_record.get("key", ""))
		var preserve_pause_warning := current_status_key in ["ui.auto_pause_low_health", "ui.auto_pause_lethal"] and not is_simulation_running and str(event.get("type", "")) == "ai_action"
		if preserve_pause_warning:
			event_messages.push_front(event_record.duplicate(true))
			while event_messages.size() > 3:
				event_messages.pop_back()
			_refresh_event_log()
		else:
			_record_message(event_record)
		_on_selection_changed(str(mission_view.selected_unit_id))
	var event_type := str(event.get("type", ""))
	if audio_director != null:
		if event_type == "ai_action" and str(event.get("action", "")) == "attack":
			audio_director.play_sfx("attack")
		elif event_type == "ai_action" and str(event.get("action", "")) == "cast":
			audio_director.play_sfx("cast")
		elif event_type == "ability_hit":
			audio_director.play_sfx("cast")
		elif event_type == "ability_heal":
			audio_director.play_sfx("heal")
		elif event_type in ["enemy_defeated", "hero_defeated"]:
			audio_director.play_sfx("death")
		elif event_type == "move_started":
			audio_director.play_sfx("order")
	if event_type == "move_started":
		_ack_counter += 1
		if audio_director != null:
			audio_director.play_voice(str(event.get("unit_id", "")), "move", tr("ui.voice.move"))
		if _ack_counter % 4 == 1:
			var ack_keys := ["ui.ack.move_1", "ui.ack.move_2", "ui.ack.move_3"]
			_on_feedback_changed(ack_keys[(_ack_counter / 4) % ack_keys.size()], [_localized_unit_name(str(event.get("unit_id", "")))])
	if audio_director != null and mission_state != null:
		var voice_actor := str(event.get("actor_id", ""))
		var voice_target := str(event.get("target_id", ""))
		var actor_unit = mission_state.units_by_id.get(voice_actor)
		var target_unit = mission_state.units_by_id.get(voice_target)
		if event_type == "ai_action" and str(event.get("action", "")) == "attack" and actor_unit != null and actor_unit.kind == "hero":
			audio_director.play_voice(voice_actor, "attack", tr("ui.voice.attack"))
		elif event_type == "ai_action" and str(event.get("action", "")) == "cast" and actor_unit != null and actor_unit.kind == "hero":
			audio_director.play_voice(voice_actor, "cast", tr("ui.voice.cast"))
		if event_type in ["ai_action", "ability_hit"] and target_unit != null and target_unit.kind == "hero" and int(event.get("damage", 0)) > 0:
			if target_unit.is_alive() and target_unit.health_fraction() <= 0.25:
				audio_director.play_voice(voice_target, "low_health", tr("ui.voice.low_health"))
			elif target_unit.is_alive():
				audio_director.play_voice(voice_target, "hurt", tr("ui.voice.hurt"))
		if event_type == "hero_defeated":
			audio_director.play_voice(voice_target, "death", tr("ui.voice.death"))
		if event_type == "mission_victory":
			audio_director.play_sfx("victory")
			audio_director.play_voice(str(mission_state.party_ids[0]) if not mission_state.party_ids.is_empty() else "", "victory", tr("ui.voice.victory"))
		if event_type == "mission_defeat":
			audio_director.play_sfx("defeat")
	if event_type == "ai_action" and str(event.get("action", "")) == "lethal_warning":
		_trigger_lethal_strike_pause(str(event.get("target_id", "")))
	elif event_type == "ai_action" and str(event.get("action", "")) == "attack":
		_maybe_pause_for_critical_health(str(event.get("target_id", "")))
	if minimap != null and event_type == "ai_action" and str(event.get("action", "")) in ["attack", "lethal_warning"]:
		var ping_unit = mission_state.units_by_id.get(str(event.get("target_id", "")))
		if ping_unit != null:
			minimap.add_ping(ping_unit.cell)
	elif minimap != null and event_type == "enemy_defeated":
		var defeated_unit = mission_state.units_by_id.get(str(event.get("target_id", "")))
		if defeated_unit != null:
			minimap.add_ping(defeated_unit.cell, Color8(245, 200, 90))
	if event_type == "quest_stage_changed":
		_refresh_objective()
		save_service.save_state(mission_state.to_save_dictionary(), _mission_save_path(selected_mission_id))
	if event_type == "interaction" and not str(event.get("dialogue_id", "")).is_empty():
		_start_dialogue(str(event.get("dialogue_id", "")))
	if event_type == "mission_victory" or event_type == "mission_defeat":
		is_simulation_running = false
		_refresh_localized_ui()
		_show_mission_summary("victory" if event_type == "mission_victory" else "defeat")

func _first_critical_party_hero() -> Variant:
	if mission_state == null:
		return null
	var critical_hero: Variant = null
	for hero_id_value in mission_state.party_ids:
		var hero = mission_state.units_by_id.get(str(hero_id_value))
		if hero == null or hero.kind != "hero" or not hero.is_alive():
			continue
		if hero.health_fraction() > LOW_HEALTH_AUTO_PAUSE_FRACTION:
			continue
		if critical_hero == null or hero.health_fraction() < critical_hero.health_fraction():
			critical_hero = hero
	return critical_hero

func _maybe_pause_for_critical_health(hero_id: String) -> void:
	var hero = mission_state.units_by_id.get(hero_id) if mission_state != null else null
	if hero == null or hero.kind != "hero" or not hero.is_alive():
		return
	if hero.health_fraction() > LOW_HEALTH_AUTO_PAUSE_FRACTION:
		critical_health_pause_seen.erase(hero_id)
		return
	if critical_health_pause_seen.has(hero_id):
		return
	_trigger_critical_health_pause(hero_id)

func _trigger_critical_health_pause(hero_id: String) -> void:
	var hero = mission_state.units_by_id.get(hero_id) if mission_state != null else null
	if hero == null or hero.kind != "hero" or not hero.is_alive():
		return
	critical_health_pause_seen[hero_id] = true
	if mission_view != null and str(mission_view.selected_unit_id) != hero_id:
		mission_view.select_unit(hero_id)
	if is_simulation_running:
		is_simulation_running = false
		if simulation != null:
			simulation.request_halt_after_current_advance()
	if start_pause_button != null:
		start_pause_button.text = tr("ui.resume")
		_on_feedback_changed("ui.auto_pause_low_health", [{"unit_id": hero_id}])

func _trigger_lethal_strike_pause(hero_id: String) -> void:
	var hero = mission_state.units_by_id.get(hero_id) if mission_state != null else null
	if hero == null or hero.kind != "hero" or not hero.is_alive():
		return
	if hero.health_fraction() <= LOW_HEALTH_AUTO_PAUSE_FRACTION:
		critical_health_pause_seen[hero_id] = true
	if mission_view != null and str(mission_view.selected_unit_id) != hero_id:
		mission_view.select_unit(hero_id)
	if is_simulation_running:
		is_simulation_running = false
		if simulation != null:
			simulation.request_halt_after_current_advance()
	if start_pause_button != null:
		start_pause_button.text = tr("ui.resume")
	_on_feedback_changed("ui.auto_pause_lethal", [{"unit_id": hero_id}])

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
		"event.attack_ordered":
			return [actor_name, target_name]
		"event.attack_move_ordered":
			return [actor_name]
		"event.stance_changed":
			var stance_key := "ui.stance_aggressive"
			match str(event.get("stance", "aggressive")):
				"defensive": stance_key = "ui.stance_defensive"
				"hold": stance_key = "ui.stance_hold"
			return [tr(stance_key)]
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
		"event.hero_downed", "event.charm_expired", "event.charm_broken":
			return [target_name]
		"event.chest_opened":
			return [int(event.get("gold", 0))]
		"event.interaction_move_adjacent", "event.interaction_no_dialogue":
			return [self._localized_unit_name(str(event.get("target_unit_id", "")))]
		"event.interaction_dialogue":
			return [self._localized_unit_name(str(event.get("target_unit_id", ""))), tr(str(event.get("text_key", "")))]
		"event.ai_wait":
			return [actor_name]
		"event.ai_advance":
			return [actor_name, target_name]
		"event.ai_attack", "event.ai_lethal_warning":
			return [actor_name, target_name, int(event.get("damage", 0))]
		"event.ai_target_defeated":
			return [target_name, actor_name]
		"event.ability_heal":
			return [target_name, int(event.get("healed", 0))]
		"event.ai_cast":
			return [actor_name]
		"event.autocast_changed":
			return [str(event.get("mode", "avg"))]
		"event.burning_tick":
			return [target_name, int(event.get("damage", 0))]
		"event.boss_phase":
			return [actor_name, int(event.get("phase", 1))]
		"event.hero_defeated":
			return [target_name]
		"event.script_message":
			var script_text := str(event.get("text", ""))
			# Original event text from the player's own missionNN.txt /
			# eventNN.txt (user://import) wins over the node label.
			var mission_num := -1
			var digits := ""
			for ch in selected_mission_id:
				if ch >= "0" and ch <= "9":
					digits += ch
			if not digits.is_empty():
				mission_num = int(digits)
			var event_text := RomFormatsScript.lookup_event_text(
				local_import_summary.get("mission_texts", []), mission_num, int(event.get("message_num", 0)))
			if not event_text.is_empty():
				script_text = event_text
			return [script_text]
		"event.script_gold":
			return [int(event.get("amount", 0)), int(event.get("gold", 0))]
		"event.script_diplomacy":
			return [int(event.get("owner", 0)), tr("ui.imported_hostile" if bool(event.get("hostile", false)) else "ui.imported_neutral")]
		"event.script_unsupported":
			return [int(event.get("opcode", 0)), str(event.get("label", ""))]
		"event.script_sack_dropped":
			return [actor_name]
		"event.script_unit_moved":
			return [actor_name, str(event.get("cell", ""))]
		"event.script_group_order":
			return [int(event.get("selector", 0)), int(event.get("members", 0))]
		"event.script_cast":
			return [int(event.get("spell", 0)), int(event.get("damage", 0))]
		"event.script_trap":
			return [_localized_unit_name(str(event.get("unit_id", ""))), int(event.get("spell", 0))]
		"event.script_trap_set":
			return [int(event.get("spell", 0))]
		"event.script_objective":
			return [int(event.get("row", 0))]
	return []

func _localized_unit_name(unit_id: String) -> String:
	if unit_id.is_empty() or mission_state == null:
		return unit_id
	return mission_view.localized_unit_name(mission_state.units_by_id.get(unit_id))

func _is_phone_viewport(effective_size: Vector2) -> bool:
	var display_size := DisplayServer.window_get_size()
	var small_display := display_size.x > 0 and display_size.y > 0 and mini(display_size.x, display_size.y) < 700
	return OS.has_feature("mobile") or minf(effective_size.x, effective_size.y) < 700.0 or small_display

func _default_camera_zoom(effective_size: Vector2 = Vector2.ZERO) -> float:
	var size := effective_size if effective_size.x > 0.0 else get_viewport_rect().size
	return CAMERA_ZOOM_DEFAULT_PHONE if _is_phone_viewport(size) else CAMERA_ZOOM_DEFAULT_DESKTOP

func _live_camera_zoom() -> float:
	return camera.zoom.x if camera != null else settings_camera_zoom

## Camera spot that frames the whole party, lifted a little so the
## heroes sit above the bottom HUD instead of behind it.
func _party_camera_position() -> Vector2:
	if mission_state == null:
		return Vector2.ZERO
	var total := Vector2.ZERO
	var count := 0
	for hero_id_value in mission_state.party_ids:
		var hero = mission_state.units_by_id.get(str(hero_id_value))
		if hero != null and hero.is_alive():
			total += GridMathScript.cell_to_local(hero.cell)
			count += 1
	if count == 0:
		var initial_hero = mission_state.units_by_id.get("hero_lyra")
		if initial_hero != null:
			total = GridMathScript.cell_to_local(initial_hero.cell)
			count = 1
	if count == 0:
		return GridMathScript.map_center(mission_state.width, mission_state.height)
	var center := total / float(count)
	var zoom := camera.zoom.x if camera != null and camera.zoom.x > 0.0 else _default_camera_zoom()
	# Party sits a little below frame center: at the reference
	# phone zoom a tall viewport otherwise shows a long band of
	# dark unexplored forest under the heroes.
	center.y -= get_viewport_rect().size.y * 0.07 / zoom
	return center

func _center_camera_on_selected() -> void:
	if camera == null or mission_view == null or mission_state == null:
		return
	var selected_unit = mission_state.units_by_id.get(str(mission_view.selected_unit_id))
	if selected_unit != null:
		camera.position = GridMathScript.cell_to_local(selected_unit.cell)
		_clamp_camera()

## Explicit whole-map overview (Home key): fit the map rectangle
## into the viewport. Temporary framing only — it does not become
## the saved zoom preference, so the next opening is close again.
func _reset_camera_to_overview() -> void:
	if camera == null or mission_state == null:
		return
	var bounds := _battlefield_world_bounds()
	if bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
		return
	var viewport_size := get_viewport_rect().size
	var fit_zoom := minf(viewport_size.x / bounds.size.x, viewport_size.y / bounds.size.y)
	var overview_zoom := clampf(fit_zoom, CAMERA_ZOOM_MIN, CAMERA_ZOOM_MAX)
	camera.zoom = Vector2(overview_zoom, overview_zoom)
	camera.position = bounds.get_center()
	_clamp_camera()

func _sync_save_state() -> void:
	if mission_view != null and mission_view.fog != null:
		mission_state.explored_indices = mission_view.fog.explored_indices()
	if simulation != null:
		mission_state.saved_tick = simulation.tick_count
		mission_state.saved_stance = simulation.party_stance

func _save_game() -> void:
	_sync_save_state()
	var result: Dictionary = save_service.save_state(mission_state.to_save_dictionary(), _mission_save_path(selected_mission_id))
	if bool(result.get("ok", false)):
		_on_feedback_changed("ui.saved", [])
	else:
		_on_feedback_changed("ui.save_failed", ["; ".join(result.get("errors", []))])

func _load_game() -> void:
	var save_path := _mission_save_path(selected_mission_id)
	if not FileAccess.file_exists(save_path):
		_on_feedback_changed("ui.no_save", [])
		return
	var result: Dictionary = save_service.load_state(save_path, known_item_def_ids)
	if not bool(result.get("ok", false)):
		_on_feedback_changed("ui.load_failed", ["; ".join(result.get("errors", []))])
		return
	get_tree().reload_current_scene()

func _on_camera_pan_requested(screen_delta: Vector2) -> void:
	if camera != null:
		camera.position -= screen_delta / camera.zoom
		_clamp_camera()

## Keep the view on the map rectangle (plus a small margin): the
## camera center is clamped so the visible edge never passes the
## grown bounds. When the whole grown map fits on an axis (zoomed
## out / overview), that axis locks to the map center instead of
## wandering into black void.
func _clamp_camera() -> void:
	if camera == null or mission_state == null:
		return
	var bounds := _battlefield_world_bounds()
	if bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
		return
	var grown := bounds.grow(CAMERA_CLAMP_MARGIN)
	var viewport_size := get_viewport_rect().size
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		viewport_size = Vector2(600.0, 720.0)
	var half_view := viewport_size * 0.5 / camera.zoom
	camera.position.x = _clamp_camera_axis(camera.position.x, grown.position.x, grown.position.x + grown.size.x, half_view.x)
	camera.position.y = _clamp_camera_axis(camera.position.y, grown.position.y, grown.position.y + grown.size.y, half_view.y)

func _clamp_camera_axis(value: float, low_edge: float, high_edge: float, half_view: float) -> float:
	if half_view * 2.0 >= high_edge - low_edge:
		return (low_edge + high_edge) * 0.5
	return clampf(value, low_edge + half_view, high_edge - half_view)

func _on_camera_zoom_requested(scale: float, screen_anchor: Vector2) -> void:
	if camera == null or not is_finite(scale) or scale <= 0.0:
		return
	var viewport_center := get_viewport_rect().size * 0.5
	var world_before := camera.position + (screen_anchor - viewport_center) / camera.zoom
	var next_zoom := clampf(camera.zoom.x * scale, CAMERA_ZOOM_MIN, CAMERA_ZOOM_MAX)
	camera.zoom = Vector2(next_zoom, next_zoom)
	settings_camera_zoom = next_zoom
	settings_camera_zoom_user_set = true
	_settings_save_pending = true
	_settings_save_elapsed = 0.0
	var world_after := camera.position + (screen_anchor - viewport_center) / camera.zoom
	camera.position += world_before - world_after
	_clamp_camera()

func _step_simulation_speed(direction: int) -> void:
	var steps := [0.5, 1.0, 2.0, 3.0]
	var index := 1
	for i in range(steps.size()):
		if settings_simulation_speed <= steps[i] + 0.01:
			index = i
			break
	index = clampi(index + direction, 0, steps.size() - 1)
	_set_simulation_speed(steps[index])
	_on_feedback_changed("ui.simulation_speed", [settings_simulation_speed])

func _select_hero_by_index(index: int, additive: bool) -> void:
	if mission_state == null or index < 0 or index >= mission_state.party_ids.size():
		return
	var hero_id := str(mission_state.party_ids[index])
	var hero = mission_state.units_by_id.get(hero_id)
	if hero == null or not hero.is_alive():
		return
	if additive:
		mission_view.toggle_unit_selection(hero_id)
	else:
		mission_view.select_unit(hero_id)

func _party_has_caster() -> bool:
	return mission_state != null and PotionBeltScript.party_has_caster(mission_state.party_units())

func _cycle_autocast_mode() -> void:
	if simulation == null:
		return
	if not _party_has_caster():
		_on_feedback_changed("ui.autocast.no_caster", [])
		return
	var modes := ["off", "min", "avg", "max"]
	var index := modes.find(str(simulation.autocast_mode))
	simulation.queue_command({"type": "autocast", "mode": modes[(index + 1) % modes.size()]})
	simulation.resolve_paused_commands()
	_refresh_order_bar()

## Offensive autocast cycle (package C): off -> strongest known
## offensive spell at >=1 -> >=3 caught -> off.
func _cycle_offensive_autocast() -> void:
	if simulation == null or mission_state == null:
		return
	if str(simulation.offensive_autocast_spell).is_empty():
		var best := ""
		var best_damage := -1
		for hero_id_value in mission_state.party_ids:
			var hero = mission_state.units_by_id.get(str(hero_id_value))
			if hero == null or not HeroClassesScript.is_caster(hero):
				continue
			for spell_id in hero.ability_ids:
				if spell_id not in SpellCatalogScript.OFFENSIVE_AUTOCAST:
					continue
				var ability = mission_state.abilities_by_id.get(spell_id)
				var effect = mission_state.effects_by_id.get(str(ability.effect_id)) if ability != null else null
				if effect != null and int(effect.damage) > best_damage:
					best_damage = int(effect.damage)
					best = spell_id
		if best.is_empty():
			_on_feedback_changed("ui.order.offensive_none", [])
			return
		simulation.offensive_autocast_spell = best
		simulation.offensive_autocast_min_targets = 1
	elif int(simulation.offensive_autocast_min_targets) < 3:
		simulation.offensive_autocast_min_targets = 3
	else:
		simulation.offensive_autocast_spell = ""
		simulation.offensive_autocast_min_targets = 1
	_refresh_order_bar()

func _toggle_hold_stance() -> void:
	if simulation == null:
		return
	var next_stance := "aggressive" if simulation.party_stance == "hold" else "hold"
	simulation.queue_command({"type": "stance", "stance": next_stance})
	# Apply immediately even while paused so the HUD answer is instant.
	simulation.resolve_paused_commands()

func _cancel_current_mode() -> void:
	if spellbook_overlay != null and spellbook_overlay.is_open():
		spellbook_overlay.close_book()
		return
	if mission_view == null:
		return
	if not str(mission_view.selected_ability_id).is_empty():
		mission_view.cancel_spell_targeting()
	elif mission_view.attack_move_armed:
		mission_view.attack_move_armed = false
