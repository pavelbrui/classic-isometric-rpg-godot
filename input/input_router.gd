class_name InputRouter
extends Node

signal world_tapped(world_position: Vector2)
signal world_hovered(world_position: Vector2)
signal camera_pan_requested(screen_delta: Vector2)
signal camera_zoom_requested(scale: float, screen_anchor: Vector2)
signal camera_center_requested
signal camera_reset_requested
signal ability_requested
signal interact_requested

const GestureRecognizerScript = preload("res://input/gesture_recognizer.gd")
const CAMERA_PAN_SPEED := 520.0

var recognizer: RefCounted = GestureRecognizerScript.new()
var middle_mouse_down: bool = false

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
	if direction != Vector2.ZERO:
		camera_pan_requested.emit(direction.normalized() * CAMERA_PAN_SPEED * delta)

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
		if mouse.button_index == MOUSE_BUTTON_LEFT:
			_handle_gestures(recognizer.feed({"kind": "down" if mouse.pressed else "up", "id": -1, "position": mouse.position, "time": _now_seconds(), "source": "mouse"}))
			get_viewport().set_input_as_handled()
		elif mouse.button_index == MOUSE_BUTTON_MIDDLE:
			middle_mouse_down = mouse.pressed
			get_viewport().set_input_as_handled()
		elif mouse.button_index == MOUSE_BUTTON_WHEEL_UP and mouse.pressed:
			camera_zoom_requested.emit(1.1, mouse.position)
			get_viewport().set_input_as_handled()
		elif mouse.button_index == MOUSE_BUTTON_WHEEL_DOWN and mouse.pressed:
			camera_zoom_requested.emit(0.9, mouse.position)
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		if middle_mouse_down:
			camera_pan_requested.emit(motion.relative)
			get_viewport().set_input_as_handled()
		else:
			world_hovered.emit(get_viewport().get_canvas_transform().affine_inverse() * motion.position)
			_handle_gestures(recognizer.feed({"kind": "move", "id": -1, "position": motion.position, "time": _now_seconds(), "source": "mouse"}))
	elif event is InputEventKey:
		var key := event as InputEventKey
		if not key.pressed or key.echo:
			return
		match key.keycode:
			KEY_F:
				ability_requested.emit()
				get_viewport().set_input_as_handled()
			KEY_E:
				interact_requested.emit()
				get_viewport().set_input_as_handled()
			KEY_LEFT, KEY_A:
				camera_pan_requested.emit(Vector2(48, 0))
				get_viewport().set_input_as_handled()
			KEY_RIGHT, KEY_D:
				camera_pan_requested.emit(Vector2(-48, 0))
				get_viewport().set_input_as_handled()
			KEY_UP, KEY_W:
				camera_pan_requested.emit(Vector2(0, 48))
				get_viewport().set_input_as_handled()
			KEY_DOWN, KEY_S:
				camera_pan_requested.emit(Vector2(0, -48))
				get_viewport().set_input_as_handled()
			KEY_C:
				camera_center_requested.emit()
				get_viewport().set_input_as_handled()
			KEY_HOME:
				camera_reset_requested.emit()
				get_viewport().set_input_as_handled()
			KEY_PLUS, KEY_EQUAL, KEY_KP_ADD:
				camera_zoom_requested.emit(1.1, get_viewport().get_visible_rect().size * 0.5)
				get_viewport().set_input_as_handled()
			KEY_MINUS, KEY_KP_SUBTRACT:
				camera_zoom_requested.emit(0.9, get_viewport().get_visible_rect().size * 0.5)
				get_viewport().set_input_as_handled()

func _handle_gestures(gestures: Array[Dictionary]) -> void:
	for gesture in gestures:
		match str(gesture.get("type", "")):
			"tap":
				var screen_position: Vector2 = gesture.position
				var world_position := get_viewport().get_canvas_transform().affine_inverse() * screen_position
				world_tapped.emit(world_position)
			"long_press":
				var long_press_position: Vector2 = gesture.position
				world_hovered.emit(get_viewport().get_canvas_transform().affine_inverse() * long_press_position)
			"pan":
				camera_pan_requested.emit(gesture.delta)
			"pinch":
				camera_zoom_requested.emit(float(gesture.scale), gesture.center)

func _now_seconds() -> float:
	return float(Time.get_ticks_msec()) / 1000.0

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		recognizer.cancel_all()
		middle_mouse_down = false
