class_name FogOfWar
extends RefCounted

## 3-state fog (web parity): 0 unseen, 1 explored (remembered), 2 visible.
## Heroes reveal a vision radius (web parity; trees do not punch holes in it).

const UNSEEN := 0
const EXPLORED := 1
const VISIBLE := 2
const HERO_VISION := 8.0

var width: int = 0
var height: int = 0
var states: PackedByteArray = PackedByteArray()
var revision: int = 0

func configure(map_width: int, map_height: int) -> void:
	width = map_width
	height = map_height
	states = PackedByteArray()
	states.resize(width * height)
	revision += 1

func state_at(cell: Vector2i) -> int:
	if cell.x < 0 or cell.y < 0 or cell.x >= width or cell.y >= height:
		return UNSEEN
	return states[cell.y * width + cell.x]

func is_visible(cell: Vector2i) -> bool:
	return state_at(cell) == VISIBLE

func is_explored(cell: Vector2i) -> bool:
	return state_at(cell) >= EXPLORED

## Returns true when any cell changed (caller redraws overlays/minimap).
func update(mission_state: Variant) -> bool:
	var changed := false
	for i in range(states.size()):
		if states[i] == VISIBLE:
			states[i] = EXPLORED
			changed = true
	for unit in mission_state.all_units_sorted():
		if unit.kind != "hero" or not unit.is_alive():
			continue
		var radius := int(ceil(HERO_VISION))
		for dy in range(-radius, radius + 1):
			for dx in range(-radius, radius + 1):
				if Vector2(dx, dy).length() > HERO_VISION:
					continue
				var cell: Vector2i = unit.cell + Vector2i(dx, dy)
				if cell.x < 0 or cell.y < 0 or cell.x >= width or cell.y >= height:
					continue
				var index := cell.y * width + cell.x
				if states[index] != VISIBLE:
					states[index] = VISIBLE
					changed = true
	if changed:
		revision += 1
	return changed

## Explored cells for saves (visible state is recomputed on load).
func explored_indices() -> Array[int]:
	var result: Array[int] = []
	for i in range(states.size()):
		if states[i] >= EXPLORED:
			result.append(i)
	return result

func restore_explored(indices: Array) -> void:
	for value in indices:
		var index := int(value)
		if index >= 0 and index < states.size() and states[index] == UNSEEN:
			states[index] = EXPLORED
	revision += 1
