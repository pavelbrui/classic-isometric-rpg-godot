extends SceneTree
## Dev helper: boot the main scene, open one UI screen, save a PNG.
## Usage: godot --path . --script res://tools/capture_ui_screens.gd -- <out.png> <screen> [WxH] [locale]
## Screens: menu town trade equipment settings spellbook dialogue summary missions briefing hud
## Run under a real (or virtual Xvfb) display; headless rendering is blank.

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out_path := args[0] if args.size() > 0 else "/tmp/godot-ui-shot.png"
	var screen := args[1] if args.size() > 1 else "menu"
	var window_size := Vector2i(1280, 720)
	if args.size() > 2 and "x" in args[2]:
		var parts := args[2].split("x")
		window_size = Vector2i(int(parts[0]), int(parts[1]))
	root.size = window_size
	var scene: PackedScene = load("res://scenes/main.tscn")
	var main = scene.instantiate()
	root.add_child(main)
	await create_timer(0.8).timeout
	if args.size() > 3 and not args[3].is_empty() and TranslationServer.get_locale().substr(0, 2) != args[3]:
		main.call("_toggle_locale")
		await create_timer(0.3).timeout
	match screen:
		"briefing":
			pass # briefing is open on boot
		"hud", "dialogue", "spellbook", "summary":
			main.call("_start_briefing_mission")
			await create_timer(0.5).timeout
			if screen == "dialogue":
				main.call("_start_dialogue_lines", [{
					"speaker": "Lyra",
					"text": "The lantern road is quiet tonight. Stay close, and keep your spells ready.",
				}], "scene")
			elif screen == "spellbook":
				main.call("_toggle_spellbook")
			elif screen == "summary":
				main.call("_show_mission_summary", "victory")
		"missions":
			main.call("_start_briefing_mission")
			await create_timer(0.4).timeout
			var content = main.get("menu_content")
			if content != null:
				content.visible = true
		"menu":
			main.call("_start_briefing_mission")
			await create_timer(0.4).timeout
			main.call("_toggle_menu")
		"town", "trade", "equipment", "settings":
			main.call("_start_briefing_mission")
			await create_timer(0.4).timeout
			main.call("_open_gameplay_page", screen)
	await create_timer(1.2).timeout
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var err := image.save_png(out_path)
	print("screenshot saved: ", out_path, " err=", err, " size=", image.get_size())
	quit(0 if err == OK else 1)
