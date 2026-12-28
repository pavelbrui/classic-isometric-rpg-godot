extends SceneTree
## Dev helper: screenshots for the closer living town (day/night)
## and a flow dialogue over a running mission.
## Usage: godot --path . --script res://tools/capture_town_dialogue.gd -- <town-day|town-night|dialogue> <out.png> [width] [height] [locale]
## Run under a real (or virtual Xvfb) display; headless is blank.
## Town shots render the 3D hub full-frame (the in-game town page
## embeds the same world in a smaller viewport) with the tavern
## hotspot hovered so the golden glow and door light show.

const TownHubWorldScript = preload("res://presentation/town_hub_world.gd")

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var mode := args[0] if args.size() > 0 else "town-day"
	var out_path := args[1] if args.size() > 1 else "/tmp/town-shot.png"
	var width := int(args[2]) if args.size() > 2 else 1280
	var height := int(args[3]) if args.size() > 3 else 720
	var locale := args[4] if args.size() > 4 else "ru"
	DisplayServer.window_set_size(Vector2i(width, height))
	root.size = Vector2i(width, height)
	await create_timer(0.3).timeout
	DisplayServer.window_set_size(Vector2i(width, height))
	root.size = Vector2i(width, height)
	TranslationServer.set_locale(locale)
	if mode.begins_with("town"):
		var world = TownHubWorldScript.new()
		root.add_child(world)
		await create_timer(0.4).timeout
		world.set_viewport_aspect(float(width) / float(height))
		world.apply_time_of_day("night" if mode == "town-night" else "day")
		world.set_hover_hotspot("tavern")
		# Let the cart roll into frame and smoke rise a little.
		await create_timer(2.6).timeout
		world.set_hover_hotspot("tavern")
	else:
		var scene: PackedScene = load("res://scenes/main.tscn")
		var main = scene.instantiate()
		root.add_child(main)
		await create_timer(0.8).timeout
		TranslationServer.set_locale(locale)
		main.call("_refresh_localized_ui")
		if main.has_method("_start_briefing_mission"):
			main.call("_start_briefing_mission")
		main.set("is_simulation_running", true)
		# Flow dialogue: simulation keeps running under the panel.
		main.call("_start_dialogue_lines", [
			{"speaker_id": "hero_lyra", "text_key": "", "text": "Держитесь за мной — тропа впереди, а бой не ждёт. Приказы по-прежнему ваши!"},
			{"speaker_id": "hero_bram", "text_key": "", "text": "Понял. Двигаемся."},
		], "flow")
		await create_timer(1.1).timeout
		print("dialogue_mode=", main.get("dialogue_mode"), " running=", main.get("is_simulation_running"), " panel_mouse_filter=", main.get("dialogue_panel").mouse_filter)
	print("viewport=", root.get_visible_rect().size, " window=", DisplayServer.window_get_size())
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var err := image.save_png(out_path)
	print("screenshot saved: ", out_path, " err=", err, " size=", image.get_size())
	quit(0 if err == OK else 1)
