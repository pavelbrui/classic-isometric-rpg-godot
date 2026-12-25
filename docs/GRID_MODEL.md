# Grid model (P0)

## Coordinates and projection

The fixture is a 24×24 grid of integer cells `(x, y)`, with the origin at the top-left cell `(0, 0)`. Each isometric tile uses a 64×32 diamond. Positions are local to the origin of the `TileMapLayer`:

```text
local_x = 32 × (x + y + 1)
local_y = 16 × (-x + y + 1)
```

The inverse projection solves `u = local_x / 32 - 1` and `v = local_y / 16 - 1`, then rounds `x = (u - v) / 2` and `y = (u + v) / 2` to the nearest cell. `GridMath` uses this projection, and a P0 check confirms it agrees with Godot's `TileMapLayer.map_to_local` for representative cells.

A cell is in bounds when `0 ≤ x < width` and `0 ≤ y < height`. P0 has no elevation data or height changes: every cell is on the same flat gameplay plane. The vertical screen displacement in the projection is not a gameplay height value.

## Walkability, occupancy, and cost

A cell is walkable when it is in bounds, is not in `blocked_cells`, and is not occupied by another unit. `occupied_cells` maps a cell to its unit ID; pathfinding may ignore the moving unit's own ID at its start. `GridState` applies destination occupancy and blocked-cell checks when moving a unit.

Terrain cost is a positive multiplier stored in `terrain_weights`; values are clamped to a minimum of `0.1`. Unspecified cells use the pathfinder's default multiplier. `AStarGrid2D` uses isometric-right cells, permits diagonal movement, marks blocked and currently occupied cells solid, and receives the terrain multipliers for in-bounds weighted cells.

Blocked cells and occupancy are the P0 model for static and dynamic obstruction respectively. Path queries rebuild their AStar grid from the current `GridState`, so new occupancy is reflected in subsequent path results. The rendering layers do not determine collision or combat truth.
