/** A running game client: its profile name and process id. */
export type Client = { profile: string; pid: number }

/** A long action: 'idle', 'confirm' (asked once more), 'running', 'done', 'failed'. */
export type Stage = 'idle' | 'confirm' | 'running' | 'done' | 'failed'

/** What to deploy: both, only the web build, only the Nakama modules. */
export type DeployPart = 'all' | 'web' | 'server'

/** Which Nakama new clients use: the build's address (online_local.tres) or the local Docker one. */
export type ClientServer = 'build' | 'local'

/** The last check_host.py answer, as the pane shows it. */
export type HostStatus = {
  ok: boolean
  at: string
  lines: string[]
}

/** The last run_tests.py answer. */
export type TestResult = {
  ok: boolean
  at: string
  summary: string
  problems: string[]
}

/** What the manager pane shows. Each `log` keeps the commands of the last action and their output. */
export type Manager = {
  count: number
  clientServer: ClientServer
  clients: Client[]
  busy: string
  note: string
  noteBad: boolean
  tests: Stage
  testResult: TestResult | null
  deploy: Stage
  deployPart: DeployPart
  deployRelease: boolean
  deploySummary: string
  host: HostStatus | null
  tunnel: string
  log: string[]
}

declare module 'claude-code' {
  interface PluginState {
    manager: { view: Shaped<Manager> }
  }
}
