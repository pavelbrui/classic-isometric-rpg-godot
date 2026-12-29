class_name InputRouter
extends Node

## RTS input (web AllodisWorld parity):
## - Mouse left: select (drag = box, Shift = additive); right: smart order;
##   middle drag / WASD / arrows / screen edge: camera; wheel: zoom.
## - Touch: tap = smart order, one-finger drag = pan, two-finger
##   pinch = zoom around the midpoint (plus midpoint pan). A second
##   finger is claimed before the GUI sees it, so pinch still works
##   when a finger lands on a HUD panel/button, and the release
##   after a pinch/pan never fires a tap order or a button.
## - Hotkeys: Space pause, 1-4 hero, Tab all, X attack-move, Z stop,
##   H hold stance, [ ] speed, F spark, E talk, C center, Home overview,
##   Esc cancel, +/- zoom.

signal world_tapped(world_position: Vector2)
signal world_selected(world_position: Vector2, additive: bool)
signal world_ordered(world_position: Vector2)
signal box_select_changed(world_rect: Rect2, active: bool)
signal box_selected(world_rect: Rect2, additive: bool)
signal world_hovered(world_position: Vector2)
signal camera_pan_requested(screen_delta: Vector2)
signal camera_zoom_requested(scale: float, screen_anchor: Vector2)
signal camera_center_requested
signal camera_reset_requested
signal ability_requested
signal interact_requested
signal pause_requested
signal speed_requested(direction: int)
signal hero_select_requested(index: int, additive: bool)
signal select_all_requested
signal attack_move_requested
signal stop_requested
signal hold_requested
signal cancel_requested

const GestureRecognizerScript = preload("res://input/gesture_recognizer.gd")
const CAMERA_PAN_SPEED := 620.0
const EDGE_SCROLL_MARGIN := 14.0
const BOX_DRAG_THRESHOLD := 8.0

var recognizer: RefCounted = GestureRecognizerScript.new()
var middle_mouse_down: bool = false
var edge_scroll_enabled: bool = true
var _left_down: bool = false
var _left_down_position: Vector2 = Vector2.ZERO
var _left_dragging: bool = false
var _mouse_position: Vector2 = Vector2(-1000, -1000)
var _mouse_inside: bool = false
## Touch ids claimed in _input (the pinch partner). Their drag/up
## events are consumed before the GUI so a HUD button under the
## finger cannot fire when the pinch ends.
var _claimed_touch_ids: Dictionary = {}

func _process(delta: float) -> void:
	var direction := Vector2.ZERO
	if Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A):
		direction.x += 1.0
	if Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D):
		direction.x -= 1.0
	if Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_W):
		direction.y += 1.0
	if Input.is_key_pressed(KEY_DOWN) or Input.is_key_pressed(KEY_S):
		direction.y -= 1.0
	if edge_scroll_enabled and _mouse_inside and not _left_down:
		var viewport_size := get_viewport().get_visible_rect().size
		if _mouse_position.x <= EDGE_SCROLL_MARGIN:
			direction.x += 1.0
		elif _mouse_position.x >= viewport_size.x - EDGE_SCROLL_MARGIN:
			direction.x -= 1.0
		if _mouse_position.y <= EDGE_SCROLL_MARGIN:
			direction.y += 1.0
		elif _mouse_position.y >= viewport_size.y - EDGE_SCROLL_MARGIN:
			direction.y -= 1.0
	if direction != Vector2.ZERO:
		camera_pan_requested.emit(direction.normalized() * CAMERA_PAN_SPEED * delta)

func _screen_to_world(screen_position: Vector2) -> Vector2:
	return get_viewport().get_canvas_transform().affine_inverse() * screen_position

## Runs before GUI input. A lone touch is left alone (buttons and
## the minimap keep working; map touches fall through to
## _unhandled_input). Once one finger is tracked on the map, any
## second finger joins the gesture instead of pressing whatever
## HUD control happens to be under it.
func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			if recognizer.active_pointer_count() == 1 and not recognizer.has_pointer(touch.index):
				_claimed_touch_ids[touch.index] = true
				_handle_gestures(recognizer.feed({"kind": "down", "id": touch.index, "position": touch.position, "time": _now_seconds(), "source": "touch"}))
				get_viewport().set_input_as_handled()
		elif _claimed_touch_ids.has(touch.index):
			_claimed_touch_ids.erase(touch.index)
			_handle_gestures(recognizer.feed({"kind": "up", "id": touch.index, "position": touch.position, "time": _now_seconds(), "source": "touch"}))
			get_viewport().set_input_as_handled()
		elif recognizer.has_pointer(touch.index) and recognizer.active_pointer_count() >= 2:
			_handle_gestures(recognizer.feed({"kind": "up", "id": touch.index, "position": touch.position, "time": _now_seconds(), "source": "touch"}))
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if _claimed_touch_ids.has(drag.index):
			_handle_gestures(recognizer.feed({"kind": "move", "id": drag.index, "position": drag.position, "time": _now_seconds(), "source": "touch"}))
			get_viewport().set_input_as_handled()
		elif recognizer.has_pointer(drag.index) and recognizer.active_pointer_count() >= 2:
			_handle_gestures(recognizer.feed({"kind": "move", "id": drag.index, "position": drag.position, "time": _now_seconds(), "source": "touch"}))
			get_viewport().set_input_as_handled()
		elif not recognizer.has_pointer(drag.index) and recognizer.active_pointer_count() == 1:
			# This finger started on a HUD control (its down went to
			# the GUI); adopting it now turns the pair into a pinch
			# and its claimed release will not press that control.
			_claimed_touch_ids[drag.index] = true
			_handle_gestures(recognizer.feed({"kind": "down", "id": drag.index, "position": drag.position, "time": _now_seconds(), "source": "touch"}))
			get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		_handle_gestures(recognizer.feed({"kind": "down" if touch.pressed else "up", "id": touch.index, "position": touch.position, "time": _now_seconds(), "source": "touch"}))
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		_handle_gestures(recognizer.feed({"kind": "move", "id": drag.index, "position": drag.position, "time": _now_seconds(), "source": "touch"}))
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		if mouse.device == InputEvent.DEVICE_ID_EMULATION:
			get_viewport().set_input_as_handled()
			return
		_mouse_position = mouse.position
		_mouse_inside = true
		match mouse.button_index:
			MOUSE_BUTTON_LEFT:
				if mouse.pressed:
					_left_down = true
					_left_dragging = false
					_left_down_position = mouse.position
				else:
					var additive := Input.is_key_pressed(KEY_SHIFT)
					if _left_dragging:
						box_select_changed.emit(Rect2(), false)
						box_selected.emit(_world_rect(_left_down_position, mouse.position), additive)
					elif _left_down:
						world_selected.emit(_screen_to_world(mouse.position), additive)
					_left_down = false
					_left_dragging = false
				get_viewport().set_input_as_handled()
			MOUSE_BUTTON_RIGHT:
				if mouse.pressed:
					world_ordered.emit(_screen_to_world(mouse.position))
				get_viewport().set_input_as_handled()
			MOUSE_BUTTON_MIDDLE:
				middle_mouse_down = mouse.pressed
				get_viewport().set_input_as_handled()
			MOUSE_BUTTON_WHEEL_UP:
				if mouse.pressed:
					camera_zoom_requested.emit(1.1, mouse.position)
				get_viewport().set_input_as_handled()
			MOUSE_BUTTON_WHEEL_DOWN:
				if mouse.pressed:
					camera_zoom_requested.emit(0.9, mouse.position)
				get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		if motion.device == InputEvent.DEVICE_ID_EMULATION:
			# Touch drags also emit emulated mouse motion; treating
			# it as hover drew the desktop command-preview square
			# and route line under the finger on the phone.
			return
		_mouse_position = motion.position
		_mouse_inside = true
		if middle_mouse_down:
			camera_pan_requested.emit(motion.relative)
			get_viewport().set_input_as_handled()
		elif _left_down:
			if not _left_dragging and motion.position.distance_to(_left_down_position) > BOX_DRAG_THRESHOLD:
				_left_dragging = true
			if _left_dragging:
				box_select_changed.emit(_world_rect(_left_down_position, motion.position), true)
			get_viewport().set_input_as_handled()
		else:
			world_hovered.emit(_screen_to_world(motion.position))
	elif event is InputEventKey:
		var key := event as InputEventKey
		if not key.pressed or key.echo:
			return
		var additive := Input.is_key_pressed(KEY_SHIFT)
		match key.keycode:
			KEY_SPACE:
				pause_requested.emit()
			KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6:
				hero_select_requested.emit(int(key.keycode - KEY_1), additive)
			KEY_TAB, KEY_QUOTELEFT:
				select_all_requested.emit()
			KEY_X:
				attack_move_requested.emit()
			KEY_Z:
				stop_requested.emit()
			KEY_H:
				hold_requested.emit()
			KEY_BRACKETLEFT:
				speed_requested.emit(-1)
			KEY_BRACKETRIGHT:
				speed_requested.emit(1)
			KEY_F:
				ability_requested.emit()
			KEY_E:
				interact_requested.emit()
			KEY_C:
				camera_center_requested.emit()
			KEY_HOME:
				camera_reset_requested.emit()
			KEY_ESCAPE:
				cancel_requested.emit()
			KEY_LEFT, KEY_A:
				camera_pan_requested.emit(Vector2(48, 0))
			KEY_RIGHT, KEY_D:
				camera_pan_requested.emit(Vector2(-48, 0))
			KEY_UP, KEY_W:
				camera_pan_requested.emit(Vector2(0, 48))
			KEY_DOWN, KEY_S:
				camera_pan_requested.emit(Vector2(0, -48))
			KEY_PLUS, KEY_EQUAL, KEY_KP_ADD:
				camera_zoom_requested.emit(1.1, get_viewport().get_visible_rect().size * 0.5)
			KEY_MINUS, KEY_KP_SUBTRACT:
				camera_zoom_requested.emit(0.9, get_viewport().get_visible_rect().size * 0.5)
			_:
				return
		get_viewport().set_input_as_handled()

func _world_rect(from_screen: Vector2, to_screen: Vector2) -> Rect2:
	var a := _screen_to_world(from_screen)
	var b := _screen_to_world(to_screen)
	return Rect2(Vector2(minf(a.x, b.x), minf(a.y, b.y)), Vector2(absf(b.x - a.x), absf(b.y - a.y)))

func _handle_gestures(gestures: Array[Dictionary]) -> void:
	for gesture in gestures:
		match str(gesture.get("type", "")):
			"tap":
				var screen_position: Vector2 = gesture.position
				world_tapped.emit(_screen_to_world(screen_position))
			"long_press":
				var long_press_position: Vector2 = gesture.position
				world_hovered.emit(_screen_to_world(long_press_position))
			"pan":
				camera_pan_requested.emit(gesture.delta)
			"pinch":
				camera_zoom_requested.emit(float(gesture.scale), gesture.center)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		recognizer.cancel_all()
		_claimed_touch_ids.clear()
		middle_mouse_down = false
		_left_down = false
		_left_dragging = false
		_mouse_inside = false
		box_select_changed.emit(Rect2(), false)
	elif what == NOTIFICATION_WM_MOUSE_EXIT:
		_mouse_inside = false

func _now_seconds() -> float:
	return float(Time.get_ticks_msec()) / 1000.0
