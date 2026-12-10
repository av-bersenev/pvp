# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project

A two-player board race game ("pvp") built in **Godot 4.7** with GDScript, GL Compatibility renderer. It targets portrait mobile at 1080×1920 (`canvas_items` stretch). The game is localized into **Russian and English**; code comments are in **Russian**. Never put a player-facing string in a script or scene: add a `keys,ru,en` row to `assets/i18n/translations.csv`, run `--import`, and read it with `I18n.t(key, args)` (see "Localization" below). `print()` logs stay Russian.

## Running

The repo has no build system, linter or test suite. Godot is installed at `/Applications/Godot.app`:

```sh
GODOT=/Applications/Godot.app/Contents/MacOS/Godot
$GODOT --path . --editor                 # open in editor
$GODOT --path .                          # run main scene (scenes/game_board.tscn)
$GODOT --headless --path . --import      # reimport / surface script parse errors

# headless autotest: plays N games in a row, exit code 0 only if all of them finish
$GODOT --headless --path . --script res://tests/autorun.gd -- --games=20 2>&1 | tee autorun.log
grep -c 'SCRIPT ERROR' autorun.log       # must be 0
```

**Testing is done by autoplay.** The in-game "AutoTest" button (`_on_auto_test_button_pressed`) plays full games on its own, picking random modal choices at `Engine.time_scale = AUTO_TEST_SPEED`. Before each turn, the current hero uses their power if it is available (`_hero_power_block_reason`) with chance `AUTO_TEST_HERO_CHANCE`, and the current player plays a random usable artifact (`_artifact_block_reason`) 40% of the time. Reaction windows are answered at random too. Game events go to stdout through `print()`, so run from a terminal to read the game log.

`tests/scenarios.gd` is a deterministic rules check: it places the tokens by hand and asserts the results (portal, Charlie, monsters, traps, zero rolls, hero-turn restriction, all 18 artifacts, every reaction window). Run it with `$GODOT --headless --path . --script res://tests/scenarios.gd`; exit code 0 means every check passed. It drives the board through two test hooks: `board.test_rolls` (dice values, consumed in order) and `board.test_choices` (answers to modal windows by option value, consumed in order; `"__pass__"` skips a reaction, `"__cancel__"` cancels). Its `COVERED` list must contain every artifact id, so adding an artifact without a scenario fails the run. Human-only flows (post-move phase, auto-skip, turn timer via `force_timer_in_tests`) are tested with `is_auto_test = false`. Extend it whenever you change a mechanic that the random autotest rarely hits.

`tests/autorun.gd` runs the same autotest without a window or human input (default 25 games; `-- --games=500` for a balance run). It sets `board.bot_smart`, so bots always use available hero powers and artifacts and answer reaction windows instead of passing, and at the end prints balance tables (summary, heroes, artifacts) built from `board.event_log` / `board.turn_count`; a 500-game run takes about 25 minutes. The plain AutoTest button keeps the random bots. After every game it checks invariants (artifact uniqueness across pool and hands, positions in range, no negative skips or charges, at most one trap per cell, exactly one winner) and at the end prints which artifacts, heroes and events were actually played (`board.play_stats`, filled by `_stat()`). Exit code 0 only if all games finish and no invariant is violated. It picks the random draft, presses AutoTest, and runs at x40 speed. Script errors don't stop a headless run, so always grep the log for `SCRIPT ERROR`. `--script` needs `--path .`: without a project, Godot hangs in the project manager.

## Game rules documentation

The full game design lives in `docs/` (in Russian):
- [`docs/RULES.md`](docs/RULES.md): general rules, turn structure, route bounds, duels, monsters, reactions.
- [`docs/HEROES.md`](docs/HEROES.md): the 6 heroes and their abilities.
- [`docs/ARTIFACTS.md`](docs/ARTIFACTS.md): all 18 artifacts.
- [`docs/BOARD.md`](docs/BOARD.md): route layout and cell effects.
- [`docs/UI.md`](docs/UI.md): board layers, camera, HUD, trap and finish markers.

**Before changing any game mechanic, read the matching file in `docs/` first.** When you change game logic, update both the code and the docs in the same change, so they never diverge.

## Architecture

There is one scene, `scenes/game_board.tscn` (root `Node2D` with `scripts/game_board.gd`):
- `WorldMap` (`assets/PvP_Map.png`) and `WorldCellsLayer` (`assets/PvP_Cells.png`, cell circles on top), both 2048×2979 scaled by 0.52734375, form one seamless board of 1080×`TOTAL_H` (1570.96) world units; `MOUNTAIN_H` (892.27) is the mountain/dungeon seam, `DUNGEON_H` the rest. `Camera` is a `Camera2D` driven by `_camera_to` / `_view_zone` (see `docs/UI.md`). Re-place cell markers with `godot --headless --path . --script res://tools/place_cells.gd` after changing the layers.
- `Cells/Patch_P1`, `Cells/Patch_P2` hold 32 `Marker2D` cells each (`Cell_0`..`Cell_31`), one per player's own branch. `Cells/Patch_Shared` holds the 59 cells of the common track.
- `Players/Player1|Player2` are the token sprites. `UI` (CanvasLayer) holds the modal layer, `StatusLabel` and `AutoTestButton` (both reparented into the HUD at startup).
- The match screen is `scenes/ui/GameHUD.tscn` (`scripts/ui/`). `_move_board_into_hud()` reparents every `Node2D` child (maps, camera, cells, tokens, markers) into the HUD's `SubViewport` after `_ready` builds them, so `$Cells`-style paths work only before that call; use the stored references.
- Extra UI (the modal overlay, player cards, view menu) is built in code in `_build_dynamic_ui()`, not in the scene.

**Routes are built from child order.** `_build_route()` joins a branch's cell positions with the shared cells, which gives route indices 0–90. Index 31 is the last branch cell and 32+ is the shared track. Reordering, adding or removing `Cell_*` nodes shifts every cell index in the game data.

**`scripts/game_data.gd` (`GameData`, static consts)** holds the content:
- `HEROES` and `ARTIFACTS` are keyed by string id. The behaviour for each id is hard-coded in `game_board.gd` (`_activate_hero_power`, `_use_artifact`, and the reactive checks such as Fatih's reroll in `_roll_dice_for`). Adding an entry here means adding its logic there as well.
- `LEFT_CELLS` / `RIGHT_CELLS` are keyed by route index ≤ 31 and are chosen by `PlayerState.side`. `SHARED_CELLS` is keyed by route index ≥ 32. Effect keys are `skip`, `teleport`, `push_enemy`, `duel` and `artifact`, resolved in `_resolve_cell_effect`.
- `ARTIFACTS` entries carry `use` (`turn` = played from the menu in your own turn, `react` = played from a reaction window), `targets` (aimed at the opponent, so Hero Shield can negate it), optional `charges` and `react_on`. Whether an artifact can be played right now is decided only by `_artifact_block_reason()`; the menu and the autotest both use it.
- `dungeon_only: true` artifacts (`pathfinder_boots`, `sorcery_curse`) are filtered out by `_artifact_pool()` everywhere before the portal (starting draft, random draft, cells 23–25 and 30); the portal and cells 62/63/80 pass `allow_dungeon = true` to `_grant_artifact_choice`. `spellbook` has 3 charges.
- `MONSTERS` holds the three monster lairs (cell range `min..max` and `skip` turns); `GameData.monster_at(step)` finds the lair for a cell. Every stop in a lair counts, not only entering. For the player whose turn it is the attack is deferred (`_monster_pending`) to `_end_turn` (async) and happens only if they are still in a lair; the other player is attacked immediately (`_monster_attack`). `PORTAL_FROM/PORTAL_TO` (33 → 34) describe the portal, which is handled inside `_move_player_to` (passing or stopping on 33 gives an artifact choice, the final cell shifts by +1).
- Dice results have a floor of 0 after modifiers. A move that doesn't change the step (0 steps, full Charlie block, clamp) returns early so the current cell's effect never fires twice.

**Flow in `game_board.gd`:**
- `PlayerState` (inner class) holds all per-player state: step, skips, dice modifier, hero charges, and the one-turn flags `guard_active` / `shadow_active`.
- The whole game is **coroutine-driven**. Turns, moves, effects and duels are `async` functions chained with `await`. `_ask_modal()` awaits the `_modal_selected` signal for player input, and in autotest it returns a random valid option instead. Guard re-entry with `is_busy` / `is_modal_open`, and always `await` the async helpers.
- **Reactions** are modal windows that appear only when the responder holds a matching card: `_turn_start_window` (Silence Sphere, Crown of Power before the opponent's roll), `_artifact_negated` (Black King's Rod / Hero Shield against a played artifact), `_hero_negated` (Hero Shield against a hero ability, including Fatih's reroll), `_monster_window` (Hero Shield, Void Lasso against a monster attack). A Hero Shield played in your own turn sets `shield_active` and answers the next attack without a window.
- Heroes on the board are `HeroActor` nodes (`scripts/hero_actor.gd`, `PlayerState.actor`) standing at the visual centre of the now-invisible `p.sprite` anchor (kept for positions, pair layout and tests; `_sync_actors()` runs each frame). They render frame sheets from `assets/art/characters/hero_<id>_{idle,run,action,hit}.png` (256×256 frames, `ArtAssets.hero_frames`, pack them with `tools/pack_spritesheet.gd`) or fall back to a portrait medallion. Effects go to `CombatFX` (`fx`, layer `CombatVFXLayer`), dice animation to `DiceOverlay` (`dice_overlay`); all of them are no-ops in `_fast_mode()`, so never add `await` delays to the fast path.
- Match end: `match_stats` (per-player counters, `_count_stat`, reset in `start_new_game`, serialized) feeds the victory screen (`_show_victory`: «ПОБЕДА»/«ПОРАЖЕНИЕ», portrait, stats table, «Реванш»/menu/board). AI difficulty is `board.ai_difficulty` (`novice` / `experienced`, from `GameSession.ai_difficulty`, saved in the autosave); only `BotAI` reads it (`is_novice`), dice stay fair, and `experienced` is the original behaviour. `tests/autorun.gd -- --ai --novice` plays it.
- Onboarding: `_update_onboarding()` (called from `_prepare_turn_ui`) shows one-off hint plates over the map for humans; an open plate stops the turn timer; `GameSession.onboarding_done` turns it off (also a settings toggle). It never appears in autotest or headless unless `force_onboarding_in_tests`. The starting-artifact window has a «Рекомендуемый для новичка» button (`draft_recommend_button`) that lives outside the modal `options`.
- The map is alive: `WorldAnimator` (`world_animator`, layers `MapAmbientFX` / `MapProps` between `WorldMap` and `WorldCellsLayer`) draws ambience in code, animates the monsters (`ArtAssets.monster_frames`, `monsters_dir`) and auto-loads Wave A3 sprites from `ArtAssets.world_dir` into the baked `WORLD_SLOTS` (never read `assets/incoming/` at runtime). Tapping a minion is handled only after token and cell taps miss. `pack_spritesheet.gd` uses one shared scale per sheet by default for `--align=bottom`. All of it is a no-op in `_fast_mode()`.
- Build stamp: `BuildInfo.STAMP` (`scripts/build_info.gd`, refreshed by `tools/stamp_build.sh` before exports) is shown in the main menu via `GameSession.build_stamp()` (fresh git hash in the editor). Skipped turns show a toast (`_show_skip_toast`, none in `_fast_mode()`). Double Dragon and Spellbook are plain `turn` artifacts that set `double_next_roll` / `advantage_next_roll`, consumed in `_roll_dice_for`; popups exist only for reactions.
- Navigation: `scenes/main_menu.tscn` is the main scene; `game_board.tscn` still runs standalone (tests) and opens the draft right away. `GameSession` (autoload, `scripts/game_session.gd`) carries the launch mode and settings; the board reads it via `get_node_or_null("/root/GameSession")`. Autosave lives in `scripts/save_manager.gd` + `_serialize_state/_restore_state` in `game_board.gd` and is disabled in headless and in autotest. Encyclopedia, rules guide and settings are reusable overlays (`encyclopedia.gd`, `rules_guide.gd`, `settings_panel.gd`). See `docs/UI.md`.
- AI: `scripts/bot_ai.gd` (`BotAI`, stateless) makes every bot decision, for both the "Против ИИ" mode (`game_mode == "ai"`, `players[1].is_ai`) and the smart autotest bots (`board.bot_smart`). `_ask_modal(title, desc, options, use_grid, who)` takes the player the window is addressed to: if that player is an AI the window is not shown, `_bot_answer()` → `BotAI.pick()` decides and `_ai_announce_choice()` posts a status message and pauses 0.6–0.9 s (skipped in headless/autotest). AI turns run in `_ai_take_turn()`, started from `_prepare_turn_ui()`. Always pass `who` when adding a new modal. `tests/autorun.gd -- --ai` plays with player 2 marked as the bot.
- Font: bundled PT Serif (`assets/fonts/`, SIL OFL 1.1) wrapped in `FontVariation` with system symbol/emoji fallbacks (it lacks `← → ▲ ▼ ♥ 🎲`), in both `UITheme.font()`/`bold_font()` and `assets/ui/hud_theme.tres` (regenerate with `--script res://tools/build_hud_theme.gd`). Don't introduce `SystemFont` for UI text.
- UI theme: `scripts/ui_theme.gd` (`UITheme`) holds the palette (same as the match HUD), `StyleBoxFlat` builders, card widgets, safe-area insets and window centering. Never place windows at fixed coordinates: use `make_window` / `center_panel` / `SafeMargin` (see `docs/UI.md`). A modal option may carry a `card` dict to render as a card in the 2-column grid (see `docs/UI.md`); `label`/`value`/`disabled` and option order stay the contract for tests.
- Bottom HUD: two hero buttons bound to `PlayerState.side` (left lane / right lane), not to the player index. `_on_player_panel_pressed(idx)` opens the hero window (`_open_hero_panel`: ability with value `"__hero__"` plus artifact ids, via `_ask_modal`) for the human whose turn it is, otherwise the read-only `_show_player_info` (same navy window style as other modals). A token sprite sits at `route[step] + offset`; `_layout_tokens()` visually centres a lone token and spreads two sharing a cell. Slots are redrawn by `_refresh_hero_slots()`.
- Art lives in `assets/art/` (`ui/`, `artifacts/art_<id>.png`, `heroes/hero_<id>.png`, `tokens/` and `monsters/`, the latter also placed in the scene node `DungeonMonsters` between `WorldMap` and `WorldCellsLayer`); portraits, monster pictures and artifact icons are loaded only through `ArtAssets` (`scripts/art_assets.gd`), which returns `null` for missing files, so every view must work without a picture. `assets/incoming/` is git-ignored raw input.
- Camera and HUD: view zones are `mountain` (cells 0–33), `dungeon` (34–90), `all`, `free` (drag-pan). View buttons live on `hud_layer` above the modal and show only while picking a cell (`modal_picks_cells`); there is no manual view menu. `_fast_mode()` (autotest or headless unless `force_cinematic`) skips all camera tweens and the intro.
- Distances for hero powers/artifacts and Charlie's block only count on the shared track (`_shared_distance`, `GameData.SHARED_START`); cells 0–31 are two separate lanes.
- A turn has two phases (`turn_phase`): `_execute_turn` rolls and moves, then a human stays in `POST_MOVE` until `_end_turn`. Report game events with `_push_event()` (not `status_label.text`), and pick cells through `_ask_board_choice()`. `_resolve_destination()` is the single source for where a move lands (movement and highlights share it).
- `_execute_turn` → `_roll_dice_for` → `_move_player_to` is the core path. `_move_player_to` runs the tween, then the win check, Jane's shadow step, traps (skeletons, Joker's), the monster check (immediate or deferred attack), and finally `_resolve_cell_effect`. Effects can call `_move_player_to` again recursively (teleports, pushes, duels). `chain_depth` is capped by `MAX_CHAIN_DEPTH` to stop infinite loops.

## Localization

- `scripts/i18n.gd` (`I18n`, static): `t(key, args)`, plural helpers `turns` / `cells` / `cells_acc` / `word(base, n)` (keys `<base>.one/few/many`), `locale()`, `player_name(base_name)`. `PlayerState.base_name` («Синий Л») stays Russian internally (colour logic, save format); show it only through `player_name`.
- Hero, artifact and monster texts come from `GameData.hero_name/short/ability/desc`, `artifact_name/desc`, `monster_name`. The Russian `name`/`desc` fields in the constants are for logs only. Constant tables (`UITheme.TAGS`, `ONBOARDING_STEPS`, `RulesGuide.SLIDES`) hold keys and are translated where they are used.
- `GameSession.language` (`auto` / `ru` / `en`, in settings.json) → `resolved_language()` (headless `auto` = ru) → `language_changed`. Open screens redraw on that signal: the menu and settings panel rebuild, the board updates its HUD and every node carrying the `i18n_key` meta (set it on static labels created in code). Event-feed entries already written keep their language.
- `BotAI` reads modal titles, so it compares them with `I18n.t(...)` too. Option `value`s are never translated.

## Godot file conventions

- Commit the `*.gd.uid` and `*.import` files. Resources are referenced by `uid://`, and the main scene is set by UID in `project.godot`. `.godot/` is ignored.
- `.tscn` and `project.godot` are editor-managed text files. Keep hand edits minimal and consistent (for example `unique_id`s and the `ext_resource` ids).

## Task inbox (`docs/TASK.md`), handoff log (`docs/HANDOFF.md`) & workflow

- **Role:** you own implementation, tests (`--import`, `scenarios.gd`, `autorun.gd`), and local `docs/*.md`. Architecture, roadmap, product vision, and Notion updates are owned by Antigravity — only edit Notion if explicitly requested in the prompt.
- **No unrequested commits:** never run `git commit` or `git push` unless the user explicitly asks; leave changes in the working tree for manual testing and review.
- **Reading tasks from `docs/TASK.md`:** when the user tells you to check `docs/TASK.md` (e.g. «читай `docs/TASK.md` и делай» / «смотри файл и делай»):
  1. Check the **Статус** line at the top of `docs/TASK.md`.
  2. If the status is `DONE` or `IDLE`, do **not** make any code changes — simply inform the user that there is no active task in `docs/TASK.md`.
  3. If the status is `READY`, implement the task strictly according to `docs/TASK.md`, run the required verification commands, update affected `docs/*.md`, prepend a summary entry to `docs/HANDOFF.md` (including the `ID задачи`), and change **Статус** in `docs/TASK.md` from `READY` to `DONE`.
- After finishing each task, prepend a short entry to the top of `docs/HANDOFF.md` (keep at most 10 latest entries) using the existing format: date/time, task ID and title, git status (uncommitted or commit hash), Notion status, changed files (1 line each), test results (`--import`, `scenarios.gd`, `autorun.gd`, `SCRIPT ERROR`), decisions made where the spec was silent, and notes for manual review.
