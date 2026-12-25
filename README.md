# Classic Isometric RPG — Godot prototype

A self-contained 2D isometric tactical-RPG prototype using original synthetic game data. P0 and P1 functionality is present; **P2 remains in progress**, not complete. The prototype includes a 24×24 mission, a three-hero party, NPCs and enemies, fixed-tick simulation, abilities, bounded AI, dialogue/quests, inventory, campaign state, versioned saves, touch gestures, and a synthetic-only importer/validator.

## Requirements and checks

Godot **4.7.2 stable**, GDScript and the Compatibility renderer are required. Run `godot --path .` to open the project and `./tools/check.sh` for project import, regression checks, localization tests, GUT tests and headless scene smoke.

The latest full check passed **87 regression checks**, **15 localization checks**, and **3 GUT tests with 33 assertions**, followed by a headless scene smoke. A fresh single-threaded Web/PWA debug export ran in desktop Chromium using touch emulation at phone-sized portrait and landscape viewports. The smoke covered EN/RU switching, selecting a hero by tapping the world, moving to an open cell, Save/reload and menu collapse/reopen; it reported zero JavaScript/console errors. This is not a real iPhone/Safari or Android-device test. See [P2 status](docs/P2_STATUS.md).

## Web prototype

With the matching Godot 4.7.2 Web export templates installed:

```sh
mkdir -p export/iphone-web
godot --headless --path . --export-debug Web export/iphone-web/index.html
python3 -m http.server 8000 --directory export/iphone-web
```

Open the served URL in a compatible browser. PWA/service-worker features require a secure HTTPS origin or localhost; a local file URL is insufficient. The Web preset emits a manifest, service worker, offline page and icons, but a custom versioned cache/update policy is not implemented. Saves stay in that browser’s local storage; they may be removed when site data is cleared or evicted and do not sync across devices. This is a prototype, not a native iOS app. The game starts paused so the player can examine the map before pressing Start.

## Controls

Tap/click a hero to select it, then tap/click an open cell to move. Tap/click a hostile unit to use Spark, or an NPC to speak when adjacent. Drag to pan and pinch or use the mouse wheel to zoom; F and E trigger the Spark and Talk actions. The panel can be collapsed with Menu. HUD and supported game-event text use stable EN/RU catalog keys; broader content localization remains tracked work.

## Structure and provenance

`simulation/` contains the independent game state and rules; `content/` contains mission data and its validated loader; `presentation/`, `input/`, `app/`, and `scenes/` implement the view and controls; `persistence/` contains versioned local saves; `localization/` contains the bilingual catalog; `editor/` contains synthetic importer/validators; and `tests/`, `tools/`, and `addons/gut/` contain development checks. GUT's exact version, origin and licenses are recorded in [its provenance](tests/gut/PROVENANCE.md).

No original Allods/Rage of Mages resources or protected dialogue are included. The importer accepts a synthetic `SYN1` fixture, not original game files. See [PROVENANCE.md](PROVENANCE.md), [P1 status](docs/P1_STATUS.md), [P2 status](docs/P2_STATUS.md), [phone architecture](docs/PHONE_ARCHITECTURE.md), and the [P3 phone workflow proposal](docs/P3_PHONE_WORKFLOW_PROPOSAL.md).

## Scope and remaining checks

P2 tasks 23–30 were approved but are not all finished. Real-device iPhone/Safari and Android checks, Windows and Android builds, Android lifecycle/profile testing, comparative performance profiling, compatibility/provenance review and the P2 go/no-go remain open. Native iOS export requires macOS with Xcode. P3 is a proposal only; no P3 implementation is claimed. This is an early technical prototype, not the complete game.
