// Opt-in end-to-end run: real pinned skills CLI + real forks, isolated HOME.
// E2E=1 npm test   (network; downloads skills@1.10.0 into the isolated HOME's npm cache)
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { existsSync, readFileSync } from 'node:fs';
import { spawnSync } from 'node:child_process';
import { dirname, join } from 'node:path';
import { checkoutAt, removeDir, sameTree, skillName, tempDir } from '../scripts/lib.mjs';
import { ROOT, sandbox, tmp } from './helpers.mjs';

const skip = process.env.E2E !== '1' && 'set E2E=1 to run (network, real skills CLI)';
const manifest = JSON.parse(readFileSync(join(ROOT, 'skills.json'), 'utf8')).skills;

function realSandbox() {
  const s = sandbox();
  s.env.FINANCIAL_SKILLS_MANIFEST = join(ROOT, 'skills.json');
  delete s.env.FINANCIAL_SKILLS_CLI;
  delete s.env.FINANCIAL_SKILLS_GH;
  return s;
}

function assertInstalled(base, e) {
  const ref = tempDir();
  try {
    checkoutAt(e.fork, e.sha, ref);
    for (const d of ['.claude', '.agents', '.hermes']) {
      const dir = join(base, d, 'skills', e.skill);
      assert.equal(skillName(join(dir, 'SKILL.md')), e.skill, dir);
      assert.ok(sameTree(join(ref, e.path), dir), `${dir} differs from ${e.fork}@${e.sha}`);
      for (const n of e.shared ?? []) assert.ok(sameTree(join(ref, dirname(e.path), n), join(dirname(dir), n)), `${n} next to ${dir} differs`);
    }
  } finally {
    removeDir(ref);
  }
}

const approved = manifest.filter((e) => e.review.status === 'approved');
const lockPath = (s) => join(s.home, '.agents', '.skill-lock.json');

test('user install of all approved skills to four agents, then idempotent rerun', { skip, timeout: 1_200_000 }, () => {
  const s = realSandbox();
  const r = s.run('catalog.mjs', 'install');
  assert.equal(r.code, 0, r.out);
  for (const e of approved) assertInstalled(s.home, e);
  const lock = JSON.parse(readFileSync(lockPath(s), 'utf8'));
  for (const e of approved) assert.ok(lock.skills[e.skill], e.skill);
  const again = s.run('catalog.mjs', 'install');
  assert.equal(again.code, 0, again.out);
  assert.equal(again.out.match(/이미 설치됨 \(같은 SHA 내용\)/g).length, approved.length * 4);
});

test('partial uninstall preserves other copies and the lock entry until final removal', { skip, timeout: 600_000 }, () => {
  const s = realSandbox();
  const e = manifest.find((x) => x.id === 'trader-broker');
  const r = s.run('catalog.mjs', 'install-one', 'SKILL=trader-broker');
  assert.equal(r.code, 0, r.out);
  assertInstalled(s.home, e);
  assert.ok(JSON.parse(readFileSync(lockPath(s), 'utf8')).skills[e.skill]);
  const partial = s.run('catalog.mjs', 'uninstall', 'UNINSTALL_ID=trader-broker', 'AGENTS=codex');
  assert.equal(partial.code, 0, partial.out);
  assert.ok(!existsSync(join(s.home, '.agents', 'skills', e.skill)));
  for (const d of ['.claude', '.hermes']) assert.ok(existsSync(join(s.home, d, 'skills', e.skill)), d);
  assert.ok(JSON.parse(readFileSync(lockPath(s), 'utf8')).skills[e.skill]);

  const u = s.run('catalog.mjs', 'uninstall', 'UNINSTALL_ID=trader-broker', 'AGENTS=claude-code hermes-agent');
  assert.equal(u.code, 0, u.out);
  for (const d of ['.claude', '.agents', '.hermes']) assert.ok(!existsSync(join(s.home, d, 'skills', e.skill)), d);
  assert.ok(!JSON.parse(readFileSync(lockPath(s), 'utf8')).skills[e.skill]);
});

// The only place that runs upstream code: approved SHA, isolated HOME, no inherited environment (no keys).
test('trader-kr bundle: the keyless krcommon demo runs from the installed location; full uninstall removes krcommon', { skip, timeout: 1_200_000 }, () => {
  const s = realSandbox();
  const kr = manifest.filter((e) => e.shared?.includes('krcommon'));
  assert.ok(kr.length && kr.every((e) => e.review.status === 'approved' && e.review.sha === e.sha));
  for (const e of kr) {
    const r = s.run('catalog.mjs', 'install-one', `SKILL=${e.id}`, 'AGENTS=codex');
    assert.equal(r.code, 0, r.out);
  }
  const skills = join(s.home, '.agents', 'skills');
  const work = tmp('fs-demo-');
  const demo = spawnSync('python3', [join(skills, 'krcommon', 'demo.py'), '--dir', join(work, 'demo'), '--replays', '500'], { cwd: work, env: { PATH: process.env.PATH, HOME: work }, encoding: 'utf8' });
  assert.equal(demo.status, 0, demo.stdout + demo.stderr);
  assert.ok(existsSync(join(work, 'demo', 'trader-kr', 'report.html')));
  for (const [i, e] of kr.entries()) {
    const r = s.run('catalog.mjs', 'uninstall', `UNINSTALL_ID=${e.id}`, 'AGENTS=codex');
    assert.equal(r.code, 0, r.out);
    assert.equal(existsSync(join(skills, 'krcommon')), i < kr.length - 1, e.id);
  }
});
