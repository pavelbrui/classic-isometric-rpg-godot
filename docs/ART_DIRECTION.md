# Original 2D art direction

## Visual brief

This is an original 2D homage informed by the broad visual language of classic overhead/dimetric fantasy RPGs, especially the first two Allods games. It is not a reconstruction. The scene is terrain-first: packed earth, grass, stone, water, roads, and clearings carry most of the visual texture; trees and landmarks establish scale; compact actors remain readable through distinct silhouettes, clothing, and equipment. The existing 64×32 isometric diamond footprint and gameplay camera remain the basis of the composition.

Use crisp, hand-placed pixel clusters and restrained forest-green, river-blue, packed-earth, cool-stone, parchment, and worn-brass colors. The map should feel more populated and materially varied than a set of flat icons, while leaving enough open ground to read the route and units. Tree art should have recognizable species silhouettes and a clean transparent edge. The HUD may use a dark-leather frame with narrow brass accents and warm text, but its layout, controls, icons, wording, and content remain original to this project.

## Authorship and provenance

`presentation/synthetic_atlas.gd` composes the six original terrain/ground tiles deterministically at runtime. `assets/original/trees/` contains four tree sprites generated specifically for this project from text prompts, refined from those project-owned outputs, then cleaned and pixel-scaled for crisp transparent sprites. `presentation/original_prop.gd` draws the project’s obstacle variants and renders those trees without changing collision or pathfinding. `presentation/original_actor.gd` draws original project characters and creatures. The HUD and scene composition are styled in `app/main.gd` and `presentation/mission_view.gd`.

The reference galleries and the specific observed frames are linked in [`REFERENCE_NOTES.md`](REFERENCE_NOTES.md). They were consulted only for general historical cues such as terrain texture, vegetation scale, small readable actors, and a framed interface. Their images were not imported, traced, cropped, or supplied to image generation. No Allods/Rage of Mages maps, scenario, dialogue, characters, interface, icons, screenshots, or extracted data are part of the project. No third-party image, font, or sound assets were added.

The tile IDs, world projection, scene logic, collision state, unit data, input routing, localization, and persistence remain the existing project’s source of truth. See [`PROVENANCE.md`](../PROVENANCE.md) for the project-wide asset policy and register.
