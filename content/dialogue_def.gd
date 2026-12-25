class_name DialogueDef
extends RefCounted

var id: String = ""
var speaker_id: String = ""
var text_key: String = ""
var fallback_text: String = ""

static func from_dictionary(data: Dictionary) -> DialogueDef:
	var dialogue := DialogueDef.new()
	dialogue.id = str(data.get("id", ""))
	dialogue.speaker_id = str(data.get("speaker_id", ""))
	dialogue.text_key = str(data.get("text_key", ""))
	dialogue.fallback_text = str(data.get("text", ""))
	return dialogue

func to_dictionary() -> Dictionary:
	return {"id": id, "speaker_id": speaker_id, "text_key": text_key}
