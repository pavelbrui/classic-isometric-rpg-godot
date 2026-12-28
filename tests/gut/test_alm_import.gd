extends GutTest

const AlmImporterScript := preload("res://content/alm_importer.gd")
const MissionLoaderScript := preload("res://content/mission_loader.gd")
const MissionStateScript := preload("res://content/mission_state.gd")
const TacticalSimulationScript := preload("res://simulation/tactical_simulation.gd")
const RomFormatsScript := preload("res://content/rom_formats.gd")
const SpriteSlotsScript := preload("res://presentation/sprite_slots.gd")

func _record(type_id: int, payload: PackedByteArray) -> PackedByteArray:
	var header := PackedByteArray()
	header.resize(20)
	header.encode_u32(4, 20)
	header.encode_u32(8, payload.size())
	header.encode_u32(12, type_id)
	return header + payload

func _synthetic_m7r() -> PackedByteArray:
	var width := 32
	var height := 32
	var total := width * height
	var meta := PackedByteArray()
	meta.resize(660)
	meta.encode_u32(0, width)
	meta.encode_u32(4, height)
	meta.encode_u32(0x1c, 2) # players
	meta.encode_u32(0x20, 1) # buildings
	meta.encode_u32(0x24, 2) # units
	var name := "Test Map".to_ascii_buffer()
	for i in range(name.size()):
		meta[0x44 + i] = name[i]
	var tiles := PackedByteArray()
	tiles.resize(total * 2)
	tiles.encode_u16((16 * width + 16) * 2, 0x200) # water
	var heights := PackedByteArray()
	heights.resize(total)
	heights[16 * width + 20] = 100
	var buildings := PackedByteArray()
	buildings.resize(20)
	buildings.encode_s32(0, 18 * 256)
	buildings.encode_s32(4, 18 * 256)
	buildings.encode_u32(8, 34) # shop
	var players := PackedByteArray()
	players.resize(152)
	var self_name := "self".to_ascii_buffer()
	for i in range(self_name.size()):
		players[0x0c + i] = self_name[i]
	var monster_name := "monster".to_ascii_buffer()
	for i in range(monster_name.size()):
		players[76 + 0x0c + i] = monster_name[i]
	var units := PackedByteArray()
	units.resize(96)
	units.encode_s32(0, 20 * 256)
	units.encode_s32(4, 20 * 256)
	units.encode_u32(0x14, 651) # dragon_fire grade 4
	units.encode_u32(0x18, 2)
	units.encode_s16(0x24, 300)
	units.encode_s16(0x26, 300)
	units.encode_s32(48, 21 * 256)
	units.encode_s32(52, 21 * 256)
	units.encode_u32(48 + 0x14, 600) # goblin grade 1
	units.encode_u32(48 + 0x18, 2)
	var bytes := PackedByteArray()
	bytes.resize(20)
	bytes[0] = 0x4d
	bytes[1] = 0x37
	bytes[2] = 0x52
	bytes.encode_u32(0x0c, 6)
	bytes.encode_u32(0x10, 1300)
	bytes += _record(0, meta)
	bytes += _record(1, tiles)
	bytes += _record(2, heights)
	bytes += _record(4, buildings)
	bytes += _record(5, players)
	bytes += _record(6, units)
	return bytes

func test_synthetic_m7r_parses_and_converts() -> void:
	var parsed: Dictionary = AlmImporterScript.parse_bytes(_synthetic_m7r())
	assert_true(bool(parsed.get("ok", false)), "synthetic M7R parses: %s" % str(parsed.get("error", "")))
	assert_eq(str(parsed.name), "Test Map")
	assert_eq(int(parsed.width), 32)
	assert_eq(str(parsed.terrain[16 * 32 + 16]), "water")
	assert_eq(int(parsed.elevation[16 * 32 + 20]), 3)
	assert_eq(parsed.buildings.size(), 1)
	assert_eq(str(parsed.buildings[0].class), "shop")
	assert_eq(parsed.units.size(), 2)
	assert_eq(str(parsed.units[0].kind), "dragon_fire")
	assert_eq(int(parsed.units[0].grade), 4)
	assert_true(bool(parsed.units[0].hostile))
	var mission: Dictionary = AlmImporterScript.to_mission_data(parsed, [
		{"id": "hero_lyra", "name": "Lyra", "kind": "hero", "cell": [0, 0], "max_hp": 100, "damage": 10},
	])
	assert_eq(mission.units.size(), 3, "party + 2 imported enemies")
	assert_eq(str(mission.units[1].form), "dragon_fire")

func test_corrupt_files_fail_closed() -> void:
	assert_false(bool(AlmImporterScript.parse_bytes(PackedByteArray()).ok))
	var junk := PackedByteArray()
	junk.resize(64)
	assert_eq(str(AlmImporterScript.parse_bytes(junk).error), "unknown_magic")
	var truncated := _synthetic_m7r().slice(0, 60)
	assert_false(bool(AlmImporterScript.parse_bytes(truncated).ok))

func test_unit_and_building_tables() -> void:
	assert_eq(str(AlmImporterScript.unit_kind_for_definition_id(648).kind), "dragon")
	assert_eq(str(AlmImporterScript.unit_kind_for_definition_id(649).kind), "dragon_green")
	assert_eq(str(AlmImporterScript.unit_kind_for_definition_id(650).kind), "dragon_ancient")
	assert_eq(int(AlmImporterScript.unit_kind_for_definition_id(813).grade), 5)
	assert_true(AlmImporterScript.unit_kind_for_definition_id(719).is_empty())
	assert_eq(str(AlmImporterScript.building_class_for_kind(33)), "bridge")
	assert_eq(str(AlmImporterScript.building_class_for_kind(57)), "castle")
	assert_eq(str(AlmImporterScript.tile_terrain_for_word(0x200).terrain), "water")

func test_rom_format_guards() -> void:
	assert_eq(str(RomFormatsScript.classify("map01.alm")), "alm_map")
	assert_eq(str(RomFormatsScript.classify("GRAPHICS.RES")), "res_archive")
	assert_eq(str(RomFormatsScript.classify("units.reg")), "reg_registry")
	assert_eq(str(RomFormatsScript.classify("pal.256")), "sprite_256")
	assert_eq(str(RomFormatsScript.classify("data.bin")), "data_bin")
	assert_false(bool(RomFormatsScript.inspect_bytes("pal.256", PackedByteArray()).ok))
	var palette := PackedByteArray()
	palette.resize(768)
	palette[0] = 255
	assert_true(bool(RomFormatsScript.inspect_bytes("pal.256", palette).ok))
	var colors: Array = RomFormatsScript.decode_palette_256(palette)
	assert_eq(colors.size(), 256)
	assert_almost_eq(colors[0].r, 1.0, 0.01)
	assert_eq(str(RomFormatsScript.classify("mission10.txt")), "mission_text")


func _script_node(label: String, opcode: int, node_id: int, values: Array = [], types: Array = [], names: Array = []) -> PackedByteArray:
	var node := PackedByteArray()
	node.resize(796)
	var label_bytes := label.to_ascii_buffer()
	for i in range(mini(label_bytes.size(), 63)):
		node[i] = label_bytes[i]
	node.encode_u32(0x40, opcode)
	node.encode_u32(0x44, node_id)
	for i in range(mini(values.size(), 10)):
		node.encode_s32(0x4c + i * 4, int(values[i]))
	for i in range(mini(types.size(), 10)):
		node.encode_u32(0x74 + i * 4, int(types[i]))
	for i in range(mini(names.size(), 10)):
		var name_bytes := str(names[i]).to_ascii_buffer()
		for j in range(mini(name_bytes.size(), 63)):
			node[0x9c + i * 64 + j] = name_bytes[j]
	return node

func _script_trigger(name: String, pairs: Array, action_ids: Array, once: bool) -> PackedByteArray:
	var trigger := PackedByteArray()
	trigger.resize(184)
	var name_bytes := name.to_ascii_buffer()
	for i in range(mini(name_bytes.size(), 63)):
		trigger[i] = name_bytes[i]
	for i in range(mini(pairs.size(), 3)):
		trigger.encode_u32(0x80 + i * 8, int(pairs[i][0]))
		trigger.encode_u32(0x84 + i * 8, int(pairs[i][1]))
		trigger.encode_u32(0xa8 + i * 4, int(pairs[i][2]))
	for i in range(mini(action_ids.size(), 4)):
		trigger.encode_u32(0x98 + i * 4, int(action_ids[i]))
	trigger.encode_u32(0xb4, 1 if once else 0)
	return trigger

func _script_record(actions: Array, checks: Array, triggers: Array) -> PackedByteArray:
	var payload := PackedByteArray()
	var count := PackedByteArray()
	count.resize(4)
	count.encode_u32(0, actions.size())
	payload += count
	for node in actions:
		payload += node
	count.encode_u32(0, checks.size())
	payload += count
	for node in checks:
		payload += node
	count.encode_u32(0, triggers.size())
	payload += count
	for trigger in triggers:
		payload += trigger
	return payload

func _synthetic_scripted_m7r() -> PackedByteArray:
	var width := 128
	var height := 32
	var total := width * height
	var meta := PackedByteArray()
	meta.resize(660)
	meta.encode_u32(0, width)
	meta.encode_u32(4, height)
	meta.encode_u32(0x1c, 3) # players
	meta.encode_u32(0x20, 1) # buildings
	meta.encode_u32(0x24, 4) # units
	var map_name := "Scripted Map".to_ascii_buffer()
	for i in range(map_name.size()):
		meta[0x44 + i] = map_name[i]
	var tiles := PackedByteArray()
	tiles.resize(total * 2)
	var heights := PackedByteArray()
	heights.resize(total)
	var objects := PackedByteArray()
	objects.resize(total)
	objects[15 * width + 99] = 170 # ruin
	objects[15 * width + 98] = 30 # tree
	var buildings := PackedByteArray()
	buildings.resize(20)
	buildings.encode_s32(0, 102 * 256)
	buildings.encode_s32(4, 16 * 256)
	buildings.encode_u32(8, 34) # shop
	buildings.encode_u16(0x0e, 2)
	buildings.encode_s16(0x12, 77)
	var players := PackedByteArray()
	players.resize(76 * 3)
	for i in range(3):
		var pname: String = ["self", "monster", "ally"][i]
		var name_bytes := pname.to_ascii_buffer()
		for j in range(name_bytes.size()):
			players[i * 76 + 0x0c + j] = name_bytes[j]
	players.encode_u16(0x2c + 1 * 2, 2) # self -> monster hostile
	players.encode_u16(0x2c + 2 * 2, 18) # self -> ally allied
	var units := PackedByteArray()
	units.resize(48 * 4)
	# 0: hostile goblin inside crop, script 501, group 7.
	units.encode_s32(0, 100 * 256)
	units.encode_s32(4, 18 * 256)
	units.encode_u32(0x14, 600)
	units.encode_u32(0x18, 2)
	units.encode_s16(0x24, 50)
	units.encode_s16(0x26, 60)
	units.encode_u32(0x28, 501)
	units.encode_u32(0x2c, 7)
	# 1: referenced non-hostile outside crop (protected), script 502.
	units.encode_s32(48, 10 * 256)
	units.encode_s32(48 + 4, 16 * 256)
	units.encode_u32(48 + 0x0c, 0x10) # human
	units.encode_u32(48 + 0x18, 1)
	units.encode_u32(48 + 0x28, 502)
	# 2: allied human inside crop, script 503.
	units.encode_s32(96, 101 * 256)
	units.encode_s32(96 + 4, 17 * 256)
	units.encode_u32(96 + 0x0c, 0x10)
	units.encode_u32(96 + 0x18, 3)
	units.encode_u32(96 + 0x28, 503)
	# 3: unreferenced hostile outside crop: must be skipped.
	units.encode_s32(144, 10 * 256)
	units.encode_s32(144 + 4, 20 * 256)
	units.encode_u32(144 + 0x14, 600)
	units.encode_u32(144 + 0x18, 2)
	units.encode_u32(144 + 0x28, 504)
	var actions := [
		_script_node("landing", 65538, 1, [100, 16], [5, 6]),
		_script_node("greeting", 2, 2, [1], [0], ["The old road remembers you, traveller."]),
		_script_node("gold", 23, 3, [1, 50], [3, 0]),
		_script_node("give_item", 12, 4, [501, 9001], [4, 8]),
		_script_node("hide", 16, 5, [501], [4]),
		_script_node("return", 17, 6, [501], [4]),
		_script_node("relocate", 27, 7, [501, 104, 20], [4, 5, 6]),
		_script_node("win", 4, 8),
		_script_node("cast_cell", 21, 9, [100, 16], [5, 6]),
		_script_node("peace", 10, 10, [1, 2, 0], [0, 0, 0]),
	]
	var checks := [
		_script_node("one", 65538, 101, [1]),
		_script_node("group_count", 1, 102, [7], [2]),
		_script_node("goblin_alive", 5, 103, [501], [4]),
		_script_node("protect_elder", 18, 104, [502], [4]),
		_script_node("at_relocate", 7, 105, [501, 104, 20], [4, 5, 6]),
		_script_node("zero", 65538, 106, [0]),
		_script_node("ally_alive", 5, 107, [503], [4]),
	]
	var triggers := [
		_script_trigger("greet", [[102, 101, 4]], [2, 3, 4], true),
		_script_trigger("move_and_peace", [[103, 101, 0]], [5, 6, 7, 10], true),
		_script_trigger("unsupported", [[101, 101, 0]], [9], true),
		_script_trigger("win_at_point", [[105, 106, 0]], [8], true),
	]
	var bytes := PackedByteArray()
	bytes.resize(20)
	bytes[0] = 0x4d
	bytes[1] = 0x37
	bytes[2] = 0x52
	bytes.encode_u32(0x0c, 8)
	bytes.encode_u32(0x10, 1300)
	bytes += _record(0, meta)
	bytes += _record(1, tiles)
	bytes += _record(2, heights)
	bytes += _record(3, objects)
	bytes += _record(4, buildings)
	bytes += _record(5, players)
	bytes += _record(6, units)
	bytes += _record(7, _script_record(actions, checks, triggers))
	return bytes

func test_scripted_alm_import_executes_and_saves() -> void:
	var parsed: Dictionary = AlmImporterScript.parse_bytes(_synthetic_scripted_m7r())
	assert_true(bool(parsed.get("ok", false)), "scripted M7R parses: %s" % str(parsed.get("error", "")))
	assert_eq(int(parsed.trigger_summary.actions), 10)
	assert_eq(int(parsed.trigger_summary.checks), 7)
	assert_eq(int(parsed.trigger_summary.triggers), 4)
	assert_false("action:21" in parsed.trigger_summary.unsupported, "cast-at-cell supported")
	var mission: Dictionary = AlmImporterScript.to_mission_data(parsed, [
		{"id": "hero_lyra", "name": "Lyra", "kind": "hero", "cell": [0, 0], "max_hp": 100, "hp": 100, "damage": 10},
	], {"mission_id": "imported_scripted", "data_bin_units": {600: {"health_max": 77, "damage_min": 10, "damage_max": 14, "mana_max": 33, "armor": 4, "name": "Exact Goblin"}}})
	assert_eq(str(mission.mission_rules.victory), "script")
	assert_eq(str(mission.mission_rules.defeat), "script")
	assert_eq(mission.import_summary.origin, [32, 0], "crop origin follows landing")
	var by_id := {}
	for unit in mission.units:
		by_id[str(unit.id)] = unit
	assert_true(by_id.has("enemy_alm_0"))
	assert_true(by_id.has("npc_alm_1"), "referenced off-crop NPC kept")
	assert_true(by_id.has("npc_alm_2"), "allied human kept as NPC")
	assert_false(by_id.has("enemy_alm_3"), "unreferenced off-crop hostile skipped")
	assert_true(bool(by_id.npc_alm_1.off_map))
	assert_eq(int(by_id.enemy_alm_0.max_hp), 77, "data.bin exact HP")
	assert_eq(int(by_id.enemy_alm_0.hp), 50, "authored HP preserved")
	assert_eq(int(by_id.enemy_alm_0.damage), 12)
	assert_true(bool(by_id.enemy_alm_0.exact_stats))
	var prop_kinds: Array = []
	for prop in mission.map.props:
		prop_kinds.append(str(prop.kind))
	assert_true("ruin_wall" in prop_kinds)
	assert_true("oak" in prop_kinds)
	var validated: Dictionary = MissionLoaderScript.validate(mission)
	assert_true(bool(validated.get("ok", false)), "imported mission validates: %s" % str(validated.get("errors", [])))
	var state = MissionStateScript.new()
	assert_eq(state.configure(mission), [])
	assert_eq(int(state.units_by_id.enemy_alm_0.max_hp), 77, "exact stats not party-scaled")
	var sim = TacticalSimulationScript.new(state)
	sim.autocast_mode = "off"
	var event_types: Array[String] = []
	sim.event_emitted.connect(func(event: Dictionary) -> void: event_types.append(str(event.get("type", ""))))
	for i in range(20):
		sim.step()
	assert_true("script_message" in event_types)
	assert_true("script_gold" in event_types)
	assert_true("script_cast" in event_types, "cast-at-cell executes")
	assert_true("script_unit_moved" in event_types)
	assert_true("script_diplomacy" in event_types)
	assert_eq(int(state.campaign.gold), 170)
	assert_true(state.units_by_id.enemy_alm_0.script_items.has(9001))
	assert_eq(state.units_by_id.enemy_alm_0.cell, Vector2i(72, 20), "relocate translated by crop origin")
	assert_eq(str(state.units_by_id.enemy_alm_0.kind), "npc", "diplomacy peace applied")
	# Save round-trip keeps script state, items, off-map and kind.
	var saved: Dictionary = state.to_save_dictionary()
	assert_true(saved.has("script_state"))
	var restored = MissionStateScript.new()
	assert_eq(restored.configure(mission), [])
	assert_eq(restored.restore_save_dictionary(saved), [])
	assert_eq(int(restored.script_machine.pass_count), 1)
	assert_eq(int(restored.campaign.gold), 170)
	assert_true(restored.units_by_id.enemy_alm_0.script_items.has(9001))
	assert_eq(str(restored.units_by_id.enemy_alm_0.kind), "npc")
	assert_true(bool(restored.units_by_id.npc_alm_1.off_map))
	for i in range(20):
		sim.step()
	assert_eq(str(state.terminal_state), "victory", "script win on second pass")
	# Check 18: protected unit death defeats by authorship.
	var protect_state = MissionStateScript.new()
	assert_eq(protect_state.configure(mission), [])
	protect_state.units_by_id.npc_alm_1.hp = 0
	protect_state.script_machine.run_pass()
	assert_eq(str(protect_state.script_machine.outcome), "defeat")

func test_script_record_fail_closed() -> void:
	var truncated := _synthetic_scripted_m7r()
	truncated = truncated.slice(0, truncated.size() - 10)
	assert_false(bool(AlmImporterScript.parse_bytes(truncated).get("ok", false)))
	var bytes := _synthetic_m7r()
	bytes.encode_u32(0x0c, 7)
	var payload := PackedByteArray()
	payload.resize(12)
	payload.encode_u32(0, 4001)
	bytes += _record(7, payload)
	var parsed: Dictionary = AlmImporterScript.parse_bytes(bytes)
	assert_false(bool(parsed.get("ok", false)))
	assert_eq(str(parsed.get("error", "")), "script_count_too_large")

func _res_archive() -> PackedByteArray:
	var payload := "hellogob!".to_ascii_buffer()
	var bytes := PackedByteArray()
	bytes.resize(24)
	bytes.encode_u32(0, 0x31415926)
	bytes.encode_u32(4, 0) # root first
	bytes.encode_u32(8, 2) # root count
	bytes.encode_u32(16, 24 + payload.size())
	bytes.encode_u32(20, 3) # node count
	bytes += payload
	var nodes := [
		{"name": "units", "offset": 2, "size": 1, "kind": 1},
		{"name": "readme", "offset": 24, "size": 5, "kind": 0},
		{"name": "goblin.256", "offset": 29, "size": 4, "kind": 0},
	]
	for node in nodes:
		var record := PackedByteArray()
		record.resize(32)
		record.encode_u32(4, int(node.offset))
		record.encode_u32(8, int(node.size))
		record.encode_u32(12, int(node.kind))
		var name_bytes := str(node.name).to_ascii_buffer()
		for i in range(name_bytes.size()):
			record[16 + i] = name_bytes[i]
		bytes += record
	return bytes

func test_res_archive_tree_and_cycle_diagnostic() -> void:
	var bytes := _res_archive()
	var parsed: Dictionary = RomFormatsScript.parse_res_archive(bytes)
	assert_true(bool(parsed.get("ok", false)))
	var paths: Array = []
	for entry in parsed.entries:
		paths.append(str(entry.path))
	assert_true("units/goblin.256" in paths)
	assert_true("readme" in paths)
	assert_eq(RomFormatsScript.extract_res_entry(bytes, parsed.entries[0]).get_string_from_ascii(), "gob!")
	var cyclic := bytes.duplicate()
	var node_table := 24 + 9
	cyclic.encode_u32(node_table + 4, 0) # units dir points at itself
	var reparsed: Dictionary = RomFormatsScript.parse_res_archive(cyclic)
	assert_true(bool(reparsed.get("ok", false)))
	assert_false(reparsed.diagnostics.is_empty(), "cycle reported, not hung")
	assert_false(bool(RomFormatsScript.parse_res_archive(PackedByteArray([1, 2, 3])).get("ok", false)))

func _reg_bytes(records: Array, pool: PackedByteArray, root_count: int) -> PackedByteArray:
	var bytes := PackedByteArray()
	bytes.resize(24)
	bytes.encode_u32(0, 0x31415926)
	bytes.encode_u32(4, 0)
	bytes.encode_u32(8, root_count)
	bytes.encode_u32(16, records.size())
	for record in records:
		var chunk := PackedByteArray()
		chunk.resize(32)
		if record.has("double_value"):
			chunk.encode_double(4, float(record.double_value))
		else:
			chunk.encode_s32(4, int(record.get("value", 0)))
			chunk.encode_u32(8, int(record.get("size", 0)))
		chunk.encode_u32(12, int(record.get("kind", 0)))
		var name_bytes := str(record.name).to_ascii_buffer()
		for i in range(mini(name_bytes.size(), 15)):
			chunk[16 + i] = name_bytes[i]
		bytes += chunk
	var pool_len := PackedByteArray()
	pool_len.resize(4)
	pool_len.encode_u32(0, pool.size())
	bytes += pool_len
	bytes += pool
	return bytes

func test_reg_registry_and_sheet_refs() -> void:
	var pool := "goblin".to_ascii_buffer()
	var records := [
		{"name": "Files", "value": 2, "size": 1, "kind": 1},
		{"name": "Unit0", "value": 3, "size": 4, "kind": 1},
		{"name": "File0", "value": 0, "size": 6, "kind": 0},
		{"name": "File", "value": 0, "size": 0, "kind": 2},
		{"name": "ID", "value": 600, "size": 0, "kind": 2},
		{"name": "CenterX", "value": 12, "size": 0, "kind": 2},
		{"name": "CenterY", "value": 20, "size": 0, "kind": 2},
	]
	var parsed: Dictionary = RomFormatsScript.parse_reg(_reg_bytes(records, pool, 2))
	assert_true(bool(parsed.get("ok", false)), "reg parses: %s" % str(parsed.get("error", "")))
	var refs: Array = RomFormatsScript.registry_sheet_refs("user://import/units.reg", parsed)
	assert_eq(refs.size(), 1)
	assert_eq(str(refs[0].resource_path), "units/goblin.256")
	assert_eq(int(refs[0].class_id), 600)
	assert_eq(int(refs[0].anchor_x), 12)
	var bad := _reg_bytes(records, pool, 2)
	bad.append(0)
	assert_false(bool(RomFormatsScript.parse_reg(bad).get("ok", false)), "size mismatch fails closed")

func test_reg_value_types() -> void:
	var pool := PackedByteArray()
	pool += "hello".to_ascii_buffer() # 0..5 string
	var int_array := PackedByteArray()
	int_array.resize(8)
	int_array.encode_s32(0, 3)
	int_array.encode_s32(4, -4)
	pool += int_array # 5..13
	var string_array := PackedByteArray()
	string_array.resize(4)
	string_array.encode_u32(0, 2)
	string_array += PackedByteArray([111, 110, 101, 0, 116, 119, 111, 0])
	pool += string_array # 13..25
	var double_array := PackedByteArray()
	double_array.resize(8)
	double_array.encode_double(0, 1.5)
	pool += double_array # 25..33
	var records := [
		{"name": "Text", "value": 0, "size": 5, "kind": 0},
		{"name": "Number", "value": 42, "size": 0, "kind": 2},
		{"name": "Ratio", "double_value": 2.5, "kind": 4},
		{"name": "Ints", "value": 5, "size": 8, "kind": 6},
		{"name": "Words", "value": 13, "size": 12, "kind": 8},
		{"name": "Doubles", "value": 25, "size": 8, "kind": 10},
	]
	var parsed: Dictionary = RomFormatsScript.parse_reg(_reg_bytes(records, pool, 6))
	assert_true(bool(parsed.get("ok", false)), "typed reg parses: %s" % str(parsed.get("error", "")))
	assert_eq(str(RomFormatsScript.reg_string(parsed.records, "Text")), "hello")
	assert_eq(RomFormatsScript.reg_int(parsed.records, "Number", 0), 42)
	assert_almost_eq(float(RomFormatsScript.reg_get(parsed.records, "Ratio").value), 2.5, 0.001)
	assert_eq(RomFormatsScript.reg_get(parsed.records, "Ints").value, [3, -4])
	assert_eq(RomFormatsScript.reg_get(parsed.records, "Words").value, ["one", "two"])
	assert_almost_eq(float(RomFormatsScript.reg_get(parsed.records, "Doubles").value[0]), 1.5, 0.001)

func test_pal_variants() -> void:
	var raw := PackedByteArray()
	raw.resize(1024)
	raw[0] = 10
	raw[1] = 20
	raw[2] = 30
	var parsed: Dictionary = RomFormatsScript.parse_pal(raw)
	assert_true(bool(parsed.get("ok", false)))
	assert_eq(parsed.palette[0], Color8(30, 20, 10))
	var bmp := PackedByteArray()
	bmp.resize(0x36 + 1024)
	bmp[0] = 0x42
	bmp[1] = 0x4d
	bmp[0x36 + 2] = 99
	parsed = RomFormatsScript.parse_pal(bmp)
	assert_true(bool(parsed.get("ok", false)))
	assert_eq(parsed.palette[0].r8, 99)
	var tables := PackedByteArray()
	tables.resize(16384)
	tables[1024 + 2] = 77
	parsed = RomFormatsScript.parse_pal(tables)
	assert_eq(int(parsed.tables), 16)
	assert_eq(parsed.palettes[1][0].r8, 77)
	var legacy := PackedByteArray()
	legacy.resize(768)
	legacy[0] = 63
	parsed = RomFormatsScript.parse_pal(legacy)
	assert_true(bool(parsed.get("ok", false)))
	assert_eq(parsed.palette[0].r8, 255, "6-bit legacy scaled")
	assert_false(bool(RomFormatsScript.parse_pal(PackedByteArray([1, 2])).get("ok", false)))

func _sheet_256() -> PackedByteArray:
	var bytes := PackedByteArray()
	bytes.resize(1024) # embedded palette
	bytes[1 * 4 + 2] = 255 # index 1 = red (BGR0)
	var data := PackedByteArray([2, 1, 2, 0x81, 1, 1]) # row0 literal, row1 skip+literal
	var header := PackedByteArray()
	header.resize(12)
	header.encode_u32(0, 2)
	header.encode_u32(4, 2)
	header.encode_u32(8, data.size())
	bytes += header
	bytes += data
	var trailer := PackedByteArray()
	trailer.resize(4)
	trailer.encode_u32(0, 0x80000001)
	bytes += trailer
	return bytes

func test_sprite_sheet_decoders() -> void:
	var sheet: Dictionary = RomFormatsScript.decode_sprite_256(_sheet_256())
	assert_true(bool(sheet.get("ok", false)), "256 sheet: %s" % str(sheet.get("error", "")))
	var rgba: PackedByteArray = sheet.frames[0].rgba
	assert_eq(rgba[0], 255)
	assert_eq(rgba[3], 255)
	assert_eq(rgba[2 * 4 + 3], 0, "skip op is transparent")
	assert_eq(rgba[3 * 4], 255)
	assert_false(bool(RomFormatsScript.decode_sprite_256(_sheet_256().slice(0, 1030)).get("ok", false)))
	# .16a: literal red pixel (level 15), skip, literal.
	var data16a := PackedByteArray()
	data16a.resize(10)
	data16a.encode_u16(0, 1) # literal n=1
	data16a.encode_u16(2, (15 << 9) | (1 << 1))
	data16a.encode_u16(4, (2 << 14) | 1) # skip n=1
	data16a.encode_u16(6, 1)
	data16a.encode_u16(8, (15 << 9) | (1 << 1))
	var bytes16a := PackedByteArray()
	var header := PackedByteArray()
	header.resize(12)
	header.encode_u32(0, 3)
	header.encode_u32(4, 1)
	header.encode_u32(8, data16a.size())
	bytes16a += header
	bytes16a += data16a
	var trailer := PackedByteArray()
	trailer.resize(4)
	trailer.encode_u32(0, 1)
	bytes16a += trailer
	var palette: Array = [Color.BLACK, Color.RED]
	var sheet16a: Dictionary = RomFormatsScript.decode_sprite_16a(bytes16a, palette)
	assert_true(bool(sheet16a.get("ok", false)), "16a sheet: %s" % str(sheet16a.get("error", "")))
	assert_eq(sheet16a.frames[0].rgba[3], 255)
	assert_eq(sheet16a.frames[0].rgba[1 * 4 + 3], 0)
	# .16 font sheet: intensities 8, 15, 0(pad).
	var data16 := PackedByteArray([2, 0xf8, 0x00])
	var bytes16 := PackedByteArray()
	header.encode_u32(0, 3)
	header.encode_u32(4, 1)
	header.encode_u32(8, data16.size())
	bytes16 += header
	bytes16 += data16
	bytes16 += trailer
	var sheet16: Dictionary = RomFormatsScript.decode_sprite_16(bytes16)
	assert_true(bool(sheet16.get("ok", false)), "16 sheet: %s" % str(sheet16.get("error", "")))
	assert_eq(sheet16.frames[0].rgba[3], 136)
	assert_eq(sheet16.frames[0].rgba[1 * 4 + 3], 255)
	assert_eq(SpriteSlotsScript.slot_for_form("goblin"), "goblin")
	assert_eq(SpriteSlotsScript.slot_for_form("villager"), "villager")
	assert_eq(SpriteSlotsScript.slot_for_form("hero_lyra"), "")

func _cstring(text: String) -> PackedByteArray:
	var body := text.to_ascii_buffer()
	var bytes := PackedByteArray([body.size()])
	bytes += body
	return bytes

func _data_bin(variant: String) -> PackedByteArray:
	var bytes := PackedByteArray()
	var groups := [
		{"titles": ["name"], "collections": ["Shapes", "Materials"], "kind": "doubles", "reserve": false},
		{"titles": ["name"], "collections": ["Magic"], "kind": "params", "reserve": false},
		{"titles": ["name"], "collections": ["Armors", "Shields", "Weapons"], "kind": "items", "reserve": true},
		{"titles": ["name"], "collections": ["MagicItems"], "kind": "magic_items", "reserve": true},
		{"titles": ["name", "serverID", "healthMax", "manaMax", "damageMin", "damageMax", "armor"], "collections": ["Units"], "kind": "units", "reserve": true},
		{"titles": ["name"], "collections": ["Humans"], "kind": "humans", "reserve": true},
		{"titles": ["name"], "collections": ["Buildings"], "kind": "params", "reserve": true},
		{"titles": ["name"], "collections": ["Spells"], "kind": "spells", "reserve": true},
	]
	for group in groups:
		var title_count := PackedByteArray()
		title_count.resize(2)
		title_count.encode_u16(0, group.titles.size())
		bytes += title_count
		for title in group.titles:
			bytes += _cstring(str(title))
		for collection_name in group.collections:
			var has_entry: bool = str(collection_name) == "Units" or (variant == "rom1" and str(collection_name) == "Armors")
			var stored := (2 if has_entry else 1) if bool(group.reserve) else 0
			var count := PackedByteArray()
			count.resize(4)
			count.encode_u32(0, stored)
			bytes += count
			if not has_entry:
				continue
			if str(collection_name) == "Units":
				bytes += _cstring("Exact Goblin")
				var params := [600, 77, 33, 10, 14, 4]
				var param_count := PackedByteArray()
				param_count.resize(2)
				param_count.encode_u16(0, params.size())
				bytes += param_count
				for value in params:
					var chunk := PackedByteArray()
					chunk.resize(4)
					chunk.encode_s32(0, int(value))
					bytes += chunk
				bytes += _cstring("a")
				bytes += _cstring("b")
			else: # rom1 armor entry: raw10 + string array
				bytes += _cstring("Leather")
				var param_count := PackedByteArray()
				param_count.resize(2)
				param_count.encode_u16(0, 0)
				bytes += param_count
				var raw := PackedByteArray()
				raw.resize(10)
				bytes += raw
				var string_count := PackedByteArray()
				string_count.resize(2)
				string_count.encode_u16(0, 1)
				bytes += string_count
				bytes += _cstring("x")
	return bytes

func test_data_bin_variants_and_unit_stats() -> void:
	var rom2: Dictionary = RomFormatsScript.parse_data_bin(_data_bin("rom2"))
	assert_true(bool(rom2.get("ok", false)), "rom2 data.bin: %s" % str(rom2.get("error", "")))
	assert_eq(str(rom2.variant), "rom2")
	assert_true(rom2.units_by_server_id.has(600))
	assert_eq(int(rom2.units_by_server_id[600].health_max), 77)
	assert_eq(int(rom2.units_by_server_id[600].damage_max), 14)
	var rom1: Dictionary = RomFormatsScript.parse_data_bin(_data_bin("rom1"))
	assert_true(bool(rom1.get("ok", false)), "rom1 data.bin: %s" % str(rom1.get("error", "")))
	assert_eq(str(rom1.variant), "rom1")
	assert_true(rom1.units_by_server_id.has(600))
	var junk := _data_bin("rom2")
	junk.append(0)
	assert_false(bool(RomFormatsScript.parse_data_bin(junk).get("ok", false)), "trailing byte fails closed")

func _remove_user_dir(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for file_name in dir.get_files():
		dir.remove(file_name)
	for subdir in dir.get_directories():
		_remove_user_dir(path.path_join(subdir))
	DirAccess.remove_absolute(path)

func test_extract_local_imports_user_only() -> void:
	assert_false(bool(RomFormatsScript.extract_local_imports("res://content", "user://sprites").get("ok", false)))
	var input_dir := "user://test_import_in"
	var output_dir := "user://test_import_out"
	_remove_user_dir(input_dir)
	_remove_user_dir(output_dir)
	DirAccess.make_dir_recursive_absolute(input_dir)
	var sheet_file := FileAccess.open(input_dir.path_join("goblin.256"), FileAccess.WRITE)
	sheet_file.store_buffer(_sheet_256())
	sheet_file.close()
	var data_file := FileAccess.open(input_dir.path_join("data.bin"), FileAccess.WRITE)
	data_file.store_buffer(_data_bin("rom2"))
	data_file.close()
	var result: Dictionary = RomFormatsScript.extract_local_imports(input_dir, output_dir)
	assert_true(bool(result.get("ok", false)))
	assert_true("goblin" in result.extracted_slots)
	assert_true(FileAccess.file_exists(output_dir.path_join("goblin.png")))
	assert_true(result.data_bin_units.has(600))
	_remove_user_dir(input_dir)
	_remove_user_dir(output_dir)

func _scripted_state(actions: Array) -> Variant:
	var loaded: Dictionary = MissionLoaderScript.load_fixture("res://content/fixtures/mission_01.json")
	var data: Dictionary = loaded.data.duplicate(true)
	var nodes: Array = []
	var action_ids: Array = []
	for i in range(actions.size()):
		var spec: Dictionary = actions[i]
		nodes.append({"label": str(spec.get("label", "a")), "opcode": int(spec.opcode),
			"id": i + 1, "values": spec.get("values", []), "types": spec.get("types", []), "names": []})
		action_ids.append(i + 1)
	data["imported_script"] = {
		"checks": [{"label": "one", "opcode": 65538, "id": 101, "values": [1], "types": [0], "names": []}],
		"actions": nodes,
		"triggers": [{"name": "t", "pairs": [{"left": 101, "right": 101, "code": 0}],
			"actions": action_ids, "once": true}],
		"self_owner": 1,
	}
	var state = MissionStateScript.new()
	assert_eq(state.configure(data), [])
	return state

func test_script_group_orders_casts_and_traps() -> void:
	# Group order (6): move selector sends group 7 to a cell; reset (39)
	# clears it. Cast at cell (21) and at unit (24) damage by power.
	# Trap (25) springs on the unit standing in the cell.
	var probe = _scripted_state([])
	var hero = probe.units_by_id[probe.party_ids[0]]
	var enemy: Variant = null
	for unit in probe.all_units_sorted():
		if unit.kind == "enemy":
			enemy = unit
			break
	assert_not_null(enemy)
	var hero_cell: Vector2i = hero.cell
	var enemy_cell: Vector2i = enemy.cell
	var state = _scripted_state([
		{"opcode": 6, "values": [2, 7, 10, 10], "types": [0, 2, 5, 6]},
		{"opcode": 21, "values": [0, 0, hero_cell.x, hero_cell.y, 5, 100], "types": [5, 6, 5, 6, 0, 0]},
		{"opcode": 24, "values": [0, 0, 501, 5, 20], "types": [5, 6, 4, 0, 0]},
		{"opcode": 25, "values": [5, 20, enemy_cell.x, enemy_cell.y], "types": [0, 0, 5, 6]},
	])
	var hero2 = state.units_by_id[state.party_ids[0]]
	var enemy2 = state.units_by_id[enemy.id]
	enemy2.script_group = 7
	enemy2.script_id = 501
	var hero_hp: int = hero2.hp
	var enemy_hp: int = enemy2.hp
	var events: Array = state.script_machine.run_pass()
	var types: Array[String] = []
	for event in events:
		types.append(str(event.get("type", "")))
	assert_true("script_group_order" in types)
	assert_eq(enemy2.script_order, "move")
	assert_eq(enemy2.script_order_cell, Vector2i(10, 10))
	assert_true("script_cast" in types)
	assert_lt(hero2.hp, hero_hp, "cast at cell splashes the hero")
	assert_lt(enemy2.hp, enemy_hp, "cast at unit hits the named unit")
	assert_true("script_trap_set" in types)
	var enemy_hp_after_cast: int = enemy2.hp
	var trap_events: Array = state.script_machine.advance_traps()
	assert_false(trap_events.is_empty(), "trap springs on the standing unit")
	assert_lt(enemy2.hp, enemy_hp_after_cast, "trap damages its entrant")
	# Trap + order survive a save round-trip.
	var saved: Dictionary = state.to_save_dictionary()
	var restored = _scripted_state([])
	assert_eq(restored.restore_save_dictionary(saved), [])
	assert_true(restored.script_machine.cell_traps.has(enemy_cell), "trap restored")
	assert_eq(restored.units_by_id[enemy.id].script_order, "move", "order restored")
	# Reset group (39) clears forced activity (alerted), orders stay.
	var reset_state = _scripted_state([
		{"opcode": 6, "values": [3, 7], "types": [0, 2]},
		{"opcode": 39, "values": [7], "types": [2]},
	])
	var enemy3 = reset_state.units_by_id[enemy.id]
	enemy3.script_group = 7
	reset_state.script_machine.run_pass()
	assert_eq(enemy3.script_order, "hold", "group reset keeps the order")
	assert_false(enemy3.alerted, "group reset clears alerted")
	# Teleport pad (cell-event kind 23 in ROM2) moves the entrant to
	# the target cell (p6,p7); source is (p4,p5).
	var teleport_state = _scripted_state([
		{"opcode": 25, "values": [23, 0, enemy_cell.x, enemy_cell.y, 1, 1, 12, 12], "types": [0, 0, 5, 6, 5, 6, 5, 6]},
	])
	var enemy4 = teleport_state.units_by_id[enemy.id]
	teleport_state.script_machine.run_pass()
	teleport_state.script_machine.advance_traps()
	assert_ne(enemy4.cell, enemy_cell, "teleport trap relocates the entrant")

func test_owner_grade_palettes_and_silhouettes() -> void:
	# Owner band: index 4 is in the band, index 1 is not.
	var base: Array = []
	var owner: Array = []
	for i in range(256):
		base.append(Color8(10, 10, 10))
		owner.append(Color8(200, 30, 30))
	var indices := PackedByteArray([4, 1])
	var alpha := PackedByteArray([255, 255])
	var rgba := RomFormatsScript.recolor_indexed(indices, alpha, base, owner)
	assert_eq(rgba[0], 200, "band index takes owner colour")
	assert_eq(rgba[4], 10, "non-band index keeps base colour")
	assert_eq(RomFormatsScript.grade_palette_file(1), "palette.pal")
	assert_eq(RomFormatsScript.grade_palette_file(3), "palette3.pal")
	# Tint fallback moves saturated pixels, leaves greys.
	var tinted := RomFormatsScript.tint_owner_rgba(PackedByteArray([200, 40, 40, 255, 100, 100, 100, 255]), 0)
	assert_ne(tinted[0], 200)
	assert_eq(tinted[4], 100, "grey untouched by owner tint")
	# Shadow shears: top row shifted further than the feet row.
	var mask := PackedByteArray()
	mask.resize(4 * 4)
	for i in range(16):
		mask[i] = 255
	var shadow := RomFormatsScript.shadow_rgba_sheared(mask, 4, 4)
	var out_width := shadow.size() / (4 * 4)
	assert_gt(out_width, 4, "shear widens the shadow")
	assert_eq(shadow[3], 0, "top row sheared away from the feet column")
	assert_gt(shadow[5 * 4 + 3], 0, "top row shadow shifted right")
	# Contour ring around a single pixel.
	var single := PackedByteArray()
	single.resize(9)
	single[4] = 255
	var contour := RomFormatsScript.contour_rgba(single, 3, 3, Color8(250, 204, 21))
	assert_eq(contour[3], 242, "ring pixel opaque")
	assert_eq(contour[4 * 4 + 3], 0, "centre stays clear")

func test_mission_event_texts_cp1251() -> void:
	# "#event19 \r\n<part=1>\r\n" + cp1251 "Привет" + "#failure1\r\nБеда"
	var bytes := "#event19 \r\n<part=1>\r\n".to_ascii_buffer()
	bytes += PackedByteArray([0xCF, 0xF0, 0xE8, 0xE2, 0xE5, 0xF2])
	bytes += "\r\n#failure1\r\n".to_ascii_buffer()
	bytes += PackedByteArray([0xC1, 0xE5, 0xE4, 0xE0])
	var parsed := RomFormatsScript.parse_mission_text(bytes, "mission10.txt")
	assert_eq(int(parsed.mission), 10)
	assert_eq(str(parsed.events[19]), "Привет")
	assert_eq(str(parsed.failures[1]), "Беда")
	assert_eq(RomFormatsScript.lookup_event_text([parsed], 10, 19), "Привет")
	assert_eq(RomFormatsScript.lookup_event_text([parsed], -1, 19), "Привет")
	var standalone := RomFormatsScript.parse_mission_text("Solo text".to_ascii_buffer(), "event7.txt")
	assert_eq(str(standalone.events[7]), "Solo text")

func test_music_zones_type12() -> void:
	var payload := PackedByteArray()
	payload.resize(28 * 3)
	# head: themes [2,-1,-1,-1]
	payload.encode_s32(12, 2)
	payload.encode_s32(16, -1)
	payload.encode_s32(20, -1)
	payload.encode_s32(24, -1)
	# zone 1 at (10,10) r5 themes [3,-1,-1,-1]
	payload.encode_s32(28, 10)
	payload.encode_s32(32, 10)
	payload.encode_s32(36, 5)
	payload.encode_s32(40, 3)
	payload.encode_s32(44, -1)
	payload.encode_s32(48, -1)
	payload.encode_s32(52, -1)
	# zone 2 at (12,10) r5 themes [4,-1,-1,-1] (nearer to 12,10)
	payload.encode_s32(56, 12)
	payload.encode_s32(60, 10)
	payload.encode_s32(64, 5)
	payload.encode_s32(68, 4)
	payload.encode_s32(72, -1)
	payload.encode_s32(76, -1)
	payload.encode_s32(80, -1)
	var parsed := AlmImporterScript.parse_music_zones(payload, {"offset": 0, "size": payload.size()}, 2)
	assert_eq(parsed.zones.size(), 2)
	assert_eq(int(parsed.head.themes[0]), 2)
	var AudioDirectorScript := load("res://presentation/audio_director.gd")
	var near: Dictionary = AudioDirectorScript.select_music_zone(parsed.head, parsed.zones, Vector2(12, 10))
	assert_eq(int(near.themes[0]), 4, "nearest containing area wins")
	var far: Dictionary = AudioDirectorScript.select_music_zone(parsed.head, parsed.zones, Vector2(60, 60))
	assert_eq(int(far.themes[0]), 2, "head is the default outside areas")
	assert_eq(AudioDirectorScript.pick_music_theme(near), 4)
	var bad := AlmImporterScript.parse_music_zones(PackedByteArray([1, 2, 3]), {"offset": 0, "size": 3}, -1)
	assert_true(bad.zones.is_empty(), "short record fails closed")

func test_extract_palettes_texts_and_sidecar() -> void:
	var input_dir := "user://test_import2_in"
	var output_dir := "user://test_import2_out"
	_remove_user_dir(input_dir)
	_remove_user_dir(output_dir)
	DirAccess.make_dir_recursive_absolute(input_dir)
	var sheet_file := FileAccess.open(input_dir.path_join("goblin.256"), FileAccess.WRITE)
	sheet_file.store_buffer(_sheet_256())
	sheet_file.close()
	var human := PackedByteArray()
	human.resize(16384)
	human[2] = 11
	var human_file := FileAccess.open(input_dir.path_join("human.pal"), FileAccess.WRITE)
	human_file.store_buffer(human)
	human_file.close()
	var grade := PackedByteArray()
	grade.resize(1024)
	var grade_file := FileAccess.open(input_dir.path_join("palette2.pal"), FileAccess.WRITE)
	grade_file.store_buffer(grade)
	grade_file.close()
	var text_file := FileAccess.open(input_dir.path_join("mission10.txt"), FileAccess.WRITE)
	text_file.store_buffer("#event3 \r\nHello traveller".to_ascii_buffer())
	text_file.close()
	var result: Dictionary = RomFormatsScript.extract_local_imports(input_dir, output_dir)
	assert_true(bool(result.get("ok", false)))
	assert_eq(int(result.owner_palettes), 16)
	assert_eq(int(result.grade_palettes), 1)
	assert_eq(int(result.event_texts), 1)
	assert_true(FileAccess.file_exists(output_dir.path_join("palettes.json")))
	assert_true(FileAccess.file_exists(output_dir.path_join("goblin.indices.json")), "indexed sidecar written")
	assert_eq(RomFormatsScript.lookup_event_text(result.mission_texts, 10, 3), "Hello traveller")
	_remove_user_dir(input_dir)
	_remove_user_dir(output_dir)

func test_script_scenario_vars_objectives_and_timers() -> void:
	var probe = _scripted_state([])
	var enemy: Variant = null
	for unit in probe.all_units_sorted():
		if unit.kind == "enemy":
			enemy = unit
			break
	var enemy_cell: Vector2i = enemy.cell
	var state = _scripted_state([
		{"opcode": 35, "values": [70, 42], "types": [1, 1]},
		{"opcode": 36, "values": [0, 1], "types": [1, 1]},
		{"opcode": 36, "values": [0, 2], "types": [1, 1]},
		{"opcode": 7, "values": [1], "types": [1]},
		{"opcode": 25, "values": [5, 20, enemy_cell.x, enemy_cell.y], "types": [0, 0, 5, 6]},
		{"opcode": 29, "values": [enemy_cell.x, enemy_cell.y, 5, 2], "types": [5, 6, 1, 1]},
	])
	var events: Array = state.script_machine.run_pass()
	assert_eq(int(state.script_machine.scenario_vars.get(70, 0)), 42, "SetVar writes the bank")
	assert_eq(int(state.script_machine.scenario_vars.get(752, 0)), 3, "objective mode 2 after mode 1")
	assert_eq(state.script_machine.formation_mode, 1, "formation byte set")
	var notified := false
	for event in events:
		if str(event.get("type", "")) == "script_objective" and int(event.get("notify", 0)) == 253:
			notified = true
	assert_true(notified, "objective mode 2 notifies 253")
	# Trap remaining time (29): two passes then gone.
	state.script_machine.advance_traps()
	assert_true(state.script_machine.cell_traps.has(enemy_cell), "trap still timed")
	state.script_machine.advance_traps()
	assert_false(state.script_machine.cell_traps.has(enemy_cell), "trap expired by action 29")
	# Save round-trip keeps scenario vars and formation.
	var saved: Dictionary = state.to_save_dictionary()
	var restored = _scripted_state([])
	assert_eq(restored.restore_save_dictionary(saved), [])
	assert_eq(int(restored.script_machine.scenario_vars.get(70, 0)), 42)
	assert_eq(restored.script_machine.formation_mode, 1)
	# Out-of-bank SetVar fails closed as unsupported.
	var bad = _scripted_state([{"opcode": 35, "values": [5000, 1], "types": [1, 1]}])
	bad.script_machine.run_pass()
	assert_true("action:35:5000" in bad.script_machine.unsupported)

func test_script_checks_scenario_and_effects() -> void:
	var loaded: Dictionary = MissionLoaderScript.load_fixture("res://content/fixtures/mission_01.json")
	var data: Dictionary = loaded.data.duplicate(true)
	var probe = _scripted_state([])
	var enemy: Variant = null
	for unit in probe.all_units_sorted():
		if unit.kind == "enemy":
			enemy = unit
			break
	var enemy_cell: Vector2i = enemy.cell
	# Checks: 23 GetVar(70), 24 GetVar(752+0), 22 cell exists,
	# 25 trap layer, 26 effect bit. Constant check 65538 = 42.
	data["imported_script"] = {
		"checks": [
			{"label": "c0", "opcode": 23, "id": 101, "values": [70], "types": [1], "names": []},
			{"label": "c1", "opcode": 24, "id": 102, "values": [0], "types": [1], "names": []},
			{"label": "c2", "opcode": 22, "id": 103, "values": [enemy_cell.x, enemy_cell.y], "types": [5, 6], "names": []},
			{"label": "c3", "opcode": 25, "id": 104, "values": [enemy_cell.x, enemy_cell.y, 0], "types": [5, 6, 1], "names": []},
			{"label": "c4", "opcode": 65538, "id": 105, "values": [42], "types": [0], "names": []},
		],
		"actions": [
			{"label": "a0", "opcode": 35, "id": 201, "values": [70, 42], "types": [1, 1], "names": []},
			{"label": "a1", "opcode": 36, "id": 202, "values": [0, 4], "types": [1, 1], "names": []},
			{"label": "a2", "opcode": 25, "id": 203, "values": [5, 20, enemy_cell.x, enemy_cell.y], "types": [0, 0, 5, 6], "names": []},
		],
		"triggers": [{"name": "t", "pairs": [{"left": 105, "right": 105, "code": 0}],
			"actions": [201, 202, 203], "once": true}],
		"self_owner": 1,
	}
	var state = MissionStateScript.new()
	assert_eq(state.configure(data), [])
	state.script_machine.run_pass()
	state.script_machine.run_pass()
	var regs: Array = state.script_machine.registers
	assert_eq(int(regs[0]), 42, "check 23 reads scenario var")
	assert_eq(int(regs[1]), 5, "check 24 reads objective slot after mode 4")
	assert_eq(int(regs[2]), 1, "check 22 cell exists")
	assert_eq(int(regs[3]), 1, "check 25 trap layer present")
