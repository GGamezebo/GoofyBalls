# Технический дизайн: Коррекция физики Classic

## Обзор решения
Движение блоба остаётся в `VolleySim._step_player`, но раскладывается на небольшие методы: бег, прыжок с пола, прыжок от стены, вертикаль в воздухе (удержание → вершина → гравитация), вертикаль на стене (гашение → висит → скольжение), касание стены. Новое состояние — целые счётчики тиков в `SimPlayer` (в конец `to_dict()`). Время в ручках — секунды, в тики переводит один метод `_ticks(name)`. **Значения по умолчанию в `PhysicsPreset` = прежнее поведение** (все новые механики выключены), а Classic получает новые значения переопределениями в `physics_classic.tres`. Так каждый шаг рефакторинга проверяется прежним хешем, а смена ощущения — одно место.

## Варианты
| Вариант | Плюсы | Минусы |
|---------|-------|--------|
| A: методы в `VolleySim`, счётчики в `SimPlayer` | Прежний путь `param()` (бафы итерации 3 применятся сами), минимум новых сущностей, как сейчас устроен сим | `volley_sim.gd` растёт ≈ с 264 до ≈ 380 строк |
| B: отдельный `BlobMotion` (`RefCounted`) в `volley_sim/motion/` | `VolleySim` остаётся коротким | Нужен доступ к `param()` / `player_limits()` сима: либо ссылка на родителя (запрещено `architecture.md`), либо `Callable` — та же ссылка в обёртке; второй класс ради одного вызова |
| C: FSM на игрока (`core/lib/fsm`): Ground / Rise / Peak / Fall / WallDecel / WallHang / WallSlide | Состояния явные | Вложенная FSM на каждого блоба на каждом тике + `restore_state` при откате; состояние всё равно лежит в `SimPlayer`; переусложнение для трёх счётчиков |

**Выбран:** A — сохраняет путь `param(name, target)` для бафов, без ссылок на родителя, меньше всего кода. К B вернёмся, если итерация 3 добавит в движение хуки бафов и файл станет тесным.

## Архитектура
```
VolleySim.step()
  └─ _step_player(player, input)
       ├─ _step_run(player, axis, on_floor)              # как сейчас; на вершине × jump_hang_accel_mult
       ├─ буфер: jump_request = нажатие | jump_buffer > 0
       ├─ _try_wall_jump(player, axis, jump_request)    # cling или запас после отлипания
       ├─ _try_floor_jump(player, jump_held, jump_request)
       ├─ вертикаль: cling ≠ 0 → _step_wall_vertical(player, jump_held)
       │             иначе      → _step_air_vertical(player, jump_held)
       ├─ движение, пол, границы зоны                     # как сейчас
       └─ _update_wall_contact(player, axis, wall)       # cling, фаза стены, запас, буфер
```

## Изменения в файлах
### Новые
Нет.

### Изменяемые
| Файл | Что меняется |
|------|-------------|
| `src/common/presets/physics_preset.gd` | Новые и переименованные ручки (ниже), `to_dict()` |
| `src/common/presets/physics_classic.tres` | Переопределения Classic (стартовые значения из `02-design.md`) |
| `src/game/scenes/game/volley_sim/volley_sim.gd` | `_step_player` → методы выше, `_ticks()`, новые механики |
| `src/game/scenes/game/volley_sim/state/sim_player.gd` | `WallPhase`, поля `jump_hold`, `peak_hold`, `jump_buffer`, `wall_phase`, `wall_timer`; `to_dict` / `from_dict` |
| `src/game/scenes/game/volley_sim/phases/serve_phase.gd` | Сброс нового состояния блоба |
| `src/game/scenes/game/volley_sim/determinism_probe.tres` | `expected_hash` (новые ключи, потом значения Classic) |
| `src/features/ai_opponent/ai_normal.tres` | Окно прыжка бота под новую высоту / время в воздухе, если понадобится |
| `tests/cases/test_volley_sim.gd` | Тесты механик (ручки задаются в тесте, не зависят от Classic), правка тестов стены |
| `docs/design/movement.md`, `docs/design/GDD.md` §5, `docs/roadmap.md` | Итоговая физика, статус итерации 2 |

## API и контракты

### `PhysicsPreset` — ручки (по умолчанию = прежнее поведение)
| Ручка | Тип | По умолчанию | Было |
|---|---|---|---|
| `jump_hold_time` | float, с | 0.0 = выкл. | новая |
| `jump_peak_time` | float, с | 0.0 = выкл. | новая |
| `jump_buffer_time` | float, с | 0.0 = выкл. | новая |
| `wall_stick_axis` | float, `@export_range(-1, 1)` | 0.3 | литерал `0.3` в симе. Липнет, пока `стик × стена > wall_stick_axis`: 0.3 = надо жать к стене (как сейчас), −0.3 = липнет сама, отлипает, если жать от стены |
| `wall_decel` | float, м/с² | 0.0 = выкл. (фаз гашения и висения нет, сразу скольжение) | новая |
| `wall_hang_time` | float, с | 0.0 | новая |
| `wall_accel` | float, м/с² | 0.0 = обычная гравитация блоба (как сейчас) | новая |
| `wall_slide_max_speed` | float, м/с | 1.4 | `wall_slide_speed` |
| `wall_jump_base_x` | float, м/с | 5.5 | `wall_jump_push` |
| `wall_jump_base_y` | float, м/с | 10.5 | `wall_jump_velocity` |
| `wall_jump_force` | float, м/с | 0.0 | новая |
| `wall_jump_grace_time` | float, с | 0.0 | `wall_jump_grace_ticks` (int) |

Все с `##`-описанием; вкладка «Конфиги» подхватывает их сама (int / float / bool), `to_dict()` перечисляет все ключи (проверка «строк в панели = ключей в cfg» — скриптом, как в прошлый раз).

### `SimPlayer` — новое состояние (в конец `to_dict()`)
```gdscript
enum WallPhase { DECEL, HANG, SLIDE }
var jump_hold: int = 0      ## "jhd": ticks left of the held rise at jump_velocity
var peak_hold: int = 0      ## "pk": ticks left of the apex hang
var jump_buffer: int = 0    ## "jb": ticks a jump press is still remembered
var wall_phase: int = WallPhase.DECEL  ## "wp": phase while stuck to a wall
var wall_timer: int = 0     ## "wt": ticks left of the wall hang
```

### `VolleySim`
```gdscript
## Seconds knob → whole ticks (same on every device).
func _ticks(name: String) -> int:
    return roundi(param(name) * TICK_RATE)
```

### Тик блоба — правила
- **Буфер:** `jump_request = jump_pressed or jump_buffer > 0`. Прыжок (с пола или от стены) тратит буфер. Иначе: новое нажатие → `jump_buffer = _ticks("jump_buffer_time")`, без нажатия → `max(jump_buffer - 1, 0)`. При `jump_buffer_time = 0` буфер всегда 0 → как сейчас.
- **Прыжок с пола:** `on_floor and (jump_held or jump_request)` → `vy = jump_velocity`, `jump_hold = _ticks("jump_hold_time")`, `peak_hold = 0`.
- **Прыжок от стены:** сторона = `cling`, иначе сторона запаса (`wall_grace > 0`). `not on_floor and jump_request` → `vx = -стена × wall_jump_base_x + axis × wall_jump_force`, `vy = wall_jump_base_y`, `jump_hold = 0`, `wall_grace = 0`, `wall_phase = DECEL`.
- **Вертикаль в воздухе** (`cling == 0`), по порядку:
  1. `jump_hold > 0`: прыжок зажат → `vy = jump_velocity`, `jump_hold -= 1`, гравитации нет; отпущен → `jump_hold = 0`, дальше п. 3.
  2. `peak_hold > 0`: прыжок зажат → `vy = 0`, `peak_hold -= 1`; отпущен → `peak_hold = 0`, дальше п. 3.
  3. Гравитация как сейчас (`_blob_gravity`, `fall_speed_max`). Если до неё `vy > 0`, после `vy <= 0`, прыжок зажат и `jump_peak_time > 0` → `vy = 0`, `peak_hold = _ticks("jump_peak_time")`.
  - Руль в воздухе × `jump_hang_accel_mult`, если `peak_hold > 0` или `_in_jump_hang()`.
- **Вертикаль на стене** (`cling ≠ 0` с прошлого тика):
  - `wall_decel = 0` → прежняя ветка: обычная гравитация (п. 3 выше), в конце тика `vy = max(vy, -wall_slide_max_speed)` — побитово как сейчас.
  - `DECEL`: `vy = move_toward(vy, 0, wall_decel × DT)`; дошла до 0 → `HANG`, `wall_timer = _ticks("wall_hang_time")` (0 → сразу `SLIDE`).
  - `HANG`: `vy = 0`, `wall_timer -= 1`, на 0 → `SLIDE`.
  - `SLIDE`: `wall_accel > 0` → `vy = max(vy - wall_accel × DT, -wall_slide_max_speed)`; иначе обычная гравитация и предел в конце тика.
- **Касание стены** (конец тика, после границ зоны): `cling = стена`, если стена внешняя, блоб в воздухе и `axis × стена > wall_stick_axis`. Новое касание (`cling` был 0) → `wall_phase = DECEL` (или `SLIDE` при `wall_decel = 0`), `jump_hold = 0`, `peak_hold = 0` (на стене вертикалью управляет стена). В `SLIDE` и при `wall_decel = 0` — предел `wall_slide_max_speed`. На стене — `wall_grace = _ticks("wall_jump_grace_time")`, на полу — 0 (как сейчас).
- **Подача:** `jump_hold`, `peak_hold`, `jump_buffer`, `wall_timer` = 0, `wall_phase = DECEL`.

## Поток данных
`MatchSetup.physics` (`physics_classic.tres`) → `to_sim_config()` → `VolleySim.cfg["physics"]` → `param(name)` каждый тик. «Конфиги» → «Включено» пишет в `cfg["physics"]` текущего офлайн-боя, «Сохранить» — в `physics_classic.tres`. Вид (`MatchView`, `BlobView`) читает только `x / y / vx / vy / cling` — не меняется. Бот читает `cfg["physics"]` (`blob_radius`, `ball_*`) и `AiProfile` — новые ручки ему не нужны.

## Сохранение, сеть, производительность
- Все новые величины — int-счётчики в `SimPlayer`; `to_dict()` / `from_dict()` → откат и хеш работают без изменений в `SyncManager`.
- Секунды → тики через `roundi(x × 60)`: одинаково на всех платформах (одно умножение float на целое и округление).
- Эталон хеша меняется: (1) из-за новых ключей `SimPlayer` — проверяем, что без них хеш = прежний; (2) один раз из-за значений Classic.
- Производительность: несколько сравнений на блоба за тик — не заметно.

## Риски
| Риск | Вероятность | Как снизить |
|------|-------------|-------------|
| Рефакторинг `_step_player` незаметно меняет старое поведение | средняя | Значения по умолчанию = старое поведение; после каждого шага хеш без новых ключей = прежний эталон, бот против бота — тот же счёт и касания |
| Бот промахивается на новой физике (выше / дольше в воздухе, липнет к задней стене) | средняя | Шаг 5: бот против бота до 7, при необходимости правка окна прыжка в `ai_normal.tres` |
| «Лазание» по стене повторными прыжками к стене | низкая | Подсказка у `wall_jump_force`: держать меньше `wall_jump_base_x`; Classic 3.0 < 5.5 |
| Тесты механик зависят от чисел Classic | высокая | Тесты механик задают ручки сами в `cfg["physics"]`; от Classic зависят только общие тесты (высота прыжка в диапазоне, бот) |
| Рассинхрон онлайн | низкая | Всё состояние в `SimPlayer`; `test_rollback` и e2e ENet с `lag=bad` |

## Стратегия проверки
- **Автотесты** (`godot --headless --path . --script res://tests/run_all.gd`, в логе нет `SCRIPT ERROR` / `ERROR`):
  - удержание: `vy == jump_velocity` ровно N тиков с зажатым прыжком, отпустил — гравитация в тот же тик;
  - вершина: зажат — `vy == 0` N тиков; отпустил — падает в тот же тик; тап — без зависания;
  - буфер: нажатие за N тиков до пола / стены → прыжок при касании; за N+1 — нет; `0` — как сейчас;
  - стена: липнет без нажатия при `wall_stick_axis < 0`, отлипает от нажатия «от стены»; падение на стену гасится; фазы DECEL → HANG (N тиков) → SLIDE до предела; `wall_decel = 0` — как сейчас;
  - прыжок от стены: без нажатия / от стены / к стене — горизонталь `base_x`, `base_x + force`, `base_x − force`;
  - запас после отлипания в секундах (бывшие тесты в тиках);
  - сохранение / загрузка посреди зависания и фазы стены дают тот же хеш;
  - бот против бота доигрывает до 7 на Classic.
- **Скрипт-проверки** (scratchpad, не в репозиторий): хеш пробы без новых ключей = прежний эталон; строки «Конфиги» = ключи `to_dict()`.
- **e2e:** `online_peer.gd` host + guest локально, `lag=bad` — `mismatches=0`.
- **Ручная проверка:** офлайн-бой, «Конфиги» → «Физика»: высокий и короткий прыжок, зависание, стена (прыгнуть, упасть, отпрыгнуть с нажатием и без), буфер у пола; онлайн PC ↔ Android — плейтест итерации 2 (за рамками кода этой фичи).
