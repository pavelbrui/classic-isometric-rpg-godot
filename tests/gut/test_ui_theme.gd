extends GutTest

const UiThemeScript = preload("res://presentation/ui_theme.gd")

func test_theme_defines_design_system_variations() -> void:
	var theme: Theme = UiThemeScript.build_theme()
	for variant in [&"WindowPanel", &"HudPanel", &"CardPanel"]:
		assert_true(theme.has_stylebox(&"panel", variant), "panel variation %s" % variant)
		assert_true(theme.get_stylebox(&"panel", variant) is StyleBoxFlat)
	for variant in [&"PrimaryButton", &"SecondaryButton", &"IconButton", &"GhostButton", &"DangerButton"]:
		assert_true(theme.has_stylebox(&"normal", variant), "button variation %s" % variant)
		for state in [&"normal", &"hover", &"pressed", &"disabled", &"focus"]:
			assert_true(theme.get_stylebox(state, variant) is StyleBoxFlat, "%s %s" % [variant, state])
	for variant in [&"Title", &"Heading", &"Ribbon", &"Eyebrow", &"Caption", &"Nameplate", &"OnDark"]:
		assert_true(theme.has_font_size(&"font_size", variant), "label variation %s" % variant)

func test_button_states_and_primary_are_distinct() -> void:
	var theme: Theme = UiThemeScript.build_theme()
	var primary := theme.get_stylebox(&"normal", &"PrimaryButton") as StyleBoxFlat
	var secondary := theme.get_stylebox(&"normal", &"SecondaryButton") as StyleBoxFlat
	var hover := theme.get_stylebox(&"hover", &"PrimaryButton") as StyleBoxFlat
	var pressed := theme.get_stylebox(&"pressed", &"PrimaryButton") as StyleBoxFlat
	assert_ne(primary.bg_color, secondary.bg_color, "primary gold differs from parchment")
	assert_ne(primary.bg_color, hover.bg_color, "hover brightens")
	assert_lt(pressed.shadow_size, primary.shadow_size, "pressed sits flatter")
	assert_gte(primary.corner_radius_top_left, 10, "modern radius")

func test_type_hierarchy_and_window_depth() -> void:
	var theme: Theme = UiThemeScript.build_theme()
	assert_gt(theme.get_font_size(&"font_size", &"Title"), theme.get_font_size(&"font_size", &"Heading"))
	assert_gt(theme.get_font_size(&"font_size", &"Heading"), theme.get_font_size(&"font_size", &"Label"))
	assert_gt(theme.get_font_size(&"font_size", &"Label"), theme.get_font_size(&"font_size", &"Caption"))
	var window_panel := theme.get_stylebox(&"panel", &"WindowPanel") as StyleBoxFlat
	assert_gt(window_panel.shadow_size, 0, "window panel casts a soft shadow")
	assert_gte(window_panel.corner_radius_top_left, 14)
