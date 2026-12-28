# Third-party sources and legal frame

This project is an original-inspired isometric RPG. It must never contain
original Allods / Rage of Mages content by Nival: no maps, geometry,
texts, sprites, palettes, music, sound, or binaries, and no archives of
them (igroglaz/rom2maps, allods2.eu, allods.gipat.ru and similar are
unlicensed). Exact original content may only enter through the player's
own local file import at runtime; imported files stay on the player's
machine and are never committed, packaged, or uploaded. See
[PROVENANCE.md](../PROVENANCE.md) for the per-file register.

Sources used directly (in addition to the sister web project
pavelbrui/AllodisWorld, whose design/balance decisions are the reference):

| Source | License | What we take |
| --- | --- | --- |
| againrom/againrom-knowledge | CC BY 4.0 (docs) | Main spec source: `.alm`/`.res`/`.reg`/`.256`/`.16a` formats, `data.bin`, effects, quest, town, AI, autocast, chargen, unit ID tables 600–999 (dragons 648–651), mission triggers/scripts, palettes, shadows/contours, music zones. Attribution required; the repo's code is Apache-2.0 and is not copied. |
| rageofmages/atlas, scripting, tools | MIT | Reference encyclopedia and Python parsers (alm.py, data.py, reg.py, res.py, sprite256.py, maprender.py, contours.py, shadows.py, terrain.py). Atlas itself is thin (few documented monsters/missions/spells); tools/scripting are the useful parts. Facts and slot names only; balance numbers and texts are our own. |
| madwareru/orom-file-formats | MIT | Kaitai format schemas, Effect.md, ItemIdMeaning.md. Rust loaders are reference only. |
| Sxela/allods-survivors | GPL-3.0 + Nival assets | Reference for look and for the local-import sprite slot list (dragon variants, ogre, turtle, bat, ghost, spider, squirrel, dino, bee, shamans, zombie, druid, vfx_*, doll-*). No code or PNG/WAV/font is copied or committed. |
| againrom-engine, Carter54git web port, UnityAllods/SharpAllods/rom2j | GPL/AGPL | Ideas and algorithms reimplemented in our own code only; no code copied. |
| sushi-shi/rom1-decomp | CC0 | Freely readable reference. |
| Pixel UI Fantasy Free by heyheythere | CC BY 4.0 | HUD frame/buttons/icons already integrated; see README attribution and `addons/pixel_ui_fantasy/LICENSE.txt`. |
| GUT (Godot Unit Test) | MIT + OFL fonts | Test framework in `addons/gut/`; see `tests/gut/PROVENANCE.md`. |

Mission themes inspired by the original campaign (dragon slayer,
astrologer, stone web, amulet riddle, oracle, squirrel attack, bandit
treasure, adamantine mines, sword chase, lost caravan, …) are realized
as original missions with our own maps and texts, as in the web project.
itch.io asset packs are only used after checking the license on the
product page; unchecked packs are not committed.

Notes from the spec audit (2026-12-28): the selection contour is our
own aid, not an original feature (the original brightened the sprite
on hover; rageofmages/tools contours.py is likewise an addition).
Event texts (`missionNN.txt`/`eventNN.txt`) are decoded as cp1251 —
consistent with the byte domain of RU files, but the spec does not
name the encoding, so this is a heuristic. The 55 owner-band palette
indices are measured for ROM1 `human.pal`; for ROM2 the owner table is
applied band-only the same way and should be diff-verified against a
real file when one is available.
