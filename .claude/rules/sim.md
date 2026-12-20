---
paths:
  - "src/game/scenes/game/volley_sim/**"
  - "tests/**"
---
# volley_sim (deterministic, rollback-safe)
- `RefCounted`, no nodes/engine physics/`randf`/wall-clock; ticks @60Hz.
- Floats: `+ - * /`, `sqrt` only; no sin/cos/atan2 → table or stored vectors.
- RNG: xorshift int in state, seed from `MatchSetup`.
- State = typed `SimState` (+ `SimPlayer`, `SimBall`, `SimZone`, `SimNet`) in `volley_sim/state/`: plain data, no logic. Save/load/hash only via its Dictionary snapshot `to_dict()` / `from_dict()` (SyncManager stores and hashes it); keys, order and types are part of the golden hash — new field goes at the end of `to_dict()`. Fixed iteration order.
- Match phases (serve/play/point/event pick/end) = `core/lib/fsm` FSM inside the sim, never a separate GameManager: one `SimPhase` per phase in `volley_sim/phases/` (`enter`, `tick`), state id = `VolleySim.Phase` value, transitions only via `SimPhaseEvents` + `add_event` (int payloads). Truth = `state.phase`: phases keep no fields, `step()` re-syncs the FSM (`restore_state`) at its start so save/load/rollback work. A phase whose `freezes_world()` is true (EVENT_PICK) makes `step()` tick only the phase: no players, ball, buffs or objects. New phase = new `SimPhase` + transition in `VolleySim._build_phases`, no `match phase`.
- Every number via `param` / `param_i` / `param_b` (name, target) = preset (physics → arena → rules) ⊕ buff modifiers (`buffs.md`); never read `cfg[...]` sections directly; no balance literals in sim code — new number → `PhysicsPreset`/`ArenaPreset`/`RuleSet` field.
- Input per player = dict: `x`, `j`, `a`; event pick `e` (offer 1..n), `c` (confirm). A phase reads it via `sim.input(i)`.
- Visual events → `*_serial` counters; no signals/fx from `step()`.
- Hitboxes circles/capsules; deformation is view-only. Exception: the soft blob body (`SimSoftBody`, `PhysicsPreset.soft_body`, the first knob, on by default; off in classic/fast/cringe): a spring ring in `SimPlayer.ring_off/ring_vel` whose outline is the blob hitbox; ring directions built without sin/cos; rigid blobs keep no ring keys in the snapshot. All soft code sits behind `VolleySim.soft_body` (`_step_soft_player`, one branch in ball contact), so off costs nothing.
- Keep determinism + save/load hash tests green.
