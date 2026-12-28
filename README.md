# Classic Isometric RPG — Godot

An isometric party RPG in Godot 4.7.2 (GDScript, Compatibility renderer),
being brought to parity with the web project
[pavelbrui/AllodisWorld](https://github.com/pavelbrui/AllodisWorld) and
the open Allods sources — see [docs/PARITY_ROADMAP.md](docs/PARITY_ROADMAP.md)
for the batch plan and [docs/THIRD_PARTY_SOURCES.md](docs/THIRD_PARTY_SOURCES.md)
for the legal frame. Built-in content is original; exact original Allods
files are only ever read locally from outside the repository.

## Run and check

```sh
godot --path .            # play
./tools/check.sh          # import + regression + localization + GUT + smoke
```

Godot **4.7.2 stable** is required (`GODOT_BIN=/path/to/godot ./tools/check.sh`
if it is not on PATH). For a screenshot under a virtual display:
`xvfb-run godot --path . --script res://tools/capture_screenshot.gd -- /tmp/shot.png start`.

Web export (with matching 4.7.2 templates): `godot --headless --path .
--export-debug Web export/iphone-web/index.html`, then serve that folder
over HTTP. Saves live in browser storage and do not sync.

## Controls (RTS)

- **Left click** select hero; **drag** box-select; **Shift+click** add;
  **1–6** select hero, **Tab** whole party.
- **Right click** smart order: ground = move in formation, enemy =
  attack, NPC = walk up and talk. **X** then right-click = attack-move,
  **Z** stop, **H** hold-position stance.
- **Space** pause, **[ ]** game speed 0.5×–3×, **F** Spark, **E** talk,
  **Esc** cancel targeting.
- **Camera**: WASD/arrows, screen edge, or middle-drag; **wheel** zoom
  to cursor; **C** center on selected hero, **Home** overview.
- **Touch**: tap = smart order, drag = pan, pinch = zoom.

## What works today

Isometric 64×32 maps with procedural neighbour-aware terrain
(rivers/bridges/roads/forest/ruins), **21 campaign missions** with
briefing/objectives/summary (party grows by chapter: Nyx ch.3, Sella
ch.7, Mira ch.11; gates/levers, defence waves, caravan/escort routes,
patrols, treasure chests), party combat with 31 spells in 6 schools (incl. Wall of Earth,
Blizzard, Prismatic Spray, Animate Dead ultimates), two-axis combat
(attack-vs-defence, absorption, damage ranges, weapon-class
resistances, crits), support + offensive autocast, walk-and-cast spell targeting with range ring, enemy casters,
succubus charm (mission 19), downed heroes with bleed-out/revive, aggro/
leash/patrol AI with grades 1–5 and boss phases, party stances,
3-state fog of war, minimap with event pings, order bar and objective
tracker, typewriter dialogues with portraits, procedural items
(material × quality × affix), 6 equipment slots, potions, durability,
inventory/trade/forge, 3 towns with finite merchant shelves (living plaza: click buildings, day/night cycle),
mercenaries, temple/school/forge services, town quest givers, inn
quest board, attribute training, kill contracts, MagCap enchanting,
unique items and equipment sets (set speed really moves you), reputation pricing, chargen-lite,
difficulty/speed/autopause,
accessibility options, mid-mission saves (3 slots) plus versioned
campaign saves, procedural SFX/music with local overrides, EN/RU
localization.

## Local import of the original (your files only)

Put your own original-game files under the Godot user directory
(`user://` — on Linux `~/.local/share/godot/app_userdata/<project>`,
on Windows `%APPDATA%\Godot\app_userdata\<project>`, on macOS
`~/Library/Application Support/Godot/app_userdata/<project>`) and
they are picked up at runtime — nothing is copied into this repo:

- `user://maps/*.alm` — original maps appear in the mission selector
  and play with the full party: faithful M7R parser, type-7 script
  trigger machine (group orders, casts, cell traps, diplomacy, items,
  gold, win/lose…), type-12 music areas.
- `user://import/` — `.res`/`.reg`/`.256`/`.16a`/`.16`/`.pal`/
  `data.bin` and `missionNN.txt`/`eventNN.txt` texts: registry-bound
  and slot-named sprites are extracted to `user://sprites` with
  owner/grade palette recolor and silhouette shadows/contours,
  `data.bin` gives exact unit stats, event texts feed script
  messages.
- `user://sprites/<slot>.png`, `user://audio/<slot>.wav` (including
  `music_b00.wav`…`music_b16.wav` for imported music areas) override
  the procedural defaults.

Unsupported script opcodes are reported, never silently dropped.
Format facts follow againrom/againrom-knowledge (CC BY 4.0) and
rageofmages/madwareru (MIT); see
[docs/THIRD_PARTY_SOURCES.md](docs/THIRD_PARTY_SOURCES.md). The import
readers are verified on synthetic buffers; real archive files are the
main unverified piece — see [docs/PARITY_ROADMAP.md](docs/PARITY_ROADMAP.md).

## Structure

`simulation/` game rules (grid, pathfinding, AI, abilities, economy),
`content/` mission fixtures + validated loader, `presentation/` iso
terrain/props/actors/HUD screens, `input/` RTS mouse/touch/keyboard
router, `app/` main scene wiring, `persistence/` saves,
`localization/` EN/RU catalog, `tests/` + `tools/` checks,
`addons/gut/` test framework, `addons/pixel_ui_fantasy/` UI art.

## Provenance and attribution

Every tracked file's origin is registered in [PROVENANCE.md](PROVENANCE.md).
No original Allods/Rage of Mages files are checked in or packaged.
Native-only loaders (`presentation/private_local_original_*.gd`) can read
the owner's private reference files from outside the project tree;
missing files or Web builds fall back to the built-in presentation.

HUD frame/buttons/icons are adapted from **Pixel UI Fantasy Free by
heyheythere** — https://heyheythere.itch.io/pixel-ui-fantasy-free —
**CC BY 4.0** (license in `addons/pixel_ui_fantasy/LICENSE.txt`, source
revision `5847f0960b6aa0141726f8990768392faba556c0`).
