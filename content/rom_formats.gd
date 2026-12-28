class_name RomFormats
extends RefCounted

## Readers for the player's own original-format files: `.res` archives,
## binary `.reg` registries, `.256`/`.16a`/`.16` sprite sheets, `.pal`
## palettes and `data.bin` definition tables.
##
## Format facts follow againrom/againrom-knowledge (CC BY 4.0;
## formats/res, reg, spr256, spr16a, pal, rom2-databin), cross-checked
## with rageofmages/tools (MIT) and madwareru/orom-file-formats (MIT),
## via the web project's parsers. These readers only ever open files
## the player placed under user:// on their own machine; extracted
## sprites are written back under user://sprites and original payloads
## are never committed or uploaded. NOT yet verified against Pavel's
## real archives — synthetic buffers only.

const SpriteSlotsScript := preload("res://presentation/sprite_slots.gd")
const YA1_MAGIC := 0x31415926
const NODE_SIZE := 32
const HEADER_SIZE := 24

static func classify(filename: String) -> String:
	var lower := filename.to_lower()
	if lower.ends_with(".alm"):
		return "alm_map"
	if lower.ends_with(".res"):
		return "res_archive"
	if lower.ends_with(".reg"):
		return "reg_registry"
	if lower.ends_with(".pal"):
		return "palette_pal"
	if lower.ends_with(".256"):
		return "sprite_256"
	if lower.ends_with(".16a"):
		return "sprite_16a"
	if lower.ends_with(".16"):
		return "sprite_16"
	if lower.ends_with("data.bin"):
		return "data_bin"
	if lower.ends_with(".txt"):
		return "mission_text"
	return "unknown"

static func inspect_bytes(filename: String, bytes: PackedByteArray) -> Dictionary:
	var kind := classify(filename)
	if kind == "unknown":
		return {"ok": false, "kind": kind, "error": "unknown_format"}
	if bytes.is_empty():
		return {"ok": false, "kind": kind, "error": "empty_file"}
	var parsed: Dictionary
	match kind:
		"res_archive":
			parsed = parse_res_archive(bytes)
		"reg_registry":
			parsed = parse_reg(bytes)
		"palette_pal":
			parsed = parse_pal(bytes)
		"sprite_256":
			# Legacy guard: a bare 768-byte palette also travelled as .256.
			if bytes.size() == 768:
				return {"ok": true, "kind": "palette_256", "size": bytes.size()}
			parsed = decode_sprite_256(bytes)
		"sprite_16a":
			parsed = decode_sprite_16a(bytes)
		"sprite_16":
			parsed = decode_sprite_16(bytes)
		"data_bin":
			parsed = parse_data_bin(bytes)
		_:
			return {"ok": true, "kind": kind, "size": bytes.size()}
	if not bool(parsed.get("ok", false)):
		return {"ok": false, "kind": kind, "error": str(parsed.get("error", "parse_failed")), "size": bytes.size()}
	return {"ok": true, "kind": kind, "size": bytes.size(), "summary": parsed.get("summary", {})}

## Legacy helper: first 768 bytes as RGB triples.
static func decode_palette_256(bytes: PackedByteArray) -> Array[Color]:
	var colors: Array[Color] = []
	if bytes.size() < 768:
		return colors
	for i in range(256):
		colors.append(Color8(bytes[i * 3], bytes[i * 3 + 1], bytes[i * 3 + 2]))
	return colors

static func _u32(bytes: PackedByteArray, off: int) -> int:
	return bytes.decode_u32(off) if off >= 0 and off + 4 <= bytes.size() else 0

static func _i32(bytes: PackedByteArray, off: int) -> int:
	return bytes.decode_s32(off) if off >= 0 and off + 4 <= bytes.size() else 0

static func _read_name16(bytes: PackedByteArray, offset: int) -> String:
	var result := ""
	for i in range(16):
		if offset + i >= bytes.size():
			break
		var b := bytes[offset + i]
		if b == 0:
			break
		result += char(b)
	return result

static func _read_cp1251_bytes(slice: PackedByteArray) -> String:
	var result := ""
	for b in slice:
		if b == 0:
			break
		if b < 128:
			result += char(b)
		elif b == 0xA8:
			result += "Ё"
		elif b == 0xB8:
			result += "ё"
		elif b >= 0xC0:
			result += char(0x0410 + b - 0xC0)
		elif b >= 0x80:
			result += char(b)
	return result

# ── .res container ──────────────────────────────────────────────────────
# [24B header][payload][nodeCount x 32B nodes]. Header: magic, root
# first-child, root child count, root kind, node-table offset, count.
# Node: reserved, offset (payload | first child), size (length | child
# count), kind bitfield (bit0 directory), char[16] name. No compression.

static func parse_res_archive(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() < HEADER_SIZE:
		return {"ok": false, "error": "res_too_small"}
	if _u32(bytes, 0) != YA1_MAGIC:
		return {"ok": false, "error": "res_bad_magic"}
	var root_first := _u32(bytes, 4)
	var root_count := _u32(bytes, 8)
	var reg_offset := _u32(bytes, 16)
	var node_count := _u32(bytes, 20)
	if reg_offset < HEADER_SIZE or reg_offset > bytes.size():
		return {"ok": false, "error": "res_node_table_out_of_file"}
	if reg_offset + node_count * NODE_SIZE > bytes.size():
		return {"ok": false, "error": "res_node_table_truncated"}
	var entries: Array[Dictionary] = []
	var diagnostics: Array[String] = []
	var visited: Dictionary = {}
	var walk := func(first: int, count: int, prefix: String, depth: int, self_ref: Callable) -> void:
		if depth > 32:
			diagnostics.append("Directory nesting too deep: %s" % prefix)
			return
		for i in range(count):
			var index := first + i
			if index >= node_count:
				diagnostics.append("Node #%d outside table (%d nodes)" % [index, node_count])
				continue
			if visited.has(index):
				diagnostics.append("Cycle in .res tree at node #%d" % index)
				continue
			visited[index] = true
			var base := reg_offset + index * NODE_SIZE
			var node_offset := _u32(bytes, base + 4)
			var node_size := _u32(bytes, base + 8)
			var node_kind := _u32(bytes, base + 12)
			var node_name := _read_name16(bytes, base + 16)
			var path := node_name if prefix.is_empty() else prefix + "/" + node_name
			if (node_kind & 1) != 0:
				if node_offset + node_size > node_count:
					diagnostics.append("Directory '%s' references past the node table" % path)
					continue
				self_ref.call(node_offset, node_size, path, depth + 1, self_ref)
			else:
				if node_size > 0 and node_offset + node_size > reg_offset:
					diagnostics.append("File '%s' exceeds the payload area" % path)
					continue
				entries.append({"path": path, "name": node_name, "offset": node_offset, "size": node_size, "kind": node_kind})
	if node_count > 0:
		walk.call(root_first, root_count, "", 0, walk)
	return {"ok": true, "entries": entries, "node_count": node_count, "diagnostics": diagnostics, "summary": {"entries": entries.size()}}

static func extract_res_entry(bytes: PackedByteArray, entry: Dictionary) -> PackedByteArray:
	var offset := int(entry.get("offset", 0))
	var size := int(entry.get("size", 0))
	if offset < 0 or size < 0 or offset + size > bytes.size():
		return PackedByteArray()
	return bytes.slice(offset, offset + size)

# ── Palettes ────────────────────────────────────────────────────────────
# Entries [B,G,R,reserved]: 1024B table, BMP-shaped .pal (table at
# 0x36), 16 owner tables (16384B), or legacy 768B RGB (maybe 6-bit).

static func _palette_from_bgr0(bytes: PackedByteArray, offset: int) -> Array[Color]:
	var palette: Array[Color] = []
	for i in range(256):
		var o := offset + i * 4
		if o + 2 >= bytes.size():
			palette.append(Color.BLACK)
		else:
			palette.append(Color8(bytes[o + 2], bytes[o + 1], bytes[o]))
	return palette

static func parse_pal(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() >= 0x36 + 1024 and bytes[0] == 0x42 and bytes[1] == 0x4d:
		return {"ok": true, "palette": _palette_from_bgr0(bytes, 0x36), "tables": 1}
	if bytes.size() == 16384:
		var tables: Array = []
		for i in range(16):
			tables.append(_palette_from_bgr0(bytes, i * 1024))
		return {"ok": true, "palette": tables[0], "tables": 16, "palettes": tables}
	if bytes.size() >= 1024:
		return {"ok": true, "palette": _palette_from_bgr0(bytes, 0), "tables": 1}
	if bytes.size() >= 768:
		var max_value := 0
		for i in range(768):
			max_value = maxi(max_value, bytes[i])
		var scale := 255.0 / 63.0 if max_value <= 63 else 1.0
		var palette: Array[Color] = []
		for i in range(256):
			palette.append(Color8(
				int(round(float(bytes[i * 3]) * scale)),
				int(round(float(bytes[i * 3 + 1]) * scale)),
				int(round(float(bytes[i * 3 + 2]) * scale))))
		return {"ok": true, "palette": palette, "tables": 1}
	return {"ok": false, "error": "pal_too_small"}

# ── Sprite sheets (.256 / .16a / .16) ───────────────────────────────────
# [1024B palette iff trailer bit31] frames... u32 trailer (frame count
# in low 31 bits). Frame: u32 width/height/dataSize + RLE data.
# Index 0 is not a transparency key; only skip ops are transparent.

static func _sheet_envelope(bytes: PackedByteArray, palette_flag: bool, label: String) -> Dictionary:
	if bytes.size() < 4:
		return {"ok": false, "error": label + "_too_small"}
	var trailer := _u32(bytes, bytes.size() - 4)
	var has_palette := palette_flag and (trailer & 0x80000000) != 0
	var frame_count := (trailer & 0x7fffffff) if palette_flag else trailer
	if frame_count == 0 or frame_count > 4096:
		return {"ok": false, "error": label + "_bad_frame_count", "frame_count": frame_count}
	var cursor := 0
	var palette: Array[Color] = []
	if has_palette:
		if bytes.size() < 1028:
			return {"ok": false, "error": label + "_palette_truncated"}
		palette = _palette_from_bgr0(bytes, 0)
		cursor = 1024
	var raw_frames: Array[Dictionary] = []
	var limit := bytes.size() - 4
	for f in range(frame_count):
		if cursor + 12 > limit:
			return {"ok": false, "error": label + "_frame_header_truncated", "frame": f}
		var width := _u32(bytes, cursor)
		var height := _u32(bytes, cursor + 4)
		var data_size := _u32(bytes, cursor + 8)
		if width == 0 or height == 0 or width > 4096 or height > 4096:
			return {"ok": false, "error": label + "_bad_frame_size", "frame": f}
		if cursor + 12 + data_size > limit:
			return {"ok": false, "error": label + "_frame_data_truncated", "frame": f}
		raw_frames.append({"width": width, "height": height, "data_start": cursor + 12, "data_size": data_size})
		cursor += 12 + data_size
	return {"ok": true, "raw_frames": raw_frames, "palette": palette, "has_palette": has_palette, "residual_bytes": maxi(0, limit - cursor)}

static func _frame_image(width: int, height: int, rgba: PackedByteArray) -> Image:
	return Image.create_from_data(width, height, false, Image.FORMAT_RGBA8, rgba)

static func decode_sprite_256(bytes: PackedByteArray, external_palette: Array = []) -> Dictionary:
	var envelope := _sheet_envelope(bytes, true, "sprite256")
	if not bool(envelope.get("ok", false)):
		return envelope
	var palette: Array = envelope.palette if not envelope.palette.is_empty() else external_palette
	var frames: Array[Dictionary] = []
	for fi in range(envelope.raw_frames.size()):
		var frame: Dictionary = envelope.raw_frames[fi]
		var width := int(frame.width)
		var height := int(frame.height)
		var rgba := PackedByteArray()
		rgba.resize(width * height * 4)
		var indices := PackedByteArray()
		indices.resize(width * height)
		var x := 0
		var y := 0
		var i := int(frame.data_start)
		var end := i + int(frame.data_size)
		while i < end:
			if y >= height:
				return {"ok": false, "error": "sprite256_overflow", "frame": fi}
			var c := bytes[i]
			i += 1
			var n := c & 0x3f
			var op := c & 0xc0
			if op == 0:
				if x + n > width or i + n > end:
					return {"ok": false, "error": "sprite256_literal_overflow", "frame": fi}
				for k in range(n):
					var index := bytes[i + k]
					var color: Color = palette[index] if index < palette.size() else Color8(index, index, index)
					var o := (y * width + x + k) * 4
					rgba[o] = color.r8
					rgba[o + 1] = color.g8
					rgba[o + 2] = color.b8
					rgba[o + 3] = 255
					indices[y * width + x + k] = index
				i += n
				x += n
			elif op == 0x40:
				y += n
				x = 0
				if y > height:
					return {"ok": false, "error": "sprite256_blank_overflow", "frame": fi}
			else:
				if x + n > width:
					return {"ok": false, "error": "sprite256_skip_overflow", "frame": fi}
				x += n
			if x == width:
				x = 0
				y += 1
		if not (y == height and x == 0):
			return {"ok": false, "error": "sprite256_truncated_frame", "frame": fi}
		frames.append({"width": width, "height": height, "rgba": rgba, "indices": indices, "image": _frame_image(width, height, rgba)})
	return {"ok": true, "frames": frames, "frame_count": frames.size(), "palette": palette, "has_palette": bool(envelope.has_palette), "residual_bytes": int(envelope.residual_bytes), "summary": {"frames": frames.size()}}

static func decode_sprite_16a(bytes: PackedByteArray, external_palette: Array = []) -> Dictionary:
	var envelope := _sheet_envelope(bytes, true, "sprite16a")
	if not bool(envelope.get("ok", false)):
		return envelope
	var palette: Array = envelope.palette if not envelope.palette.is_empty() else external_palette
	var frames: Array[Dictionary] = []
	for fi in range(envelope.raw_frames.size()):
		var frame: Dictionary = envelope.raw_frames[fi]
		var width := int(frame.width)
		var height := int(frame.height)
		if int(frame.data_size) % 2 != 0:
			return {"ok": false, "error": "sprite16a_odd_data", "frame": fi}
		var rgba := PackedByteArray()
		rgba.resize(width * height * 4)
		var indices := PackedByteArray()
		indices.resize(width * height)
		var x := 0
		var y := 0
		var i := int(frame.data_start)
		var end := i + int(frame.data_size)
		while i < end:
			if y >= height or i + 2 > end:
				return {"ok": false, "error": "sprite16a_overflow", "frame": fi}
			var cw := bytes.decode_u16(i)
			i += 2
			var n := cw & 0x3fff
			var op := cw >> 14
			if op == 0:
				if x + n > width or i + n * 2 > end:
					return {"ok": false, "error": "sprite16a_literal_overflow", "frame": fi}
				for k in range(n):
					var word := bytes.decode_u16(i + k * 2)
					var index := (word >> 1) & 0xff
					var level := (word >> 9) & 0x0f
					var color: Color = palette[index] if index < palette.size() else Color8(index, index, index)
					var o := (y * width + x + k) * 4
					rgba[o] = color.r8
					rgba[o + 1] = color.g8
					rgba[o + 2] = color.b8
					rgba[o + 3] = int(round(float(level + 1) / 16.0 * 255.0))
					indices[y * width + x + k] = index
				i += n * 2
				x += n
			elif op == 2:
				if x + n > width:
					return {"ok": false, "error": "sprite16a_skip_overflow", "frame": fi}
				x += n
			else:
				y += n
				x = 0
				if y > height:
					return {"ok": false, "error": "sprite16a_blank_overflow", "frame": fi}
			if x == width:
				x = 0
				y += 1
		if not (y == height and x == 0):
			return {"ok": false, "error": "sprite16a_truncated_frame", "frame": fi}
		frames.append({"width": width, "height": height, "rgba": rgba, "indices": indices, "image": _frame_image(width, height, rgba)})
	return {"ok": true, "frames": frames, "frame_count": frames.size(), "palette": palette, "has_palette": bool(envelope.has_palette), "residual_bytes": int(envelope.residual_bytes), "summary": {"frames": frames.size()}}

static func decode_sprite_16(bytes: PackedByteArray) -> Dictionary:
	var envelope := _sheet_envelope(bytes, false, "sprite16")
	if not bool(envelope.get("ok", false)):
		return envelope
	var frames: Array[Dictionary] = []
	for fi in range(envelope.raw_frames.size()):
		var frame: Dictionary = envelope.raw_frames[fi]
		var width := int(frame.width)
		var height := int(frame.height)
		var rgba := PackedByteArray()
		rgba.resize(width * height * 4)
		var x := 0
		var y := 0
		var i := int(frame.data_start)
		var end := i + int(frame.data_size)
		var failed := false
		while i < end and not failed:
			var c := bytes[i]
			i += 1
			var n := c & 0x3f
			var op := c & 0xc0
			if op == 0:
				if i + n > end:
					return {"ok": false, "error": "sprite16_literal_truncated", "frame": fi}
				for k in range(n):
					var b := bytes[i + k]
					var intensities := [b & 0x0f, (b >> 4) & 0x0f]
					for pi in range(2):
						if pi == 1 and intensities[1] == 0 and k == n - 1:
							break
						if y >= height or x >= width:
							failed = true
							break
						var o := (y * width + x) * 4
						rgba[o] = 255
						rgba[o + 1] = 255
						rgba[o + 2] = 255
						rgba[o + 3] = int(round(float(intensities[pi]) / 15.0 * 255.0))
						x += 1
						if x == width:
							x = 0
							y += 1
					if failed:
						break
				i += n
			elif op == 0x40:
				y += n
				x = 0
				if y > height:
					return {"ok": false, "error": "sprite16_blank_overflow", "frame": fi}
			else:
				var remaining := n
				while remaining > 0:
					if y >= height:
						failed = true
						break
					var step := mini(remaining, width - x)
					x += step
					remaining -= step
					if x == width:
						x = 0
						y += 1
		if failed or not (y == height and x == 0):
			return {"ok": false, "error": "sprite16_truncated_frame", "frame": fi}
		frames.append({"width": width, "height": height, "rgba": rgba, "image": _frame_image(width, height, rgba)})
	return {"ok": true, "frames": frames, "frame_count": frames.size(), "residual_bytes": int(envelope.residual_bytes), "summary": {"frames": frames.size()}}

# ── .reg registry ───────────────────────────────────────────────────────
# Same &YA1 magic / 32B records; layout [24B header][R x 32B]
# [u32 poolLen][pool], exact size 0x1C + 32R + poolLen. kind bitfield:
# type = kind & 0x0E, bit0 = subkey.

static func parse_reg(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() < HEADER_SIZE + 4:
		return {"ok": false, "error": "reg_too_small"}
	if _u32(bytes, 0) != YA1_MAGIC:
		return {"ok": false, "error": "reg_bad_magic"}
	var root_first := _u32(bytes, 4)
	var root_count := _u32(bytes, 8)
	var record_count := _u32(bytes, 16)
	var pool_len_offset := HEADER_SIZE + record_count * NODE_SIZE
	if pool_len_offset + 4 > bytes.size():
		return {"ok": false, "error": "reg_records_truncated"}
	var pool_len := _u32(bytes, pool_len_offset)
	var pool_start := pool_len_offset + 4
	if 0x1c + record_count * NODE_SIZE + pool_len != bytes.size():
		return {"ok": false, "error": "reg_size_mismatch"}
	var diagnostics: Array[String] = []
	var visited: Dictionary = {}
	var pool_string := func(offset: int, size: int) -> Dictionary:
		if offset < 0 or size < 0 or offset + size > pool_len:
			return {"ok": false, "error": "reg_string_outside_pool"}
		return {"ok": true, "value": _read_cp1251_bytes(bytes.slice(pool_start + offset, pool_start + offset + size))}
	var read_record := func(index: int, depth: int, self_ref: Callable) -> Dictionary:
		if index >= record_count:
			return {"ok": false, "error": "reg_record_outside_table"}
		if visited.has(index):
			return {"ok": false, "error": "reg_cycle"}
		if depth > 32:
			return {"ok": false, "error": "reg_too_deep"}
		visited[index] = true
		var base := HEADER_SIZE + index * NODE_SIZE
		var value := _u32(bytes, base + 4)
		var size := _u32(bytes, base + 8)
		var kind := _u32(bytes, base + 12)
		var record_name := _read_name16(bytes, base + 16)
		var type_bits := kind & 0x0e
		var parsed: Dictionary
		if (kind & 1) != 0 or type_bits == 1:
			var children: Array[Dictionary] = []
			for child_index in range(size):
				var child: Dictionary = self_ref.call(value + child_index, depth + 1, self_ref)
				if not bool(child.get("ok", false)):
					return child
				children.append(child.record)
			parsed = {"type": "subkey", "children": children}
		elif type_bits == 0:
			var text: Dictionary = pool_string.call(value, size)
			if not bool(text.get("ok", false)):
				return text
			parsed = {"type": "string", "value": str(text.value)}
		elif type_bits == 2:
			parsed = {"type": "int", "value": _i32(bytes, base + 4)}
		elif type_bits == 4:
			parsed = {"type": "double", "value": bytes.decode_double(base + 4)}
		elif type_bits == 6:
			if value + size > pool_len or size % 4 != 0:
				return {"ok": false, "error": "reg_int_array_corrupt"}
			var arr: Array[int] = []
			for k in range(size / 4):
				arr.append(_i32(bytes, pool_start + value + k * 4))
			parsed = {"type": "int_array", "value": arr}
		elif type_bits == 8:
			if value + 4 > pool_len:
				return {"ok": false, "error": "reg_string_array_corrupt"}
			var count := _u32(bytes, pool_start + value)
			if count > 100000:
				return {"ok": false, "error": "reg_string_array_corrupt"}
			var arr: Array[String] = []
			var cursor := value + 4
			for k in range(count):
				if cursor >= pool_len:
					return {"ok": false, "error": "reg_string_array_corrupt"}
				var text: Dictionary = pool_string.call(cursor, pool_len - cursor)
				if not bool(text.get("ok", false)):
					return text
				arr.append(str(text.value))
				cursor += str(text.value).length() + 1
			parsed = {"type": "string_array", "value": arr}
		elif type_bits == 10:
			if value + size > pool_len or size % 8 != 0:
				return {"ok": false, "error": "reg_double_array_corrupt"}
			var arr: Array[float] = []
			for k in range(size / 8):
				arr.append(bytes.decode_double(pool_start + value + k * 8))
			parsed = {"type": "double_array", "value": arr}
		else:
			diagnostics.append("Unknown .reg record type for '%s' (kind=%d); kept as empty string" % [record_name, kind])
			parsed = {"type": "string", "value": ""}
		return {"ok": true, "record": {"name": record_name, "kind": kind, "value": parsed}}
	var records: Array[Dictionary] = []
	for i in range(root_count):
		var result: Dictionary = read_record.call(root_first + i, 0, read_record)
		if not bool(result.get("ok", false)):
			return result
		records.append(result.record)
	return {"ok": true, "records": records, "record_count": record_count, "diagnostics": diagnostics, "summary": {"records": record_count}}

static func reg_section(records: Array, section_name: String) -> Array:
	var wanted := section_name.substr(0, 15).to_lower()
	for record in records:
		if str(record.get("name", "")).to_lower() == wanted and str(record.value.get("type", "")) == "subkey":
			return record.value.children
	return []

static func reg_get(records: Array, record_name: String) -> Dictionary:
	var wanted := record_name.substr(0, 15).to_lower()
	for record in records:
		if str(record.get("name", "")).to_lower() == wanted:
			return record.value
	return {}

static func reg_int(records: Array, record_name: String, fallback: int) -> int:
	var value := reg_get(records, record_name)
	if value.is_empty():
		return fallback
	match str(value.get("type", "")):
		"int":
			return int(value.value)
		"int_array":
			return int(value.value[0]) if not value.value.is_empty() else fallback
		"double":
			return int(value.value)
	return fallback

static func reg_string(records: Array, record_name: String, fallback: String = "") -> String:
	var value := reg_get(records, record_name)
	return str(value.value) if str(value.get("type", "")) == "string" else fallback

static func _class_sections(records: Array, prefix: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var regex := RegEx.new()
	regex.compile("^%s(\\d+)$" % prefix)
	for record in records:
		var found := regex.search(str(record.get("name", "")))
		if found != null and str(record.value.get("type", "")) == "subkey":
			result.append({"index": int(found.get_string(1)), "children": record.value.children})
	return result

## Registry-described sprite sheets (units/objects/structures/
## projectiles .reg), per againrom-knowledge formats/reg/classes.
static func registry_sheet_refs(registry_path: String, reg: Dictionary) -> Array[Dictionary]:
	var base := registry_path.to_lower().replace("\\", "/").get_file()
	var records: Array = reg.get("records", [])
	var refs: Array[Dictionary] = []
	if base in ["units.reg", "objects.reg"]:
		var family := "units" if base == "units.reg" else "objects"
		var files: Dictionary = {}
		for record in reg_section(records, "Files"):
			var regex := RegEx.new()
			regex.compile("^File(\\d+)$")
			var found := regex.search(str(record.get("name", "")))
			if found != null and str(record.value.get("type", "")) == "string":
				files[int(found.get_string(1))] = str(record.value.value)
		for section in _class_sections(records, "Unit" if family == "units" else "Object"):
			var descriptor := str(files.get(reg_int(section.children, "File", -1), ""))
			if descriptor.is_empty():
				continue
			refs.append({
				"family": family,
				"class_id": reg_int(section.children, "ID", int(section.index) if family == "objects" else -1),
				"resource_path": ("%s/%s.256" % [family, descriptor.replace("\\", "/")]).to_lower(),
				"descriptor": descriptor,
				"base_frame": reg_int(section.children, "Index", 0) if family == "objects" else 0,
				"anchor_x": reg_int(section.children, "CenterX", -1),
				"anchor_y": reg_int(section.children, "CenterY", -1),
			})
	elif base == "structures.reg":
		for section in _class_sections(records, "Structure"):
			var file := reg_string(section.children, "File")
			if file.is_empty():
				continue
			refs.append({
				"family": "structures",
				"class_id": reg_int(section.children, "ID", int(section.index) + 1),
				"resource_path": ("structures/%s.256" % file.replace("\\", "/")).to_lower(),
				"descriptor": file.replace("\\", "/").get_file(),
				"base_frame": 0,
				"anchor_x": reg_int(section.children, "CenterX", -1),
				"anchor_y": reg_int(section.children, "CenterY", -1),
			})
	elif base == "projectiles.reg":
		for section in _class_sections(records, "Projectile"):
			var file := reg_string(section.children, "File")
			if file.is_empty():
				continue
			var ext := "16a" if reg_int(section.children, "A16", 0) != 0 else "256"
			refs.append({
				"family": "projectiles",
				"class_id": reg_int(section.children, "ID", int(section.index)),
				"resource_path": ("projectiles/%s.%s" % [file.replace("\\", "/"), ext]).to_lower(),
				"descriptor": file.replace("\\", "/").get_file(),
				"base_frame": 0,
				"anchor_x": reg_int(section.children, "Width", 64),
				"anchor_y": reg_int(section.children, "Height", 64),
			})
	return refs

# ── data.bin ────────────────────────────────────────────────────────────
# Eight groups A-H; CString = u8 length (0xff -> u16), title array u16
# count, parameter array u16 count + i32 values, collection u32 stored
# count, groups C-H reserve entry 0. ROM2 items: raw14 + dword array;
# ROM1: raw10 + string array. Exact end-of-file consumption decides
# the variant; anything else fails closed.

class _DataBinReader:
	extends RefCounted
	var bytes: PackedByteArray
	var pos: int = 0
	var error: String = ""
	func _init(source: PackedByteArray) -> void:
		bytes = source
	func _need(count: int) -> bool:
		if pos + count > bytes.size():
			error = "data_bin_truncated_at_%d" % pos
			return false
		return true
	func u8() -> int:
		if not _need(1):
			return 0
		var value := bytes[pos]
		pos += 1
		return value
	func u16() -> int:
		if not _need(2):
			return 0
		var value := bytes.decode_u16(pos)
		pos += 2
		return value
	func u32() -> int:
		if not _need(4):
			return 0
		var value := bytes.decode_u32(pos)
		pos += 4
		return value
	func i32() -> int:
		if not _need(4):
			return 0
		var value := bytes.decode_s32(pos)
		pos += 4
		return value
	func f64() -> float:
		if not _need(8):
			return 0.0
		var value := bytes.decode_double(pos)
		pos += 8
		return value
	func cstring() -> String:
		var length := u8()
		if length == 0xff:
			length = u16()
		if not _need(length):
			return ""
		var slice := bytes.slice(pos, pos + length)
		pos += length
		return RomFormats._read_cp1251_bytes(slice)
	func titles() -> Array[String]:
		var count := u16()
		if count > 512:
			error = "data_bin_bad_title_count_%d" % count
			return []
		var result: Array[String] = []
		for i in range(count):
			result.append(cstring())
		return result
	func params() -> Array[int]:
		var count := u16()
		if count > 4096:
			error = "data_bin_bad_param_count_%d" % count
			return []
		var result: Array[int] = []
		for i in range(count):
			result.append(i32())
		return result

const _DATA_BIN_GROUPS := [
	{"collections": ["Shapes", "Materials"], "kind": "doubles"},
	{"collections": ["Magic"], "kind": "params"},
	{"collections": ["Armors", "Shields", "Weapons"], "kind": "items"},
	{"collections": ["MagicItems"], "kind": "magic_items"},
	{"collections": ["Units"], "kind": "units"},
	{"collections": ["Humans"], "kind": "humans"},
	{"collections": ["Buildings"], "kind": "params"},
	{"collections": ["Spells"], "kind": "spells"},
]

static func _parse_data_bin_variant(bytes: PackedByteArray, variant: String) -> Dictionary:
	var reader := _DataBinReader.new(bytes)
	var collections: Dictionary = {}
	for gi in range(_DATA_BIN_GROUPS.size()):
		var group: Dictionary = _DATA_BIN_GROUPS[gi]
		var titles := reader.titles()
		if not reader.error.is_empty():
			return {"ok": false, "error": reader.error}
		for collection_name in group.collections:
			var stored := reader.u32()
			if stored > 100000:
				return {"ok": false, "error": "data_bin_bad_collection_count"}
			var reserve_zero := gi >= 2
			var entries: Array[Dictionary] = []
			if reserve_zero:
				entries.append({"index": 0, "name": "", "params": [], "strings": []})
			var count := stored - 1 if reserve_zero else stored
			if count < 0:
				return {"ok": false, "error": "data_bin_bad_collection_count"}
			for i in range(count):
				var entry := {"index": i + 1 if reserve_zero else i, "name": reader.cstring(), "params": [], "strings": [], "raw": [], "doubles": []}
				match str(group.kind):
					"doubles":
						var doubles: Array[float] = []
						for k in range(9):
							doubles.append(reader.f64())
						entry["doubles"] = doubles
					_:
						entry["params"] = reader.params()
						match str(group.kind):
							"items":
								var raw: Array[int] = []
								for k in range(14 if variant == "rom2" else 10):
									raw.append(reader.u8())
								entry["raw"] = raw
								if variant == "rom2":
									var extra_count := reader.u16()
									if extra_count > 4096:
										return {"ok": false, "error": "data_bin_bad_param_count"}
									var extra: Array[int] = []
									for k in range(extra_count):
										extra.append(reader.i32())
									entry["extra_dwords"] = extra
								else:
									var string_count := reader.u16()
									var strings: Array[String] = []
									for k in range(string_count):
										strings.append(reader.cstring())
									entry["strings"] = strings
							"magic_items":
								entry["raw"] = [reader.u8()]
								entry["strings"] = [reader.cstring()]
							"units":
								entry["strings"] = [reader.cstring(), reader.cstring()]
							"humans":
								var strings: Array[String] = []
								for k in range(10):
									strings.append(reader.cstring())
								entry["strings"] = strings
							"spells":
								entry["strings"] = [reader.cstring()]
				if not reader.error.is_empty():
					return {"ok": false, "error": reader.error}
				entries.append(entry)
			collections[collection_name] = {"name": collection_name, "titles": titles, "entries": entries}
	if reader.pos != bytes.size():
		return {"ok": false, "error": "data_bin_size_mismatch_%d_of_%d" % [reader.pos, bytes.size()]}
	return {"ok": true, "variant": variant, "collections": collections, "bytes": bytes.size()}

static func _param_by_title(collection: Dictionary, entry: Dictionary, aliases: Array) -> Variant:
	var wanted: Dictionary = {}
	for alias in aliases:
		wanted[str(alias).to_lower().replace(" ", "").replace("_", "").replace("-", "")] = true
	var titles: Array = collection.get("titles", [])
	var params: Array = entry.get("params", [])
	for i in range(1, titles.size()):
		var normalized := str(titles[i]).to_lower().replace(" ", "").replace("_", "").replace("-", "").replace("\"", "")
		if wanted.has(normalized) and i - 1 < params.size() and int(params[i - 1]) != -1:
			return int(params[i - 1])
	return null

static func data_bin_units_by_server_id(parsed: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	var collection: Dictionary = parsed.get("collections", {}).get("Units", {})
	if collection.is_empty():
		return result
	for entry in collection.get("entries", []):
		if str(entry.get("name", "")).strip_edges().is_empty() or entry.get("params", []).is_empty():
			continue
		var params: Array = entry.params
		var server_id_value: Variant = _param_by_title(collection, entry, ["serverID", "serverId"])
		var server_id := int(server_id_value) if server_id_value != null else (int(params[55]) if params.size() > 55 else 0)
		if server_id <= 0:
			continue
		var stats := {"server_id": server_id, "name": str(entry.name)}
		var fields := {
			"type_id": ["typeID"], "face": ["face"],
			"health_max": ["healthMax", "Health", "HP", "health"],
			"mana_max": ["manaMax", "Mana", "MP", "mana"],
			"damage_min": ["damageMin", "Damage Min", "minDamage", "physicalMin"],
			"damage_max": ["damageMax", "Damage Max", "maxDamage", "physicalMax"],
			"armor": ["armor", "Armor", "absorbtion", "absorption"],
			"xp_value": ["XPvalue", "XPValue", "experience"],
		}
		for field in fields.keys():
			var value: Variant = _param_by_title(collection, entry, fields[field])
			if value != null:
				stats[field] = int(value)
		result[server_id] = stats
	return result

static func parse_data_bin(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() < 64:
		return {"ok": false, "error": "data_bin_too_small"}
	var rom2 := _parse_data_bin_variant(bytes, "rom2")
	var parsed: Dictionary
	if bool(rom2.get("ok", false)):
		parsed = rom2
	else:
		var rom1 := _parse_data_bin_variant(bytes, "rom1")
		if not bool(rom1.get("ok", false)):
			return {"ok": false, "error": "data_bin_unparsed", "rom2_error": str(rom2.get("error", "")), "rom1_error": str(rom1.get("error", ""))}
		parsed = rom1
	var diagnostics: Array[String] = []
	if str(parsed.variant) == "rom1":
		diagnostics.append("ROM1 grammar (raw10 + item strings)")
	for collection_name in parsed.collections.keys():
		var named := 0
		for entry in parsed.collections[collection_name].entries:
			if not str(entry.get("name", "")).strip_edges().is_empty():
				named += 1
		diagnostics.append("%s: %d named rows" % [collection_name, named])
	parsed["diagnostics"] = diagnostics
	parsed["units_by_server_id"] = data_bin_units_by_server_id(parsed)
	parsed["summary"] = {"variant": str(parsed.variant), "units": parsed.units_by_server_id.size()}
	return parsed

# ── Local import extraction ─────────────────────────────────────────────

static func _collect_files(directory: String, result: Array[String], depth: int = 0) -> void:
	if depth > 6:
		return
	var dir := DirAccess.open(directory)
	if dir == null:
		return
	for file_name in dir.get_files():
		result.append(directory.path_join(file_name))
	for subdir in dir.get_directories():
		_collect_files(directory.path_join(subdir), result, depth + 1)

static func _slot_for_descriptor(descriptor: String) -> String:
	var normalized := descriptor.to_lower().replace("\\", "/").get_file().get_basename().replace("-", "_").replace(" ", "_")
	var best := ""
	for slot in SpriteSlotsScript.SLOTS:
		if normalized == slot or normalized.contains(slot):
			if slot.length() > best.length():
				best = slot
	return best

static func _save_sprite_frame(sheet: Dictionary, base_frame: int, slot: String, output_dir: String) -> bool:
	if slot.is_empty() or not bool(sheet.get("ok", false)) or sheet.get("frames", []).is_empty():
		return false
	var frames: Array = sheet.frames
	var frame: Dictionary = frames[clampi(base_frame, 0, frames.size() - 1)]
	var image: Image = frame.get("image")
	if image == null or image.is_empty():
		return false
	DirAccess.make_dir_recursive_absolute(output_dir)
	if image.save_png(output_dir.path_join(slot + ".png")) != OK:
		return false
	# Indexed sidecar so owner/grade recolor can run at render time
	# (PNG alone loses palette indices). Stays under user://sprites.
	if frame.has("indices"):
		var base_palette: Array = []
		for color in sheet.get("palette", []):
			if color is Color:
				base_palette.append([color.r8, color.g8, color.b8])
		var sidecar := {
			"width": int(frame.width), "height": int(frame.height),
			"indices": Array(frame.indices), "alpha": Array(alpha_from_rgba(frame.rgba)),
			"base_palette": base_palette,
		}
		var file := FileAccess.open(output_dir.path_join(slot + ".indices.json"), FileAccess.WRITE)
		if file != null:
			file.store_string(JSON.stringify(sidecar))
	return true

## Scan user://import (or a given user:// directory) for the player's
## own .res/.reg/.256/.16a/.pal/data.bin files, extract registry-bound
## and slot-named sprites into user://sprites, and report what was
## found. Refuses non-user:// paths so originals can never be read
## from, or written into, the repository tree by this path.
static func extract_local_imports(directory: String = "user://import", output_dir: String = "user://sprites") -> Dictionary:
	if not directory.begins_with("user://") or not output_dir.begins_with("user://"):
		return {"ok": false, "error": "local_import_user_dir_only"}
	var files: Array[String] = []
	_collect_files(directory, files)
	files.sort()
	var diagnostics: Array[String] = []
	var palette: Array = []
	var sprite_bytes_by_path: Dictionary = {}
	var registries: Array[Dictionary] = []
	var data_bin_units: Dictionary = {}
	var owner_palettes: Array = []
	var grade_palettes: Dictionary = {}
	var mission_texts: Array = []
	var archives := 0
	var sheets := [0]
	# First pass: palettes, loose sheets, registries, data.bin, archives.
	var archive_payloads: Array[Dictionary] = []
	for path in files:
		var kind := classify(path)
		if kind == "unknown":
			continue
		var bytes := FileAccess.get_file_as_bytes(path)
		match kind:
			"palette_pal":
				var parsed := parse_pal(bytes)
				if bool(parsed.get("ok", false)):
					if palette.is_empty():
						palette = parsed.palette
					if int(parsed.get("tables", 1)) == 16:
						owner_palettes = parsed.palettes
					var pal_name := path.get_file().to_lower()
					if pal_name.begins_with("palette"):
						grade_palettes[pal_name] = parsed.palette
				else:
					diagnostics.append("%s: %s" % [path.get_file(), str(parsed.get("error", ""))])
			"mission_text":
				mission_texts.append(parse_mission_text(bytes, path.get_file()))
			"sprite_256", "sprite_16a", "sprite_16":
				sprite_bytes_by_path[path.to_lower()] = {"bytes": bytes, "kind": kind, "name": path.get_file()}
			"reg_registry":
				var parsed := parse_reg(bytes)
				if bool(parsed.get("ok", false)):
					registries.append({"path": path, "reg": parsed})
				else:
					diagnostics.append("%s: %s" % [path.get_file(), str(parsed.get("error", ""))])
			"data_bin":
				var parsed := parse_data_bin(bytes)
				if bool(parsed.get("ok", false)):
					data_bin_units = parsed.units_by_server_id
				else:
					diagnostics.append("%s: %s" % [path.get_file(), str(parsed.get("error", ""))])
			"res_archive":
				archives += 1
				_expand_archive(bytes, path.get_file(), 0, sprite_bytes_by_path, registries, diagnostics, {"owner_palettes": owner_palettes, "grade_palettes": grade_palettes, "mission_texts": mission_texts})
	var extracted: Array[String] = []
	var decode_and_save := func(payload: Dictionary, slot: String, base_frame: int) -> void:
		var sheet: Dictionary
		match str(payload.get("kind", "")):
			"sprite_16a":
				sheet = decode_sprite_16a(payload.bytes, palette)
			"sprite_16":
				sheet = decode_sprite_16(payload.bytes)
			_:
				sheet = decode_sprite_256(payload.bytes, palette)
		if not bool(sheet.get("ok", false)):
			diagnostics.append("%s: %s" % [str(payload.get("name", "")), str(sheet.get("error", ""))])
			return
		sheets[0] += 1
		if _save_sprite_frame(sheet, base_frame, slot, output_dir) and slot not in extracted:
			extracted.append(slot)
	# Registry-bound sheets first (descriptor decides the slot).
	for registry in registries:
		for ref in registry_sheet_refs(str(registry.path), registry.reg):
			var wanted := str(ref.resource_path).to_lower()
			var matched: Dictionary = {}
			for key in sprite_bytes_by_path.keys():
				if str(key).ends_with(wanted) or wanted.ends_with(str(key).get_file()):
					matched = sprite_bytes_by_path[key]
					break
			if matched.is_empty():
				diagnostics.append("Registry sheet not found locally: %s" % wanted)
				continue
			decode_and_save.call(matched, _slot_for_descriptor(str(ref.descriptor)), int(ref.get("base_frame", 0)))
	# Then loose/archive sheets whose own name matches a slot.
	for key in sprite_bytes_by_path.keys():
		var payload: Dictionary = sprite_bytes_by_path[key]
		var slot := _slot_for_descriptor(str(payload.get("name", "")))
		if not slot.is_empty() and slot not in extracted:
			decode_and_save.call(payload, slot, 0)
	extracted.sort()
	# Persist owner/grade palette tables for render-time recolor.
	if not owner_palettes.is_empty() or not grade_palettes.is_empty():
		DirAccess.make_dir_recursive_absolute(output_dir)
		var owner_rgb: Array = []
		for table in owner_palettes:
			var rgb_table: Array = []
			for color in table:
				rgb_table.append([color.r8, color.g8, color.b8] if color is Color else [0, 0, 0])
			owner_rgb.append(rgb_table)
		var grade_rgb: Dictionary = {}
		for pal_name in grade_palettes.keys():
			var rgb_table2: Array = []
			for color in grade_palettes[pal_name]:
				rgb_table2.append([color.r8, color.g8, color.b8] if color is Color else [0, 0, 0])
			grade_rgb[pal_name] = rgb_table2
		var palettes_file := FileAccess.open(output_dir.path_join("palettes.json"), FileAccess.WRITE)
		if palettes_file != null:
			palettes_file.store_string(JSON.stringify({"owner": owner_rgb, "grade": grade_rgb}))
	var event_text_count := 0
	for entry in mission_texts:
		event_text_count += entry.get("events", {}).size()
	return {
		"owner_palettes": owner_palettes.size(),
		"grade_palettes": grade_palettes.size(),
		"mission_texts": mission_texts,
		"event_texts": event_text_count,
		"ok": true,
		"files": files.size(),
		"archives": archives,
		"registries": registries.size(),
		"sheets": int(sheets[0]),
		"extracted_slots": extracted,
		"data_bin_units": data_bin_units,
		"diagnostics": diagnostics,
	}

static func _expand_archive(bytes: PackedByteArray, label: String, depth: int, sprite_bytes_by_path: Dictionary, registries: Array[Dictionary], diagnostics: Array[String], shared: Dictionary = {}) -> void:
	if depth > 2:
		diagnostics.append("%s: nested .res depth exceeded" % label)
		return
	var parsed := parse_res_archive(bytes)
	if not bool(parsed.get("ok", false)):
		diagnostics.append("%s: %s" % [label, str(parsed.get("error", ""))])
		return
	for diagnostic in parsed.get("diagnostics", []):
		diagnostics.append("%s: %s" % [label, str(diagnostic)])
	for entry in parsed.entries:
		var payload := extract_res_entry(bytes, entry)
		var entry_path := str(entry.path).to_lower()
		match classify(entry_path):
			"res_archive":
				_expand_archive(payload, entry_path, depth + 1, sprite_bytes_by_path, registries, diagnostics, shared)
			"reg_registry":
				var reg := parse_reg(payload)
				if bool(reg.get("ok", false)):
					registries.append({"path": entry_path, "reg": reg})
				else:
					diagnostics.append("%s: %s" % [entry_path, str(reg.get("error", ""))])
			"sprite_256", "sprite_16a", "sprite_16":
				sprite_bytes_by_path[entry_path] = {"bytes": payload, "kind": classify(entry_path), "name": entry_path.get_file()}
			"palette_pal":
				var parsed_pal := parse_pal(payload)
				if bool(parsed_pal.get("ok", false)):
					if int(parsed_pal.get("tables", 1)) == 16 and shared.has("owner_palettes"):
						shared.owner_palettes.clear()
						shared.owner_palettes.append_array(parsed_pal.palettes)
					var entry_pal_name := entry_path.get_file()
					if entry_pal_name.begins_with("palette") and shared.has("grade_palettes"):
						shared.grade_palettes[entry_pal_name] = parsed_pal.palette
			"mission_text":
				if shared.has("mission_texts"):
					shared.mission_texts.append(parse_mission_text(payload, entry_path.get_file()))

## Which local-import slots the player has filled on this machine.
static func filled_sprite_slots() -> Array[String]:
	var filled: Array[String] = []
	for slot in SpriteSlotsScript.SLOTS:
		if SpriteSlotsScript.has_local_sprite(slot):
			filled.append(slot)
	return filled

static func filled_audio_slots() -> Array[String]:
	var filled: Array[String] = []
	for slot in ["attack", "cast", "heal", "death", "order", "hurt", "victory", "defeat", "music_town", "music_mission", "music_boss"]:
		if FileAccess.file_exists("user://audio/" + slot + ".wav"):
			filled.append(slot)
	return filled

# ── Owner / grade palettes, silhouettes, event texts ───────────────────
# Semantics ported from the web project (againrom-knowledge CC BY spec):
# only the 55 owner-band indices take the owner table's colours; grade
# palettes are palette.pal / palette2.pal … by tier; shadows/contours
# are alpha-derived; mission texts are cp1251 #eventN sections.

const OWNER_BAND := [4, 10, 13, 15, 16, 17, 21, 23, 24, 28, 36, 41, 42, 44, 45, 55, 81, 89, 104,
	106, 109, 114, 116, 118, 119, 120, 123, 124, 125, 127, 141, 144, 145, 146,
	147, 150, 151, 162, 163, 164, 168, 169, 170, 171, 172, 173, 174, 176, 177,
	178, 179, 181, 193, 211, 225]
const OWNER_COLORS := [[70, 110, 235], [120, 205, 60], [225, 55, 70], [235, 110, 45],
	[190, 70, 205], [240, 180, 45], [45, 200, 195], [150, 150, 150],
	[45, 75, 170], [80, 150, 40], [165, 35, 50], [175, 75, 30],
	[135, 45, 150], [180, 130, 30], [30, 145, 140], [95, 95, 95]]

static func grade_palette_file(grade: int) -> String:
	return "palette.pal" if grade <= 1 else "palette%d.pal" % grade

static func _palette_color(palette: Array, index: int) -> Color:
	if index < 0 or index >= palette.size():
		return Color8(index, index, index)
	var entry: Variant = palette[index]
	if entry is Color:
		return entry
	if typeof(entry) == TYPE_ARRAY and entry.size() >= 3:
		return Color8(int(entry[0]), int(entry[1]), int(entry[2]))
	return Color8(index, index, index)

## Recolor indexed pixels: owner-band indices through the owner table,
## everything else through the base (grade) palette. Alpha decides
## transparency; index 0 is a real colour.
static func recolor_indexed(indices: PackedByteArray, alpha: PackedByteArray, base_palette: Array, owner_palette: Array) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(indices.size() * 4)
	for i in range(indices.size()):
		var index := indices[i]
		var color := _palette_color(owner_palette, index) if index in OWNER_BAND and not owner_palette.is_empty() else _palette_color(base_palette, index)
		var o := i * 4
		out[o] = color.r8
		out[o + 1] = color.g8
		out[o + 2] = color.b8
		out[o + 3] = alpha[i] if i < alpha.size() else 255
	return out

## Procedural fallback when no human.pal: tint saturated pixels toward
## the owner hue, greys/skin neutrals stay.
static func tint_owner_rgba(rgba: PackedByteArray, owner: int, strength: float = 0.38) -> PackedByteArray:
	var tint: Array = OWNER_COLORS[((owner % 16) + 16) % 16]
	var out := rgba.duplicate()
	var tint_lum := maxf(1.0, (float(tint[0]) + float(tint[1]) + float(tint[2])) / 3.0)
	for o in range(0, out.size() - 3, 4):
		if out[o + 3] == 0:
			continue
		var r := out[o]
		var g := out[o + 1]
		var b := out[o + 2]
		if maxi(r, maxi(g, b)) - mini(r, mini(g, b)) < 28:
			continue
		var scale := ((float(r) + float(g) + float(b)) / 3.0) / tint_lum
		out[o] = int(round(float(r) + (minf(255.0, float(tint[0]) * scale) - float(r)) * strength))
		out[o + 1] = int(round(float(g) + (minf(255.0, float(tint[1]) * scale) - float(g)) * strength))
		out[o + 2] = int(round(float(b) + (minf(255.0, float(tint[2]) * scale) - float(b)) * strength))
	return out

static func alpha_from_rgba(rgba: PackedByteArray) -> PackedByteArray:
	var alpha := PackedByteArray()
	alpha.resize(rgba.size() / 4)
	for i in range(alpha.size()):
		alpha[i] = rgba[i * 4 + 3]
	return alpha

static func silhouette_rgba(alpha: PackedByteArray, color: Color, opacity: float) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(alpha.size() * 4)
	for i in range(alpha.size()):
		var o := i * 4
		out[o] = color.r8
		out[o + 1] = color.g8
		out[o + 2] = color.b8
		out[o + 3] = int(round(float(alpha[i]) * opacity))
	return out

## Soft shadow: silhouette with a 1px box blur.
static func shadow_rgba(alpha: PackedByteArray, width: int, height: int, opacity: float = 0.42) -> PackedByteArray:
	var blurred := PackedByteArray()
	blurred.resize(alpha.size())
	for y in range(height):
		for x in range(width):
			var total := 0
			var count := 0
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					var nx := x + dx
					var ny := y + dy
					if nx < 0 or ny < 0 or nx >= width or ny >= height:
						continue
					total += alpha[ny * width + nx]
					count += 1
			blurred[y * width + x] = int(round(float(total) / float(maxi(1, count))))
	return silhouette_rgba(blurred, Color8(8, 6, 4), opacity)

## Outline ring: dilated alpha minus the original silhouette.
static func contour_rgba(alpha: PackedByteArray, width: int, height: int, color: Color, opacity: float = 0.95, radius: int = 1) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(alpha.size() * 4)
	for y in range(height):
		for x in range(width):
			var i := y * width + x
			if alpha[i] > 24:
				continue
			var near := false
			for dy in range(-radius, radius + 1):
				for dx in range(-radius, radius + 1):
					var nx := x + dx
					var ny := y + dy
					if nx >= 0 and ny >= 0 and nx < width and ny < height and alpha[ny * width + nx] > 24:
						near = true
			if near:
				var o := i * 4
				out[o] = color.r8
				out[o + 1] = color.g8
				out[o + 2] = color.b8
				out[o + 3] = int(round(255.0 * opacity))
	return out

## Full cp1251 decode (event texts use the whole table, not just
## Cyrillic): 0x80-0xBF punctuation/symbols mapped per windows-1251.
static func decode_cp1251(bytes: PackedByteArray) -> String:
	const HIGH := [0x0402, 0x0403, 0x201A, 0x0453, 0x201E, 0x2026, 0x2020, 0x2021,
		0x20AC, 0x2030, 0x0409, 0x2039, 0x040A, 0x040C, 0x040B, 0x040F,
		0x0452, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014,
		0x0098, 0x2122, 0x0459, 0x203A, 0x045A, 0x045C, 0x045B, 0x045F,
		0x00A0, 0x040E, 0x045E, 0x0408, 0x00A4, 0x0490, 0x00A6, 0x00A7,
		0x0401, 0x00A9, 0x0404, 0x00AB, 0x00AC, 0x00AD, 0x00AE, 0x0407,
		0x00B0, 0x00B1, 0x0406, 0x0456, 0x0491, 0x00B5, 0x00B6, 0x00B7,
		0x0451, 0x2116, 0x0454, 0x00BB, 0x0458, 0x0405, 0x0455, 0x0457]
	var result := ""
	for b in bytes:
		if b == 0:
			continue
		if b < 128:
			result += char(b)
		elif b < 0xC0:
			result += char(HIGH[b - 0x80])
		else:
			result += char(0x0410 + b - 0xC0)
	return result

static func mission_number_from_name(file_name: String) -> int:
	var lower := file_name.to_lower().replace("\\", "/")
	var regex := RegEx.new()
	regex.compile("mission0*(\\d+)\\.txt$")
	var found := regex.search(lower)
	if found != null:
		return int(found.get_string(1))
	regex.compile("/m0*(\\d+)/event\\d+\\.txt$")
	found = regex.search(lower)
	return int(found.get_string(1)) if found != null else -1

static func _clean_section_body(body: String) -> String:
	var kept: Array[String] = []
	for line in body.split("\n"):
		if not line.strip_edges().begins_with("<"):
			kept.append(line)
	return "\n".join(kept).strip_edges()

## Parse a mission text file: #eventN / #briefing / #failureN sections,
## cp1251. A standalone eventNN.txt (no sections) becomes that event.
## Original texts stay in the player's files; only parsed in memory.
static func parse_mission_text(bytes: PackedByteArray, file_name: String) -> Dictionary:
	var text := decode_cp1251(bytes)
	var out := {"mission": mission_number_from_name(file_name), "events": {}, "failures": {}, "briefing": "", "source": file_name}
	var regex := RegEx.new()
	regex.compile("#(event|briefing|failure|subobjective)(\\d*)")
	var matches := regex.search_all(text.to_lower())
	if matches.is_empty():
		var standalone := RegEx.new()
		standalone.compile("event0*(\\d+)\\.txt$")
		var found := standalone.search(file_name.to_lower())
		if found != null:
			out.events[int(found.get_string(1))] = _clean_section_body(text)
		return out
	for i in range(matches.size()):
		var m: RegExMatch = matches[i]
		var start := m.get_end()
		var end := matches[i + 1].get_start() if i + 1 < matches.size() else text.length()
		var body := _clean_section_body(text.substr(start, end - start).strip_edges())
		if body.is_empty():
			continue
		var kind := m.get_string(1)
		var num := int(m.get_string(2)) if not m.get_string(2).is_empty() else 0
		if kind == "event" or kind == "subobjective":
			out.events[num] = body
		elif kind == "failure":
			out.failures[num] = body
		else:
			out.briefing = body
	return out

## Lookup: exact mission first, then any mission / standalone file.
static func lookup_event_text(texts: Array, mission: int, event_num: int) -> String:
	if mission >= 0:
		for entry in texts:
			if int(entry.get("mission", -1)) == mission and entry.get("events", {}).has(event_num):
				return str(entry.events[event_num])
	for entry in texts:
		if entry.get("events", {}).has(event_num):
			return str(entry.events[event_num])
	return ""

## Original-style cast shadow: silhouette sheared row by row away from
## the sun (shadow angle = 2/3 sun angle, daytime default pi/6), feet
## row anchored. Strength 4/16 by day in the original renderer.
static func shadow_rgba_sheared(alpha: PackedByteArray, width: int, height: int, shadow_angle: float = PI / 6.0, strength: float = 4.0) -> PackedByteArray:
	var slope := tan(shadow_angle)
	var max_shift := int(ceil(absf(slope) * float(height)))
	var out_width := width + max_shift
	var out := PackedByteArray()
	out.resize(out_width * height * 4)
	for y in range(height):
		var shift := int(round(slope * float(height - 1 - y)))
		for x in range(width):
			var a := alpha[y * width + x]
			if a == 0:
				continue
			var ox := x + shift + (max_shift if slope < 0.0 else 0)
			if ox < 0 or ox >= out_width:
				continue
			var o := (y * out_width + ox) * 4
			out[o] = 8
			out[o + 1] = 6
			out[o + 2] = 4
			out[o + 3] = maxi(out[o + 3], int(round(float(a) * strength / 16.0)))
	return out
