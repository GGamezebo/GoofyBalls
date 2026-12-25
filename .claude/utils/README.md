# Утилиты (`.claude/utils/`)

Python-скрипты для повторяющихся детерминированных задач: проверить, собрать, выложить, запустить.
Ими пользуются субагенты (`.claude/agents/`), мод `manager` (`.claude/mods/`) и люди — у каждой утилиты понятный `--help` с примерами.

## Запуск
Нужен Python 3.13, только стандартная библиотека. Запускать можно из любой папки — пути проекта считаются от его корня.

```powershell
python .claude/utils/<имя>.py --help
python .claude/utils/<имя>.py <аргументы>
python .claude/utils/<имя>.py <аргументы> --json   # вывод для агентов и мода: один JSON на stdout, ход работы — в stderr
```

Если на машине другие пути, они задаются в `.claude/settings.local.json` (не в git), общие файлы не правим:
- `env.GODOT` — консольный exe Godot; `env.GOOFY_PYTHON` — Python 3 для мода `manager`, когда `python` в PATH другой;
- `extraKnownMarketplaces.goofyball-mods.source.path` — папка `.claude/mods` этого клона, иначе мод `manager` не загрузится.

Код выхода: `0` — всё хорошо, `1` — проверка не прошла или ошибка, `2` — неверные аргументы.
Утилита, которая что-то меняет, печатает каждую команду (`> ...`) и умеет `--dry-run`.

## Список
| Утилита | Что делает | Пример |
|---|---|---|
| `deploy_host.py` | web-экспорт (debug, `--release` для публичной) + модули `server/nakama/modules/*.lua` на тестовый хост `goofy-ball.duckdns.org`: замена с бэкапом, рестарт Nakama при смене модулей, healthcheck | `python .claude/utils/deploy_host.py --dry-run` |
| `check_host.py` | состояние хоста без изменений: healthcheck, контейнеры, дата web-сборки, совпадают ли модули, бэкап, память, диск | `python .claude/utils/check_host.py` |
| `host_access.py` | консоль Nakama через ssh-туннель (`--console`, `--close-tunnel`, `--status`), окно ssh на хост (`--shell`) или в контейнер Nakama (`--container`) | `python .claude/utils/host_access.py --console` |
| `run_clients.py` | запустить N клиентов рядом, каждый под своим гостем (`--profile=pN`), `--list`, `--close` | `python .claude/utils/run_clients.py --count 2` |
| `run_tests.py` | юнит-тесты headless с проверкой лога как в CI, полный лог в `bin/test.log` | `python .claude/utils/run_tests.py` |
| `measure_bots.py` | матчи бот против бота headless на всех пресетах: кто сильнее и насколько; `--ladder` — каждый уровень против 5-го | `python .claude/utils/measure_bots.py --ladder --preset goo` |
| `import_level.py` | уровень «Sandbox», присланный с телефона сообщением («Поделиться» в редакторе), → в проект: файл в `campaign/scenarios/` и строка в списке; уже существующий меняет только с `--replace` | `python .claude/utils/import_level.py message.txt --dry-run` |

`_lib.py` — общие помощники (корень проекта, Godot, ssh/scp к хосту, общий `main`), не утилита. `_template.py` — образец новой утилиты.

## Хост
Общий VPS (Netcup), Goofy Ball в `/opt/goofyball`: `server/` (docker compose, секреты в `.env` только на хосте), `web/` (сборка с `.br`/`.gz`), `web.prev-<время>` (3 последних бэкапа сборки), `backups/` (дампы базы по cron). SSH — `root@62.83.121.142` ключом из Windows ssh-agent; Caddy и прочая настройка хоста живут вне репозитория (`server/README.md`).

Web-сборке нужны шаблоны экспорта Godot той же версии (`%APPDATA%\Godot\export_templates\4.8.stable\web_nothreads_*.zip`) и `online_local.tres` с `host = "goofy-ball.duckdns.org"`, `port = 443`, `use_ssl = true` — `deploy_host.py` проверяет и то, и другое.

## Второй человек: мод, деплой, доступ к хосту
Через git приезжает всё, кроме доступа к хосту и локальных файлов: мод `manager`, утилиты, субагенты. Путь к моду в `.claude/settings.json` — `./.claude/mods`, Claude Code считает его от корня проекта, так что папка клона может быть любой.

Что нужно на его машине:
1. Claude desktop app (вкладка Code): открыть клон и доверить папку — Claude Code подключит маркетплейс `goofyball-mods` и мод `manager` (`/manager`). Панель пока работает только на Windows (путь к утилитам собирается через `\`), утилиты и субагенты — везде.
2. Python 3.13, Godot 4.8 (если не в `D:\Godot\…` — переменная `GODOT` или `--godot <exe>`), шаблоны экспорта `4.8.stable`.
3. `online_local.tres` из `online_local.tres.example` (как в разделе «Хост»); `server_key` = `NAKAMA_SERVER_KEY` из `/opt/goofyball/server/.env` на хосте. Передать лично, не через git.
4. Свой SSH-ключ. Общий ключ владельца никому не отдаём.
   ```powershell
   ssh-keygen -t ed25519 -f $HOME\.ssh\goofyball_host
   ```
   Владельцу хоста он присылает только `goofyball_host.pub`. Владелец открывает `python .claude/utils/host_access.py --shell` и там: `echo '<строка из .pub>' >> ~/.ssh/authorized_keys`.
5. Ключ в Windows ssh-agent. Утилиты ходят с `BatchMode=yes`: пароль ключа не спрашивают и незнакомый хост не принимают, поэтому один раз зайти руками.
   ```powershell
   Get-Service ssh-agent | Set-Service -StartupType Automatic   # PowerShell от администратора
   Start-Service ssh-agent
   ssh-add $HOME\.ssh\goofyball_host
   ssh root@62.83.121.142 exit
   ```
6. Проверка, хост не меняется: `python .claude/utils/check_host.py`, затем `python .claude/utils/deploy_host.py --dry-run`.

Важно:
- Такой ключ — root на весь VPS: Goofy Ball, BluffCards, Goofy Party, Caddy, базы. Если человеку нужен только деплой, лучше деплой из GitHub Actions по кнопке с ключом в секретах репозитория (пока не сделан).
- Отозвать доступ — удалить его строку из `/root/.ssh/authorized_keys` на хосте.
- Деплоить по договорённости: деплой заменяет сборку целиком, бэкапов сборки — 3 последних.

## Новая утилита
1. Скопировать `_template.py` в `<глагол>_<объект>.py` и заменить пример своей задачей (помощники для хоста и Godot — в `_lib.py`).
2. Соблюдать правило `.claude/rules/utils.md`.
3. Добавить строку в таблицу выше.
