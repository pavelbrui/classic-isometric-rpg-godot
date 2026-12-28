class_name DialogueFlow
extends RefCounted

## Dialogue pacing modes (chunk 3): important scenes pause the
## simulation, ordinary in-mission lines flow over live play, and
## combat-heavy lines slow time instead of freezing it.
##
## Modes: "scene" (pause, modal), "flow" (simulation keeps running,
## panel non-modal, auto-advance), "slow" (simulation at SLOW_FACTOR).
## Player setting: "auto" (classification below), "always_pause"
## (every dialogue is a scene), "never_pause" (scenes downgrade to
## flow; an explicit "slow" stays slow because it never pauses).
## Pure statics only, so GUT can cover the whole matrix.

const MODE_SCENE := "scene"
const MODE_FLOW := "flow"
const MODE_SLOW := "slow"
const MODES := [MODE_SCENE, MODE_FLOW, MODE_SLOW]
const SETTINGS := ["auto", "always_pause", "never_pause"]
const SLOW_FACTOR := 0.35

## Classify one dialogue. requested_mode is the optional "mode" from
## dialogue data ("" = unmarked). Joining-hero and boss-intro scenes
## always pause under auto; a scene that triggers while enemies are
## aggroed downgrades to flow so a fight never freezes mid-swing
## (an explicit "slow" is kept: that is exactly what it is for).
## Unmarked dialogues default to flow, in combat or out of it.
static func classify(setting: String, requested_mode: String, joining: bool, boss_intro: bool, combat_active: bool) -> String:
	var requested := requested_mode if requested_mode in MODES else ""
	if setting == "always_pause":
		return MODE_SCENE
	if setting == "never_pause":
		return MODE_SLOW if requested == MODE_SLOW else MODE_FLOW
	# auto (and any unknown setting value)
	if joining or boss_intro:
		return MODE_SCENE
	if requested == MODE_SCENE:
		return MODE_FLOW if combat_active else MODE_SCENE
	if requested == MODE_SLOW:
		return MODE_SLOW
	return MODE_FLOW

## Simulation speed multiplier while a dialogue of this mode is open.
## The player's own speed setting is multiplied by this, never
## overwritten, so changing speed mid-dialogue just works.
static func speed_factor(mode: String) -> float:
	return SLOW_FACTOR if mode == MODE_SLOW else 1.0

## Only scene dialogues are modal / pause the simulation.
static func pauses_simulation(mode: String) -> bool:
	return mode == MODE_SCENE

## Flow/slow lines advance on their own after a reading pause scaled
## by line length; scene lines wait for the player.
static func auto_advances(mode: String) -> bool:
	return mode != MODE_SCENE

static func reading_seconds(text: String) -> float:
	return clampf(1.7 + float(text.length()) / 15.0, 2.4, 7.5)

## Running state to restore when a dialogue closes.
## - Terminal missions never resume.
## - Scene: resume only if it was running before and the player did
##   not ask to stay paused while the scene was open.
## - Flow/slow: the dialogue never touched the running state, so
##   whatever the player (or an auto-pause) chose meanwhile stands.
static func restore_running(mode: String, was_running: bool, user_paused: bool, currently_running: bool, terminal_ongoing: bool) -> bool:
	if not terminal_ongoing:
		return false
	if mode == MODE_SCENE:
		return was_running and not user_paused
	return currently_running
