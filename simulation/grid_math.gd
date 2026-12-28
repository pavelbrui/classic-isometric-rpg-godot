class_name GridMath
extends RefCounted

## Isometric 2:1 projection, matching the web AllodisWorld renderer
## (TILE_W=64, TILE_H=32). Simulation stays on integer grid cells; only the
## presentation projection changed from the old square top-down view.
const TILE_SIZE := Vector2i(64, 32)
const HALF_W := 32.0
const HALF_H := 16.0

## Continuous grid coordinates -> local pixels. (0,0) is the north corner of
## cell (0,0); +x runs down-right, +y runs down-left.
static func grid_to_local(grid_position: Vector2) -> Vector2:
	return Vector2((grid_position.x - grid_position.y) * HALF_W, (grid_position.x + grid_position.y) * HALF_H)

static func cell_to_local(cell: Vector2i) -> Vector2:
	return grid_to_local(Vector2(float(cell.x) + 0.5, float(cell.y) + 0.5))

static func local_to_grid(local_position: Vector2) -> Vector2:
	var a := local_position.x / HALF_W
	var b := local_position.y / HALF_H
	return Vector2((a + b) * 0.5, (b - a) * 0.5)

static func local_to_cell(local_position: Vector2) -> Vector2i:
	var grid_position := local_to_grid(local_position)
	return Vector2i(floori(grid_position.x), floori(grid_position.y))

## Affine transform mapping a square-crop map texture (one square block
## of pixels per grid cell) onto the isometric projection, so a locally
## decoded original-map image aligns with actors/fog instead of sitting
## as an axis-aligned square under iso-positioned units.
static func square_texture_transform(texture_size: Vector2, map_width: int, map_height: int) -> Transform2D:
	if texture_size.x <= 0.0 or texture_size.y <= 0.0 or map_width <= 0 or map_height <= 0:
		return Transform2D.IDENTITY
	var cell_px := Vector2(texture_size.x / float(map_width), texture_size.y / float(map_height))
	var x_axis := Vector2(HALF_W, HALF_H) / cell_px.x
	var y_axis := Vector2(-HALF_W, HALF_H) / cell_px.y
	return Transform2D(x_axis, y_axis, Vector2.ZERO)

static func map_center(width: int, height: int) -> Vector2:
	return grid_to_local(Vector2(float(width) * 0.5, float(height) * 0.5))

## Pixel bounds of the whole isometric diamond.
static func map_bounds(width: int, height: int) -> Rect2:
	var corners := [
		grid_to_local(Vector2.ZERO),
		grid_to_local(Vector2(float(width), 0.0)),
		grid_to_local(Vector2(0.0, float(height))),
		grid_to_local(Vector2(float(width), float(height))),
	]
	var bounds := Rect2(corners[0], Vector2.ZERO)
	for corner in corners:
		bounds = bounds.expand(corner)
	return bounds

## Diamond polygon (N, E, S, W) for one cell, optionally shrunk toward center.
static func cell_diamond(cell: Vector2i, shrink: float = 0.0) -> PackedVector2Array:
	var center := cell_to_local(cell)
	var hw := HALF_W - shrink
	var hh := HALF_H - shrink * 0.5
	return PackedVector2Array([
		center + Vector2(0.0, -hh),
		center + Vector2(hw, 0.0),
		center + Vector2(0.0, hh),
		center + Vector2(-hw, 0.0),
	])

static func is_cell_in_bounds(cell: Vector2i, width: int, height: int) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < width and cell.y < height

static func manhattan_distance(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)

static func cell_distance(a: Vector2i, b: Vector2i) -> float:
	return Vector2(a - b).length()

static func has_line_of_sight(start_cell: Vector2i, end_cell: Vector2i, blocked_cells: Dictionary) -> bool:
	var x := start_cell.x
	var y := start_cell.y
	var dx := absi(end_cell.x - start_cell.x)
	var dy := absi(end_cell.y - start_cell.y)
	var step_x := 1 if start_cell.x < end_cell.x else -1
	var step_y := 1 if start_cell.y < end_cell.y else -1
	var error := dx - dy
	while x != end_cell.x or y != end_cell.y:
		var doubled_error := error * 2
		if doubled_error > -dy:
			error -= dy
			x += step_x
		if doubled_error < dx:
			error += dx
			y += step_y
		var cell := Vector2i(x, y)
		if cell != end_cell and cell != start_cell and blocked_cells.has(cell):
			return false
	return true
