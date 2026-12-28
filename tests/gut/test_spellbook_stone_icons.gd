extends GutTest

## Chunk 2 (web PR #24 + #26 parity): stone-tablet icons, spellbook
## gating/filter helpers, combat-row collapse state, and the live
## overlay/row wiring in the main scene.

const SpellIconScript = preload("res://presentation/spell_icon.gd")
const SpellbookOverlayScript = preload("res://presentation/spellbook_overlay.gd")
const SpellCatalogScript = preload("res://simulation/spell_catalog.gd")
const HeroClassesScript = preload("res://simulation/hero_classes.gd")
const MissionLoaderScript = preload("res://content/mission_loader.gd")
const MissionStateScript = preload("res://content/mission_state.gd")
const MainScene = preload("res://scenes/main.tscn")

func _mission(path: String) -> Variant:
	var loaded: Dictionary = MissionLoaderScript.load_fixture(path)
	assert_true(bool(loaded.get("ok", false)), "fixture loads: " + path)
	var state = MissionStateScript.new()
	assert_eq(state.configure(loaded.data), [], "mission configures: " + path)
	return state

func test_every_spell_and_technique_has_unique_motif() -> void:
	var ids := SpellIconScript.all_ability_ids()
	assert_eq(ids.size(), 34, "31 spells + 3 techniques")
	var motifs: Dictionary = {}
	for ability_id in ids:
		var motif := SpellIconScript.motif_for(ability_id)
		assert_false(motif.is_empty(), ability_id + " has a motif")
		assert_false(motifs.has(motif), motif + " is unique")
		motifs[motif] = ability_id
		var palette := SpellIconScript.palette_for(SpellIconScript.school_for(ability_id))
		var prims := SpellIconScript.motif_primitives(motif, palette)
		assert_gt(prims.size(), 1, ability_id + " motif draws shapes")
	for technique_id in HeroClassesScript.TECHNIQUE_IDS:
		assert_eq(SpellIconScript.school_for(str(technique_id)), "martial")
	assert_eq(SpellIconScript.school_for("fireball"), "fire")
	assert_eq(SpellIconScript.school_for("animate_dead"), "shadow")

func test_icon_texture_renders_and_disabled_differs() -> void:
	var texture := SpellIconScript.texture_for("fireball", 64)
	assert_true(texture != null)
	assert_eq(texture.get_width(), 64)
	var image := texture.get_image()
	var colors: Dictionary = {}
	for y in range(0, 64, 4):
		for x in range(0, 64, 4):
			colors[image.get_pixel(x, y).to_html()] = true
	assert_gt(colors.size(), 12, "stone tablet is not a flat fill")
	var disabled := SpellIconScript.texture_for("fireball", 64, true).get_image()
	assert_ne(disabled.get_pixel(32, 32).to_html(), image.get_pixel(32, 32).to_html(),
		"disabled state desaturates/darkens")

func test_book_gating_tabs_and_default() -> void:
	var state = _mission("res://content/fixtures/mission_11.json")
	var units: Array = state.party_units()
	var tabs := SpellbookOverlayScript.caster_tabs(units)
	assert_true(tabs.has("hero_lyra"))
	assert_true(tabs.has("hero_mira"), "cleric gets a tab")
	assert_false(tabs.has("hero_bram"), "warrior gets no tab")
	assert_false(tabs.has("hero_sella"), "ranger gets no tab")
	assert_true(SpellbookOverlayScript.party_has_caster(units))
	assert_eq(SpellbookOverlayScript.default_caster_tab(units, "hero_mira"), "hero_mira",
		"selected caster is the default tab")
	assert_eq(SpellbookOverlayScript.default_caster_tab(units, "hero_bram"), tabs[0],
		"non-caster selection falls back to first caster")
	var no_casters: Array = [state.units_by_id["hero_bram"], state.units_by_id["hero_sella"]]
	assert_false(SpellbookOverlayScript.party_has_caster(no_casters))
	assert_eq(SpellbookOverlayScript.default_caster_tab(no_casters, "hero_bram"), "")

func test_school_filter_counts_and_learned() -> void:
	var state = _mission("res://content/fixtures/mission_11.json")
	var lyra = state.units_by_id["hero_lyra"]
	var known := SpellbookOverlayScript.known_spell_ids(lyra)
	assert_eq(SpellbookOverlayScript.learned_count(lyra), known.size())
	for spell_id in known:
		assert_true(SpellCatalogScript.spell_ids().has(spell_id), "known are catalog spells")
		assert_false(HeroClassesScript.is_technique(spell_id), "techniques stay out of the book")
	var counts := SpellbookOverlayScript.school_counts(known)
	assert_eq(int(counts["all"][1]), 31)
	assert_eq(int(counts["all"][0]), known.size())
	var total := 0
	for school in SpellbookOverlayScript.SCHOOL_ORDER:
		total += int(counts[school][1])
		assert_eq(SpellbookOverlayScript.filter_spell_ids(school).size(), int(counts[school][1]))
	assert_eq(total, 31, "schools partition the catalog")
	assert_eq(SpellbookOverlayScript.filter_spell_ids("all").size(), 31)
	assert_eq(SpellbookOverlayScript.visible_schools(known).size(), 7, "All + 6 non-empty schools")
	assert_eq(SpellbookOverlayScript.cooldown_seconds(90), 5)
	assert_eq(SpellbookOverlayScript.cooldown_seconds(0), 0)
	assert_gt(SpellbookOverlayScript.requirement_chapter(5),
		SpellbookOverlayScript.requirement_chapter(1))

func test_combat_row_collapse_state() -> void:
	var expanded: Dictionary = SpellbookOverlayScript.combat_row_state(false, true, false)
	assert_true(bool(expanded.abilities_visible))
	assert_true(bool(expanded.book_visible))
	assert_false(bool(expanded.cancel_visible))
	var collapsed: Dictionary = SpellbookOverlayScript.combat_row_state(true, true, true)
	assert_false(bool(collapsed.abilities_visible), "collapse hides abilities")
	assert_true(bool(collapsed.book_visible), "collapse keeps the Book button")
	assert_true(bool(collapsed.cancel_visible), "collapse keeps cancel while targeting")
	var no_caster: Dictionary = SpellbookOverlayScript.combat_row_state(false, false, false)
	assert_false(bool(no_caster.book_visible), "no caster, no Book button")

func test_live_book_opens_casts_and_row_collapses() -> void:
	var original_locale := TranslationServer.get_locale()
	TranslationServer.set_locale("ru")
	var game := MainScene.instantiate()
	get_tree().root.add_child(game)
	await get_tree().process_frame
	TranslationServer.set_locale("ru")
	game.call("_refresh_localized_ui")
	game.set("is_simulation_running", false)
	var view = game.get("mission_view")
	view.select_unit("hero_lyra")
	await get_tree().process_frame
	var book_button: Button = game.get("book_button")
	assert_true(book_button != null and book_button.visible, "Book button shows with a caster in party")
	assert_eq(book_button.text, "Книга")
	var grid: GridContainer = game.get("spellbook_grid")
	var fireball_button: Button = grid.get_node_or_null("Spell_fireball")
	assert_true(fireball_button != null, "combat row carries Fireball icon button")
	if fireball_button != null:
		assert_eq((fireball_button.get_node("Name") as Label).text, "Огненный\nшар")
		assert_eq((fireball_button.get_node("Badge") as Label).text, "22", "mana badge")
		assert_true(fireball_button.get_node_or_null("Icon") != null, "stone icon present")
	# Collapse keeps Book, hides abilities; expand restores.
	(game.get("combat_collapse_button") as Button).pressed.emit()
	await get_tree().process_frame
	assert_true(bool(game.get("combat_row_collapsed")))
	assert_false((game.get("spellbook_scroll") as Control).visible)
	assert_true(book_button.visible, "Book survives collapse")
	(game.get("combat_collapse_button") as Button).pressed.emit()
	await get_tree().process_frame
	assert_true((game.get("spellbook_scroll") as Control).visible)
	# Open the book, check tabs/grid, cast via the description page.
	book_button.pressed.emit()
	await get_tree().process_frame
	var overlay = game.get("spellbook_overlay")
	assert_true(overlay.is_open(), "book opens")
	assert_eq(str(overlay.get("current_hero_id")), "hero_lyra")
	var book_grid: GridContainer = overlay.get("_grid")
	assert_true(book_grid.get_node_or_null("BookCell_fireball") != null, "known spell cell")
	assert_true(book_grid.get_node_or_null("BookCell_blizzard") != null, "locked spell cell shown")
	var blizzard_cell: Button = book_grid.get_node("BookCell_blizzard")
	assert_eq((blizzard_cell.get_node("Overlay") as Label).text, "🔒", "unlearned shows lock")
	(book_grid.get_node("BookCell_fireball") as Button).pressed.emit()
	await get_tree().process_frame
	assert_eq(str(overlay.get("selected_spell_id")), "fireball")
	(overlay.get("_cast_button") as Button).pressed.emit()
	await get_tree().process_frame
	assert_false(overlay.is_open(), "casting closes the book")
	assert_eq(str(view.get("selected_ability_id")), "fireball", "existing targeting armed")
	view.cancel_spell_targeting()
	# Double-tap a known cell casts (arms targeting) directly.
	book_button.pressed.emit()
	await get_tree().process_frame
	assert_true(overlay.is_open())
	var cell: Button = (overlay.get("_grid") as GridContainer).get_node("BookCell_fireball")
	cell.pressed.emit()
	cell.pressed.emit()
	await get_tree().process_frame
	assert_false(overlay.is_open(), "double-tap closes the book")
	assert_eq(str(view.get("selected_ability_id")), "fireball", "double-tap arms targeting")
	view.cancel_spell_targeting()
	# Martial technique row for a non-caster: cooldown badge, no spells.
	view.select_unit("hero_bram")
	await get_tree().process_frame
	var technique_button: Button = grid.get_node_or_null("Technique_power_strike")
	assert_true(technique_button != null, "Bram's technique is in the combat row")
	if technique_button != null:
		assert_true((technique_button.get_node("Badge") as Label).text.ends_with("с"),
			"technique badge shows cooldown seconds")
	assert_true(grid.get_node_or_null("Spell_fireball") == null, "non-caster row has no spells")
	view.select_unit("hero_lyra")
	await get_tree().process_frame
	# Esc closes; hotkeys are swallowed while open.
	book_button.pressed.emit()
	await get_tree().process_frame
	assert_true(overlay.is_open())
	var space := InputEventKey.new()
	space.keycode = KEY_SPACE
	space.pressed = true
	game.call("_input", space)
	assert_true(overlay.is_open(), "space does not close or pause through the book")
	assert_false(bool(game.get("is_simulation_running")))
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	game.call("_input", escape)
	assert_false(overlay.is_open(), "Esc closes the book")
	game.queue_free()
	await get_tree().process_frame
	TranslationServer.set_locale(original_locale)
