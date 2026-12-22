import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { validateManifest } from '../scripts/lib.mjs';
import { ROOT, entry, sandbox } from './helpers.mjs';

const TRADER = ['alerts', 'analyst', 'broker', 'budget', 'entry', 'exit', 'news', 'pelosi', 'risk', 'scanner', 'timemachine'].map((n) => `trader-${n}`);

test('repository skills.json is valid; the 11 trader-* skills are pinned to one reviewed commit', () => {
  const data = JSON.parse(readFileSync(join(ROOT, 'skills.json'), 'utf8'));
  delete process.env.FINANCIAL_SKILLS_ALLOW_FILE_URL; // the real manifest must pass without the test-only file:// allowance
  try {
    assert.deepEqual(validateManifest(data), []);
  } finally {
    process.env.FINANCIAL_SKILLS_ALLOW_FILE_URL = '1';
  }
  const pack = data.skills.filter((e) => e.upstream === 'https://github.com/Jakeschincariol/day-trader-skill');
  assert.deepEqual(pack.map((e) => e.skill).sort(), TRADER);
  assert.equal(new Set(pack.map((e) => e.sha)).size, 1); // the skills hand files to each other: never mix versions
  for (const e of pack) {
    assert.equal(e.id, e.skill);
    assert.equal(e.license, 'MIT', e.id);
    assert.equal(e.review.status, 'approved', e.id);
  }
});

const TRADER_KR = ['alerts', 'broker', 'budget', 'earnings', 'entry', 'exit', 'insider', 'invest', 'journal', 'lab', 'masters', 'news', 'notes', 'risk', 'scanner', 'timemachine', 'today'].map((n) => `trader-kr-${n}`);

test('repository skills.json: the 17 trader-kr-* skills share krcommon at one reviewed commit', () => {
  const pack = JSON.parse(readFileSync(join(ROOT, 'skills.json'), 'utf8')).skills.filter((e) => e.upstream === 'https://github.com/sinkytiger/day-trader-skill-kr');
  assert.deepEqual(pack.map((e) => e.skill).sort(), TRADER_KR);
  assert.equal(new Set(pack.map((e) => e.sha)).size, 1);
  for (const e of pack) {
    assert.equal(e.id, e.skill);
    assert.deepEqual(e.shared, ['krcommon'], e.id);
    assert.equal(e.review.status, 'approved', e.id);
  }
});

test('file:// URLs need FINANCIAL_SKILLS_ALLOW_FILE_URL=1', () => {
  delete process.env.FINANCIAL_SKILLS_ALLOW_FILE_URL;
  try {
    assert.match(validateManifest({ skills: [entry()] }).join(), /fork URL 은 https:\/\/ 여야 합니다: file:/);
  } finally {
    process.env.FINANCIAL_SKILLS_ALLOW_FILE_URL = '1';
  }
  assert.deepEqual(validateManifest({ skills: [entry()] }), []);
});

test('duplicate id is rejected', () => {
  const errs = validateManifest({ skills: [entry(), entry({ skill: 'other' })] });
  assert.match(errs.join(), /id 중복: "one"/);
});

test('duplicate skill name is rejected', () => {
  const errs = validateManifest({ skills: [entry(), entry({ id: 'two' })] });
  assert.match(errs.join(), /skill 중복: "one-skill"/);
});

test('bad sha, missing fields, bad review/compat are rejected', () => {
  const e = entry({ sha: 'abc123', review: { status: 'maybe' } });
  delete e.license;
  delete e.compat.codex;
  const errs = validateManifest({ skills: [e] }).join('\n');
  assert.match(errs, /sha 는 40자리/);
  assert.match(errs, /필수 필드 누락: license/);
  assert.match(errs, /review.status/);
  assert.match(errs, /compat.codex.status/);
  assert.deepEqual(validateManifest({}), ['manifest: "skills" 배열이 없습니다']);
});

test('approved entry needs reviewed_at; path must stay inside the repo', () => {
  const errs = validateManifest({ skills: [entry({ path: '../x', review: { status: 'approved' } })] }).join();
  assert.match(errs, /reviewed_at/);
  assert.match(errs, /상대 경로/);
});

test('approval is bound to the reviewed commit: changing sha alone is rejected', () => {
  const e = entry();
  assert.match(validateManifest({ skills: [{ ...e, sha: 'b'.repeat(40) }] }).join(), /review.sha/);
  assert.match(validateManifest({ skills: [{ ...e, review: { ...e.review, sha: undefined } }] }).join(), /review.sha/);
});

test('shared: names are checked, never collide with a skill, and always come from one fork, SHA and directory', () => {
  const kr = (id, over = {}) => entry({ id, skill: id, path: id, shared: ['krcommon'], ...over });
  assert.deepEqual(validateManifest({ skills: [kr('a'), kr('b')] }), []);
  const errs = (...skills) => validateManifest({ skills }).join('\n');
  for (const shared of ['krcommon', [], ['../x'], ['x/y'], ['krcommon', 'krcommon']]) assert.match(errs(kr('a', { shared })), /shared 는/, JSON.stringify(shared));
  for (const path of ['.', './']) assert.match(errs(kr('a', { path })), /하위 디렉터리/, path);
  assert.match(errs(kr('a'), entry({ id: 'k', skill: 'krcommon' })), /shared "krcommon" 이 skill 이름과 겹칩니다/);
  for (const over of [{ sha: 'b'.repeat(40) }, { fork: 'file:///other' }, { path: 'sub/b' }]) assert.match(errs(kr('a'), kr('b', over)), /shared "krcommon" 의 fork·sha·위치가/);
});

test('invalid manifest stops list/install/check before anything runs', () => {
  const s = sandbox([entry(), entry()]);
  for (const cmd of [['list'], ['install'], ['check', '--offline']]) {
    const r = s.run('catalog.mjs', ...cmd);
    assert.equal(r.code, 1, r.out);
    assert.match(r.out, /매니페스트 검증 실패/);
  }
  assert.equal(s.cliCalls().length, 0);
});

test('check --offline and list on the repository manifest', () => {
  const s = sandbox();
  s.env.FINANCIAL_SKILLS_MANIFEST = join(ROOT, 'skills.json');
  const c = s.run('catalog.mjs', 'check', '--offline');
  assert.equal(c.code, 0, c.out);
  assert.match(c.out, /\d+개 항목/);
  const l = s.run('catalog.mjs', 'list');
  assert.match(l.out, /trader-broker\s+trader-broker\s+approved/);
});
