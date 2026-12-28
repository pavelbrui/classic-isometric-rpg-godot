class_name Roster
extends RefCounted

## Party roster by chapter (web shape, current hero names kept so saves
## stay valid — renaming is a separate product decision for Pavel).
## Lyra leads from chapter 1, Bram is with her early, Nyx rejoins in
## chapter 3 after the lantern mission, Sella the ranger joins in
## chapter 7 and Mira the cleric in chapter 11 (web schedule shape).

const JOIN_CHAPTER := {
	"hero_lyra": 1,
	"hero_bram": 1,
	"hero_nyx": 3,
	"hero_sella": 7,
	"hero_mira": 11,
}

static func join_chapter(hero_id: String) -> int:
	return int(JOIN_CHAPTER.get(hero_id, 1))

static func heroes_for_chapter(chapter: int) -> Array[String]:
	var result: Array[String] = []
	for hero_id in JOIN_CHAPTER.keys():
		if int(JOIN_CHAPTER[hero_id]) <= chapter:
			result.append(str(hero_id))
	result.sort()
	return result

static func joining_heroes(chapter: int) -> Array[String]:
	var result: Array[String] = []
	for hero_id in JOIN_CHAPTER.keys():
		if int(JOIN_CHAPTER[hero_id]) == chapter and chapter > 1:
			result.append(str(hero_id))
	result.sort()
	return result

## Mission gating: first mission always open, later ones need the
## previous completed; completed and currently selected stay open so
## old saves and replays never lock the player out.
static func mission_unlocked(index: int, catalog_ids: Array, completed_ids: Array, selected_id: String) -> bool:
	if index <= 0 or index >= catalog_ids.size():
		return true
	var mission_id := str(catalog_ids[index])
	if mission_id == selected_id or completed_ids.has(mission_id):
		return true
	return completed_ids.has(str(catalog_ids[index - 1]))
