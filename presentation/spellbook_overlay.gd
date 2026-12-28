class_name SpellbookOverlay
extends Control

## Openable/closable spellbook (web PR #24 parity): dark leather
## binding with brass corners, parchment spread, caster hero tabs,
## school bookmarks, known + locked catalog grid, a description
## page, and an autocast footer. Techniques never appear here.
## Pure gating/filter helpers are static so GUT can test them
## without a scene.

const UiMotionScript = preload("res://presentation/ui_motion.gd")
const UiThemeScript = preload("res://presentation/ui_theme.gd")

signal cast_requested(hero_id: String, spell_id: String)
signal autocast_mode_requested
signal offensive_autocast_requested
signal closed

const SpellCatalogScript = preload("res://simulation/spell_catalog.gd")
const HeroClassesScript = preload("res://simulation/hero_classes.gd")
const SpellIconScript = preload("res://presentation/spell_icon.gd")
const SCHOOL_ORDER := ["fire", "frost", "storm", "earth", "life", "shadow"]
const TICKS_PER_SECOND := 20.0

var mission_state: Variant
var mission_view: Variant
var simulation: Variant
var current_hero_id: String = ""
var current_school: String = "all"
var selected_spell_id: String = ""

var _book_panel: PanelContainer
var _spine: Panel
var _corners: Array[Panel] = []
var _title_label: Label
var _close_x_button: Button
var _book_toggle_button: Button
var _tabs_row: HBoxContainer
var _bookmarks_row: HBoxContainer
var _info_label: Label
var _content_box: BoxContainer
var _grid_scroll: ScrollContainer
var _grid: GridContainer
var _desc_icon: Variant
var _desc_name: Label
var _desc_meta: Label
var _desc_text: Label
var _desc_requirement: Label
var _cast_button: Button
var _autocast_button: Button
var _offensive_button: Button
var _close_button: Button
var _cell_buttons: Dictionary = {}
var _grid_signature: String = ""
var _last_tap_spell_id: String = ""
var _last_tap_msec: int = 0
var _built: bool = false

# --- pure helpers -------------------------------------------------------

static func caster_tabs(units: Array) -> Array[String]:
	var result: Array[String] = []
	for unit in units:
		if unit != null and HeroClassesScript.is_caster(unit):
			result.append(str(unit.id))
	return result

static func party_has_caster(units: Array) -> bool:
	return not caster_tabs(units).is_empty()

static func default_caster_tab(units: Array, selected_id: String) -> String:
	var tabs := caster_tabs(units)
	if tabs.has(selected_id):
		return selected_id
	return tabs[0] if not tabs.is_empty() else ""

static func known_spell_ids(unit: Variant) -> Array[String]:
	var result: Array[String] = []
	if unit == null:
		return result
	for spell_id in SpellCatalogScript.spell_ids():
		if unit.ability_ids.has(spell_id):
			result.append(spell_id)
	return result

static func learned_count(unit: Variant) -> int:
	return known_spell_ids(unit).size()

static func school_of(spell_id: String) -> String:
	for row in SpellCatalogScript.SPELLS:
		if str(row[0]) == spell_id:
			return str(row[1])
	return ""

static func tier_of(spell_id: String) -> int:
	return int(SpellCatalogScript.SPELL_TIERS.get(spell_id, 1))

## Generic campaign chapter a tier becomes learnable around; the
## book shows it as a hint for locked spells, not a hard gate.
static func requirement_chapter(tier: int) -> int:
	return [1, 3, 7, 11, 15][clampi(tier, 1, 5) - 1]

static func filter_spell_ids(school: String) -> Array[String]:
	var result: Array[String] = []
	for row in SpellCatalogScript.SPELLS:
		if school == "all" or str(row[1]) == school:
			result.append(str(row[0]))
	return result

## school -> [learned, catalog total]; "all" covers the whole book.
static func school_counts(known_ids: Array) -> Dictionary:
	var counts := {"all": [known_ids.size(), SpellCatalogScript.SPELLS.size()]}
	for school in SCHOOL_ORDER:
		var total := filter_spell_ids(school).size()
		var learned := 0
		for spell_id in known_ids:
			if school_of(str(spell_id)) == school:
				learned += 1
		counts[school] = [learned, total]
	return counts

static func visible_schools(known_ids: Array) -> Array[String]:
	var counts := school_counts(known_ids)
	var result: Array[String] = ["all"]
	for school in SCHOOL_ORDER:
		if int(counts[school][1]) > 0:
			result.append(school)
	return result

static func cooldown_seconds(ticks: int) -> int:
	return int(ceil(float(maxi(ticks, 0)) / TICKS_PER_SECOND))

## Combat-row visibility state (collapse is session-only in main).
static func combat_row_state(collapsed: bool, has_caster: bool, targeting: bool) -> Dictionary:
	return {
		"abilities_visible": not collapsed,
		"book_visible": has_caster,
		"cancel_visible": targeting,
		"collapse_label_key": "ui.spellbook.row_expand" if collapsed else "ui.spellbook.row_collapse",
	}

# --- construction ---------------------------------------------------------

func setup(p_mission_state: Variant, p_mission_view: Variant, p_simulation: Variant) -> void:
	mission_state = p_mission_state
	mission_view = p_mission_view
	simulation = p_simulation
	if not _built:
		_build()
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP

func _style(bg: Color, border: Color, width: int = 2, radius: int = 6) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(width)
	style.set_corner_radius_all(radius)
	return style

func _label(text: String, font_size: int, color: Color = Color8(66, 45, 26)) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label

func _button(text: String, font_size: int = 15) -> Button:
	var button := Button.new()
	button.text = text
	button.add_theme_font_size_override("font_size", font_size)
	button.custom_minimum_size = Vector2(0, 48)
	button.clip_text = false
	_style_button(button, false)
	UiMotionScript.add_press_feedback(button)
	return button

## Design-system variants only: selected tabs/bookmarks are the
## lantern-gold PrimaryButton, the rest parchment SecondaryButton.
## Spell cells stay parchment with a warm gold ring when selected,
## so the stone icons keep the focus.
func _style_button(button: Button, selected: bool) -> void:
	if button.name.begins_with("BookCell_"):
		button.theme_type_variation = &"SecondaryButton"
		if selected:
			var ring := UiThemeScript.panel_style(UiThemeScript.PARCHMENT_DEEP, UiThemeScript.GOLD_GLOW, 12, 3, 6, 3)
			ring.content_margin_left = 8.0
			ring.content_margin_right = 8.0
			ring.content_margin_top = 6.0
			ring.content_margin_bottom = 6.0
			button.add_theme_stylebox_override("normal", ring)
			button.add_theme_stylebox_override("hover", ring.duplicate())
			button.add_theme_stylebox_override("pressed", ring.duplicate())
		else:
			button.remove_theme_stylebox_override("normal")
			button.remove_theme_stylebox_override("hover")
			button.remove_theme_stylebox_override("pressed")
		return
	button.theme_type_variation = &"PrimaryButton" if selected else &"SecondaryButton"

func _build() -> void:
	_built = true
	name = "SpellbookOverlay"
	z_index = 5 # above HUD plates/menu button, below the pause menu
	var dim := ColorRect.new()
	dim.name = "SpellbookDim"
	dim.color = Color(0.10, 0.07, 0.04, 0.55) # warm dusk behind the book
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	_book_panel = PanelContainer.new()
	_book_panel.name = "SpellbookBook"
	_book_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var leather := UiThemeScript.panel_style(Color8(96, 66, 40), UiThemeScript.BRASS, 18, 2, 14, 6)
	leather.content_margin_left = 14.0
	leather.content_margin_right = 14.0
	leather.content_margin_top = 14.0
	leather.content_margin_bottom = 14.0
	_book_panel.add_theme_stylebox_override("panel", leather)
	add_child(_book_panel)
	var parchment := PanelContainer.new()
	parchment.name = "SpellbookParchment"
	var parchment_style := UiThemeScript.panel_style(UiThemeScript.PARCHMENT, Color8(214, 188, 138), 14, 1, 3, 2)
	parchment_style.content_margin_left = 12.0
	parchment_style.content_margin_right = 12.0
	parchment_style.content_margin_top = 10.0
	parchment_style.content_margin_bottom = 10.0
	parchment.add_theme_stylebox_override("panel", parchment_style)
	_book_panel.add_child(parchment)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	parchment.add_child(column)
	var header := HBoxContainer.new()
	column.add_child(header)
	_title_label = _label("", 24)
	_title_label.theme_type_variation = &"Heading"
	_title_label.add_theme_font_size_override("font_size", 24)
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(_title_label)
	_book_toggle_button = _button("", 14)
	_book_toggle_button.name = "SpellbookBookToggle"
	_book_toggle_button.custom_minimum_size = Vector2(76, 48)
	_book_toggle_button.pressed.connect(close_book)
	header.add_child(_book_toggle_button)
	_close_x_button = _button("✕", 18)
	_close_x_button.name = "SpellbookCloseX"
	_close_x_button.custom_minimum_size = Vector2(48, 48)
	_close_x_button.pressed.connect(close_book)
	header.add_child(_close_x_button)
	var tabs_scroll := ScrollContainer.new()
	tabs_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	tabs_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs_scroll.custom_minimum_size.y = 52
	column.add_child(tabs_scroll)
	_tabs_row = HBoxContainer.new()
	_tabs_row.name = "SpellbookHeroTabs"
	_tabs_row.add_theme_constant_override("separation", 5)
	tabs_scroll.add_child(_tabs_row)
	var bookmarks_scroll := ScrollContainer.new()
	bookmarks_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	bookmarks_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	bookmarks_scroll.custom_minimum_size.y = 52
	column.add_child(bookmarks_scroll)
	_bookmarks_row = HBoxContainer.new()
	_bookmarks_row.name = "SpellbookSchoolBookmarks"
	_bookmarks_row.add_theme_constant_override("separation", 5)
	bookmarks_scroll.add_child(_bookmarks_row)
	_info_label = _label("", 15)
	_info_label.theme_type_variation = &"Caption"
	_info_label.add_theme_font_size_override("font_size", 15)
	_info_label.name = "SpellbookHeaderInfo"
	column.add_child(_info_label)
	_content_box = BoxContainer.new()
	_content_box.name = "SpellbookContent"
	_content_box.add_theme_constant_override("separation", 10)
	_content_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_content_box)
	_grid_scroll = ScrollContainer.new()
	_grid_scroll.name = "SpellbookGridScroll"
	_grid_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_grid_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_grid_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_content_box.add_child(_grid_scroll)
	_grid = GridContainer.new()
	_grid.name = "SpellbookGrid"
	_grid.columns = 4
	_grid.add_theme_constant_override("h_separation", 6)
	_grid.add_theme_constant_override("v_separation", 6)
	_grid_scroll.add_child(_grid)
	var desc_panel := PanelContainer.new()
	desc_panel.name = "SpellbookDescription"
	desc_panel.theme_type_variation = &"CardPanel"
	desc_panel.custom_minimum_size = Vector2(272, 0)
	_content_box.add_child(desc_panel)
	var desc_column := VBoxContainer.new()
	desc_column.add_theme_constant_override("separation", 5)
	desc_panel.add_child(desc_column)
	var desc_top := HBoxContainer.new()
	desc_top.add_theme_constant_override("separation", 10)
	desc_column.add_child(desc_top)
	_desc_icon = SpellIconScript.new()
	_desc_icon.name = "SpellbookDescIcon"
	_desc_icon.custom_minimum_size = Vector2(88, 88)
	desc_top.add_child(_desc_icon)
	var desc_names := VBoxContainer.new()
	desc_names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	desc_top.add_child(desc_names)
	_desc_name = _label("", 19)
	_desc_name.theme_type_variation = &"Heading"
	_desc_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_names.add_child(_desc_name)
	_desc_meta = _label("", 14)
	_desc_meta.theme_type_variation = &"Caption"
	_desc_meta.add_theme_font_size_override("font_size", 14)
	_desc_meta.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc_meta.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	desc_names.add_child(_desc_meta)
	_desc_text = _label("", 15)
	_desc_text.theme_type_variation = &"Ink"
	_desc_text.add_theme_font_size_override("font_size", 15)
	_desc_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	desc_column.add_child(_desc_text)
	_desc_requirement = _label("", 14, UiThemeScript.BERRY)
	_desc_requirement.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_column.add_child(_desc_requirement)
	_cast_button = _button("", 17)
	_cast_button.name = "SpellbookCast"
	_cast_button.theme_type_variation = &"PrimaryButton"
	_cast_button.custom_minimum_size.y = 56
	_cast_button.pressed.connect(_on_cast_pressed)
	desc_column.add_child(_cast_button)
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 6)
	column.add_child(footer)
	_autocast_button = _button("", 14)
	_autocast_button.name = "SpellbookAutocastMode"
	_autocast_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_autocast_button.custom_minimum_size.y = 52
	_autocast_button.pressed.connect(func() -> void:
		autocast_mode_requested.emit()
		refresh())
	footer.add_child(_autocast_button)
	_offensive_button = _button("", 14)
	_offensive_button.name = "SpellbookOffensiveAutocast"
	_offensive_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_offensive_button.custom_minimum_size.y = 52
	_offensive_button.pressed.connect(func() -> void:
		offensive_autocast_requested.emit()
		refresh())
	footer.add_child(_offensive_button)
	_close_button = _button("", 16)
	_close_button.name = "SpellbookClose"
	_close_button.custom_minimum_size = Vector2(128, 52)
	_close_button.pressed.connect(close_book)
	footer.add_child(_close_button)
	_spine = Panel.new()
	_spine.name = "SpellbookSpine"
	_spine.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_spine.add_theme_stylebox_override("panel", _style(Color8(30, 18, 10, 190), Color8(110, 87, 54, 190), 1, 3))
	add_child(_spine)
	for i in range(4):
		var corner := Panel.new()
		corner.name = "SpellbookBrassCorner%d" % i
		corner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		corner.add_theme_stylebox_override("panel", _style(Color8(168, 135, 79), Color8(76, 58, 32), 2, 4))
		add_child(corner)
		_corners.append(corner)
	gui_input.connect(_on_gui_input)

func _on_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		if mouse.pressed and mouse.button_index == MOUSE_BUTTON_LEFT \
				and not _book_panel.get_global_rect().has_point(mouse.global_position):
			close_book()
			accept_event()
	elif event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed and not _book_panel.get_global_rect().has_point(touch.position):
			close_book()
			accept_event()

func is_open() -> bool:
	return visible

func open_book(selected_id: String = "") -> bool:
	if mission_state == null or not party_has_caster(mission_state.party_units()):
		visible = false
		return false
	current_hero_id = default_caster_tab(mission_state.party_units(), selected_id)
	current_school = "all"
	var hero = _current_hero()
	var known := known_spell_ids(hero)
	selected_spell_id = known[0] if not known.is_empty() else filter_spell_ids("all")[0]
	visible = true
	UiMotionScript.animate_fade(self)
	if _book_panel != null:
		UiMotionScript.animate_in(_book_panel)
	_grid_signature = ""
	layout_book(size if size.x > 0.0 else Vector2(1280, 720))
	refresh()
	return true

func close_book() -> void:
	if not visible:
		return
	visible = false
	closed.emit()

func toggle_book(selected_id: String = "") -> bool:
	if visible:
		close_book()
		return false
	return open_book(selected_id)

func layout_book(viewport_size: Vector2) -> void:
	if not _built:
		return
	position = Vector2.ZERO
	size = viewport_size
	var narrow := viewport_size.x < 720.0
	var book_size := Vector2(minf(900.0, viewport_size.x - 24.0), minf(660.0, viewport_size.y - 24.0))
	if narrow:
		book_size = Vector2(viewport_size.x - 12.0, viewport_size.y - 12.0)
	if _desc_icon != null:
		_desc_icon.custom_minimum_size = Vector2(72, 72) if narrow else Vector2(88, 88)
	_book_panel.size = book_size
	_book_panel.position = (viewport_size - book_size) * 0.5
	_content_box.vertical = narrow
	_grid.columns = 3 if narrow else 5
	_spine.visible = not narrow
	_spine.size = Vector2(6, book_size.y - 28.0)
	_spine.position = _book_panel.position + Vector2(book_size.x * 0.635 - 3.0, 14)
	var corner_size := Vector2(22, 22)
	var corner_positions := [
		_book_panel.position + Vector2(4, 4),
		_book_panel.position + Vector2(book_size.x - corner_size.x - 4, 4),
		_book_panel.position + Vector2(4, book_size.y - corner_size.y - 4),
		_book_panel.position + book_size - corner_size - Vector2(4, 4),
	]
	for i in range(_corners.size()):
		_corners[i].size = corner_size
		_corners[i].position = corner_positions[i]

func _current_hero() -> Variant:
	return mission_state.units_by_id.get(current_hero_id) if mission_state != null else null

func _ability(spell_id: String) -> Variant:
	return mission_state.abilities_by_id.get(spell_id) if mission_state != null else null

func refresh() -> void:
	if not _built or mission_state == null:
		return
	if not party_has_caster(mission_state.party_units()):
		visible = false
		return
	if not caster_tabs(mission_state.party_units()).has(current_hero_id):
		current_hero_id = default_caster_tab(mission_state.party_units(), "")
	_title_label.text = tr("ui.spellbook.title")
	_close_x_button.tooltip_text = tr("ui.spellbook.close")
	_book_toggle_button.text = tr("ui.spellbook.book")
	_book_toggle_button.tooltip_text = tr("ui.spellbook.close")
	_close_button.text = tr("ui.spellbook.close")
	var hero = _current_hero()
	var known := known_spell_ids(hero)
	# Hero tabs (casters only).
	for child in _tabs_row.get_children():
		_tabs_row.remove_child(child)
		child.free()
	for hero_id in caster_tabs(mission_state.party_units()):
		var unit = mission_state.units_by_id.get(hero_id)
		var tab := _button(mission_view.localized_unit_name(unit), 15)
		tab.name = "SpellbookTab_" + hero_id
		tab.custom_minimum_size = Vector2(104, 48)
		_style_button(tab, hero_id == current_hero_id)
		tab.pressed.connect(_on_tab_pressed.bind(hero_id))
		_tabs_row.add_child(tab)
	# School bookmarks with learned/total counts; empty schools hidden.
	for child in _bookmarks_row.get_children():
		_bookmarks_row.remove_child(child)
		child.free()
	var counts := school_counts(known)
	for school in visible_schools(known):
		var pair: Array = counts[school]
		var bookmark := _button(tr("ui.spellbook.school_count") % [
			tr("ui.school.%s" % school), int(pair[0]), int(pair[1])], 14)
		bookmark.name = "SpellbookBookmark_" + school
		bookmark.custom_minimum_size = Vector2(0, 48)
		_style_button(bookmark, school == current_school)
		bookmark.pressed.connect(_on_bookmark_pressed.bind(school))
		_bookmarks_row.add_child(bookmark)
	_update_info()
	_rebuild_grid_if_needed(known)
	_update_description()
	_update_footer()
	update_dynamic()

func _update_info() -> void:
	var hero = _current_hero()
	if hero == null:
		_info_label.text = ""
		return
	_info_label.text = tr("ui.spellbook.header") % [
		mission_view.localized_unit_name(hero), learned_count(hero),
		SpellCatalogScript.SPELLS.size(),
		HeroClassesScript.effective_resource(hero),
		HeroClassesScript.effective_max_resource(hero)]

func _rebuild_grid_if_needed(known: Array[String]) -> void:
	var signature := "|".join([current_hero_id, current_school, TranslationServer.get_locale(),
		",".join(known), str(_grid.columns)])
	if signature == _grid_signature:
		return
	_grid_signature = signature
	for child in _grid.get_children():
		_grid.remove_child(child)
		child.free()
	_cell_buttons.clear()
	var narrow := size.x > 0.0 and size.x < 720.0
	var cell_size := Vector2(102, 108) if narrow else Vector2(100, 108)
	for spell_id in filter_spell_ids(current_school):
		var is_known := known.has(spell_id)
		var cell := Button.new()
		cell.name = "BookCell_" + spell_id
		cell.set_meta("spell_id", spell_id)
		cell.custom_minimum_size = cell_size
		cell.tooltip_text = mission_view.localized_ability_name(spell_id)
		_style_button(cell, spell_id == selected_spell_id)
		var icon = SpellIconScript.new()
		icon.name = "Icon"
		icon.position = Vector2((cell_size.x - 54.0) * 0.5, 5)
		icon.size = Vector2(54, 54)
		icon.setup(spell_id, school_of(spell_id), not is_known, spell_id == selected_spell_id)
		cell.add_child(icon)
		var badge := _label("", 12, Color8(245, 232, 200))
		badge.name = "Badge"
		badge.position = Vector2(cell_size.x - 30.0, 3)
		badge.size = Vector2(27, 20)
		badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var badge_style := _style(Color8(43, 32, 22, 225), Color8(168, 135, 79), 1, 6)
		badge.add_theme_stylebox_override("normal", badge_style)
		cell.add_child(badge)
		var overlay := _label("", 20, Color8(255, 240, 210))
		overlay.name = "Overlay"
		overlay.position = Vector2(0, 18)
		overlay.size = Vector2(cell_size.x, 30)
		overlay.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(overlay)
		var name_label := _label(mission_view.localized_ability_name(spell_id), 13)
		name_label.name = "Name"
		name_label.position = Vector2(3, 62)
		name_label.size = Vector2(cell_size.x - 6.0, 42)
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(name_label)
		cell.pressed.connect(_on_cell_pressed.bind(spell_id))
		_grid.add_child(cell)
		name_label.size = Vector2(cell_size.x - 6.0, 42)
		_cell_buttons[spell_id] = cell

## Mana badges / cooldown overlays / cast state, updated in place.
func update_dynamic() -> void:
	if not _built or mission_state == null or not visible:
		return
	var hero = _current_hero()
	if hero == null:
		return
	_update_info()
	var known := known_spell_ids(hero)
	for spell_id in _cell_buttons.keys():
		var cell: Button = _cell_buttons[spell_id]
		var ability = _ability(str(spell_id))
		if ability == null:
			continue
		var is_known := known.has(str(spell_id))
		var cooldown := int(hero.cooldowns_by_ability.get(str(spell_id), 0))
		var badge := cell.get_node_or_null("Badge") as Label
		if badge != null:
			badge.text = str(int(ability.resource_cost))
			var insufficient := is_known and HeroClassesScript.effective_resource(hero) < int(ability.resource_cost)
			badge.add_theme_color_override("font_color",
				Color8(255, 110, 90) if insufficient else Color8(245, 232, 200))
		var overlay := cell.get_node_or_null("Overlay") as Label
		if overlay != null:
			if not is_known:
				overlay.text = "🔒"
			elif cooldown > 0:
				overlay.text = tr("ui.spellbook.seconds") % cooldown_seconds(cooldown)
			else:
				overlay.text = ""
		var icon = cell.get_node_or_null("Icon")
		if icon != null:
			icon.set_icon_state(not is_known or cooldown > 0 or not hero.is_alive(),
				str(spell_id) == selected_spell_id)
		_style_button(cell, str(spell_id) == selected_spell_id)
	_update_cast_button()

func _update_description() -> void:
	var hero = _current_hero()
	var ability = _ability(selected_spell_id)
	if hero == null or ability == null:
		return
	var is_known := known_spell_ids(hero).has(selected_spell_id)
	_desc_icon.setup(selected_spell_id, school_of(selected_spell_id), not is_known, true)
	_desc_name.text = mission_view.localized_ability_name(selected_spell_id)
	_desc_meta.text = tr("ui.spellbook.meta") % [
		tr("ui.school.%s" % school_of(selected_spell_id)),
		int(ability.resource_cost), int(ability.range_cells),
		cooldown_seconds(int(ability.cooldown_ticks)),
		tr("ui.spellbook.target.%s" % str(ability.target_mode))]
	var description_key := "ability.%s.desc" % selected_spell_id
	var description := tr(description_key)
	_desc_text.text = description if description != description_key else mission_view.localized_ability_name(selected_spell_id)
	if is_known:
		_desc_requirement.text = ""
	else:
		var tier := tier_of(selected_spell_id)
		_desc_requirement.text = tr("ui.spellbook.locked_req") % [tier, requirement_chapter(tier)]
	_update_cast_button()

func _update_cast_button() -> void:
	var hero = _current_hero()
	var ability = _ability(selected_spell_id)
	if hero == null or ability == null or _cast_button == null:
		return
	var is_known := known_spell_ids(hero).has(selected_spell_id)
	var cooldown := int(hero.cooldowns_by_ability.get(selected_spell_id, 0))
	_cast_button.disabled = not is_known or not hero.is_alive() or cooldown > 0
	if not is_known:
		_cast_button.text = tr("ui.spellbook.cast_locked")
	elif cooldown > 0:
		_cast_button.text = tr("ui.spellbook.cast_cooldown") % cooldown_seconds(cooldown)
	elif HeroClassesScript.effective_resource(hero) < int(ability.resource_cost):
		_cast_button.text = tr("ui.spellbook.cast_insufficient") % int(ability.resource_cost)
	else:
		_cast_button.text = tr("ui.spellbook.cast")

func _update_footer() -> void:
	if simulation == null:
		return
	_autocast_button.text = tr("ui.order.autocast") % str(simulation.autocast_mode)
	var offensive_label := "off"
	if not str(simulation.offensive_autocast_spell).is_empty():
		offensive_label = "%s≥%d" % [
			mission_view.localized_ability_name(str(simulation.offensive_autocast_spell)),
			int(simulation.offensive_autocast_min_targets)]
	_offensive_button.text = tr("ui.order.offensive") % offensive_label

func _on_tab_pressed(hero_id: String) -> void:
	current_hero_id = hero_id
	var known := known_spell_ids(_current_hero())
	if not known.has(selected_spell_id):
		selected_spell_id = known[0] if not known.is_empty() else filter_spell_ids(current_school)[0]
	_grid_signature = ""
	call_deferred("refresh")

func _on_bookmark_pressed(school: String) -> void:
	current_school = school
	var spells := filter_spell_ids(school)
	if not spells.has(selected_spell_id):
		var known := known_spell_ids(_current_hero())
		selected_spell_id = spells[0]
		for spell_id in spells:
			if known.has(spell_id):
				selected_spell_id = spell_id
				break
	_grid_signature = ""
	call_deferred("refresh")

func _on_cell_pressed(spell_id: String) -> void:
	var now := Time.get_ticks_msec()
	var double_tap := spell_id == _last_tap_spell_id and now - _last_tap_msec <= 450
	_last_tap_spell_id = spell_id
	_last_tap_msec = now
	selected_spell_id = spell_id
	refresh()
	if double_tap:
		_on_cast_pressed()

func _on_cast_pressed() -> void:
	var hero = _current_hero()
	if hero == null or not known_spell_ids(hero).has(selected_spell_id):
		return
	if not hero.is_alive() or int(hero.cooldowns_by_ability.get(selected_spell_id, 0)) > 0:
		return
	cast_requested.emit(current_hero_id, selected_spell_id)
