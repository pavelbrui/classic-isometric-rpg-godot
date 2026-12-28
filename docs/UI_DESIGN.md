# UI design system

One theme for the whole game (`presentation/ui_theme.gd`, applied to the
root window in `app/main.gd`). Screens compose controls from these tokens
and theme type variations instead of one-off coloured plaques. The mood:
old stone, brass, parchment and warm lantern light — friendly and storybook
(Heroes of Might and Magic II warmth), never horror, never flat-grey
"programmer UI".

## Palette

| Token | Value | Use |
|---|---|---|
| `INK` | #3D2B18 | primary text on parchment |
| `INK_SOFT` | #6B5136 | secondary text on parchment |
| `INK_FAINT` | #968063 | captions, disabled |
| `PARCHMENT` | #F6E7C3 | window sheets |
| `PARCHMENT_LIGHT` | #FDF3D8 | cards, secondary buttons |
| `PARCHMENT_DEEP` | #ECD9AB | pressed parchment |
| `BRASS` | #B98A3E | borders, accents |
| `BRASS_DARK` | #926A2C | borders on dark, eyebrow text |
| `BRASS_BRIGHT` | #E3B959 | hover borders, gold bars |
| `GOLD_GLOW` | #FFD97A | focus ring, selected/active glow |
| `STONE` / `STONE_DEEP` / `STONE_LIGHT` | #4A4038 / #332B24 / #5D5145 | HUD plates over the world |
| `CREAM` / `CREAM_SOFT` | #FFF6DD / #D8C9A8 | text on stone/dark |
| `LEAF` / `LEAF_BRIGHT` | #5F7F3E / #7AA24D | health, success, nature |
| `BERRY` | #C0523F | health/danger (warm, not bloody) |
| `SKY` | #4D8FC4 | mana |

Depth comes from a soft warm shadow (`SHADOW`, offset 2–6 px) plus a
1–2 px brass-tinted border. No hard black outlines, no pixel plaques.

## Typography

No binary font is committed. The engine fallback font (full Cyrillic) is
shaped with `FontVariation` embolden + letter spacing, so EN and RU share
one system:

| Variation | Size | Style | Use |
|---|---|---|---|
| `Title` | 32 | embolden 0.55 | screen / mission titles |
| `Heading` | 19 | embolden 0.55 | section headings on parchment |
| `Ribbon` | 17 | embolden + brass strip | legacy name, calm section heading |
| `Eyebrow` | 13 | embolden, +2 tracking, brass | small caps overlines |
| `Ink` / base `Label` | 16 | regular | body text |
| `Caption` | 13 | `INK_SOFT` | hints, counts |
| `OnDark` / `OnDarkHeading` / `OnDarkCaption` | 16/19/13 | cream | text on stone plates |
| `Nameplate` | 16 | gold on dark chip | selected hero, badges |

Line spacing +4 everywhere. Titles may scale up on portrait phones
(briefing title 34), body never below 15 on touch layouts.

## Shape and spacing

- Radii: window 18, card 14, button 12, chip pill (999).
- Spacing scale: 4 / 8 / 12 / 18 / 26 (`SPACE_XS`…`SPACE_XL`).
- Touch targets ≥ 44×44 px (`MIN_TAP`); primary actions 56–62 px tall.
- Labels must never clip mid-word: shorten, wrap to two lines, or move
  the full name to a tooltip. Icon buttons keep a readable caption or a
  tooltip in both languages.

## Components (theme type variations)

Panels (`PanelContainer`): base = parchment card; `WindowPanel` = big
framed parchment sheet; `HudPanel` = dark stone plate over the world;
`CardPanel` = inset card. Plain `Panel` defaults to the stone plate,
`ParchmentPanel` is its light twin.

Buttons (`Button`): base/`SecondaryButton` parchment; `PrimaryButton`
lantern gold — exactly one main action per screen; `IconButton` dark
stone for HUD icon actions; `GhostButton` quiet outline on dark;
`DangerButton` berry. Every variant defines normal / hover / pressed /
disabled / focus (gold ring). Pressed flattens its shadow so it reads as
pushed in. `OptionButton`, `PopupMenu`, `LineEdit`, scrollbars, tooltips
and dialogs share the same language.

Bars (`ProgressBar`): base leaf green; `RedBar` berry, `BlueBar` sky,
`GoldBar` brass — all on a dark inset track with rounded ends.

Separators are soft brass rules, never black lines.

## Motion

Panels fade/slide in briefly (≤ 0.25 s, ease-out), buttons give a small
scale/brightness response on hover and press. The `reduce_motion`
setting (Settings → Reduce motion) disables panel/button animation;
state changes stay instant and readable. No flashing, no bouncing loops.

## Icons and attribution

Small pictograms come from Pixel UI Fantasy Free by heyheythere
(CC BY 4.0, `addons/pixel_ui_fantasy/LICENSE.txt`); spell icons are the
project's own stone-tablet drawings (`presentation/spell_icon.gd`).
No third-party fonts, maps, texts or assets beyond that pack.

## Screens

Every screen composes the same tokens: parchment `WindowPanel`
sheets with 16–20 px padding, `Ribbon` section headings, inset
`CardPanel` rows for items/slots/statistics, exactly one
`PrimaryButton` (Continue, Market, Buy & Equip, Cast, dialogue
Next, summary Continue), everything else `SecondaryButton`.
Tap targets never shrink below 44 px on phones (48–56 px for
page actions); long labels wrap instead of clipping, prices keep
a fixed readable width. Town is grouped Places / Services /
People and training with the plaza as a header; settings are
grouped Game / Display and accessibility / Sound and voices.
The spellbook keeps its leather binding and brass corners, with
gold selected tabs/bookmarks and a gold ring on the selected
spell cell. Dialogues are parchment sheets with a brass speaker
name. Backdrops are warm dusk (`Color(0.10, 0.07, 0.04, 0.55–0.62)`),
never a black void. Screen changes use `ui_motion` entrances and
respect the Reduce motion setting.

## Вайб оригинала (Allods / Rage of Mages I–II)

Reference only: composition, palette and materials of the original
games, studied from public screenshots/descriptions and the CC-BY
againrom-knowledge / MIT rageofmages sources. No Nival assets, maps,
texts or fonts are copied or committed; every frame, portrait and
icon here is drawn procedurally by this project.

What we take from the original:

- Dark carved wooden/stone frames with brass corners and rivets
  around every window; the interface reads as a painted object,
  not as an app sheet.
- Oval hero portraits in brass frames (party panel, briefing,
  dialogue), HP/mana as thin bars under the portrait.
- Parchment with dark ink for text surfaces; deep dark-red and
  old gold as the accent pair (banners, primary actions, selected
  states), warm lantern light over dark wood.
- Pre-rendered painterly feel: grain, stains, vignette and warm
  shadows instead of flat fills.
- The town is a picture you click: buildings are hotspots in the
  scene with a golden contour glow, service buttons are minimal.
- Period-flavoured serif display type for titles (system serif
  stack with Cyrillic, no binary font committed), readable body
  text, spell/potion icons as stone tablets.
- Minimap and objective tracker as framed plaques; the bottom
  battle panel as a carved beam.

What we avoid: modern flat "app" look, rounded pill cards, bright
clean colours, cartoon toy shapes, horror/gore, childish freaks.
Quality bar (Pavel): no regressions, original mechanics are the
minimum baseline, creatures maximally alive, monsters evil and
natural in the original/Heroes II pre-render spirit.
