# Input layer

`input_router.gd` turns raw input into RTS signals; `gesture_recognizer.gd`
is the pure touch-gesture state machine (unit-tested in
`tests/gut/test_touch_camera_hud.gd`).

Touch:
- tap = smart order (move / attack / talk),
- one-finger drag = camera pan,
- two-finger pinch = zoom around the midpoint, plus midpoint pan.

A tap only fires for a lone, short, nearly still touch: after a pinch or
a pan the release never becomes an order. Once one finger is tracked on
the map, a second finger is claimed before the GUI sees it, so pinch
works even when a finger lands on a HUD panel/button, and that button
does not fire when the pinch ends. HUD panel backgrounds and labels are
mouse-filter IGNORE, so gestures pass through them to the map; only real
controls claim touches.

Mouse/keyboard: left select (drag = box, Shift = additive), right smart
order, middle-drag / WASD / arrows / screen edge = camera, wheel = zoom,
Space pause, 1-4 hero, Tab all, X attack-move, Z stop, H hold,
[ ] speed, F spark, E talk, C center hero, Home whole-map overview,
Esc cancel, +/- zoom.
