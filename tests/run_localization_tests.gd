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
	var lantern := MissionLoaderScript.load_fixture("res://content/fixtures/mission_02.json")
	_check(bool(lantern.get("ok", false)), "second scenario fixture is available for localization coverage")
	var riverwatch := MissionLoaderScript.load_fixture("res://content/fixtures/mission_03.json")
	_check(bool(riverwatch.get("ok", false)), "third scenario fixture is available for localization coverage")
	if bool(catalog_result.get("ok", false)) and bool(loaded.get("ok", false)):
		var required := CatalogScript.required_keys_from_mission(loaded.data)
		_check(CatalogScript.validate_required_keys(catalog_result, required).is_empty(), "all fixture localization_keys exist in the catalog")
		_check(required.size() >= 70 and required.has("event.ability_hit") and required.has("unit.hero_lyra.name") and required.has("ability.fireball.name"), "coverage includes player messages, stable unit names, and the Fireball key")
		_check(str(catalog_result.entries["ability.spark.name"].en) == "Spark" and str(catalog_result.entries["ability.spark.name"].ru) == "Искра" and str(catalog_result.entries["ability.fireball.name"].en) == "Fireball" and str(catalog_result.entries["ability.fireball.name"].ru) == "Огненный шар", "Fireball and Spark have both locale values under stable keys")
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
		_check(tr("ability.lightning.name") == "Молния", "Lightning spell name resolves in Russian")
		_check(tr("ability.fireball.name") == "Огненный шар", "Fireball's spellbook name resolves in Russian")
		_check(tr("ui.party") == "Отряд", "party roster heading resolves in Russian")
		_check(tr("ui.party_health") == "Здоровье" and tr("ui.party_resource") == "Энергия", "party health and magic labels resolve in Russian")
		_check(tr("unit.hero_lyra.name") == "Лира", "stable actor name keys resolve in Russian")
		var combat_line := tr("event.ability_hit") % [tr("unit.hero_lyra.name"), tr("unit.enemy_ashfang.name"), 18, 36, 54]
		_check(combat_line.contains("Лира") and combat_line.contains("Пепельный клык"), "formatted combat feedback uses localized actor names")
	if bool(catalog_result.get("ok", false)) and bool(lantern.get("ok", false)):
		var lantern_required := CatalogScript.required_keys_from_mission(lantern.data)
		_check(CatalogScript.validate_required_keys(catalog_result, lantern_required).is_empty(), "all Last Lantern localization keys exist in the bilingual catalog")
		_check(lantern_required.has("dialogue.renn.lantern") and lantern_required.has("quest.last_lantern.title") and lantern_required.has("ui.mission_switch_action"), "Last Lantern manifest includes story and mission-picker labels")
		TranslationServer.set_locale("ru")
		_check(tr("quest.last_lantern.title") == "Последний фонарь", "Last Lantern title resolves in Russian")
		_check(tr("unit.enemy_fen_hound.name") == "Трясинный пёс", "new enemy name resolves in Russian")
		_check(tr("ui.mission_switch_action") == "Сменить миссию", "mission-picker action resolves in Russian")
	if bool(catalog_result.get("ok", false)) and bool(riverwatch.get("ok", false)):
		var riverwatch_required := CatalogScript.required_keys_from_mission(riverwatch.data)
		_check(CatalogScript.validate_required_keys(catalog_result, riverwatch_required).is_empty(), "all Two Crossings localization keys exist in the bilingual catalog")
		_check(riverwatch_required.has("dialogue.tamsin.riverwatch") and riverwatch_required.has("quest.riverwatch.title") and riverwatch_required.has("unit.enemy_orc_chief.name"), "Two Crossings manifest includes story and encounter names")
		TranslationServer.set_locale("ru")
		_check(tr("quest.riverwatch.title") == "Две переправы", "Two Crossings title resolves in Russian")
		_check(tr("unit.enemy_orc_chief.name") == "Вождь орков", "orc chief name resolves in Russian")
		_check(tr("dialogue.tamsin.riverwatch").contains("мост"), "river mission dialogue resolves in Russian")
		TranslationServer.set_locale("en")
		_check(tr("quest.riverwatch.title") == "The Two Crossings", "Two Crossings title resolves in English")
		_check(tr("unit.enemy_orc_chief.name") == "Orc Chief", "orc chief name resolves in English")
		var adapted_missions := [
			{"path": "res://content/fixtures/mission_04.json", "quest": "quest.stonegate.title", "title_en": "The Stonegate Assault", "title_ru": "Штурм Каменных ворот", "dialogue": "dialogue.tamsin.stonegate", "boss": "unit.enemy_stonegate_captain.name"},
			{"path": "res://content/fixtures/mission_05.json", "quest": "quest.three_spans.title", "title_en": "Three Spans", "title_ru": "Три пролёта", "dialogue": "dialogue.tamsin.three_spans", "boss": "unit.enemy_gorge_ogre.name"},
			{"path": "res://content/fixtures/mission_06.json", "quest": "quest.reedbed.title", "title_en": "Whispers in the Reedbed", "title_ru": "Шёпот в камышах", "dialogue": "dialogue.tamsin.reedbed", "boss": "unit.enemy_reed_sage.name"},
			{"path": "res://content/fixtures/mission_07.json", "quest": "quest.hollow_watch.title", "title_en": "Watchers of the Hollow", "title_ru": "Стражи лощины", "dialogue": "dialogue.tamsin.hollow_watch", "boss": "unit.enemy_hollow_keeper.name"},
			{"path": "res://content/fixtures/mission_08.json", "quest": "quest.cinderward.title", "title_en": "The Cinderward Spire", "title_ru": "Башня Пепельного дозора", "dialogue": "dialogue.tamsin.cinderward", "boss": "unit.enemy_cinder_troll.name"},
			{"path": "res://content/fixtures/mission_09.json", "quest": "quest.bandit_treasure.title", "title_en": "The Bandit Treasure", "title_ru": "Сокровище бандитов", "dialogue": "dialogue.tamsin.bandit_treasure", "boss": "unit.enemy_bandit_chief_09.name"},
			{"path": "res://content/fixtures/mission_10.json", "quest": "quest.adamantine_mines.title", "title_en": "The Adamantine Mines", "title_ru": "Адамантиновые рудники", "dialogue": "dialogue.tamsin.adamantine_mines", "boss": "unit.enemy_seam_ogre_10.name"},
			{"path": "res://content/fixtures/mission_11.json", "quest": "quest.lost_caravan.title", "title_en": "The Lost Caravan", "title_ru": "Пропавший обоз", "dialogue": "dialogue.tamsin.lost_caravan", "boss": "unit.enemy_raider_blade_11.name"},
			{"path": "res://content/fixtures/mission_12.json", "quest": "quest.squirrel_attack.title", "title_en": "The Squirrel Attack", "title_ru": "Атака белок", "dialogue": "dialogue.tamsin.squirrel_attack", "boss": "unit.enemy_squirrel_king_12.name"},
			{"path": "res://content/fixtures/mission_13.json", "quest": "quest.stone_web.title", "title_en": "The Stone Web", "title_ru": "Каменная паутина", "dialogue": "dialogue.tamsin.stone_web", "boss": "unit.enemy_web_queen_13.name"},
			{"path": "res://content/fixtures/mission_14.json", "quest": "quest.dragon_slayer.title", "title_en": "The Dragon Slayer", "title_ru": "Убийца драконов", "dialogue": "dialogue.tamsin.dragon_slayer", "boss": "unit.enemy_cinder_dragon_14.name"},
			{"path": "res://content/fixtures/mission_15.json", "quest": "quest.druid_grove.title", "title_en": "The Druid Grove", "title_ru": "Роща друидов", "dialogue": "dialogue.tamsin.druid_grove", "boss": "unit.enemy_grove_necromancer_15.name"},
			{"path": "res://content/fixtures/mission_16.json", "quest": "quest.medicine_hamlet.title", "title_en": "Medicine for the Hamlet", "title_ru": "Лекарство для слободы", "dialogue": "dialogue.tamsin.medicine_hamlet", "boss": "unit.enemy_medicine_raider_16.name"},
			{"path": "res://content/fixtures/mission_17.json", "quest": "quest.mire_guide.title", "title_en": "The Guide Through the Mire", "title_ru": "Проводник через топи", "dialogue": "dialogue.tamsin.mire_guide", "boss": "unit.enemy_mire_necromancer_17.name"},
			{"path": "res://content/fixtures/mission_18.json", "quest": "quest.astrologer.title", "title_en": "The Astrologer", "title_ru": "Звездочёт", "dialogue": "dialogue.tamsin.astrologer", "boss": "unit.enemy_star_wraith_18.name"},
			{"path": "res://content/fixtures/mission_19.json", "quest": "quest.amulet_riddle.title", "title_en": "The Amulet Riddle", "title_ru": "Загадка амулета", "dialogue": "dialogue.tamsin.amulet_riddle", "boss": "unit.enemy_amulet_guardian_19.name"},
			{"path": "res://content/fixtures/mission_20.json", "quest": "quest.oracle.title", "title_en": "The Oracle", "title_ru": "Оракул", "dialogue": "dialogue.tamsin.oracle", "boss": "unit.enemy_oracle_keeper_20.name"},
			{"path": "res://content/fixtures/mission_21.json", "quest": "quest.sword_chase.title", "title_en": "The Sword Chase", "title_ru": "Погоня за мечом", "dialogue": "dialogue.tamsin.sword_chase", "boss": "unit.enemy_sword_thief_21.name"}
		]
		for adapted in adapted_missions:
			var adapted_loaded := MissionLoaderScript.load_fixture(str(adapted.path))
			_check(bool(adapted_loaded.get("ok", false)), "%s is a valid localized mission fixture" % str(adapted.path))
			if not bool(adapted_loaded.get("ok", false)):
				continue
			var adapted_required := CatalogScript.required_keys_from_mission(adapted_loaded.data)
			_check(CatalogScript.validate_required_keys(catalog_result, adapted_required).is_empty(), "%s localization manifest resolves in both languages" % str(adapted.path))
			_check(adapted_required.has(str(adapted.dialogue)) and adapted_required.has(str(adapted.quest)) and adapted_required.has(str(adapted.boss)), "%s declares its briefing, quest, and boss-name keys" % str(adapted.path))
			TranslationServer.set_locale("ru")
			_check(tr(str(adapted.quest)) == str(adapted.title_ru) and tr(str(adapted.boss)) != str(adapted.boss), "%s title and boss name resolve in Russian" % str(adapted.path))
			TranslationServer.set_locale("en")
			_check(tr(str(adapted.quest)) == str(adapted.title_en) and tr(str(adapted.dialogue)) != str(adapted.dialogue), "%s title and briefing resolve in English" % str(adapted.path))
		_check(tr("fallback.only") == "English fallback", "missing Russian value falls back to English")
		_check(tr("ui.missing_key") == "ui.missing_key", "unknown key remains diagnosable instead of inventing text")
	TranslationServer.set_locale("en")
	_check(tr("ability.spark.name") == "Spark", "tr() resolves English translation")
	_check(tr("ability.lightning.name") == "Lightning", "Lightning spell name resolves in English")
	_check(tr("ability.fireball.name") == "Fireball", "Fireball's spellbook name resolves in English")
	_check(tr("ui.party") == "Party" and tr("ui.party_health") == "HP" and tr("ui.party_resource") == "MP", "party roster labels resolve in English")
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
