class_name UiTheme
extends RefCounted

## Single design system for the whole game UI, in the vibe of the
## original Allods / Rage of Mages: dark carved wood and stone
## frames with brass corners, parchment with dark ink, deep
## dark-red and old gold, oval portraits, painterly grain instead
## of flat app fills. Frames are generated procedurally below
## (nine-patch textures drawn in code); no original assets are
## used. Rules: docs/UI_DESIGN.md, section "Вайб оригинала".
##
## Fonts: no binary font is committed. Display type uses a system
## serif stack (Georgia/PT Serif/Times, full Cyrillic on device),
## body text the engine fallback, both shaped with FontVariation.

# --- Palette tokens -------------------------------------------------
const INK := Color8(61, 43, 24) ## primary text on parchment
const INK_SOFT := Color8(107, 81, 54) ## secondary text on parchment
const INK_FAINT := Color8(150, 128, 99) ## captions / disabled on parchment
const PARCHMENT := Color8(238, 216, 170)
const PARCHMENT_LIGHT := Color8(246, 229, 190)
const PARCHMENT_DEEP := Color8(222, 194, 140)
const BRASS := Color8(185, 138, 62)
const BRASS_DARK := Color8(146, 106, 44)
const BRASS_BRIGHT := Color8(227, 185, 89)
const GOLD_GLOW := Color8(255, 217, 122)
const STONE := Color8(66, 52, 40)
const STONE_DEEP := Color8(40, 30, 22)
const STONE_LIGHT := Color8(92, 72, 52)
const CREAM := Color8(255, 246, 221) ## primary text on stone/dark
const CREAM_SOFT := Color8(216, 201, 168) ## secondary text on dark
const LEAF := Color8(95, 127, 62)
const LEAF_BRIGHT := Color8(122, 162, 77)
const BERRY := Color8(192, 82, 63) ## health / danger, warm not bloody
const SKY := Color8(77, 143, 196) ## mana
const SHADOW := Color(0.16, 0.10, 0.04, 0.38)
const DEEP_RED := Color8(122, 32, 30) ## original banner / primary leather
const DEEP_RED_LIGHT := Color8(146, 44, 38)
const DEEP_RED_DARK := Color8(92, 24, 24)
const OLD_GOLD := Color8(198, 154, 74)
const WOOD := Color8(74, 50, 32)
const WOOD_DARK := Color8(48, 32, 20)
const WOOD_LIGHT := Color8(104, 72, 44)

# --- Shape / spacing tokens ----------------------------------------
const RADIUS_WINDOW := 6
const RADIUS_CARD := 4
const RADIUS_BUTTON := 4
const RADIUS_CHIP := 4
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


static func _serif_font() -> SystemFont:
	var font := SystemFont.new()
	font.font_names = PackedStringArray([
		"Georgia", "PT Serif", "Times New Roman", "Noto Serif",
		"DejaVu Serif", "serif"])
	font.allow_system_fallback = true
	return font


static func heading_font() -> FontVariation:
	var font := FontVariation.new()
	font.base_font = _serif_font()
	font.variation_embolden = 0.35
	return font


static func strong_font() -> FontVariation:
	var font := FontVariation.new()
	font.base_font = ThemeDB.fallback_font
	font.variation_embolden = 0.22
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
	style.set_corner_radius_all(2)
	style.anti_aliasing = true
	return style


static func _apply_bar_variant(theme: Theme, variant: StringName, fill: Color) -> void:
	if variant != &"":
		theme.set_type_variation(variant, &"ProgressBar")
	var type_name: StringName = variant if variant != &"" else &"ProgressBar"
	var background := StyleBoxFlat.new()
	background.bg_color = Color8(43, 35, 27, 235)
	background.border_color = OLD_GOLD
	background.set_border_width_all(1)
	background.set_corner_radius_all(2)
	background.anti_aliasing = true
	theme.set_stylebox(&"background", type_name, background)
	theme.set_stylebox(&"fill", type_name, _bar_style(fill))


# --- Procedural carved frames (original vibe) -----------------------
# Nine-patch textures drawn in code: dark wood planks with grain,
# brass corner plates with rivets, parchment/stone centre with
# stains. No original-game assets; composition/materials only.

static var _frame_cache: Dictionary = {}


static func _noise(x: int, y: int, seed_value: int) -> float:
	var n := (x * 374761393 + y * 668265263 + seed_value * 974711) & 0x7fffffff
	n = (n ^ (n >> 13)) * 1274126177 & 0x7fffffff
	return float(n & 1023) / 1023.0


static func frame_texture(kind: String) -> ImageTexture:
	if _frame_cache.has(kind):
		return _frame_cache[kind]
	var size := 128
	var frame := 26
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var centre := PARCHMENT
	var wood := WOOD
	var seed_value := 7
	match kind:
		"parchment":
			centre = PARCHMENT
		"dark":
			centre = Color8(52, 40, 30)
			seed_value = 13
		"red":
			centre = DEEP_RED
			seed_value = 21
		"red_hover":
			centre = DEEP_RED_LIGHT
			seed_value = 21
		"gold":
			centre = Color8(172, 124, 52)
			seed_value = 31
	for y in range(size):
		for x in range(size):
			var edge := mini(mini(x, y), mini(size - 1 - x, size - 1 - y))
			var grain := _noise(x, y, seed_value)
			var col: Color
			if edge < frame:
				# Carved wood plank frame with grain streaks.
				var streak := 0.82 + 0.30 * sin(float(x + y * 3) * 0.55 + grain * 2.0)
				col = wood * streak
				if edge < 3 or edge == frame - 2:
					col = WOOD_DARK
				elif edge == frame - 5:
					col = OLD_GOLD * (0.75 + grain * 0.3)
				# Brass corner plates with rivets.
				var cx := x if x < size / 2 else size - 1 - x
				var cy := y if y < size / 2 else size - 1 - y
				if cx < 30 and cy < 30 and cx + cy < 38:
					col = OLD_GOLD * (0.72 + grain * 0.35)
					if (cx - 9) * (cx - 9) + (cy - 9) * (cy - 9) <= 7:
						col = Color8(84, 60, 28)
			else:
				# Painterly centre: stains, fibres, vignette.
				var stain := 0.94 + grain * 0.09
				var blotch := sin(float(x) * 0.045 + float(seed_value)) * cos(float(y) * 0.05)
				stain += blotch * 0.025
				col = centre * stain
				if edge == frame:
					col = centre.darkened(0.28)
			img.set_pixel(x, y, col)
	var tex := ImageTexture.create_from_image(img)
	_frame_cache[kind] = tex
	return tex


static func frame_style(kind: String, content: float = 18.0) -> StyleBoxTexture:
	var style := StyleBoxTexture.new()
	style.texture = frame_texture(kind)
	style.texture_margin_left = 30.0
	style.texture_margin_right = 30.0
	style.texture_margin_top = 30.0
	style.texture_margin_bottom = 30.0
	style.content_margin_left = content
	style.content_margin_right = content
	style.content_margin_top = content * 0.75
	style.content_margin_bottom = content * 0.75
	style.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT
	style.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT
	return style


static func build_theme() -> Theme:
	var theme := Theme.new()
	theme.default_font = ThemeDB.fallback_font
	theme.default_font_size = FONT_BODY

	# --- Panels -----------------------------------------------------
	# Base PanelContainer is a parchment card; WindowPanel is the
	# big framed sheet, HudPanel the dark stone plate over the world.
	var card := panel_style(PARCHMENT_LIGHT, Color8(160, 124, 72), RADIUS_CARD, 2, 3, 2)
	theme.set_stylebox(&"panel", &"PanelContainer", card)

	# Window: parchment sheet in a carved wooden frame with brass
	# corners, as in the original.
	theme.set_type_variation(&"WindowPanel", &"PanelContainer")
	theme.set_stylebox(&"panel", &"WindowPanel", frame_style("parchment", 10.0))

	# HUD plate: dark carved beam over the world.
	theme.set_type_variation(&"HudPanel", &"PanelContainer")
	var hud := frame_style("dark", 14.0)
	hud.content_margin_top = 10.0
	hud.content_margin_bottom = 10.0
	theme.set_stylebox(&"panel", &"HudPanel", hud)

	theme.set_type_variation(&"CardPanel", &"PanelContainer")
	theme.set_stylebox(&"panel", &"CardPanel", card.duplicate())

	# Plain Panel (dialogue, objective tracker, frames).
	theme.set_stylebox(&"panel", &"Panel", frame_style("dark", 14.0))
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
	ribbon.bg_color = DEEP_RED
	ribbon.border_color = OLD_GOLD
	ribbon.set_border_width_all(1)
	ribbon.set_corner_radius_all(3)
	ribbon.anti_aliasing = true
	ribbon.content_margin_left = 12.0
	ribbon.content_margin_right = 12.0
	ribbon.content_margin_top = 6.0
	ribbon.content_margin_bottom = 6.0
	_apply_label_variant(theme, &"Ribbon", Color8(246, 226, 178), FONT_HEADING - 2, heading_font(), ribbon)
	# Nameplate: dark chip with warm gold text (selected hero, badges).
	var nameplate := StyleBoxFlat.new()
	nameplate.bg_color = Color(DEEP_RED_DARK, 0.95)
	nameplate.border_color = BRASS_DARK
	nameplate.set_border_width_all(1)
	nameplate.set_corner_radius_all(3)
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
		DEEP_RED, DEEP_RED_LIGHT, DEEP_RED_DARK,
		OLD_GOLD, Color8(250, 232, 190), Color8(255, 244, 210))
	for state_kind in [[&"normal", "red"], [&"hover", "red_hover"], [&"pressed", "red"]]:
		var primary_style := frame_style(state_kind[1], 16.0)
		primary_style.texture_margin_left = 16.0
		primary_style.texture_margin_right = 16.0
		primary_style.texture_margin_top = 14.0
		primary_style.texture_margin_bottom = 14.0
		primary_style.content_margin_top = 10.0
		primary_style.content_margin_bottom = 10.0
		theme.set_stylebox(state_kind[0], &"PrimaryButton", primary_style)
	theme.set_font(&"font", &"PrimaryButton", heading_font())
	theme.set_font_size(&"font_size", &"PrimaryButton", FONT_HEADING - 1)
	# IconButton: dark stone plate for HUD icon actions.
	_apply_button_variant(theme, &"IconButton",
		Color(STONE, 0.96), STONE_LIGHT, STONE_DEEP,
		BRASS_DARK, CREAM, GOLD_GLOW)
	# Icon buttons are compact plates: tighter content margins so a
	# 48 px menu button stays 48 px.
	for state in [&"normal", &"hover", &"pressed"]:
		var icon_style := frame_style("dark", 8.0)
		icon_style.texture_margin_left = 14.0
		icon_style.texture_margin_right = 14.0
		icon_style.texture_margin_top = 12.0
		icon_style.texture_margin_bottom = 12.0
		icon_style.content_margin_top = 6.0
		icon_style.content_margin_bottom = 6.0
		theme.set_stylebox(state, &"IconButton", icon_style)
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
	var popup := panel_style(PARCHMENT_LIGHT, BRASS_DARK, RADIUS_CARD, 2, 10, 5)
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
		theme.set_stylebox(&"panel", dialog_type, frame_style("parchment", 18.0))
		theme.set_color(&"title_color", dialog_type, INK)
		theme.set_font(&"title_font", dialog_type, heading_font())
		theme.set_font_size(&"title_font_size", dialog_type, FONT_HEADING)

	return theme
