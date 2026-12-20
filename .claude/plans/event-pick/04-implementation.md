# Шаги

| # | Шаг | Статус |
|---|---|---|
| 1 | Данные: `EventLevel`, `LevelValue`, поля `BuffDef`, `ModifierDef.value_key`, `BuffEffect.level_keys` + `num`, `SimBuff.level`, `BuffSystem.level_value` | ✅ |
| 2 | Правила `RuleSet` (`event_pick_*`, `event_max_level`, `env_enabled` = false), `BuffsSwitch`, `DeterminismProbe` | ✅ |
| 3 | Состояние `SimState` (`pick_*`, `event_levels`), `EventPool` | ✅ |
| 4 | Фаза `EVENT_PICK`: `EventPickPhase`, переходы, `freezes_world`, ввод в `VolleySim` | ✅ |
| 5 | НЛО: уровни, `level_keys`, `TargetTeamSelector` | ✅ |
| 6 | Ввод: `MatchInputs.set_pick`, бот (`AiProfile.event_pick_delay`) | ✅ |
| 7 | UI: сцены `event_pick/`, `GameEvents`, `game.gd`, `hud.tscn`, вариант темы `PickButton` | ✅ |
| 8 | Лог `MatchEventGate`, вкладка «Бафы» (уровни игроков, строка выбора), «Конфиги» (`battle_skip`) | ✅ |
| 9 | Тесты `test_event_pick.gd`, правки старых тестов, эталонные хэши | ✅ |
| 10 | Документы: GDD §4.3, `configs.md`, `architecture.md` §4–5, правила `buffs.md` / `sim.md` / `ui.md` | ✅ |
| 11 | Проверка: тесты (1416 проверок, 0 ошибок), e2e по ENet (4G, откаты: 0 рассинхронов, выбор события идёт одинаково у обоих), бой против AI | ✅ |
| 12 | Исправление после проверки пользователем: переключатель «Бафы» выключал правила в общем `.tres` пресета, а не в копии матча (`BuffsSwitch.apply(setup, on)` теперь даёт матчу свою копию правил); тест `test_buffs_switch_touches_only_its_match` | ✅ |
| 13 | Сим: `SimState.pick_ready`, `rally_teams`; `register_touch`, `PointPhase.enter` → `EventPool.on_point`, `apply` тратит выбор, `EventPool.skip_reason` | ✅ |
| 14 | HUD: `hud_pick_badge`, три экземпляра в `hud.tscn`, `GameEvents.ev_pick_ready_changed`, `game.gd` | ✅ |
| 15 | Лог `event_pick_skip`, тесты, эталонные хэши, документы (GDD §4.3, `architecture.md`, правило `buffs.md`) | ✅ |
| 16 | Проверка: тесты (1462 проверки, 0 ошибок), бой против AI (значок «С» обычный → серый после выбора → снова обычный после своего очка; повторный гол без выбора, `event_pick_skip reason=used`), тач-раскладка, e2e ENet (4G: 0 рассинхронов, одинаковые строки выбора) | ✅ |

## Заметки
- Godot для тестов локально: `E:\Projects\Godot\Godot_v4.7.2-stable_win64.exe\Godot_v4.8-stable_win64_console.exe` (`run_tests.py --godot …`).
- Эталоны детерминизма пересчитаны один раз: простой — из-за новых ключей `SimState` (без них хэш прежний, физика не менялась), хаос — плюс таймер событий включён в пробе и выбор после гола по таймеру.
- Проверено в настоящем бою против AI (скрипт вне проекта): окно выбора у человека, клик и «Подтвердить», выбор по таймеру, рост уровня, ожидание, пока выбирает бот; строки лога `event_pick_start` / `event_pick`.
- `test_buffs` выключает выбор события (мир стоит во время выбора, бафы не стареют); `test_env_director` включает таймер событий до старта.
- `MatchSetup.duplicate(true)` не копирует внешние `.tres` (правила пресета остаются общими): первый бой с выключенными бафами выключал выбор события и прочие бафы во всех следующих боях до перезапуска игры. Проверено скриптом по пути меню: бой с выключенными бафами, затем с включёнными — окно выбора открывается.
- Эталоны детерминизма пересчитаны второй раз: простой — только из-за ключей `pick_ready` / `rally_teams` (без них хэш прежний), хаос — плюс новые правила выбора (автогол, расход выбора).
