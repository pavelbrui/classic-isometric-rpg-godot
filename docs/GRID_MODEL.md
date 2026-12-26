# Grid model

## Coordinates and projection

The synthetic mission uses a 24×24 grid of integer cells `(x, y)`, with `(0, 0)` at the map's upper-left. The presentation is a flat, square-cell, 2D overhead view. Each cell is 48×48 world units; the center used for units and clicks is:

```text
local_x = 48 × (x + 0.5)
local_y = 48 × (y + 0.5)
```

The inverse conversion floors each coordinate divided by 48, so a tap at the boundary belongs to the next cell and positions below zero remain out of bounds. `GridMath` uses this mapping; generated `TileSet` cells are square, and regression tests check that both mappings agree with `TileMapLayer.map_to_local`.

A cell is in bounds when `0 ≤ x < width` and `0 ≤ y < height`. There is no elevation or height change: every cell lies on the same flat plane. The equal camera scale on X and Y preserves square geometry on screen.

## Walkability, occupancy, and cost

A cell is walkable when it is in bounds, is not in `blocked_cells`, and is not occupied by another unit. `occupied_cells` maps a cell to its unit ID; pathfinding may ignore the moving unit's own ID at its start. `GridState` applies destination occupancy and blocked-cell checks when moving a unit.

Terrain cost is a positive multiplier stored in `terrain_weights`; values are clamped to a minimum of `0.1`. Unspecified cells use the pathfinder's default multiplier. `AStarGrid2D` uses square cells, permits diagonal movement, marks blocked and currently occupied cells solid, and receives the terrain multipliers for in-bounds weighted cells.

Blocked cells and occupancy are the model for static and dynamic obstruction respectively. Path queries rebuild their AStar grid from the current `GridState`, so new occupancy is reflected in subsequent path results. The rendering layers do not determine collision or combat truth.

## Click/tap movement

The player selects a hero, then taps or clicks an open square. `MissionView` converts the pointer's world position to one logical cell, shows the square gold destination marker, and enqueues the existing `move` command. The fixed-tick simulation and `GridState` pathfinder remain authoritative for movement, blockers, occupancy, and arrival; the view does not move units directly.
