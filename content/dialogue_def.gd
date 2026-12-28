class_name DialogueDef
extends RefCounted

var id: String = ""
var speaker_id: String = ""
var text_key: String = ""
var fallback_text: String = ""
var lines: Array[Dictionary] = []
## Optional pacing: "scene" | "flow" | "slow" | "" (auto-classify).
var mode: String = ""

static func from_dictionary(data: Dictionary) -> DialogueDef:
	var dialogue := DialogueDef.new()
	dialogue.id = str(data.get("id", ""))
	dialogue.speaker_id = str(data.get("speaker_id", ""))
	dialogue.text_key = str(data.get("text_key", ""))
	dialogue.fallback_text = str(data.get("text", ""))
	var raw_mode := str(data.get("mode", ""))
	dialogue.mode = raw_mode if raw_mode in ["scene", "flow", "slow"] else ""
	for line_value in data.get("lines", []):
		if typeof(line_value) == TYPE_DICTIONARY:
			dialogue.lines.append({
				"speaker_id": str(line_value.get("speaker_id", dialogue.speaker_id)),
				"text_key": str(line_value.get("text_key", "")),
				"text": str(line_value.get("text", "")),
			})
	if dialogue.lines.is_empty():
		dialogue.lines.append({"speaker_id": dialogue.speaker_id, "text_key": dialogue.text_key, "text": dialogue.fallback_text})
	return dialogue

func to_dictionary() -> Dictionary:
	return {"id": id, "speaker_id": speaker_id, "text_key": text_key, "mode": mode}
