class_name GridState
extends RefCounted

var width: int = 0
var height: int = 0
var blocked_cells: Dictionary = {}
var occupied_cells: Dictionary = {}
var terrain_weights: Dictionary = {}
var blocking_revision: int = 0

func configure(map_width: int, map_height: int, blocked: Array, weights: Dictionary = {}) -> void:
	width = map_width
	height = map_height
	blocked_cells.clear()
	occupied_cells.clear()
	terrain_weights.clear()
	for value in blocked:
		if typeof(value) != TYPE_ARRAY or value.size() < 2:
			continue
		var cell := Vector2i(int(value[0]), int(value[1]))
		blocked_cells[cell] = true
	for cell_key in weights.keys():
		terrain_weights[cell_key] = maxf(0.1, float(weights[cell_key]))
	blocking_revision += 1

func is_in_bounds(cell: Vector2i) -> bool:
	return GridMath.is_cell_in_bounds(cell, width, height)

func is_walkable(cell: Vector2i, ignore_unit_id: String = "") -> bool:
	if not is_in_bounds(cell) or blocked_cells.has(cell):
		return false
	if occupied_cells.has(cell) and str(occupied_cells[cell]) != ignore_unit_id:
		return false
	return true

func place_unit(unit_id: String, cell: Vector2i) -> bool:
	if unit_id.is_empty() or not is_walkable(cell):
		return false
	occupied_cells[cell] = unit_id
	blocking_revision += 1
	return true

func move_unit(unit_id: String, from_cell: Vector2i, to_cell: Vector2i) -> bool:
	if unit_id.is_empty() or not is_in_bounds(to_cell) or blocked_cells.has(to_cell):
		return false
	if from_cell == to_cell:
		return occupied_cells.has(from_cell) and str(occupied_cells[from_cell]) == unit_id
	if not occupied_cells.has(from_cell) or str(occupied_cells[from_cell]) != unit_id:
		return false
	if occupied_cells.has(to_cell) and str(occupied_cells[to_cell]) != unit_id:
		return false
	occupied_cells.erase(from_cell)
	occupied_cells[to_cell] = unit_id
	blocking_revision += 1
	return true

func remove_unit(unit_id: String, from_cell: Vector2i) -> void:
	if occupied_cells.has(from_cell) and str(occupied_cells[from_cell]) == unit_id:
		occupied_cells.erase(from_cell)
		blocking_revision += 1

func set_blocked(cell: Vector2i, blocked: bool) -> bool:
	if not is_in_bounds(cell):
		return false
	if blocked:
		if occupied_cells.has(cell):
			return false
		if blocked_cells.has(cell):
			return true
		blocked_cells[cell] = true
	else:
		if not blocked_cells.has(cell):
			return true
		blocked_cells.erase(cell)
	blocking_revision += 1
	return true

func find_path(start_cell: Vector2i, goal_cell: Vector2i, moving_unit_id: String = "") -> Array[Vector2i]:
	var empty_path: Array[Vector2i] = []
	if not is_in_bounds(start_cell) or not is_walkable(goal_cell, moving_unit_id):
		return empty_path
	if start_cell == goal_cell:
		empty_path.append(start_cell)
		return empty_path

	var pathfinder := AStarGrid2D.new()
	pathfinder.region = Rect2i(Vector2i.ZERO, Vector2i(width, height))
	pathfinder.cell_shape = AStarGrid2D.CELL_SHAPE_SQUARE
	# Never cut corners through walls/water (web pathfinding parity).
	pathfinder.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	pathfinder.update()

	for blocked_cell in blocked_cells.keys():
		pathfinder.set_point_solid(blocked_cell, true)
	for occupied_cell in occupied_cells.keys():
		if str(occupied_cells[occupied_cell]) != moving_unit_id:
			pathfinder.set_point_solid(occupied_cell, true)
	for weighted_cell in terrain_weights.keys():
		if is_in_bounds(weighted_cell):
			pathfinder.set_point_weight_scale(weighted_cell, float(terrain_weights[weighted_cell]))

	var result: Array[Vector2i] = []
	for cell in pathfinder.get_id_path(start_cell, goal_cell):
		result.append(cell)
	return result

## Nearest walkable cell to `target` within `max_radius` (Chebyshev rings),
## or Vector2i(-1, -1). Used to pull orders aimed at blocked/occupied cells
## to a reachable neighbour instead of rejecting them outright.
func find_nearest_walkable(target: Vector2i, max_radius: int = 4, ignore_unit_id: String = "") -> Vector2i:
	if is_walkable(target, ignore_unit_id):
		return target
	for radius in range(1, max_radius + 1):
		var best := Vector2i(-1, -1)
		var best_distance := 1e9
		for dy in range(-radius, radius + 1):
			for dx in range(-radius, radius + 1):
				if maxi(absi(dx), absi(dy)) != radius:
					continue
				var cell := target + Vector2i(dx, dy)
				if not is_walkable(cell, ignore_unit_id):
					continue
				var distance := Vector2(dx, dy).length()
				if distance < best_distance:
					best_distance = distance
					best = cell
		if best != Vector2i(-1, -1):
			return best
	return Vector2i(-1, -1)
