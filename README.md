# Classic 2D RPG — Godot prototype

A self-contained 2D tactical-RPG prototype using original synthetic game data and a direct top-down square-cell view. P0 and P1 functionality is present; **P2 remains in progress**, not complete. The prototype includes a 24×24 mission, a three-hero party, NPCs and enemies, fixed-tick simulation, abilities, bounded AI, dialogue/quests, inventory, campaign state, versioned saves, touch gestures, and a synthetic-only importer/validator.

## Requirements and checks

Godot **4.7.2 stable**, GDScript and the Compatibility renderer are required. Run `godot --path .` to open the project and `./tools/check.sh` for project import, regression checks, localization tests, GUT tests and headless scene smoke.

The latest full check with private local references present passed **127 regression checks**, **57 localization checks**, and **17 GUT tests with 614 assertions**, followed by a headless scene smoke. The localization catalog contains 193 required keys and 212 bilingual entries. The checks include a touch routed through the input layer to a selected hero's exact destination and arrival, plus a real enemy AI step using an extracted walking frame. Native viewport smoke tests also covered 390×844 and 844×390 layouts. Real iPhone/Safari and Android-device tests remain open. See [P2 status](docs/P2_STATUS.md).

## Web prototype

With the matching Godot 4.7.2 Web export templates installed:

```sh
mkdir -p export/iphone-web
godot --headless --path . --export-debug Web export/iphone-web/index.html
python3 -m http.server 8000 --directory export/iphone-web
```

Open the served URL in a compatible browser. PWA/service-worker features require a secure HTTPS origin or localhost; a local file URL is insufficient. The Web preset emits a manifest, service worker, offline page and icons, but a custom versioned cache/update policy is not implemented. Saves stay in that browser’s local storage; they may be removed when site data is cleared or evicted and do not sync across devices. This is a prototype, not a native iOS app. The game starts paused so the player can examine the map before pressing Start.

## Web-main town and armor port

The pause menu now opens a Plagat town hub using the panorama from [AllodisWorld main at `aacc426`](https://github.com/pavelbrui/AllodisWorld/blob/aacc42693a8ef0991bea50a86a53641fff9ffdb2/src/assets/images/plagat_town_panorama_1798314818861.jpg). Its Market and Blacksmith actions reuse the existing trade and equipment screens. Equipped armor can be improved three times for 25, 50, and 75 gold; each rank adds one armor point and is saved on that item instance. This is a small 2D hub slice, not a port of the web React/Three.js runtime, and combat remains 2D.

## Controls

Tap/click a hero to select it, then tap/click an open square to move; a gold square marks the exact destination. Tap/click a hostile unit to use Spark, or an NPC to speak when adjacent. Select a hero who knows Frost Nova and use its action button to cast it at the nearest enemy in range. Drag to pan and pinch or use the mouse wheel to zoom; F and E trigger the Spark and Talk actions. Menu opens the pause screen. On native local runs with the external references available, the HUD map button selects among seven real map crops; a confirmation warns that switching maps restarts the synthetic test mission. HUD and supported game-event text use stable EN/RU catalog keys; broader content localization remains tracked work.

## Structure and provenance

`simulation/` contains the independent game state and rules; `content/` contains mission data and its validated loader; `presentation/`, `input/`, `app/`, and `scenes/` implement the view and controls; `persistence/` contains versioned local saves; `localization/` contains the bilingual catalog; `editor/` contains synthetic importer/validators; and `tests/`, `tools/`, and `addons/gut/` contain development checks. GUT's exact version, origin and licenses are recorded in [its provenance](tests/gut/PROVENANCE.md).

No original Allods/Rage of Mages game files are checked into, copied into, or packaged from this project. The mission's units, dialogue, quests, combat rules, and save state remain synthetic. On native local runs only, `private_local_original_world.gd` can read external 24×24 crops from `Road.alm`, `Nival.alm`, `town.alm`, `beach_t1.alm`, `cross_t1.alm`, `arena_t1.alm`, and `grave_t1.alm`, plus the original directional and walking frames. The existing UI loader reads menu, inventory, and spellbook references from `/workspace/private-allods2-reference/`. The original files remain outside the repository and exports; a missing source folder or a Web build uses the existing synthetic map, project-authored actors, and fallback UI. The owner authorized this private local use only. See [PROVENANCE.md](PROVENANCE.md), [P1 status](docs/P1_STATUS.md), [P2 status](docs/P2_STATUS.md), [phone architecture](docs/PHONE_ARCHITECTURE.md), and the [P3 phone workflow proposal](docs/P3_PHONE_WORKFLOW_PROPOSAL.md).

## Third-party UI art attribution

The HUD window frame, textured buttons and interaction states, divider, health-bar fill, and selected action icons are adapted from **Pixel UI Fantasy Free by heyheythere** — https://heyheythere.itch.io/pixel-ui-fantasy-free — **CC BY 4.0**. The theme is integrated into this game's original HUD layout and the pack's Latin-1-only bitmap font is replaced at runtime with Godot's fallback font for Russian text. Source files and the complete license are retained in `addons/pixel_ui_fantasy/`; source revision: `5847f0960b6aa0141726f8990768392faba556c0`.

## Private local original map, sprites, and UI

`presentation/private_local_original_world.gd` reads externally rendered 24×24 crops from seven community-client maps and 144 directional plus 992 walking frames for the prototype's nine hero/NPC/enemy IDs. During an active move, the view cycles available source phases for heroes and AI enemies; while paused or idle, it returns to a static directional frame. NPC walk frames are supported if an NPC is moved, although the current synthetic scenario has no NPC movement behavior. The map crops and frames stay outside the Godot project. `presentation/private_local_original_ui.gd` reads the menu background and inventory/spellbook strips. On a wide native screen, the inventory strip opens the equipment window and pauses gameplay. These game files come from `igroglaz/a2`, which declares no repository license; these map crops are not single-player campaign scenarios, and the prototype's story and gameplay rules remain synthetic. MIT applies only to the external `rageofmages-tools` readers, not to the map or images. Paths, SHA-256 values, and the owner's private-local-only permission scope are recorded in [PROVENANCE.md](PROVENANCE.md). The original binaries stay outside this project, Git, and Web export; Web or missing-file runs use the synthetic/fallback presentation.

## Scope and remaining checks

P2 tasks 23–30 were approved but are not all finished. Real-device iPhone/Safari and Android checks, Windows and Android builds, Android lifecycle/profile testing, comparative performance profiling, compatibility/provenance review and the P2 go/no-go remain open. Native iOS export requires macOS with Xcode. P3 is a proposal only; no P3 implementation is claimed. This is an early technical prototype, not the complete game.
