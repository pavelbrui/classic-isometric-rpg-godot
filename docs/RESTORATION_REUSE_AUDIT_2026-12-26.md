# Аудит восстановления и повторного использования — 2026-12-26

## Короткий вывод

Это уже не пустой макет: в проекте есть самостоятельный Godot-прототип тактической RPG на синтетических данных. Реализованы 24×24-миссия, партия из трёх героев, NPC/враги, фиксированный тик, способности, ограниченный AI, диалоги, квесты, инвентарь, состояние кампании, версионные локальные сохранения, мышь/клавиатура/касания и синтетический импортёр-валидатор. До текущих изменений локальный прогон дал 88 регрессионных и 15 локализационных проверок, GUT 3/3 с 65 утверждениями и headless smoke. После перехода к квадратной сетке полный прогон дал 97 регрессионных и 15 локализационных проверок, GUT 3/3 с 66 утверждениями и headless smoke.[1]

Исторические Allods 1–2 не следует называть строго ортографическими top-down: источники показывают фиксированный overhead/oblique, «isometric-like» вид — с диагоналями, перекрытиями, тенями и видимыми боковыми/вертикальными гранями. Каталоги иногда пишут «top-down», а рецензии — «isometric» или «сверху и немного сзади».[2][3][4][5] Поэтому выбранная владельцем настоящая ортографическая камера сверху — осознанная адаптация, а не историческая реконструкция.

## 1. Что действительно уже реализовано здесь

**Состояние и правила.** В `simulation/` находится независимое состояние игры и правила; `content/` — валидируемая синтетическая миссия; `persistence/` — версионные локальные сохранения; `localization/` — двуязычный каталог; `tests/` и `tools/` — проверки. `mission_01.json` — авторская синтетическая сцена: 24×24, свои имена, юниты, способности, диалоги, квестовые стадии/триггеры, предметы и условия победы/поражения. Это не импорт кампании Allods.

**Представление.** `mission_view.gd` строит Godot `TileMapLayer` для синтетического fallback, рисует проектные процедурные/сгенерированные деревья и актёров, поддерживает выбор, маркеры, перемещение, взаимодействие и способности. В native local режиме внешний загрузчик может подменить видимый фон одним из семи приватных рендеров 24×24 и проектные актёры — оригинальными 16-направленными кадрами. Клетки карт задают воду, декор и блокировки существующей симуляции; логика остаётся в неизменной сетке 24×24, где каждая клетка отображается размером 48×48 px. До изменения `grid_math.gd` использовал 64×32 diamond-isometric проекцию; теперь он отображает те же логические клетки как квадратную сетку и сохраняет обратное преобразование, границы, манхэттенское расстояние и line-of-sight.

**Управление.** `input_router.gd` маршрутизирует мышь, клавиатуру и touch: выбор героя, click/tap-to-move, действия Spark/Talk, pan, pinch и zoom. В README зафиксировано: выбрать героя, нажать открытую клетку, атаковать врага Spark, говорить с соседним NPC, применять Frost Nova, сворачивать меню.[1]

**UI и телефонный прототип.** Есть карта-first HUD, панели действий, EN/RU-строки, сохранение/reload и адаптивный Web/PWA smoke. `addons/pixel_ui_fantasy/` — адаптированный UI-пак heyheythere под **CC BY 4.0**; нужно сохранять attribution и указывать изменения.[6] Native local loaders читают из внешнего `/workspace/private-allods2-reference/` оригинальный фон меню, инвентарь/spellbook, семь crop карт, directional и walking sprites; ни один бинарный игровой файл не лежит в репозитории или Web-экспорте. Это разрешённый владельцем private-local use, не публичная лицензия.[7]

**Состояние интеграции оригинальных данных.** В локальном селекторе доступны `Road.alm` crop `(49,73)`, `Nival.alm` `(83,109)`, `town.alm` `(17,17)`, `beach_t1.alm` `(123,161)`, `cross_t1.alm` `(204,60)`, `arena_t1.alm` `(10,15)` и `grave_t1.alm` `(36,34)`; каждый crop имеет 24×24 клетки и независимо проверен на стартовые позиции и достижимость. Перед сменой карты выводится подтверждение перезапуска синтетической миссии. Для девяти синтетических ID извлечено 144 направленных кадров и 992 оригинальных ходовых кадра; цикл ходьбы подключён для управляемых героев на активном пути, а при паузе/остановке возвращается статичный directional frame. Кадры ходьбы NPC и врагов подготовлены, но их движения пока не анимированы. Карты дают статический рендер окружения, а не исходные юниты или сюжет. Имена, квесты, диалоги, AI и боевые значения остаются синтетическими: эти `.alm` не означают доступность кампании.

**Оригинальное меню, торговля и броня.** `help.txt` подтверждает `ESC` — меню, `F1` — справка, `F2` — сохранение, `I` — инвентарь, `Q`/`B` — spellbook, `Space` — открыть/закрыть инвентарь вместе со spellbook.[27] `town.txt` описывает магазин: нажать полку, перетащить предмет на стол, затем нажать Buy или Sell; для передачи предмета другому герою положить его на стол, переключить персонажа и забрать.[28] В распакованных ресурсах найдены отдельные изображения shop frame/table/inventory/menu и подсветка armor; оригинальные shop graphics пока не подключены к интерфейсу Godot.[30] `rageofmages-tools` умеет разбирать экипировочные данные и формулу цены, но в этом проекте нет торговых транзакций, денег/цен или экипировочного UI.[10] Здесь предметы имеют только синтетические поля `equip_slot` и `armor_bonus`; это не подтверждённые оригинальные названия, значения или баланс брони. В текстах есть отдельные подписи для сброса и нескольких видов настроек, но полного одиночного экрана Settings и его рабочего flow источники не подтвердили; его нельзя воссоздавать как установленный факт.[29]

**Что не следует выдавать за готовое.** Карта-кроп не является полным игровым сценарием. Текущий Godot UI ещё не реализует настоящие Settings, торговлю, цены/валюту или оригинальные броневые характеристики. P2 ещё не завершён: нет реальных iPhone/Safari и Android-проверок, native iOS export, полного compatibility/provenance review и go/no-go. P3 — предложение, а не реализованный функциональный слой.[1]

## 2. Что можно переиспользовать и на каких условиях

| Источник | Что реально даёт | Точный статус повторного использования |
|---|---|---|
| **AgainROM** | Рабочий Go/Ebitengine runtime для RoM 1–2, кампании, карты, моды, сохранения, multiplayer и инструменты форматов | Код — **GPL-3.0**: только после решения о совместимости дистрибутива, сохранения GPL/third-party notices и выполнения source-distribution obligations. Игра, RES/ALM, карты, тексты, sprites, audio/video, EXE/DLL — не лицензированы GPL и остаются внешними ресурсами владельца.[8][9] |
| **Rage of Mages tools** | Python/CLI readers для ALM, RES, REG, data.bin, indexed sprites; offline map/portrait rendering | Код — **MIT**: можно использовать/изменять/распространять при сохранении copyright и permission notice. MIT не даёт прав на входные игровые архивы, карты, портреты, UI, текст или sprites. Для публичного Godot безопаснее использовать как внешний/исследовательский инструмент; публичный output — только из собственных данных.[10][11] |
| **AgainROM knowledge** | Документация форматов и поведения: ALM, mission/trigger, movement, saves; claim reader и publication checker | Документация — **CC BY 4.0** с attribution и ссылкой; Go/Python tools — **Apache-2.0** с notices. Репозиторий прямо исключает игровые установки, архивы, binaries, decoder SDK и защищённое выражение; это исследование, не готовая кампания или engine.[12][13] |
| **Carter54git Web Edition** | GPL-браузерная/WASM-обвязка: manifest, внешние game-data, VFS, save profile, pointer lock, audio unlock | Обвязка/патч — **GPL-3.0**, с GPL notices и copyleft. Это не Godot-модуль и не game-data bundle: required archives, maps, campaign, commercial art и DLL должны поставляться отдельно и не включаться.[14][15] |
| **ReA2** | C/C++ восстановленные client/server/HAT/editor; ALM/resource/quest/scenario структуры | **Лицензия не объявлена** (`license=null`, root без LICENSE/COPYING/NOTICE): копирование, vendor и compile для проекта заблокированы без письменного разрешения правообладателя. Допустима лишь общая исследовательская ссылка и независимая clean-room реализация.[16][17] |
| **UnityAllods** | Unity/C# ALM reader, terrain/light/fog/blocking, A*/flood concepts, unit/item/structure models, shaders | **Лицензия не найдена** (`license=null`), включая source, checked-in `.alm`, spreadsheet и shaders. Не копировать. Разрешено изучать поведение и независимо написать GDScript-эквивалент на синтетических данных.[18][19] |
| **srvmgr** | Server-side quest/item/spell/shop/map-rotation идеи, но с A2 ABI, абсолютными адресами, x86 assembly и Windows API | **Заблокирован**: `license=null`, нет LICENSE/COPYING/NOTICE; в дереве есть неизвестные binaries/resources. Не vendor/compile. Только высокоуровневая clean-room идея после отдельного legal review.[20][21] |
| **igroglaz/a2** | Allods 2 multiplayer client/data/maps, UI references, `Road.alm` and loose graphics | **Лицензии нет** (`license=null`); на rom2.ru прямо сказано, что single-player campaign вырезана. Владелец отдельно разрешил private-local native use: внешний render карты и directional sprites, а также UI references остаются вне `res://`, Git и Web export. Это не даёт прав на публичную раздачу; MIT относится только к отдельному reader tooling.[7][22][23] |

### Итог по сценариям и картам

Ни один найденный проект не даёт свободно распространяемый пакет кампании Allods 1–2 для этого Godot-проекта. Удалось извлечь реальную карту `Road.alm` и игровой арт из community multiplayer-client snapshot для частного локального визуального слоя, но `a2` не содержит одиночной кампании. Диалоги, задания, trigger-схема и AI в текущей симуляции остаются синтетическими; карту нельзя выдавать за готовый сюжетный сценарий.[8][14][16][18][22][23]

**Нельзя включать в проект, Git, Web-export или публикацию:** `.res`, `.alm`, extracted/converted resources, original dialogue/scenario text, sprites/palettes, music, sound, video, EXE/DLL и decompiled/reassembled code без подходящей лицензии. Текущий владелец отдельно разрешил ограниченное native private-local чтение конкретных внешних файлов; это разрешение не превращает неизвестную лицензию в открытую и не позволяет раздавать копии. Публичный URL, GitHub fork, доступность ZIP или бесплатный клиент сами по себе не являются разрешением.[7][22][24]

**Можно использовать только вне проекта и локально:** уже имеющиеся private reference images/map/sprites в отдельном внешнем каталоге, пока владелец явно разрешает этот scope; внешний диагностический reader под MIT — с его собственным license notice. Для каждого игрового файла фиксируются источник и SHA-256, но это не заменяет лицензию. Неизвестный статус остаётся blocking для commit/package/distribution.[24]

## 3. Как выглядели оригинальные камера, управление и UI

### Камера и масштаб

Оригиналы показывали большую mission map, а не крупный character-centred экран: лес, поляны, дороги, воду, мосты, здания и множество маленьких юнитов одновременно. Миникарта обозначала всю миссию, рамкой показывала видимую область и различала дружественных/вражеских юнитов цветными квадратами.[2] Скриншоты подтверждают terrain-first композицию и компактных актёров; точный pixel-size спрайтов по веб-скриншотам объявлять нельзя из-за масштабирования.[3][4]

Камера была фиксированной overhead/oblique/isometric-like 2D, со скроллингом у края экрана. Быстрый вариант: удерживать левую кнопку мыши и доводить курсор до края.[2] Для проекта это означает: ортографический top-down допустим как современная адаптация, но в документации нужно прямо назвать его intentional reinterpretation, не «точной камерой Allods».

### Point-and-select и команды

Первичный retail manual описывает mouse-first модель: left-click по пустой земле — **Go**, по врагу — **Attack**, по предмету — **Pick up**, по входному зданию/объекту — **Use**. Герой выбирается кликом, группа — прямоугольным drag-select; enemies/NPC исключаются из такой группы. `Ctrl+1..9` сохраняют группу, цифры восстанавливают, `Alt+цифра` восстанавливает и центрирует, `Shift+click` меняет состав.[2]

Восемь команд toolbar: Attack, Move, Guard/Stop, Defend, Cast Spell, Swarm/attack-move, Stand Ground, Retreat. Контекстный курсор сообщал, какое действие произойдёт.[2] Community-документация сиквела подтверждает близкое M/A/G/D/C/S/T/R-управление, force move/attack, group selection и hotkeys, но это не первичный retail manual.[25][26]

### UI

Композиция была map-first: центральное поле, постоянная информационная область, minimap, portrait/attributes, inventory/equipment и нижняя/соседняя полоса быстрых действий. Manual описывает Info Window, переключение Tab, Spellbook, Backpack, Battle Screen Menu, portrait/attributes, health/mana bars и восемь команд toolbar; скриншот сиквела отчётливо показывает правый rail с minimap, слотами, портретом и текстом атрибутов.[2][4]

Практический вывод для этого проекта: сохранить плотность карты и читаемые силуэты, health/mana overlays, стабильный minimap, inspection/inventory rail, action bar и contextual cursor/target highlight. Сейчас приватный native прототип может использовать внешние оригинальные map/actor/UI bytes по явному разрешению владельца; публичные/Web варианты должны оставаться на проектных или лицензированных элементах.[7]

## 4. Практический план: настоящая orthographic top-down + click-to-move

Квадратная проекция, одинаковый масштаб камеры, круглое выделение, квадратный маркер цели, выбор из семи оригинальных map crops и ходовые циклы уже подключены. Остальное ниже — дальнейшие идеи, а не утверждения о готовой реализации.

1. **Зафиксировать адаптацию — сделано.** Документация обозначает: «исторически overhead/oblique/isometric-like; проект сознательно выбирает true orthographic top-down». Оригинальные map/sprite файлы читаются только внешним native private-local загрузчиком; селектор показывает семь карт и перезапускает тестовую миссию.

2. **Сохранить simulation как источник истины.** Не переносить управление в view. `simulation/` продолжает владеть fixed tick, occupancy, collision, pathfinding, ability range/LOS, AI, quest/trigger state, victory/defeat и campaign/save state. Click-to-move должен лишь выдавать существующую команду перемещения в клетку.

3. **Camera/presentation слой — сделано.** Мировая камера использует `Camera2D` без diamond-скью и без подмены координат симуляции; остаются zoom/pan/pinch и центрирование, а карта, collision и pathfinding работают в той же сетке.

4. **Экранный клик и клетка — основное управление сделано.** Выбор героя и click/tap по клетке используют существующее cell conversion/bounds и выдают move-команду симуляции; золотой destination marker показывает точную цель. Полная подсветка диапазона допустимых клеток остаётся дальнейшей задачей.

5. **Сохранить оригинальную функциональную семантику.** На выбранной цели: hostile = attack/Spark, adjacent NPC = Talk, usable object = Interact, item = Pick up. Добавить/сохранить contextual cursor, destination marker, selected-unit ring, path preview только как presentation; authoritative result приходит из fixed-tick simulation.

6. **Сохранить групповое управление как следующий слой.** Rectangle selection, `Shift` add/remove, numbered groups и `Alt+number` center — исторически уместные функции, но их добавлять после стабильного single-hero click-to-move. Они не должны ломать текущую party/campaign state.

7. **Развивать HUD с чёткой границей лицензий.** Центр оставить карте; справа — minimap/portrait/attributes/inventory; снизу — action bar. Использовать текущий CC BY UI pack с attribution. Оригинальные menu/inventory/spellbook references разрешены только через native-local loader; Web fallback остаётся проектным.

8. **Проверить native и Web раздельно.** Запустить существующие regression/localization/GUT/headless-smoke проверки; проверить native загрузку external map/sprite PNG и совпадение collision/decor клеток; убедиться, что Web/export не включает ни одного оригинального бинарного файла и использует синтетический fallback. Отдельно провести реальные iPhone/Safari/Android проверки, когда появится соответствующая среда. Private-local permission не является правом публичного распространения.

## 5. Решение аудита

**Сохранять и развивать:** текущие `simulation`, synthetic `mission_01.json`, GridMath/pathfinding/LOS, MissionView, InputRouter, persistence, localization, original/procedural art и CC BY UI с notices.

**Использовать как справку:** AgainROM/knowledge для терминов, форматов и поведения; `rageofmages/tools` — MIT reader во внешнем tooling-контуре; retail manual и screenshots — для функциональной композиции и управления.

**Не импортировать в проект и не вендорить:** оригинальные игровые данные/ассеты, карты, campaign text, binaries и decompiled/reassembled code из unknown-license репозиториев. Исключение — текущий явно разрешённый private-local workflow, который держит map/sprite/UI data вне Git-проекта и Web-export. MIT оставляется только на reader code; ни лицензия карты/артов, ни одиночная кампания этим не появляются. Синтетические mission rules, pathfinding и click-to-move сохраняются.

## References

[1] **Текущий README проекта:** [../README.md](../README.md) (локальная документация реализации и проверок).

[2] **Rage of Mages original English manual (MOCAGH PDF).** https://www.mocagh.org/miscgame/ragemages-manual.pdf

[3] **Old-Games.RU: Allods: The Seal of Mystery / Rage of Mages.** https://www.old-games.ru/game/156.html

[4] **Old-Games.RU: Rage of Mages II screenshot gallery.** https://www.old-games.ru/game/screenshots/713.html

[5] **PCGamingWiki: Rage of Mages 2: Necromancer.** https://www.pcgamingwiki.com/wiki/Rage_of_Mages_2:_Necromancer

[6] **Pixel UI Fantasy Free — heyheythere (CC BY 4.0).** https://heyheythere.itch.io/pixel-ui-fantasy-free

[7] **Происхождение материалов и правила приватных референсов:** [../PROVENANCE.md](../PROVENANCE.md).

[8] **AgainROM README.** https://raw.githubusercontent.com/againrom/againrom-engine/main/README.md

[9] **AgainROM GPL LICENSE.** https://raw.githubusercontent.com/againrom/againrom-engine/main/LICENSE

[10] **Rage of Mages tools README.** https://raw.githubusercontent.com/rageofmages/tools/master/README.md

[11] **Rage of Mages tools MIT LICENSE.** https://raw.githubusercontent.com/rageofmages/tools/master/LICENSE.md

[12] **AgainROM knowledge README.** https://raw.githubusercontent.com/againrom/againrom-knowledge/main/README.md

[13] **AgainROM knowledge LICENSE (CC BY 4.0) and LICENSE-CODE (Apache-2.0).** https://raw.githubusercontent.com/againrom/againrom-knowledge/main/LICENSE ; https://raw.githubusercontent.com/againrom/againrom-knowledge/main/LICENSE-CODE

[14] **Rage of Mages 1–2 Web Edition README.** https://raw.githubusercontent.com/Carter54git/Rage-of-Mages-1-2-ported-to-web/main/README.md

[15] **Rage of Mages 1–2 Web Edition LICENSE.** https://raw.githubusercontent.com/Carter54git/Rage-of-Mages-1-2-ported-to-web/main/LICENSE

[16] **ReA2 README.** https://raw.githubusercontent.com/Marisa-Chan/a2server_reassembly/main/README.md

[17] **ReA2 GitHub metadata (license=null).** https://api.github.com/repos/Marisa-Chan/a2server_reassembly

[18] **UnityAllods README.** https://raw.githubusercontent.com/jewalky/UnityAllods/master/README.md

[19] **UnityAllods GitHub metadata (license=null).** https://api.github.com/repos/jewalky/UnityAllods

[20] **srvmgr README.** https://raw.githubusercontent.com/igroglaz/srvmgr/dev/README.md

[21] **srvmgr GitHub metadata (license=null).** https://api.github.com/repos/igroglaz/srvmgr

[22] **rom2.ru — Download multiplayer game Rage of Mages 2.** https://rom2.ru/en/game/

[23] **igroglaz/a2 GitHub repository.** https://github.com/igroglaz/a2

[24] **Prior archive search and provenance findings (local research notes).** `/workspace/private-allods2-reference/archive-search-report.md`

[25] **ROM2 community controls documentation.** https://rom2.ru/en/controls/

[26] **ROM2 community hotkeys reference.** https://rom2.ru/en/hotkeys/

[27] **igroglaz/a2 English help text** (ESC/F1/F2/I/Q/B/Space): https://github.com/igroglaz/a2/blob/ccdc4229026e62082d1c65b946b576455703ed75/data/locale/en/help.txt

[28] **igroglaz/a2 English town help** (shop shelves, table, Buy/Sell, transferring items): https://github.com/igroglaz/a2/blob/ccdc4229026e62082d1c65b946b576455703ed75/data/locale/en/town.txt

[29] **igroglaz/a2 English interface strings** (Buy/Sell/Armor and settings labels): https://github.com/igroglaz/a2/blob/ccdc4229026e62082d1c65b946b576455703ed75/data/locale/en/main.txt ; https://github.com/igroglaz/a2/blob/ccdc4229026e62082d1c65b946b576455703ed75/data/locale/en/dialogs.txt

[30] **igroglaz/a2 original shop interface files** (`shopframe`, `shopinv`, `shoptable`, `shopmenu`, and armor highlight graphics): https://github.com/igroglaz/a2/tree/ccdc4229026e62082d1c65b946b576455703ed75/data/graphics/interface
