class_name UiTheme
extends RefCounted

## Single design system for the whole game UI: old stone, brass,
## parchment and warm lantern light, with modern typography,
## spacing, radii and button states. Every screen builds its
## controls from this theme (applied to the root window in
## app/main.gd) instead of one-off coloured plaques.
## Palette and usage rules are documented in docs/UI_DESIGN.md.
##
## Fonts: no binary font is committed. The engine fallback font
## (full Cyrillic coverage) is shaped with FontVariation embolden
## and letter spacing, so EN and RU share one modern type system.

# --- Palette tokens -------------------------------------------------
const INK := Color8(61, 43, 24) ## primary text on parchment
const INK_SOFT := Color8(107, 81, 54) ## secondary text on parchment
const INK_FAINT := Color8(150, 128, 99) ## captions / disabled on parchment
const PARCHMENT := Color8(246, 231, 195)
const PARCHMENT_LIGHT := Color8(253, 243, 216)
const PARCHMENT_DEEP := Color8(236, 217, 171)
const BRASS := Color8(185, 138, 62)
const BRASS_DARK := Color8(146, 106, 44)
const BRASS_BRIGHT := Color8(227, 185, 89)
const GOLD_GLOW := Color8(255, 217, 122)
const STONE := Color8(74, 64, 56)
const STONE_DEEP := Color8(51, 43, 36)
const STONE_LIGHT := Color8(93, 81, 69)
const CREAM := Color8(255, 246, 221) ## primary text on stone/dark
const CREAM_SOFT := Color8(216, 201, 168) ## secondary text on dark
const LEAF := Color8(95, 127, 62)
const LEAF_BRIGHT := Color8(122, 162, 77)
const BERRY := Color8(192, 82, 63) ## health / danger, warm not bloody
const SKY := Color8(77, 143, 196) ## mana
const SHADOW := Color(0.16, 0.10, 0.04, 0.38)

# --- Shape / spacing tokens ----------------------------------------
const RADIUS_WINDOW := 18
const RADIUS_CARD := 14
const RADIUS_BUTTON := 12
const RADIUS_CHIP := 999
const SPACE_XS := 4
const SPACE_S := 8
const SPACE_M := 12
const SPACE_L := 18
const SPACE_XL := 26
const MIN_TAP := 44.0 ## minimum touch target, px

# --- Type scale ------------------------------------------------------
const FONT_TITLE := 32
const FONT_HEADING := 19
const FONT_BODY := 16
const FONT_CAPTION := 13
const FONT_EYEBROW := 13


static func heading_font() -> FontVariation:
	var font := FontVariation.new()
	font.base_font = ThemeDB.fallback_font
	font.variation_embolden = 0.55
	return font


static func strong_font() -> FontVariation:
	var font := FontVariation.new()
	font.base_font = ThemeDB.fallback_font
	font.variation_embolden = 0.35
	return font


static func eyebrow_font() -> FontVariation:
	var font := FontVariation.new()
	font.base_font = ThemeDB.fallback_font
	font.variation_embolden = 0.45
	font.spacing_glyph = 2
	return font


## Flat stylebox with the shared depth language: soft warm shadow,
## brass-tinted border, generous radius, anti-aliased corners.
static func panel_style(
		bg: Color,
		border: Color,
		radius: int = RADIUS_CARD,
		border_width: int = 2,
		shadow_size: int = 6,
		shadow_offset_y: int = 3) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(radius)
	style.anti_aliasing = true
	if shadow_size > 0:
		style.shadow_color = SHADOW
		style.shadow_size = shadow_size
		style.shadow_offset = Vector2(0.0, float(shadow_offset_y))
	style.content_margin_left = float(SPACE_L)
	style.content_margin_right = float(SPACE_L)
	style.content_margin_top = float(SPACE_M)
	style.content_margin_bottom = float(SPACE_M)
	return style


static func _button_style(bg: Color, border: Color, shadow_size: int = 5) -> StyleBoxFlat:
	var style := panel_style(bg, border, RADIUS_BUTTON, 2, shadow_size, 2)
	style.content_margin_left = 16.0
	style.content_margin_right = 16.0
	style.content_margin_top = 10.0
	style.content_margin_bottom = 10.0
	return style


static func _focus_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.draw_center = false
	style.border_color = GOLD_GLOW
	style.set_border_width_all(3)
	style.set_corner_radius_all(RADIUS_BUTTON + 2)
	style.anti_aliasing = true
	style.expand_margin_left = 2.0
	style.expand_margin_top = 2.0
	style.expand_margin_right = 2.0
	style.expand_margin_bottom = 2.0
	return style


static func _apply_button_variant(
		theme: Theme,
		variant: StringName,
		bg: Color,
		bg_hover: Color,
		bg_pressed: Color,
		border: Color,
		font_color: Color,
		font_hover: Color) -> void:
	if variant != &"":
		theme.set_type_variation(variant, &"Button")
	var type_name: StringName = variant if variant != &"" else &"Button"
	theme.set_stylebox(&"normal", type_name, _button_style(bg, border))
	theme.set_stylebox(&"hover", type_name, _button_style(bg_hover, BRASS_BRIGHT, 7))
	# Pressed sits flatter: smaller shadow reads as pushed in.
	theme.set_stylebox(&"pressed", type_name, _button_style(bg_pressed, BRASS_DARK, 1))
	var disabled_bg := bg.lerp(STONE_LIGHT, 0.45)
	disabled_bg.a = 0.75
	theme.set_stylebox(&"disabled", type_name, _button_style(disabled_bg, INK_FAINT, 0))
	theme.set_stylebox(&"focus", type_name, _focus_style())
	theme.set_color(&"font_color", type_name, font_color)
	theme.set_color(&"font_hover_color", type_name, font_hover)
	theme.set_color(&"font_pressed_color", type_name, font_color)
	theme.set_color(&"font_focus_color", type_name, font_hover)
	theme.set_color(&"font_disabled_color", type_name, INK_FAINT)
	theme.set_color(&"icon_normal_color", type_name, font_color)
	theme.set_color(&"icon_hover_color", type_name, font_hover)
	theme.set_color(&"icon_pressed_color", type_name, font_color)
	theme.set_color(&"icon_disabled_color", type_name, INK_FAINT)
	theme.set_constant(&"h_separation", type_name, SPACE_S)
	theme.set_font(&"font", type_name, strong_font())
	theme.set_font_size(&"font_size", type_name, FONT_BODY)


static func _apply_label_variant(
		theme: Theme,
		variant: StringName,
		color: Color,
		font_size: int,
		font: Font = null,
		strip: StyleBoxFlat = null) -> void:
	if variant != &"":
		theme.set_type_variation(variant, &"Label")
	var type_name: StringName = variant if variant != &"" else &"Label"
	theme.set_color(&"font_color", type_name, color)
	theme.set_font_size(&"font_size", type_name, font_size)
	if font != null:
		theme.set_font(&"font", type_name, font)
	if strip != null:
		theme.set_stylebox(&"normal", type_name, strip)
	theme.set_constant(&"line_spacing", type_name, 4)


static func _bar_style(fill: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.set_corner_radius_all(6)
	style.anti_aliasing = true
	return style


static func _apply_bar_variant(theme: Theme, variant: StringName, fill: Color) -> void:
	if variant != &"":
		theme.set_type_variation(variant, &"ProgressBar")
	var type_name: StringName = variant if variant != &"" else &"ProgressBar"
	var background := StyleBoxFlat.new()
	background.bg_color = Color8(43, 35, 27, 235)
	background.border_color = Color(0, 0, 0, 0.35)
	background.set_border_width_all(1)
	background.set_corner_radius_all(6)
	background.anti_aliasing = true
	theme.set_stylebox(&"background", type_name, background)
	theme.set_stylebox(&"fill", type_name, _bar_style(fill))


static func build_theme() -> Theme:
	var theme := Theme.new()
	theme.default_font = ThemeDB.fallback_font
	theme.default_font_size = FONT_BODY

	# --- Panels -----------------------------------------------------
	# Base PanelContainer is a parchment card; WindowPanel is the
	# big framed sheet, HudPanel the dark stone plate over the world.
	var card := panel_style(PARCHMENT_LIGHT, Color8(214, 188, 138), RADIUS_CARD, 1, 3, 2)
	theme.set_stylebox(&"panel", &"PanelContainer", card)

	theme.set_type_variation(&"WindowPanel", &"PanelContainer")
	var window_panel := panel_style(PARCHMENT, BRASS, RADIUS_WINDOW, 2, 14, 6)
	window_panel.content_margin_left = 0.0
	window_panel.content_margin_right = 0.0
	window_panel.content_margin_top = 0.0
	window_panel.content_margin_bottom = 0.0
	theme.set_stylebox(&"panel", &"WindowPanel", window_panel)

	theme.set_type_variation(&"HudPanel", &"PanelContainer")
	var hud := panel_style(Color(STONE_DEEP, 0.94), BRASS_DARK, RADIUS_CARD, 2, 8, 4)
	hud.content_margin_left = float(SPACE_S)
	hud.content_margin_right = float(SPACE_S)
	hud.content_margin_top = float(SPACE_XS + 2)
	hud.content_margin_bottom = float(SPACE_XS + 2)
	theme.set_stylebox(&"panel", &"HudPanel", hud)

	theme.set_type_variation(&"CardPanel", &"PanelContainer")
	theme.set_stylebox(&"panel", &"CardPanel", card.duplicate())

	# Plain Panel (dialogue, objective tracker, frames).
	theme.set_stylebox(&"panel", &"Panel", hud.duplicate())
	theme.set_type_variation(&"ParchmentPanel", &"Panel")
	theme.set_stylebox(&"panel", &"ParchmentPanel", panel_style(Color(PARCHMENT, 0.97), BRASS, RADIUS_CARD, 2, 8, 4))

	# --- Labels -------------------------------------------------------
	_apply_label_variant(theme, &"", INK, FONT_BODY)
	_apply_label_variant(theme, &"Title", INK, FONT_TITLE, heading_font())
	_apply_label_variant(theme, &"Heading", INK, FONT_HEADING, heading_font())
	_apply_label_variant(theme, &"Ink", INK, FONT_BODY)
	_apply_label_variant(theme, &"Caption", INK_SOFT, FONT_CAPTION)
	_apply_label_variant(theme, &"Eyebrow", BRASS_DARK, FONT_EYEBROW, eyebrow_font())
	_apply_label_variant(theme, &"OnDark", CREAM, FONT_BODY)
	_apply_label_variant(theme, &"OnDarkHeading", CREAM, FONT_HEADING, heading_font())
	_apply_label_variant(theme, &"OnDarkCaption", CREAM_SOFT, FONT_CAPTION)
	# Ribbon keeps its historic name (many screens use it) but is now
	# a calm section heading: brass-tinted strip, accent edge, ink text.
	var ribbon := StyleBoxFlat.new()
	ribbon.bg_color = Color(BRASS, 0.16)
	ribbon.border_color = BRASS
	ribbon.border_width_left = 4
	ribbon.set_corner_radius_all(8)
	ribbon.anti_aliasing = true
	ribbon.content_margin_left = 12.0
	ribbon.content_margin_right = 12.0
	ribbon.content_margin_top = 6.0
	ribbon.content_margin_bottom = 6.0
	_apply_label_variant(theme, &"Ribbon", INK, FONT_HEADING - 2, heading_font(), ribbon)
	# Nameplate: dark chip with warm gold text (selected hero, badges).
	var nameplate := StyleBoxFlat.new()
	nameplate.bg_color = Color(STONE_DEEP, 0.92)
	nameplate.border_color = BRASS_DARK
	nameplate.set_border_width_all(1)
	nameplate.set_corner_radius_all(9)
	nameplate.anti_aliasing = true
	nameplate.content_margin_left = 12.0
	nameplate.content_margin_right = 12.0
	nameplate.content_margin_top = 6.0
	nameplate.content_margin_bottom = 6.0
	_apply_label_variant(theme, &"Nameplate", GOLD_GLOW, FONT_BODY, strong_font(), nameplate)

	# --- Buttons ------------------------------------------------------
	_apply_button_variant(theme, &"",
		PARCHMENT_LIGHT, Color8(255, 248, 228), PARCHMENT_DEEP,
		Color8(196, 164, 106), INK, Color8(46, 32, 17))
	_apply_button_variant(theme, &"SecondaryButton",
		PARCHMENT_LIGHT, Color8(255, 248, 228), PARCHMENT_DEEP,
		Color8(196, 164, 106), INK, Color8(46, 32, 17))
	# Primary: warm lantern gold, the one main action per screen.
	_apply_button_variant(theme, &"PrimaryButton",
		Color8(196, 138, 52), Color8(214, 156, 66), Color8(168, 114, 40),
		BRASS_DARK, Color8(255, 248, 230), Color8(255, 252, 240))
	theme.set_font(&"font", &"PrimaryButton", heading_font())
	theme.set_font_size(&"font_size", &"PrimaryButton", FONT_HEADING - 1)
	# IconButton: dark stone plate for HUD icon actions.
	_apply_button_variant(theme, &"IconButton",
		Color(STONE, 0.96), STONE_LIGHT, STONE_DEEP,
		BRASS_DARK, CREAM, GOLD_GLOW)
	# Icon buttons are compact plates: tighter content margins so a
	# 48 px menu button stays 48 px.
	for state in [&"normal", &"hover", &"pressed", &"disabled"]:
		var icon_style := theme.get_stylebox(state, &"IconButton") as StyleBoxFlat
		icon_style.content_margin_left = 8.0
		icon_style.content_margin_right = 8.0
		icon_style.content_margin_top = 6.0
		icon_style.content_margin_bottom = 6.0
	# GhostButton: quiet outline action on dark backgrounds.
	_apply_button_variant(theme, &"GhostButton",
		Color(0, 0, 0, 0.18), Color(0, 0, 0, 0.30), Color(0, 0, 0, 0.42),
		BRASS, CREAM, GOLD_GLOW)
	_apply_button_variant(theme, &"DangerButton",
		BERRY, Color8(206, 98, 78), Color8(166, 68, 54),
		Color8(140, 56, 44), CREAM, Color8(255, 252, 240))

	# OptionButton shares the parchment button language.
	for state in [&"normal", &"hover", &"pressed", &"disabled", &"focus"]:
		theme.set_stylebox(state, &"OptionButton", theme.get_stylebox(state, &"Button"))
	for color_name in [&"font_color", &"font_hover_color", &"font_pressed_color",
			&"font_focus_color", &"font_disabled_color"]:
		theme.set_color(color_name, &"OptionButton", theme.get_color(color_name, &"Button"))
	theme.set_font(&"font", &"OptionButton", strong_font())
	theme.set_font_size(&"font_size", &"OptionButton", FONT_BODY)

	# --- Bars, separators, inputs ------------------------------------
	_apply_bar_variant(theme, &"", LEAF_BRIGHT)
	_apply_bar_variant(theme, &"RedBar", BERRY)
	_apply_bar_variant(theme, &"BlueBar", SKY)
	_apply_bar_variant(theme, &"GoldBar", BRASS_BRIGHT)

	for separator_type in [&"HSeparator", &"VSeparator"]:
		var line := StyleBoxFlat.new()
		line.bg_color = Color(BRASS, 0.55)
		line.set_corner_radius_all(2)
		line.anti_aliasing = true
		if separator_type == &"HSeparator":
			line.content_margin_top = 1.0
			line.content_margin_bottom = 1.0
		else:
			line.content_margin_left = 1.0
			line.content_margin_right = 1.0
		theme.set_stylebox(&"separator", separator_type, line)
		theme.set_constant(&"separation", separator_type, SPACE_M)

	var line_edit := panel_style(Color(STONE_DEEP, 0.95), BRASS_DARK, 10, 1, 0)
	line_edit.content_margin_left = 12.0
	line_edit.content_margin_right = 12.0
	line_edit.content_margin_top = 8.0
	line_edit.content_margin_bottom = 8.0
	theme.set_stylebox(&"normal", &"LineEdit", line_edit)
	var line_edit_focus := line_edit.duplicate() as StyleBoxFlat
	line_edit_focus.border_color = GOLD_GLOW
	line_edit_focus.set_border_width_all(2)
	theme.set_stylebox(&"focus", &"LineEdit", line_edit_focus)
	theme.set_color(&"font_color", &"LineEdit", CREAM)
	theme.set_color(&"font_placeholder_color", &"LineEdit", CREAM_SOFT)
	theme.set_color(&"caret_color", &"LineEdit", GOLD_GLOW)
	theme.set_font_size(&"font_size", &"LineEdit", FONT_BODY)

	for check_type in [&"CheckBox", &"CheckButton"]:
		theme.set_color(&"font_color", check_type, INK)
		theme.set_color(&"font_hover_color", check_type, INK)
		theme.set_color(&"font_disabled_color", check_type, INK_FAINT)
		theme.set_font_size(&"font_size", check_type, FONT_BODY)

	# --- Menus, tooltips, scrollbars, dialogs -------------------------
	var popup := panel_style(PARCHMENT_LIGHT, BRASS, RADIUS_CARD, 2, 10, 5)
	popup.content_margin_left = 6.0
	popup.content_margin_right = 6.0
	popup.content_margin_top = 6.0
	popup.content_margin_bottom = 6.0
	theme.set_stylebox(&"panel", &"PopupMenu", popup)
	var popup_hover := StyleBoxFlat.new()
	popup_hover.bg_color = Color(BRASS, 0.28)
	popup_hover.set_corner_radius_all(8)
	popup_hover.anti_aliasing = true
	theme.set_stylebox(&"hover", &"PopupMenu", popup_hover)
	theme.set_color(&"font_color", &"PopupMenu", INK)
	theme.set_color(&"font_hover_color", &"PopupMenu", INK)
	theme.set_color(&"font_disabled_color", &"PopupMenu", INK_FAINT)
	theme.set_font_size(&"font_size", &"PopupMenu", FONT_BODY)

	var tooltip := panel_style(Color(STONE_DEEP, 0.97), BRASS_DARK, 10, 1, 6, 3)
	tooltip.content_margin_left = 12.0
	tooltip.content_margin_right = 12.0
	tooltip.content_margin_top = 8.0
	tooltip.content_margin_bottom = 8.0
	theme.set_stylebox(&"panel", &"TooltipPanel", tooltip)
	theme.set_color(&"font_color", &"TooltipLabel", CREAM)
	theme.set_font_size(&"font_size", &"TooltipLabel", FONT_CAPTION + 1)

	for bar_type in [&"VScrollBar", &"HScrollBar"]:
		var track := StyleBoxFlat.new()
		track.bg_color = Color(0, 0, 0, 0.14)
		track.set_corner_radius_all(5)
		theme.set_stylebox(&"scroll", bar_type, track)
		var grabber := StyleBoxFlat.new()
		grabber.bg_color = Color(BRASS, 0.75)
		grabber.set_corner_radius_all(5)
		grabber.anti_aliasing = true
		theme.set_stylebox(&"grabber", bar_type, grabber)
		var grabber_hover := grabber.duplicate() as StyleBoxFlat
		grabber_hover.bg_color = BRASS_BRIGHT
		theme.set_stylebox(&"grabber_highlight", bar_type, grabber_hover)
		theme.set_stylebox(&"grabber_pressed", bar_type, grabber_hover.duplicate())

	for dialog_type in [&"AcceptDialog", &"ConfirmationDialog"]:
		var dialog_panel := panel_style(PARCHMENT, BRASS, RADIUS_WINDOW, 2, 14, 6)
		theme.set_stylebox(&"panel", dialog_type, dialog_panel)
		theme.set_color(&"title_color", dialog_type, INK)
		theme.set_font(&"title_font", dialog_type, heading_font())
		theme.set_font_size(&"title_font_size", dialog_type, FONT_HEADING)

	return theme
