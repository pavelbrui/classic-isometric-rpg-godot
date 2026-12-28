class_name UiMotion
extends RefCounted

## Gentle UI motion (docs/UI_DESIGN.md): panels fade/scale in over
## ~0.22 s, buttons answer hover/press with a small scale. The
## reduce_motion setting turns all of it off instantly.

static var reduce_motion: bool = false


static func set_reduce_motion(enabled: bool) -> void:
	reduce_motion = enabled


## Fade + slight scale-up entrance. Safe to call on a control whose
## position is owned by layout code (scale pivot is its centre).
static func animate_in(control: Control, duration: float = 0.22) -> void:
	if control == null:
		return
	_kill_tween(control)
	if reduce_motion or duration <= 0.0 or not control.is_inside_tree():
		control.modulate.a = 1.0
		control.scale = Vector2.ONE
		return
	control.pivot_offset = control.size * 0.5
	control.modulate.a = 0.0
	control.scale = Vector2(0.97, 0.97)
	var tween := control.create_tween()
	tween.set_parallel(true)
	tween.tween_property(control, "modulate:a", 1.0, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(control, "scale", Vector2.ONE, duration).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	control.set_meta("ui_motion_tween", tween)


static func animate_fade(control: Control, duration: float = 0.18) -> void:
	if control == null:
		return
	_kill_tween(control)
	if reduce_motion or duration <= 0.0 or not control.is_inside_tree():
		control.modulate.a = 1.0
		return
	control.modulate.a = 0.0
	var tween := control.create_tween()
	tween.tween_property(control, "modulate:a", 1.0, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	control.set_meta("ui_motion_tween", tween)


## Hover grows a touch, press squashes a touch. Connect once per
## button; the live reduce_motion flag is read on every event.
static func add_press_feedback(button: Button) -> void:
	if button == null or button.has_meta("ui_motion_feedback"):
		return
	button.set_meta("ui_motion_feedback", true)
	button.mouse_entered.connect(func() -> void: _scale_to(button, 1.03))
	button.mouse_exited.connect(func() -> void: _scale_to(button, 1.0))
	button.button_down.connect(func() -> void: _scale_to(button, 0.96))
	button.button_up.connect(func() -> void: _scale_to(button, 1.03 if button.is_hovered() else 1.0))


static func _scale_to(button: Button, target: float) -> void:
	if reduce_motion or button.disabled:
		button.scale = Vector2.ONE
		return
	_kill_tween(button)
	button.pivot_offset = button.size * 0.5
	var tween := button.create_tween()
	tween.tween_property(button, "scale", Vector2(target, target), 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	button.set_meta("ui_motion_tween", tween)


static func _kill_tween(control: Control) -> void:
	if control.has_meta("ui_motion_tween"):
		var tween: Variant = control.get_meta("ui_motion_tween")
		if tween is Tween and (tween as Tween).is_valid():
			(tween as Tween).kill()
		control.remove_meta("ui_motion_tween")
