extends SceneTree

const MissionLoaderScript = preload("res://content/mission_loader.gd")
const MissionStateScript = preload("res://content/mission_state.gd")
const CommandPreviewScript = preload("res://presentation/command_preview.gd")
const InputRouterScript = preload("res://input/input_router.gd")
const MissionViewScript = preload("res://presentation/mission_view.gd")
const TacticalSimulationScript = preload("res://simulation/tactical_simulation.gd")

var failures := 0
var checks := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var loaded := MissionLoaderScript.load_fixture("res://content/fixtures/mission_01.json")
	_check(bool(loaded.get("ok", false)), "fixture loads")
	if bool(loaded.get("ok", false)):
		var mission = MissionStateScript.new()
		_check(mission.configure(loaded.data).is_empty(), "mission configures")
		var before := _snapshot(mission)
		var move := CommandPreviewScript.for_cell(mission, "hero_lyra", Vector2i(7, 7))
		_check(str(move.get("kind", "")) == "move" and Array(move.get("path", [])).size() > 1, "reachable move returns a path")
		_check(_path_is_safe(mission, move.get("path", []), "hero_lyra"), "preview path respects blockers and occupancy")
		_check(_snapshot(mission) == before, "move preview does not mutate mission or occupancy")

		var occupied := CommandPreviewScript.for_cell(mission, "hero_lyra", Vector2i(4, 5))
		_check(str(occupied.get("kind", "")) == "invalid" and str(occupied.get("status_key", "")) == "preview.occupied", "occupied target is invalid")
		var attack := CommandPreviewScript.for_cell(mission, "hero_lyra", mission.units_by_id["enemy_ashfang"].cell)
		_check(str(attack.get("kind", "")) in ["attack", "attack_invalid"], "hostile target produces attack feedback")
		_check(_snapshot(mission) == before, "attack preview does not mutate HP, resources, cooldowns, or grid")

		mission.grid.move_unit("hero_lyra", mission.units_by_id["hero_lyra"].cell, Vector2i(13, 10))
		mission.units_by_id["hero_lyra"].cell = Vector2i(13, 10)
		mission.grid.set_blocked(Vector2i(15, 10), true)
		var blocked_los := CommandPreviewScript.for_cell(mission, "hero_lyra", Vector2i(17, 10))
		_check(str(blocked_los.get("kind", "")) == "attack_invalid" and str(blocked_los.get("status_key", "")) == "preview.attack_los_blocked", "blocked hostile reports line-of-sight failure")

		var npc: Variant = mission.units_by_id["npc_tamsin"]
		mission.grid.move_unit("hero_lyra", Vector2i(13, 10), Vector2i(8, 5))
		mission.units_by_id["hero_lyra"].cell = Vector2i(8, 5)
		var talk := CommandPreviewScript.for_cell(mission, "hero_lyra", npc.cell)
		_check(str(talk.get("kind", "")) == "talk", "adjacent NPC reports Talk")
		var far_talk := CommandPreviewScript.for_cell(mission, "hero_lyra", Vector2i(5, 5))
		_check(str(far_talk.get("kind", "")) == "move", "empty cell remains a move preview rather than an accidental talk")
		_test_input_router_preview_integration(loaded.data)
	if failures == 0:
		print("COMMAND_PREVIEW_TESTS_OK: %d checks" % checks)
	else:
		push_error("COMMAND_PREVIEW_TESTS_FAILED: %d of %d checks" % [failures, checks])
	quit(0 if failures == 0 else 1)

func _test_input_router_preview_integration(data: Dictionary) -> void:
	var mission = MissionStateScript.new()
	_check(mission.configure(data).is_empty(), "input integration mission configures")
	var simulation = TacticalSimulationScript.new(mission)
	var view = MissionViewScript.new()
	root.add_child(view)
	view.setup(mission, simulation)
	view.select_unit("hero_lyra")
	var router = InputRouterScript.new()
	root.add_child(router)
	var hovered: Array[Vector2] = []
	var pans: Array[Vector2] = []
	var taps: Array[Vector2] = []
	var zooms: Array[Dictionary] = []
	router.world_hovered.connect(func(position: Vector2): hovered.append(position))
	router.camera_pan_requested.connect(func(delta: Vector2): pans.append(delta))
	router.world_tapped.connect(func(position: Vector2): taps.append(position))
	router.camera_zoom_requested.connect(func(scale: float, anchor: Vector2): zooms.append({"scale": scale, "anchor": anchor}))
	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(120, 80)
	motion.relative = Vector2(6, -3)
	router.call("_unhandled_input", motion)
	_check(hovered.size() == 1 and hovered[0] == motion.position, "real mouse motion emits world hover")
	var middle_down := InputEventMouseButton.new()
	middle_down.button_index = MOUSE_BUTTON_MIDDLE
	middle_down.pressed = true
	router.call("_unhandled_input", middle_down)
	router.call("_unhandled_input", motion)
	var middle_up := InputEventMouseButton.new()
	middle_up.button_index = MOUSE_BUTTON_MIDDLE
	middle_up.pressed = false
	router.call("_unhandled_input", middle_up)
	_check(pans.size() == 1 and pans[0] == motion.relative, "middle-button mouse drag emits camera pan")
	var touch := InputEventScreenTouch.new()
	touch.index = 0
	touch.position = Vector2(150, 90)
	touch.pressed = true
	router.call("_unhandled_input", touch)
	touch.pressed = false
	router.call("_unhandled_input", touch)
	_check(taps.size() == 1 and hovered.size() == 1, "short touch remains a tap and does not preview")
	var drag_touch := InputEventScreenTouch.new()
	drag_touch.index = 1
	drag_touch.position = Vector2(200, 100)
	drag_touch.pressed = true
	router.call("_unhandled_input", drag_touch)
	var drag := InputEventScreenDrag.new()
	drag.index = 1
	drag.position = Vector2(225, 100)
	router.call("_unhandled_input", drag)
	drag_touch.pressed = false
	router.call("_unhandled_input", drag_touch)
	_check(pans.size() >= 2 and taps.size() == 1, "single-finger touch drag pans without issuing a tap")
	var pinch_a := InputEventScreenTouch.new()
	pinch_a.index = 2
	pinch_a.position = Vector2(300, 100)
	pinch_a.pressed = true
	router.call("_unhandled_input", pinch_a)
	var pinch_b := InputEventScreenTouch.new()
	pinch_b.index = 3
	pinch_b.position = Vector2(340, 100)
	pinch_b.pressed = true
	router.call("_unhandled_input", pinch_b)
	var pinch_drag := InputEventScreenDrag.new()
	pinch_drag.index = 3
	pinch_drag.position = Vector2(360, 100)
	router.call("_unhandled_input", pinch_drag)
	_check(zooms.size() >= 1, "two-finger touch drag emits pinch zoom")
	router.recognizer.cancel_all()
	var long_press_events: Array[Dictionary] = router.recognizer.feed({"kind": "down", "id": 9, "position": Vector2(400, 120), "time": 10.0, "source": "touch"})
	long_press_events = router.recognizer.feed({"kind": "up", "id": 9, "position": Vector2(400, 120), "time": 10.6, "source": "touch"})
	router.call("_handle_gestures", long_press_events)
	_check(long_press_events.size() == 1 and str(long_press_events[0].get("type", "")) == "long_press" and hovered.size() == 2, "mobile long press previews without issuing a command")
	var preview_changes := []
	view.preview_changed.connect(func(key: String, args: Array): preview_changes.append(key))
	view.handle_world_hover(Vector2(7 * 48 + 1, 7 * 48 + 1))
	var before_kind := str(view.command_preview.get("kind", ""))
	mission.units_by_id["hero_lyra"].cooldowns_by_ability["spark"] = 3
	view.sync_view()
	_check(before_kind == "move" and str(view.command_preview.get("kind", "")) == "move" and not preview_changes.is_empty(), "preview refreshes when same-cell state changes")
	view.handle_world_hover(Vector2(4 * 48 + 1, 5 * 48 + 1))
	_check(view.command_preview.is_empty() or str(view.command_preview.get("status_key", "")) == "preview.occupied", "preview reflects changed occupancy on the same cell")
	router.queue_free()
	view.queue_free()

func _path_is_safe(mission: Variant, path: Array, moving_id: String) -> bool:
	if path.is_empty():
		return false
	for cell in path:
		if mission.grid.blocked_cells.has(cell):
			return false
		if mission.grid.occupied_cells.has(cell) and str(mission.grid.occupied_cells[cell]) != moving_id:
			return false
	return true

func _snapshot(mission: Variant) -> Dictionary:
	var units := {}
	for unit in mission.units_by_id.values():
		units[unit.id] = {"cell": unit.cell, "hp": unit.hp, "resource": unit.resource_points, "cooldowns": unit.cooldowns_by_ability.duplicate(true)}
	return {"units": units, "occupied": mission.grid.occupied_cells.duplicate(true), "revision": mission.grid.blocking_revision}

func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL: " + label)
