# Технический дизайн: Итерация 3 — Хаос

> Статус: **черновик на согласовании**. Запрос пользователя (2026-12-05): бафы технически максимально гибкие — легко подменять и переставлять, как можно больше переиспользования кода.

## Обзор решения
Баф не пишется скриптом целиком, а **собирается в `.tres` из маленьких переиспользуемых блоков**: модификаторы чисел, эффекты (взрыв, спавн объекта, телепорт, пинок, выдача в слот…), правила размещения, движения и выбора цели. Блоки — Resource-скрипты без состояния; всё изменяемое по ходу матча — в `SimState` (экземпляры бафов, объекты мира, таймеры). Ядро (`BuffSystem`) только хранит состояние, вызывает хуки в фиксированном порядке и даёт эффектам фиксированный набор действий (`grant`, `spawn_hazard`, `despawn`, `apply_impulse`, `teleport`, `explode`, `knock_out`, `register_touch`, `rng`).

Порядок блоков в массиве `.tres` = порядок выполнения; порядок бафов в каталоге = порядок хуков. Поменять поведение = переставить или заменить блоки в инспекторе; новый блок = один маленький скрипт, который сразу доступен всем бафам. Ни одного `if def_id == X` в ядре.

## Варианты
| Вариант | Плюсы | Минусы |
|---------|-------|--------|
| A: Скрипт на баф (`BuffDef` + свой `BuffBase` с хуками, как в `architecture.md` §5) | Просто читать, мало абстракций | Логика дублируется (взрыв в самоуничтожении и ракете, спавн в портале, ноге, НЛО); поменять поведение = править код; блоки не переставить |
| **B: Составные бафы из блоков-ресурсов** | Взрыв, спавн, телепорт, выдача в слот — по одному разу и для всех; новый баф чаще всего = `.tres` без кода; порядок и состав меняются в инспекторе; уникальная логика — свой блок (escape hatch) | Больше мелких файлов; нужно уметь читать «рецепт» в `.tres`; «Конфиги» должны править вложенные ресурсы |
| C: ECS / шина событий внутри симуляции | Максимум общности | Перебор для 12 бафов; лишние аллокации и косвенность в горячем цикле отката; ломает простую модель `SimState` |

**Выбран: B** — единственный, который даёт «подменять и переставлять» без кода и не дублирует логику. От C берём только идею упорядоченного списка систем (`SimSystem`), от A — возможность написать свой блок, если готовых не хватает.

Осознанное отступление от правила «абстракция только со второго использования» (`architecture.md`): каждый вид блока (эффект, размещение, движение, селектор) имеет ≥ 2 применений уже в итерации 3 или прямо назван в GDD для следующих бафов (см. таблицу «Кто чем пользуется»). Правила `buffs.md` и `architecture.md` §5 обновляются в том же коммите.

## Архитектура

```
game.tscn ──@export──► BuffCatalog (.tres, статичен на сборку, как классы фаз)
   │                     ├ buffs:   [BuffDef …]       порядок = порядок хуков
   │                     ├ hazards: [HazardDef …]     объекты мира
   │                     ├ systems: [SimSystem …]     PickupSpawner, EnvDirector — порядок = порядок тика
   │                     └ empty_action: BuffDef      что делает «Действие» с пустым слотом (self_destruct)
   ▼
VolleySim.reset(cfg, catalog)
   ├ cfg (plain Dictionary: physics, arena, rules, team_sizes, seed, characters)   ← MatchSetup.to_sim_config()
   ├ state: SimState  (+ buffs[], hazards[], next_uid, env_*, pickup_*; SimPlayer.slot/out/ah; SimBall.warp)
   └ buffs: BuffSystem (RefCounted, без состояния кроме ссылок)
        ├ param(name, target)        пресет ⊕ модификаторы активных бафов
        ├ хуки: on_grant/on_activate/on_tick/on_contact/on_rally_end/on_expire
        │       on_hazard_tick/on_ball_overlap/on_player_overlap/on_bounds
        └ действия: grant, expire, spawn_hazard, despawn, apply_impulse, teleport, explode,
                    knock_out, register_touch, rng
```

### Данные (Resource, без состояния)
```
BuffDef                     id:int, kind: PASSIVE|PICKUP|ENV|ACTION, title, letter, color
  duration_time (-1 = навсегда), stack: REFRESH|STACK|IGNORE, rally_scoped: bool, weight (колода)
  modifiers:   [ModifierDef]          действуют, пока баф активен
  hooks:       [HookBinding]          HookBinding = {hook: Hook, effects: [BuffEffect]}
ModifierDef                 param: StringName, applies_to: TARGET|BALL|TARGET_TEAM|OPPONENTS|ALL|NET, op: SET|MUL|ADD|MIN|MAX,
                            value, ramp_in_time, ramp_out_time      ← плавный вход/выход (сетка едет, гигант растёт)
HazardDef                   id:int, shape: CIRCLE|RECT, w, h, life_time, hits_ball, hits_players, hits_bounds
  motion: HazardMotion
  hooks:       [HookBinding]          (SPAWN, TICK, BALL_OVERLAP, PLAYER_OVERLAP, BOUNDS, DESPAWN)
ParamLimits                 param → min/max: страховка, когда бафы складываются (радиус ≤ 1,5 м, сетка ≤ потолок − 1 м)
BuffEffect                  run(sys: BuffSystem, ctx: BuffContext)        ← база всех эффектов
HazardPlacement             place(sys, ctx) -> Vector2 (м)                ← где появится объект
HazardMotion                step(sys, hazard)                             ← как объект движется
TargetSelector              select(sys, ctx) -> Array[int] (игроки)       ← на кого действует
SimSystem                   tick(sys) / on_rally_end(sys) / on_serve(sys) ← директора
```
`BuffContext` — один переиспользуемый объект на симуляцию (не в состоянии): `buff` (экземпляр), `hazard`, `player`, `ball`, `source_player`. Заполняется ядром перед каждым хуком.

### Состояние (`SimState`, в конец `to_dict()`)
| Поле | Тип | Зачем |
|---|---|---|
| `buffs[]` → `SimBuff` | `uid, def, target_kind, target, ticks_left, a, b` | Активные бафы. **Модификаторы не хранятся отдельно**: они выводятся из активных бафов и их `BuffDef.modifiers` — снимок меньше, рассинхрону негде взяться |
| `hazards[]` → `SimHazard` | `uid, def, x, y, vx, vy, w, h, ticks_left, owner, source, link, cooldown, a, b, c` | Все объекты мира: пикапы на корте, кольца портала, нога, НЛО, ракеты, вспышки взрывов. Новый баф не меняет схему |
| `next_uid` | int | Сквозная нумерация бафов и объектов (связи, логи, вид) |
| `pickup_ticks`, `pickup_team` | int | Таймер и очередь зоны `PickupSpawner` |
| `env_ticks`, `env_def`, `env_warn`, `env_last` | int | Состояние `EnvDirector` |
| `SimPlayer.slot` / `out` / `ah` / `warp` | int / bool / bool / int | Пикап в слоте (-1 пусто), выбыл до подачи, «Действие» было зажато, счётчик телепортов |
| `SimBall.warp` | int | Счётчик телепортов мяча — вид не сглаживает такой скачок |

Нет отдельных `pickups[]` и `modifiers[]` из `architecture.md` §4: пикап на корте — это `SimHazard` с `HazardDef` «пикап», модификаторы — производная от `buffs[]`. Нет `state.view`: угол камеры — обычный параметр `view_angle` (`ArenaPreset`, 0°), его меняет модификатор; вид читает `param("view_angle")`. Тогда «наклон экрана» в итерации 4 — это `.tres` с `SET view_angle 20`.

### `param(name, target)` — любое число любого пресета
- Ищет базу в `cfg["physics"]`, затем `cfg["arena"]`, затем `cfg["rules"]` (тест следит, что ключи не пересекаются). Live-правки «Конфиги» видны сразу — кэша базы нет.
- **Ни одного прямого чтения `cfg` в симуляции**: все числа физики, арены и правил (в том числе `half_width`, `ceiling`, `net_half_width`, `floor_score_y`, `serve_*`, `max_touches`, `ball_substeps`, `touch_cooldown_ticks`…) идут через `param` / `param_i` / `param_b`. Тогда любой будущий баф на любое число — это `.tres`.
- Индекс модификаторов — производная от `state.buffs`: пересобирается, когда бафы появились или ушли, и после `load_state` (флаг «грязный»). Имени нет в индексе → сразу база (без бафов тик стоит как сейчас).
- Порядок: `SET` (последний по массиву побеждает) → все `MUL` → все `ADD` → `MIN` / `MAX` → `ParamLimits`. Вклад модификатора с `ramp_in_time` / `ramp_out_time` плавно растёт от нейтрального (×1, +0) по возрасту бафа и так же уходит к концу — без отдельного кода «сетка едет» или «блоб растёт».
- Цель подходит, если `applies_to` совпало: `TARGET` = игрок, на котором баф (у глобального бафа — все), `BALL`, `TARGET_TEAM`, `OPPONENTS`, `ALL`, `NET` (сетка с индексом цели; без индекса — все сетки).
- `param_i` / `param_b` для int и bool ручек (`ball_substeps`, `max_touches`, `snap_move`…): их тоже могут менять бафы (`SET`).
- Все чтения `blob_radius`, `gravity`, `ball_*`, `hit_*` получают цель (игрок / мяч / сетка). `player_limits(team)` → `player_limits(player)`.

### Геометрия следует за параметрами
`SimNet.top` / `half_w`, стены (`half_width`), потолок и границы зон в начале каждого тика пересчитываются из `param(…)` (детерминированно, значения в снимке). Сетка выше, ниже, толще, корт уже или шире, потолок ниже — всё это модификаторы, коллизии и вид подхватывают сами. Отдельная ручка `net_move_speed` не нужна — плавность даёт `ramp_in_time`.

### Хуки — расширяемый список
`Hook` — enum, баф хранит пары «хук → эффекты». Новый хук = новое значение enum + один вызов `sys.fire(Hook.X, ctx)` в нужном месте ядра; ни `BuffDef`, ни существующие бафы не меняются. `BuffContext` позволяет эффекту **изменить или отменить** то, что ядро сделает дальше: `ctx.handled` (касание уже обработано — нога заменяет обычный удар), `ctx.cancel` (например, будущий батут отменяет очко за пол), `ctx.input` (будущие «пьяное управление», клон).

| Хук | Где в ядре | Итерация 3 | Дальше (GDD) |
|---|---|---|---|
| `GRANT`, `ACTIVATE`, `TICK`, `EXPIRE`, `RALLY_END` | `BuffSystem` | все | все |
| `CONTACT` (блоб коснулся мяча, `handled`) | `_collide_players`, `_step_stuck` | супер-нога | руки-хваталки, липкий, магнит |
| `SPAWN`, `HAZARD_TICK`, `BALL_OVERLAP`, `PLAYER_OVERLAP`, `BOUNDS`, `DESPAWN` | объекты | портал, нога, НЛО, ракета, пикап | затопление, кусок потолка, батут |
| `INPUT` (`ctx.input`) | перед шагом игрока | — | клон, инверсия управления |
| `LAND`, `JUMP` | шаг игрока | — | землетрясение, двойной прыжок |
| `BALL_FLOOR` (`cancel`) | перед `RALLY_LOST` за пол | — | батут, щит |
| `SERVE` | `ServePhase.enter` | возврат выбывших | бафы «на подачу» |

В итерации 3 заводятся только хуки из колонки «Итерация 3» плюс `SERVE`; остальные добавляются вместе с первым бафом, которому нужны.

### Порядок тика (`VolleySim.step`)
1. `tick += 1`, `_sync_soft_body`, геометрия из параметров.
2. Игроки шагают (выбывшие пропускаются), физика — через `param(…, player)`.
3. **«Действие»**: по игрокам в порядке индексов, фронт `a` и фаза PLAY → `on_activate` бафа из слота или `catalog.empty_action`.
4. **Объекты**: по `hazards[]` — `motion.step`, `on_tick`, затем пересечения с игроками (`on_player_overlap`) и границами (`on_bounds`).
5. **Фаза** (`phase.tick()`): мяч, сабстепы. В каждом сабстепе после игроков — `on_ball_overlap` объектов с `hits_ball`. Касание блобом → `on_contact` бафов этого игрока (в обеих точках удара: `_collide_players` и `_step_stuck`).
6. **Бафы**: `on_tick`, `ticks_left -= 1`, истекшие → `on_expire`, удаляются их объекты (`source = uid`).
7. **Объекты**: `ticks_left -= 1`, истекшие → `on_despawn`, удаление.
8. **Системы** по порядку каталога: `PickupSpawner.tick`, `EnvDirector.tick` (весь `rng` — здесь и в эффектах, только внутри `step()`).

`PointPhase.enter` → `on_rally_end` бафов и систем: бафы с `rally_scoped` истекают. `ServePhase.enter` → `out = false`, `on_serve` систем.

### Блоки и кто ими пользуется
| Блок | Что делает | Бафы итерации 3 |
|---|---|---|
| `ModifierDef` | Меняет число | Гигант, Луна, Ускорение, Сетки, Вверх ногами, Прыгун, Толстяк |
| `GrantToSlotEffect` | Кладёт пикап в слот (учитывает `pickup_replace_full_slot`) | Пикап: касание блобом, касание мячом |
| `AddBuffEffect` (`to`: селектор) | Вешает баф на цель | Пассивки на старте, события, «дождь бафов» и мини-соперник дальше |
| `SpawnHazardEffect` (`at`: размещение, `pair`, `aim`) | Создаёт объект или пару, опционально с начальной скоростью на цель | Портал (пара), Нога, НЛО, Ракета, Вспышка взрыва, Пикап на корте |
| `ExplodeEffect` | Толкает мяч и блобов в радиусе (× `knockback_mult`), опц. касание, вспышка | Самоуничтожение, Ракета |
| `KnockOutEffect` | Игрок выбывает до подачи | Самоуничтожение |
| `TeleportToLinkEffect` | Переносит мяч к связанному объекту, `warp += 1`, кулдаун пары | Портал (оба кольца) |
| `KickBallEffect` | Задаёт мячу скорость по вектору к сетке, касание владельца | Нога: пересечение с ногой и касание блобом |
| `DespawnSelfEffect`, `ExpireSourceEffect` | Убирает объект / завершает свой баф | Ракета, Нога, Пикап |
| `EveryTicksEffect` (обёртка) | Запускает вложенные эффекты раз в N тиков | НЛО стреляет |
| Размещения: `AtSource`, `OwnerColumn`, `MirrorNextZone`, `RandomInZone` | Где появится объект | Ракета/вспышка, вход портала, выход портала, пикапы |
| Движения: `Static`, `Linear`, `FollowOwner`, `PingPong` | Как движется | Портал/пикап, ракета, нога, НЛО |
| Селекторы: `Owner`, `Overlapping`, `LastToucher`, `RandomInPlay`, `All`, `Opponents` | На кого | Почти все эффекты |
| Системы: `PickupSpawner`, `EnvDirector` | Директора по `rng` | Пикапы, события |

### Как собраны бафы (рецепты `.tres`)
| Баф | Рецепт |
|---|---|
| Гигант (PICKUP, 6 с, REFRESH) | `modifiers: [blob_radius MUL 2 → TARGET]` |
| Портал (PICKUP, 8 с, rally_scoped) | `on_activate: [SpawnHazard(portal_ring, at OwnerColumn(2.8), pair portal_ring at MirrorNextZone)]`; `portal_ring.on_ball_overlap: [TeleportToLink(0.25 с)]` |
| Супер-нога (PICKUP, 4 с, rally_scoped) | `on_activate: [SpawnHazard(leg, FollowOwner)]`; `leg.on_ball_overlap: [KickBall, ExpireSource]`; `on_contact: [KickBall, ExpireSource]` (истечение бафа убирает ногу) |
| Самоуничтожение (ACTION) | `on_activate: [Explode(2.2 м, 15, 7, касание), KnockOut(Owner)]` |
| Пикап на корте (HazardDef) | `on_player_overlap: [GrantToSlot(Overlapping), DespawnSelf]`; `on_ball_overlap: [GrantToSlot(LastToucher), DespawnSelf]`; какой баф — в `hazard.a` |
| Луна / Ускорение / Сетки (ENV) | только `modifiers` |
| Вверх ногами (ENV, 8 с) | `modifiers: [view_angle SET 180 → ALL]` |
| НЛО (ENV, 10 с) | `on_activate: [SpawnHazard(ufo, PingPong)]`; `ufo.on_tick: [EveryTicks(1.5 с, [SpawnHazard(rocket, AtSource, aim RandomInPlay, 7 м/с)])]`; `rocket.on_player_overlap/on_ball_overlap/on_bounds: [Explode(1.2 м, 8, 8), DespawnSelf]` |
| Прыгун, Толстяк (PASSIVE, -1) | только `modifiers` (`jump_velocity`, `knockback_mult`, `move_speed`, `hit_speed`…) |

## Расширяемость: бафов будет много
Пользователь (2026-12-05): «В будущем бафов будет ещё больше — меняют размеры сетки, физику и многое другое». Что для этого заложено сразу:

| Что захотят менять | Как это делается | Код ядра |
|---|---|---|
| Любое число физики, арены, правил — на игрока, команду, соперников, мяч, сетку или всех | `ModifierDef` в `.tres` | нет |
| Размеры сетки, корта, потолка, высоту пола для очка | Модификатор; геометрия пересчитывается из параметров каждый тик | нет |
| Плавное появление и уход эффекта | `ramp_in_time` / `ramp_out_time` у модификатора | нет |
| Камера: переворот, наклон, позже тряска и темнота | Параметры вида (`view_angle`, дальше `view_*`) + модификатор | нет; вид читает параметр |
| Новое поведение из готовых действий | Рецепт из блоков | нет |
| Новое действие (магнит тянет мяч, руки держат мяч) | Новый блок-эффект или движение, сразу для всех | один скрипт |
| Новый момент срабатывания (приземление, мяч у пола, ввод) | Значение `Hook` + один `sys.fire` | одна строка в ядре |
| Новый директор (раздача бафов, недели) | Новая `SimSystem` в списке каталога | один скрипт |
| Перебор при складывании бафов | `ParamLimits` | нет |

Что потребует разовой правки устройства мира (как и в `architecture.md` §5): мультимяч (обход всех `balls` вместо `balls[0]`), клон (игрок без своего ввода), твёрдые объекты, от которых отскакивают мяч и блобы (батут, кусок потолка — общая коллизия как у сетки), желе на одного игрока (сейчас `soft_body` общий на матч). Делаются вместе с первым бафом, которому нужны.

Чтобы 50+ бафов не превратились в хаос в файлах:
- **Папка на баф**: `volley_sim/buffs/defs/<name>/` — `BuffDef`, его `HazardDef`, редкий свой блок; вид — `features/buff_fx/<name>/`.
- **Каталог — явный список** (порядок = детерминизм); тест падает, если `.tres` из `defs/` не попал в каталог или у двух бафов один id.
- **Вкладка «Бафы» и «Конфиги» строятся из каталога**: новый баф сразу получает кнопку «выдать / запустить» и свои числа в «Конфиги».
- **Тесты на каждый новый баф пишутся сами**: общий прогон по каталогу (выдача → активация → истечение) и **хаос-прогон** — долгий матч со случайной выдачей бафов всего каталога, с save/load посреди и двумя симуляциями на одном каталоге. Баф, который забыл что-то положить в состояние или хранит его в ресурсе, ловится без отдельного теста.

## Панель отладки: бафы видны и меняются
Весь код — в `debug_panel/` (игра о панели не знает, `architecture.md`).

- **`ResourceInspector`** (`debug_panel/widgets/resource_inspector/`): строит строки из `get_property_list()` любого Resource — float / int / bool (как сейчас `ConfigFieldRow`), enum (`OptionButton` из `hint_string`), строка-параметр (выпадающий список ключей physics / arena / rules — инспектору передают `string_options`), ссылка на `BuffDef` / `HazardDef` (выпадающий список из каталога), вложенный Resource (свёрнутая группа + «сменить тип»), массив Resource (элементы с «+», «✕», «↑», «↓»; «+» предлагает типы из списка блоков, подходящие по базовому классу). Шлёт `ev_changed(resource)`.
- **«Конфиги» переезжают на `ResourceInspector`** (второе применение — один редактор вместо двух); заодно у пресетов начинают правиться enum-поля.
- **Список типов блоков** `debug_panel/panels/buffs_debug/buff_block_types.tres` (`Array[Script]`); тест падает, если скрипт из `buffs/{effects,placements,motions,selectors,systems}` в него не попал.
- **`BuffsDebugTab`** (`always_open`): три части из `02-design.md`. Живое состояние читает `sim.state` раз в 0,1 с, строки — шаблон `.tscn` + `instantiate()`. Действия зовут действия `BuffSystem` между тиками (как вкладка «Способности» правит состояние). Переключатели пишут в `sim.cfg["rules"]` (`pickups_enabled`, `env_enabled`), «Событие сейчас» — `state.env_ticks = 0`. Онлайн — `accepts` пускает, но действия и сохранение неактивны.
- **Правка на лету**: инспектор меняет загруженный `BuffDef` в памяти → вкладка зовёт `sim.buffs.mark_dirty()` → индекс модификаторов пересобирается на следующем тике.
- **`BuffCatalogSaver`** (по образцу `GamePresetSaver`, только `OS.has_feature("editor")`): «Сохранить» — `ResourceSaver.save(def)` (блоки — встроенные под-ресурсы файла бафа), «Откатить» — `ResourceLoader.load(path, "", CACHE_MODE_REPLACE)`, «Клонировать» — `duplicate(true)` (свои блоки копируются, внешние `HazardDef` общие), новый id = max + 1, папка `defs/<name>/`, запись в каталог и его сохранение; «Удалить» — только бафы, созданные клонированием (метка в `BuffDef`), и только если на них никто не ссылается.
- **Защита онлайна**: вкладка помнит несохранённые правки; при входе онлайн-боя в дерево — красная плашка и `WARN debug buff_catalog_dirty defs=…`.

## Изменения в файлах
### Новые
| Файл | Назначение |
|------|-----------|
| `src/game/scenes/game/volley_sim/buffs/core/buff_def.gd`, `hazard_def.gd`, `modifier_def.gd`, `buff_effect.gd`, `hazard_placement.gd`, `hazard_motion.gd`, `target_selector.gd`, `sim_system.gd`, `buff_context.gd` | Базовые классы данных и блоков |
| `.../buffs/core/buff_catalog.gd` | Каталог: списки, индексы `id → def`, `param → бафы`, проверка уникальности id |
| `.../buffs/core/buff_system.gd` | Хуки, `param()`-стек, действия ядра |
| `.../buffs/effects/*.gd` | 11 эффектов из таблицы |
| `.../buffs/placements/*.gd`, `motions/*.gd`, `selectors/*.gd`, `systems/*.gd` | Блоки из таблицы |
| `.../buffs/defs/*.tres` | 12 `BuffDef` (giant, portal, super_leg, self_destruct, moon, net_up, net_down, flip, ufo, speed, jumper, fatty) + 6 `HazardDef` (pickup, portal_ring, leg, ufo, rocket, blast) |
| `.../buffs/buff_catalog.tres` | Каталог по умолчанию |
| `.../state/sim_buff.gd`, `state/sim_hazard.gd` | Состояние |
| `src/common/characters/character_def.gd`, `character_list.gd`, `characters.tres` | Персонаж: int id, имя, подпись, `passive_buff_id` (int — `common` не знает типов симуляции) |
| `src/features/buff_fx/buff_fx.gd/.tscn`, `buff_fx_set.gd/.tres`, `templates/*.tscn` | Вид: `def id → шаблон`; получает от `MatchView` простые словари `{uid, def, pos_px, size_px}` и активные глобальные бафы, создаёт/убирает узлы по `uid` |
| `src/ui/components/character_chip/` | Чип персонажа (3 окна) |
| `src/game/scenes/menu/pre_battle_window.gd` (+ узлы в `menu.tscn`) | Окно «Против AI» / «Вдвоём»: чип на каждого локального человека + «Играть» |
| `src/common/characters/character_choice.gd/.tres` | Выбор персонажей в сессии (Resource по `@export`, без синглтона) |
| `src/game/scenes/debug_panel/panels/buffs_debug/` | Вкладка «Бафы» (`buffs_debug_tab.gd/.tscn`, `buffs_tab.tres`, шаблоны строк, `buff_block_types.tres`, `buff_catalog_saver.gd`) |
| `src/game/scenes/debug_panel/widgets/resource_inspector/` | Общий инспектор Resource для «Бафы» и «Конфиги» |
| `tests/cases/test_buffs.gd`, `tests/fixtures/number_only_buff.tres` | Тесты (только критичное — решение пользователя) |

### Изменяемые
| Файл | Что меняется |
|------|-------------|
| `volley_sim.gd` | `reset(cfg, catalog)`, `buffs: BuffSystem`, порядок тика, `param` → `BuffSystem`, цели во всех чтениях, «Действие», выбывшие, потолок для блобов, движение сетки |
| `phases/play_phase.gd`, `serve_phase.gd`, `point_phase.gd` | Цели в `param`, `on_ball_overlap` в сабстепах, `on_contact`, выбывшие без столкновений, `on_rally_end`, возврат на подаче |
| `soft_body.gd` | Радиус по игроку |
| `state/sim_state.gd`, `sim_player.gd`, `sim_ball.gd` | Новые поля в конец снимка |
| `src/common/presets/rule_set.gd`, `arena_preset.gd`, `physics_preset.gd` | Новые ручки (`02-design.md` → Параметры), `view_angle`, `knockback_mult` |
| `src/common/setups/slot_setup.gd`, `match_setup.gd`, `*.tres` | `character_id: int`; `to_sim_config()` + `"characters"` |
| `src/entities/blob/jelly/blob_jelly_set.gd/.tres` | Ключ — int id; `.tres` желе Прыгуна и Толстяка |
| `src/game/scenes/game/game.gd`, `game.tscn` | `@export buff_catalog`, `reset(cfg, catalog)`, события HUD |
| `match_view.gd` | Радиус по игроку в кольце снимков, `warp` → без сглаживания и интерполяции, сетки каждый кадр, поворот мира по `view_angle`, данные для `buff_fx` |
| `match_event_gate.gd` | Кроме очков — появление/конец бафов и объектов по `uid` для лога только по подтверждённым тикам |
| `hud.gd/.tscn`, `game_events.gd` | Слоты и плашка события |
| `src/features/virtual_controls/` | Кнопка «Действие» |
| `src/features/ai_opponent/` | Трата пикапа, радиус через данные игрока |
| `src/features/nakama_room/room_flow.gd`, `room_match.gd`, `src/game/scenes/room/room.gd` | Персонажи в `_rpc_hello` / `_rpc_start`, `RoomMatch.characters` |
| `src/game/scenes/menu/menu.gd/.tscn`, `friend_window.gd` | Окна с чипами |
| `config_debug/config_editor.gd`, `config_debug_tab.tscn` | Строки — через `ResourceInspector` (enum-поля заработают и у пресетов); новые ручки `RuleSet` / `ArenaPreset` / `PhysicsPreset` |
| `debug_panel.tscn` | Вкладка «Бафы» в `tab_defs` |
| `determinism_probe.tres`, `tests/cases/test_determinism.gd`, `test_rollback.gd`, `tests/e2e/online_peer.gd`, `input_driver.gd`, `.github/workflows/build.yml` | Новый эталон, прогоны с хаосом и «Действием» |
| `docs/tech/architecture.md` §4–5, `.claude/rules/buffs.md`, `sim.md`, `docs/design/GDD.md`, `.claude/roadmap/i3-chaos.md` | Составные бафы, отличия от §4 (нет `pickups[]`, `modifiers[]`, `state.view`) |

## API и контракты
```gdscript
# BuffSystem — то, что видят эффекты (единственный способ менять мир)
func grant(def_id: int, target_kind: int, target: int, source_player: int = -1) -> int   # uid
func expire(uid: int) -> void
func spawn_hazard(def_id: int, x: float, y: float, owner: int, source: int) -> SimHazard
func despawn(uid: int) -> void
func apply_impulse(body: RefCounted, vx: float, vy: float) -> void     # SimPlayer | SimBall
func teleport(body: RefCounted, x: float, y: float) -> void            # warp += 1
func explode(x: float, y: float, radius: float, ball_push: float, player_push: float, by_player: int, counts_as_touch: bool) -> void
func knock_out(player: int) -> void
func register_touch(player: int) -> bool                                # true = розыгрыш проигран
func rng(n: int) -> int                                                 # 0..n-1 из state.rng
func give_to_slot(player: int, def_id: int) -> bool

# Блоки
class BuffEffect extends Resource:      func run(sys: BuffSystem, ctx: BuffContext) -> void
class HazardPlacement extends Resource: func place(sys: BuffSystem, ctx: BuffContext) -> Vector2
class HazardMotion extends Resource:    func step(sys: BuffSystem, hazard: SimHazard) -> void
class TargetSelector extends Resource:  func select(sys: BuffSystem, ctx: BuffContext) -> PackedInt32Array
class SimSystem extends Resource:       func tick(sys: BuffSystem) -> void; func on_rally_end(...); func on_serve(...)
```
Контракт блоков: **никаких полей, которые меняются во время матча** (только `@export` настройки); `Vector2` допустим только как результат размещения — в состояние пишутся скалярные float; без `sin`/`cos`; случайность только `sys.rng`.

## Поток данных
1. Меню / комната → `MatchSetup` (персонажи по слотам) → `game.initialize` → `sim.reset(setup.to_sim_config(), buff_catalog)` → `BuffSystem` выдаёт пассивки (`grant(passive, PLAYER, i)`).
2. Каждый тик: ввод `{x, j, a}` → `step()` → хуки → состояние.
3. Вид каждый кадр: `MatchView` читает `state` → блобы (радиус из `param`), мяч, сетки, угол мира; `hazards[]` → простые словари → `BuffFx.apply(items)`; активные бафы → `BuffFx.apply_global(def ids)`.
4. HUD: `game.gd` сравнивает слоты и `env_*` с прошлым кадром → `GameEvents.ev_slot_changed(local_index, def_id, out)`, `ev_env_changed(def_id, warn_ticks, ticks_left)`.
5. Лог: `MatchEventGate` по `uid` замечает появление и конец бафов/объектов на каждом (в т.ч. пересчитанном) тике, выпускает строки `INFO match buff_grant/buff_activate/buff_expire/env_warn/env_start/env_end/self_destruct` только после `confirmed_tick()`.

## Сохранение, сеть, производительность
- **Сеть**: по сети по-прежнему только ввод; `a` уже передаётся. Всё изменяемое — в `to_dict()`, `SyncManager` хеширует и сверяет его целиком. Каталог одинаков в одной сборке; правки в «Конфиги» — только офлайн (как сейчас).
- **Снимок**: новые ключи в конце; эталон хеша пересчитывается **один раз** (хаос включён по умолчанию, ключи есть всегда).
- **Производительность**: `param()` без активных бафов на это имя — один поиск в словаре; объекты проверяются с мячом только с `hits_ball` (обычно 0–4 шт.) × 4 сабстепа; `BuffContext` переиспользуется — без аллокаций в горячем цикле. Замер: тест-бенчмарк тика с 6 объектами и 4 бафами (headless) и `physics_ms` в `net_health` на Android.

## Риски
| Риск | Вероятность | Как снизить |
|------|-------------|-------------|
| Блок случайно хранит состояние в общем Resource → рассинхрон | Средняя | Правило в `buffs.md`; тест «две симуляции на одном каталоге идут параллельно и дают те же хеши, что и по отдельности» |
| «Рецепт» в `.tres` трудно читать | Средняя | Понятные имена блоков, `##` подсказки, таблица рецептов в `architecture.md`; общий тест на каждый баф |
| Цена отката растёт с числом объектов | Низкая | Быстрый путь `param()`, лимиты `pickups_max`, бенчмарк в тестах, `physics_ms` на Android |
| Быстрый мяч проскакивает портал или пикап | Средняя | `on_ball_overlap` в каждом сабстепе |
| Портал выглядит как рывок после отката | Средняя | `warp` в снимке кольца вида: при смене — без интерполяции и без сглаживания |
| Пересечение имён ключей physics/arena/rules в `param()` | Низкая | Тест на уникальность ключей |
| Бот не видит модификаторы (читает `cfg` напрямую) | Высокая, неопасно | Радиус и пикап бот берёт из состояния; остальное — как сейчас |

## Приложение: эскиз кода
Эскиз, а не готовый код: имена и сигнатуры — те, что будут в шагах 2–9; детали могут уточниться при реализации (отклонения — в журнал `01-context.md`).

### Данные (`buffs/core/`)
```gdscript
class_name BuffDef
extends Resource
## One buff: what it changes (modifiers) and what it does when (hooks → blocks). Stateless:
## runtime data lives in SimState (SimBuff, SimHazard, player slot).

enum Kind { PASSIVE, PICKUP, ENV, ACTION }
enum Stack { REFRESH, STACK, IGNORE }

## Stable int id: in the snapshot, the player slot, the room protocol. Never reused.
@export var id: int = 0
@export var kind: Kind = Kind.PICKUP
@export var title: String = ""
## Letter of the HUD slot and the pickup stub.
@export var letter: String = ""
## Seconds active; -1 = until the match ends, 0 = one tick (instant actions).
@export var duration_time: float = -1.0
## Granted again while active: refresh the timer, add another copy, or ignore.
@export var stack: Stack = Stack.REFRESH
## Ends with the rally (portal, leg).
@export var rally_scoped: bool = false
## Weight in its kind's deck (pickups, env events); 0 = never drawn.
@export var weight: float = 1.0
@export var modifiers: Array[ModifierDef] = []
@export var hooks: Array[HookBinding] = []


class_name ModifierDef
extends Resource
enum Op { SET, MUL, ADD, AT_LEAST, AT_MOST }
enum To { TARGET, BALL, TARGET_TEAM, OPPONENTS, ALL, NET }
## Any number of physics / arena / rules ("gravity", "net_height", "max_touches"...).
@export var param: String = ""
@export var to: To = To.TARGET
@export var op: Op = Op.MUL
@export var value: float = 1.0
## Seconds to fade in after the grant / out before the end (0 = at once).
@export var ramp_in_time: float = 0.0
@export var ramp_out_time: float = 0.0


class_name HookBinding
extends Resource
enum Hook { GRANT, ACTIVATE, TICK, CONTACT, RALLY_END, SERVE, EXPIRE,
	SPAWN, HAZARD_TICK, BALL_OVERLAP, PLAYER_OVERLAP, BOUNDS, DESPAWN }
@export var hook: Hook = Hook.ACTIVATE
## Run in this order.
@export var effects: Array[BuffEffect] = []


class_name BuffEffect
extends Resource
## One reusable action. Only @export settings, never runtime fields: one instance serves
## every match (and both sims in tests). Changes the world only through `sys`.
func run(_sys: BuffSystem, _ctx: BuffContext) -> void:
	pass
```
`HazardDef` — то же, плюс `shape`, `w`, `h`, `life_time`, `hits_ball / hits_players / hits_bounds`, `motion: HazardMotion`. Базы `HazardPlacement.place(sys, ctx)` (пишет `ctx.x`, `ctx.y` — без `Vector2`, он 32-битный), `HazardMotion.step(sys, hazard)`, `TargetSelector.select(sys, ctx) -> PackedInt32Array`, `SimSystem.tick(sys)` — такие же пустые методы.

### Состояние (`state/`)
```gdscript
class_name SimBuff
extends RefCounted
## One active buff. `def` = BuffDef.id. Modifiers are not stored: they come from the def.
enum Target { GLOBAL, PLAYER, TEAM, BALL }

var uid: int = 0
var def: int = 0
var target_kind: int = Target.GLOBAL
var target: int = -1      # player / team index, -1 = global
var source: int = -1      # player who caused it
var age: int = 0          # ticks since the grant (ramps)
var left: int = -1        # ticks left, -1 = forever
var a: int = 0            # free slots for blocks
var b: int = 0

func to_dict() -> Dictionary:
	return {"u": uid, "d": def, "k": target_kind, "t": target, "s": source, "g": age, "l": left, "a": a, "b": b}
```
`SimHazard`: `uid, def, x, y, vx, vy, w, h, left, owner, source (uid бафа), link (uid пары), cooldown, a, b, c` — тот же приём.

### `BuffSystem` — ядро
```gdscript
class_name BuffSystem
extends RefCounted
## Runs buffs inside VolleySim: the modifier stack behind param(), hooks at fixed tick points,
## and the only verbs effects may use. Keeps no match state: everything lives in sim.state.

const Hook := HookBinding.Hook

var sim: VolleySim
var catalog: BuffCatalog
## param name → [[SimBuff, ModifierDef], ...] of the active buffs (derived from state.buffs).
var _index: Dictionary = {}
var _dirty := true
## Reused contexts, one per nesting depth (a spawn may fire SPAWN of the new object).
var _contexts: Array[BuffContext] = []
var _depth := 0


func mark_dirty() -> void: # grant / expire / load_state / a debug edit
	_dirty = true


func param(name: String, target: RefCounted = null) -> float:
	var base := sim.base_param(name)
	if _dirty:
		_rebuild_index()
	var mods: Array = _index.get(name, [])
	if mods.is_empty():
		return base # fast path: nothing changes this number now
	var value := base
	var mul := 1.0
	var add := 0.0
	var lo := -INF
	var hi := INF
	for entry in mods:
		var buff: SimBuff = entry[0]
		var mod: ModifierDef = entry[1]
		if not _applies(buff, mod, target):
			continue
		var k := _ramp(buff, mod) # 0..1
		match mod.op:
			ModifierDef.Op.SET: value = base + (mod.value - base) * k
			ModifierDef.Op.MUL: mul *= 1.0 + (mod.value - 1.0) * k
			ModifierDef.Op.ADD: add += mod.value * k
			ModifierDef.Op.AT_LEAST: lo = maxf(lo, mod.value)
			ModifierDef.Op.AT_MOST: hi = minf(hi, mod.value)
	return catalog.limits.clamp_param(name, clampf(value * mul + add, lo, hi))


func grant(def_id: int, kind: int, target: int, source: int = -1) -> SimBuff:
	var def := catalog.buff(def_id)
	var same := _find(def_id, kind, target)
	if same != null and def.stack != BuffDef.Stack.STACK:
		if def.stack == BuffDef.Stack.REFRESH:
			same.left = _ticks(def.duration_time)
		return same
	var buff := SimBuff.create(_next_uid(), def_id, kind, target, source, _ticks(def.duration_time))
	sim.state.buffs.append(buff)
	_dirty = true
	_fire_buff(Hook.GRANT, buff)
	return buff


## «Действие» of player i (already edge-detected, phase PLAY).
func on_action(i: int) -> void:
	var player := sim.state.players[i]
	var def_id := player.slot
	if def_id >= 0:
		player.slot = -1
	elif sim.param_b("self_destruct_enabled") and catalog.empty_action != null:
		def_id = catalog.empty_action.id
	else:
		return
	_fire_buff(Hook.ACTIVATE, grant(def_id, SimBuff.Target.PLAYER, i, i))


## Blob i touched the ball: true = a buff took over the hit (the leg kicked it).
func contact(i: int, ball: SimBall) -> bool:
	var handled := false
	for buff in sim.state.buffs:
		if buff.target_kind == SimBuff.Target.PLAYER and buff.target == i:
			handled = _fire_buff(Hook.CONTACT, buff, i, ball) or handled
	return handled


## Timers of all buffs; the ended ones run EXPIRE and take their objects with them.
func tick_buffs() -> void:
	var ended: Array[SimBuff] = []
	for k in sim.state.buffs.size(): # buffs granted inside a hook tick from the next tick
		var buff := sim.state.buffs[k]
		_fire_buff(Hook.TICK, buff)
		buff.age += 1
		if buff.left > 0:
			buff.left -= 1
		if buff.left == 0:
			ended.append(buff)
	for buff in ended:
		end_buff(buff)


func _fire_buff(hook: int, buff: SimBuff, player: int = -1, ball: SimBall = null) -> bool:
	var effects := catalog.buff_effects(buff.def, hook) # prebuilt: no array allocs per call
	if effects.is_empty():
		return false
	var ctx := _push(buff, null, player, ball)
	for effect in effects:
		effect.run(self, ctx)
	var handled := ctx.handled
	_pop()
	return handled
```
Плюс действия: `expire / end_buff`, `spawn_hazard`, `despawn`, `apply_impulse`, `teleport` (`warp += 1`), `explode`, `knock_out`, `register_touch` (общий с `PlayPhase._register_touch`), `give_to_slot`, `rng`, `draw(kind)` (колода по весам: `rng(1_000_000) / 1e6 * сумма весов`), `tick_hazards`, `age_hazards`, `ball_overlaps(ball)`, `update_geometry`.

### Встраивание в `VolleySim` и фазы
```gdscript
var buffs := BuffSystem.new()

func reset(config: Dictionary, catalog: BuffCatalog = null) -> void:
	cfg = config.duplicate(true)
	buffs.setup(self, catalog if catalog != null else BuffCatalog.new())
	# ... zones, nets, players, rng as now ...
	buffs.on_match_start() # passives from cfg["characters"], first timers


func param(name: String, target: RefCounted = null) -> float:
	return buffs.param(name, target)


func base_param(name: String) -> float:
	for section in PARAM_SECTIONS: # ["physics", "arena", "rules"]
		var values: Dictionary = cfg[section]
		if values.has(name):
			return float(values[name])
	push_error("unknown param %s" % name)
	return 0.0


func load_state(saved: Dictionary) -> void:
	state = SimState.from_dict(saved)
	buffs.mark_dirty()
	# ... soft body rings as now ...


func step(inputs: Array) -> void:
	state.tick += 1
	_sync_soft_body()
	buffs.update_geometry()                     # nets, walls, zones from param()
	for i in state.players.size():
		if not state.players[i].out:
			_step_body(state.players[i], _input(inputs, i))
	for i in state.players.size():
		if _action_pressed(i, _input(inputs, i)) and state.phase == Phase.PLAY:
			buffs.on_action(i)
	buffs.tick_hazards()                        # motion, HAZARD_TICK, PLAYER_OVERLAP, BOUNDS
	_sync_fsm()
	(_fsm.get_current_state() as SimPhase).tick()   # BALL_OVERLAP, CONTACT inside
	buffs.tick_buffs()                          # TICK, timers, EXPIRE
	buffs.age_hazards()                         # lifetimes, DESPAWN
	for system in buffs.catalog.systems:        # PickupSpawner, EnvDirector — in catalog order
		system.tick(buffs)
```
```gdscript
# PlayPhase.tick — ball substeps
for _k in substeps:
	ball.x = ball.x + ball.vx * sub_dt
	ball.y = ball.y + ball.vy * sub_dt
	_collide_walls(sim, ball)
	for net in state.nets:
		_collide_net(sim, ball, net)
	if _collide_players(sim, ball):
		return
	sim.buffs.ball_overlaps(ball)   # portal, pickup, leg, rocket — every substep
	if ball.stick > 0:
		return

# PlayPhase._collide_players — after the ball is pushed out of blob i
if player.out:
	continue
if sim.buffs.contact(i, ball):      # the leg kicked: no stick, no usual hit
	_count_touch(sim, ball, i)
	continue
```

### Блоки — примеры
```gdscript
class_name ExplodeEffect
extends BuffEffect
## Blast at the object (or at the owner without one): pushes the ball and blobs away.
## Self-destruct, rockets, later bombs.

@export var radius: float = 2.2
## Speed given at the center (m/s); at the edge `edge_share` of it.
@export var ball_push: float = 15.0
@export var player_push: float = 7.0
@export_range(0.0, 1.0) var edge_share: float = 0.5
## The ball inside the radius counts as a touch of the owner.
@export var counts_as_touch: bool = true
## Visual-only flash object (optional).
@export var flash: HazardDef

func run(sys: BuffSystem, ctx: BuffContext) -> void:
	ctx.locate() # ctx.x / ctx.y = the object, else the owner
	sys.explode(ctx.x, ctx.y, radius, ball_push, player_push, edge_share, ctx.owner, counts_as_touch)
	if flash != null:
		sys.spawn_hazard(flash.id, ctx.x, ctx.y, ctx.owner, ctx.source_uid())


class_name TeleportToLinkEffect
extends BuffEffect
## The ball goes to the linked object (portal pair) at once and keeps its speed.

@export var cooldown_time: float = 0.25

func run(sys: BuffSystem, ctx: BuffContext) -> void:
	var here := ctx.hazard
	var there := sys.hazard_by_uid(here.link)
	if there == null or here.cooldown > 0:
		return
	sys.teleport(ctx.ball, there.x, there.y) # ball.warp += 1: views snap, no smoothing
	here.cooldown = sys.ticks(cooldown_time)
	there.cooldown = here.cooldown


class_name MirrorNextZonePlacement
extends HazardPlacement
## Same spot in the next team's zone (portal exit): x mirrored, y kept.

func place(sys: BuffSystem, ctx: BuffContext) -> void:
	var zones := sys.sim.state.zones
	var from := zones[sys.sim.zone_of(ctx.anchor.x)]
	var to := zones[(from.team + 1) % zones.size()]
	ctx.x = to.x_min + (from.x_max - ctx.anchor.x)
	ctx.y = ctx.anchor.y
```
```gdscript
class_name PickupSpawner
extends SimSystem
## Puts pickups on the court during the rally: zones take turns, the pickup is drawn from the
## pickup deck by weight. The pickup object keeps the buff id in `a`.

@export var pickup: HazardDef

func tick(sys: BuffSystem) -> void:
	var state := sys.sim.state
	if not sys.sim.param_b("pickups_enabled") or state.phase != VolleySim.Phase.PLAY:
		return
	if state.pickup_ticks > 0:
		state.pickup_ticks -= 1
		return
	state.pickup_ticks = sys.rng_ticks("pickup_interval_min_time", "pickup_interval_max_time")
	if sys.count_hazards(pickup.id) >= sys.sim.param_i("pickups_max"):
		return
	var zone := state.zones[state.pickup_team]
	state.pickup_team = (state.pickup_team + 1) % state.zones.size()
	var margin := sys.sim.param("pickup_margin")
	var x := sys.rng_between(zone.x_min + margin, zone.x_max - margin)
	var y := sys.rng_between(sys.sim.param("pickup_min_y"), sys.sim.param("pickup_max_y"))
	var spot := sys.spawn_hazard(pickup.id, x, y, -1, -1)
	spot.a = sys.draw(BuffDef.Kind.PICKUP)
```

### Рецепты в инспекторе (`.tres`)
```
giant.tres  (BuffDef id 10, PICKUP, 6 с, REFRESH)
└ modifiers
  └ ModifierDef  blob_radius · TARGET · MUL 2 · ramp_in 0.2 · ramp_out 0.2

portal.tres  (BuffDef id 11, PICKUP, 8 с, rally_scoped)
└ hooks
  └ ACTIVATE
    └ SpawnHazardEffect  hazard = portal_ring · at = OwnerColumnPlacement(2.8)
                         pair = portal_ring · pair_at = MirrorNextZonePlacement

portal_ring.tres  (HazardDef id 101, CIRCLE 0.55, hits_ball, StaticMotion)
└ hooks
  └ BALL_OVERLAP
    └ TeleportToLinkEffect  cooldown 0.25
```

### Вид
```gdscript
# match_view.gd (контекст боя знает типы симуляции, buff_fx — нет)
var items: Array[Dictionary] = []
for hazard in state.hazards:
	items.append({"uid": hazard.uid, "def": hazard.def, "pos": to_px(Vector2(hazard.x, hazard.y)),
		"size": hazard.w * px_per_m, "left": hazard.left})
buff_fx.apply(items)

# buff_fx.gd: uid → узел; новый uid → шаблон из BuffFxSet по def; пропал → queue_free
```

### Панель отладки
`ResourceInspector` обходит `get_property_list()` ресурса с флагом `PROPERTY_USAGE_EDITOR`: `TYPE_FLOAT/INT/BOOL` → строка числа или флага; `PROPERTY_HINT_ENUM` → `OptionButton`; `TYPE_OBJECT` с `hint_string` = класс (`HazardDef`, `HazardPlacement`…) → выбор из каталога или «сменить тип» + вложенный инспектор; `TYPE_ARRAY` с типом элемента → список элементов с «+ / ✕ / ↑ / ↓». Правка → `resource.set(...)`, `emit_changed()` → вкладка: `catalog.rebuild()`, `sim.buffs.mark_dirty()`.

## Стратегия проверки
- **Автотесты** (`godot --headless --path . --script res://tests/run_all.gd`):
  - `test_buffs.gd` — общий прогон по каждому `BuffDef` каталога: выдача → активация (PICKUP/ACTION) → истечение; после — бафа нет, `param` вернулся к базе, его объекты удалены.
  - Критичные случаи блоков (по решению пользователя — без теста на каждый блок): подбор пикапа (блоб / мяч / занятый слот), выбывание до подачи, портал с кулдауном и `warp`, частота `EnvDirector` — дописываются в `test_buffs.gd` по мере шагов.
  - Каталог: каждый `.tres` из `defs/` в каталоге, id уникальны, ключи physics/arena/rules не пересекаются.
  - Хаос-прогон: долгий матч со случайной выдачей бафов всего каталога, save/load посреди, две симуляции на одном каталоге.
  - Баф только из `.tres` (`tests/fixtures/number_only_buff.tres`) работает без кода.
  - Детерминизм: новый эталон; второй прогон с хаосом и нажатиями `a`; save/load посреди матча с активными бафами и объектами; две симуляции на одном каталоге.
  - `test_rollback.gd` — второй тест с хаосом и `a`.
- **Сборка / e2e**: `online_peer.gd -- chaos=1` (драйвер жмёт `p1_action`) — третий прогон в CI, `mismatches=0`.
- **Ручная проверка**: F5 → «Против AI» с Прыгуном; каждые 10–20 с пикап или событие; вкладка «Бафы» — выдать каждый пикап и запустить каждое событие; онлайн PC ↔ Android с бафами, `mismatches=0`, `physics_ms`.
