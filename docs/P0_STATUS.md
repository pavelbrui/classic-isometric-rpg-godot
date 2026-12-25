# P0 milestone status

**Approval scope:** P0 tasks 1–12 in the main development roadmap only. No P1/P2 implementation is included.

## Implemented scope

- Project decision record, provenance rules/register, Godot 4.7.2 stable pin, Compatibility renderer, and separated project directories.
- One original 24×24 synthetic fixture with 3 heroes, 2 NPCs, 4 enemies, terrain variations, blocked cells, and decorative cells.
- JSON loader validation for dimensions, bounds, unit IDs, spawn collisions, blocked cells, party references, and terrain kinds.
- Reversible isometric cell/world conversion, GridState bounds/occupancy/weights, and AStarGrid2D pathfinding.
- Fixed 20 Hz simulation with queued Move, UseAbility, and Interact commands, plus events.
- Runtime GroundLayer, CollisionLayer, DecorLayer, actor tokens, Camera2D, and MissionUI.
- One-command project import/test/scene-smoke script.

## Not claimed as complete

This P0 slice is not a complete game. It does not implement P1/P2 systems such as party formation/group orders, a progression/quest campaign, inventory/equipment, save/load, full enemy AI, touch gestures, mobile export, or a production-quality asset pipeline. P0 verification runs in the Linux sandbox; no Windows, Android, or iOS device build has been performed.

## Test evidence

The project is pinned to Godot **4.7.2 stable**. The [official Godot archive](https://godotengine.org/download/archive/4.7.2-stable/) lists this as a stable release dated 18 August 2026. The sandbox executable reported `4.7.2.stable.official.ed1daf0bf`.

`./tools/check.sh` passed in the sandbox: it checked the pinned version, completed editor import/script parsing, ran **23 automated checks**, and loaded the main mission scene headlessly. The checks include all 576 coordinate round-trips, agreement between the custom projection and `TileMapLayer`, fixture counts/validation, blocked and occupied-cell pathing, diagonal/unreachable AStar paths, fixed-tick behavior, movement, Spark damage, and NPC interaction.

The sandbox has no display server, so a desktop window/screenshot was not visually inspected. Windows, Android, and iOS exports or device builds have not been performed; those are outside this P0 verification.
