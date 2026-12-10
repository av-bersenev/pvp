# Handoff Log (Claude Code → Antigravity)

Краткий журнал последних выполненных задач. Новые записи добавляются **сверху** (хранить не более 10 последних записей).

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

## 2026-12-08 — Три чудища в логовах, энциклопедии и окне атаки

- **ID задачи:** `2026-12-08-04`
- **Статус git:** не закоммичено (вместе с `2026-12-08-02` и `-03`)
- **Notion:** не трогали
- **Изменённые файлы:**
  - `assets/art/monsters/` — три PNG 512×512 RGBA без изменений (≈ 0,74 МБ)
  - `scripts/art_assets.gd` — `monster_icon()`
  - `scenes/game_board.tscn` — слой `DungeonMonsters`
  - `scripts/game_board.gd` — картинка в шапке окна атаки (`header_art` у `_ask_modal`)
  - `scripts/ui_theme.gd`, `scripts/encyclopedia.gd` — картинки с подложкой в карточках
  - `tests/scenarios.gd`, `docs/UI.md`, `CLAUDE.md`
- **Проверки:**
  - `--import` — без ошибок
  - `tests/scenarios.gd` — `362 / 362`, `SCRIPT ERROR: 0`
  - `tests/autorun.gd --games=25` — `25 / 25`, нарушений `0`, `SCRIPT ERROR: 0`
  - `tests/autorun.gd --games=10 --ai` — `10 / 10`, нарушений `0`, `SCRIPT ERROR: 0`
- **Скриншоты (19.5:9), в `assets/incoming/`:** `preview_monsters_dungeon.png`, `preview_monsters_encyclopedia.png`, `preview_monsters_attack.png`
- **Решения сверх ТЗ:**
  - Нижний срез Короля Бездны опущен к ближней кромке ямы, чтобы он «вылезал» из неё.
- **На проверку вручную:**
  - Окно атаки без прокрутки занимает всю высоту, под кнопками пусто (так было и до картинки).

---

## 2026-12-08 — Портреты героев, фишки и тёмно-синее окно соперника

- **ID задачи:** `2026-12-08-03`
- **Статус git:** не закоммичено (вместе с `2026-12-08-02`)
- **Notion:** не трогали
- **Изменённые файлы:**
  - `assets/art/heroes/`, `assets/art/tokens/` — портреты и фишки
  - `scenes/game_board.tscn` — новые фишки вместо `icon.svg`, масштаб `0.15`
  - `scenes/ui/GameHUD.tscn` — mipmaps-фильтр медальона
  - `scripts/game_board.gd` — раскладка фишек, портреты на VS-экране, окно просмотра соперника
  - `scripts/ui_theme.gd`, `scripts/encyclopedia.gd` — крупнее портреты героев
  - `tests/scenarios.gd`, `docs/UI.md`, `CLAUDE.md`
- **Вес:** `heroes/` ≈ 3,1 МБ (выше ориентира 2–2,5 МБ из ТЗ), `tokens/` ≈ 0,2 МБ
- **Проверки:**
  - `--import` — без ошибок
  - `tests/scenarios.gd` — `357 / 357`, `SCRIPT ERROR: 0`
  - `tests/autorun.gd --games=25` — `25 / 25`, нарушений `0`, `SCRIPT ERROR: 0`
  - `tests/autorun.gd --games=10 --ai` — `10 / 10`, нарушений `0`, `SCRIPT ERROR: 0`
- **Скриншоты (19.5:9), в `assets/incoming/`:** `preview_wave1_hud.png`, `preview_wave1_draft.png`, `preview_wave1_player_info.png`, `preview_wave1_encyclopedia_heroes.png`; дополнительно `preview_wave1_hud_pair.png`, `preview_wave1_hud_apart.png`, `preview_wave1_vs.png`
- **Решения сверх ТЗ:**
  - Одиночная фишка стоит по центру клетки; разводятся (и чуть уменьшаются) только две на одной клетке.
- **На проверку вручную:**
  - Две фишки на тесном участке (например, клетка `45`) слегка заезжают на соседние кружки.
  - Размер фишек на телефоне при обзоре «Весь стол».

---

## 2026-12-08 — Кнопки героев и окно героя, графика Волны 2 и 17 артефактов

- **ID задачи:** `2026-12-08-02`
- **Статус git:** не закоммичено
- **Notion:** не трогали
- **Изменённые файлы:**
  - `assets/art/ui/`, `assets/art/artifacts/` — новая графика и `.import`
  - `scripts/art_assets.gd` — новый загрузчик арта с кэшем
  - `project.godot` — иконка приложения
  - `scenes/ui/GameHUD.tscn`, `scripts/ui/GameHUD.gd` — кнопки героев, иконки, рамка
  - `scripts/game_board.gd` — окно героя, привязка к веткам, убрано ручное меню обзора
  - `scripts/ui_theme.gd`, `scripts/encyclopedia.gd` — картинки в карточках
  - `tests/scenarios.gd` — арт, окно героя, вёрстка
  - `docs/UI.md`, `CLAUDE.md`
- **Вес ассетов:** `ui/` ≈ 1,8 МБ (из них `app_icon.png` 1,4 МБ без изменений, рамка 166 КБ); `artifacts/` ≈ 3,9 МБ (384×384 RGB — выше ориентира 2–3 МБ из ТЗ)
- **Проверки:**
  - `--import` — без ошибок
  - `tests/scenarios.gd` — `350 / 350`, код `0`, `SCRIPT ERROR: 0`
  - `tests/autorun.gd --games=25` — `25 / 25`, нарушений `0`, `SCRIPT ERROR: 0`
  - `tests/autorun.gd --games=10 --ai` — `10 / 10`, нарушений `0`, `SCRIPT ERROR: 0`
- **Скриншоты (19.5:9):** `assets/incoming/preview_hud_new.png`, `preview_hero_panel.png`, `preview_player_info.png`, `preview_encyclopedia.png`
- **Отступления и решения:**
  - Окно героя вызывает `_ask_modal` с `use_grid = false`, а не `true`: в коде `true` означает выбор клетки и показал бы поверх окна кнопки обзора. Две колонки, таймер и хуки работают.
  - Карточка способности — во всю ширину над сеткой артефактов.
  - Окна реакций с текстовыми кнопками (щит, жезл, аркан, перебросы) оставлены как были; картинки — там, где уже были карточки.
  - Бейдж зарядов с верхнего медальона убран (заряды видны в карточках игроков и окне героя).
- **На проверку вручную:**
  - Рамка поля на экране тонкая и спокойная — достаточно ли заметна.
  - Касания кнопок героев на телефоне.

---

## 2026-12-07 — Стиль HUD для всех окон, Safe Area и адаптивная вёрстка

- **ID задачи:** `2026-12-07-02`
- **Статус git:** не закоммичено
- **Notion:** не трогали
- **Изменённые файлы:**
  - `scripts/ui_theme.gd` — палитра и serif HUD, `safe_insets` / `apply_safe_margins`, `SafeMargin`, `CenterBox`, новая сигнатура `make_window(overlay, max_size, fill)`
  - `scripts/game_board.gd` — центрирование модалки, победы, вступления и сведений; положение меню обзора; порог тапа 22 px
  - `scripts/main_menu.gd` — вёрстка контейнерами; после удаления сохранения меню пересобирается на месте
  - `scripts/encyclopedia.gd`, `scripts/rules_guide.gd`, `scripts/settings_panel.gd` — центрированные окна, затемнение на весь экран
  - `scripts/ui/GameHUD.gd` — общая функция безопасной зоны
  - `tests/scenarios.gd` — `_t_responsive_ui()` (16:9, 19.5:9, 20:9)
  - `docs/UI.md`, `CLAUDE.md` — тема, безопасные зоны, меню обзора
- **Проверки:**
  - `--import` — без ошибок
  - `tests/scenarios.gd` — `326 / 326`, код `0`
  - `tests/autorun.gd --games=25` — `25 / 25`, нарушений `0`, `SCRIPT ERROR: 0`
  - `tests/autorun.gd --games=10 --ai` — `10 / 10`, нарушений `0`, `SCRIPT ERROR: 0`
  - Скриншоты в окне на 19.5:9 с имитацией выреза: меню, настройки, памятка, драфт, меню обзора, сведения, победа
- **Решения сверх ТЗ:**
  - Настройки и подтверждение теперь по высоте содержимого (раньше фиксированные 1180 и 560).
  - Плашка клетки и панель выбора цели на карте тоже учитывают безопасную зону.
  - Раскрытие ленты событий закрывает меню обзора (и наоборот).
- **На проверку вручную:**
  - Настоящие отступы iPhone не проверялись: тесты используют подмену `safe_area_override`.
  - Открытое меню обзора временно закрывает мелкую кнопку автотеста.
