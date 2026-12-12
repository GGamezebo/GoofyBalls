---
paths:
  - ".claude/agents/**"
---
# Project subagents (.claude/agents/)
Format: Claude Code subagent file `<name>.md` = YAML frontmatter + system prompt. `README.md` there has no `name`, so Claude Code skips it as docs.
- One agent = one small, concrete task with a clear input and output («run unit tests, report failing checks»). A broad role («game developer») is not an agent.
- Frontmatter always: `name` (= file name, kebab-case), `description` (when to call it, one sentence: callers pick agents by it), `tools` (only what the task needs), `model`, `effort`.
- Model / effort by task: mechanical, deterministic (run a utility, check, convert) → `haiku` + `low`; search, summarize, simple edits → `sonnet` + `medium`; design, review, tricky bugs → `opus` + `high`. Higher only with a reason stated in the prompt.
- Deterministic work goes through a Python utility in `.claude/utils/` (`utils.md`): the agent runs it, reads its `--json`, reports. Best: write the utility together with the agent. No utility fits → the agent writes one there (per `utils.md`, listed in `utils/README.md`), then runs it.
- The prompt states: the task, inputs expected from the caller, steps, exact utility commands, reply format (short: result, paths, pass/fail). The reply goes to the caller, not to the user.
- Prompt in English; the agent follows `.claude/rules/` like the main session.
- Every agent → a line in `README.md` here (name, task, model / effort, utilities).
