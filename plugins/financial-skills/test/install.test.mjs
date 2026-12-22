import { test } from 'node:test';
import assert from 'node:assert/strict';
import { existsSync, mkdirSync, readFileSync, readdirSync, readlinkSync, rmSync, symlinkSync, writeFileSync } from 'node:fs';
import { spawnSync } from 'node:child_process';
import { join } from 'node:path';
import { sameTree, verifySkill } from '../scripts/lib.mjs';
import { ROOT, entry, makeRepo, sandbox, skillMd, skillRepo, tmp } from './helpers.mjs';

const dirsFor = (base, skill) => ['.claude', '.agents', '.hermes'].map((d) => join(base, d, 'skills', skill));

test('dry-run shows target, fork, sha, skill, agents and commands without changing anything', () => {
  const e = skillRepo('one', 'one-skill');
  const s = sandbox([e]);
  const r = s.run('catalog.mjs', 'install', 'DRY_RUN=1');
  assert.equal(r.code, 0, r.out);
  for (const want of [s.home, '-g', e.fork, e.sha, 'one-skill', 'claude-code codex opencode hermes-agent', '--copy', 'fetch -q --depth 1']) assert.ok(r.out.includes(want), want);
  assert.equal(s.cliCalls().length, 0);
  assert.ok(!existsSync(join(s.home, '.claude')));
  assert.doesNotMatch(r.out, /이미 있음/); // no existing target, no note
});

test('dry-run flags a target that already exists, once, without changing it', () => {
  const s = sandbox([skillRepo('one', 'one-skill')]);
  const mine = join(s.home, '.claude', 'skills', 'one-skill');
  mkdirSync(mine, { recursive: true });
  writeFileSync(join(mine, 'SKILL.md'), 'mine');
  const r = s.run('catalog.mjs', 'install', 'DRY_RUN=1');
  assert.equal(r.code, 0, r.out);
  const flagged = r.out.split('\n').filter((l) => l.includes('[이미 있음'));
  assert.equal(flagged.length, 1, r.out);
  assert.ok(flagged[0].includes(`claude-code -> ${mine}`), flagged[0]);
  assert.ok(flagged[0].includes('make uninstall one'), flagged[0]);
  assert.equal(readFileSync(join(mine, 'SKILL.md'), 'utf8'), 'mine');
  assert.equal(s.cliCalls().length, 0);
});

test('installs approved entries to all four agents, skips pending ones', () => {
  const a = skillRepo('one', 'one-skill');
  const p = skillRepo('two', 'two-skill', { review: { status: 'pending', reviewed_at: null } });
  const s = sandbox([a, p]);
  const r = s.run('catalog.mjs', 'install');
  assert.equal(r.code, 0, r.out);
  for (const d of dirsFor(s.home, 'one-skill')) assert.ok(existsSync(join(d, 'ref', 'a.md')), d);
  assert.match(r.out, /SKIP  two: review.status=pending/);
  assert.ok(!existsSync(join(s.home, '.claude', 'skills', 'two-skill')));
  const calls = s.cliCalls();
  assert.equal(calls.length, 1);
  assert.equal(calls[0].cwd, s.home);
  assert.deepEqual(calls[0].args.slice(2), ['--skill', 'one-skill', '-a', 'claude-code', 'codex', 'opencode', 'hermes-agent', '-g', '-y', '--copy']);
});

test('rerun is idempotent: same content is skipped without calling the CLI', () => {
  const s = sandbox([skillRepo('one', 'one-skill')]);
  assert.equal(s.run('catalog.mjs', 'install').code, 0);
  const r = s.run('catalog.mjs', 'install');
  assert.equal(r.code, 0, r.out);
  assert.match(r.out, /이미 설치됨 \(같은 SHA 내용\)/);
  assert.equal(s.cliCalls().length, 1);
});

test('existing skill with different content is preserved and the item fails', () => {
  const s = sandbox([skillRepo('one', 'one-skill')]);
  const mine = join(s.home, '.claude', 'skills', 'one-skill');
  mkdirSync(mine, { recursive: true });
  writeFileSync(join(mine, 'SKILL.md'), 'mine');
  const r = s.run('catalog.mjs', 'install');
  assert.equal(r.code, 1, r.out);
  assert.match(r.out, /덮어쓰지 않습니다/);
  assert.match(r.out, /make uninstall one AGENTS='claude-code' FORCE=1/);
  assert.doesNotMatch(r.out, /이미 있음/); // the dry-run note never shows on a real install
  assert.equal(readFileSync(join(mine, 'SKILL.md'), 'utf8'), 'mine');
  assert.equal(s.cliCalls().length, 0);
});

test('a dangling symlink at the target is preserved; install rejects SKILL', () => {
  const s = sandbox([skillRepo('one', 'one-skill')]);
  const mine = join(s.home, '.claude', 'skills', 'one-skill');
  mkdirSync(join(s.home, '.claude', 'skills'), { recursive: true });
  symlinkSync('/nonexistent/skill', mine);
  const r = s.run('catalog.mjs', 'install');
  assert.equal(r.code, 1, r.out);
  assert.equal(readlinkSync(mine), '/nonexistent/skill');
  assert.equal(s.run('catalog.mjs', 'install', 'SKILL=one').code, 2);
  assert.equal(s.cliCalls().length, 0);
});

test('only missing agents are installed when some already match', () => {
  const s = sandbox([skillRepo('one', 'one-skill')]);
  assert.equal(s.run('catalog.mjs', 'install', 'AGENTS=claude-code').code, 0);
  const r = s.run('catalog.mjs', 'install');
  assert.equal(r.code, 0, r.out);
  assert.deepEqual(s.cliCalls().map((c) => c.args.slice(5, -3)), [['claude-code'], ['codex', 'opencode', 'hermes-agent']]);
});

test('install-one installs one id; pending and unknown ids fail', () => {
  const s = sandbox([skillRepo('one', 'one-skill'), skillRepo('two', 'two-skill'), skillRepo('p', 'p-skill', { review: { status: 'pending', reviewed_at: null } })]);
  const r = s.run('catalog.mjs', 'install-one', 'SKILL=two', 'AGENTS=codex');
  assert.equal(r.code, 0, r.out);
  assert.ok(existsSync(join(s.home, '.agents', 'skills', 'two-skill', 'SKILL.md')));
  assert.ok(!existsSync(join(s.home, '.agents', 'skills', 'one-skill')));
  const p = s.run('catalog.mjs', 'install-one', 'SKILL=p');
  assert.equal(p.code, 1);
  assert.match(p.out, /review.status=pending/);
  assert.equal(s.run('catalog.mjs', 'install-one', 'SKILL=nope').code, 2);
});

test('wrong SHA, missing skill and unreachable fork fail; partial failure exits non-zero', () => {
  const good = skillRepo('good', 'good-skill');
  const wrongSha = skillRepo('wrongsha', 'w-skill', { sha: 'b'.repeat(40) });
  const missing = skillRepo('missing', 'm-skill', { path: 'skills/nope' });
  const renamed = skillRepo('renamed', 'r-skill', { skill: 'other-name' });
  const offline = entry({ id: 'offline', skill: 'o-skill', fork: 'file:///nonexistent/repo.git' });
  const s = sandbox([good, wrongSha, missing, renamed, offline]);
  const r = s.run('catalog.mjs', 'install');
  assert.equal(r.code, 1, r.out);
  assert.match(r.out, /OK    good: 설치/);
  assert.match(r.out, /FAIL  wrongsha: git fetch/);
  assert.match(r.out, /FAIL  missing: SKILL.md 없음/);
  assert.match(r.out, /FAIL  renamed: SKILL.md name 불일치/);
  assert.match(r.out, /FAIL  offline: git fetch/);
  assert.match(r.out, /4\/5개 항목 실패/);
  assert.ok(existsSync(join(s.home, '.claude', 'skills', 'good-skill', 'SKILL.md')));
  assert.equal(s.cliCalls().length, 1);
});

test('argument validation: AGENTS checked, install rejects SKILL', () => {
  const s = sandbox([skillRepo('one', 'one-skill')]);
  for (const args of [['AGENTS=cursor'], ['AGENTS=,'], ['SKILL=one'], ['TARGET_DIR=/x'], ['SCOPE=project']]) assert.equal(s.run('catalog.mjs', 'install', ...args).code, 2, args.join(' '));
  assert.equal(s.cliCalls().length, 0);
});

test('check verifies SKILL.md name and LICENSE at the pinned SHA', () => {
  const ok = skillRepo('one', 'one-skill');
  const bad = skillRepo('two', 'two-skill', { skill: 'wrong' });
  const s = sandbox([ok, bad]);
  const r = s.run('catalog.mjs', 'check');
  assert.equal(r.code, 1, r.out);
  assert.match(r.out, /OK    one/);
  assert.match(r.out, /FAIL  two: SKILL.md name 불일치/);
});

test('post-install content mismatch fails the item', () => {
  const s = sandbox([skillRepo('one', 'one-skill')]);
  s.env.FAKE_SKILLS_CORRUPT = '1';
  const r = s.run('catalog.mjs', 'install', 'AGENTS=codex');
  assert.equal(r.code, 1, r.out);
  assert.match(r.out, /FAIL  one: 설치 결과가 고정 SHA 내용과 다릅니다/);
});

test('install honours CLAUDE_CONFIG_DIR and HERMES_HOME', () => {
  const s = sandbox([skillRepo('one', 'one-skill')]);
  Object.assign(s.env, { CLAUDE_CONFIG_DIR: tmp('fs-claude-'), HERMES_HOME: tmp('fs-hermes-') });
  const r = s.run('catalog.mjs', 'install');
  assert.equal(r.code, 0, r.out);
  for (const d of [s.env.CLAUDE_CONFIG_DIR, s.env.HERMES_HOME, join(s.home, '.agents')]) assert.ok(existsSync(join(d, 'skills', 'one-skill', 'SKILL.md')), d);
  assert.ok(!existsSync(join(s.home, '.claude')) && !existsSync(join(s.home, '.hermes')));
  assert.match(s.run('catalog.mjs', 'install').out, /이미 설치됨/);
});

function linkedSkill() {
  const root = tmp();
  const dir = join(root, 'skills', 's');
  mkdirSync(join(dir, 'ref'), { recursive: true });
  writeFileSync(join(dir, 'SKILL.md'), skillMd('s'));
  writeFileSync(join(dir, 'ref', 'a.md'), 'a');
  writeFileSync(join(root, 'LICENSE'), 'MIT');
  return { root, dir, e: entry({ skill: 's', path: 'skills/s' }) };
}

test('verifySkill rejects symlinks that are broken or leave the skill directory; inside links pass', () => {
  const ok = linkedSkill();
  symlinkSync('ref/a.md', join(ok.dir, 'alias.md'));
  symlinkSync('..', join(ok.dir, 'ref', 'loop'));
  assert.equal(verifySkill(ok.root, ok.e), ok.dir);
  for (const [name, to, want] of [['out.md', '/etc/hostname', /밖을 가리키는 symlink/], ['up', '../..', /밖을 가리키는 symlink/], ['gone.md', 'nope', /깨진 symlink/]]) {
    const t = linkedSkill();
    symlinkSync(to, join(t.dir, name));
    assert.throws(() => verifySkill(t.root, t.e), want, name);
  }
  const mdLink = linkedSkill(); // SKILL.md itself: rejected before its target is read
  mkdirSync(join(mdLink.root, 'skills', 'y'));
  symlinkSync('/etc/hostname', join(mdLink.root, 'skills', 'y', 'SKILL.md'));
  assert.throws(() => verifySkill(mdLink.root, { ...mdLink.e, path: 'skills/y' }), /밖을 가리키는 symlink/);
  const outside = linkedSkill();
  const elsewhere = tmp();
  writeFileSync(join(elsewhere, 'SKILL.md'), skillMd('s'));
  symlinkSync(elsewhere, join(outside.root, 'skills', 'x'));
  assert.throws(() => verifySkill(outside.root, { ...outside.e, path: 'skills/x' }), /checkout 밖/);
});

test('sameTree mirrors the CLI copy: follows inside links, skips cycles and CLI-excluded names, no crash on dangling links', () => {
  const src = linkedSkill();
  symlinkSync('ref/a.md', join(src.dir, 'alias.md'));
  symlinkSync('..', join(src.dir, 'ref', 'loop'));
  writeFileSync(join(src.dir, 'metadata.json'), '{}');
  mkdirSync(join(src.dir, '__pycache__'));
  writeFileSync(join(src.dir, '__pycache__', 'x.pyc'), 'x');
  const dst = tmp();
  mkdirSync(join(dst, 'ref'));
  writeFileSync(join(dst, 'SKILL.md'), skillMd('s'));
  writeFileSync(join(dst, 'ref', 'a.md'), 'a');
  writeFileSync(join(dst, 'alias.md'), 'a');
  assert.ok(sameTree(src.dir, dst));
  mkdirSync(join(dst, 'ref', '__pycache__')); // left behind by running the installed skill
  writeFileSync(join(dst, 'ref', '__pycache__', 'm.pyc'), 'x');
  assert.ok(sameTree(src.dir, dst));
  symlinkSync('/nonexistent', join(dst, 'dangling'));
  assert.equal(sameTree(src.dir, dst), false);
});

test('status reports presence per agent without network or CLI', () => {
  const s = sandbox([entry({ id: 'one', skill: 'one-skill' })]); // fork is unreachable on purpose
  const dirs = join(s.home, '.agents', 'skills', 'one-skill');
  mkdirSync(dirs, { recursive: true });
  writeFileSync(join(dirs, 'SKILL.md'), 'x');
  mkdirSync(join(s.home, '.claude', 'skills'), { recursive: true });
  symlinkSync('/nonexistent/skill', join(s.home, '.claude', 'skills', 'one-skill'));
  const r = s.run('catalog.mjs', 'status');
  assert.equal(r.code, 0, r.out);
  assert.match(r.out, /one +one-skill +깨짐 +O +O +-\n/);
  assert.equal(s.cliCalls().length, 0);
});

// --- uninstall ---

function installed(over = {}) {
  const s = sandbox([skillRepo('broker', 'trader-broker', over), skillRepo('other', 'other-skill')]);
  assert.equal(s.run('catalog.mjs', 'install').code, 0);
  return s;
}
const un = (s, ...args) => s.run('catalog.mjs', 'uninstall', ...args);
const removes = (s) => s.cliCalls().filter((c) => c.args[0] === 'remove');

test('uninstall removes the skill folder from every agent and keeps other skills', () => {
  const s = installed();
  const r = un(s, 'UNINSTALL_ID=broker');
  assert.equal(r.code, 0, r.out);
  for (const d of dirsFor(s.home, 'trader-broker')) assert.ok(!existsSync(d), d);
  for (const d of dirsFor(s.home, 'other-skill')) assert.ok(existsSync(join(d, 'SKILL.md')), d);
  const [call] = removes(s);
  assert.deepEqual(call.args, ['remove', 'trader-broker', '-g', '-a', 'claude-code', 'codex', 'opencode', 'hermes-agent', '-y']);
  assert.equal(call.cwd, s.home);
  assert.match(r.out, /OK    broker: 제거/);
});

test('uninstall keeps a modified copy unless FORCE=1', () => {
  const s = installed();
  const md = join(s.home, '.claude', 'skills', 'trader-broker', 'SKILL.md');
  writeFileSync(md, 'mine');
  const r = un(s, 'UNINSTALL_ID=broker');
  assert.equal(r.code, 1, r.out);
  assert.match(r.out, /FORCE=1/);
  assert.equal(readFileSync(md, 'utf8'), 'mine');
  for (const d of dirsFor(s.home, 'trader-broker')) assert.ok(existsSync(d), d);
  assert.equal(removes(s).length, 0);
  const f = un(s, 'UNINSTALL_ID=broker', 'FORCE=1');
  assert.equal(f.code, 0, f.out);
  for (const d of dirsFor(s.home, 'trader-broker')) assert.ok(!existsSync(d), d);
});

test('uninstall DRY_RUN=1 lists paths and changes nothing', () => {
  const s = installed();
  const r = un(s, 'UNINSTALL_ID=broker', 'DRY_RUN=1');
  assert.equal(r.code, 0, r.out);
  for (const d of dirsFor(s.home, 'trader-broker')) {
    assert.ok(r.out.includes(d), d);
    assert.ok(existsSync(d), d);
  }
  assert.equal(removes(s).length, 0);
});

test('uninstall codex alone also removes opencode (shared ~/.agents/skills) and says so', () => {
  const s = installed();
  const r = un(s, 'UNINSTALL_ID=broker', 'AGENTS=codex');
  assert.equal(r.code, 0, r.out);
  assert.match(r.out, /codex 와 opencode 는 ~\/\.agents\/skills 를 공유/);
  assert.ok(!existsSync(join(s.home, '.agents', 'skills', 'trader-broker')));
  assert.ok(existsSync(join(s.home, '.claude', 'skills', 'trader-broker')));
  // claude-code/hermes-agent copies remain, so the CLI (which drops the lock entry) is not run
  assert.match(r.out, /lock 항목은 유지/);
  assert.equal(removes(s).length, 0);
  const all = un(s, 'UNINSTALL_ID=broker', "AGENTS=claude-code hermes-agent");
  assert.equal(all.code, 0, all.out);
  assert.deepEqual(removes(s)[0].args.slice(4, -1), ['claude-code', 'hermes-agent']);
});

test('uninstall without codex/opencode never lets the CLI touch the shared copy', () => {
  const s = installed();
  assert.equal(un(s, 'UNINSTALL_ID=broker', 'AGENTS=').code, 2);
  const r = un(s, 'UNINSTALL_ID=broker', 'AGENTS=claude-code');
  assert.equal(r.code, 0, r.out);
  assert.ok(!existsSync(join(s.home, '.claude', 'skills', 'trader-broker')));
  assert.ok(existsSync(join(s.home, '.agents', 'skills', 'trader-broker')));
  assert.equal(removes(s).length, 0);
});

test('partial uninstall refuses a skills directory shared via symlink, even with FORCE', () => {
  const s = sandbox([skillRepo('one', 'one-skill')]);
  assert.equal(s.run('catalog.mjs', 'install', 'AGENTS=codex').code, 0);
  const shared = join(s.home, '.agents', 'skills');
  const claude = join(s.home, '.claude', 'skills');
  mkdirSync(join(s.home, '.claude'));
  symlinkSync(shared, claude, 'dir');

  for (const agent of ['claude-code', 'codex']) {
    const r = un(s, 'UNINSTALL_ID=one', `AGENTS=${agent}`, 'FORCE=1');
    assert.equal(r.code, 1, r.out);
    assert.ok(existsSync(join(shared, 'one-skill', 'SKILL.md')));
    assert.equal(readlinkSync(claude), shared);
  }
  assert.equal(removes(s).length, 0);
});

test('uninstall: pending id works, not installed exits 0, bad usage exits 2, CLI failure fails', () => {
  const s = sandbox([skillRepo('p', 'p-skill', { review: { status: 'pending', reviewed_at: null } }), skillRepo('one', 'one-skill')]);
  const none = un(s, 'UNINSTALL_ID=p');
  assert.equal(none.code, 0, none.out);
  assert.match(none.out, /설치되지 않음/);
  const p = join(s.home, '.claude', 'skills', 'p-skill');
  mkdirSync(p, { recursive: true });
  writeFileSync(join(p, 'SKILL.md'), 'x');
  assert.equal(un(s, 'UNINSTALL_ID=p', 'FORCE=1').code, 0);
  assert.ok(!existsSync(p));
  for (const args of [[], ['UNINSTALL_ID=one p'], ['UNINSTALL_ID=nope'], ['UNINSTALL_ID=one', 'AGENTS=cursor']]) assert.equal(un(s, ...args).code, 2, args.join(' '));
  assert.equal(s.run('catalog.mjs', 'install').code, 0);
  s.env.FAKE_SKILLS_REMOVE_FAIL = '1';
  const r = un(s, 'UNINSTALL_ID=one');
  assert.notEqual(r.code, 0, r.out);
  assert.match(r.out, /FAIL  one: skills CLI 실패/);
  assert.ok(existsSync(join(s.home, '.claude', 'skills', 'one-skill')));
});

test('make uninstall <ID>: the ID is an argument, never a make target', () => {
  const s = sandbox([skillRepo('list', 'list-skill'), skillRepo('test', 'test-skill'), skillRepo('x.sh', 'sh-skill')]);
  const make = (...a) => spawnSync('make', ['-s', '-C', ROOT, ...a], { env: s.env, encoding: 'utf8' });
  assert.equal(s.run('catalog.mjs', 'install').code, 0);
  assert.equal(make('uninstall', 'x.sh', 'DRY_RUN=1').status, 0);
  const md = join(s.home, '.claude', 'skills', 'sh-skill', 'SKILL.md');
  writeFileSync(md, 'mine');
  s.env.FORCE = '1'; // from the environment: must not force
  assert.equal(make('uninstall', 'x.sh').status, 2);
  assert.equal(readFileSync(md, 'utf8'), 'mine');
  delete s.env.FORCE;
  assert.equal(make('install', 'TARGET_DIR=/x').status, 2);
  for (const legacy of [{ SCOPE: 'project' }, { TARGET_DIR: '/x' }]) {
    for (const args of [['install'], ['install-one', 'SKILL=list']]) {
      const result = spawnSync('make', ['-s', '-C', ROOT, ...args], { env: { ...s.env, ...legacy }, encoding: 'utf8' });
      assert.equal(result.status, 2, result.stderr);
      assert.match(result.stderr, /프로젝트 범위 설치는 지원하지 않습니다/);
    }
  }
  const dry = make('uninstall', 'list', 'DRY_RUN=1');
  assert.equal(dry.status, 0, dry.stderr);
  assert.match(dry.stdout, /\[DRY_RUN\] == list: list-skill/);
  assert.doesNotMatch(dry.stdout, /REVIEW/); // "make list" header did not run
  const r = make('uninstall', 'test');
  assert.equal(r.status, 0, r.stdout + r.stderr);
  assert.ok(!existsSync(join(s.home, '.claude', 'skills', 'test-skill')));
  assert.ok(existsSync(join(s.home, '.claude', 'skills', 'list-skill')));
  for (const a of [['uninstall'], ['uninstall', 'list', 'test']]) assert.equal(make(...a).status, 2, a.join(' '));
});

test('uninstall without FORCE fails (keeps files) when the pinned SHA cannot be fetched', () => {
  const s = sandbox([entry({ id: 'gone', skill: 'gone-skill', fork: 'file:///nonexistent/repo.git' })]);
  const p = join(s.home, '.claude', 'skills', 'gone-skill');
  mkdirSync(p, { recursive: true });
  writeFileSync(join(p, 'SKILL.md'), skillMd('gone-skill'));
  const r = un(s, 'UNINSTALL_ID=gone');
  assert.equal(r.code, 1, r.out);
  assert.match(r.out, /수정 여부를 확인하지 못했습니다/);
  assert.ok(existsSync(p));
  assert.equal(un(s, 'UNINSTALL_ID=gone', 'FORCE=1').code, 0);
  assert.ok(!existsSync(p));
});

// --- bundle: skills that import a shared sibling directory (shared: ["krcommon"]) ---

const SHARED_FILES = { 'krcommon/__init__.py': '', 'krcommon/kis.py': 'x = 1\n', 'krcommon/sub/a.py': 'y = 2\n' };
// kr-a, kr-b (, kr-c ...) in one fork at one SHA, all needing krcommon.
function bundle(names = ['kr-a', 'kr-b'], over = {}, extra = {}) {
  const r = makeRepo({ LICENSE: 'MIT', ...SHARED_FILES, ...extra, ...Object.fromEntries(names.map((n) => [`${n}/SKILL.md`, skillMd(n)])) });
  return names.map((n) => entry({ id: n, skill: n, fork: r.url, sha: r.sha, path: n, shared: ['krcommon'], ...over }));
}
const krcommon = (s) => dirsFor(s.home, 'krcommon');

test('bundle: install, rerun, partial and full uninstall keep krcommon exactly as long as a skill needs it', () => {
  const s = sandbox([...bundle(), skillRepo('other', 'other-skill')]);
  const first = s.run('catalog.mjs', 'install');
  assert.equal(first.code, 0, first.out);
  for (const d of krcommon(s)) assert.equal(readFileSync(join(d, 'sub', 'a.py'), 'utf8'), 'y = 2\n');
  assert.deepEqual(readdirSync(join(s.home, '.claude', 'skills')).sort(), ['kr-a', 'kr-b', 'krcommon', 'other-skill']); // no temp dir left

  mkdirSync(join(krcommon(s)[0], '__pycache__')); // left behind by running a skill
  writeFileSync(join(krcommon(s)[0], '__pycache__', 'kis.pyc'), 'x');
  const calls = s.cliCalls().length;
  const again = s.run('catalog.mjs', 'install');
  assert.equal(again.code, 0, again.out);
  assert.equal(s.cliCalls().length, calls);
  assert.match(s.run('catalog.mjs', 'status').out, /krcommon +O +O +O +O\n/);

  const a = un(s, 'UNINSTALL_ID=kr-a');
  assert.equal(a.code, 0, a.out);
  for (const d of krcommon(s)) assert.ok(existsSync(join(d, 'kis.py')), d);
  const partial = un(s, 'UNINSTALL_ID=kr-b', 'AGENTS=claude-code');
  assert.equal(partial.code, 0, partial.out);
  assert.deepEqual(krcommon(s).map((d) => existsSync(d)), [false, true, true]);
  const b = un(s, 'UNINSTALL_ID=kr-b');
  assert.equal(b.code, 0, b.out);
  for (const d of [...krcommon(s), ...dirsFor(s.home, 'kr-b')]) assert.ok(!existsSync(d), d);
  assert.ok(existsSync(join(s.home, '.claude', 'skills', 'other-skill', 'SKILL.md')));
});

test('bundle: a different krcommon stops every skill of the bundle and is not overwritten; other entries still install', () => {
  const s = sandbox([...bundle(), skillRepo('other', 'other-skill')]);
  const mine = krcommon(s)[0];
  mkdirSync(mine, { recursive: true });
  writeFileSync(join(mine, 'kis.py'), 'mine');
  const r = s.run('catalog.mjs', 'install');
  assert.equal(r.code, 1, r.out);
  assert.match(r.out, /FAIL  kr-a: .*krcommon/);
  assert.match(r.out, /FAIL  번들 krcommon: 2\/2개 스킬 실패/);
  assert.match(r.out, /OK    other: 설치/);
  assert.deepEqual(readdirSync(mine), ['kis.py']);
  assert.equal(readFileSync(join(mine, 'kis.py'), 'utf8'), 'mine');
  for (const n of ['kr-a', 'kr-b']) for (const d of dirsFor(s.home, n)) assert.ok(!existsSync(d), d);
});

test('bundle: one failing skill marks the bundle FAIL; a rerun after the fix completes it', () => {
  const s = sandbox(bundle());
  const mine = join(s.home, '.claude', 'skills', 'kr-b');
  mkdirSync(mine, { recursive: true });
  writeFileSync(join(mine, 'SKILL.md'), 'mine');
  const r = s.run('catalog.mjs', 'install');
  assert.equal(r.code, 1, r.out);
  assert.match(r.out, /OK    kr-a: 설치/);
  assert.match(r.out, /FAIL  번들 krcommon: 1\/2개 스킬 실패/);
  rmSync(mine, { recursive: true });
  const again = s.run('catalog.mjs', 'install');
  assert.equal(again.code, 0, again.out);
  assert.doesNotMatch(again.out, /번들 krcommon:/);
});

test('bundle: install restores a missing krcommon next to an already installed skill', () => {
  const s = sandbox(bundle(['kr-a']));
  assert.equal(s.run('catalog.mjs', 'install').code, 0);
  rmSync(krcommon(s)[1], { recursive: true });
  const r = s.run('catalog.mjs', 'install');
  assert.equal(r.code, 0, r.out);
  assert.ok(existsSync(join(krcommon(s)[1], 'kis.py')));
});

test('bundle: uninstalling the last skill refuses an edited krcommon unless FORCE=1; DRY_RUN lists it', () => {
  const s = sandbox(bundle(['kr-a']));
  assert.equal(s.run('catalog.mjs', 'install').code, 0);
  const mine = join(krcommon(s)[0], 'kis.py');
  writeFileSync(mine, 'mine');
  const r = un(s, 'UNINSTALL_ID=kr-a');
  assert.equal(r.code, 1, r.out);
  assert.match(r.out, /krcommon/);
  assert.equal(readFileSync(mine, 'utf8'), 'mine');
  assert.ok(existsSync(join(s.home, '.claude', 'skills', 'kr-a')));
  const dry = un(s, 'UNINSTALL_ID=kr-a', 'DRY_RUN=1');
  assert.ok(dry.out.includes(krcommon(s)[0]), dry.out);
  assert.equal(un(s, 'UNINSTALL_ID=kr-a', 'FORCE=1').code, 0);
  for (const d of krcommon(s)) assert.ok(!existsSync(d), d);
});

test('bundle: a krcommon left behind after its skills were removed by hand can still be uninstalled', () => {
  const s = sandbox(bundle(['kr-a']));
  assert.equal(s.run('catalog.mjs', 'install').code, 0);
  for (const d of dirsFor(s.home, 'kr-a')) rmSync(d, { recursive: true });
  const calls = s.cliCalls().length;
  const r = un(s, 'UNINSTALL_ID=kr-a');
  assert.equal(r.code, 0, r.out);
  for (const d of krcommon(s)) assert.ok(!existsSync(d), d);
  assert.equal(s.cliCalls().length, calls); // nothing for the CLI to remove
});

test('bundle: with no skill installed, a different krcommon is never removed, not even with FORCE=1', () => {
  const s = sandbox(bundle(['kr-a']));
  const own = join(s.home, '.claude', 'skills', 'krcommon');
  mkdirSync(own, { recursive: true });
  writeFileSync(join(own, 'mine.txt'), 'x');
  const r = un(s, 'UNINSTALL_ID=kr-a', 'FORCE=1');
  assert.equal(r.code, 1, r.out);
  assert.match(r.out, /FORCE=1 로도 지우지 않으니/);
  assert.equal(readFileSync(join(own, 'mine.txt'), 'utf8'), 'x');
});

test('bundle: install-one says that sibling skills are not installed with it', () => {
  const s = sandbox([...bundle(), skillRepo('other', 'other-skill')]);
  assert.match(s.run('catalog.mjs', 'install-one', 'SKILL=kr-a').out, /참고: 번들 스킬입니다/);
  assert.doesNotMatch(s.run('catalog.mjs', 'install-one', 'SKILL=other').out, /번들 스킬/);
});

test('bundle: krcommon still reached through a symlink from another skills directory is not removed', () => {
  const s = sandbox(bundle());
  assert.equal(s.run('catalog.mjs', 'install').code, 0);
  assert.equal(un(s, 'UNINSTALL_ID=kr-b', 'AGENTS=codex').code, 0); // kr-b stays in .claude and .hermes
  const [claude, agents] = krcommon(s);
  rmSync(claude, { recursive: true });
  symlinkSync(agents, claude, 'dir');
  const r = un(s, 'UNINSTALL_ID=kr-a'); // last user in .agents, but kr-b in .claude reads the same directory
  assert.equal(r.code, 1, r.out);
  assert.ok(existsSync(join(agents, 'kis.py')));
});

test('bundle: dry-run lists the shared target and changes nothing', () => {
  const s = sandbox(bundle(['kr-a']));
  const r = s.run('catalog.mjs', 'install', 'DRY_RUN=1');
  assert.equal(r.code, 0, r.out);
  for (const d of krcommon(s)) assert.ok(r.out.includes(d), r.out);
  assert.ok(!existsSync(join(s.home, '.claude')));
});

test('bundle: check and install fail when shared is missing at the SHA or links outside itself', () => {
  for (const [entries, want] of [
    [bundle(['kr-a'], { shared: ['nope'] }), /shared 디렉터리 없음: nope/],
    [bundle(['kr-a'], {}, { 'krcommon/out.py': { link: '../LICENSE' } }), /밖을 가리키는 symlink/],
  ]) {
    const s = sandbox(entries);
    for (const cmd of ['check', 'install']) {
      const r = s.run('catalog.mjs', cmd);
      assert.equal(r.code, 1, r.out);
      assert.match(r.out, want);
    }
    assert.equal(s.cliCalls().length, 0);
  }
});
