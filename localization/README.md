# Localization pipeline (P2/23)

`ui.csv` is the single bilingual catalog. The first column contains stable keys; `en` is the source/fallback locale and `ru` is the Russian locale. Do not store translated text in saves: persist only stable IDs such as `campaign_id`, `unit_id`, `quest_id`, `item_def_id`, and `text_key`.

## UI integration

Use the stable key from content data at the presentation boundary:

```gdscript
label.text = tr(unit_name_key)
# DialogueDef: label.text = tr(dialogue.text_key)
# Quest/item/ability definitions: label.text = tr(definition.name_key)
```

For a dynamic key, validate it before adding content: the key must be listed in `content/fixtures/mission_01.json`'s `localization_keys` (or in the equivalent content manifest) and have both `en` and `ru` cells in `ui.csv`. Never use `tr()` to create a save value; save the definition ID/key instead.

`project.godot` registers the Godot-imported `ui.en.translation` and `ui.ru.translation` resources and sets `en` as the fallback locale. The phone HUD uses catalog keys, while some simulation messages remain untranslated. When a Russian value is missing, `TranslationServer` falls back to English; when a key is absent in every locale, `tr()` returns the key itself. The autonomous test also installs the catalog directly in `TranslationServer`.

## Checks

Run the autonomous test from the project root:

```sh
godot --headless --path . --script res://tests/run_localization_tests.gd
```

A passing run ends with `LOCALIZATION_TESTS_OK: 13 checks` (or a higher count if checks are extended). The test checks CSV shape/non-empty values, fixture coverage, deliberate missing-key detection, stable-ID save shape, registration, Russian/English `tr()`, English fallback, and unknown-key diagnostics. The existing `tests/run_tests.gd` is intentionally not modified.
