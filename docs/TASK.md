# Текущая задача для Claude Code (Antigravity → Claude Code)

- **Статус:** `DONE`
- **ID задачи:** `2026-12-16-01`
- **Этап:** `Этап 4.1 + 4.2 (Волны А1–А3: герои 6/6, чудища 3/3, скелет, вулкан, символы карты)`
- **Название:** Интеграция 3 оставшихся героев (Чак, Скайрон, Лжеричард VII), призванного скелета Скайрона, 3 анимированных чудищ (карта + диорама), кратера вулкана и слоя символов карты

> **Правило статусов:**
> - `READY` — новая задача готова к выполнению. Выполни ТЗ ниже, прогони проверки, обнови локальные `docs/*.md`, добавь отчёт сверху в `docs/HANDOFF.md` (указав `ID задачи`) и смени статус здесь на `DONE`.
> - `DONE` / `IDLE` — новой задачи нет. Ничего не меняй в коде и просто сообщи пользователю, что активной задачи в `docs/TASK.md` сейчас нет.

---

## Контекст

Все исходники из `assets/incoming/` прошли визуальную и техническую проверку (везде чистый RGBA с альфа-каналом, без текста, единый стиль). Это **ТЗ 1 из 2** (рисованный кубик `dice_ink` пойдёт отдельным следующим ТЗ — в этой задаче `dice_ink`/`dice_gold` не трогать!).

Исходники лежат здесь:
- `assets/incoming/Новая папка/` — 3 героя (`chuck`, `skairon`, `richard`), 3 чудища (`spider`, `ashborn`, `abyss_king`), скелет (`npc_skeleton_shadow_grid.png`)
- `assets/incoming/obj_volcano_plume_idle_48.png` — кратер вулкана (`4096×2304`, 8×6 = 48 кадров)
- `assets/incoming/PvP_Symbols_2048x2979_v2.png` — слой символов и стрелок телепортов (`2048×2979`, ложится 1:1 поверх `PvP_Map.png` + `PvP_Cells.png`)

**Жёсткое ограничение по ширине полосок (совместимость с мобильным GPU / iPhone):** каждый упакованный спрайт-лист должен быть **не шире `4096 px`** (`N × frame_w <= 4096`), RGBA8.

---

## Что нужно сделать

### 1. Упаковать и подключить 3 оставшихся героев (6/6 живых героев)

Использовать `tools/pack_spritesheet.gd` (`--size=256x256`, при необходимости `--lock --match=<idle>` для сохранения единой линии ступней и масштаба):

1. **Чак Кроули (`chuck`):**
   - `hero_chuck_idle_grid.png` (`2×2` = 4 к.) → `assets/art/characters/hero_chuck_idle.png` (`1024×256`)
   - `hero_chuck_run_grid.png` (`3×2` = 6 к., огненный рывок) → `assets/art/characters/hero_chuck_run.png` (`1536×256`)
   - `hero_chuck_action_grid.png` (`4×3` = 12 к., удар знаменем с огнём) → `assets/art/characters/hero_chuck_action.png` (`3072×256`)
   - `hero_chuck_hit_grid.png` (`2×2` = 4 к.) → `assets/art/characters/hero_chuck_hit.png` (`1024×256`)
   - Убедиться, что при «Яростном рёве» (и артефактах/победе) у Чака проигрывается `action`.

2. **Скайрон (`skairon`):**
   - `hero_skairon_idle_grid.png` (`4×4` = 16 к.) → `assets/art/characters/hero_skairon_idle.png` (`4096×256`, `LONG_IDLE_FPS = 8.0`)
   - `hero_skairon_action_grid.png` (`4×4` = 16 к.) → `assets/art/characters/hero_skairon_action.png` (`4096×256`)
   - `hero_skairon_hit_grid.png` (`2×2` = 4 к.) → `assets/art/characters/hero_skairon_hit.png` (`1024×256`)
   - `hero_skairon_run_grid.png` (`8×6` = 48 к., **3-фазный полёт стаей воронов**):
     - нарезать на 3 полосы для уже готового механизма `has_flight_move()` (как у Фатиха):
       - `hero_skairon_run_start.png` — ~8–10 равномерных кадров из `0..15` (распад в стаю воронов);
       - `hero_skairon_run.png` — ~8–10 равномерных кадров из `16..31` (цикл полёта стаи);
       - `hero_skairon_run_end.png` — ~8–10 равномерных кадров из `32..47` (сборка обратно из воронов).
     - Проверить выравнивание: `feet_*` для полёта наследуются от `feet_idle` (как уже делает `ArtAssets.hero_frames`), чтобы стая воронов летела на уровне корпуса, не «проваливаясь» в землю.

3. **Лжеричард VII (`false_richard`, алиас `richard` уже есть в `ArtAssets.HERO_ALIASES`):**
   - `hero_richard_idle_grid.png` (`4×4` = 16 к.) → `assets/art/characters/hero_richard_idle.png` (`4096×256`)
   - `hero_richard_hit_grid.png` (`2×2` = 4 к.) → `assets/art/characters/hero_richard_hit.png` (`1024×256`)
   - `hero_richard_action_grid.png` (`4×3` = 12 к., 800×800, поднятие ледяного меча) → `assets/art/characters/hero_richard_action.png` (`3072×256`) — используется на «Поединок веры», артефакты и победу.
   - `hero_richard_action_strip.png` (`7×1` = 7 к., `3584×512`, **прыжок с ударом мечом в землю**) → `assets/art/characters/hero_richard_leap.png` (`1792×256`, добавить анимацию `"leap"` в `ArtAssets.SHEET_ANIMS`, ~11–13 FPS, `loop = false`, использовать `--lock --match=hero_richard_idle.png --ref=0` чтобы размер рыцаря в прыжке совпадал с idle!):
     - В `HeroActor` добавить `has_leap_move() -> bool` и `play_leap()` (проигрывает `"leap"`, в `fast_mode` мгновенно).
     - В `GameBoard` добавить `_animate_leap(p, from_step, to_step)` (аналогично `_animate_blink` / `_animate_flight`): при перемещении Лжеричард VII делает **героический прыжок по дуге прямо к целевой клетке** (на карте и на 2.5D-диораме синхронно через `p.sprite`), проигрывая 7-кадровый `leap` так, чтобы кадр удара мечом в лёд (кадры 5–6) приходился точно на момент приземления на целевую клетку! Длительность прыжка ~`0.55–0.70 с` (комфортно читается на диораме). Поворот `set_facing` в сторону движения.

---

### 2. Призванный скелет Скайрона (`npc_skeleton_shadow_grid.png`)

- Упаковать `assets/incoming/Новая папка/npc_skeleton_shadow_grid.png` (`8×4` = 32 кадра, `512×512`) в `assets/art/world/` с кадром `256×256`:
  - `npc_skeleton_shadow_spawn.png` — ~8 кадров из `0..14` (выход из фиолетового дыма, `loop = false`, ~14 FPS);
  - `npc_skeleton_shadow_idle.png` — 4–5 кадров из `15..19` (стойка с мечом, `loop = true`, ~6 FPS);
  - `npc_skeleton_shadow_despawn.png` — ~8 кадров из `20..31` (исчезновение в дым, `loop = false`, ~14 FPS).
- В `ArtAssets` добавить загрузчик `skeleton_frames() -> SpriteFrames`.
- Заменить статичные кружки скелетов («Бросить кости» Скайрона) живым `AnimatedSprite2D` **и на карте (`skeleton_markers_root` в `game_board.gd`), и на 2.5D-диораме (`DioramaStage`)**:
  - при призыве проигрывается `spawn`, затем переход в цикл `idle`;
  - при срабатывании скелета (отбрасывание соперника на 2 клетки) проигрывается `despawn` и узел удаляется (в `fast_mode` удаляется сразу, без зависших узлов).
  - Ловушки Джокера (`kind == "joker"`) остаются как раньше.

---

### 3. Все 3 анимированных чудища (`idle` + `attack`) — на карте И на 2.5D-диораме

Упаковать в `assets/art/monsters/` под существующий стандарт `ArtAssets.MONSTER_FRAME = 384` (имена `monster_<id>_{idle,attack}.png`, чтобы `ArtAssets.monster_frames()` и `WorldAnimator.reload_monsters()` подхватили их автоматически; ширина каждой полосы **≤ 4096 px**!):
- **Паук-Сапиенс (`spider`):**
  - `monster_spider_idle_grid.png` (`10×6` = 60 к.) → взять 10 равномерных кадров → `assets/art/monsters/monster_spider_idle.png` (`3840×384`, ~7–8 FPS, цикл);
  - `monster_spider_attack_grid.png` (`2×2` = 4 к.) → `assets/art/monsters/monster_spider_attack.png` (`1536×384`, ~8 FPS, без цикла).
- **Рождённый в пепле (`ashborn`):**
  - `monster_ashborn_idle_smooth.png` (`9×8` = 72 к.) → взять 10 равномерных кадров → `assets/art/monsters/monster_ashborn_idle.png` (`3840×384`, ~7–8 FPS, цикл);
  - `monster_ashborn_attack_smooth.png` (`4×4` = 16 к., огненное дыхание) → взять 10 равномерных ключевых кадров (с сохранением фазы розжига, пика пламени и затухания!) → `assets/art/monsters/monster_ashborn_attack.png` (`3840×384`, ~12 FPS, без цикла).
- **Король Бездны (`abyss_king`):**
  - `monster_abyss_king_idle_grid.png` (`2×2` = 4 к.) → `assets/art/monsters/monster_abyss_king_idle.png` (`1536×384`, ~5.5 FPS, цикл);
  - `monster_abyss_king_attack_grid.png` (`2×2` = 4 к., хлопок с молнией) → `assets/art/monsters/monster_abyss_king_attack.png` (`1536×384`, ~8 FPS, без цикла).
- **Подключить анимированных чудищ и в `DioramaStage` (`scripts/diorama_stage.gd`):**
  - Заменить статичные `Sprite2D` чудищ в `DioramaStage` на `AnimatedSprite2D` из `ArtAssets.monster_frames(mid)` (с fallback на `monster_icon(mid)`, если листов нет).
  - В покое чудища на полке диорамы проигрывают `"idle"`; при атаке (`lunge` / `_monster_attack`) проигрывают `"attack"` вместе с выпадом, а после окончания возвращаются в `"idle"`!
  - Проверить визуально масштаб и посадку всех 3 чудищ на полке диорамы и в логовах на карте (без обрезки и парения).

---

### 4. Кратер вулкана (`obj_volcano_plume_idle_48.png`)

- Перепаковать `assets/incoming/obj_volcano_plume_idle_48.png` (`8×6` = 48 кадров, `512×384` на кадр, 13 МБ) в лёгкий плавный лист **`assets/art/world/obj_volcano_plume_idle.png`**:
  - взять **16 равномерных кадров** с размером кадра **`256×192`** → итоговая полоска `4096×192` (~1–1.5 МБ вместо 13 МБ, плавное кипение лавы и дым);
  - обновить слот `"volcano_plume"` в `WorldAnimator.WORLD_SLOTS`: `"frame": Vector2i(256, 192)`, `"fps": 8.0`, и подогнать `"pos"` и `"size"` точно под кратер на вершине `PvP_Map.png` (проверить глазами на превью-скриншоте карты!).

---

### 5. Слой символов и стрелок карты (`PvP_Symbols_2048x2979_v2.png`)

- Скопировать `assets/incoming/PvP_Symbols_2048x2979_v2.png` → **`assets/PvP_Symbols.png`** (без пересжатия, оригинальные `2048×2979` RGBA8, ~120 КБ).
- Подключить `assets/PvP_Symbols.png` в сцене карты (`scenes/GameBoard.tscn` или в `game_board.gd`) как `Sprite2D` (`SymbolsOverlay`) точно поверх `PvP_Cells.png` с той же позицией и масштабом (`WORLD_W × TOTAL_H`), под слоем подсветки (`BoardHighlights`) и героев (`Players`), чтобы все стрелки телепортов и иконки клеток (`🏆`, `?`, `×`, стрела толчка) были чётко видны на карте.

---

### 6. Тесты и визуальные превью

- Добавить/обновить проверки в `tests/scenarios.gd`:
  - все 6 героев (`charlie`, `jane`, `fatih`, `chuck`, `skairon`, `false_richard`) имеют `hero_frames() != null` и `uses_sprites() == true`;
  - у `skairon` работает `has_flight_move()` (3 фазы), у `false_richard` работает `has_leap_move()` и `_animate_leap`, у `chuck` загружен `run` и `action`;
  - у всех 3 чудищ (`spider`, `ash_born`, `abyss_king`) загружены `idle` и `attack`, они анимированы и в `WorldAnimator`, и в `DioramaStage`;
  - `ArtAssets.skeleton_frames()` загружен (`spawn`, `idle`, `despawn`), скелеты Скайрона отображаются и на карте, и на диораме, и чисто удаляются после срабатывания;
  - `assets/art/world/obj_volcano_plume_idle.png` подхвачен слотом `volcano_plume` в `WorldAnimator`;
  - `assets/PvP_Symbols.png` загружен и подключён в слое карты.
- Удалить старые временные превью `assets/incoming/preview_diorama_*.png` и снять свежие превью (карта целиком с символами, вулканом и чудищами + 2–3 кадра диорамы с новыми героями Чаком / Скайроном / Ричардом, скелетом и анимированными чудищами) в `assets/incoming/preview_wave_all_*.png` для визуальной приёмки.

---

## Проверки и критерии приёмки

- `godot --headless --path . --import` — без ошибок
- `godot --headless --path . --script tests/scenarios.gd` — все тесты пройдены, провалено `0`, код `0`
- `godot --headless --path . --script tests/autorun.gd -- --games=25` — `25/25`, `SCRIPT ERROR: 0`
- `godot --headless --path . --script tests/autorun.gd -- --games=10 --ai` — `10/10`, `SCRIPT ERROR: 0`
- Все новые упакованные спрайт-листы имеют ширину `<= 4096 px`.

## Ограничения

- **Не трогать `dice_gold` и `dice_ink`** — интеграция кубика пойдёт отдельным следующим ТЗ (`2026-12-16-02`).
- **Notion не трогать.**
- **Не делать `git commit` и `git push`** без явного разрешения пользователя.
- **Не сжимать и не менять уже существующие активные текстуры** (`PvP_Map.png`, `PvP_Cells.png`, уже упакованных Чарли/Джейн/Фатиха).
- После завершения обязательно:
  1. Синхронизировать `docs/UI.md`, `docs/ART_AND_AUDIO.md` (статусы 6/6 героев, 3/3 чудищ, скелета, вулкана, символов), `CLAUDE.md` и обновить штамп `scripts/build_info.gd`.
  2. Добавить отчёт сверху в `docs/HANDOFF.md` (с указанием `ID задачи: 2026-12-16-01`).
  3. Сменить **Статус** в этом файле с `READY` на `DONE`.
