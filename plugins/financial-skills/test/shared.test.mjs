// shared directory rules: path normalisation, escape, collision, owner and overlap checks (issue #44).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { existsSync, mkdirSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { validateManifest } from '../scripts/lib.mjs';
import { entry, makeRepo, sandbox, skillMd } from './helpers.mjs';

const kr = (id, over = {}) => entry({ id, skill: id, path: id, shared: ['krcommon'], ...over });
const errs = (...skills) => validateManifest({ skills }).join('\n');

test('shared and path spellings of one directory are equal: trailing slash and ./ are ignored', () => {
  for (const shared of ['krcommon/', './krcommon', './/krcommon//']) assert.equal(errs(kr('a'), kr('b', { shared: [shared] })), '', shared);
  for (const path of ['b/', './b', 'x/../b']) assert.equal(errs(kr('a'), kr('b', { path })), '', path);
  assert.match(errs(kr('a', { shared: ['krcommon', 'krcommon/'] })), /중복 없는/);
});

test('shared outside the skill\'s parent directory is rejected', () => {
  for (const n of ['..', '../krcommon', 'x/../../krcommon', '/krcommon', '.', './', '', 'x/krcommon', '..\\krcommon', 1, null]) {
    assert.match(errs(kr('a', { shared: [n] })), /shared 는/, JSON.stringify(n));
  }
});

test('path that leaves the repository is rejected, whatever the platform separator', () => {
  for (const path of ['..', '../a', 'x/../../a', '/a', 'x\\..\\..\\a']) assert.match(errs(entry({ path })), /저장소 내부 상대 경로/, path);
  assert.equal(errs(entry({ path: '..a' })), '');
});

test('shared name equal to any skill name is rejected, in either order', () => {
  const other = entry({ id: 'k', skill: 'krcommon', fork: 'file:///other' });
  for (const list of [[kr('a'), other], [other, kr('a')]]) assert.match(errs(...list), /skill 이름과 겹칩니다/);
  assert.match(errs(kr('a', { shared: ['krcommon/'] }), other), /skill 이름과 겹칩니다/);
});

test('one shared name has one owner across the whole manifest: fork, SHA and directory', () => {
  for (const over of [{ fork: 'file:///other' }, { sha: 'b'.repeat(40) }, { path: 'sub/c' }]) {
    assert.match(errs(kr('a'), kr('b'), kr('c', { shared: ['krcommon/'], ...over })), /skills\[2\].*shared "krcommon" 의 fork·sha·위치가 skills\[0\]/, JSON.stringify(over));
  }
});

test('a skill path that is, contains or lies inside a shared directory is rejected', () => {
  assert.match(errs(kr('a', { path: 'krcommon/' })), /경로 krcommon 가 skill 경로 krcommon 와 겹칩니다/);
  const nested = kr('a', { path: 'skills/a' });
  for (const path of ['skills/krcommon', 'skills/krcommon/b', './skills//krcommon/b/', 'skills', '.']) {
    for (const list of [[nested, entry({ path })], [entry({ path }), nested]]) assert.match(errs(...list), /shared "krcommon" 의 경로 skills\/krcommon 가/, path);
  }
  assert.equal(errs(nested, entry({ path: 'skills/krcommon-extra' })), ''); // a common prefix is not an overlap
  assert.equal(errs(nested, entry({ path: 'skills/krcommon/b', fork: 'file:///other' })), ''); // another repository
});

test('shared: ["krcommon/"] with a symlink cycle installs, reinstalls over __pycache__ and leaves with the last skill', { timeout: 60_000 }, () => {
  const r = makeRepo({ 'kr-a/SKILL.md': skillMd('kr-a'), 'kr-b/SKILL.md': skillMd('kr-b'), 'krcommon/kis.py': 'x = 1\n', 'krcommon/loop': { link: '.' }, LICENSE: 'MIT' });
  const pin = { fork: r.url, sha: r.sha };
  const s = sandbox([kr('kr-a', { ...pin, path: 'kr-a/', shared: ['krcommon/'] }), kr('kr-b', pin)]);
  const dirs = ['.claude', '.agents', '.hermes'].map((d) => join(s.home, d, 'skills', 'krcommon'));
  const ok = (...args) => { const x = s.run('catalog.mjs', ...args); assert.equal(x.code, 0, x.out); return x; };
  ok('check');
  ok('install');
  for (const d of dirs) {
    assert.ok(existsSync(join(d, 'kis.py')), d);
    mkdirSync(join(d, '__pycache__')); // left behind by running a skill
    writeFileSync(join(d, '__pycache__', 'kis.pyc'), 'x');
  }
  assert.match(ok('install').out, /이미 설치됨/);
  ok('uninstall', 'UNINSTALL_ID=kr-a');
  for (const d of dirs) assert.ok(existsSync(d), d); // kr-b still uses it, spelled without the slash
  ok('uninstall', 'UNINSTALL_ID=kr-b');
  for (const d of dirs) assert.ok(!existsSync(d), d);
});
