class_name QuestState
extends RefCounted

var id: String = ""
var title_key: String = ""
var stages: Array[String] = []
var stage_id: String = ""
var complete: bool = false

static func from_definition(definition: Dictionary, saved: Dictionary = {}) -> QuestState:
	var quest := QuestState.new()
	quest.id = str(definition.get("id", ""))
	quest.title_key = str(definition.get("title_key", ""))
	for stage_value in definition.get("stages", []):
		quest.stages.append(str(stage_value))
	var saved_stage := str(saved.get("stage_id", ""))
	quest.complete = bool(saved.get("complete", false)) or saved_stage == "complete"
	if quest.complete:
		quest.stage_id = "complete"
	else:
		quest.stage_id = saved_stage if quest.stages.has(saved_stage) else str(definition.get("initial_stage", ""))
	return quest

func advance(expected_stage: String, next_stage: String) -> bool:
	if complete or stage_id != expected_stage:
		return false
	if next_stage != "complete" and not stages.has(next_stage):
		return false
	stage_id = next_stage
	complete = next_stage == "complete"
	return true

func to_dictionary() -> Dictionary:
	return {"stage_id": stage_id, "complete": complete}
