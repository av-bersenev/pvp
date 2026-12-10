# Handoff Log (Claude Code → Antigravity)

Краткий журнал последних выполненных задач. Новые записи добавляются **сверху** (хранить не более 10 последних записей).

---

## 2026-12-10 — Меню ≡ и повторный показ итогов после конца партии

- **ID задачи:** `2026-12-10-06`
- **Статус git:** не закоммичено
- **Notion:** не трогали
- **Изменённые файлы:**
  - `scripts/game_board.gd` — `≡` активна после `game_over`, меню законченной партии, кнопка «Итоги», показ итогов после оконного автотеста
  - `assets/i18n/translations.csv` (+ `translations.{ru,en}.translation`) — `pause.summary`, `hud.results`
  - `tests/scenarios.gd` — `_t_post_game_controls`
  - `docs/UI.md`, `scripts/build_info.gd`
- **Проверки:**
  - `--import` — без ошибок
  - `tests/scenarios.gd` — `561 / 561`, `SCRIPT ERROR: 0`
  - `tests/autorun.gd --games=25` — `25 / 25`, нарушений `0`, `SCRIPT ERROR: 0`
  - `tests/autorun.gd --games=10 --ai` — `10 / 10`, нарушений `0`, `SCRIPT ERROR: 0`
  - оконный прогон кнопкой «автотест»: итоги открылись сами, после «Посмотреть поле» видны «Итоги» и активная `≡`
- **Решения там, где спецификация молчала:**
  - заголовок меню законченной партии — «Партия окончена», а не «Пауза».
- **Для ручной проверки / замечания:**
  - в меню законченной партии по ТЗ нет пункта «закрыть»: вернуться на поле можно через «Итоги матча» → «Посмотреть поле». Возможно, стоит добавить отдельный пункт;
  - `project.godot` изменён не этой задачей (похоже, пересохранён редактором: пропала строка `locale/fallback="en"` — это значение по умолчанию), оставлен как есть.

---

## 2026-12-10 — Локализация RU + EN («PvP: Portal to the Pit»)

- **ID задачи:** `2026-12-10-05`
- **Статус git:** не закоммичено (новые: `assets/i18n/`, `scripts/i18n.gd`, `scripts/i18n.gd.uid` — добавить в коммит)
- **Notion:** не трогали
- **Изменённые файлы:**
  - `assets/i18n/translations.csv` (+ `.import`, `translations.{ru,en}.translation`) — все тексты интерфейса, глоссарий из задачи
  - `scripts/i18n.gd` — `I18n.t`, множественное число, имя игрока
  - `project.godot` — `[internationalization]`, fallback `en`
  - `scripts/game_session.gd`, `settings_panel.gd` — настройка языка и переключатель
  - `scripts/game_board.gd`, `ui/GameHUD.gd`, `scenes/ui/GameHUD.tscn` — тексты, обновление на лету, подпись `StartMark` на клетке 0
  - `scripts/main_menu.gd`, `rules_guide.gd`, `encyclopedia.gd`, `save_manager.gd`, `dice_overlay.gd`, `ui_theme.gd`, `game_data.gd` — тексты через `I18n`
  - `scripts/bot_ai.gd` — разбор заголовков окон на любом языке
  - `tests/scenarios.gd` — `_t_localization`, RU зафиксирован в начале прогона
  - `docs/UI.md`, `CLAUDE.md`, `scripts/build_info.gd`
- **Проверки:**
  - `--import` — без ошибок
  - `tests/scenarios.gd` — `548 / 548`, `SCRIPT ERROR: 0`
  - `tests/autorun.gd --games=25` — `25 / 25`, нарушений `0`, `SCRIPT ERROR: 0`
  - `tests/autorun.gd --games=10 --ai` — `10 / 10`, нарушений `0`, `SCRIPT ERROR: 0`
- **Скриншоты** (1080×1920): `assets/incoming/preview_en_{menu,draft,board,victory}.png`
- **Решения там, где спецификация молчала:**
  - кегль `START` / `СТАРТ` уменьшается ниже 22, пока надпись не помещается в кружок (на 22–26 она выходила за край);
  - внутренний `base_name` («Синий Л») и формат сохранения не менялись, переводится только отображение;
  - `print()`-логи остались на русском;
  - уже записанные события ленты после смены языка остаются на прежнем.
- **Для ручной проверки / замечания:**
  - переключить язык из меню паузы посреди партии и против ИИ;
  - прочитать EN-тексты глазами: строки вне глоссария переведены мной;
  - язык «auto» на iOS / Android проверить на устройстве.

---

## 2026-12-10 — Встроенный шрифт PT Serif вместо системного

- **ID задачи:** `2026-12-10-04`
- **Статус git:** не закоммичено (`assets/fonts/` — неотслеживаемая папка, добавить в коммит)
- **Notion:** не трогали
- **Изменённые файлы:**
  - `scripts/ui_theme.gd` — `FontVariation` поверх PT Serif с подстановками для символов и эмодзи
  - `tools/build_hud_theme.gd`, `assets/ui/hud_theme.tres` — то же в теме HUD
  - `scripts/highlight_layer.gd` — подписи подсветки клеток тоже PT Serif (были на шрифте движка)
  - `tests/scenarios.gd` — `_t_bundled_font`
  - `docs/UI.md`, `CLAUDE.md`, `scripts/build_info.gd`
- **Проверки:**
  - `--import` — без ошибок; `build_hud_theme.gd` — `OK`
  - `tests/scenarios.gd` — `506 / 506`, `SCRIPT ERROR: 0`
  - `tests/autorun.gd --games=25` — `25 / 25`, нарушений `0`, `SCRIPT ERROR: 0`
  - `tests/autorun.gd --games=10 --ai` — `10 / 10`, нарушений `0`, `SCRIPT ERROR: 0`
- **Скриншоты** (1080×1920): `assets/incoming/preview_font_{menu,hud,victory}.png`
- **Вёрстка:** правки не понадобились, адаптивные проверки 16:9 / 19.5:9 / 20:9 прошли.
- **Для ручной проверки / замечания:**
  - стрелки, ▲ ▼ ♥ и 🎲 проверены только на macOS; на iOS и Android нужна проверка на устройстве;
  - `OFL.txt` — не ресурс Godot и по умолчанию в экспорт не попадает: при настройке экспорта добавить `assets/fonts/OFL.txt` в include filter или показать лицензию в игре.

---

## 2026-12-10 — Баланс: «Сокровища Подземелья (33+)» и 3 заряда Книги заклинаний

- **ID задачи:** `2026-12-10-03`
- **Статус git:** не закоммичено
- **Notion:** не трогали
- **Изменённые файлы:**
  - `scripts/game_data.gd` — `dungeon_only` у Сапог и Чар, Книга — 3 заряда, описания
  - `scripts/game_board.gd` — `_artifact_pool()`, `allow_dungeon` у выбора артефакта, случайный драфт, «Рекомендуемый»
  - `scripts/ui_theme.gd`, `scripts/encyclopedia.gd` — метка «Подземелье (33+)»
  - `tests/scenarios.gd` — `_t_dungeon_only`, обновлены проверки зарядов и клетки 30
  - `docs/RULES.md`, `docs/ARTIFACTS.md`, `docs/UI.md`, `CLAUDE.md`, `scripts/build_info.gd`
- **Проверки:**
  - `--import` — без ошибок
  - `tests/scenarios.gd` — `498 / 498`, `SCRIPT ERROR: 0`
  - `tests/autorun.gd --games=25` — `25 / 25`, нарушений `0`, `SCRIPT ERROR: 0`
  - `tests/autorun.gd --games=10 --ai` — `10 / 10`, нарушений `0`, `SCRIPT ERROR: 0`
  - `tests/autorun.gd --games=10 --ai --novice` — `10 / 10`, нарушений `0`, `SCRIPT ERROR: 0`
- **Решения сверх ТЗ:** пул проверяется по клетке героя в момент выбора (поединок на клетке 30 может перенести за Портал — там открываются уже подземные карты); «Рекомендуемый» берёт только из показанных в окне; восстановленные старые сейвы сохраняют свои заряды Книги.
- **Для ручной проверки / замечания:** эффект патча на винрейт не измерен — нужен прогон `--games=500`; боты берут Сапоги и Чары на Портале почти в каждой партии (25 из 25 в прогоне на 25 партий).

---

## 2026-12-10 — Онбординг новичка и кнопка «Рекомендуемый» на стартовом артефакте

- **ID задачи:** `2026-12-10-02`
- **Статус git:** не закоммичено
- **Notion:** не трогали
- **Изменённые файлы:**
  - `scripts/game_board.gd` — кнопка `draft_recommend_button`, подсказки первой партии, пауза таймера (`_timer_running` переименован в `_should_tick_turn_timer`)
  - `scripts/game_session.gd` — `onboarding_done` в настройках
  - `scripts/settings_panel.gd` — «Подсказки для новичков: вкл./выкл.»
  - `tests/scenarios.gd` — `_t_onboarding`
  - `docs/UI.md`, `CLAUDE.md`, `scripts/build_info.gd`
- **Проверки:**
  - `--import` — без ошибок
  - `tests/scenarios.gd` — `486 / 486`, `SCRIPT ERROR: 0`
  - `tests/autorun.gd --games=25` — `25 / 25`, нарушений `0`, `SCRIPT ERROR: 0`
  - `tests/autorun.gd --games=10 --ai` — `10 / 10`, нарушений `0`, `SCRIPT ERROR: 0`
- **Скриншот** (1080×2340): `assets/incoming/preview_onboarding.png`
- **Решения сверх ТЗ:**
  - если игрок не нажал «Понятно», а просто пошёл дальше, плашка убирается; для 3 / 3 это тоже завершает обучение (иначе подсказки повторялись бы каждую партию);
  - плашка прячется под окнами выбора и экраном победы, подсказка логова убирается после выхода из логова;
  - выключение подсказок в настройках из паузы убирает их сразу, включение показывает шаги заново;
  - «Рекомендуемый» виден и при выключенных подсказках (приписка в подзаголовке — только при включённых).
- **Для ручной проверки / замечания к ТЗ:**
  - в «2 игрока» счётчик ходов людей общий: 2 / 3 видит первый игрок, 3 / 3 — второй на своём первом ходу;
  - у кого уже есть настройки без `onboarding_done`, увидят подсказки один раз (дефолт `false` по ТЗ).

---

## 2026-12-10 — Сложность ИИ («Новичок» / «Опытный») и расширенный экран «ПОБЕДА»

- **ID задачи:** `2026-12-10-01`
- **Статус git:** не закоммичено
- **Notion:** не трогали
- **Изменённые файлы:**
  - `scripts/game_board.gd` — `match_stats` и счётчики, новый экран победы, `ai_difficulty` (сессия, сейв, чип, окно сведений)
  - `scripts/bot_ai.gd` — `is_novice` и мягкие решения «Новичка»; «Опытный» без изменений
  - `scripts/game_session.gd` — `AI_NOVICE` / `AI_EXPERIENCED`, `ai_difficulty` в настройках
  - `scripts/main_menu.gd` — окно «Сложность ИИ»
  - `scripts/save_manager.gd` — сложность в сводке «Продолжить»
  - `tests/autorun.gd` — `--novice`, сложность в заголовке
  - `tests/scenarios.gd` — `_t_victory_screen`, `_t_ai_difficulty`
  - `docs/UI.md`, `CLAUDE.md`, `scripts/build_info.gd`
- **Проверки:**
  - `--import` — без ошибок
  - `tests/scenarios.gd` — `465 / 465`, `SCRIPT ERROR: 0`
  - `tests/autorun.gd --games=25` — `25 / 25`, нарушений `0`, `SCRIPT ERROR: 0`
  - `tests/autorun.gd --games=10 --ai` — `10 / 10`, нарушений `0`, `SCRIPT ERROR: 0`
  - `tests/autorun.gd --games=10 --ai --novice` — `10 / 10`, нарушений `0`, `SCRIPT ERROR: 0`
- **Скриншоты** (1080×2340): `assets/incoming/preview_ai_difficulty.png`, `preview_victory_stats.png`
- **Решения сверх ТЗ:** «ходов» склоняется (`за 34 хода`); счётчик ходов — общий для обоих игроков; применение силы, отменённое Щитом героя, считается (кроме переброса Фатиха — по ТЗ только успешный); у «Новичка», не решившегося бежать из логова, артефакты передвижения себя в этот раз не играются; порядок кнопок сложности — «Новичок», «Опытный», оба золотые.
- **Для ручной проверки:** насколько «Новичок» ощущается мягче живым игроком (10 партий бот на бот этого не показывают: оба бота играют на одной сложности); кнопки «Реванш» и «В главное меню» на устройстве; в карточке бота чипы переносятся на вторую строку.

---

## 2026-12-09 — Живая карта (WorldAnimator), анимация чудищ и автозагрузчик Волны А3

- **ID задачи:** `2026-12-09-04`
- **Статус git:** не закоммичено
- **Notion:** не трогали
- **Изменённые файлы:**
  - `scripts/world_animator.gd` — `WorldAnimator`: атмосфера (портал, вулкан, камни, блики, пыль, логова), чудища (дыхание, attack), слоты Волны А3 (`WORLD_SLOTS`), `trigger_prop`, `try_tap_minion`
  - `scripts/art_assets.gd` — `monster_frames()`, `world_texture()`, подменяемые `monsters_dir` / `world_dir`
  - `scripts/game_board.gd` — монтаж аниматора, выпад чудища через него, тап по миньону, ловушки и кубок финиша из спрайтов при наличии файлов, триггеры механизмов при телепорте/отбрасывании, заголовок дуэли
  - `scripts/dice_overlay.gd` — параметр `title` у `show_duel_roll` («Поединок веры»)
  - `tools/pack_spritesheet.gd` — единый масштаб кадров (`--uniform-scale` по умолчанию для `bottom`, `--no-uniform-scale`)
  - `tests/scenarios.gd` — `_t_world_animator`
  - `docs/UI.md`, `CLAUDE.md`, `scripts/build_info.gd`
- **Проверки:**
  - `--import` — без ошибок
  - `tests/scenarios.gd` — `432 / 432`, `SCRIPT ERROR: 0`
  - `tests/autorun.gd --games=25` — `25 / 25`, нарушений `0`, `SCRIPT ERROR: 0`
  - `tests/autorun.gd --games=10 --ai` — `10 / 10`, нарушений `0`, `SCRIPT ERROR: 0`
- **Скриншот** (1080×2340): `assets/incoming/preview_world_fx.png`
- **Решения сверх ТЗ:** координаты слотов А3 выбраны по самой `PvP_Map.png`, а не пересчётом с `PvP_Mountain_Objects_With_Volcano.png`: раскладка того файла старая (1358×1158) и не совпадает с новой картой, поэтому позиции приблизительные и правятся в таблице `WORLD_SLOTS`; `WorldAnimator` — узел перед `DungeonMonsters`, `MapProps` вынесен соседом сразу после чудищ (иначе слои нельзя чередовать); вихрь на 33 рисуется под кружком клетки.
- **Для ручной проверки:** живой вид атмосферы (в headless не рисуется), расстановка слотов при появлении настоящих спрайтов Волны А3.

---

## 2026-12-09 — Живые герои (HeroActor), эффекты, кубик d6 и упаковщик спрайтов

- **ID задачи:** `2026-12-09-03`
- **Статус git:** не закоммичено
- **Notion:** не трогали
- **Изменённые файлы:**
  - `scripts/hero_actor.gd` — `HeroActor`: покадровый режим и fallback-медальон с портретом, дыхание/бег/действие/удар, ауры, портал и телепорт
  - `scripts/combat_fx.gd` — слой `CombatVFXLayer` (вспышки, кольца, лучи, молния, пыль, спираль, салют)
  - `scripts/dice_overlay.gd` — анимация кубика основного броска и дуэлей
  - `scripts/art_assets.gd` — `hero_frames()` (`SpriteFrames` из листов, подмена папки для тестов)
  - `scripts/game_board.gd` — актёры вместо видимых фишек (`_make_actor`, `_sync_actors`), хореография бега/портала/чудищ/ловушек/сил/стрел/победы, вызовы кубика
  - `tools/pack_spritesheet.gd` — упаковщик спрайт-листов
  - `tests/scenarios.gd` — `_t_hero_actor_and_fx`
  - `docs/UI.md`, `CLAUDE.md`, `scripts/build_info.gd` (штамп)
- **Проверки:**
  - `--import` — без ошибок
  - `tests/scenarios.gd` — `416 / 416`, `SCRIPT ERROR: 0`
  - `tests/autorun.gd --games=25` — `25 / 25`, нарушений `0`, `SCRIPT ERROR: 0`
  - `tests/autorun.gd --games=10 --ai` — `10 / 10`, нарушений `0`, `SCRIPT ERROR: 0`
  - `pack_spritesheet.gd` на сетке 2×2 (из теста и вручную) — код `0`, `1024×256` RGBA
- **Скриншоты** (1080×2340, `assets/incoming/`): `preview_actors_board.png`, `preview_dice_roll.png`
- **Решения сверх ТЗ:** `Player1/2` оставлены невидимыми якорями (позиции, раскладка пары, тап, тесты не менялись); актёр зеркалит только спрайт-режим, медальон не отражается; в `show_duel_roll` ничья показывается на каждой перебрасываемой паре; штамп сборки обновлён на `2026.12.09-4413e1`.
- **Для ручной проверки:** вид героев и эффектов в живой партии (в headless все анимации отключены); поведение с настоящими листами, когда друг положит их в `assets/art/characters/`; шоу портала и выпады чудищ.

---

## 2026-12-09 — Единая карта PvP_Map.png + PvP_Cells.png

- **ID задачи:** `2026-12-09-02`
- **Статус git:** не закоммичено (вместе с `2026-12-09-01`)
- **Notion:** не трогали
- **Изменённые файлы:**
  - `tools/place_cells.gd` — новый инструмент: ищет 121 кружок на `PvP_Cells.png`, расставляет 91 маркер (`--check` только сверяет)
  - `scenes/game_board.tscn` — `WorldMap` + `WorldCellsLayer` вместо четырёх слоёв, новые координаты маркеров, Король бездны сдвинут в яму (525, 1486)
  - `scenes/ui/GameHUD.tscn` — `BoardPreview` с одной картинкой; `scripts/main_menu.gd` — фон `PvP_Map.png`
  - `scripts/game_board.gd` — `WORLD_W`, `TOTAL_H`, `MOUNTAIN_H`, `DUNGEON_H`, `START_OVERHANG`, зоны камеры
  - `tests/scenarios.gd` — `_t_world_map`, обновлены имена узлов
  - `docs/BOARD.md`, `docs/UI.md`, `CLAUDE.md`
  - `assets/PvP_Map.png(.import)`, `assets/PvP_Cells.png(.import)` — новые файлы, ещё не в git
- **Проверки:**
  - `--import` — без ошибок
  - `place_cells.gd -- --check` — 121 кружок, привязаны без дублей, расхождений `0`, код `0`
  - `tests/scenarios.gd` — `393 / 393`, `SCRIPT ERROR: 0`
  - `tests/autorun.gd --games=25` — `25 / 25`, нарушений `0`, `SCRIPT ERROR: 0`
  - `tests/autorun.gd --games=10 --ai` — `10 / 10`, нарушений `0`, `SCRIPT ERROR: 0`
- **Скриншоты** (1080×2340, в `assets/incoming/`): `preview_new_map_all.png`, `preview_new_map_dungeon.png`, `preview_new_map_menu.png`
- **Решения сверх ТЗ:** зона «Гора» в `_zone_rect` на `START_OVERHANG = 24` выше стыка, чтобы «СТАРТ» был виден целиком; Паук и Пепельный остались на прежних позициях (уже попадают в проёмы), сдвинут только Король бездны; старый `tools/place_cells.py` не удалён, но устарел (работает со старыми слоями).
- **Для ручной проверки:** посадка трёх чудищ на логова; правые клетки `19–22` (столбик справа вверху) — привязаны к своим кружкам; старые файлы карт на месте.

---

## 2026-12-09 — Метка сборки, Отравленная стрела + тост пропуска, Двойной дракон и Книга в инвентарь, порядок клетки 30

- **ID задачи:** `2026-12-09-01`
- **Статус git:** не закоммичено
- **Notion:** не трогали
- **Изменённые файлы:**
  - `scripts/build_info.gd`, `tools/stamp_build.sh` — штамп сборки; `scripts/game_session.gd` (`build_stamp()`), `scripts/main_menu.gd` — строка `build ...`
  - `scripts/game_data.gd` — `double_dragon` и `spellbook` теперь `use: ["turn"]`
  - `scripts/game_board.gd` — убран `_post_roll_artifacts`; флаги `double_next_roll` / `advantage_next_roll` (бросок, чипы, подсветка, сейв, Сфера, подсказки); многозарядное списание; `_show_skip_toast`; порядок эффектов в `_cell_info` клетки 30
  - `scripts/bot_ai.gd`, `scripts/ui_theme.gd`, `scripts/rules_guide.gd` — убраны окно после броска и метка `after_roll`
  - `tests/scenarios.gd` — обновлены тесты Амулета и Книги, новые `_t_poison_arrow`, `_t_cell_30`, `_t_build_stamp`
  - `docs/RULES.md`, `ARTIFACTS.md`, `BOARD.md`, `UI.md`, `CLAUDE.md`
- **Проверки:**
  - `--import` — без ошибок
  - `tests/scenarios.gd` — `388 / 388`, `SCRIPT ERROR: 0`
  - `tests/autorun.gd --games=25` — `25 / 25`, нарушений `0`, `SCRIPT ERROR: 0`
  - `tests/autorun.gd --games=10 --ai` — `10 / 10`, нарушений `0`, `SCRIPT ERROR: 0`
  - `tools/stamp_build.sh` — выдал `build 2026.12.09-e90bc4`, `build_info.gd` корректен
- **Решения сверх ТЗ:** хеш в штампе 6 знаков; тост пропуска — `AUTO_SKIP_PAUSE` увеличен до 1.05 с; сквозной тест клетки 30 отвечает на окно выбора сигналом `_modal_selected` (в режиме человека окно ждёт ввода).
- **Для ручной проверки:** вид тоста пропуска на устройстве (в headless он не показывается); строка `build` в меню на 16:9 / 19.5:9 / 20:9 (`_t_responsive_ui` проходит); в `git status` есть чужие правки `docs/ART_AND_AUDIO.md` и `docs/ANIMATION_MAP.md` — не мои.

---
