# Godot ← AllodisWorld parity roadmap

Goal: bring everything good from the web project
[pavelbrui/AllodisWorld](https://github.com/pavelbrui/AllodisWorld)
(main `1916e6e`, 30 missions, batches 1–10) and from the open Allods
sources (see [THIRD_PARTY_SOURCES.md](THIRD_PARTY_SOURCES.md)) into this
Godot project, in order, each batch verified and merged before the next.

Legal frame (unchanged): exact original Allods content only through the
player's local file import; nothing from Nival (maps, assets, texts,
binaries) is committed. Built-in content is original/inspired. CC-BY/MIT
specs are used with attribution; GPL code is reference only.

## Audit summary (2026-12-28, base `885a172`)

What was actually there: a square top-down 48px grid (not isometric),
24×24 first map of flat noise tiles with a grey void beyond the edge,
tap-to-move for one hero (left click did everything, right click did
nothing, clicking an enemy said "select a spell first"), drag-pan
conflicting with selection, enemies with global aggro crossing the whole
map, diagonal corner-cutting through walls, movement orders cancelled on
first blockage, tiny plan-view actors. Working and kept: fixed-tick
simulation, abilities (Spark/Frost Nova/Fireball/Lightning/Stone Curse),
dialogues/quests/triggers, inventory/trade/forge, campaign transitions,
versioned saves, briefing/summary screens, town hub + market + tavern,
settings menu, EN/RU localization, GUT + regression tests, private local
original-map/sprite/UI loaders (external files only).

## Batches

### Batch 1 — Playable foundation ✅ (this PR)
Isometric 64×32 projection (web parity), procedural neighbour-aware
terrain (grass/dark grass/path/water/shallow/bridge/moss/sand/rock/
stone/swamp, shores, animated water, forest apron instead of void),
upright props (trees, house, tower, ruins, campfire, chest, well…) and
actor figures with walk bob/facing/HP bars, mission 1 rebuilt as a
36×30 map (river + bridge, roads, forest, ruins, pond, swamp) and props
for missions 2–8. RTS controls: left select / box / Shift-add, right
smart order (move/attack/talk with walk-to-NPC), X attack-move, Z stop,
H hold stance, Space pause, 1–4/Tab selection, [ ] speed 0.5–3×,
WASD/arrows/edge/middle-drag camera with map clamping, wheel zoom to
cursor 0.35–2.0, order markers, formation destinations. Pathfinding:
no corner cutting, nearest-walkable pull, repath/wait stuck recovery.
AI: aggro radius + group alert + guard leash + return to post; party
stances aggressive/defensive/hold.

### Batch 2 — Fog of war, minimap, HUD order bar ✅
3-state fog (vision radius 8, explored dimming, non-heroes hidden),
minimap with terrain/fog/unit dots/camera frame, click/drag camera,
event pings (hero attacked, enemy defeated), bottom order bar
(attack-move/stop/hold/pause/speed), objective tracker for the current
quest stage.

### Batch 3 — Party & campaign frame ✅
Done: enemy scaling by party size (1: HP x0.55/dmg x0.6 … 4+: x1.25/x1.15)
and grade 1-5 multipliers, multi-line dialogue queues with typewriter
panel, speaker portraits, roster-by-chapter data (Lyra/Bram ch.1, Nyx
ch.3, Sella the ranger ch.7, Mira the cleric ch.11; one-time joining
scenes for each, names kept for saves), mission gating in the selector
that never locks saves/replays, autosave slots, hero hotkeys 1-6.
Save restore accepts a strict subset roster, so companions added to
existing missions join old saves instead of breaking them.

### Batch 4 — Mission content system ✅
Done: deterministic procedural map generator (river/bridge/road/props,
connectivity-tested), enemy patrol waypoints, mission mechanics
(gates + levers that never close on a unit, pre-declared dormant
defence waves, caravan/escort routes with protected-unit defeat,
survive/caravan/escort/quest victory rules, all save/restore-safe),
and authored campaign missions 9-21 on classic themes (bandit
treasure, adamantine mines, lost caravan, squirrel attack, stone
web, dragon slayer, druid grove, medicine for the hamlet, mire
guide, astrologer, amulet riddle, oracle, sword chase) with EN/RU
texts, chapter gating, BFS connectivity/reachability tests for every
unit, save round-trips. Balance of missions 9-21 is untested by play.
Procedural map generator (villages, ruins, roads, rivers, ridges, forest
scatter, elevation + cliffs), scenario data for the campaign missions,
NPCs/clues/obelisks/chests, living mechanics: gates + levers, caravans,
village defence waves, patrols.

### Batch 5 — Items & inventory ◐
Done: procedural item generator (material x quality x affix, priced),
gold loot on enemy defeat by grade/boss, existing inventory/trade/forge.
Weapons end-to-end: damage_bonus applies to basic attacks (was a no-op),
6 equipment slots in UI (weapon/shield/armor/helm/boots/charm), healing
and mana potions (shop + Use button, not wasted at full HP/mana),
durability with wear on attack/defence, broken gear gives no bonus,
repair API, carried weight, totals in equipment page; all of it survives
saves and campaign transitions.
Remaining: full 10-slot paper doll, encumbrance effect, mastery,
repair service UI in town.
10 equipment slots, hero stat recalculation, procedural items
(material × quality × affix), loot/potions, durability, sharpening,
weight/encumbrance, weapon/school mastery.

### Batch 6 — Magic & autocast ◐
Done: 24 spells in 6 schools (fire/frost/storm/earth/life/shadow)
registered into every mission, faction-relative resolver (ally heal/buff,
ground heal, drain), enemy casters cast/heal on the same mechanism,
support autocast Min/Avg/Max + 25% mana reserve wired into party AI
(order-bar cycle button, default avg), mana regen, burning DoT,
blessed/armored status bonuses. Remaining: spellbook learning gates,
resists, cast-time/animation polish.
24 spells in 6 schools, spellbooks/learning gates, buffs/resists,
support autocast Min/Avg/Max with mana reserve (againrom-knowledge
autocast spec), enemy casters on the same mechanism.

### Batch 7 — AI depth & grades ◐
Done: grades 1-5, aggro/leash/group alert, patrols, wimpy break-off,
party stances, caster kiting, boss phases (66%/33%, damage + blessed),
target hysteresis. Remaining: guard/follow programs, group alarm waves.
Guard/follow/wimpy/patrol programs, target scoring with hysteresis,
group alarm waves, grades 1–5 scaling, boss phases/slams, stances.

### Batch 8 — Town ◐
Done: 3 towns with finite seeded shelves wired into the market
(quantity 1, generated gear buyable/equippable), buyback, reputation
pricing, 6 mercenaries hireable from the town page, temple heal and
forge repair-all services, magic-school spell learning, shared storage
on the campaign (survives transitions), mercenaries spawn as party
members on the map (mage/cleric with spells), magic-school and
storage buttons on the town page, town quest givers (Elder Abel in
Plagat, Ferrymistress Marta in Riverwatch, Warden Osric in
Cinderward) with accept/turn-in flow tied to campaign missions,
gold + reputation rewards (reputation pricing is now live), progress
persisted on the campaign and immune to mission snapshots.
Remaining: per-item storage page.
3 towns, finite seeded merchant shelves + buyback, reputation/bargaining,
shared storage, 6 mercenaries with wages, temple/school/forge/tavern
services on top of the existing hub/market.

### Batch 9 — Settings & comfort ◐
Done: difficulty scaling with settings picker (applies to fresh
missions), speed 0.5-3x, autopause, autosave, mid-mission save in
3 slots per mission carrying fog/tick/stance/difficulty, settings
service with validation, accessibility (UI scale, high contrast fog,
reduce flashes), autocast mode persisted, chargen-lite lead-hero
builds (balanced/warrior/mage/scout), save-slot saved/empty preview.
Remaining: richer chargen, slot timestamps.
Difficulty scales, game speed, autopause events, accessibility (UI
scale, contrast, flashes), chargen-lite, mid-mission save slots, event
pings, performance pass.

### Batch 10 — Presentation ●
Done: local sprite slot registry (dragon variants/ogre/vfx/doll, user://
only, procedural fallback), procedural enemy forms (dragon variants,
spider, ghost/skeleton/zombie, bat/bee, turtle, squirrel, casters,
succubus), dialogue typewriter + portraits, order markers/pings,
procedural SFX (attack/cast/heal/death/order) and music zones
(town/mission/boss) with user://audio overrides and a sound toggle,
hero voice acknowledgements (select/move/attack/cast/hurt/low
health/death/join/victory, per-event + global cooldowns, procedural
formant blips pitched per hero, user://audio/voice_<hero>_<event>.wav
overrides, platform TTS only when Godot reports a real voice, honest
procedural fallback), equipment hero figure (procedural layers by
slot/material/weapon form on the actor + paper doll in the equipment
page, local doll_* sprite slots).
Procedural hero figures by equipment, portraits, sound (procedural +
local import slots), music zones, voice lines/TTS, sprite slots for
local files (dragon/ogre/turtle/… names from the web slot list) with
procedural defaults.

### Batch 11 — Local import of the original ◐
Done: faithful M7R .alm parser (container + ROM2 644/660 quirk,
meta/tiles/heights/objects, players/diplomacy, buildings, units
600-999 incl. dragons 648-651, ROM1+ROM2 strides) with full type-7
script record parsing (actions/checks/triggers, strict bounds,
fail-closed) and a trigger-machine runtime: registers in file order,
constant nodes, pass counter slot 93, register comparisons, once
latches, check 18 protect-defeat, messages/gold/items/diplomacy/
off-map/return/replace/relocate/unit modification/win/lose, script
state in saves, unsupported opcodes reported (never silently
dropped). Conversion crops 96x96 around the landing point, translates
script coordinates, keeps script-referenced off-crop units off-map,
stable source-index unit ids, valid prop kinds, free-cell spawns.
Real format readers: .res tree extraction, .reg registries (all value
types, registry sheet refs for units/objects/structures/projectiles),
.pal variants, .256/.16a/.16 sprite decoders, data.bin ROM1+ROM2
tables with exact-EOF variant detection and unit stats by serverID
(exact stats, no party double-scaling). Local extraction scans
user://import (refuses non-user:// paths), decodes registry-bound and
slot-named sheets into user://sprites; actors render local sprites
with procedural fallback. The game scans user://maps/*.alm into the
mission selector and plays imported maps with the full party.
Script coverage is now complete for documented opcodes: group
orders/formation (6/7, formation byte keeps group offsets), cast at
cell/unit (21/24, signed-16 power word), cell events (25; ROM2 kind
23 = teleport pad, other kinds cast on the entrant), effect timing
(29/30), scenario variables and objectives (35/36, checks 23/24),
cell-exists/layer checks (22/25), effect-on-unit check (26).
Owner/grade palettes (human.pal band recolor via indexed sidecars,
grade palette files, tint fallback), silhouette shadows (sheared,
original-style) and selection contours from sprite alpha, type-12
music areas (nearest containing circle around the lead hero, head
default, music_b00..b16 local overrides) and original event texts
(missionNN.txt/eventNN.txt, cp1251 heuristic) are implemented.
Remaining ◐: NOT verified against Pavel's real .alm/.res/.reg/
.256/.16a/.pal/data.bin/music/text files (synthetic buffers only);
spec-undocumented corners stay honest approximations (check 22
helper, check 25/26 register value, action 29 time units, action 7
value table, ROM2 owner-band indices measured on ROM1); scenario
variables persist per mission, not across the campaign.
Exact `.alm` parser (M7R, againrom-knowledge CC-BY spec) + trigger
machine, `.res`/`.256`/`.16a`/`.reg`/`.pal` sprites with owner/grade
palettes and silhouette shadows/contours, `data.bin` tables, music
zones type 12. Everything stays in the player's local files; imported
payloads are never committed or uploaded.

### Web packages A–E parity ●
Adapted from AllodisWorld packages A–E (web main 045b610), each a
separate commit with tests and EN/RU localization:
- A: real crit ×1.7 both ways incl. ranged, exponential attribute
  training with level/chapter cap, separated potion effects, +1
  elixirs, scrolls with AoE preview (spent only on success), kill
  contracts counting from acceptance baseline, hero progression
  persisted across missions.
- B: MagCap enchanting (material × quality budget, 1–3 effects,
  resonance ×1.25, cast-on-hit with internal cooldown, lifesteal,
  teach-spell), forge enchant service in the equipment page.
- C: control magic + ultimates — Wall of Earth (blocking,
  destructible, timed), Blizzard zone, Prismatic Spray falloff,
  Animate Dead summons with cap/expiry, offensive autocast
  (mana reserve, boss counts as 3), catalog 31 spells.
- D: two-axis combat — opposed attack-vs-defence roll, defence
  rating + absorption as separate axes, damage ranges (Bless=max,
  Curse=min), monster weapon-class resistances, weapon-form
  signatures (dagger/mace/pole/crossbow/axe/bow), blunt/pole
  mastery growth, analytic DPS/EHP grid tests by chapter.
- E: living world — inn quest board (deterministic daily offers,
  max 2 active, deadlines, gold/reputation/item reward choice),
  treasure-chest variance (empty→jackpot, EV≈base) with clickable
  authored chests, succubus charm with countermeasures (blessing,
  solid hit, charmer death, timer; never the last standing hero),
  downed heroes (45 s bleed-out, overkill threshold, heal revive),
  4 unique items + 2 equipment sets (never sold, set bonuses merge
  into enchant totals).
Remaining ◐: balance/feel of A–E in real play (crit/miss rates,
charm, downed timer, inn economy), voice playback on a real device.
(Final cleanup: a succubus now spawns in mission 19 «Amulet Riddle»;
the roadwarden 3-piece +14% speed bonus really moves the hero via
fractional movement credit, both test-covered.)

## Order rationale
Foundation first (maps + controls were the visible problem), then the
systems the player touches every mission (fog/minimap/HUD, party,
content), then depth systems (items, magic, AI, town), then comfort and
presentation, and only then the import machinery — there must be a game
worth importing into.

## Final cleanup (2026-12-28, after PR #16 merge `afd57ff`)

Verified from a fresh clone of remote `main`, not the local tree:
headless import + `./tools/check.sh` pass; `localization/*.translation`
regenerate from `ui.csv` on editor import, so a checkout without the
binaries still localizes. Orphaned screenshot `.import` files whose
PNGs never reached GitHub (snapshot-push is text-only) were removed;
no README/docs image links pointed at them. Succubus placement and
set-speed movement (above) closed the last two code remainders.

### Honest remainder — needs Pavel's files or play, not more code

- Real archive files: import `.alm`/`.res`/`.reg`/`.256`/`.16a`/
  `.pal`/`data.bin`/music/event texts are synthetic-tested only.
  Drop originals into `user://maps` + `user://import` and report
  divergences; undocumented spec corners stay approximations.
- Balance/feel: missions 9–21, packages A–E (crit/miss, charm,
  downed timer, inn economy, set/unique power), solo/party scaling,
  controls feel, difficulty.
- Sound/TTS on a real device (headless has no voices); procedural
  SFX/music are placeholders for local overrides.
- Optional polish, not parity blockers: 10-slot paper doll,
  encumbrance effect, repair-service UI, spellbook learning gates,
  guard/follow AI programs, per-item storage page, richer chargen,
  save-slot timestamps. Pick from play feedback, in that spirit.

## Web-sync wave (2026-12-28, web main `045b610` + package F idea)

Web main had not moved past packages A–E; package F «living town»
(PR #22) is unmerged on the web, so its idea was adapted Godot-native,
not copied: plaza buildings are hotspots (golden ground glow + name
on hover, tavern door light, click opens tavern/market/smithy/gate
routes; action grid stays for touch), morning/day/evening/night
auto-cycle drives sun/sky/ambient with torch light taking over at
night. Spell UX from the same feedback: cast-range ring around the
caster while targeting, and an out-of-range/LOS-blocked target now
orders walk-and-cast instead of a flat refusal. Terrain/town palette
darkened toward an older stone look. Playable web build: GitHub
Pages workflow is ready in `docs/ci/pages.yml` (one manual copy into
`.github/workflows/`, the Muse App lacks workflows permission);
until then a local Web export zip is the playable hand-off.

## Classes / techniques / potion belt / voices (web PR #26 parity)

Adapted to the Godot roster (names/ids unchanged): Lyra/Nyx mages,
Bram warrior, Sella ranger, Mira cleric-caster (`simulation/hero_classes.gd`).
Non-casters know no magic and hold no mana (old saves/fixtures are
silently sanitized on load/restore/transition, scrolls still work
for everyone); Bram gets Power Strike, Sella Volley + Fire Arrows —
martial techniques, 0 mana, cooldown only, own HUD section outside
the spellbook, same targeting/walk-and-cast machinery. Mana potions
are refused for non-casters; autocast is casters-only in UI and
engine; enemy/merc casters are inferred and unchanged. Potion belt
HUD (`simulation/potion_belt.gd`): pooled party stock, health always
visible, mana slots only with a caster in the party, downed-first
healing. Per-hero voices (`presentation/voice_pick.gd`): gender by
voice-name markers (female first, short names whole-word), quality
scoring, language-prefix filter, gender match dominates, pitch
compensation on mismatch; `voice_gender` auto/male/female setting
with diagnostic + per-hero preview in Settings. Local
`user://audio/voice_<hero>_<event>.wav` recordings still win, then
real TTS, then the procedural blip. Web export honesty: TTS there
is the browser's speechSynthesis voice list, which varies per
browser/OS and may offer no gendered/enhanced voices — verify on
Pavel's iPhone (male voice may need the Yuri Enhanced download the
settings hint describes).
