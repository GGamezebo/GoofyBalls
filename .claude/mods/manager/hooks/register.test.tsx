import { expect, mock, test } from 'claude-code/testing'

const PANE = {
  plugin: 'manager',
  component: 'Pane',
  requestId: 'goofy-manager',
  props: {
    title: 'Goofy Ball: менеджер',
    isFocused: false,
    bodyColumns: 60,
    placement: 'dock',
    scroll: { offset: 0, bodyRows: 40 },
    view: {},
  },
} as const

test('the pane lists running clients from run_clients.py, on every surface', async ($, on) => {
  mock.env(on, {})
  on('command.register', () => ({ value: { command: 'manager' } }))
  on('ui.open', () => ({ value: { isPlaced: true } }))
  on('fs.stat', () => ({ value: { kind: 'file' } }))
  on('process.run', (_, e: any) => {
    const argv: string[] = e.argv ?? e[0] ?? []
    const stdout = argv.some(a => a.endsWith('run_clients.py'))
      ? '{"ok": true, "clients": [{"profile": "p1", "pid": 5}]}'
      : '{"ok": true, "tunnel": null}'
    return { value: { exitCode: 0, stdout, stderr: '' } }
  })
  on('session.start', (_, e) => ({ cwd: e.cwd }))

  await $.session.start({ cwd: 'D:\\proj', surface: 'desktop', isInteractive: true })
  await $.command.run({ command: 'manager', args: '' })

  for (const surface of ['terminal', 'desktop', 'vscode', 'mobile'] as const) {
    const ui = await $.ui.mount({ ...PANE, surface })
    expect((await ui.find({ type: 'Text', text: /Запущено: p1/ }))?.text).toBe('Запущено: p1 (pid 5)')
    expect(await ui.find({ type: 'Button', key: 'deploy' })).toBeTruthy()
    await ui.unmount()
  }
})

test('deploy asks once more before it runs', async ($, on) => {
  mock.env(on, {})
  on('process.run', () => ({ value: { exitCode: 0, stdout: '{"ok": true, "clients": []}', stderr: '' } }))
  const ui = await $.ui.mount({ ...PANE, surface: 'desktop' })
  await ui.press({ key: 'deploy' })
  expect(await ui.find({ type: 'Button', key: 'deploy-yes' })).toBeTruthy()
  await ui.unmount()
})
