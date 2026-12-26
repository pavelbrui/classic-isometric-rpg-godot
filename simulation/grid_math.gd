class_name GridMath
extends RefCounted

const TILE_SIZE := Vector2i(48, 48)

static func cell_to_local(cell: Vector2i) -> Vector2:
	return Vector2((float(cell.x) + 0.5) * float(TILE_SIZE.x), (float(cell.y) + 0.5) * float(TILE_SIZE.y))

static func local_to_cell(local_position: Vector2) -> Vector2i:
	return Vector2i(floori(local_position.x / float(TILE_SIZE.x)), floori(local_position.y / float(TILE_SIZE.y)))

static func map_center(width: int, height: int) -> Vector2:
	return Vector2(float(width) * float(TILE_SIZE.x) * 0.5, float(height) * float(TILE_SIZE.y) * 0.5)

static func is_cell_in_bounds(cell: Vector2i, width: int, height: int) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < width and cell.y < height

static func manhattan_distance(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)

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
