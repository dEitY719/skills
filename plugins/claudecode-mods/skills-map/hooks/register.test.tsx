import { expect, mock, test } from 'claude-code/testing'

import { STATE_HELP, changes, clip, pack, trend } from './register'


const LIST = {
  skills: [
    { name: 'commit', state: 'on', source: 'skill', uses: 3, last_used: null, tokens: 40, pinned_by: [], description: 'd' },
    { name: 'gh:pr', state: 'on', source: 'plugin:gh', uses: 0, last_used: null, tokens: 20, pinned_by: [], description: 'd' },
  ],
  tokens: { current: 60, recommended: 40 },
}
// #2471 pane fixture: two flat skills tied on uses (name breaks the tie), one plugin.
const MANY = {
  skills: [
    { name: 'review', state: 'off', source: 'skill', uses: 3, last_used: null, tokens: 30, pinned_by: [], description: 'd' },
    { name: 'gh:issue', state: 'on', source: 'plugin:gh', uses: 5, last_used: null, tokens: 25, pinned_by: ['x'], description: 'd' },
    ...LIST.skills,
    { name: 'tidy', state: 'name-only', source: 'skill', uses: 0, last_used: null, tokens: 10, pinned_by: [], description: 'd' },
  ],
  tokens: { current: 125, recommended: 40 },
}
const PANE = {
  plugin: 'skills-map',
  component: 'Pane',
  requestId: 'skills-map',
  props: { title: 'Skills map', isFocused: false, bodyColumns: 80, placement: 'dock', scroll: { offset: 0, bodyRows: 20 }, view: {} },
} as const

// Wires the engine beneath the plugin: command registry, panes, and a fake
// bin/skills_map.py answering by verb. Every argv and stdin is recorded.
// plug (#2487): the fake engine's 'plugin|set <name>' verbs call started(name) and wait for gates[name]; 'plugin' then fails with that stderr.
// #2500: rec replaces the recommend output; 'apply' calls started('apply'), waits for gates.apply, fails with applyFail, else applies rec's diff lines.
type Plug = { gates?: Record<string, Promise<unknown>>; fail?: string; started?: (name: string) => void; rec?: string; applyFail?: string }
function world(on: any, placed: boolean, list: { skills: any[]; tokens: typeof LIST.tokens } = LIST, plug: Plug = {}) {
  const runs: { argv: readonly string[]; stdin?: string }[] & { toasts: unknown[] } = Object.assign([], { toasts: [] })
  const skills = list.skills.map(s => ({ ...s }))
  on('command.register', () => ({ value: { command: 'skills-map' } }))
  on('ui.open', () => ({ value: placed ? { isPlaced: true } : { isPlaced: false, reason: 'no-surface' } }))
  on('ui.close', () => ({ value: undefined }))
  on('ui.toast', (_$: any, e: any) => {
    runs.toasts.push(e)
    return { value: undefined }
  })
  on('session.start', (_$: any, e: any) => ({ cwd: e.cwd }))
  on('skill.prompt', (_$: any, e: any) => ({ text: e.text }))
  on('process.run', async (_$: any, e: any) => {
    runs.push({ argv: e.argv, stdin: e.init?.stdin })
    const verb = e.argv[3]
    if (verb === 'plugin' || verb === 'set') {
      plug.started?.(e.argv[4])
      await plug.gates?.[e.argv[4]]
    }
    if (verb === 'apply') {
      plug.started?.('apply')
      await plug.gates?.apply
      if (plug.applyFail) return { value: { exitCode: 1, stdout: '', stderr: plug.applyFail, isStdoutTruncated: false, isStderrTruncated: false } }
      const head = plug.rec!.split('\n')[0]
      for (const [name, to] of changes(plug.rec!)) skills.find(s => s.name === name)!.state = to
      plug.rec = '# per-turn listing ~40 -> ~40 tokens; 0 change(s)\n  (no changes)'
      return { value: { exitCode: 0, stdout: `${head}\n  x: on -> off\napplied (now)`, stderr: '', isStdoutTruncated: false, isStderrTruncated: false } }
    }
    if (verb === 'plugin') {
      if (plug.fail) return { value: { exitCode: 1, stdout: '', stderr: plug.fail, isStdoutTruncated: false, isStderrTruncated: false } }
      for (const s of skills) if (s.source === `plugin:${e.argv[4]}`) s.state = e.argv[5]
    }
    // set flips the fake engine's state, so the next list reflects the toggle.
    // and bumps its uses, as a skill run elsewhere would between two loads.
    if (verb === 'set') Object.assign(skills.find(s => s.name === e.argv[4])!, { state: e.argv[5], uses: 99 })
    const stdout = verb === 'list' ? JSON.stringify({ ...list, skills }) : verb === 'recommend' ? plug.rec ?? "# per-turn listing ~60 -> ~40 tokens\n# plugins with 0 uses in 30d ('skills-map plugin <name> off'): gh" : 'commit: off (applies now)'
    return { value: { exitCode: 0, stdout, stderr: '', isStdoutTruncated: false, isStderrTruncated: false } }
  })
  return runs
}

const run = ($: any, args = '') =>
  $.command.run({ command: 'skills-map', args, presentation: { isFullscreen: false, columns: 80 } } as any)

test('headless /skills-map prints a text report, display-only', async ($, on) => {
  const runs = world(on, false)
  mock.store(on)
  const r = await run($)
  expect(r.isTextDisplayOnly).toBe(true)
  expect(r.text).toContain('commit')
  expect(r.text).toContain('tokens ~60 now, ~40 recommended')
  expect(runs[0]?.argv.slice(0, 2)).toEqual(['python3', '-I'])
  expect(runs[0]?.argv[2]).toMatch(/\/bin\/skills_map\.py$/)
})

test('skill.prompt records reach the engine through --with-store stdin', async ($, on) => {
  const runs = world(on, false)
  mock.store(on)
  mock.clock(on, { now: 1_700_000_000_000 })
  await $.skill.prompt({ skill: 'pr', pluginName: 'gh', text: 't', frontmatter: {}, source: 'plugin' } as any)
  await run($)
  const list = runs.find(r => r.argv[3] === 'list')!
  expect(list.argv.slice(-2)).toEqual(['--with-store', '-'])
  expect(JSON.parse(list.stdin!)).toEqual([{ skill: 'gh:pr', source: 'plugin', ts: '2023-11-14T22:13:20.000Z' }])
})

test('two concurrent skill.prompt records both land', async ($, on) => {
  const runs = world(on, false)
  mock.store(on)
  mock.clock(on, { now: 1_700_000_000_000 })
  const p = (skill: string) => $.skill.prompt({ skill, text: 't', frontmatter: {}, source: 'userSettings' } as any)
  await Promise.all([p('a'), p('b')])
  await run($)
  const list = runs.find(r => r.argv[3] === 'list')!
  expect(JSON.parse(list.stdin!).map((r: any) => r.skill).sort()).toEqual(['a', 'b'])
})

test('a failing store leaves transcript counts only', async ($, on) => {
  const runs = world(on, false)
  on('store.get', () => ({ deny: 'EIO' }))
  const r = await run($)
  expect(r.text).toContain('commit')
  expect(r.text).toContain('live records unreadable')
  expect(runs.every(x => !x.argv.includes('--with-store'))).toBe(true)
})

test('a failing store shows a warning in the pane', async ($, on) => {
  world(on, true)
  on('store.get', () => ({ deny: 'EIO' }))
  await run($)
  const ui = await $.ui.mount({ ...PANE, surface: 'terminal' })
  expect(await ui.find({ type: 'Text', text: /live records unreadable/ })).toBeDefined()
  await ui.unmount()
})

test('a failing store is visible in JSON output without breaking JSON', async ($, on) => {
  world(on, false)
  on('store.get', () => ({ deny: 'EIO' }))
  const r = await run($, 'list --json')
  expect(JSON.parse(r.text).warning).toContain('live records unreadable')
})

test('/skills-map set passes through to the engine, display-only', async ($, on) => {
  const runs = world(on, false)
  mock.store(on)
  const r = await run($, 'set commit off')
  expect(runs.map(x => x.argv.slice(3))).toEqual([['set', 'commit', 'off']])
  expect(runs[0]?.stdin).toBe('') // never an inherited TTY for confirm()
  expect(r).toEqual({ text: 'commit: off (applies now)', isTextDisplayOnly: true })
})

test('an unknown verb is refused without running the engine', async ($, on) => {
  const runs = world(on, false)
  const r = await run($, 'rm -rf')
  expect(r.text).toContain('usage:')
  expect(runs).toEqual([])
})

test('the pane lists skills and a toggle runs the engine set', async ($, on) => {
  const runs = world(on, true)
  mock.store(on)
  const r = await run($)
  expect(r.text).toBe('skills-map pane opened.')
  const ui = await $.ui.mount({ ...PANE, surface: 'terminal' })
  expect(await ui.find({ type: 'Text', text: /Skill list per turn {3}~60 -> ~40/ })).toBeDefined()
  expect(await ui.find({ key: 'gh:pr:off' })).toBeUndefined()
  expect((await ui.find({ key: 'commit:on' }))?.text).toBe(' on ')
  await ui.press({ key: 'commit:off' })
  expect(runs.some(x => x.argv.slice(3).join(' ') === 'set commit off')).toBe(true)
  await ui.unmount()
})

async function pane($: any, on: any, list: { skills: any[]; tokens: typeof LIST.tokens } = MANY, plug: Plug = {}) {
  const runs = world(on, true, list, plug)
  mock.store(on)
  await run($)
  return { runs, ui: await $.ui.mount({ ...PANE, surface: 'terminal' }) }
}
// R-1/R-2: the selected button is a bold inverse Text tab and is not dim; the others are plain and dim.
async function style(ui: any, key: string) {
  const b = await ui.find({ key })
  return {
    marked: b.children.some((c: any) => c?.props?.weight === 'bold' && c?.props?.inverse === true),
    dim: b.props.dimColor === true,
    arrows: /[<>]/.test(b.text),
  }
}
// The mode tabs: a round-bordered Box around a plain Button; the selected one has a claude border and bold text.
async function tab(ui: any, mode: string) {
  const box = await ui.find({ key: `tab:${mode}` })
  const b = await ui.find({ key: `mode:${mode}` })
  return {
    marked: box.props.borderColor === 'claude' && b.children.some((c: any) => c?.props?.weight === 'bold'),
    dim: b.props.dimColor === true,
    arrows: false,
  }
}
const SEL = { marked: true, dim: false, arrows: false }
const OFF = { marked: false, dim: true, arrows: false }
const texts = async (ui: any) => (await ui.findAll({ type: 'Text' })).map((t: any) => t.text)
const order = async (ui: any) => (await ui.findAll({ type: 'Box' })).map((b: any) => b.key).filter((k: any) => k?.startsWith('row:'))

test('the current state gets a colored badge and the marked bold button', async ($, on) => {
  const { ui } = await pane($, on)
  expect(await style(ui, 'commit:on')).toEqual(SEL)
  expect(await style(ui, 'commit:off')).toEqual(OFF)
  const badges = async (t: string) => (await ui.findAll({ type: 'Text', text: new RegExp(`^\\[${t}\\]\\s*$`) })).map((x: any) => x.props.color)
  // the marked button already shows a file skill's state; only plugin skills (no buttons) keep a badge
  expect(await badges('off')).toEqual([])
  expect(await badges('name-only')).toEqual([])
  expect(await badges('on')).toEqual(['success', 'success'])
  await ui.unmount()
})

test('the search Input filters by skill or plugin name, terms ANDed', async ($, on) => {
  const { ui } = await pane($, on)
  expect(await order(ui)).toEqual(['row:gh:issue', 'row:commit', 'row:review', 'row:gh:pr', 'row:tidy'])
  await ui.input({ key: 'q', text: 'REV', kind: 'change' })
  expect(await order(ui)).toEqual(['row:review'])
  await ui.input({ key: 'q', text: 'gh is', kind: 'change' })
  expect(await order(ui)).toEqual(['row:gh:issue'])
  await ui.input({ key: 'q', text: 'zzz', kind: 'change' })
  expect(await order(ui)).toEqual([])
  expect(await ui.find({ type: 'Text', text: /no match: zzz/ })).toBeDefined()
  await ui.input({ key: 'q', text: '', kind: 'change' })
  expect((await order(ui)).length).toBe(5)
  await ui.unmount()
})

test('the search is fuzzy: in-order letters match, a plain substring ranks first', async ($, on) => {
  const { ui } = await pane($, on)
  await ui.input({ key: 'q', text: 'rvw', kind: 'change' })
  expect(await order(ui)).toEqual(['row:review'])
  await ui.input({ key: 'q', text: 'ghi', kind: 'change' })
  expect((await order(ui))[0]).toBe('row:gh:issue')
  await ui.unmount()
})

test('a clear button appears with a query and empties the search', async ($, on) => {
  const { ui } = await pane($, on)
  expect(await ui.find({ key: 'q:clear' })).toBeUndefined()
  await ui.input({ key: 'q', text: 'rev', kind: 'change' })
  expect(await order(ui)).toEqual(['row:review'])
  await ui.press({ key: 'q:clear' })
  expect((await order(ui)).length).toBe(5)
  expect(await ui.find({ key: 'q:clear' })).toBeUndefined()
  await ui.unmount()
})

test('plugins mode lists one row per plugin and drills down behind a chip', async ($, on) => {
  const { ui } = await pane($, on)
  expect(await tab(ui, 'skills')).toEqual(SEL)
  await ui.press({ key: 'mode:plugins' })
  // skills > is hidden until the row's fold opens
  const folds = (await ui.findAll({ type: 'Button' })).filter((b: any) => b.key?.startsWith('pin:'))
  expect(folds.map((b: any) => b.key)).toEqual(['pin:(flat skills)', 'pin:gh'])
  expect(await ui.find({ key: 'group:gh' })).toBeUndefined()
  expect(await texts(ui)).toContain('  5 uses  ~45 tokens')
  expect((await texts(ui)).some((t: string) => /^\s*pinned x1\s*$/.test(t))).toBe(true)
  await ui.press({ key: 'pin:gh' })
  expect((await ui.find({ key: 'group:gh' }))?.text).toBe(' skills ▸ ')
  await ui.press({ key: 'group:gh' })
  expect(await order(ui)).toEqual(['row:gh:issue', 'row:gh:pr'])
  expect(await ui.find({ type: 'Text', text: /plugin: gh/ })).toBeDefined()
  await ui.input({ key: 'q', text: 'pr', kind: 'change' })
  expect(await order(ui)).toEqual(['row:gh:pr'])
  await ui.press({ key: 'chip:x' })
  expect(await ui.find({ key: 'chip:x' })).toBeUndefined()
  expect(await order(ui)).toEqual(['row:gh:pr'])
  await ui.press({ key: 'mode:plugins' })
  await ui.press({ key: 'pin:gh' })
  await ui.press({ key: 'group:gh' })
  await ui.press({ key: 'mode:plugins' })
  await ui.press({ key: 'mode:skills' })
  expect(await ui.find({ key: 'chip:all' })).toBeUndefined()
  await ui.unmount()
})

test('flat skills drill down as one group; plugin sums follow the search', async ($, on) => {
  const { ui } = await pane($, on)
  await ui.press({ key: 'mode:plugins' })
  await ui.press({ key: 'pin:(flat skills)' })
  await ui.press({ key: 'group:(flat skills)' })
  expect(await order(ui)).toEqual(['row:commit', 'row:review', 'row:tidy'])
  await ui.press({ key: 'mode:plugins' })
  await ui.input({ key: 'q', text: 'gh pr', kind: 'change' })
  expect(await ui.find({ type: 'Text', text: /totals over skills matching: gh pr/ })).toBeDefined()
  await ui.press({ key: 'pin:gh' })
  const gh = await ui.find({ key: 'group:gh' })
  expect(gh?.text).toBe(' skills ▸ ')
  expect(await texts(ui)).toContain('  0 uses  ~20 tokens')
  expect((await texts(ui)).some((t: string) => /pinned/.test(t))).toBe(false)
  expect(await ui.find({ key: 'group:(flat skills)' })).toBeUndefined()
  await ui.unmount()
})

test('a toggle keeps the row order and the search text', async ($, on) => {
  const { runs, ui } = await pane($, on)
  const before = await order(ui)
  await ui.press({ key: 'commit:off' })
  expect(runs.some(x => x.argv.slice(3).join(' ') === 'set commit off')).toBe(true)
  expect(await style(ui, 'commit:off')).toEqual(SEL)
  expect(await order(ui)).toEqual(before)
  await ui.input({ key: 'q', text: 'review', kind: 'change' })
  await ui.press({ key: 'review:on' })
  expect(await order(ui)).toEqual(['row:review'])
  expect((await ui.find({ key: 'q' }))?.props.value).toBe('review')
  await ui.unmount()
})

test('R-1 mode buttons: the selected one is marked and bold, the other dim; re-pressing keeps it', async ($, on) => {
  const { ui } = await pane($, on)
  expect(await tab(ui, 'skills')).toEqual(SEL)
  expect(await tab(ui, 'plugins')).toEqual(OFF)
  await ui.press({ key: 'mode:skills' })
  expect(await tab(ui, 'skills')).toEqual(SEL)
  await ui.press({ key: 'mode:plugins' })
  expect(await tab(ui, 'plugins')).toEqual(SEL)
  expect(await tab(ui, 'skills')).toEqual(OFF)
  await ui.unmount()
})

test('R-2 state toggles: only the current state of the four is marked, for each state', async ($, on) => {
  const { ui } = await pane($, on)
  for (const cur of ['on', 'name-only', 'user-only', 'off']) {
    await ui.press({ key: `commit:${cur}` })
    for (const st of ['on', 'name-only', 'user-only', 'off']) expect(await style(ui, `commit:${st}`)).toEqual(st === cur ? SEL : OFF)
  }
  await ui.unmount()
})

test('R-3 the search box wraps the Input and counts visible over total', async ($, on) => {
  const { ui } = await pane($, on)
  const input = await ui.find({ key: 'q' })
  expect(input?.props.submitLabel).toBe('done')
  expect(input?.props.label).toBe('Search')
  expect(input?.props.placeholder).toBe('type a skill or plugin name')
  const box = (await ui.findAll({ type: 'Box' })).find((b: any) => b.children.some((c: any) => c?.type === 'Input'))
  expect(box.props.borderStyle).toBe('round')
  const counter = async () => (await ui.find({ type: 'Text', text: /^\d+ \/ \d+$/ }))?.text
  expect(await counter()).toBe('5 / 5')
  await ui.input({ key: 'q', text: 'gh', kind: 'change' })
  expect(await counter()).toBe('2 / 5')
  await ui.input({ key: 'q', text: 'zzz', kind: 'change' })
  expect(await counter()).toBe('0 / 5')
  await ui.input({ key: 'q', text: 'zzz', kind: 'submit' })
  expect((await ui.find({ key: 'q' }))?.props.value).toBe('zzz')
  await ui.input({ key: 'q', text: '', kind: 'change' })
  await ui.press({ key: 'mode:plugins' })
  expect(await counter()).toBe('2 / 2')
  await ui.press({ key: 'pin:gh' })
  await ui.press({ key: 'group:gh' })
  await ui.input({ key: 'q', text: 'pr', kind: 'change' })
  expect(await counter()).toBe('1 / 2')
  await ui.unmount()
})

test('plugin names clip to 16 columns: 15 chars plus *', () => {
  expect(clip('gh-pr')).toBe('gh-pr')
  expect(clip('a'.repeat(16))).toBe('a'.repeat(16))
  expect(clip('a'.repeat(17))).toBe('a'.repeat(15) + '*')
})

test('R-4 trend: down, up, equal and zero; commas and one decimal', () => {
  expect(trend(18010, 17564)).toEqual({
    head: 'Skill list per turn   ~18,010 -> ~17,564',
    change: '\u25bc 446 (-2.5%)  saves context every turn',
    color: 'suggestion',
    filled: 19,
    ofNow: '97.5% of now',
    changed: true,
  })
  expect(trend(1000, 500)).toMatchObject({ filled: 10, ofNow: '50.0% of now' })
  expect(trend(1000, 1500)).toEqual({
    head: 'Skill list per turn   ~1,000 -> ~1,500',
    change: '\u25b2 500 (+50.0%)  adds context every turn',
    color: 'error',
    filled: 20,
    ofNow: '150.0% of now',
    changed: true,
  })
  expect(trend(40, 40)).toMatchObject({ change: 'no change', color: undefined, filled: 0, changed: false })
  expect(trend(0, 0)).toMatchObject({ change: 'no change', filled: 0, ofNow: '', changed: false })
  // Growth from nothing: an increase with no percentage, never a division by zero.
  expect(trend(0, 500)).toMatchObject({ change: '\u25b2 500  adds context every turn', color: 'error', filled: 20, ofNow: '', changed: true })
})

test('R-4 the pane draws the summary, the bar and the timing note only on a change', async ($, on) => {
  const { ui } = await pane($, on)
  expect(await ui.find({ type: 'Text', text: /^\u25bc 85 \(-68\.0%\) {2}saves context every turn$/ })).toMatchObject({ props: { color: 'suggestion' } })
  expect((await ui.find({ type: 'Text', text: /^\u2588+$/ }))?.text.length).toBe(7)
  expect((await ui.find({ type: 'Text', text: /^\u2591+$/ }))?.text.length).toBe(13)
  expect(await ui.find({ type: 'Text', text: 'Flat skill changes in settings.json apply in the running session; custom settings and plugin timing may vary.' })).toMatchObject({ props: { dimColor: true } })
  expect(await texts(ui)).not.toContainEqual(expect.stringContaining('tokens ~'))
  await ui.unmount()
})

test('R-4 no change: dim, no arrow, no timing note', async ($, on) => {
  const { ui } = await pane($, on, { ...MANY, tokens: { current: 40, recommended: 40 } })
  expect(await ui.find({ type: 'Text', text: /^no change$/ })).toMatchObject({ props: { dimColor: true } })
  expect(await ui.find({ type: 'Text', text: /Flat skill changes in settings.json apply/ })).toBeUndefined()
  expect((await ui.find({ type: 'Text', text: /^\u2591+$/ }))?.text.length).toBe(20)
  await ui.unmount()
})

test('R-5 one ? on the summary line toggles the state help; a pane open folds it', async ($, on) => {
  const { ui } = await pane($, on)
  const before = await order(ui)
  expect((await ui.findAll({ type: 'Button' })).filter((b: any) => b.key === 'help')).toHaveLength(1)
  expect(await ui.find({ key: 'help-box' })).toBeUndefined()
  expect(await texts(ui)).not.toContain('Recommended')
  await ui.press({ key: 'help' })
  const box = await ui.find({ key: 'help-box' })
  expect(box?.props.borderStyle).toBe('round')
  const shown = await texts(ui)
  expect(shown).toContain('What do the states mean?')
  expect(shown).toContain('Recommended')
  expect((await ui.find({ key: 'help' }))?.text).toBe(' ▴ ')
  for (const h of STATE_HELP) expect(shown).toContain(h)
  expect(STATE_HELP.map(h => h.split(' ')[0])).toEqual(['on', 'name-only', 'user-only', 'off'])
  expect(await order(ui)).toEqual(before)
  expect(await tab(ui, 'skills')).toEqual(SEL)
  await ui.press({ key: 'help' })
  expect(await ui.find({ key: 'help-box' })).toBeUndefined()
  await ui.press({ key: 'help' })
  await run($)
  expect(await ui.find({ key: 'help-box' })).toBeUndefined()
  await ui.unmount()
})

// R-6: 35 enabled plugins, one never-called skill each, beside MANY (gh is used).
const IDLE = {
  ...MANY,
  skills: [
    ...MANY.skills,
    ...Array.from({ length: 35 }, (_, i) => {
      const p = `plugin-${String(i + 1).padStart(2, '0')}`
      return { name: `${p}:s`, state: 'on', source: `plugin:${p}`, uses: 0, last_used: null, tokens: 1, pinned_by: [], description: 'd' }
    }),
  ],
}

test('R-6 pack fills lines up to the width', () => {
  const names = IDLE.skills.slice(5).map(s => s.source.slice(7))
  const lines = pack(names, 80)
  expect(lines.every(l => `${l.join(', ')},`.length <= 80)).toBe(true)
  expect(lines.flat()).toEqual(names)
  expect(lines).toHaveLength(5)
  expect(pack(['a', 'b'], 80)).toEqual([['a', 'b']])
  expect(pack(['aaaa', 'bbbb'], 8)).toEqual([['aaaa'], ['bbbb']])
})

test('R-6 idle plugins fold to one line behind ... +N, and less folds them back', async ($, on) => {
  const { ui } = await pane($, on, IDLE)
  const shown = await texts(ui)
  expect(shown).toContain('35 plugins with no skill calls in 30d')
  expect(shown.some((t: string) => t.includes('hooks, statusline or MCP'))).toBe(true)
  expect(shown.some((t: string) => t.includes('# plugins with 0 uses'))).toBe(false)
  const lines = async () => (await texts(ui)).filter((t: string) => /^plugin-\d\d, /.test(t))
  expect(await lines()).toHaveLength(1)
  const first = (await lines())[0].split(',').filter((s: string) => s.trim()).length
  expect((await ui.find({ key: 'idle:more' }))?.text).toBe(`+${35 - first} 더보기 ▾`)
  await ui.press({ key: 'idle:more' })
  expect(await lines()).toHaveLength(5)
  expect((await ui.find({ key: 'idle:more' }))?.text).toBe('접기 ▴')
  await ui.press({ key: 'idle:more' })
  expect(await lines()).toHaveLength(1)
  await ui.unmount()
})

test('R-6 a short idle list has no expand button', async ($, on) => {
  const { ui } = await pane($, on, { ...IDLE, skills: IDLE.skills.slice(0, 8) })
  expect(await texts(ui)).toContain('3 plugins with no skill calls in 30d')
  expect(await ui.find({ key: 'idle:more' })).toBeUndefined()
  await ui.unmount()
})

const PINS = {
  skills: [
    { name: 'alpha', state: 'on', source: 'skill', uses: 1, last_used: null, tokens: 10, pinned_by: ['p1', 'p2', 'p3'], description: 'd' },
    { name: 'beta', state: 'on', source: 'skill', uses: 0, last_used: null, tokens: 12, pinned_by: ['q'], description: 'd' },
    { name: 'gamma', state: 'on', source: 'skill', uses: 2, last_used: null, tokens: 1, pinned_by: [], description: 'd' },
  ],
  tokens: { current: 23, recommended: 23 },
}

test('R-7 rows spell out uses and tokens; only pinned rows get pinned xN [?]', async ($, on) => {
  const { ui } = await pane($, on, PINS)
  const shown = await texts(ui)
  expect(shown.some((t: string) => /1 uses\s+~10 tokens/.test(t))).toBe(true)
  expect(shown).toContain('  pinned x3 ')
  expect(shown.some((t: string) => /2 uses\s+~1 tokens\b/.test(t))).toBe(true)
  expect(shown.some((t: string) => /\d+[ut]\b/.test(t))).toBe(false)
  expect((await ui.find({ key: 'pin:alpha' }))?.text).toBe(' ▾ ')
  expect(await ui.find({ key: 'pin:gamma' })).toBeUndefined()
  await ui.unmount()
})

test('R-7 [?] is an accordion that a filter change or a pane open folds', async ($, on) => {
  const { ui } = await pane($, on, PINS)
  await ui.press({ key: 'pin:alpha' })
  const shown = await texts(ui)
  expect(shown).toContain('Pinned: other skills call this one, so it is kept visible to Claude.')
  expect(shown).toContain('Referenced by (3 skills):')
  expect(shown).toContain('    p1, p2, p3')
  expect((await ui.find({ key: 'pin:alpha' }))?.text).toBe(' ▴ ')
  await ui.press({ key: 'pin:beta' })
  expect(await ui.find({ key: 'pinned:alpha' })).toBeUndefined()
  expect(await texts(ui)).toContain('    q')
  await ui.press({ key: 'pin:beta' })
  expect(await ui.find({ key: 'pinned:beta' })).toBeUndefined()
  await ui.press({ key: 'pin:alpha' })
  await ui.input({ key: 'q', text: 'beta', kind: 'change' })
  await ui.input({ key: 'q', text: '', kind: 'change' })
  expect(await ui.find({ key: 'pinned:alpha' })).toBeUndefined()
  await ui.press({ key: 'pin:alpha' })
  await run($)
  expect(await ui.find({ key: 'pinned:alpha' })).toBeUndefined()
  await ui.unmount()
})

const sk = (name: string, source: string, extra: object = {}) =>
  ({ name, state: 'on', source, uses: 0, last_used: null, tokens: 20, pinned_by: [] as string[], description: 'd', ...extra })
const PLUGS = {
  skills: [
    sk('gh:issue', 'plugin:gh', { uses: 5, pinned_by: ['x'] }),
    sk('tools:a', 'plugin:tools'),
    sk('more:a', 'plugin:more'),
    sk('more:b', 'plugin:more', { uses: 1 }),
    sk('old:a', 'plugin:old', { state: 'off' }),
    sk('commit', 'skill'),
    sk('review', 'skill', { pinned_by: ['z'] }),
    sk('tidy', 'skill'),
  ],
  tokens: { current: 160, recommended: 160 },
}
const plugRuns = (runs: any[]) => runs.filter(r => r.argv[3] === 'plugin').map(r => r.argv.slice(3))

test('R-8 plugin rows spell out counts and carry on/off with the current one marked', async ($, on) => {
  const { ui } = await pane($, on, PLUGS)
  await ui.press({ key: 'mode:plugins' })
  expect(await texts(ui)).toContain('  0 uses  ~20 tokens')
  expect(await texts(ui)).toContain('  1 uses  ~40 tokens')
  // No separate state text: the highlighted button is the current state.
  expect((await texts(ui)).some((t: string) => /^\s*\[(on|off)\]/.test(t) && t.startsWith('  ['))).toBe(false)
  const row = (await ui.findAll({ type: 'Box' })).find((b: any) => b.key === 'prow:tools')
  expect(row.children.filter((c: any) => c?.type === 'Button').map((c: any) => c.props.key)).toEqual(['pin:tools', 'on:tools', 'off:tools'])
  expect(await style(ui, 'on:tools')).toEqual(SEL)
  expect(await style(ui, 'off:tools')).toEqual(OFF)
  expect(await style(ui, 'on:old')).toEqual(OFF)
  expect(await style(ui, 'off:old')).toEqual(SEL)
  await ui.unmount()
})

test('R-8 off asks inline first; Confirm runs plugin off --yes, Cancel runs nothing; on runs at once', async ($, on) => {
  const { runs, ui } = await pane($, on, PLUGS)
  await ui.press({ key: 'mode:plugins' })
  await ui.press({ key: 'off:tools' })
  expect(await texts(ui)).toContain('Turn off "tools"? 1 skill leaves the / menu. 0 uses in 30d.')
  expect(plugRuns(runs)).toEqual([])
  await ui.press({ key: 'cancel:tools' })
  expect(await ui.find({ key: 'confirm:tools' })).toBeUndefined()
  expect(plugRuns(runs)).toEqual([])
  await ui.press({ key: 'off:tools' })
  await ui.press({ key: 'off:more' })
  expect(await ui.find({ key: 'confirm:tools' })).toBeUndefined()
  expect(await texts(ui)).toContain('Turn off "more"? 2 skills leave the / menu. 1 use in 30d.')
  await ui.press({ key: 'confirm-off:more' })
  expect(plugRuns(runs)).toEqual([['plugin', 'more', 'off', '--yes']])
  expect(await ui.find({ key: 'confirm:more' })).toBeUndefined()
  await ui.press({ key: 'on:old' })
  expect(plugRuns(runs)).toEqual([['plugin', 'more', 'off', '--yes'], ['plugin', 'old', 'on']])
  await ui.unmount()
})

test('R-8 a pinned plugin shows off (locked) and no off button', async ($, on) => {
  const { ui } = await pane($, on, PLUGS)
  await ui.press({ key: 'mode:plugins' })
  expect(await ui.find({ key: 'off:gh' })).toBeUndefined()
  const shown = await texts(ui)
  expect(shown).toContain(' off (locked)')
  expect(shown).not.toContain("Locked: other plugins' skills depend on this one. Use the CLI with --force.")
  // The ? sits in the row and opens the box that explains and lists who pins it (R-8 -> R-7).
  const row = (await ui.findAll({ type: 'Box' })).find((b: any) => b.key === 'prow:gh')
  expect(row.children.some((c: any) => c?.props?.key === 'pin:gh')).toBe(true)
  await ui.press({ key: 'pin:gh' })
  expect((await texts(ui)).some((t: string) => t.trim() === "Locked: other plugins' skills depend on this one. Use the CLI with --force.")).toBe(true)
  expect((await ui.find({ key: 'pinned:gh' }))?.props.borderStyle).toBe('round')
  expect(await texts(ui)).toContain('Locked by 1 skill outside this plugin:')
  expect(await texts(ui)).toContain('    x')
  await ui.press({ key: 'pin:gh' })
  expect(await ui.find({ key: 'pinned:gh' })).toBeUndefined()
  await ui.unmount()
})

test('R-8 a plugin pinned only by its own skills is not locked', async ($, on) => {
  const own = { ...PLUGS, skills: [sk('solo:a', 'plugin:solo', { pinned_by: ['solo:b'] }), sk('solo:b', 'plugin:solo')] }
  const { ui } = await pane($, on, own)
  await ui.press({ key: 'mode:plugins' })
  expect(await ui.find({ key: 'off:solo' })).toBeDefined()
  expect(await texts(ui)).not.toContain(' off (locked)')
  await ui.unmount()
})

test('R-8 (flat skills) under a search sets only the listed flat skills', async ($, on) => {
  const { runs, ui } = await pane($, on, PLUGS)
  await ui.press({ key: 'mode:plugins' })
  await ui.input({ key: 'q', text: 'tidy', kind: 'change' })
  await ui.press({ key: 'flat:off' })
  expect(runs.filter(r => r.argv[3] === 'set').map(r => r.argv.slice(4))).toEqual([['tidy', 'off']])
  await ui.unmount()
})

test('R-8 (flat skills) sets every flat skill, skipping pinned ones for user-only', async ($, on) => {
  const { runs, ui } = await pane($, on, PLUGS)
  await ui.press({ key: 'mode:plugins' })
  const row = (await ui.findAll({ type: 'Box' })).find((b: any) => b.key === 'prow:(flat skills)')
  expect(row.children.filter((c: any) => c?.type === 'Button').map((c: any) => c.props.key)).toEqual([
    'pin:(flat skills)', 'flat:on', 'flat:name-only', 'flat:user-only', 'flat:off',
  ])
  expect(await style(ui, 'flat:on')).toEqual(SEL)
  await ui.press({ key: 'flat:user-only' })
  expect(runs.filter(r => r.argv[3] === 'set').map(r => r.argv.slice(4))).toEqual([['commit', 'user-only'], ['tidy', 'user-only']])
  expect(JSON.stringify(runs.toasts.at(-1))).toContain('2 set, 1 skipped (pinned)')
  for (const st of ['on', 'name-only', 'user-only', 'off']) expect(await style(ui, `flat:${st}`)).toEqual(OFF)
  await ui.unmount()
})

test('#2487 plugin off draws at once, blocks the row while the engine runs, then confirms', async ($, on) => {
  let open!: () => void
  let began!: () => void
  const gate = new Promise<void>(r => (open = r))
  const started = new Promise<void>(r => (began = r))
  const { runs, ui } = await pane($, on, PLUGS, { gates: { tools: gate }, started: began })
  await ui.press({ key: 'mode:plugins' })
  await ui.press({ key: 'off:tools' })
  const press = ui.press({ key: 'confirm-off:tools' })
  await started
  // Engine still running: the off pill is already selected and the row shows the busy marker.
  expect(await style(ui, 'off:tools')).toEqual(SEL)
  expect(await style(ui, 'on:tools')).toEqual(OFF)
  const busyText = async () => (await texts(ui)).includes(' ...')
  expect(await busyText()).toBe(true)
  expect(await ui.find({ key: 'confirm:tools' })).toBeUndefined()
  await ui.press({ key: 'on:tools' })
  expect(plugRuns(runs)).toEqual([['plugin', 'tools', 'off', '--yes']])
  open()
  await press
  expect(await busyText()).toBe(false)
  expect(runs.at(-1)?.argv[3]).not.toBe('plugin') // the confirming reload ran after it
  await ui.unmount()
})

test('#2487 an engine failure restores the old state, toasts the reason and reloads', async ($, on) => {
  const { runs, ui } = await pane($, on, PLUGS, { fail: 'policy blocks tools' })
  await ui.press({ key: 'mode:plugins' })
  const loads = runs.filter(r => r.argv[3] === 'list').length
  await ui.press({ key: 'off:tools' })
  await ui.press({ key: 'confirm-off:tools' })
  expect(await style(ui, 'on:tools')).toEqual(SEL)
  expect(await style(ui, 'off:tools')).toEqual(OFF)
  expect(await texts(ui)).not.toContain(' ...')
  expect(JSON.stringify(runs.toasts.at(-1))).toContain('skills-map failed, reverted: policy blocks tools')
  expect(runs.filter(r => r.argv[3] === 'list').length).toBe(loads + 1)
  await ui.press({ key: 'on:old' })
  expect(await style(ui, 'off:old')).toEqual(SEL)
  await ui.unmount()
})

test('#2487 one row settling keeps another row in flight drawn optimistically', async ($, on) => {
  let open!: () => void
  let began!: () => void
  const gate = new Promise<void>(r => (open = r))
  const started = new Promise<void>(r => (began = r))
  const { runs, ui } = await pane($, on, PLUGS, { gates: { tools: gate }, started: (n: string) => n === 'tools' && began() })
  await ui.press({ key: 'mode:plugins' })
  await ui.press({ key: 'off:tools' })
  const press = ui.press({ key: 'confirm-off:tools' })
  await started
  // old settles and reloads while tools is still running; the fake engine still lists tools as on.
  await ui.press({ key: 'on:old' })
  expect(await style(ui, 'on:old')).toEqual(SEL)
  expect(await style(ui, 'off:tools')).toEqual(SEL)
  open()
  await press
})

test('#2487 a running (flat skills) bulk set blocks the single flat skill rows', async ($, on) => {
  let open!: () => void
  let began!: () => void
  const gate = new Promise<void>(r => (open = r))
  const started = new Promise<void>(r => (began = r))
  const { runs, ui } = await pane($, on, PLUGS, { gates: { commit: gate }, started: (n: string) => n === 'commit' && began() })
  await ui.press({ key: 'mode:plugins' })
  const bulk = ui.press({ key: 'flat:off' })
  await started
  await ui.press({ key: 'mode:skills' })
  await ui.press({ key: 'commit:name-only' })
  open()
  await bulk
  expect(runs.filter(r => r.argv[3] === 'set').map(r => r.argv.slice(4)).some(a => a[1] === 'name-only')).toBe(false)
  await ui.unmount()
})

// #2500: the Recommended bulk apply pill.
const REC = '# per-turn listing ~160 -> ~120 tokens; 2 change(s)\n  commit: on -> user-only\n  tidy: on -> name-only'
const helpOpen = async (ui: any) => ui.press({ key: 'help' })
const applyRuns = (runs: any[]) => runs.filter(r => r.argv[3] === 'apply')
// A gate on the fake engine's <name> verb: started resolves when it begins, open() lets it finish.
const gated = (name: string) => {
  let open!: () => void
  let began!: () => void
  const gate = new Promise<void>(r => (open = r))
  const started = new Promise<void>(r => (began = r))
  return { open: () => open(), started, plug: { rec: REC, gates: { [name]: gate }, started: (n: string) => n === name && began() } }
}

test('#2500 no apply pill when recommend lists no changes', async ($, on) => {
  const { ui } = await pane($, on, PLUGS)
  await helpOpen(ui)
  expect(await ui.find({ key: 'apply' })).toBeUndefined()
  await ui.unmount()
})

test('#2500 apply N shows beside Recommended when recommend lists changes', async ($, on) => {
  const two = await pane($, on, PLUGS, { rec: REC })
  await helpOpen(two.ui)
  const b = await two.ui.find({ key: 'apply' })
  expect(b.text).toBe(' apply 2 ')
  expect(b.children.some((c: any) => c?.props?.weight === 'bold' && c?.props?.inverse === true && c?.props?.color === 'success')).toBe(true)
  expect(b.text).not.toMatch(/[[\]]/)
  await two.ui.unmount()
})

test('#2500 apply asks first; Cancel writes nothing; Confirm runs apply --yes once with the live records', async ($, on) => {
  const runs = world(on, true, PLUGS, { rec: REC })
  mock.store(on)
  mock.clock(on, { now: 1_700_000_000_000 })
  await $.skill.prompt({ skill: 'commit', text: 't', frontmatter: {}, source: 'userSettings' } as any)
  await run($)
  const ui = await $.ui.mount({ ...PANE, surface: 'terminal' })
  await helpOpen(ui)
  await ui.press({ key: 'apply' })
  expect((await ui.find({ key: 'confirm-apply' }))?.text).toBe(' Confirm apply 2 ')
  expect((await ui.find({ key: 'cancel-apply' }))?.text).toBe(' Cancel ')
  await ui.press({ key: 'cancel-apply' })
  expect(await ui.find({ key: 'confirm-apply' })).toBeUndefined()
  expect(applyRuns(runs)).toEqual([])
  await ui.press({ key: 'apply' })
  await ui.press({ key: 'confirm-apply' })
  expect(applyRuns(runs).map(r => r.argv.slice(3))).toEqual([['apply', '--yes', '--with-store', '-']])
  expect(JSON.parse(applyRuns(runs)[0].stdin).map((x: any) => x.skill)).toEqual(['commit'])
  expect(JSON.stringify(runs.toasts.at(-1))).toContain('2 change(s)')
  expect(JSON.stringify(runs.toasts.at(-1))).not.toContain('x: on -> off')
  // the confirming reload: Recommended has no changes, so the pill is gone
  expect(await ui.find({ key: 'apply' })).toBeUndefined()
  expect(await texts(ui)).toContain('# per-turn listing ~40 -> ~40 tokens; 0 change(s)\n  (no changes)')
  expect(await style(ui, 'commit:user-only')).toEqual(SEL)
  expect(await style(ui, 'tidy:name-only')).toEqual(SEL)
  await ui.unmount()
})

test('#2500 apply draws the new states at once and shows BUSY while the engine runs', async ($, on) => {
  const { open, started, plug } = gated('apply')
  const { runs, ui } = await pane($, on, PLUGS, plug)
  await helpOpen(ui)
  await ui.press({ key: 'apply' })
  const press = ui.press({ key: 'confirm-apply' })
  await started
  expect(await style(ui, 'commit:user-only')).toEqual(SEL)
  expect(await style(ui, 'tidy:name-only')).toEqual(SEL)
  expect(await style(ui, 'review:on')).toEqual(SEL)
  expect(await ui.find({ key: 'apply' })).toBeUndefined()
  const busy = await ui.find({ type: 'Text', text: ' apply 2 ' })
  expect(busy?.props.inverse && busy?.props.dimColor).toBe(true)
  expect(await texts(ui)).toContain(' ...')
  // apply in flight: a single flat row and the flat bulk set are ignored
  await ui.press({ key: 'review:off' })
  await ui.press({ key: 'mode:plugins' })
  await ui.press({ key: 'flat:off' })
  expect(runs.filter(r => r.argv[3] === 'set')).toEqual([])
  open()
  await press
  expect(await texts(ui)).not.toContain(' ...')
  await ui.unmount()
})

test('#2500 an apply failure restores the old states and toasts the reason', async ($, on) => {
  const { runs, ui } = await pane($, on, PLUGS, { rec: REC, applyFail: 'state save failed' })
  await helpOpen(ui)
  await ui.press({ key: 'apply' })
  await ui.press({ key: 'confirm-apply' })
  expect(await style(ui, 'commit:on')).toEqual(SEL)
  expect(await style(ui, 'tidy:on')).toEqual(SEL)
  expect(JSON.stringify(runs.toasts.at(-1))).toContain('skills-map failed, reverted: state save failed')
  expect((await ui.find({ key: 'apply' }))?.text).toBe(' apply 2 ')
  await ui.unmount()
})

test('#2500 a running flat bulk set blocks apply', async ($, on) => {
  const { open, started, plug } = gated('commit')
  const { runs, ui } = await pane($, on, PLUGS, plug)
  await helpOpen(ui)
  await ui.press({ key: 'mode:plugins' })
  const bulk = ui.press({ key: 'flat:off' })
  await started
  await ui.press({ key: 'apply' })
  await ui.press({ key: 'confirm-apply' })
  expect(applyRuns(runs)).toEqual([])
  open()
  await bulk
  await ui.unmount()
})

test('#2500 a running single flat set blocks apply', async ($, on) => {
  const { open, started, plug } = gated('tidy')
  const { runs, ui } = await pane($, on, PLUGS, plug)
  await helpOpen(ui)
  const one = ui.press({ key: 'tidy:off' })
  await started
  await ui.press({ key: 'apply' })
  await ui.press({ key: 'confirm-apply' })
  expect(applyRuns(runs)).toEqual([])
  open()
  await one
  await ui.unmount()
})

test('#2500 changes() reads only the diff lines of real recommend output', () => {
  const out = [
    '# per-turn listing ~19794 -> ~14135 tokens; 3 change(s)',
    '  agent-factory-api-af01: on -> user-only',
    '  gh:pr: name-only -> on',
    '  tidy: user-only -> off',
    "# plugins with 0 uses in 30d ('skills-map plugin <name> off'): gh",
  ].join('\n')
  expect([...changes(out)]).toEqual([['agent-factory-api-af01', 'user-only'], ['gh:pr', 'on'], ['tidy', 'off']])
  expect(changes('# per-turn listing ~40 -> ~40 tokens; 0 change(s)\n  (no changes)').size).toBe(0)
  expect(changes('').size).toBe(0)
})

test('#2500 Confirm recomputes first; a changed recommendation is shown for a second Confirm, not applied', async ($, on) => {
  const plug = { rec: REC }
  const { runs, ui } = await pane($, on, PLUGS, plug)
  await helpOpen(ui)
  await ui.press({ key: 'apply' })
  plug.rec = '# per-turn listing ~160 -> ~140 tokens; 1 change(s)\n  tidy: on -> off'
  await ui.press({ key: 'confirm-apply' })
  expect(runs.some(r => r.argv[3] === 'recommend' && r.argv.includes('--refresh'))).toBe(true)
  expect(applyRuns(runs)).toEqual([])
  expect(JSON.stringify(runs.toasts.at(-1))).toContain('the recommendation changed (2 -> 1 changes)')
  expect((await ui.find({ key: 'confirm-apply' }))?.text).toBe(' Confirm apply 1 ')
  await ui.press({ key: 'confirm-apply' })
  expect(applyRuns(runs).length).toBe(1)
  expect(await style(ui, 'tidy:off')).toEqual(SEL)
  expect(await style(ui, 'commit:on')).toEqual(SEL)
  await ui.unmount()
})

test('#2500 a running plugin write blocks apply, and the toast says why', async ($, on) => {
  const { open, started, plug } = gated('tools')
  const { runs, ui } = await pane($, on, PLUGS, plug)
  await helpOpen(ui)
  await ui.press({ key: 'mode:plugins' })
  await ui.press({ key: 'off:tools' })
  const off = ui.press({ key: 'confirm-off:tools' })
  await started
  await ui.press({ key: 'apply' })
  await ui.press({ key: 'confirm-apply' })
  expect(applyRuns(runs)).toEqual([])
  expect(JSON.stringify(runs.toasts.at(-1))).toContain('another change is still running')
  open()
  await off
  await ui.unmount()
})

test('#2500 a running apply blocks plugin rows', async ($, on) => {
  const { open, started, plug } = gated('apply')
  const { runs, ui } = await pane($, on, PLUGS, plug)
  await helpOpen(ui)
  await ui.press({ key: 'apply' })
  const press = ui.press({ key: 'confirm-apply' })
  await started
  await ui.press({ key: 'mode:plugins' })
  await ui.press({ key: 'on:old' })
  expect(plugRuns(runs)).toEqual([])
  open()
  await press
  await ui.unmount()
})


// F-3 (dEitY719/dotfiles#2502): session.start re-projects state into settings.json.
test('F-3 session.start runs the engine project subcommand', async ($, on) => {
  // Fake engine: state holds an override, settings.json has no skillOverrides, so 'project' writes them.
  const runs = world(on, false)
  mock.store(on)
  await $.session.start({ cwd: '/', surface: null, isInteractive: true } as any)
  const proj = runs.find(r => r.argv[3] === 'project')
  expect(proj?.argv.slice(0, 2)).toEqual(['python3', '-I'])
  expect(proj?.argv[2]).toMatch(/\/bin\/skills_map\.py$/)
  expect(proj?.argv.length).toBe(4)
})

test('F-3 an engine failure on session.start does not block the session', async ($, on) => {
  const seen: string[] = []
  on('command.register', () => ({ value: { command: 'skills-map' } }))
  on('session.start', (_$: any, e: any) => ({ cwd: e.cwd }))
  on('process.run', (_$: any, e: any) => {
    seen.push(e.argv[3])
    throw new Error('python3 not found')
  })
  const r = await $.session.start({ cwd: '/x', surface: null, isInteractive: true } as any)
  expect(seen).toEqual(['project'])
  expect(r).toEqual({ cwd: '/x' })
})

test('#2: saved overrides that may have no effect show in the pane warning', async ($, on) => {
  world(on, true, { ...LIST, stale: ['skillOverrides.gh:pr: plugin skill key, ignored by Claude Code'] } as any)
  mock.store(on)
  await run($)
  const ui = await $.ui.mount({ ...PANE, surface: 'terminal' })
  expect(await ui.find({ type: 'Text', text: /1 saved override to check/ })).toBeDefined()
  await ui.unmount()
})
