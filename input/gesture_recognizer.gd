class_name GestureRecognizer
extends RefCounted

## Touch gestures for the battlefield camera:
## - one finger: tap (smart order) or drag (pan);
## - two fingers: pinch zoom around the midpoint plus midpoint pan.
## A tap only fires for a lone, short, nearly still touch: once a
## second finger joins (pinch) or the finger travels (pan), the
## release can never become a tap/order. Extra fingers beyond two
## are ignored so they cannot corrupt the pinch baseline.

const TAP_MAX_DISTANCE := 18.0
# Generous: event timestamps are taken when the engine processes
# the touch, so a slow frame (phone WebView, first seconds after
# load) must not turn a clean tap into a non-event.
const TAP_MAX_DURATION := 0.7

var pointers: Dictionary = {}
var previous_pinch_distance: float = 0.0
var previous_pinch_center: Vector2 = Vector2.ZERO

func feed(sample: Dictionary) -> Array[Dictionary]:
	var kind := str(sample.get("kind", ""))
	var pointer_id := int(sample.get("id", -1))
	var position: Vector2 = sample.get("position", Vector2.ZERO)
	var time_seconds := float(sample.get("time", 0.0))
	var gestures: Array[Dictionary] = []

	match kind:
		"down":
			if pointers.has(pointer_id) or pointers.size() >= 2:
				return gestures
			pointers[pointer_id] = {"start": position, "position": position, "pan_anchor": position, "down_time": time_seconds, "tap_allowed": pointers.is_empty(), "moved": false, "source": str(sample.get("source", "touch"))}
			if pointers.size() >= 2:
				for active_id in pointers.keys():
					pointers[active_id].tap_allowed = false
				_update_pinch_baseline()
		"move":
			if not pointers.has(pointer_id):
				return gestures
			var old_center := _pointer_center()
			var pointer: Dictionary = pointers[pointer_id]
			pointer.position = position
			if Vector2(pointer.start).distance_to(position) > TAP_MAX_DISTANCE:
				pointer.moved = true
			if pointers.size() == 1:
				if bool(pointer.moved):
					# First pan carries the whole travel past the tap
					# threshold, so the map stays glued to the finger.
					var delta := position - Vector2(pointer.pan_anchor)
					pointer.pan_anchor = position
					if delta.length_squared() > 0.0:
						gestures.append({"type": "pan", "delta": delta, "position": position})
			else:
				var ids := pointers.keys()
				var center := _pointer_center()
				var distance := _pointer_distance()
				if previous_pinch_distance > 0.001 and distance > 0.001:
					var scale := distance / previous_pinch_distance
					if absf(scale - 1.0) > 0.002:
						gestures.append({"type": "pinch", "scale": scale, "center": center})
				var center_delta := center - old_center
				if center_delta.length_squared() > 0.0:
					gestures.append({"type": "pan", "delta": center_delta, "position": center})
				previous_pinch_distance = distance
				previous_pinch_center = center
				if ids.is_empty():
					_reset_pinch()
		"up":
			if not pointers.has(pointer_id):
				return gestures
			var pointer_up: Dictionary = pointers[pointer_id]
			if pointers.size() == 1 and bool(pointer_up.tap_allowed) and not bool(pointer_up.moved):
				var duration := time_seconds - float(pointer_up.down_time)
				if duration <= TAP_MAX_DURATION:
					gestures.append({"type": "tap", "position": position})
				elif str(pointer_up.get("source", "touch")) == "touch":
					gestures.append({"type": "long_press", "position": position})
			pointers.erase(pointer_id)
			if pointers.size() < 2:
				_reset_pinch()
			if pointers.size() == 1:
				var remaining_id = pointers.keys()[0]
				pointers[remaining_id].tap_allowed = false
				pointers[remaining_id].start = pointers[remaining_id].position
				pointers[remaining_id].pan_anchor = pointers[remaining_id].position
				pointers[remaining_id].moved = true
		_:
			return gestures
	return gestures

func active_pointer_count() -> int:
	return pointers.size()

func has_pointer(pointer_id: int) -> bool:
	return pointers.has(pointer_id)

func cancel_all() -> void:
	pointers.clear()
	_reset_pinch()

func _pointer_center() -> Vector2:
	var values: Array = pointers.values()
	if values.is_empty():
		return Vector2.ZERO
	if values.size() == 1:
		return values[0].position
	return (Vector2(values[0].position) + Vector2(values[1].position)) * 0.5

func _pointer_distance() -> float:
	var values: Array = pointers.values()
	if values.size() < 2:
		return 0.0
	return Vector2(values[0].position).distance_to(Vector2(values[1].position))

func _update_pinch_baseline() -> void:
	previous_pinch_distance = _pointer_distance()
	previous_pinch_center = _pointer_center()

func _reset_pinch() -> void:
	previous_pinch_distance = 0.0
	previous_pinch_center = Vector2.ZERO
