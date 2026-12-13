# Handoff Log (Claude Code → Antigravity)

Краткий журнал последних выполненных задач. Новые записи добавляются **сверху** (хранить не более 10 последних записей).

---

## 2026-12-13 — Чистка старых карт, iOS-экспорт, pinch-to-zoom

- **ID задачи:** `2026-12-13-01`
- **Статус git:** не закоммичено, вместе с `2026-12-11-02…04` и `2026-12-12-01` (неотслеживаемые: `assets/art/characters/`, `assets/art/ui/ios/`, `export_presets.cfg`, `tools/build_ios_assets.gd`)
- **Notion:** не трогали
- **Изменённые файлы:**
  - удалены `assets/board.png`, `PvP_Dungeon_*`, `PvP_Mountain_Refined`, `PvP_Mountain_Cells_Upright` (с `.import`) и `tools/place_cells.py`
  - `tools/build_ios_assets.gd` + `assets/art/ui/ios/` — 13 иконок RGB8 без альфы и `launch_logo.png` (512×512 RGBA)
  - `export_presets.cfg` — пресет iOS; `.gitignore` — `build/`; `project.godot` — `config/name="PvP"`
  - `scripts/game_board.gd` — pinch-to-zoom, `_dev_tools_enabled()`, кнопка автотеста скрыта в Release
  - `tests/scenarios.gd` — `_t_ios_readiness`
  - `docs/UI.md`, `CLAUDE.md`, `scripts/build_info.gd`
- **Проверки:**
  - `--import` — без ошибок
  - `tests/scenarios.gd` — `603 / 603`, провалено `0`
  - `tests/autorun.gd --games=25` — `25 / 25`, `SCRIPT ERROR: 0`
  - `tests/autorun.gd --games=10 --ai` — `10 / 10`, `SCRIPT ERROR: 0`
- **Решения там, где спецификация молчала:**
  - Имена опций пресета взяты из строк бинарника Godot 4.7.2 (в нём нет `portrait=` и `use_launch_screen_storyboard`; ориентация берётся из `project.godot`, `orientation=1` уже стоит). Добавлены `icon_114` и `icon_1024` под ключи `notification_114x114` / `icons/icon_1024x1024`; `application/min_ios_version="13.0"`.
  - `_build_game_hud()` в коде нет: видимость кнопки задана рядом с её стилем в HUD.
  - `tools/stamp_build.sh` не запустился (git блокирует неподписанная лицензия Xcode: `sudo xcodebuild -license`), штамп выставлен вручную `2026.12.13-9e4cc3`.
- **Для ручной проверки / замечания:**
  - Пинч проверен только синтетическими событиями, на iPhone 12 посмотрите живьём.
  - Перед экспортом примите лицензию Xcode; значения `export_method_*` в пресете — дефолты Godot, в Xcode выберите свой Personal Team.

---

## 2026-12-12 — Анимации Фатиха (полёт) и cast Джейн

- **ID задачи:** `2026-12-12-01`
- **Статус git:** не закоммичено, вместе с `2026-12-11-02…04` (`assets/art/characters/` — неотслеживаемая папка, добавить в коммит)
- **Notion:** не трогали
- **Изменённые файлы:**
  - `assets/art/characters/` — `hero_fatih_{idle(12),run_start(5),run(6),run_end(6),action(4),hit(4)}.png`, `hero_jane_cast.png` (14 кадров); все `≤ 4096×256` RGBA
  - `scripts/art_assets.gd` — `cast`, `run_start`, `run_end`; idle от 10 кадров — 8 FPS; `feet_*` полёта = `feet_idle`
  - `scripts/hero_actor.gd` — `has_flight_move()`, `play_run_start()`, `play_run_end()`, `play_cast()`
  - `scripts/game_board.gd` — `_animate_flight`; `play_cast()` при артефакте и победе; `play_action()` Фатиха при переброссе
  - `tests/scenarios.gd` — листы Фатиха, полёт, `cast` Джейн
  - `docs/UI.md`, `CLAUDE.md`, `scripts/build_info.gd`
- **Проверки:**
  - `--import` — без ошибок
  - `tests/scenarios.gd` — `589 / 589`, провалено `0`
  - `tests/autorun.gd --games=25` — `25 / 25`, нарушений `0`, `SCRIPT ERROR: 0`
  - `tests/autorun.gd --games=10 --ai` — `10 / 10`, нарушений `0`, `SCRIPT ERROR: 0`
- **Решения там, где спецификация молчала:**
  - Печать Фатиха упаковалась жёстким `--match` без обрезки (проверено глазами), `--uniform-scale` не понадобился.
  - Полёт: 0,16 с на клетку, как у ходьбы; поворот `set_facing` на разворотах маршрута.
- **Для ручной проверки / замечания:**
  - Превью: `assets/incoming/preview_fatih_flight.png`, `preview_jane_cast.png`.
  - У `cast` Джейн нижний пиксель кадра ниже обычной линии ступней (руническая подсветка), `_align_feet` слегка поднимает её на этой анимации — оцените вживую.

---

## 2026-12-11 — Темп дымового телепорта и печати Джейн

- **ID задачи:** `2026-12-11-04`
- **Статус git:** не закоммичено, вместе с `2026-12-11-02` и `-03` (`assets/art/characters/` — неотслеживаемая папка, добавить в коммит)
- **Notion:** не трогали
- **Изменённые файлы:**
  - `tools/pack_spritesheet.gd` — `--indices`
  - `assets/art/characters/` — `hero_jane_blink_out` (9 кадров), `hero_jane_blink_in` (6)
  - `scripts/art_assets.gd` — `blink_out` 22 FPS, `blink_in` 20, длинное действие 20
  - `scripts/game_board.gd` — убрана пауза между фазами телепорта
  - `tests/scenarios.gd`, `docs/UI.md`, `CLAUDE.md`, `scripts/build_info.gd`
- **Проверки:**
  - `--import` — без ошибок
  - `tests/scenarios.gd` — `578 / 578`, `SCRIPT ERROR: 0`
  - `tests/autorun.gd --games=25` — `25 / 25`, нарушений `0`, `SCRIPT ERROR: 0`
  - `tests/autorun.gd --games=10 --ai` — `10 / 10`, нарушений `0`, `SCRIPT ERROR: 0`
  - оконный замер на `1x` (`time_scale 0.8`): телепорт `903 / 912 / 905 мс` (на 1, 5 и 6 клеток)
- **Решения там, где спецификация молчала:**
  - `--ref` в упаковщике — номер опорного кадра сетки, эталон задаётся `--match`; использованы `--match=…hero_jane_idle.png --ref=0` (в ТЗ путь стоял в `--ref`).
- **Для ручной проверки / замечания:**
  - оценить плавность вживую: кадры без дублей, переходы между позами стали резче.

---

## 2026-12-11 — Дымовой телепорт и печать Джейн, анимации медленнее на 20%

- **ID задачи:** `2026-12-11-03`
- **Статус git:** не закоммичено, вместе с `2026-12-11-02` (`assets/art/characters/` — неотслеживаемая папка, добавить в коммит)
- **Notion:** не трогали
- **Изменённые файлы:**
  - `tools/pack_spritesheet.gd` — `--range`, `--lock --match --ref`
  - `assets/art/characters/` — `hero_jane_blink_out` (15), `hero_jane_blink_in` (7), `hero_jane_action` (16); `hero_jane_run.png` удалён
  - `scripts/art_assets.gd`, `hero_actor.gd` — новые анимации, `has_blink_move`, `play_blink_out/in`
  - `scripts/game_board.gd` — `_animate_blink`, темп через `_apply_anim_speed`
  - `scripts/game_session.gd` — `BASE_ANIM_SCALE = 0.8`
  - `tests/scenarios.gd`, `docs/UI.md`, `CLAUDE.md`, `scripts/build_info.gd`
- **Проверки:**
  - `--import` — без ошибок
  - `tests/scenarios.gd` — `578 / 578`, `SCRIPT ERROR: 0`
  - `tests/autorun.gd --games=25` — `25 / 25`, нарушений `0`, `SCRIPT ERROR: 0`
  - `tests/autorun.gd --games=10 --ai` — `10 / 10`, нарушений `0`, `SCRIPT ERROR: 0`
  - оконный ход Джейн на 2 клетки: ~1,6 с, герой виден в `idle`
- **Скриншоты** (1080×1920): `assets/incoming/preview_jane_{smoke,seal}.png`
- **Решения там, где спецификация молчала:**
  - кадры упакованы одним преобразованием на всю сетку (`--lock`): обрезка и центрирование каждого кадра по отдельности заставляли бы фигуру прыгать. Рост и ступни стойки подогнаны под `idle`, всё помещается в 256×256;
  - цвет умножается на альфу перед уменьшением, чтобы у дыма не было цветной каймы;
  - `AUTO_TEST_SPEED` (кнопка «автотест») не замедлялся.
- **Для ручной проверки / замечания:**
  - посмотреть телепорт вживую: ~1,6 с на любой ход, в том числе на 1 клетку;
  - камера во время телепорта следует так же, как раньше при беге; проверить дальние прыжки;
  - `docs/ANIMATION_MAP.md` и `ART_AND_AUDIO.md` не обновлялись (по ТЗ — на приёмке).

---

## 2026-12-11 — Спрайты Чарли и Джейн: размер, посадка на землю, шаг без `run`

- **ID задачи:** `2026-12-11-02`
- **Статус git:** не закоммичено (`assets/art/characters/` — неотслеживаемая папка, добавить в коммит)
- **Notion:** не трогали
- **Изменённые файлы:**
  - `scripts/hero_actor.gd` — `SPRITE_SCALE 0.42`, `GROUND_Y` / `FEET_Y`, тень, кольцо и ауры под новый рост, подскоки без листа `run`
  - `scripts/art_assets.gd` — нижний край фигуры для каждой анимации
  - `tests/scenarios.gd` — медальон проверяется на пустой папке листов; реальные листы и посадка ступней
  - `docs/UI.md`, `scripts/build_info.gd`
- **Проверки:**
  - `--import` — без ошибок
  - `tests/scenarios.gd` — `569 / 569`, `SCRIPT ERROR: 0`
  - `tests/autorun.gd --games=25` — `25 / 25`, нарушений `0`, `SCRIPT ERROR: 0`
  - `tests/autorun.gd --games=10 --ai` — `10 / 10`, нарушений `0`, `SCRIPT ERROR: 0`
- **Скриншоты** (1080×1920): `assets/incoming/preview_heroes_v2_{mountain,closeup}.png`
- **Расхождение с ТЗ (для художника):** ступни не на 90% кадра у части листов. Низ фигуры (строка из 256, норма ≈ 230): Чарли idle `207`, hit `214`, action `230`; Джейн `227–230`. Из-за этого Чарли «парил» даже с `FEET_Y`.
- **Решение:** кадр автоматически опускается на разницу (по самой нижней точке всей полосы, прыжки внутри анимации сохраняются). После перепаковки листов поправка станет нулевой; арт не менялся.
- **Для ручной проверки / замечания:**
  - подскоки Чарли при движении на скриншотах не видны — посмотреть вживую;
  - тонкий хвост или оружие ниже ступней в будущих листах поправка примет за ступни.

---

## 2026-12-11 — Автосохранение удаляется при любом окончании партии

- **ID задачи:** `2026-12-11-01`
- **Статус git:** не закоммичено
- **Notion:** не трогали
- **Изменённые файлы:**
  - `scripts/game_board.gd` — при победе `SaveManager.delete()` без проверки автотеста; `_save_before_menu()` для меню `≡`, драфта и экрана итогов
  - `tests/scenarios.gd` — победа под автотестом и выход из законченной партии не оставляют сохранения
  - `docs/UI.md`, `scripts/build_info.gd`
- **Проверки:**
  - `--import` — без ошибок
  - `tests/scenarios.gd` — `565 / 565`, `SCRIPT ERROR: 0`
  - `tests/autorun.gd --games=25` — `25 / 25`, нарушений `0`, `SCRIPT ERROR: 0`
  - `tests/autorun.gd --games=10 --ai` — `10 / 10`, нарушений `0`, `SCRIPT ERROR: 0`
- **Решения там, где спецификация молчала:**
  - логика выхода в меню вынесена в один хелпер `_save_before_menu()`; сам переход между сценами тестом не проверяется.
- **Для ручной проверки / замечания:**
  - начать партию вручную, доиграть кнопкой «автотест», выйти в меню — «Продолжить партию» быть не должно;
  - если «Продолжить» уже висит от прошлого плейтеста, этот старый файл сам не исчезнет: удалить его через настройки.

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

