import { atom, read, update } from 'claude-code'
import type { EngineInterface, Register } from 'claude-code'

import type { ClientServer, DeployPart, Manager, Stage } from '../types'

// «Goofy Ball: менеджер» (/manager): one pane over the project's Python utilities (.claude/utils/*.py,
// the same ones the project subagents call): game clients side by side (run_clients.py), the unit
// test suite judged like CI (run_tests.py), the test host's state (check_host.py), deploy of the web
// build and the Nakama modules (deploy_host.py) and host access: Nakama console through an ssh
// tunnel, host shell, Nakama container (host_access.py). Every action logs the commands it ran.
const PANE = 'goofy-manager'
const TITLE = 'Goofy Ball: менеджер'
const HOST_NAME = 'goofy-ball.duckdns.org'
const MAX = 8
const LOG_LINES = 24
const initial: Manager = {
  count: 2, clientServer: 'build', clients: [], busy: '', note: '', noteBad: false,
  tests: 'idle', testResult: null, deploy: 'idle', deployPart: 'all', deployRelease: false, deploySummary: '',
  host: null, tunnel: '', log: [],
}
// Change the tag when Manager's fields change: an older stored value is then dropped.
const view = atom({ plugin: 'manager', key: 'view' } as const, initial, { shape: 'goofy-manager-1' })

// Project root: the nearest folder up from the session's working directory that holds project.godot.
let root = ''

async function findRoot($: EngineInterface, start: string): Promise<string> {
  let dir = start.replace(/[\\/]+$/, '')
  for (let i = 0; i < 12 && dir !== ''; i++) {
    try {
      if ((await $.fs.stat(`${dir}\\project.godot`)).kind === 'file') return dir
    } catch {
      // not here: go one folder up
    }
    const up = dir.replace(/[\\/][^\\/]*$/, '')
    if (up === dir) break
    dir = up
  }
  return start
}

/** The longest run $.process.run allows (timeoutMs is 1..600000). */
const MAX_RUN_MS = 600000

/** A finished utility call: exit code, its JSON answer (stdout), progress lines (stderr), the call as logged. */
type Ran = { code: number; answer: any; lines: string[]; command: string }

async function util($: EngineInterface, name: string, args: string[], timeoutMs = 60000): Promise<Ran> {
  // GOOFY_PYTHON: this machine's Python 3 when `python` on PATH is another one (.claude/settings.local.json → env).
  const python = (await $.env.get('GOOFY_PYTHON')) || 'python'
  const command = ['python', `.claude/utils/${name}`, ...args].join(' ')
  try {
    const ran = await $.process.run([python, `${root}\\.claude\\utils\\${name}`, ...args, '--json'], {
      cwd: root, timeoutMs, env: { PYTHONIOENCODING: 'utf-8' },
    })
    const out = ran.stdout.split(/\r?\n/).filter(line => line.trim() !== '')
    let answer: any = null
    try {
      answer = JSON.parse(out[out.length - 1] ?? '')
    } catch {
      answer = null
    }
    const lines = ran.stderr.split(/\r?\n/).filter(line => line.trim() !== '')
    return { code: ran.exitCode, answer, lines, command }
  } catch (error) {
    return { code: 1, answer: null, lines: [String(error)], command }
  }
}

function errorOf(ran: Ran): string {
  return ran.answer?.error ?? ran.lines[ran.lines.length - 1] ?? `код ${ran.code}`
}

// The action's head stays; a long output keeps its end.
function trimLog(lines: string[]): string[] {
  return lines.length <= LOG_LINES ? lines : [...lines.slice(0, 2), '…', ...lines.slice(-(LOG_LINES - 3))]
}

function clock(): string {
  return new Date().toTimeString().slice(0, 5)
}

/** Runs one utility as a pane action: busy note, log of its commands, result note. */
async function act($: EngineInterface, label: string, name: string, args: string[], timeoutMs = 60000): Promise<Ran | null> {
  if ((await read($, view)).busy) return null
  await update($, view, v => ({ ...v, busy: label, note: `${label}…`, noteBad: false }))
  const ran = await util($, name, args, timeoutMs)
  const ok = ran.code === 0
  const log = trimLog([`▶ ${label} · ${clock()}`, `$ ${ran.command}`, ...ran.lines, ok ? '← ok' : `← ${errorOf(ran)}`])
  await update($, view, v => ({ ...v, busy: '', note: ok ? `${label}: готово.` : `${label}: ${errorOf(ran)}`, noteBad: !ok, log }))
  return ran
}

// ---------------------------------------------------------------- clients

async function refreshClients($: EngineInterface): Promise<void> {
  const ran = await util($, 'run_clients.py', ['--list'], 30000)
  if (Array.isArray(ran.answer?.clients)) await update($, view, v => ({ ...v, clients: ran.answer.clients }))
}

async function startClients($: EngineInterface): Promise<void> {
  const v = await read($, view)
  if (v.busy) return
  if (v.clients.length > 0) await util($, 'run_clients.py', ['--close'], 30000)
  const server = v.clientServer === 'local' ? ['--server', '127.0.0.1', '--port', '7350'] : []
  await act($, `Запуск ${v.count}`, 'run_clients.py', ['--count', String(v.count), ...server])
  await refreshClients($)
}

async function stopClients($: EngineInterface): Promise<void> {
  await act($, 'Остановка клиентов', 'run_clients.py', ['--close'])
  await refreshClients($)
}

async function setCount($: EngineInterface, count: number): Promise<void> {
  await update($, view, v => ({ ...v, count: Math.max(1, Math.min(MAX, count)) }))
}

// ---------------------------------------------------------------- tests

async function runTests($: EngineInterface): Promise<void> {
  if ((await read($, view)).busy) return
  await update($, view, (v): Manager => ({ ...v, tests: 'running' }))
  const ran = await act($, 'Юнит-тесты', 'run_tests.py', [], MAX_RUN_MS)
  if (!ran) return
  const a = ran.answer
  const ok = ran.code === 0
  const problems: string[] = a ? [...(a.failures ?? []), ...(a.engine_errors ?? []).map((x: string) => `лог: ${x}`)] : [errorOf(ran)]
  const summary = a?.checks !== undefined ? `${a.checks} проверок, провалов ${a.failures?.length ?? 0}, ошибок в логе ${a.engine_errors?.length ?? 0}` : errorOf(ran)
  await update($, view, (v): Manager => ({ ...v, tests: ok ? 'done' : 'failed', testResult: { ok, at: clock(), summary, problems: problems.slice(0, 8) } }))
  void $.ui.toast(ok ? 'Тесты прошли' : 'Тесты упали')
}

// ---------------------------------------------------------------- host

async function checkHost($: EngineInterface): Promise<void> {
  const ran = await act($, 'Проверка хоста', 'check_host.py', [], 60000)
  if (!ran) return
  const a = ran.answer
  const lines: string[] = []
  if (a && a.healthcheck !== undefined) {
    lines.push(`healthcheck ${a.healthcheck} · страница ${a.web_page}`)
    for (const [name, state] of Object.entries(a.containers ?? {})) lines.push(`${name}: ${state}`)
    lines.push(`web-сборка на хосте: ${a.web_built || '—'}`)
    for (const [name, state] of Object.entries(a.modules ?? {})) lines.push(`модуль ${name}: ${state === 'same' ? 'как в репозитории' : state}`)
    lines.push(`бэкап: ${a.last_backup || '—'} · свободно RAM ${a.free_mem_mb} МБ, диск ${a.free_disk}`)
  } else {
    lines.push(errorOf(ran))
  }
  await update($, view, (v): Manager => ({ ...v, host: { ok: ran.code === 0, at: clock(), lines } }))
}

function deployArgs(v: Manager, dryRun: boolean): string[] {
  const args: string[] = []
  if (dryRun) args.push('--dry-run')
  if (v.deployPart === 'web') args.push('--skip-server')
  if (v.deployPart === 'server') args.push('--skip-web')
  if (v.deployRelease && v.deployPart !== 'server') args.push('--release')
  return args
}

async function setDeploy($: EngineInterface, deploy: Stage): Promise<void> {
  await update($, view, (v): Manager => ({ ...v, deploy }))
}

async function deploy($: EngineInterface, dryRun: boolean): Promise<void> {
  const v = await read($, view)
  if (v.busy) return
  await update($, view, (x): Manager => ({ ...x, deploy: 'running', deploySummary: '' }))
  const ran = await act($, dryRun ? 'Dry run деплоя' : 'Деплой на хост', 'deploy_host.py', deployArgs(v, dryRun), MAX_RUN_MS)
  if (!ran) return
  const a = ran.answer
  const ok = ran.code === 0
  let summary = errorOf(ran)
  if (ok && a) {
    const mods = a.modules?.length ? `модули: ${a.modules.join(', ')}` : 'модули без изменений'
    const web = a.web_build === 'skipped' ? 'web не трогали' : dryRun ? `web собран (${a.web_build})` : `web (${a.web_build}) выложен, бэкап ${a.web?.backup}`
    summary = `${dryRun ? 'Dry run: ' : ''}${mods}; ${web}; Nakama ${a.nakama}; healthcheck ok`
  }
  await update($, view, (x): Manager => ({ ...x, deploy: ok ? 'done' : 'failed', deploySummary: summary }))
  void $.ui.toast(ok ? (dryRun ? 'Проверка деплоя прошла' : 'Выложено на хост') : 'Деплой не удался')
}

async function readTunnel($: EngineInterface): Promise<void> {
  const ran = await util($, 'host_access.py', ['--status'], 15000)
  const t = ran.answer?.tunnel
  await update($, view, (v): Manager => ({ ...v, tunnel: t ? `${t.pid} ${t.port}` : '' }))
}

async function hostAction($: EngineInterface, label: string, flag: string): Promise<void> {
  await act($, label, 'host_access.py', [flag], 60000)
  await readTunnel($)
}

async function openPane($: EngineInterface): Promise<void> {
  await $.ui.open({ id: PANE, title: TITLE })
  await update($, view, (v): Manager => ({ ...v, busy: '' }))
  await refreshClients($)
  await readTunnel($)
}

// ---------------------------------------------------------------- hooks

export const register: Register = on => {
  on('session.start', async ($, e, next) => {
    root = await findRoot($, e.cwd)
    await $.command.register({ name: 'manager', description: 'Открыть панель Goofy Ball: клиенты, тесты, деплой, хост' })
    void openPane($)

    return next(e)
  })

  on('command.run', { command: 'manager' }, async $ => {
    await openPane($)

    return { text: 'Панель Goofy Ball открыта.' }
  })

  on('ui.render', { component: 'Pane', requestId: PANE }, async ($, e) => {
    const { Box, Text, Button, Select, Link } = $.ui.resolve(e)
    const v = await read($, view)
    const running = v.clients.length > 0
    const busy = v.busy !== ''
    const tunnel = /^(\d+) (\d+)$/.exec(v.tunnel)
    const consoleUrl = tunnel ? `http://127.0.0.1:${tunnel[2]}` : ''

    return (
      <Box flexDirection="column" gap={1}>
        <Text bold>Клиенты</Text>
        <Box flexDirection="row" gap={1} alignItems="center" flexWrap="wrap">
          <Text>Клиентов:</Text>
          <Button key="less" onPress={() => setCount($, v.count - 1)}>−</Button>
          <Text bold>{v.count}</Text>
          <Button key="more" onPress={() => setCount($, v.count + 1)}>+</Button>
          <Select
            key="client-server"
            label="Сервер"
            value={v.clientServer}
            options={[{ value: 'build', label: 'Адрес сборки (online_local.tres)' }, { value: 'local', label: 'Локальный 127.0.0.1:7350' }]}
            onSelect={value => update($, view, (x): Manager => ({ ...x, clientServer: value as ClientServer }))}
          />
        </Box>
        <Box flexDirection="row" gap={1}>
          <Button key="start" variant="primary" onPress={() => startClients($)}>
            {running ? `Перезапустить ${v.count}` : `Запустить ${v.count}`}
          </Button>
          <Button key="stop" onPress={() => stopClients($)}>Остановить всех</Button>
          <Button key="refresh" onPress={() => refreshClients($)}>Обновить</Button>
        </Box>
        <Text dimColor>
          {running ? `Запущено: ${v.clients.map(c => `${c.profile} (pid ${c.pid})`).join(', ')}` : 'Клиенты не запущены.'}
        </Text>

        <Text bold>Юнит-тесты</Text>
        <Box flexDirection="row" gap={1} alignItems="center">
          <Button key="tests" onPress={() => runTests($)}>{v.tests === 'running' ? 'Тесты идут…' : 'Запустить тесты'}</Button>
          {v.testResult && (
            <Text color={v.testResult.ok ? 'green' : 'red'}>{v.testResult.ok ? 'прошли' : 'упали'} · {v.testResult.summary} · {v.testResult.at}</Text>
          )}
        </Box>
        {v.testResult?.problems.map((p, i) => (
          <Text key={`tp-${i}`} color="red" wrap="truncate-end">{p}</Text>
        ))}

        <Text bold>Тестовый хост</Text>
        <Box flexDirection="row" gap={1} alignItems="center">
          <Link href={`https://${HOST_NAME}`}>{`https://${HOST_NAME}`}</Link>
          <Button key="check" onPress={() => checkHost($)}>Проверить хост</Button>
        </Box>
        {v.host && (
          <Box flexDirection="column">
            <Text color={v.host.ok ? 'green' : 'red'}>{v.host.ok ? 'Хост в порядке' : 'С хостом проблема'} · {v.host.at}</Text>
            {v.host.lines.map((line, i) => (
              <Text key={`h-${i}`} dimColor>{line}</Text>
            ))}
          </Box>
        )}
        <Box flexDirection="row" gap={1} alignItems="center" flexWrap="wrap">
          <Select
            key="deploy-part"
            label="Что выкладывать"
            value={v.deployPart}
            options={[
              { value: 'all', label: 'Web-сборку и модули Nakama' },
              { value: 'web', label: 'Только web-сборку' },
              { value: 'server', label: 'Только модули Nakama' },
            ]}
            onSelect={value => update($, view, (x): Manager => ({ ...x, deployPart: value as DeployPart, deploy: 'idle' }))}
          />
          <Select
            key="deploy-build"
            label="Сборка"
            value={v.deployRelease ? 'release' : 'debug'}
            options={[{ value: 'debug', label: 'Debug (с панелью отладки)' }, { value: 'release', label: 'Release' }]}
            onSelect={value => update($, view, (x): Manager => ({ ...x, deployRelease: value === 'release', deploy: 'idle' }))}
          />
        </Box>
        <Text dimColor>Модули заменяются с бэкапом, Nakama перезапускается только если они изменились; старая сборка остаётся в web.prev-*.</Text>
        {v.deploy === 'confirm' ? (
          <Box flexDirection="row" gap={1} alignItems="center">
            <Text>Выложить на {HOST_NAME}? Это общий хост, игроки получат новую версию.</Text>
            <Button key="deploy-yes" variant="primary" onPress={() => deploy($, false)}>Да, выложить</Button>
            <Button key="deploy-no" onPress={() => setDeploy($, 'idle')}>Отмена</Button>
          </Box>
        ) : v.deploy === 'running' ? (
          <Text>Идёт {busy ? v.busy.toLowerCase() : 'деплой'}… (несколько минут)</Text>
        ) : (
          <Box flexDirection="row" gap={1}>
            <Button key="deploy" variant="primary" onPress={() => setDeploy($, 'confirm')}>Deploy to host</Button>
            <Button key="deploy-dry" onPress={() => deploy($, true)}>Проверить (dry run)</Button>
          </Box>
        )}
        {v.deploy === 'done' && <Text color="green">{v.deploySummary}</Text>}
        {v.deploy === 'failed' && <Text color="red">Ошибка деплоя: {v.deploySummary}</Text>}

        <Text bold>Доступ к хосту</Text>
        <Box flexDirection="row" gap={1} flexWrap="wrap">
          <Button key="console" onPress={() => hostAction($, 'Консоль Nakama', '--console')}>Консоль Nakama</Button>
          {tunnel && <Button key="tunnel-close" onPress={() => hostAction($, 'Закрыть туннель', '--close-tunnel')}>Закрыть туннель</Button>}
          <Button key="shell" onPress={() => hostAction($, 'Терминал хоста', '--shell')}>Терминал хоста</Button>
          <Button key="container" onPress={() => hostAction($, 'Контейнер Nakama', '--container')}>Контейнер Nakama</Button>
        </Box>
        {tunnel ? (
          <Box flexDirection="row" gap={1}>
            <Text dimColor>Туннель к консоли открыт (ssh pid {tunnel[1]}):</Text>
            <Link href={consoleUrl}>{consoleUrl}</Link>
          </Box>
        ) : (
          <Text dimColor>Консоль слушает только на самом хосте: кнопка поднимает ssh-туннель и открывает браузер. Логин — в /opt/goofyball/server/.env на хосте.</Text>
        )}

        {v.note !== '' && (v.noteBad ? <Text color="red">{v.note}</Text> : <Text dimColor>{v.note}</Text>)}
        {v.log.length > 0 && <Text bold>Журнал команд</Text>}
        {v.log.map((line, i) => (
          <Text key={`log-${i}`} dimColor mono wrap="truncate-end">{line}</Text>
        ))}
      </Box>
    )
  })
}
