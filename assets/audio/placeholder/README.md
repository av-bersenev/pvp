# Временные звуки (заглушки) — заменить до релиза

Всё в этой папке **временное**. Источник и лицензия неизвестны, поэтому в релиз эти файлы не берём, пока друг не подтвердит происхождение или не пришлёт замену (CC0 / своя генерация).

- Получено: `assets/incoming/20.12.2026/pvp_fx/` (6 артефактов, 61 файл `.wav`).
- `timeline.json` в каждой папке — отметки, в какую секунду эффекта играет звук.
- Замена: положить новый файл **с тем же именем** на место старого, затем `godot --headless --path . --import`. Код править не нужно.
- Когда звук заменён окончательно, переносим его из `placeholder/` в `assets/audio/sfx/` и вычёркиваем в списке.

## Что нужно заменить

| Артефакт | Папка | Файлы |
| --- | --- | --- |
| Меч чести | `sword_of_honor/` | summon, rush, cell, hit, land |
| Алмазная стрела | `diamond_arrow/` | summon, pull, release, hit, frost, break, land, thaw, end |
| Щит героя | `hero_shield/` | summon, pull, raise, field, release, block, shards, success, fade |
| Свиток портала | `portal_scroll/` | summon, unroll, runes, open_in, sink, open_out, fall, land, resolve, vanish |
| Метка владыки | `lords_mark/` | summon, drop, strike, bind, spell, step_1…step_8, release |
| Мантия фортуны | `fortune_mantle/` | summon, aura, choices, focus, select, confirm, chime, pip_1…pip_6, fade |

Общие звуки игры (кубик, шаги, портал, чудища, победа) и музыка ещё не присылались — список в `docs/ART_AND_AUDIO.md`, «Волна 4».
