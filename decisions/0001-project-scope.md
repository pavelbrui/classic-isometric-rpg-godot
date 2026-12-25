# ADR-0001: prototype scope and boundaries

- **Status:** P0 tasks 1–12 completed; P1 tasks 13–22 approved for implementation. P2 is not approved.
- **Date:** 2026-12-25.
- **Decision:** Build a new 2D isometric prototype in Godot 4.7.2 stable using GDScript. Use the Compatibility renderer as the baseline. Keep the project structured for one codebase targeting Windows, Android, and iOS. P0 established local desktop/headless behavior; P1 adds the roadmap's tasks 13–22 only.
- **Architecture boundary:** Simulation state and commands are independent of presentation nodes. GridState is authoritative for bounds, blocked cells, occupancy, and terrain cost. TileMapLayer is presentation and editor-facing map representation, not the source of combat truth.
- **Prototype content:** One original, synthetic 24×24 mission fixture with three heroes, two NPCs, and four enemies. Tiles are generated in code for test/demo use.
- **Explicit exclusions:** No original Allods/Rage of Mages files, original scripts/dialogue/art/audio/video, third-party game code, network service, cloud resource, payment, publishing, or production deployment. P1 may implement only a synthetic bounded ALM/RES-like importer contract; it must not read original bytes. No P2 or full-game feature work.
- **P0 acceptance:** document provenance and scope; pin and test Godot; create a runnable project with organized layers; provide a single local check command; test cell/world round trips; load and validate the synthetic mission; implement a fixed simulation tick and Move/UseAbility/Interact commands; use AStarGrid2D with solid/weight updates; test movement/combat; render the mission through GroundLayer, DecorLayer, CollisionLayer, Actors, Camera2D, and MissionUI.

## Rationale

A self-contained Godot project avoids inheriting the engine, licensing, platform, and proprietary-data constraints identified in the research. Synthetic content makes the P0 prototype reproducible without distributing original game materials. The fixed simulation contract makes later input, AI, saves, and platform adaptation possible without putting rules in the renderer.

## Revisit when

Revisit this decision before adding original-format importers, redistributing third-party source or assets, targeting online multiplayer, or beginning P2 roadmap work. Those are outside this approval.
