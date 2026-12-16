# Handoff Log (Claude Code → Antigravity)

Краткий журнал последних выполненных задач. Новые записи добавляются **сверху** (хранить не более 10 последних записей).

---

## 2026-12-16 — Волны А1–А3: герои 6/6, чудища 3/3, скелет Скайрона, кратер вулкана, слой символов

- **ID задачи:** `2026-12-16-01`
- **Статус git:** не закоммичено (вместе с задачами `2026-12-13-01`…`2026-12-14-01`); новые неотслеживаемые: `assets/PvP_Symbols.png`, листы `assets/art/characters/hero_{chuck,skairon,richard}_*`, `assets/art/monsters/monster_*_{idle,attack}.png`, `assets/art/world/`
- **Notion:** не трогали
- **Изменённые файлы:**
  - `assets/art/characters/` — Чак `idle 4 / run 6 / action 12 / hit 4`, Скайрон `idle 16 / action 16 / hit 4 / run_start·run·run_end 8+8+8`, Ричард `idle 16 / action 12 / hit 4 / leap 7`
  - `assets/art/monsters/` — `spider 10+4`, `ashborn 10+10`, `abyss_king 4+4` (кадр 384, как нарисовано)
  - `assets/art/world/` — `npc_skeleton_shadow_{spawn 8, idle 5, despawn 8}.png`, `obj_volcano_plume_idle.png` (16 × `256×192`, 891 КБ вместо 13 МБ)
  - `assets/PvP_Symbols.png` — копия `PvP_Symbols_2048x2979_v2.png` без пересжатия
  - `tools/pack_spritesheet.gd` — `--raw`, `--offset-y`, `--scale-mul`
  - `scripts/art_assets.gd` — `leap` в `SHEET_ANIMS`, `MONSTER_FPS`, `skeleton_frames()`, ступни `leap` по первому кадру
  - `scripts/hero_actor.gd` — `has_leap_move()`, `play_leap(land_time)`, `is_leaping()`, `set_leap_lift()`, состояние `LEAP`
  - `scripts/game_board.gd` — `_animate_leap` + `_route_point` (ходьба и телепорты Ричарда), живые скелеты в `_spawn_trap` / `_remove_trap`, `SymbolsOverlay`
  - `scripts/diorama_stage.gd` — чудища `AnimatedSprite2D` (`idle`, `attack` на `lunge`), посадка по нижней строке кадра, скелеты `_sync_skeletons`
  - `scripts/world_animator.gd` — слот `volcano_plume`: кадр `256×192`, 8 FPS
  - `tests/scenarios.gd` — `_t_wave_all` (28 проверок), поправлены 3 старые проверки под реальные листы чудищ
  - `docs/UI.md`, `docs/ART_AND_AUDIO.md`, `CLAUDE.md`, `scripts/build_info.gd`
- **Проверки:**
  - `--import` — без ошибок
  - `tests/scenarios.gd` — `675 / 675`, провалено `0`
  - `tests/autorun.gd --games=25` — `25 / 25`, `SCRIPT ERROR: 0`
  - `tests/autorun.gd --games=10 --ai` — `10 / 10`, `SCRIPT ERROR: 0`
  - Все листы в `characters/`, `monsters/`, `world/` не шире `4096 px` (проверяется в `_t_wave_all`)
- **Решения там, где спецификация молчала:**
  - Прыжок Ричарда идёт по самому маршруту (якорь по дробному индексу), дуга — подъём тела актёра: иначе диорама, считающая позицию по ближайшему отрезку маршрута, дёргалась бы. Приземление через `0.55 + 0.03·клеток` (до `0.70 с`), взлёт после приседа (30%).
  - `action` Ричарда (`800×800`, меч высоко над головой) упакован фигурой `0.8` от `idle` и опущен на 16 px: при размере `idle` клинок вылезал за кадр на 74 px. `leap` опущен на 14 px — ступни выравнивает `feet_leap` (по первому кадру, брызги льда не в счёт).
  - Остальные листы Чака, Скайрона и Ричарда упакованы через `--lock` к их `idle`: размер фигуры не прыгает между анимациями.
  - Кадры: Скайрон `run_start 0,2,4,6,9,11,13,15`, `run 16..30 через 2`, `run_end 32,34,36,38,40,43,45,47`; паук idle каждый 6-й из 60; пепельный idle `0,7,14,22,29,36,43,50,58,65`, атака `0,3,5,6,7,9,11,12,13,15`; скелет spawn `0..14 через 2`, idle `15..19`, despawn `20,22,23,25,26,28,29,31`; вулкан каждый 3-й из 48.
  - Позиция и размер слота вулкана (`539,150`, `300`) оставлены: на превью лавовое озеро ложится точно в кратер карты.
  - Скелет: на карте `0.32` (ступни чуть правее и позади центра клетки), на диораме `1.0` слева позади овала; Джокер остаётся значком.
- **Для ручной проверки / замечания:**
  - Превью: `assets/incoming/preview_wave_all_{map,volcano,dungeon,dio_spider,dio_ash,dio_abyss,dio_leap,dio_crows}.png`; старые `preview_diorama_*` удалены.
  - В `idle`-кадрах скелета у художника полупрозрачный дым вокруг фигуры — на жёлтой полке он виден буроватой дымкой.
  - Кадры атаки паука сильно различаются масштабом (рывок на зрителя) — так нарисовано.
  - `dice_gold` / `dice_ink` не трогали (следующее ТЗ `2026-12-16-02`).

---

## 2026-12-14 — Диорама только на время хода и 4 визуальных фикса

- **ID задачи:** `2026-12-14-01`
- **Статус git:** не закоммичено, вместе с предыдущими задачами (неотслеживаемые: `assets/art/characters/`, `assets/art/diorama/`, `assets/art/ui/ios/`, `export_presets.cfg`, `scripts/diorama_stage.gd`, `tools/build_ios_assets.gd`)
- **Notion:** не трогали
- **Изменённые файлы:**
  - `scripts/game_board.gd` — кнопка «Карта/Диорама» и `_diorama_pref` убраны; `_begin_diorama_action(focus_idx)` / `_end_diorama_action()` со счётчиком `_diorama_depth` и вуалью 0.18 с; `_execute_turn`, `_move_player_to` и атака чудища в `_end_turn` стали обёртками; карта в покое (`_prepare_turn_ui`, `start_new_game`); зум и сдвиг заблокированы на время хода; цвет имени в карточке игрока светлее (`lerp(WHITE, 0.35)`)
  - `scripts/diorama_stage.gd` — полка после всех плиток фона, `focus_player`, чудища на `0.15` высоты с контактной тенью, `HERO_LIFT = 20`
  - `scripts/hero_actor.gd` — `show_ground_ring` (на диораме кольца нет)
  - `scripts/ui/GameHUD.gd` — таймер по центру `-234..-150`, отступ от «Ход N»
  - `tests/scenarios.gd` — `_t_diorama` под автоматический режим (ход, артефакт на соперника, пропуск хода, порядок узлов); тест атаки чудища ранее переведён на `force_cinematic`
  - `docs/UI.md`, `CLAUDE.md`, `scripts/build_info.gd`
- **Проверки:**
  - `--import` — без ошибок
  - `tests/scenarios.gd` — `647 / 647`, провалено `0`
  - `tests/autorun.gd --games=25` — `25 / 25`, `SCRIPT ERROR: 0`
  - `tests/autorun.gd --games=10 --ai` — `10 / 10`, `SCRIPT ERROR: 0`
- **Решения там, где спецификация молчала:**
  - Ключи `hud.map_view` / `hud.diorama_view` оставлены в CSV неиспользуемыми.
  - Диорама включается в `_execute_turn` сразу при броске (не на пропуске хода), в `_move_player_to` (фокус на двигаемом игроке) и при атаке чудища в конце хода; `_ask_board_choice` по-прежнему временно открывает карту.
  - Таймер в шапке центрирован в своей зоне вместо левого выравнивания.
- **Для ручной проверки / замечания:**
  - Превью `assets/incoming/preview_diorama_{mountain,shared,lair,ash,abyss}.png` сняты с принудительно включённой диорамой (в покое игра показывает карту).
  - Тест движения соперника проверяет артефакт на общем треке; ветка Горы соперника отдельным тестом не покрыта (скрыта правилом «на Горе виден активный герой»).
  - Переход карта ↔ диорама сейчас вуалью 0.18 с без плавного пролёта камеры.

---

## 2026-12-14 — Крупный UI, читаемый темп, 2.5D диорама (вертикальный срез)

- **ID задачи:** `2026-12-13-02`
- **Статус git:** не закоммичено, вместе с `2026-12-11-02…04`, `2026-12-12-01`, `2026-12-13-01` (неотслеживаемые: `assets/art/characters/`, `assets/art/diorama/`, `assets/art/ui/ios/`, `export_presets.cfg`, `scripts/diorama_stage.gd`, `tools/build_ios_assets.gd`)
- **Notion:** не трогали
- **Изменённые файлы:**
  - `scripts/diorama_stage.gd` (новый) — `DioramaStage`: параллакс-фон, полка, клетки 0..90, герои, чудища, `RouteStrip`
  - `scripts/game_board.gd` — монтирование диорамы, кнопка «Карта»/«Диорама», автопереключение на карту при выборе клетки, `_wait_readable`, плашка события 32 px, `_dev_tools_enabled`
  - `scripts/ui_theme.gd`, `scripts/encyclopedia.gd` — крупные шрифты и карточки, колонка 1
  - `scripts/dice_overlay.gd` — кубик 164 px, длиннее вращение и удержание, пропуск тапом
  - `scripts/ui/GameHUD.gd` — `set_zoom_visible`
  - `assets/i18n/translations.csv` — `hud.map_view`, `hud.diorama_view`, `cell.start_short`
  - `tests/scenarios.gd` — `_t_ui_v2`, `_t_diorama`; в тесте атаки чудища включён `force_cinematic`
  - `docs/UI.md`, `CLAUDE.md`, `scripts/build_info.gd`
- **Проверки:**
  - `--import` — без ошибок
  - `tests/scenarios.gd` — `638 / 638`, провалено `0`
  - `tests/autorun.gd --games=25` — `25 / 25`, `SCRIPT ERROR: 0`
  - `tests/autorun.gd --games=10 --ai` — `10 / 10`, `SCRIPT ERROR: 0`
- **Решения там, где спецификация молчала:**
  - Финиш — по длине маршрута (клетка 90), а не 87 из ТЗ; клетка 33 — портал.
  - В headless по умолчанию остаётся карта (чтобы не ломать 603 старых теста), в окне диорама включается сама.
  - Герои на диораме — те же `HeroActor`: положение берётся из якоря `p.sprite` по ближайшему отрезку маршрута, поэтому работают все анимации и `_animate_*` без переписывания. `HERO_SCALE_MUL = 3.0` подобран по скриншоту (фигура ~230 ед. сцены).
  - Паузы `create_timer(0.6…1.0)` заменены на `_wait_readable`; текст для расчёта длины берётся из последнего `_push_event`. В `_fast_mode()` они мгновенны, поэтому тест «партия занята на время атаки» идёт с `force_cinematic`.
  - Pinch-to-zoom на диораме отключён (там зум фиксирован), на карте работает как раньше.
- **Для ручной проверки / замечания:**
  - Эффекты `CombatFX`, дым Джейн и искры Фатиха рисуются на карте и в диораме не видны (срез); анимации героев играют.
  - Выпад чудища — простой сдвиг спрайта. Проверьте ощущение темпа пауз на iPhone.
  - Переименование `config/name` в `PvP` (прошлая задача) меняет папку `user://` на `PvP`: старые настройки Mac остаются в `pvp`.
  - Скриншоты: `assets/incoming/preview_diorama_*.png`.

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

