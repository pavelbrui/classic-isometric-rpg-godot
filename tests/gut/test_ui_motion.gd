extends GutTest

const UiMotionScript = preload("res://presentation/ui_motion.gd")
const SettingsServiceScript = preload("res://persistence/settings_service.gd")

func after_each() -> void:
	UiMotionScript.set_reduce_motion(false)

func test_reduce_motion_setting_defaults_off_and_round_trips() -> void:
	assert_false(bool(SettingsServiceScript.sanitize({}).reduce_motion))
	assert_true(bool(SettingsServiceScript.sanitize({"reduce_motion": true}).reduce_motion))

func test_animate_in_is_instant_with_reduce_motion() -> void:
	UiMotionScript.set_reduce_motion(true)
	var panel := PanelContainer.new()
	panel.size = Vector2(200, 100)
	add_child_autofree(panel)
	panel.modulate.a = 0.2
	UiMotionScript.animate_in(panel)
	assert_eq(panel.modulate.a, 1.0)
	assert_eq(panel.scale, Vector2.ONE)

func test_press_feedback_connects_once_and_respects_reduce_motion() -> void:
	var button := Button.new()
	button.size = Vector2(100, 48)
	add_child_autofree(button)
	UiMotionScript.add_press_feedback(button)
	UiMotionScript.add_press_feedback(button)
	assert_eq(button.button_down.get_connections().size(), 1)
	UiMotionScript.set_reduce_motion(true)
	button.button_down.emit()
	assert_eq(button.scale, Vector2.ONE)
