extends GutTest

## Touch camera + compact phone HUD: pinch/pan/tap gesture rules,
## layout never resetting the player's zoom/position, explicit
## overview, rectangular camera clamp, and the slim bottom stack.

const GestureRecognizerScript = preload("res://input/gesture_recognizer.gd")
const InputRouterScript = preload("res://input/input_router.gd")
const SettingsServiceScript = preload("res://persistence/settings_service.gd")
const MainScene = preload("res://scenes/main.tscn")

func _feed(recognizer: RefCounted, kind: String, id: int, pos: Vector2, time: float = 0.0) -> Array:
	return recognizer.feed({"kind": kind, "id": id, "position": pos, "time": time, "source": "touch"})

func _types(gestures: Array) -> Array:
	var result: Array = []
	for gesture in gestures:
		result.append(str(gesture.get("type", "")))
	return result

func test_pinch_reports_scale_and_midpoint() -> void:
	var recognizer = GestureRecognizerScript.new()
	_feed(recognizer, "down", 0, Vector2(100, 100))
	_feed(recognizer, "down", 1, Vector2(200, 100))
	var gestures := _feed(recognizer, "move", 1, Vector2(300, 100))
	assert_eq(_types(gestures), ["pinch", "pan"], "spreading fingers pinches and pans the midpoint")
	assert_almost_eq(float(gestures[0].scale), 2.0, 0.001, "pinch scale is distance ratio")
	assert_eq(gestures[0].center, Vector2(200, 100), "pinch anchors at the midpoint between fingers")
	assert_eq(gestures[1].delta, Vector2(50, 0), "midpoint travel pans the camera")
	var closing := _feed(recognizer, "move", 0, Vector2(150, 100))
	assert_almost_eq(float(closing[0].scale), 0.75, 0.001, "closing fingers zoom back out")

func test_no_tap_after_pinch_or_pan() -> void:
	var recognizer = GestureRecognizerScript.new()
	_feed(recognizer, "down", 0, Vector2(100, 100), 0.0)
	_feed(recognizer, "down", 1, Vector2(200, 100), 0.05)
	_feed(recognizer, "move", 1, Vector2(260, 100), 0.1)
	assert_eq(_feed(recognizer, "up", 1, Vector2(260, 100), 0.15), [], "pinch release is not a tap")
	var remaining_pan := _feed(recognizer, "move", 0, Vector2(140, 100), 0.2)
	assert_eq(_types(remaining_pan), ["pan"], "remaining finger keeps panning after pinch")
	assert_eq(_feed(recognizer, "up", 0, Vector2(140, 100), 0.25), [], "release after pinch+pan fires no order")
	var pan_recognizer = GestureRecognizerScript.new()
	_feed(pan_recognizer, "down", 0, Vector2(100, 100), 0.0)
	assert_eq(_feed(pan_recognizer, "move", 0, Vector2(105, 100), 0.05), [], "sub-threshold move does not pan yet")
	var pan := _feed(pan_recognizer, "move", 0, Vector2(140, 100), 0.1)
	assert_eq(pan[0].delta, Vector2(40, 0), "first pan carries full travel, map stays glued to finger")
	assert_eq(_feed(pan_recognizer, "up", 0, Vector2(140, 100), 0.15), [], "pan release is not a tap")

func test_clean_tap_and_long_press_still_work() -> void:
	var recognizer = GestureRecognizerScript.new()
	_feed(recognizer, "down", 0, Vector2(120, 130), 1.0)
	var tap := _feed(recognizer, "up", 0, Vector2(122, 131), 1.2)
	assert_eq(_types(tap), ["tap"], "short still touch is a tap order")
	var slow = GestureRecognizerScript.new()
	_feed(slow, "down", 0, Vector2(120, 130), 1.0)
	assert_eq(_types(_feed(slow, "up", 0, Vector2(120, 130), 1.8)), ["long_press"], "held touch is a long press, not a tap")
	var three = GestureRecognizerScript.new()
	_feed(three, "down", 0, Vector2(100, 100))
	_feed(three, "down", 1, Vector2(200, 100))
	_feed(three, "down", 2, Vector2(400, 400))
	assert_eq(three.active_pointer_count(), 2, "third finger cannot corrupt the pinch baseline")

func test_router_claims_second_finger_for_pinch() -> void:
	var router = InputRouterScript.new()
	get_tree().root.add_child(router)
	var zooms: Array = []
	var taps: Array = []
	router.camera_zoom_requested.connect(func(scale: float, anchor: Vector2): zooms.append([scale, anchor]))
	router.world_tapped.connect(func(world_position: Vector2): taps.append(world_position))
	var down0 := InputEventScreenTouch.new()
	down0.index = 0
	down0.position = Vector2(100, 100)
	down0.pressed = true
	router._unhandled_input(down0)
	var down1 := InputEventScreenTouch.new()
	down1.index = 1
	down1.position = Vector2(200, 100)
	down1.pressed = true
	router._input(down1)
	var drag1 := InputEventScreenDrag.new()
	drag1.index = 1
	drag1.position = Vector2(300, 100)
	router._input(drag1)
	assert_eq(zooms.size(), 1, "second finger claimed pre-GUI produces pinch zoom")
	if zooms.size() == 1:
		assert_almost_eq(float(zooms[0][0]), 2.0, 0.001, "router pinch scale")
		assert_eq(zooms[0][1], Vector2(200, 100), "router pinch anchor is the midpoint")
	var up1 := InputEventScreenTouch.new()
	up1.index = 1
	up1.position = Vector2(300, 100)
	up1.pressed = false
	router._input(up1)
	var up0 := InputEventScreenTouch.new()
	up0.index = 0
	up0.position = Vector2(100, 100)
	up0.pressed = false
	router._unhandled_input(up0)
	assert_eq(taps, [], "no tap order after pinch through the router")
	router.queue_free()
	await get_tree().process_frame

func test_zoom_settings_range_and_user_set_flag() -> void:
	var clean: Dictionary = SettingsServiceScript.sanitize({"camera_zoom": 99.0})
	assert_almost_eq(float(clean.camera_zoom), 3.0, 0.001, "saved zoom clamps to the new max")
	assert_false(bool(clean.camera_zoom_user_set), "old saves without the flag open at the device default")
	var low: Dictionary = SettingsServiceScript.sanitize({"camera_zoom": 0.01, "camera_zoom_user_set": true})
	assert_almost_eq(float(low.camera_zoom), 0.3, 0.001, "saved zoom clamps to the new min")
	assert_true(bool(low.camera_zoom_user_set), "explicit zoom preference is kept")

func test_layout_never_moves_camera_and_hud_is_compact() -> void:
	var main = MainScene.instantiate()
	get_tree().root.add_child(main)
	await get_tree().process_frame
	main.call("_close_briefing")
	main.call("_apply_responsive_layout", Vector2(600, 1298))
	assert_false(main.main_action_row.visible, "pre-start portrait hides Spark/Talk/Hero row")
	assert_false(main.ability_row.visible, "pre-start portrait hides Frost Nova row")
	assert_true(main.start_pause_button.visible, "pre-start portrait keeps Start")
	assert_lt(main.mission_panel.get_combined_minimum_size().y, 260.0, "pre-start panel is a compact line plus Start")
	assert_false(main.party_heading.visible, "compact party strip drops the heading")
	assert_almost_eq(main.camera.zoom.x, 0.95, 0.001, "pre-start phone layout applies the reference-frame phone zoom (~10 tiles across)")
	main.set("settings_camera_zoom_user_set", true)
	main.camera.position = Vector2(40, 500)
	main.camera.zoom = Vector2(1.6, 1.6)
	for size in [Vector2(390, 844), Vector2(1280, 720), Vector2(600, 1298), Vector2(844, 390)]:
		main.call("_apply_responsive_layout", size)
		assert_eq(main.camera.position, Vector2(40, 500), "layout %s keeps camera position" % str(size))
		assert_eq(main.camera.zoom, Vector2(1.6, 1.6), "layout %s keeps player zoom" % str(size))
		assert_eq(main.mission_view.position, Vector2.ZERO, "layout %s never shifts the battlefield" % str(size))
	main.call("_start_briefing_mission")
	main.call("_apply_responsive_layout", Vector2(600, 1298))
	assert_eq((main.order_bar.get_child(0) as GridContainer).columns, 7, "orders stay one row on the phone")
	assert_lt(main.minimap.position.y, 140.0, "minimap sits top-right, out of the bottom stack")
	var stack_height: float = main.spellbook_panel.size.y + main.belt_panel.size.y + main.order_bar.size.y
	assert_lt(stack_height, 230.0, "combat row + belt + orders stay slim (got %.0f)" % stack_height)
	assert_lte(main.order_bar.position.x + main.order_bar.size.x, 600.0, "order bar fits the phone width")
	assert_eq(main.order_bar.mouse_filter, Control.MOUSE_FILTER_IGNORE, "order panel background passes gestures to the map")
	assert_eq(main.party_panel.mouse_filter, Control.MOUSE_FILTER_IGNORE, "party panel background passes gestures")
	assert_eq(main.spellbook_panel.mouse_filter, Control.MOUSE_FILTER_IGNORE, "combat panel background passes gestures")
	assert_eq((main.order_buttons["stop"] as Button).mouse_filter, Control.MOUSE_FILTER_STOP, "order buttons still claim touches")
	main.call("_toggle_combat_row_collapsed")
	main.call("_apply_responsive_layout", Vector2(600, 1298))
	assert_false(main.order_bar.visible, "collapse folds the order bar away")
	assert_false(main.belt_panel.visible, "collapse folds the potion belt away")
	assert_true(main.combat_pause_button.visible, "pause stays reachable while folded")
	assert_gt(main.spellbook_panel.position.y, 1298.0 - 110.0, "folded row docks to the bottom edge")
	main.call("_toggle_combat_row_collapsed")
	main.call("_reset_camera_zoom_setting")
	main.queue_free()
	await get_tree().process_frame

func test_camera_zoom_anchor_clamp_and_overview() -> void:
	var main = MainScene.instantiate()
	get_tree().root.add_child(main)
	await get_tree().process_frame
	main.camera.position = Vector2(900, 800)
	main.camera.zoom = Vector2(1.6, 1.6)
	var viewport_size: Vector2 = main.get_viewport_rect().size
	var anchor := Vector2(500, 500)
	var before: Vector2 = main.camera.position + (anchor - viewport_size * 0.5) / main.camera.zoom
	main.call("_on_camera_zoom_requested", 1.5, anchor)
	var after: Vector2 = main.camera.position + (anchor - viewport_size * 0.5) / main.camera.zoom
	assert_lt(before.distance_to(after), 0.01, "pinch zoom keeps the world point under the fingers")
	assert_true(main.settings_camera_zoom_user_set, "explicit pinch becomes the saved preference")
	main.call("_on_camera_zoom_requested", 100.0, viewport_size * 0.5)
	assert_almost_eq(main.camera.zoom.x, 3.0, 0.001, "zoom max is 3.0")
	main.call("_on_camera_zoom_requested", 0.0001, viewport_size * 0.5)
	assert_almost_eq(main.camera.zoom.x, 0.3, 0.001, "zoom min is 0.3")
	main.camera.zoom = Vector2(1.6, 1.6)
	main.camera.position = Vector2(100000, 100000)
	main.call("_clamp_camera")
	var bounds: Rect2 = main.call("_battlefield_world_bounds")
	var half_view: Vector2 = viewport_size * 0.5 / main.camera.zoom
	assert_lte(main.camera.position.x + half_view.x, bounds.position.x + bounds.size.x + 288.0 + 0.01, "clamp keeps the right view edge on the map plus margin")
	assert_lte(main.camera.position.y + half_view.y, bounds.position.y + bounds.size.y + 288.0 + 0.01, "clamp keeps the bottom view edge on the map plus margin")
	main.set("settings_camera_zoom", 2.4)
	main.call("_reset_camera_to_overview")
	assert_lt(main.camera.zoom.x, 0.6, "explicit overview fits the whole map")
	assert_almost_eq(float(main.settings_camera_zoom), 2.4, 0.001, "overview does not overwrite the saved zoom")
	assert_lt(main.camera.position.distance_to(bounds.get_center()), 1.0, "overview centers the map")
	main.call("_reset_camera_zoom_setting")
	assert_false(main.settings_camera_zoom_user_set, "reset returns to device-default openings")
	main.queue_free()
	await get_tree().process_frame

func test_no_fullscreen_control_eats_map_touches() -> void:
	# Regression (Pavel, real iPhone): the pause-menu UI root was
	# sized to the whole viewport with the default STOP filter, so
	# every map tap/pan/pinch died in the GUI while controls added
	# after it (order bar, minimap) kept working. No visible
	# non-button Control may cover the map center with STOP.
	var main = MainScene.instantiate()
	get_tree().root.add_child(main)
	await get_tree().process_frame
	main.call("_start_briefing_mission")
	main.call("_apply_responsive_layout", Vector2(600, 1298))
	await get_tree().process_frame
	assert_eq(main.private_classic_ui.mouse_filter, Control.MOUSE_FILTER_IGNORE,
		"pause-menu UI root passes map touches through")
	var blockers: Array[String] = []
	_collect_map_blockers(main, Vector2(300, 600), blockers)
	assert_eq(blockers, [], "no visible STOP control covers the map center: %s" % str(blockers))
	main.queue_free()
	await get_tree().process_frame

func _collect_map_blockers(node: Node, point: Vector2, blockers: Array[String]) -> void:
	if node is Control:
		var control := node as Control
		if control.is_visible_in_tree() and control.mouse_filter == Control.MOUSE_FILTER_STOP \
				and not (control is BaseButton) and control.get_global_rect().has_point(point) \
				and control.size.x > 300.0 and control.size.y > 300.0:
			blockers.append(str(control.get_path()))
	for child in node.get_children():
		_collect_map_blockers(child, point, blockers)
