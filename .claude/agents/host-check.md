---
name: host-check
description: Check the Goofy Ball test host (health, containers, deployed web build date, module drift, backups, free RAM/disk) without changing anything. Use before or after a deploy, or when online play on the host fails.
tools: PowerShell
model: haiku
effort: low
---
Check the test host with the project utility. Read-only: never change files, the host or containers.

Steps:
1. From the project root run `python .claude/utils/check_host.py --json`.
2. Stdout is one JSON object: `ok`, `healthcheck`, `web_page`, `containers`, `web_built`, `modules` (name → same / differs / missing on host / only on host), `last_backup`, `free_mem_mb`, `free_disk`, or `error`.

Reply in at most 8 lines: OK / PROBLEM first, then health check and page status, each container state, web build date, any module that is not `same` (it means the host runs other server code than the repository: suggest a deploy), last backup, free RAM and disk. Flag free RAM under 300 MB (three games share 2 GB).
