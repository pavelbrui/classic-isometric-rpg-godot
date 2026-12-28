extends SceneTree
## Dev helper: boot the main scene, optionally start the mission, save a PNG.
## Usage: godot --path . --script res://tools/capture_screenshot.gd -- <out.png> [start] [wait_seconds] [mission_id] [WxH] [locale]
## Run under a real (or virtual Xvfb) display; headless rendering is blank.

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out_path := args[0] if args.size() > 0 else "/tmp/godot-shot.png"
	var start_mission := args.size() > 1 and args[1] == "start"
	var wait_seconds := float(args[2]) if args.size() > 2 else 1.0
	if args.size() > 3 and not args[3].is_empty():
		root.set_meta("selected_mission_id", args[3])
	var window_size := Vector2i(1280, 720)
	if args.size() > 4 and "x" in args[4]:
		var parts := args[4].split("x")
		window_size = Vector2i(int(parts[0]), int(parts[1]))
	root.size = window_size
	var scene: PackedScene = load("res://scenes/main.tscn")
	var main = scene.instantiate()
	root.add_child(main)
	await create_timer(0.6).timeout
	if args.size() > 5 and not args[5].is_empty() and TranslationServer.get_locale().substr(0, 2) != args[5]:
		main.call("_toggle_locale")
	if start_mission and main.has_method("_start_briefing_mission"):
		main.call("_start_briefing_mission")
	await create_timer(wait_seconds).timeout
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var err := image.save_png(out_path)
	print("screenshot saved: ", out_path, " err=", err, " size=", image.get_size())
	quit(0 if err == OK else 1)
