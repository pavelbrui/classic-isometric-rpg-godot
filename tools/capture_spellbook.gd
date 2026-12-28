extends SceneTree
## Dev helper: screenshots for the spellbook / combat row / icons.
## Usage: godot --path . --script res://tools/capture_spellbook.gd -- <book|row|contact> <out.png> [width] [height] [locale]
## Run under a real (or virtual Xvfb) display; headless is blank.
## The row shot grants Lyra a few extra spells and a cooldown so
## badges/states are visible; it does not touch saved data.

const SpellIconScript = preload("res://presentation/spell_icon.gd")

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var mode := args[0] if args.size() > 0 else "book"
	var out_path := args[1] if args.size() > 1 else "/tmp/spellbook-shot.png"
	var width := int(args[2]) if args.size() > 2 else 1280
	var height := int(args[3]) if args.size() > 3 else 720
	var locale := args[4] if args.size() > 4 else "ru"
	DisplayServer.window_set_size(Vector2i(width, height))
	root.size = Vector2i(width, height)
	await create_timer(0.3).timeout
	DisplayServer.window_set_size(Vector2i(width, height))
	root.size = Vector2i(width, height)
	if mode == "contact":
		_build_contact_sheet(width, height)
	else:
		var scene: PackedScene = load("res://scenes/main.tscn")
		var main = scene.instantiate()
		root.add_child(main)
		await create_timer(0.8).timeout
		TranslationServer.set_locale(locale)
		main.call("_refresh_localized_ui")
		if main.has_method("_start_briefing_mission"):
			main.call("_start_briefing_mission")
		main.set("is_simulation_running", false)
		var state = main.get("mission_state")
		var lyra = state.units_by_id["hero_lyra"]
		for spell_id in ["ember_dart", "flame_wave", "ice_lance", "chain_spark", "quake", "shadow_bolt"]:
			if not lyra.ability_ids.has(spell_id):
				lyra.ability_ids.append(spell_id)
		lyra.cooldowns_by_ability["lightning"] = 65
		lyra.resource_points = 18
		main.get("mission_view").select_unit("hero_lyra")
		# Let the responsive poll settle on the real logical
		# viewport (390px window = 600 logical units, as on device).
		await create_timer(0.7).timeout
		main.call("_refresh_spellbook")
		if mode == "book":
			main.call("_toggle_spellbook")
		await create_timer(0.5).timeout
	if mode != "contact":
		print("viewport=", root.get_visible_rect().size, " window=", DisplayServer.window_get_size())
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var err := image.save_png(out_path)
	print("screenshot saved: ", out_path, " err=", err, " size=", image.get_size())
	quit(0 if err == OK else 1)

func _build_contact_sheet(_width: int, _height: int) -> void:
	var visible := root.get_visible_rect().size
	var width := int(visible.x)
	var height := int(visible.y)
	var background := ColorRect.new()
	background.color = Color8(24, 19, 14)
	background.size = Vector2(width, height)
	root.add_child(background)
	var ids := SpellIconScript.all_ability_ids()
	var columns := 6
	var cell_w := float(width) / float(columns)
	var rows := int(ceil(float(ids.size()) / float(columns)))
	var cell_h := float(height) / float(rows)
	var icon_size := minf(cell_w, cell_h) - 34.0
	for index in range(ids.size()):
		var ability_id: String = ids[index]
		var origin := Vector2(float(index % columns) * cell_w, float(index / columns) * cell_h)
		var icon = SpellIconScript.new()
		icon.position = origin + Vector2((cell_w - icon_size) * 0.5, 4)
		icon.size = Vector2(icon_size, icon_size)
		icon.setup(ability_id)
		root.add_child(icon)
		var label := Label.new()
		label.text = ability_id
		label.position = origin + Vector2(2, icon_size + 6)
		label.size = Vector2(cell_w - 4, 22)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", 14)
		label.add_theme_color_override("font_color", Color8(245, 232, 200))
		root.add_child(label)
