class_name SyntheticImporter
extends RefCounted

const MAGIC := "SYN1"
const FORMAT_VERSION := 1
const MAX_FILE_BYTES := 1_048_576
const MAX_SECTIONS := 128
const MAX_SECTION_BYTES := 262_144
const KNOWN_JSON_SECTION_ID := 1

static func parse_bytes(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() < 8:
		return _failure("Synthetic container header is truncated.")
	if bytes.size() > MAX_FILE_BYTES:
		return _failure("Synthetic container exceeds the 1 MiB limit.")
	if bytes.slice(0, 4).get_string_from_ascii() != MAGIC:
		return _failure("Synthetic container magic is invalid; only SYN1 fixtures are accepted.")
	var version := bytes.decode_u16(4)
	if version != FORMAT_VERSION:
		return _failure("Unsupported synthetic container version %d." % version)
	var section_count := int(bytes.decode_u16(6))
	if section_count > MAX_SECTIONS:
		return _failure("Synthetic container has too many sections.")
	var cursor := 8
	var sections: Array[Dictionary] = []
	for _index in range(section_count):
		if bytes.size() - cursor < 6:
			return _failure("Section header is truncated.")
		var section_id := int(bytes.decode_u16(cursor))
		var section_size := int(bytes.decode_u32(cursor + 2))
		cursor += 6
		if section_size > MAX_SECTION_BYTES:
			return _failure("Section %d exceeds the 256 KiB limit." % section_id)
		if section_size > bytes.size() - cursor:
			return _failure("Section %d payload is truncated." % section_id)
		var raw: PackedByteArray = bytes.slice(cursor, cursor + section_size)
		cursor += section_size
		if section_id == KNOWN_JSON_SECTION_ID:
			var parser := JSON.new()
			if parser.parse(raw.get_string_from_utf8()) != OK:
				return _failure("Known synthetic JSON section is invalid.")
			sections.append({"section_id": section_id, "kind": "json", "data": parser.data})
		else:
			sections.append({"section_id": section_id, "kind": "unknown_raw", "raw": raw})
	if cursor != bytes.size():
		return _failure("Synthetic container has trailing bytes outside declared sections.")
	return {"ok": true, "version": version, "sections": sections, "errors": []}

static func safe_diagnostic_dump(parsed: Dictionary) -> String:
	if not bool(parsed.get("ok", false)):
		return "synthetic_import: invalid\n"
	var rows: Array[String] = ["synthetic_import: valid", "version: %d" % int(parsed.get("version", 0))]
	var sections: Array = parsed.get("sections", [])
	rows.append("section_count: %d" % sections.size())
	for section in sections:
		if str(section.get("kind", "")) == "unknown_raw":
			var raw: PackedByteArray = section.get("raw", PackedByteArray())
			rows.append("section[%d]: unknown_raw bytes=%d sha256=%s" % [int(section.get("section_id", -1)), raw.size(), _sha256(raw)])
		else:
			var canonical := JSON.stringify(section.get("data", null))
			rows.append("section[%d]: json bytes=%d sha256=%s" % [int(section.get("section_id", -1)), canonical.to_utf8_buffer().size(), _sha256(canonical.to_utf8_buffer())])
	return "\n".join(rows) + "\n"

static func _sha256(bytes: PackedByteArray) -> String:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(bytes)
	return context.finish().hex_encode()

static func _failure(message: String) -> Dictionary:
	return {"ok": false, "errors": [message], "sections": []}
