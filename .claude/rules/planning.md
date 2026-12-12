# Planning (always)
Roadmap `.claude/roadmap/` (read it only when the task needs the plan):
- `roadmap.md` = where we are, order principle, iteration list with status, after-release backlog.
- `i<N>-<slug>.md` = one iteration: goal, tasks with status, «Готово, когда», outcome and conclusions.
- Marks: ✅ done, ← *сейчас* current. Iteration state changes → update its file and its line in `roadmap.md` together.
- New iteration → new `i<N>-<slug>.md` + a line in `roadmap.md`; no second plan anywhere else.
Feature plans `.claude/plans/<feature-slug>/`:
- A feature (anything beyond a small fix) starts with a plan in its own folder; code follows the plan.
- Files as the `new-feature` skill makes them (its `.claude/plan/` means this folder): `README.md` (status, iteration, next step), `01-context.md`, `02-design.md`, `03-tech-design.md`, `04-implementation.md`. A small feature may keep only `README.md`.
- The plan is the feature's source of truth: update it while working (a session can stop anytime); a wrong plan is fixed in the plan first, then in code.
- The plan names its roadmap iteration; the iteration file links the plan while the feature is in progress.
- Feature fully done → its outcome (1–3 lines) goes to the iteration file, the plan folder is deleted in the same commit.
