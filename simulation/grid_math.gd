class_name GridMath
extends RefCounted

## Allods-style top-down projection: square 64x64 cells, viewed from
## above-and-slightly-behind like the original game (not the web
## AllodisWorld 2:1 isometric diamond, which lives in the archive
## branch). Simulation stays on integer grid cells; only this
## presentation projection maps cells to pixels. +x runs right,
## +y runs down the screen.
const CELL_SIZE := 64.0
const TILE_SIZE := Vector2i(64, 64)
const HALF_W := 32.0
const HALF_H := 32.0

## Continuous grid coordinates -> local pixels. (0,0) is the north-west
## corner of cell (0,0); one grid unit is one 64px square cell.
static func grid_to_local(grid_position: Vector2) -> Vector2:
	return grid_position * CELL_SIZE

## Centre of a cell in local pixels (where a unit's feet stand).
static func cell_to_local(cell: Vector2i) -> Vector2:
	return grid_to_local(Vector2(float(cell.x) + 0.5, float(cell.y) + 0.5))

static func local_to_grid(local_position: Vector2) -> Vector2:
	return local_position / CELL_SIZE

static func local_to_cell(local_position: Vector2) -> Vector2i:
	var grid_position := local_to_grid(local_position)
	return Vector2i(floori(grid_position.x), floori(grid_position.y))

## Affine transform mapping a square-crop map texture (one square block
## of pixels per grid cell) onto the top-down projection: a plain
## uniform scale to 64px per cell, no warp, so a locally decoded
## original-map image aligns with actors/fog/picking as-is.
static func square_texture_transform(texture_size: Vector2, map_width: int, map_height: int) -> Transform2D:
	if texture_size.x <= 0.0 or texture_size.y <= 0.0 or map_width <= 0 or map_height <= 0:
		return Transform2D.IDENTITY
	var cell_px := Vector2(texture_size.x / float(map_width), texture_size.y / float(map_height))
	return Transform2D(Vector2(CELL_SIZE / cell_px.x, 0.0), Vector2(0.0, CELL_SIZE / cell_px.y), Vector2.ZERO)

static func map_center(width: int, height: int) -> Vector2:
	return grid_to_local(Vector2(float(width) * 0.5, float(height) * 0.5))

## Pixel bounds of the whole rectangular top-down map.
static func map_bounds(width: int, height: int) -> Rect2:
	return Rect2(Vector2.ZERO, Vector2(float(width), float(height)) * CELL_SIZE)

## Square polygon (NW, NE, SE, SW) for one cell, optionally shrunk
## toward the centre. The historic name is kept so existing callers
## (fog, previews, terrain) keep working; the shape is the top-down
## square cell now, not a diamond.
static func cell_diamond(cell: Vector2i, shrink: float = 0.0) -> PackedVector2Array:
	var center := cell_to_local(cell)
	var half := HALF_W - shrink
	return PackedVector2Array([
		center + Vector2(-half, -half),
		center + Vector2(half, -half),
		center + Vector2(half, half),
		center + Vector2(-half, half),
	])

## Readable alias for new top-down code.
static func cell_square(cell: Vector2i, shrink: float = 0.0) -> PackedVector2Array:
	return cell_diamond(cell, shrink)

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
