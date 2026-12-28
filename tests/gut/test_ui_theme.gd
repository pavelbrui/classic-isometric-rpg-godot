extends GutTest

const UiThemeScript = preload("res://presentation/ui_theme.gd")

func test_theme_defines_design_system_variations() -> void:
	var theme: Theme = UiThemeScript.build_theme()
	# Original vibe: windows/HUD are carved-frame textures, cards flat.
	for variant in [&"WindowPanel", &"HudPanel"]:
		assert_true(theme.get_stylebox(&"panel", variant) is StyleBoxTexture,
			"%s is a carved frame" % variant)
	assert_true(theme.get_stylebox(&"panel", &"CardPanel") is StyleBoxFlat)
	for variant in [&"PrimaryButton", &"SecondaryButton", &"IconButton", &"GhostButton", &"DangerButton"]:
		assert_true(theme.has_stylebox(&"normal", variant), "button variation %s" % variant)
		for state in [&"normal", &"hover", &"pressed", &"disabled", &"focus"]:
			assert_not_null(theme.get_stylebox(state, variant), "%s %s" % [variant, state])
	for variant in [&"Title", &"Heading", &"Ribbon", &"Eyebrow", &"Caption", &"Nameplate", &"OnDark"]:
		assert_true(theme.has_font_size(&"font_size", variant), "label variation %s" % variant)

func test_primary_is_deep_red_leather_and_states_differ() -> void:
	var theme: Theme = UiThemeScript.build_theme()
	var primary := theme.get_stylebox(&"normal", &"PrimaryButton")
	var hover := theme.get_stylebox(&"hover", &"PrimaryButton")
	assert_true(primary is StyleBoxTexture, "primary is framed leather")
	assert_ne((primary as StyleBoxTexture).texture, (hover as StyleBoxTexture).texture,
		"hover brightens the leather")
	assert_lt(UiThemeScript.RADIUS_BUTTON, 8, "carved corners, not app pills")
	assert_eq(UiThemeScript.DEEP_RED, Color8(122, 32, 30))

func test_type_hierarchy_and_frame_margins() -> void:
	var theme: Theme = UiThemeScript.build_theme()
	assert_gt(theme.get_font_size(&"font_size", &"Title"), theme.get_font_size(&"font_size", &"Heading"))
	assert_gt(theme.get_font_size(&"font_size", &"Heading"), theme.get_font_size(&"font_size", &"Label"))
	assert_gt(theme.get_font_size(&"font_size", &"Label"), theme.get_font_size(&"font_size", &"Caption"))
	var window_panel := theme.get_stylebox(&"panel", &"WindowPanel") as StyleBoxTexture
	assert_gte(window_panel.texture_margin_left, 24.0, "frame keeps its carved border")
	assert_not_null(window_panel.texture)
