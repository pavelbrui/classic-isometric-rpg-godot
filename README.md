# Classic Isometric RPG — Godot prototype

A self-contained 2D isometric tactical-RPG prototype using original synthetic game data. P0 and P1 functionality is present; **P2 is in progress**, not complete. The prototype includes a 24×24 mission, a three-hero party, NPCs and enemies, fixed-tick simulation, abilities, bounded AI, dialogue/quests, inventory, campaign state, versioned saves, touch gesture recognition, and a synthetic-only importer/validator.

## Requirements and checks

Godot **4.7.2 stable**, GDScript and Compatibility renderer are required. Run `godot --path .` to open the project and `./tools/check.sh` for project import, the original P0/P1 regressions, localization tests, GUT tests and headless scene smoke.

The latest complete check passed **83 P0/P1 checks**, **13 localization checks**, and **3 GUT tests with 19 assertions**. A single-threaded Web/PWA debug export also ran in desktop Chromium, including phone-sized portrait and landscape emulation. In a Russian-language touch-emulated Chromium context, the Save button and reload restored a saved state. This is not a real iPhone or Safari test. See [P2 status](docs/P2_STATUS.md).

## Web prototype

With the matching Godot 4.7.2 Web export templates installed:

```sh
mkdir -p export/iphone-web
godot --headless --path . --export-debug Web export/iphone-web/index.html
python3 -m http.server 8000 --directory export/iphone-web
```

Open the served URL in a compatible browser. PWA/service-worker features require a secure HTTPS origin or localhost; hosting only the files on a local file URL is insufficient. The browser keeps saves locally in its own storage; they can be removed when site data is cleared or evicted and do not sync across devices. The build is a prototype, not a native iOS app. The game starts paused so the player can examine the map before pressing Start.

## Controls

Tap/click a hero, then an open cell to move. Tap/click a hostile unit to use Spark, or an NPC to speak when adjacent. Drag to pan and pinch or use the mouse wheel to zoom; F and E trigger the Spark and Talk actions. The panel can be collapsed with Menu. HUD labels use English/Russian translation keys based on locale, but some simulation and content messages remain English.

## Structure and provenance

`simulation/` contains the independent game state and rules; `content/` contains the mission data and validated loader; `presentation/`, `input/`, `app/`, and `scenes/` implement the view and controls; `persistence/` contains versioned local saves; `localization/` contains the bilingual catalog; `editor/` contains synthetic importer/validators; and `tests/`, `tools/`, and `addons/gut/` contain development checks. GUT's exact version, origin and licenses are recorded in [its provenance](tests/gut/PROVENANCE.md).

No original Allods/Rage of Mages resources or protected dialogue are included. The importer accepts a synthetic `SYN1` fixture, not original game files. See [PROVENANCE.md](PROVENANCE.md), [P1 status](docs/P1_STATUS.md), [P2 status](docs/P2_STATUS.md), and [phone architecture](docs/PHONE_ARCHITECTURE.md).

## Scope and remaining checks

P2 tasks 23–30 were approved but are not all finished. Real-device touch testing, Windows and Android builds, Android lifecycle/profile testing, performance comparisons and the go/no-go review remain open. Native iOS export requires macOS with Xcode. P3 has no agreed definition yet. This remains an early technical prototype, not the complete game.
