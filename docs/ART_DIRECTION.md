# Original 2D art direction

## Visual brief

A compact, readable 2D isometric fantasy scene with the crisp silhouettes and small, hand-placed pixel clusters associated with older desktop RPGs. The map keeps the existing 64×32 diamond footprint. A restrained forest-green, river-blue, packed-earth, cool-stone, parchment, and worn-brass palette separates terrain, props, units, and controls at gameplay scale. Roads use irregular flagstones; trees, rocks, and characters have individually designed silhouettes rather than generic colored markers. The HUD uses a squared dark-leather panel with narrow brass edging and warm text.

## Authorship and provenance

All new game art in this pass is authored directly in project GDScript as deterministic pixel rectangles, tile surface marks, and hand-positioned color clusters. `presentation/synthetic_atlas.gd` composes the six terrain/ground tiles at runtime; `presentation/original_prop.gd` draws original tree and obstruction variants; and `presentation/original_actor.gd` draws distinct project characters and creatures. The HUD treatment is authored in `app/main.gd`. These are project-owned prototype visuals, not imported or generated from external image files. No Allods/Rage of Mages artwork, maps, interfaces, characters, symbols, names, screenshots, or extracted data were used as source material, and no third-party image, font, or sound assets were added.

The tile IDs, world projection, scene logic, collision state, unit data, input routing, and persistence remain the existing project's source of truth. This document records the new visual intent and asset origin; see [`PROVENANCE.md`](../PROVENANCE.md) for the project-wide asset policy and register.
