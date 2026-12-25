extends SceneTree

const CatalogScript = preload("res://localization/localization_catalog.gd")
const MissionLoaderScript = preload("res://content/mission_loader.gd")

var failures := 0
var checks := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var catalog_result: Dictionary = CatalogScript.read_csv("res://localization/ui.csv")
	_check(bool(catalog_result.get("ok", false)), "CSV catalog has valid headers, rows, and non-empty en/ru values")
	var loaded := MissionLoaderScript.load_fixture("res://content/fixtures/mission_01.json")
	_check(bool(loaded.get("ok", false)), "synthetic fixture is available for localization coverage")
	if bool(catalog_result.get("ok", false)) and bool(loaded.get("ok", false)):
		var required := CatalogScript.required_keys_from_mission(loaded.data)
		_check(CatalogScript.validate_required_keys(catalog_result, required).is_empty(), "all fixture localization_keys exist in the catalog")
		_check(required.size() >= 70 and required.has("event.ability_hit") and required.has("unit.hero_lyra.name"), "coverage includes player messages and stable unit-name keys")
		_check(str(catalog_result.entries["ability.spark.name"].en) == "Spark" and str(catalog_result.entries["ability.spark.name"].ru) == "Искра", "both locale values are addressable by stable key")
		var missing := catalog_result.duplicate(true)
		missing.entries.erase("dialogue.milo.greeting")
		_check(not CatalogScript.validate_required_keys(missing, required).is_empty(), "missing-key checker fails when a required key is removed")
		_check(CatalogScript.save_uses_stable_ids({"campaign_id": "campaign_green_march", "party_member_ids": ["hero_lyra"]}), "save-shaped data accepts stable IDs without translated text")
		_check(not CatalogScript.save_uses_stable_ids({"campaign_id": "campaign_green_march", "name": "The Green March"}), "save-shaped data rejects display strings")
		CatalogScript.install_translation_server(catalog_result)
		_check(TranslationServer.get_translation_object("ru") != null, "Russian translation is registered in TranslationServer")
		var english_translation := Translation.new()
		english_translation.locale = "en"
		english_translation.add_message("fallback.only", "English fallback")
		TranslationServer.add_translation(english_translation)
		TranslationServer.set_locale("ru")
		_check(tr("ability.spark.name") == "Искра", "tr() resolves Russian translation")
		_check(tr("unit.hero_lyra.name") == "Лира", "stable actor name keys resolve in Russian")
		var combat_line := tr("event.ability_hit") % [tr("unit.hero_lyra.name"), tr("unit.enemy_ashfang.name"), 18, 36, 54]
		_check(combat_line.contains("Лира") and combat_line.contains("Пепельный клык"), "formatted combat feedback uses localized actor names")
	_check(tr("fallback.only") == "English fallback", "missing Russian value falls back to English")
	_check(tr("ui.missing_key") == "ui.missing_key", "unknown key remains diagnosable instead of inventing text")
	TranslationServer.set_locale("en")
	_check(tr("ability.spark.name") == "Spark", "tr() resolves English translation")
	if failures == 0:
		print("LOCALIZATION_TESTS_OK: %d checks" % checks)
	else:
		push_error("LOCALIZATION_TESTS_FAILED: %d of %d checks" % [failures, checks])
	quit(0 if failures == 0 else 1)

func _check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("PASS: %s" % label)
	else:
		failures += 1
		push_error("FAIL: %s" % label)
