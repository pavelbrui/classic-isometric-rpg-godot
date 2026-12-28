class_name AlmImporter
extends RefCounted

## Faithful local .alm (M7R) parser. Format facts (container, record
## layouts, unit/building ID tables) follow againrom/againrom-knowledge
## (CC BY 4.0) and rageofmages/tools (MIT); logic ported from the web
## project's parser. Exact original maps are read only from the player's
## own files at runtime and never committed. Corrupt/unknown files fail
## closed with a clear error. NOT yet verified against Pavel's real
## archive files — synthetic M7R tests only.

const KNOWN_MAGICS := ["M7R", "ALM"]

static func inspect_bytes(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() < 16:
		return {"ok": false, "error": "file_too_small"}
	var magic := bytes.slice(0, 3).get_string_from_ascii()
	if magic not in KNOWN_MAGICS:
		return {"ok": false, "error": "unknown_magic", "magic": magic}
	return {"ok": true, "magic": magic, "size": bytes.size()}

static func inspect_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": false, "error": "not_found"}
	return inspect_bytes(FileAccess.get_file_as_bytes(path))

## ROM2 definition ID -> {kind, grade}. Empty = not a monster.
static func unit_kind_for_definition_id(id: int) -> Dictionary:
	var blocks := [
		[600, "goblin"], [604, "goblin"], [608, "orc"], [612, "orc"],
		[616, "ogre"], [620, "troll"], [624, "bat"], [628, "ghost"],
		[632, "bee"], [636, "squirrel"], [640, "zombie"], [644, "turtle"],
		[653, "orc_shaman"], [657, "zombie"], [664, "skeleton"],
		[668, "skeleton"], [703, "wolf"], [707, "spider"],
		[711, "succubus"], [715, "dino"],
	]
	for block in blocks:
		var start := int(block[0])
		if id >= start and id <= start + 3:
			if id >= 661 and id <= 663:
				return {"kind": "zombie", "grade": id - 659}
			return {"kind": str(block[1]), "grade": id - start + 1}
	match id:
		648: return {"kind": "dragon", "grade": 1}
		649: return {"kind": "dragon_green", "grade": 2}
		650: return {"kind": "dragon_ancient", "grade": 3}
		651: return {"kind": "dragon_fire", "grade": 4}
		813: return {"kind": "dragon_ancient", "grade": 5}
		652: return {"kind": "necromancer", "grade": 4}
		672, 673: return {"kind": "skeleton", "grade": id - 669}
		674: return {"kind": "necromancer", "grade": 1}
		675: return {"kind": "druid", "grade": 1}
		677: return {"kind": "orc", "grade": 3}
		679: return {"kind": "orc_shaman", "grade": 5}
		719: return {}
		999: return {"kind": "ogre", "grade": 5}
	if id >= 680 and id <= 690:
		return {"kind": "druid", "grade": mini(4, 1 + (id - 680) / 3)}
	if id >= 691 and id <= 702:
		return {"kind": "necromancer", "grade": mini(4, 1 + (id - 691) / 3)}
	var grade5 := {
		801: "goblin", 802: "goblin", 803: "orc", 804: "orc", 805: "ogre",
		806: "troll", 807: "bat", 808: "ghost", 809: "bee", 810: "squirrel",
		811: "zombie", 812: "turtle", 814: "orc_shaman", 815: "zombie",
		816: "zombie", 817: "skeleton", 818: "skeleton", 819: "skeleton",
		820: "druid", 821: "druid", 822: "druid", 823: "necromancer",
		824: "necromancer", 825: "necromancer", 826: "wolf", 827: "spider",
		828: "succubus", 829: "dino",
	}
	if grade5.has(id):
		return {"kind": str(grade5[id]), "grade": 5}
	if id >= 830 and id <= 836:
		return {"kind": "necromancer", "grade": 5}
	return {}

static func building_class_for_kind(kind: int) -> String:
	if kind in [33, 38, 52]:
		return "bridge"
	if kind in [34, 35, 90, 91, 92, 93, 94, 95, 102, 103, 104, 105, 106, 107]:
		return "shop"
	if kind in [43, 44, 45, 67, 68, 69, 96, 97, 98, 99, 100, 101, 108, 109, 110, 111, 112, 113]:
		return "inn"
	if (kind >= 70 and kind <= 75) or kind == 48:
		return "pointer"
	if kind in [76, 77, 27] or (kind >= 147 and kind <= 154):
		return "altar"
	if kind == 57:
		return "castle"
	if kind in [8, 15, 16]:
		return "well"
	if kind in [12, 13, 46, 47, 54, 55, 56, 136, 137, 139]:
		return "tower"
	if (kind >= 1 and kind <= 10) or (kind >= 17 and kind <= 23) or (kind >= 78 and kind <= 89) \
			or (kind >= 114 and kind <= 116) or (kind >= 118 and kind <= 129) \
			or (kind >= 133 and kind <= 135) or (kind >= 140 and kind <= 142) \
			or (kind >= 155 and kind <= 166):
		return "hut"
	return "building"

## Tile word -> terrain + blocked (documented approximation, see web).
static func tile_terrain_for_word(word: int) -> Dictionary:
	var tile := word & 0x3ff
	var grp := (tile >> 6) & 0xf
	var block_bit := (word & 0x2000) != 0
	if (tile & 0x300) == 0x200:
		return {"terrain": "water", "blocked": true}
	var terrain := "grass"
	match grp:
		1, 2: terrain = "dark_grass"
		3, 6, 12: terrain = "path"
		4, 5: terrain = "stone"
		7: terrain = "rock"
		13: terrain = "swamp"
	return {"terrain": terrain, "blocked": block_bit or terrain == "rock"}

static func _u32(bytes: PackedByteArray, off: int) -> int:
	if off < 0 or off + 4 > bytes.size():
		return 0
	return bytes.decode_u32(off)

static func _i32(bytes: PackedByteArray, off: int) -> int:
	if off < 0 or off + 4 > bytes.size():
		return 0
	return bytes.decode_s32(off)

static func _read_cp1251(bytes: PackedByteArray, start: int, max_len: int) -> String:
	var slice := PackedByteArray()
	for i in range(max_len):
		if start + i >= bytes.size():
			break
		var b := bytes[start + i]
		if b == 0:
			break
		if b == 10 or b == 13 or b >= 32:
			slice.append(b)
	var result := ""
	for b in slice:
		if b < 128:
			result += char(b)
		elif b == 0xA8:
			result += "Ё"
		elif b == 0xB8:
			result += "ё"
		elif b >= 0xC0:
			result += char(0x0410 + b - 0xC0)
	return result.strip_edges()

## Parse a real M7R container. Fail closed on structural problems.
static func parse_bytes(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() < 20:
		return {"ok": false, "error": "file_too_small"}
	if not (bytes[0] == 0x4d and bytes[1] == 0x37 and bytes[2] == 0x52 and bytes[3] == 0):
		return {"ok": false, "error": "unknown_magic"}
	var record_count := _u32(bytes, 0x0c)
	var version := _u32(bytes, 0x10)
	if record_count < 3 or record_count > 64 or version > 1600:
		return {"ok": false, "error": "bad_header", "version": version}
	var is_rom2 := version >= 1300
	var records: Array[Dictionary] = []
	var pos := 20
	for i in range(record_count):
		if pos + 20 > bytes.size():
			break
		var header_len := _u32(bytes, pos + 4)
		var payload_size := _u32(bytes, pos + 8)
		var type_id := _u32(bytes, pos + 12)
		if header_len != 20 or type_id > 32 or payload_size > bytes.size():
			break
		var payload_offset := pos + 20
		var consume := payload_size
		if type_id == 0 and is_rom2 and payload_size == 644:
			var valid_660 := payload_offset + 680 <= bytes.size() and _u32(bytes, payload_offset + 664) == 20 and _u32(bytes, payload_offset + 672) <= 12
			var valid_644 := payload_offset + 664 <= bytes.size() and _u32(bytes, payload_offset + 648) == 20 and _u32(bytes, payload_offset + 656) <= 12
			consume = 660 if valid_660 or not valid_644 else 644
		if payload_offset + consume > bytes.size():
			records.append({"type": type_id, "offset": payload_offset, "size": bytes.size() - payload_offset})
			break
		records.append({"type": type_id, "offset": payload_offset, "size": consume})
		pos = payload_offset + consume
	var by_type := {}
	for record in records:
		if not by_type.has(int(record.type)):
			by_type[int(record.type)] = record
	if not by_type.has(0) or not by_type.has(1) or not by_type.has(2):
		return {"ok": false, "error": "missing_planes", "records": records.size()}
	var meta: Dictionary = by_type[0]
	var tiles_rec: Dictionary = by_type[1]
	var heights_rec: Dictionary = by_type[2]
	var width := _u32(bytes, int(meta.offset))
	var height := _u32(bytes, int(meta.offset) + 4)
	if width < 16 or height < 16 or width > 512 or height > 512:
		return {"ok": false, "error": "bad_dimensions", "width": width, "height": height}
	var total := width * height
	if int(tiles_rec.size) < total * 2 or int(heights_rec.size) < total:
		return {"ok": false, "error": "truncated_planes"}
	var player_count := _u32(bytes, int(meta.offset) + 0x1c)
	var building_count_meta := _u32(bytes, int(meta.offset) + 0x20)
	var unit_count_meta := _u32(bytes, int(meta.offset) + 0x24)
	var map_name := _read_cp1251(bytes, int(meta.offset) + (0x44 if is_rom2 else 0x30), 64)

	var terrain: Array[String] = []
	var blocked: Array[bool] = []
	var elevation: Array[int] = []
	terrain.resize(total)
	blocked.resize(total)
	elevation.resize(total)
	for y in range(height):
		for x in range(width):
			var idx := y * width + x
			var word := bytes.decode_u16(int(tiles_rec.offset) + idx * 2)
			var mapped := tile_terrain_for_word(word)
			terrain[idx] = str(mapped.terrain)
			blocked[idx] = bool(mapped.blocked)
			var hv := bytes[int(heights_rec.offset) + idx]
			elevation[idx] = 3 if hv >= 88 else 2 if hv >= 48 else 1 if hv >= 16 else 0
			if x < 8 or y < 8 or x >= width - 8 or y >= height - 8:
				blocked[idx] = true

	var objects: Array[Dictionary] = []
	if by_type.has(3):
		var objects_rec: Dictionary = by_type[3]
		var length := mini(total, int(objects_rec.size))
		for idx in range(length):
			var code := bytes[int(objects_rec.offset) + idx]
			if code == 0:
				continue
			blocked[idx] = true
			var kind := "tree" if code <= 60 else "rock" if code <= 100 else "bush" if code <= 140 else "ruin" if code <= 180 else "prop"
			objects.append({"x": idx % width, "y": idx / width, "kind": kind, "raw_id": code})

	var players: Array[Dictionary] = []
	if by_type.has(5):
		var players_rec: Dictionary = by_type[5]
		var count := mini(player_count if player_count > 0 else int(players_rec.size) / 76, mini(int(players_rec.size) / 76, 32))
		for i in range(count):
			var off := int(players_rec.offset) + i * 76
			var diplomacy: Array[int] = []
			for d in range(16):
				diplomacy.append(bytes.decode_u16(off + 0x2c + d * 2) & 0xff)
			players.append({"index": i + 1, "name": _read_cp1251(bytes, off + 0x0c, 32), "diplomacy": diplomacy, "hostile": false, "allied": false})
	var self_idx := 0
	for i in range(players.size()):
		if str(players[i].name).strip_edges().to_lower() == "self":
			self_idx = i
			break
	for i in range(players.size()):
		if i == self_idx:
			players[i]["allied"] = true
			continue
		var rel := 0
		if self_idx < players.size() and i < players[self_idx].diplomacy.size():
			rel = int(players[self_idx].diplomacy[i])
		var pname := str(players[i].name).to_lower()
		if rel == 18:
			players[i]["allied"] = true
		elif pname.contains("monster") or pname.contains("enemy") or pname.contains("orc") or pname.contains("undead") or pname.contains("necro"):
			players[i]["hostile"] = true
		elif rel == 2:
			players[i]["hostile"] = true

	var buildings: Array[Dictionary] = []
	if by_type.has(4):
		var buildings_rec: Dictionary = by_type[4]
		var off := int(buildings_rec.offset)
		var end := off + int(buildings_rec.size)
		var max_n := mini(building_count_meta if building_count_meta > 0 else 400, 600)
		for i in range(max_n):
			if off + 20 > end:
				break
			var bx := _i32(bytes, off) / 256
			var by := _i32(bytes, off + 4) / 256
			var raw_kind := _u32(bytes, off + 8)
			var kind := raw_kind & 0x00ffffff
			var owner := bytes.decode_u16(off + 0x0e)
			var building_id := bytes.decode_s16(off + 0x12)
			var has_extent := kind == 33 or (raw_kind & 0x01000000) != 0
			off += 28 if has_extent else 20
			if kind == 0 or bx < 0 or by < 0 or bx >= width or by >= height:
				continue
			buildings.append({"x": bx, "y": by, "kind": kind, "class": building_class_for_kind(kind), "owner": owner, "building_id": building_id, "source_index": i})

	var units: Array[Dictionary] = []
	if by_type.has(6):
		var units_rec: Dictionary = by_type[6]
		var stride := 48 if is_rom2 else 61 + (4 if version >= 951 else 0) + (1 if version >= 985 else 0) + (4 if version >= 987 else 0)
		var count := mini(unit_count_meta if unit_count_meta > 0 else int(units_rec.size) / stride, mini(int(units_rec.size) / stride, 900))
		for i in range(count):
			var off := int(units_rec.offset) + i * stride
			var ux := _i32(bytes, off) / 256
			var uy := _i32(bytes, off + 4) / 256
			if ux < 0 or uy < 0 or ux >= width or uy >= height:
				continue
			if is_rom2:
				var flags := _u32(bytes, off + 0x0c)
				var is_human := (flags & 0x10) != 0
				var definition_id := _u32(bytes, off + 0x14)
				var owner := _u32(bytes, off + 0x18) & 0xffff
				var mapped := {} if is_human else unit_kind_for_definition_id(definition_id)
				units.append({
					"x": ux, "y": uy, "definition_id": definition_id,
					"kind": str(mapped.get("kind", "")), "grade": int(mapped.get("grade", 1)),
					"owner": owner, "is_human": is_human,
					"hostile": _owner_hostile(players, owner, is_human),
					"hp": bytes.decode_s16(off + 0x24), "max_hp": bytes.decode_s16(off + 0x26),
					"source_index": i,
					"script_id": _u32(bytes, off + 0x28) & 0xffff,
					"script_group": _u32(bytes, off + 0x2c),
				})
			else:
				var class_id := bytes.decode_s16(off + 8)
				var definition_id := _u32(bytes, off + 0x10) if stride >= 70 else 0
				var owner := (_u32(bytes, off + 0x14) & 0xffff) if stride >= 70 else 0
				var is_human := class_id < 0x1a
				var mapped := unit_kind_for_definition_id(definition_id)
				units.append({
					"x": ux, "y": uy, "definition_id": definition_id if definition_id > 0 else class_id,
					"kind": str(mapped.get("kind", "goblin" if not is_human else "")),
					"grade": int(mapped.get("grade", mini(5, 1 + maxi(0, class_id - 26) / 14))),
					"owner": owner, "is_human": is_human,
					"hostile": _owner_hostile(players, owner, is_human),
					"source_index": i,
					"script_id": bytes.decode_u16(off + 0x40) if stride >= 70 else i + 1,
					"script_group": _u32(bytes, off + 0x42) if stride >= 70 else 0,
					"hp": bytes.decode_u16(off + 0x20) if stride >= 70 and bytes.decode_u16(off + 0x20) != 0xffff else 0,
					"max_hp": bytes.decode_u16(off + 0x20) if stride >= 70 and bytes.decode_u16(off + 0x20) != 0xffff else 0,
				})

	var music_zones := {"head": {}, "zones": [], "diagnostics": []}
	if by_type.has(12):
		var expected_areas := _u32(bytes, int(meta.offset) + 0x40) if int(meta.size) > 0x44 else -1
		music_zones = parse_music_zones(bytes, by_type[12], expected_areas)
	var summary := {"actions": 0, "checks": 0, "triggers": 0, "victory": 0, "defeat": 0, "messages": 0, "landing": [], "unsupported": [], "diagnostics": []}
	var script_program: Dictionary = {}
	if by_type.has(7):
		var script_result := _parse_script_record(bytes, by_type[7])
		if not bool(script_result.get("ok", false)):
			return script_result
		script_program = script_result.program
		summary = script_result.summary

	return {
		"ok": true, "version": version, "is_rom2": is_rom2,
		"width": width, "height": height, "name": map_name,
		"terrain": terrain, "blocked": blocked, "elevation": elevation,
		"objects": objects, "buildings": buildings, "units": units,
		"players": players, "trigger_summary": summary, "music_zones": music_zones,
		"script": script_program, "self_owner": self_idx + 1,
	}


## Full type-7 script record: [u32 nAct][796B nodes][u32 nCond][nodes]
## [u32 nTrg][184B triggers]. Node label/opcode/id/preset/value[10]/
## type[10]/pname[10]; trigger pairs/actions/codes/once. Strict bounds:
## counts above 4000 or nodes running past the record fail closed
## instead of being silently clamped/truncated.
static func _parse_script_record(bytes: PackedByteArray, record: Dictionary) -> Dictionary:
	var off := int(record.offset)
	var end := off + int(record.size)
	if end - off < 12:
		return {"ok": false, "error": "script_record_too_small"}
	var diagnostics: Array[String] = []
	var read_nodes := func(start_off: int, count: int, what: String) -> Dictionary:
		var node_off := start_off
		var nodes: Array[Dictionary] = []
		for n in range(count):
			if node_off + 796 > end:
				return {"ok": false, "error": "script_truncated", "detail": "%s node %d of %d exceeds the type-7 record" % [what, n, count]}
			var values: Array[int] = []
			var types: Array[int] = []
			var names: Array[String] = []
			for k in range(10):
				values.append(_i32(bytes, node_off + 0x4c + k * 4))
				types.append(_u32(bytes, node_off + 0x74 + k * 4))
				names.append(_read_cp1251(bytes, node_off + 0x9c + k * 64, 64))
			nodes.append({
				"label": _read_cp1251(bytes, node_off, 64),
				"opcode": _u32(bytes, node_off + 0x40),
				"id": _u32(bytes, node_off + 0x44),
				"preset": _i32(bytes, node_off + 0x48),
				"values": values, "types": types, "names": names,
			})
			node_off += 796
		return {"ok": true, "nodes": nodes, "next_off": node_off}
	var n_act := _u32(bytes, off)
	off += 4
	if n_act > 4000:
		return {"ok": false, "error": "script_count_too_large", "detail": "actions %d" % n_act}
	var actions_result: Dictionary = read_nodes.call(off, n_act, "action")
	if not bool(actions_result.get("ok", false)):
		return actions_result
	off = int(actions_result.next_off)
	if off + 4 > end:
		return {"ok": false, "error": "script_truncated", "detail": "missing condition count"}
	var n_cond := _u32(bytes, off)
	off += 4
	if n_cond > 4000:
		return {"ok": false, "error": "script_count_too_large", "detail": "checks %d" % n_cond}
	var checks_result: Dictionary = read_nodes.call(off, n_cond, "check")
	if not bool(checks_result.get("ok", false)):
		return checks_result
	off = int(checks_result.next_off)
	if off + 4 > end:
		return {"ok": false, "error": "script_truncated", "detail": "missing trigger count"}
	var n_trg := _u32(bytes, off)
	off += 4
	if n_trg > 4000:
		return {"ok": false, "error": "script_count_too_large", "detail": "triggers %d" % n_trg}
	var triggers: Array[Dictionary] = []
	for n in range(n_trg):
		if off + 184 > end:
			return {"ok": false, "error": "script_truncated", "detail": "trigger %d of %d exceeds the type-7 record" % [n, n_trg]}
		var pairs: Array[Dictionary] = []
		for k in range(3):
			pairs.append({
				"left": _u32(bytes, off + 0x80 + k * 8),
				"right": _u32(bytes, off + 0x84 + k * 8),
				"code": _u32(bytes, off + 0xa8 + k * 4),
			})
		var action_ids: Array[int] = []
		for k in range(4):
			action_ids.append(_u32(bytes, off + 0x98 + k * 4))
		triggers.append({
			"name": _read_cp1251(bytes, off, 64),
			"pairs": pairs, "actions": action_ids,
			"once": _u32(bytes, off + 0xb4) != 0,
		})
		off += 184
	if off != end:
		diagnostics.append("Type-7 record has %d trailing bytes after the script arrays." % (end - off))
	var action_nodes: Array = actions_result.nodes
	var check_nodes: Array = checks_result.nodes
	var landing_points: Array = []
	var summary := {"actions": action_nodes.size(), "checks": check_nodes.size(), "triggers": triggers.size(), "victory": 0, "defeat": 0, "messages": 0, "landing": [], "unsupported": [], "diagnostics": diagnostics}
	for node in action_nodes:
		match int(node.opcode):
			4: summary["victory"] = int(summary.victory) + 1
			5: summary["defeat"] = int(summary.defeat) + 1
			2: summary["messages"] = int(summary.messages) + 1
			65538:
				var point := [int(node.values[0]), int(node.values[1])]
				landing_points.append(point)
				if summary.landing.is_empty():
					summary["landing"] = point
	var program := {
		"actions": action_nodes, "checks": check_nodes, "triggers": triggers,
		"landing_points": landing_points, "diagnostics": diagnostics,
	}
	summary["unsupported"] = script_unsupported(program)
	return {"ok": true, "program": program, "summary": summary}

## Opcodes this build cannot execute yet (kept in sync with
## ImportedTriggerMachine.SUPPORTED_*; duplicated here so the importer
## stays usable without instantiating the runtime).
static func script_unsupported(program: Dictionary) -> Array[String]:
	var supported_checks := [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 12, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 65538]
	var supported_actions := [1, 2, 3, 4, 5, 6, 7, 8, 10, 11, 12, 13, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 27, 28, 29, 30, 32, 33, 34, 35, 36, 38, 39, 65538]
	var result: Array[String] = []
	for node in program.get("checks", []):
		var entry := "check:%d" % int(node.get("opcode", 0))
		if int(node.get("opcode", 0)) not in supported_checks and entry not in result:
			result.append(entry)
	for node in program.get("actions", []):
		var entry := "action:%d" % int(node.get("opcode", 0))
		if int(node.get("opcode", 0)) not in supported_actions and entry not in result:
			result.append(entry)
	return result

static func _script_referenced_unit_ids(program: Dictionary) -> Dictionary:
	var referenced := {}
	for node in program.get("actions", []) + program.get("checks", []):
		var types: Array = node.get("types", [])
		var values: Array = node.get("values", [])
		for i in range(mini(types.size(), values.size())):
			if int(types[i]) == 4:
				referenced[int(values[i])] = true
	return referenced

static func _owner_hostile(players: Array, owner: int, is_human: bool) -> bool:
	if owner < 1 or owner > players.size():
		return not is_human
	var player: Dictionary = players[owner - 1]
	if bool(player.get("allied", false)):
		return false
	if bool(player.get("hostile", false)):
		return true
	return not is_human

## Convert a parsed map into mission fixture data: party at the landing
## point, imported units with stable source identities, buildings as
## props, and the type-7 script translated into cropped cell space.
## Crops to 96x96 around the landing to keep the sim light; script
## units outside the crop are kept off-map so checks/actions naming
## them still resolve instead of silently losing the unit.
## `options` may carry data_bin_units ({definition_id: stats}) from
## RomFormats.parse_data_bin; those stats are exact and are marked so
## party/grade scaling does not multiply them a second time.
static func to_mission_data(parsed: Dictionary, party_template: Array, options: Dictionary = {}) -> Dictionary:
	if not bool(parsed.get("ok", false)):
		return {}
	var width := int(parsed.width)
	var height := int(parsed.height)
	var program: Dictionary = parsed.get("script", {})
	var landing: Array = parsed.trigger_summary.get("landing", [])
	var center := Vector2i(width / 2, height / 2)
	if landing.size() >= 2:
		center = Vector2i(clampi(int(landing[0]), 0, width - 1), clampi(int(landing[1]), 0, height - 1))
	var crop_w := mini(width, 96)
	var crop_h := mini(height, 96)
	var origin := Vector2i(
		clampi(center.x - crop_w / 2, 0, maxi(0, width - crop_w)),
		clampi(center.y - crop_h / 2, 0, maxi(0, height - crop_h)))
	var terrain_cells: Array = []
	var blocked_cells: Array = []
	var blocked_set: Dictionary = {}
	var props: Array = []
	var prop_cells: Dictionary = {}
	for y in range(crop_h):
		for x in range(crop_w):
			var idx := (origin.y + y) * width + (origin.x + x)
			terrain_cells.append({"cell": [x, y], "kind": str(parsed.terrain[idx])})
			if bool(parsed.blocked[idx]):
				blocked_cells.append([x, y])
				blocked_set[Vector2i(x, y)] = true
	for object_value in parsed.objects:
		var ox := int(object_value.x) - origin.x
		var oy := int(object_value.y) - origin.y
		var cell := Vector2i(ox, oy)
		if ox >= 0 and oy >= 0 and ox < crop_w and oy < crop_h and props.size() < 600 and not prop_cells.has(cell):
			var object_kind := str(object_value.kind)
			var prop_kind := "oak" if object_kind == "tree" else "rock" if object_kind == "rock" else "ruin_wall" if object_kind == "ruin" else "bush"
			props.append({"cell": [ox, oy], "kind": prop_kind})
			prop_cells[cell] = true
			if prop_kind != "bush" and not blocked_set.has(cell):
				blocked_cells.append([ox, oy])
				blocked_set[cell] = true
	var script_buildings: Array = []
	for building in parsed.buildings:
		var bx := int(building.x) - origin.x
		var by := int(building.y) - origin.y
		script_buildings.append({
			"building_id": int(building.get("building_id", 0)),
			"x": bx, "y": by, "value": 100,
			"owner": int(building.get("owner", 0)),
			"kind": int(building.get("kind", 0)),
		})
		var cell := Vector2i(bx, by)
		if bx >= 0 and by >= 0 and bx < crop_w and by < crop_h and not prop_cells.has(cell):
			var prop_kind := "house"
			match str(building.class):
				"tower", "castle": prop_kind = "tower"
				"well": prop_kind = "well"
				"altar": prop_kind = "ruin_pillar"
				"bridge": prop_kind = "bush"
			props.append({"cell": [bx, by], "kind": prop_kind})
			prop_cells[cell] = true
			if prop_kind != "bush" and not blocked_set.has(cell):
				blocked_cells.append([bx, by])
				blocked_set[cell] = true
	# Free-cell search in cropped space (Chebyshev rings, deterministic).
	var occupied: Dictionary = {}
	var find_free := func(wanted: Vector2i) -> Vector2i:
		for radius in range(0, 13):
			var best := Vector2i(-1, -1)
			var best_distance := 1e9
			for dy in range(-radius, radius + 1):
				for dx in range(-radius, radius + 1):
					if maxi(absi(dx), absi(dy)) != radius:
						continue
					var cell := wanted + Vector2i(dx, dy)
					if cell.x < 0 or cell.y < 0 or cell.x >= crop_w or cell.y >= crop_h:
						continue
					if blocked_set.has(cell) or occupied.has(cell):
						continue
					var distance := Vector2(dx, dy).length()
					if distance < best_distance:
						best_distance = distance
						best = cell
			if best != Vector2i(-1, -1):
				return best
		return Vector2i(-1, -1)
	var units: Array = []
	var party_ids: Array = []
	var spawn := Vector2i(clampi(center.x - origin.x, 1, maxi(1, crop_w - 2)), clampi(center.y - origin.y, 1, maxi(1, crop_h - 2)))
	for i in range(party_template.size()):
		var hero: Dictionary = party_template[i].duplicate(true)
		var cell: Vector2i = find_free.call(spawn + Vector2i(i, 0))
		if cell == Vector2i(-1, -1):
			cell = find_free.call(spawn)
		if cell == Vector2i(-1, -1):
			continue
		occupied[cell] = true
		hero["cell"] = [cell.x, cell.y]
		hero["script_owner"] = int(parsed.get("self_owner", 1))
		units.append(hero)
		party_ids.append(str(hero.id))
	var referenced := _script_referenced_unit_ids(program)
	var data_bin_units: Dictionary = options.get("data_bin_units", {})
	var imported_count := 0
	for unit_value in parsed.units:
		if imported_count >= 320:
			break
		var source_index := int(unit_value.get("source_index", imported_count))
		var script_id := int(unit_value.get("script_id", 0))
		var hostile := bool(unit_value.get("hostile", false))
		var form := str(unit_value.get("kind", ""))
		var is_referenced: bool = referenced.has(script_id)
		if form.is_empty() and not is_referenced and not hostile:
			continue
		if form.is_empty():
			form = "goblin" if hostile else "villager"
		var ux := int(unit_value.x) - origin.x
		var uy := int(unit_value.y) - origin.y
		var inside := ux >= 0 and uy >= 0 and ux < crop_w and uy < crop_h
		if not inside and not is_referenced:
			continue
		var grade := clampi(int(unit_value.get("grade", 1)), 1, 5)
		var stats: Dictionary = data_bin_units.get(int(unit_value.get("definition_id", 0)), data_bin_units.get(str(int(unit_value.get("definition_id", 0))), {}))
		var authored_max_hp := int(unit_value.get("max_hp", 0))
		var authored_hp := int(unit_value.get("hp", 0))
		var exact := not stats.is_empty()
		var max_hp := maxi(1, int(stats.get("health_max", 0))) if exact and int(stats.get("health_max", 0)) > 0 else maxi(20, authored_max_hp if authored_max_hp > 0 else 40 + grade * 25)
		var damage := 5 + grade * 3
		if exact and (int(stats.get("damage_min", 0)) > 0 or int(stats.get("damage_max", 0)) > 0):
			damage = maxi(1, (maxi(0, int(stats.get("damage_min", 0))) + maxi(0, int(stats.get("damage_max", 0)))) / 2)
		var cell := Vector2i(clampi(ux, 0, crop_w - 1), clampi(uy, 0, crop_h - 1))
		var off_map := not inside
		if inside:
			var free_cell: Vector2i = find_free.call(cell)
			if free_cell == Vector2i(-1, -1):
				off_map = true
			else:
				cell = free_cell
				occupied[cell] = true
		var unit_data := {
			"id": "%s_alm_%d" % ["enemy" if hostile else "npc", source_index],
			"name": str(stats.get("name", form.capitalize())),
			"kind": "enemy" if hostile else "npc",
			"faction": "hostile" if hostile else "neutral",
			"cell": [cell.x, cell.y],
			"max_hp": max_hp,
			"hp": clampi(authored_hp, 1, max_hp) if authored_hp > 0 else max_hp,
			"damage": damage, "range": 1, "grade": grade,
			"form": form,
			"is_boss": hostile and grade >= 5,
			"script_id": script_id,
			"script_group": int(unit_value.get("script_group", 0)),
			"script_owner": int(unit_value.get("owner", 0)),
			"off_map": off_map,
			"exact_stats": exact,
		}
		if exact:
			if int(stats.get("mana_max", 0)) > 0:
				unit_data["max_resource"] = int(stats.mana_max)
				unit_data["resource"] = int(stats.mana_max)
			if int(stats.get("armor", 0)) > 0:
				unit_data["armor_bonus"] = int(stats.armor)
		units.append(unit_data)
		imported_count += 1
	var imported_script := _translate_program(program, origin, parsed, script_buildings)
	var has_win := false
	var has_lose := false
	for node in program.get("actions", []):
		if int(node.get("opcode", 0)) == 4:
			has_win = true
		if int(node.get("opcode", 0)) == 5:
			has_lose = true
	for node in program.get("checks", []):
		if int(node.get("opcode", 0)) == 18:
			has_lose = true
	var mission_id := str(options.get("mission_id", "imported_alm"))
	return {
		"id": mission_id,
		"title": str(parsed.get("name", "Imported map")),
		"map": {
			"width": crop_w, "height": crop_h,
			"tile_count": 6,
			"tile_palette": {"grass": 0, "path": 1, "water": 2, "moss": 3, "collision": 4, "decor": 5},
			"blocked": blocked_cells, "terrain": terrain_cells, "props": props,
		},
		"units": units, "party": party_ids,
		"abilities": [], "effects": [], "dialogues": [], "quests": [], "triggers": [],
		"items": [], "shop_stock": [], "starting_inventory": [],
		"imported_script": imported_script,
		"music_zones": _translate_music_zones(parsed.get("music_zones", {}), origin),
		"import_summary": {
			"actions": int(parsed.trigger_summary.get("actions", 0)),
			"checks": int(parsed.trigger_summary.get("checks", 0)),
			"triggers": int(parsed.trigger_summary.get("triggers", 0)),
			"unsupported": script_unsupported(program),
			"diagnostics": program.get("diagnostics", []),
			"origin": [origin.x, origin.y],
			"source_size": [width, height],
		},
		"mission_rules": {
			"victory": "script" if has_win else "eliminate_all_enemies",
			"defeat": "script" if has_lose else "no_living_heroes",
		},
		"campaign": {"campaign_id": "campaign_" + mission_id, "gold": 120},
		"localization_keys": [],
	}

## Translate script coordinates (slot types 5=X, 6=Y) into cropped
## mission space and attach diplomacy/building host data.
static func _translate_program(program: Dictionary, origin: Vector2i, parsed: Dictionary, script_buildings: Array) -> Dictionary:
	if program.is_empty():
		return {}
	var translated: Dictionary = program.duplicate(true)
	for field in ["actions", "checks"]:
		for node in translated.get(field, []):
			var values: Array = node.get("values", [])
			var types: Array = node.get("types", [])
			for i in range(mini(values.size(), types.size())):
				if int(types[i]) == 5:
					values[i] = int(values[i]) - origin.x
				elif int(types[i]) == 6:
					values[i] = int(values[i]) - origin.y
			node["values"] = values
	var landing_points: Array = []
	for point in translated.get("landing_points", []):
		if typeof(point) == TYPE_ARRAY and point.size() >= 2:
			landing_points.append([int(point[0]) - origin.x, int(point[1]) - origin.y])
	translated["landing_points"] = landing_points
	translated["self_owner"] = int(parsed.get("self_owner", 1))
	var relations: Dictionary = {}
	var owner_hostile: Dictionary = {}
	for player in parsed.get("players", []):
		var index := int(player.get("index", 0))
		owner_hostile[str(index)] = bool(player.get("hostile", false))
		var diplomacy: Array = player.get("diplomacy", [])
		for i in range(diplomacy.size()):
			relations["%d:%d" % [index, i + 1]] = int(diplomacy[i])
	translated["relations"] = relations
	translated["owner_hostile"] = owner_hostile
	translated["buildings"] = script_buildings
	return translated

## Scan user://maps for the player's own .alm files (local import only).
static func scan_local_maps(directory: String = "user://maps") -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var dir := DirAccess.open(directory)
	if dir == null:
		return result
	var names: Array[String] = []
	for file_name in dir.get_files():
		if file_name.to_lower().ends_with(".alm"):
			names.append(file_name)
	names.sort()
	for file_name in names:
		var path := directory.path_join(file_name)
		var inspected := inspect_file(path)
		result.append({
			"file_name": file_name,
			"path": path,
			"ok": bool(inspected.get("ok", false)),
			"error": str(inspected.get("error", "")),
			"size": int(inspected.get("size", 0)),
		})
	return result

## Music areas (type 12): head record + area records, 28 bytes each
## (x, y, radius, themes[4] as i32; theme -1 = none, 0..16 = b00..b16).
## Circles, not rectangles; selection is nearest containing area.
static func parse_music_zones(bytes: PackedByteArray, record: Dictionary, expected_areas: int = -1) -> Dictionary:
	var diagnostics: Array[String] = []
	var offset := int(record.get("offset", 0))
	var size := int(record.get("size", 0))
	if size < 28 or offset + size > bytes.size():
		if size > 0:
			diagnostics.append("Music zone record shorter than one 28-byte area; skipped.")
		return {"head": {}, "zones": [], "diagnostics": diagnostics}
	if size % 28 != 0:
		diagnostics.append("Music zone record size %d is not a multiple of 28; tail skipped." % size)
	var read_zone := func(at: int, is_head: bool) -> Dictionary:
		var themes: Array[int] = []
		for k in range(4):
			themes.append(_i32(bytes, at + 12 + k * 4))
		return {"x": _i32(bytes, at), "y": _i32(bytes, at + 4), "radius": _i32(bytes, at + 8),
			"themes": themes, "is_head": is_head}
	var records := size / 28
	var head: Dictionary = read_zone.call(offset, true)
	var zones: Array = []
	for i in range(1, records):
		zones.append(read_zone.call(offset + i * 28, false))
	if expected_areas >= 0 and expected_areas != zones.size():
		diagnostics.append("Music zones in type 12: %d, meta counter promised %d; payload size wins." % [zones.size(), expected_areas])
	for zone in [head] + zones:
		for theme in zone.themes:
			if theme < -1 or theme > 16:
				diagnostics.append("Music zone theme %d outside -1..16; ignored." % theme)
				break
	return {"head": head, "zones": zones, "diagnostics": diagnostics}

static func _translate_music_zones(music: Dictionary, origin: Vector2i) -> Dictionary:
	if music.is_empty():
		return {"head": {}, "zones": []}
	var translate := func(zone: Dictionary) -> Dictionary:
		if zone.is_empty():
			return {}
		var copy := zone.duplicate(true)
		copy["x"] = int(zone.get("x", 0)) - origin.x
		copy["y"] = int(zone.get("y", 0)) - origin.y
		return copy
	var zones: Array = []
	for zone in music.get("zones", []):
		zones.append(translate.call(zone))
	return {"head": translate.call(music.get("head", {})), "zones": zones}
