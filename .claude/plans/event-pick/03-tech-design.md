# Техническое устройство

## Данные события (редактор, `.tres`)
`BuffDef` (событие = вид `ENV`) получает:
- `icon: Texture2D` — картинка в окне выбора (нет — буква `letter`);
- `description: String` (многострочный) — как работает событие;
- `levels: Array[EventLevel]` — числа уровней 1…N (N ≤ `event_max_level`). Уровень выше последнего берёт последний; пустой список = числа самих блоков.

`EventLevel` (`buffs/core/event_level.gd`): `values: Array[LevelValue]`.
`LevelValue` (`buffs/core/level_value.gd`): `key` (имя числа, по нему его берут блоки), `title` (подпись в окне; пусто = скрыто), `value`.

Как блоки берут число уровня:
- `ModifierDef.value_key`: пусто — `value`, иначе число уровня бафа (запас — `value`).
- `BuffEffect.level_keys: Dictionary[String, String]` («поле блока → ключ уровня») и `BuffEffect.num(sys, ctx, field)`: число уровня бафа, к которому относится хук (`ctx.source_uid()`), иначе поле блока. Блок читает число через `num` — первые: `SpawnHazardEffect.speed`, `EveryTicksEffect.period_time`. Остальные блоки переводятся на `num`, когда их событие настраивают.
- Баф без уровня (уровень 0: таймер событий, пикапы) всегда берёт числа блоков — поведение старых бафов не меняется.

`BuffSystem.level_value(uid, key, fallback)`: баф по uid → `def.levels[min(level, size) − 1]` → значение по ключу.

## Правила (`RuleSet`)
| Поле | По умолчанию | Смысл |
|---|---|---|
| `event_pick_enabled` | true | выбор события после гола |
| `event_pick_time` | 10.0 | секунд на выбор |
| `event_pick_offers` | 3 | вариантов в выборе |
| `event_max_level` | 4 | на этом уровне событие уходит из пула игрока |
| `event_pick_duration_time` | −1 | сколько действует выбранное событие, с; −1 = до конца матча |
| `env_enabled` | **false** (было true) | таймер событий для всех |

`BuffsSwitch` выключает и `event_pick_enabled`. `DeterminismProbe` без хаоса — тоже.

## Состояние (`SimState`, в конец `to_dict`)
- `pick_team`, `pick_player` — кто выбирает (−1 = выбора нет);
- `pick_offers: Array[int]` — id предложенных событий;
- `pick_choice` — выбранный вариант (−1 = нет). После выбора `pick_team` = −1, а `pick_offers` / `pick_choice` остаются до следующего выбора (лог, окно);
- `event_levels: Array[PackedInt32Array]` — на игрока: `[id, уровень, id, уровень…]` в порядке выбора.
- `pick_ready: Array[bool]` — на игрока: выбор доступен (в начале матча true);
- `rally_teams: int` — битовая маска команд, касавшихся мяча в этом розыгрыше (`VolleySim.register_touch`, сброс в `reset_touches` на подаче).
- `SimBuff.level` (ключ `lv` в снимке только при уровне > 0: снимки старых бафов не меняются).

Эталонные хэши детерминизма пересчитываются один раз.

## Фаза `EVENT_PICK`
- `VolleySim.Phase.EVENT_PICK` (в конец enum), `EventPickPhase` в `phases/`.
- События FSM: `PICK_EVENT` (`POINT` → `EVENT_PICK`), `PICK_DONE` (`EVENT_PICK` → `SERVE`).
- `PointPhase.tick`: нет победителя и `EventPool.can_pick(sim)` → `PICK_EVENT`, иначе `NEXT_SERVE`.
- `SimPhase.freezes_world()` (по умолчанию false; у `EventPickPhase` true): `VolleySim.step` тогда тикает только фазу — без игроков, объектов, бафов и директоров.
- FSM синхронизируется со `state.phase` в начале `step` (раньше — в середине; состояние это не меняет).
- `enter`: выбирающий = первый игрок команды, не забившей (`state.point_team`); варианты — `EventPool.draw_offers`.
- `tick`: ввод выбирающего (`sim.input(i)`): `"e"` 1…n — выбрать вариант, `"c"` = 1 при выбранном — применить. `phase_ticks` ≥ `event_pick_time` → применить выбранный, иначе случайный (`sys.rng`).

## Пул (`buffs/core/event_pool.gd`, статические функции)
- `pool(catalog)` = `catalog.deck(ENV)`;
- `level_of(state, player, def_id)`, `available(sim, player)` (уровень < `event_max_level`);
- `draw_offers(sim, player)` — до `event_pick_offers` разных id;
- `chooser(state)`; `skip_reason(sim)` — почему после очка нет выбора: `off` (правило выключено), `nobody`, `own_goal` (бит забившей команды не стоит в `rally_teams`), `used` (`pick_ready` выбирающего = false), `empty` (пул пуст); "" = выбор будет; `can_pick(sim)` = `skip_reason` пустая;
- `on_point(state, team)` (из `PointPhase.enter`) — `pick_ready` = true всем игрокам забившей команды;
- `is_ready(state, player)`, `touched(state, team)`;
- `apply(sim, player, def_id, team)` — `pick_ready[player]` = false; уровень + 1; баф этого события от этого игрока на команду уже есть → поднять `level`, иначе `grant(def, TEAM, team, player, level)` + `ACTIVATE`; время — `event_pick_duration_time`.

## Ввод
- Ключи `"e"` (0 = нет, 1…n) и `"c"` (0/1); отсутствие ключа = 0. `VolleySim` держит ввод текущего тика (`input(i)`), фаза читает его.
- `MatchInputs.set_pick(choice, confirm)` / `clear_pick()`: локальные слоты добавляют их к вводу.
- Бот: `AiOpponent.decide` в `EVENT_PICK`, если выбирает он, через `AiProfile.event_pick_delay` отдаёт `{"e": k, "c": 1}`.

## UI
- `src/game/scenes/game/event_pick/`: `event_pick.tscn` (затемнение, окно ожидания, окно выбора), `event_option.tscn` (шаблон кнопки), `event_info.tscn` (описание), `event_param_row.tscn` (шаблон строки «параметр — число»). Экземпляр — в `hud.tscn` под паузой. Подписывается на `GameEvents` сам.
- `GameEvents`: `ev_event_pick_changed(info)` (game → окно), `ev_event_pick_selected(index)`, `ev_event_pick_confirmed()` (окно → game).
- `game.gd` каждый кадр сверяет выбор в `SimState` с показанным и шлёт `info` только при изменении: `mode` ("" / `choose` / `wait`), `seconds`, `selected`, `offers` (название, иконка, цвет, буква, описание, уровень после выбора, параметры). Описания строит из `BuffDef` — окно не знает симуляцию. После выбора сбрасывает `set_pick`.

## Лог и отладка
- `MatchEventGate`: `INFO match event_pick_start player= team= offers=` и `event_pick player= buff= name= level= team=` по подтверждённым тикам; на тике очка, если выбора не будет (и матч не выигран), — `event_pick_skip player= team= reason=own_goal|used|empty`.
- «Бафы»: правка `levels`, `description` в редакторе каталога (`EventLevel`, `LevelValue` — в `buff_block_types.tres`); `event_pick_enabled` в «Все бафы»; уровни событий игроков в строке состояния. Правила — во вкладке «Конфиги» (`RuleSet`).

## Значок «С» (HUD)
- `hud_pick_badge.tscn` + `HudPickBadge` (`show_badge(info)`: `shown`, `ready`; недоступен — цвет буквы `used_color` и прозрачность `used_alpha`).
- В `hud.tscn` три экземпляра: `PickBadgeA` (над `BuffTimerA`), `PickBadgeB` (над `BuffTimerB`), `PickBadgeTouch` (над `ActionButton` виртуального управления). P1 на тач-экране — `PickBadgeTouch`.
- `GameEvents.ev_pick_ready_changed(local_index, info)`; `game.gd` `_update_pick_ready()` каждый кадр: `shown` = `event_pick_enabled`, `ready` = `pick_ready` и пул не пуст; шлёт только при изменении.

## НЛО (образец)
- `ufo.tres`: `description`, 4 уровня: `rocket_speed` («Скорость снаряда») 10 / 15 / 20 / 25, `fire_period` («Выстрел раз в, с») 2 / 1.5 / 1.0 / 0.8.
- `ufo_ship.tres`: `EveryTicksEffect.level_keys = {period_time: fire_period}`, `SpawnHazardEffect.level_keys = {speed: rocket_speed}`, прицел — новый `TargetTeamSelector` (случайный блоб в игре из команды-цели бафа; у глобального бафа — из всех, как `RandomInPlaySelector`).

## Риски
- **Рассинхрон:** выбор — только ввод и `sys.rng`, всё в `SimState`. Тест save/load посреди выбора.
- **Ложное окно после отката:** окно строится по предсказанному состоянию, выбор начинается через `point_pause_ticks` после гола, к этому времени гол уже подтверждён.
- **Старые события бьют по всем:** модификаторы `To.ALL` у Луны и других не смотрят на цель. Перевод на `To.TARGET` — при настройке каждого события.

## Как проверять
- `tests/cases/test_event_pick.gd`: переход в выбор, заморозка, подтверждение, таймер, случайный выбор, прокачка, уход из пула, пустой пул, числа уровня НЛО, `value_key`, save/load посреди выбора; автогол без выбора; выбор тратится и возвращается очком; строка `event_pick_skip`.
- Полный набор тестов + e2e ENet; ручной матч против AI в редакторе.
