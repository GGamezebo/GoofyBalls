# Имплементация: Итерация 3 — Хаос

Статусы: ⬜ не начат · 🔄 в работе · ✅ готово · ⏸ отложен · ❌ отменён

Ветка: `feature/iteration-3-chaos` от `develop` (squash в `develop` в конце, CLAUDE.md → Git).

Общая проверка после **каждого** шага (дальше — «базовая проверка»):
- `godot --headless --path . --script res://tests/run_all.gd` — код выхода 0 и в логе нет `SCRIPT ERROR:` / `ERROR:` / `Parse Error` (кроме «resources still in use at exit»);
- e2e ENet: `godot --headless --path . --script res://tests/e2e/online_peer.gd -- role=host port=24777` и `role=guest port=24777` — `mismatches=0`.

Эталон хеша: основной (`determinism_probe.tres`, хаос выключен в конфиге пробы) меняется **один раз — в шаге 2** (новая схема снимка); эталон хаос-прогона записывается один раз — в шаге 14.

## Шаги

### Шаг 1: `param()` по цели, без прямых чтений `cfg` ✅
- **Цель:** каждое число симуляции читается через `param` / `param_i` / `param_b` с целью; поведение и хеш не меняются.
- **Файлы:** `volley_sim/volley_sim.gd`, `phases/play_phase.gd`, `phases/serve_phase.gd`, `phases/point_phase.gd`, `soft_body.gd`, `match_view.gd`, `tests/cases/test_volley_sim.gd`.
- **Что сделать:**
  - `param(name, target)`: база из `cfg["physics"]` → `cfg["arena"]` → `cfg["rules"]`; `param_i`, `param_b`; `target` пока не используется.
  - Заменить все прямые `cfg[...]` в симуляции (список — `01-context.md`, «Находки»), кроме `team_sizes` и `seed`.
  - Протащить цель: `_on_floor(player)`, `player_limits(player)`, `_blob_gravity(player, vy)`, `_update_wall_contact`, `SimSoftBody.contact / floor_shift` (радиус игрока), `_collide_players`, `_step_stuck`, `_collide_walls(ball)`, `_collide_net(ball, net)`; внешние вызовы `is_on_floor` и `player_limits` (`MatchView`, бот, вкладки отладки).
  - Тест: ключи physics / arena / rules не пересекаются.
- **Готово, когда:** в `volley_sim/` нет `cfg["physics"]` / `cfg["arena"]` / `cfg["rules"]` вне `param*`; эталон хеша прежний.
- **Проверка:** базовая; `grep -rn 'cfg\["' src/game/scenes/game/volley_sim`.
- **Результат проверки:** 575 проверок, 0 падений, эталон хеша прежний; e2e ENet `lag=4g`: host/guest `mismatches=0`.
- **Заметки:** `param_i` / `param_b` / `base_param`, `PARAM_SECTIONS`; `player_limits(player_index)` (было `team` — в 1×1 совпадает, тесты не менялись); `_limits(player)`, `_run_step(player, …)`, `_in_jump_hang(player, vy)`, `_blob_gravity(player, vy)`. Вне симуляции `cfg` читают только бот, вкладки отладки и `config_editor` — их переводим, когда понадобятся модификаторы (бот — шаг 11). `MatchView._layout` читает `half_width` / `ceiling` через `param`.

### Шаг 2: Ядро бафов — данные, состояние, модификаторы, каталог ✅
- **Цель:** баф из одного `.tres` меняет числа по цели; вся новая схема снимка заведена сразу.
- **Файлы:** новые `volley_sim/buffs/core/{buff_def,modifier_def,hook_binding,hazard_def,buff_effect,hazard_placement,hazard_motion,target_selector,sim_system,buff_context,buff_catalog,buff_system,param_limits}.gd`, `state/{sim_buff,sim_hazard}.gd`, `buffs/buff_catalog.tres`, `buffs/defs/moon/moon.tres`, `tests/fixtures/number_only_buff.tres`, `tests/cases/{test_buffs,test_buff_blocks}.gd`; изменяются `state/{sim_state,sim_player,sim_ball}.gd`, `volley_sim.gd`, `game.gd`, `game.tscn`, `determinism_probe.gd/.tres`, `test_determinism.gd`.
- **Что сделать:**
  - Классы данных и блоков из `03-tech-design.md` (база блоков — пустые `run` / `place` / `step` / `select`); `Hook` enum с хуками итерации 3.
  - `SimState`: `buffs[]`, `hazards[]`, `next_uid`, `pickup_ticks`, `pickup_team`, `env_ticks`, `env_def`, `env_warn`, `env_last` — в конец `to_dict()`; `SimPlayer`: `slot`, `out`, `ah`, `warp`; `SimBall`: `warp`.
  - `BuffSystem`: `grant`, `expire`, тик бафов (`ticks_left`, `EXPIRE`, `REFRESH/STACK/IGNORE`), индекс модификаторов с флагом «грязный» (пересборка после `grant` / `expire` / `load_state`), `SET → MUL → ADD → MIN/MAX → ParamLimits`, `ramp_in/out`, цели `TARGET / BALL / TARGET_TEAM / OPPONENTS / ALL / NET`; `param()` уходит в `BuffSystem`; `rng`.
  - `VolleySim.reset(cfg, catalog = null)`: без каталога — пустой (старые вызовы работают); `game.gd` — `@export buff_catalog`; проба — свой экспорт каталога и хаос выключен в её конфиге.
  - `BuffCatalog`: индексы `id → def`, проверка уникальности id (`push_error`).
  - Луна (`gravity`, `ball_gravity` MUL 0.3, GLOBAL, 10 с) — пока выдаётся только тестом.
  - Документы ядра: `.claude/rules/buffs.md`, `sim.md`, `docs/tech/architecture.md` §4–5 (составные бафы, нет `pickups[]` / `modifiers[]` / `state.view`).
- **Готово, когда:** тест выдаёт Луну и тестовый `.tres` → `param` меняется по цели и возвращается после истечения; save/load посреди активного бафа даёт тот же хеш; эталон пересчитан один раз.
- **Проверка:** базовая; `test_buffs.gd` (общий прогон по каталогу), `test_buff_blocks.gd` (порядок операций, ramp, лимиты, быстрый путь, «грязный» индекс после `load_state`), тест каталога (id уникальны, каждый `.tres` из `defs/` в каталоге).
- **Результат проверки:** 604 проверки, 0 падений; эталон хеша пересчитан один раз: `1833619952` → `4185658007` (только новая схема снимка, счёт пробы прежний 7:4); e2e ENet `lag=4g` — `mismatches=0` у обоих.
- **Заметки:** `ParamLimits` сделан списком `ParamLimit` в `BuffCatalog.limits` (без отдельного класса-обёртки). По просьбе пользователя тесты только на критичное: один `test_buffs.gd` (общий прогон по каталогу, порядок стека, баф только из `.tres`, save/load с активным бафом, полнота каталога) вместо `test_buffs` + `test_buff_blocks`. `VolleySim.reset` начинает с пустого `SimState`, чтобы бафы прошлого матча не попали в `param` при постройке. `_next_random` → публичный `next_random` (для `BuffSystem.rng`). Обновлены `.claude/rules/buffs.md`, `sim.md`, `docs/tech/architecture.md` §4–5.

### Шаг 3: «Действие», самоуничтожение, выбывание ✅
- **Цель:** кнопка «Действие» работает; с пустым слотом блоб взрывается и выбывает до подачи.
- **Файлы:** `volley_sim.gd`, `phases/{play,serve,point}_phase.gd`, `buffs/core/buff_system.gd`, новые `buffs/effects/{explode,knock_out}_effect.gd`, `buffs/selectors/owner_selector.gd`, `buffs/defs/self_destruct/self_destruct.tres`, `src/common/presets/{physics_preset,rule_set}.gd` (+ `.tres` пресетов), тесты.
- **Что сделать:**
  - Фронт `a` (`SimPlayer.ah`), только в PLAY → `ACTIVATE` бафа из слота или `catalog.empty_action`.
  - Действия ядра `explode`, `knock_out`, `register_touch`, `apply_impulse`; выбывшие не шагают, не сталкиваются с мячом; `SERVE` возвращает их; `RALLY_END` — истечение `rally_scoped`.
  - Ручки: `knockback_mult` (PhysicsPreset), `self_destruct_enabled` (RuleSet); потолок арены для блобов.
- **Готово, когда:** взрыв отбрасывает мяч и блобов с затуханием к краю радиуса и `knockback_mult`; засчитывается касание, если мяч был в радиусе; выбывший до подачи; удержание кнопки не взрывает повторно; в подаче кнопка игнорируется.
- **Проверка:** базовая; тесты на всё из «Готово, когда»; руками: F5 → «Против AI», `S` в розыгрыше — мяч отлетает, блоб замирает (вид выбывания — шаг 5).
- **Результат проверки:** 616 проверок, 0 падений, эталон хеша прежний (проба не жмёт «Действие»); e2e ENet `lag=4g` — `mismatches=0`. Руками в игре не проверялось (вид выбывания — шаг 5).
- **Заметки:** подсчёт касаний переехал в `VolleySim.register_touch` / `lose_rally` (общий для фаз и бафов); `PlayPhase._impact` → публичный `impact`; в `BuffSystem` уже есть простой `spawn_hazard` (без хуков — шаг 4), чтобы взрыв мог оставить вспышку. Тест — один `test_self_destruct` в `test_buffs.gd`.

### Шаг 4: Объекты мира и пикапы на корте, гигант ✅
- **Цель:** пикапы появляются, подбираются блобом и мячом, гигант работает (в симуляции).
- **Файлы:** `buffs/core/buff_system.gd` (`spawn_hazard`, `despawn`, `give_to_slot`, тик и пересечения объектов), `phases/play_phase.gd` (`BALL_OVERLAP` в сабстепах), новые `buffs/motions/{static,linear}_motion.gd`, `buffs/placements/{at_source,random_in_zone}_placement.gd`, `buffs/effects/{spawn_hazard,despawn_self,grant_to_slot}_effect.gd`, `buffs/selectors/{overlapping,last_toucher}_selector.gd`, `buffs/systems/pickup_spawner.gd`, `buffs/defs/pickup/pickup.tres` (HazardDef), `buffs/defs/giant/giant.tres`, `rule_set.gd`, `arena_preset.gd` (+ `.tres`), тесты.
- **Что сделать:** порядок тика из `03-tech-design.md`; `PickupSpawner` по ручкам `RuleSet` / `ArenaPreset` (`02-design.md` → Параметры), зоны по очереди, колода по `weight`; `pickup_replace_full_slot`; гигант `blob_radius` MUL 2, ramp 0,2 с, 6 с, REFRESH.
- **Готово, когда:** подбор блобом; мячом после своего касания; мимо после подачи; занятый слот в обоих режимах; лимит и время жизни; пикап переживает очко; гигант удваивает радиус и не вылезает из зоны.
- **Проверка:** базовая (e2e теперь со спавном пикапов — `mismatches=0`); тесты на «Готово, когда»; `test_gameplay` (бот против бота) зелёный.
- **Результат проверки:** 649 проверок, 0 падений; эталон хеша не изменился (4185658007). e2e `lag=4g` — `mismatches=0` у обоих. Прогон 2 мин скриптовым вводом с хаосом: 3 пикапа появились, 2 подобраны, матч доигран. Тест `test_pickups_on_court`: подбор блобом, занятый слот в обоих режимах, мяч после подачи насквозь, мяч → последнему коснувшемуся, время жизни, «Действие» тратит слот, гигант ×2 и не выходит из зоны. В игре руками не проверено (визуала нет до шага 5).
- **Заметки:** `BuffSystem`: `despawn`, `give_to_slot`, `tick_hazards`, `ball_overlaps` (каждый сабстеп), `age_hazards`, `tick_systems`, `fire_hazard`, `count_hazards`, `rng_between`, `rng_ticks`, `draw`; `spawn_hazard` зовёт SPAWN, `end_buff` убирает объекты через `despawn`. Блоки: `GrantToSlotEffect`, `DespawnSelfEffect` (`only_if_handled` — отказанный пикап остаётся), `OverlappingSelector`, `LastToucherSelector`, `PickupSpawner` (первый пикап — через интервал после подачи). Отклонение: `static/linear_motion`, `at_source/random_in_zone_placement`, `spawn_hazard_effect` отложены до шагов 7/9 — пока у них нет первого использования. `DeterminismProbe.chaos` (выкл.) отключает пикапы, чтобы эталон оставался «без хаоса».

### Шаг 5: Вид — `buff_fx`, радиус по игроку, слот в HUD, тач-кнопка ✅
- **Цель:** всё из шагов 3–4 видно и управляется с телефона.
- **Файлы:** новые `src/features/buff_fx/{buff_fx.gd,buff_fx.tscn,buff_fx_set.gd,buff_fx_set.tres}`, `buff_fx/{pickup,blast}/*.tscn`; `buffs/defs/blast/blast.tres` (HazardDef вспышки, взрыв её спавнит); изменяются `match_view.gd`, `game.tscn`, `game.gd`, `game_events.gd`, `hud.gd/.tscn`, `src/features/virtual_controls/virtual_controls.gd/.tscn`, `src/entities/blob/blob_view.gd` (полупрозрачность выбывшего).
- **Что сделать:**
  - `MatchView`: в кольцо снимков — радиус игрока (`param`), `out`, `warp` игроков и мяча; при смене `warp` — без интерполяции и сглаживания (`_apply_correction`, `_process`); объекты → простые словари → `BuffFx.apply(items)`; активные глобальные бафы → `BuffFx.apply_global(ids)`.
  - `BuffFx`: `uid → узел`, шаблон по `def` из `BuffFxSet`, без импорта типов симуляции.
  - HUD: `GameEvents.ev_slot_changed(local_index, def_id, out)` от `game.gd`; слот у каждого локального игрока.
  - Тач: кнопка «Действие» (1440, 800), диаметр 140, отдельный указатель от прыжка.
- **Готово, когда:** пикапы видны и мигают перед исчезновением; гигант растёт плавно; выбывший — полупрозрачный силуэт; слот показывает пикап / «💥» / тусклый; на телефоне две кнопки справа.
- **Проверка:** базовая; руками F5 (PC) и APK (Android): пикап → слот → «Действие».
- **Результат проверки:** 664 проверки, 0 падений; e2e `lag=4g` — `mismatches=0` у обоих. В окне (скрипт со скриншотами, бой против бота): пикап на корте с буквой, слот «Г Гигант» → «Действие» → гигант плавно растёт, слот «💥 Взрыв»; взрыв — вспышка, выбывший полупрозрачный, слот тусклый, на подаче возвращается. Тач-кнопку на телефоне руками не проверял (нужен APK).
- **Заметки:** вспышка взрыва — объект `blast.tres` (id 105, 0,35 с), спавнится без источника (иначе баф взрыва с длительностью 0 убирал её в тот же тик). `MatchView`: в кадре радиус, `out`, `warp` тел и объекты; смена `warp` — без интерполяции и без сглаживания (`CorrectionSmoother.reset`). `BuffFx` + `BuffFxSet` (`Dictionary[int, PackedScene]`), шаблоны `PickupFx` (мигает последние 2 с), `BlastFx`. HUD: `HudSlot` (P1 снизу слева, P2 снизу справа), `GameEvents.ev_slot_changed(local_index, info)` из `game.gd`. Отклонения: на телефоне слот P1 показан прямо на кнопке «Действие» (её буква и прозрачность), а не отдельной плашкой над ней; кнопка в (1440, 640), выше и правее прыжка; `BuffFx.apply_global` отложен до шага 8 — глобальных бафов с видом пока нет.

### Шаг 6: Вкладка «Бафы» — состояние и действия ✅
- **Цель:** бафы видны в панели отладки, их можно выдавать и запускать (нужно для ручной проверки следующих шагов).
- **Файлы:** новые `debug_panel/panels/buffs_debug/{buffs_debug_tab.gd,buffs_debug_tab.tscn,buffs_tab.tres}` + шаблоны строк; `debug_panel.tscn` (`tab_defs`).
- **Что сделать:** части 1 и 2 из `02-design.md` → «Панель отладки»; `always_open`; онлайн — только просмотр; строки действий строятся из каталога.
- **Готово, когда:** в офлайн-бою видно слоты, бафы, объекты, таймеры директоров; «В слот», «Сейчас», «Выдать», «Убрать всё», переключатели пикапов работают; онлайн кнопки неактивны.
- **Проверка:** базовая; руками F5 → F3 → «Бафы».
- **Результат проверки:** 670 проверок, 0 падений. В окне (скрипт: панель + бой против бота, скриншоты): видны тик/фаза, таймер пикапов «следующий через … · на корте n / 2», слоты игроков, активные бафы с временем и «✕», объекты с координатами и временем; «В слот», «Сейчас», «Запустить» (Луна), «Пикап сейчас», «Убрать всё» работают, в логе `buff_debug_*`. Онлайн-режим вкладки руками не проверял (кнопки выключаются по `session.is_online()`).
- **Заметки:** `BuffSystem.activate(def_id, i)` вынесен из `on_action` (им пользуется и вкладка). Вкладка `always_open`, бой получает в `on_target_changed`; строки — один шаблон `BuffsDebugRow` (живые строки в пуле, «✕» по индексу). Отложено до шага 8: «С предупреждением», переключатель «События окружения», «Событие сейчас», таймер `EnvDirector` — директора ещё нет.

### Шаг 7: Портал и супер-нога ✅
- **Цель:** два пикапа с поведением, собранные из блоков.
- **Файлы:** новые `buffs/effects/{teleport_to_link,kick_ball,expire_source}_effect.gd`, `buffs/placements/{owner_column,mirror_next_zone}_placement.gd`, `buffs/motions/follow_owner_motion.gd`, `buffs/defs/portal/{portal.tres,portal_ring.tres}`, `buffs/defs/super_leg/{super_leg.tres,leg.tres}`, `buff_fx/{portal_ring,leg}/*.tscn`; изменяются `buff_system.gd` (`teleport`), `play_phase.gd` (`CONTACT` с `ctx.handled` в `_collide_players` и `_step_stuck`), тесты.
- **Что сделать:** рецепты из `03-tech-design.md`; пара связана `link`, кулдаун пары; нога отменяет прилипание; `rally_scoped`.
- **Готово, когда:** мяч проходит портал туда и обратно с той же скоростью, `warp` растёт, кулдаун не даёт прыгать туда-обратно; нога пинает при касании ногой и блобом, касание засчитывается; оба пропадают в конце розыгрыша.
- **Проверка:** базовая; тесты; руками — вкладка «Бафы» → «В слот» → «Действие»; портал онлайн с эмуляцией `lag=bad` переносит мяч без «проезда».
- **Результат проверки:** 711 проверок, 0 падений, эталон хеша прежний. Тесты `test_portal` (пара связана и зеркальна, мяч выходит из другого кольца с той же скоростью, `warp` +1, кулдаун, конец розыгрыша убирает портал) и `test_super_leg` (пинок от ноги и от блоба к сетке, без прилипания, касание владельца, нога пропадает). Скриншот в окне: кольца и нога на месте. e2e `lag=bad` — `mismatches=0` у обоих (откаты до 13 тиков). Руками в игре через «Бафы» не играл.
- **Заметки:** `BuffSystem`: `teleport`, `touch_ball` (общий с взрывом), `contact` (CONTACT в `_collide_players` и при отрыве в `_step_stuck`), `toward_middle`, `hazard_by_uid`; после `ball_overlaps` в сабстепе выход, если розыгрыш закончился. Блоки: `SpawnHazardEffect` (пара + `link`), `TeleportToLinkEffect`, `KickBallEffect` (`counts_as_touch` выкл. в CONTACT — там касание уже считает ядро), `ExpireSourceEffect`, `OwnerColumnPlacement`, `MirrorNextZonePlacement`, `FollowOwnerMotion`. Вид: общий `OrbFx` для кольца (вращается) и ноги (овал). Числа ноги (18 м/с, (0,6; 0,8)) — поля блока `KickBallEffect` в `.tres`, а не `leg_kick_speed` в правилах. Нога рисуется по позиции текущего тика, без интерполяции (возможное дрожание на 120 Гц — проверить на плейтесте).

### Шаг 8: `EnvDirector`, геометрия из параметров, события-числа, вверх ногами ✅
- **Цель:** события окружения с предупреждением; сетка, корт и камера меняются модификаторами.
- **Файлы:** новые `buffs/systems/env_director.gd`, `buffs/defs/{net_up,net_down,flip,speed}/*.tres`, `buff_fx/{moon,speed}/*.tscn` (тонировка); изменяются `volley_sim.gd` (геометрия из `param` в начале тика), `arena_preset.gd` (`view_angle`), `rule_set.gd` (`env_*`) + `.tres`, `match_view.gd` (сетки каждый кадр, поворот мира по `view_angle` с плавностью 0,4 с), `hud.gd/.tscn`, `game_events.gd` (`ev_env_changed`), `game.gd`, вкладка «Бафы» (кнопки событий, переключатель `EnvDirector`).
- **Что сделать:** колода по `weight` без повтора подряд, таймер во всех фазах, кроме конца матча; одно событие за раз; плашка «⚠ … через 1,5 с» → «… · N с».
- **Готово, когда:** события идут раз в 12–18 с с предупреждением; сетка плавно едет и возвращается; мир переворачивается и возвращается; ускорение и луна меняют движение.
- **Проверка:** базовая (e2e с событиями — `mismatches=0`); тесты частоты, предупреждения, без повтора, геометрии из параметров.
- **Результат проверки:** 757 проверок, 0 падений, эталон хеша прежний (в пробе события выключены). Тесты `test_env_director` (первое событие через 12–18 с, предупреждение ровно 1,5 с, пауза 12–18 с после конца прошлого, не повторяется подряд, ≥ 3 событий за 2 мин) и `test_net_follows_its_numbers`. Скриншоты в окне: плашка «⚠ … через», сетка ×1,4, мир перевёрнут. e2e `lag=4g` и `wifi` — `mismatches=0`, `sync_lost=0`. Три прогона до этого теряли синхронизацию (откат 61 тик, `physics_ms` до 43 мс на обоих пирах на одной машине); так же терял и коммит шага 7, а замер «шаг + save/load» показал 290 мкс/тик против 336 до шага — значит, нагрузка на машину, не код. Запас по `physics_ms` небольшой: проверить на Android в шаге 15.
- **Заметки:** `EnvDirector` (+ `SimSystem.on_match_start`, `BuffSystem.on_match_start/update_geometry/start_event/active_event`, `draw(kind, exclude)`). Геометрия: в начале тика `net.top/half_w` из `param(..., net)`; ширина корта пока не меняется (нет бафа). События `net_up` (21), `net_down` (22), `flip` (23, `view_angle` SET 180, ramp 0,4), `speed` (25). Вид: `CourtView.update_nets`, поворот `MatchView` вокруг центра экрана по `param("view_angle")` (подписи имён тоже переворачиваются). HUD: `EnvBanner` снизу по центру, `GameEvents.ev_env_changed`. Вкладка «Бафы»: строка директора, «События окружения», «Событие сейчас», «С предупреждением». Отклонение: тонировка экрана для Луны / Ускорения (`buff_fx` `apply_global`) не сделана — хватает плашки; вернуться на плейтесте, если не читается.

### Шаг 9: НЛО и ракеты ✅
- **Цель:** событие со спавном объектов по таймеру и прицеливанием.
- **Файлы:** новые `buffs/motions/ping_pong_motion.gd`, `buffs/effects/every_ticks_effect.gd`, `buffs/selectors/{random_in_play,all,opponents}_selector.gd`, `buffs/defs/ufo/{ufo.tres,ufo_ship.tres,rocket.tres}`, `buff_fx/{ufo,rocket}/*.tscn`; `spawn_hazard_effect.gd` (прицел `aim` + скорость), хук `BOUNDS`.
- **Готово, когда:** НЛО летает 10 с, раз в 1,5 с ракета в случайного игрока в игре; ракета взрывается о блоба, мяч, пол, стену, потолок; толчок × `knockback_mult`.
- **Проверка:** базовая; тесты (детерминизм выстрелов по `rng`, взрыв о границы).
- **Результат проверки:** 778 проверок, 0 падений, эталон хеша прежний. Тест `test_ufo_rockets`: НЛО под потолком, ≥ 2 ракет за 4 с, взрывы, НЛО уходит с событием, ракета вниз взрывается о пол. Скриншот: тарелка и ракета. e2e `lag=4g` — `mismatches=0`, `errors=0` (потери синхронизации восстановились сами — нагрузка машины, см. шаг 8).
- **Заметки:** блоки `LinearMotion`, `PingPongMotion`, `BelowCeilingPlacement`, `RandomInPlaySelector`, `EveryTicksEffect` (счёт в `hazard.b` / `buff.a`); `SpawnHazardEffect` + `aim`, `speed`, `detached` (ракеты не привязаны к событию и долетают). Ракета — `ExplodeEffect` (1,2 м, 8 / 8, не касание) + `DespawnSelfEffect` на PLAYER/BALL_OVERLAP и BOUNDS, живёт ≤ 5 с. Селекторы `all` / `opponents` не нужны — не делал. Вид: `UfoFx`, `RocketFx` на `OrbFx`.

### Шаг 10: Персонажи и выбор персонажа ✅
- **Цель:** Блоб, Прыгун, Толстяк с пассивками; выбор во всех режимах, в комнате — у обоих одинаково.
- **Файлы:** новые `src/common/characters/{character_def.gd,character_list.gd,characters.tres,character_choice.gd,character_choice.tres}`, `buffs/defs/{jumper,fatty}/*.tres`, `src/entities/blob/jelly/{blob_jumper,blob_fatty}.tres`, `src/ui/components/character_chip/{character_chip.gd,.tscn}`, `src/game/scenes/menu/pre_battle_window.gd`; изменяются `slot_setup.gd` (`character_id: int`), `match_setup.gd` (`to_sim_config` + `characters`), `src/common/setups/*.tres`, `blob_jelly_set.gd/.tres` (int ключи), `match_view.gd`, `buff_system.gd` (пассивки на `reset`), `menu.gd/.tscn`, `friend_window.gd`, `room_flow.gd` (`_rpc_hello(name, character)`, `_rpc_start(…, host_character, guest_character)`), `room_match.gd` (`characters`), `room.gd`, `config_debug_tab.tscn` (желе новых персонажей).
- **Готово, когда:** окна «Против AI» и «Вдвоём» с чипами и «Играть»; чип в «С другом»; выбор помнится в сессии; в комнате у обоих одинаковые персонажи (лог `match_ready characters=`); пассивки меняют прыжок, бег, удар, отлёт.
- **Проверка:** базовая; тест пассивок по слотам; руками: все три режима; комната через Nakama (`tests/e2e/nakama_peer.gd` или два клиента) с разными персонажами — `mismatches=0`.
- **Результат проверки:** 796 проверок, 0 падений, эталон хеша прежний (в пробе все Блобы). Тест `test_character_passives` (Прыгун/Толстяк: прыжок, скорость, отлёт; только на своём блобе; держится весь матч и после save/load). Меню в окне: чип «Ты: Прыгун ▸» переключает, выбор пишется в `character_choice` (лог `character_pick`). e2e `lag=4g`: 2 чистых прогона из 3; в третьем потеря синхронизации (откат 61 тик) — плавающее, см. риск в шаге 14. Комнату через Nakama с разными персонажами руками не проверял (нужен сервер) — шаг 15.
- **Заметки:** `common/characters/` (`CharacterDef`, `CharacterList` + `characters.tres`, `CharacterChoice` + `character_choice.tres` — общий runtime-ресурс как `NetLink`). `SlotSetup.character_id: int`, `MatchSetup.to_sim_config()["characters"]`, `BuffCatalog.character_passives` → пассивки выдаются в `BuffSystem.on_match_start`. Пассивки `jumper` (30), `fatty` (31). Желе `blob_jumper.tres`, `blob_fatty.tres`, `BlobJellySet` по int, обе в «Конфиги». Комната: `hello(name, character)`, `start(…, host_character, guest_character)` — персонажей решает хост, `RoomMatch.characters`, лог `match_ready characters=`. Отклонение: отдельного окна перед боем нет — чипы «Ты» и «P2» стоят над кнопками главного меню (P2 только где можно вдвоём); «С другом» берёт выбор «Ты». Подсказка меню: клавиши «Действия» (S / ↓).

### Шаг 11: Бот и лог бафов ✅
- **Цель:** бот тратит пикапы; по логу матча видно всё, что делали бафы.
- **Файлы:** `src/features/ai_opponent/{ai_opponent.gd,ai_profile.gd,ai_normal.tres}`, `match_event_gate.gd`, `game.gd`, `test_gameplay.gd`, `test_match_event_gate.gd`.
- **Что сделать:** бот: `pickup_use_delay`, мяч на своей половине, радиус своего блоба из состояния; гейт: появление и конец бафов / объектов по `uid` → `INFO match buff_grant / buff_activate / buff_expire / pickup_spawn / env_warn / env_start / env_end / self_destruct` только по подтверждённым тикам.
- **Готово, когда:** бот против бота с хаосом доигрывает матчи и тратит пикапы; откаченные события в лог не попадают.
- **Проверка:** базовая; `test_gameplay`, `test_match_event_gate`.
- **Результат проверки:** 803 проверки, 0 падений. `test_bot_vs_bot_with_chaos`: матч доигран ([7, 4] за 11 632 тика), боты потратили 18 пикапов, 7 событий, никто не взорвался. `test_buff_lines_wait_and_vanish_on_rollback`: строка ждёт подтверждения, откаченная Луна в лог не попадает, подтверждённая — один раз. e2e: прогон потерял синхронизацию до первых строк бафов. Разбор: в бою с ботом (headless) один раз был кадр 463 мс на первом очке, при повторе — ни одного кадра > 60 мс и ни одного шага симуляции > 6 мс; HUD-вспышка 0,2 мс. Вывод: машина периодически подвисает на сотни мс, это и рвёт e2e (откат 61 тик = предел `max_buffer`). Риск в шаге 14.
- **Заметки:** бот: `AiProfile.pickup_use_delay` (1,5 с), жмёт «Действие», только когда мяч на его половине и идёт розыгрыш; без пикапа не жмёт (самоуничтожения нет); `decide(..., radius)` — радиус своего блоба из `param` (гигант). `MatchEventGate.ev_buff` + константы `EV_*`: `buff_grant` (пассивка), `buff_activate` (пикап), `buff_expire`, `self_destruct`, `pickup_spawn`, `env_warn`, `env_start`, `env_end`; diff по `uid` на каждом (и пересчитанном) тике, при откате — снимок заново и выброс строк новее тика. `game.gd` пишет их `INFO match <event> uid= buff= name= player= tick=`.

### Шаг 12: `ResourceInspector`, «Конфиги» на нём ✅
- **Цель:** общий инспектор Resource с enum, ссылками, вложенными ресурсами и массивами; «Конфиги» работают как раньше.
- **Файлы:** новые `debug_panel/widgets/resource_inspector/*` (инспектор + шаблоны строк: число, флаг, enum, выбор строки, ссылка, вложенный, массив); изменяются `config_debug/config_editor.gd/.tscn`, `config_field_row.gd`.
- **Готово, когда:** «Конфиги» правят физику, арену, правила, желе, мяч, клон / сохранение пресетов как раньше; enum-поля правятся.
- **Проверка:** базовая; руками F3 → «Конфиги» в меню и в бою.
- **Результат проверки:** 812 проверок, 0 падений. Скриншоты в окне: «Конфиги» → «Правила» с выпадающим `kind` и новыми полями; инспектор на `portal.tres` — поля, enum, цвет, `hooks[0]` → `effects[0]` → вложенный `HazardDef` с ✕ ↑ ↓. Клон / сохранение пресетов руками не нажимал (код сохранения не менялся).
- **Заметки:** отклонение: «Конфиги» не пересажены на `ResourceInspector` — у них своя модель (копия значений, «Включено», «Сбросить», применение в `sim.cfg`), а инспектор правит ресурс напрямую; общая часть — строка поля. `ConfigFieldRow` → `widgets/field_row/FieldRow` (+ выпадающий список, текст, цвет, `enum_options`), «Конфиги» теперь правят и enum-поля. Новый `widgets/resource_inspector/` (`ResourceInspector`, `ResourceInspectorBlock`, `ResourceInspectorAdd`): числа / флаги / enum / текст / цвет, вложенные ресурсы со сменой типа (`types`), ссылки выпадающим списком (`choices`), типизированные массивы ресурсов с ✕ ↑ ↓ и «+».

### Шаг 13: Редактор бафов во вкладке «Бафы» и сохранение ✅
- **Цель:** любой баф каталога меняется в панели, правка действует сразу, сохраняется в `.tres`.
- **Файлы:** `buffs_debug_tab.gd/.tscn` (часть 3), новые `buffs_debug/{buff_block_types.tres,buff_catalog_saver.gd}`, тест полноты списка блоков.
- **Что сделать:** часть 3 из `02-design.md` → «Панель отладки» и `03-tech-design.md` → «Панель отладки»; `mark_dirty()` после правки; «●» у несохранённых; плашка и `WARN` при онлайн-бое с несохранёнными правками.
- **Готово, когда:** в бою меняется длительность, значение и цель модификатора, добавляется / удаляется / переставляется блок — эффект сразу; «Сохранить» пишет `.tres`, «Откатить» возвращает, «Клонировать» создаёт баф с новым id в каталоге, «Удалить» убирает клон.
- **Проверка:** базовая; руками: клон гиганта с ×3 → «Сохранить» → перезапуск → он в каталоге и работает.
- **Результат проверки:** 833 проверки, 0 падений; тест `test_editor_lists_every_block` (каждый файл блока есть в `buff_block_types.tres`). Скрипт в окне (панель + бой): выбрал «Гигант», значение модификатора → 3, активировал — радиус ×3 сразу; «Клонировать» → `defs/giant_copy_32/giant_copy_32.tres` создан и в каталоге; «Удалить» → файл и папка убраны, каталог прежний (Godot при сохранении переставил строки каталога — файл вернул из git). Сохранение настоящего def и онлайн-плашку руками не нажимал.
- **Заметки:** часть 3 сделана в той же вкладке под «Действиями»: выпадающий список бафов по видам и объектов (● у несохранённых), кнопки, статус файла, `ResourceInspector` (поле `id` скрыто). `choices`: поля `HazardDef` / `BuffDef` — выбор из каталога; `types`: `BuffBlockTypes.of_base` (база ищется по цепочке скриптов). Правка → `catalog.rebuild()` + `sim.buffs.mark_dirty()`. `BuffCatalogSaver`: `save`, `revert` (`CACHE_MODE_REPLACE_DEEP`, тот же объект), `clone` (id = максимум + 1, `defs/<имя>_copy_<id>/`, каталог пересохраняется), `delete_clone` (только клоны). Онлайн: инспектор и кнопки выключены; при несохранённых правках — красная плашка и `WARN buff_edits_unsaved_online`.

### Шаг 14: Хаос-тесты, e2e, CI, замер, документы ✅
- **Цель:** всё покрыто тестами в CI, цена тика известна, документы описывают итог.
- **Файлы:** `tests/cases/{test_buffs,test_determinism,test_rollback}.gd`, `determinism_probe` (хаос-эталон), `tests/e2e/{online_peer.gd,input_driver.gd}`, `.github/workflows/build.yml`, `docs/design/GDD.md`, `docs/tech/architecture.md`, `.claude/roadmap/i3-chaos.md`, `.claude/rules/{buffs,sim,view,project}.md`.
- **Что сделать:**
  - хаос-прогон: долгий матч со случайной выдачей бафов всего каталога + save/load посреди + две симуляции на одном каталоге; хаос-эталон с нажатиями `a`;
  - `test_rollback` — второй тест с хаосом и `a`;
  - e2e `chaos=1`: драйвер жмёт `p1_action`; третий прогон в CI (порт 24779);
  - бенчмарк тика: 6 объектов + 4 бафа, отчёт в лог теста;
  - документы: GDD (решения из `01-context.md`), architecture §4–5, roadmap (статус итерации 3), правила.
- **Готово, когда:** CI зелёный со всеми тремя e2e; бенчмарк записан.
- **Проверка:** базовая + e2e `chaos=1 lag=bad stress=1`.
- **Результат проверки:** 903 проверки, 0 падений (дважды подряд). Хаос-эталон `determinism_probe_chaos.tres` = 2186552200, стабилен между запусками. Бенчмарк: тик + save/load с 6 объектами и 4 бафами ≈ 0,5 мс отдельно, ≈ 1,4–2,5 мс внутри всего набора тестов. e2e `lag=none` — `mismatches=0`, в логе `self_destruct` по нажатиям драйвера; `lag=4g` — `mismatches=0` всегда, но около половины прогонов теряют синхронизацию (откат 61 тик). Сравнение с кодом до итерации 3 (коммит 334a4b4, отдельный worktree): `lag=4g` — 2 из 3 прогонов с той же потерей, `lag=bad` — 4 из 4. Значит, это свойство этой машины (два процесса + подвисания), а не хаос. CI не запускал (пуша не было).
- **Заметки:** хаос-тесты: `test_chaos_same_inputs_same_hash` (бафы всего каталога по LCG раз в 1,5 с, нажатия «Действия», save/load в новую симуляцию посреди), `test_chaos_probe_matches_recorded_hash`, `test_rollback_with_chaos` (быстрые пикапы и события, нажатия), `test_tick_cost_with_chaos`. `DeterminismProbe.chaos` + `scripted_action`. e2e-драйвер жмёт `p1_action` раз в 1,5 с — основной e2e в CI теперь с хаосом и самоуничтожениями. Отклонение: третий прогон CI с `lag=bad` не добавлен — он падает и на коде до итерации 3. Найдено и исправлено: самоуничтожение длится 0 тиков и не попадало в лог — `MatchEventGate` пишет `self_destruct` по переходу игрока в «выбыл». Документы: roadmap (статус и итог итерации 3), GDD §4 (персонажи, занятый слот, частота событий), architecture §5 (действия, порядок тика, персонажи, директоры, лог, цена) и §7, правила `buffs`, `view`, `project`.

### Шаг 15: Плейтест 🔄 (автоматическая часть ✅, ручная ждёт)
- **Цель:** критерии приёмки, которые проверяются только живой игрой.
- **Что сделать:** матчи до 7 против AI и вдвоём (частота хаоса по логу ≤ 20 с); онлайн PC ↔ PC и PC ↔ Android с бафами — `mismatches=0`, `physics_ms` в `net_health` на Android, 60 FPS; заметки дизайнеру по числам.
- **Готово, когда:** критерии приёмки из `02-design.md` отмечены.
- **Проверка:** логи матчей, оверлей «Сеть».
- **Результат проверки:** частота хаоса — 5 матчей бот против бота до 7 (2,3–3,7 мин): 17–29 пикапов и событий за матч, худший промежуток без них во время подачи / розыгрыша 12,4–13,3 с (критерий ≤ 20 с). Критерии приёмки в `02-design.md` отмечены: [x] проверено тестами / скриптами, [~] проверено частично, [ ] не проверено.
- **Заметки:** осталось руками: матч против AI и вдвоём на PC (как ощущается: числа гиганта, пинка, частоты); комната через Nakama с разными персонажами; онлайн PC ↔ Android с бафами — `mismatches=0`, `physics_ms` и FPS на телефоне; «Сохранить» / «Откатить» в редакторе бафов из-под редактора Godot; CI после пуша.

## Отклонения от плана
| Шаг | Что изменилось | Почему |
|-----|----------------|--------|
| — | Порядок отличается от roadmap (6 шагов): вкладка «Бафы» раньше (шаг 6) — нужна для ручной проверки следующих пикапов и событий; редактор бафов и инспектор — отдельные шаги 12–13 | Каждый шаг проверяется руками |

## Ревью
| # | Замечание | Серьёзность | Решение |
|---|-----------|-------------|---------|
| | | | |

## Критерии приёмки
См. `02-design.md` → «Критерии приёмки»; отмечаются в шаге 15.
