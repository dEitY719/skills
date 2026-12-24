// Shared helpers: manifest, argument parsing, external commands, git checkout at a pinned SHA.
import { spawnSync } from 'node:child_process';
import { copyFileSync, existsSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, realpathSync, renameSync, rmSync, statSync, writeFileSync } from 'node:fs';
import { tmpdir, homedir } from 'node:os';
import { basename, dirname, join, posix, sep } from 'node:path';
import { fileURLToPath } from 'node:url';

export const AGENTS = ['claude-code', 'codex', 'opencode', 'hermes-agent'];
export const CLI_PIN = 'skills@1.10.0';
export const ROOT = dirname(dirname(fileURLToPath(import.meta.url)));
export const SHA_RE = /^[0-9a-f]{40}$/;
export const NAME_RE = /^[a-z0-9][a-z0-9._-]*$/;
const COMPAT = ['unverified', 'ok', 'fail'];

export const manifestPath = () => process.env.FINANCIAL_SKILLS_MANIFEST || join(ROOT, 'skills.json');

// KEY=VALUE arguments (what the Makefile passes); empty values count as unset.
export function parseArgs(argv) {
  const out = {};
  for (const a of argv) {
    const i = a.indexOf('=');
    if (i > 0 && a.slice(i + 1) !== '') out[a.slice(0, i)] = a.slice(i + 1);
    else if (i < 0) (out._ ??= []).push(a);
  }
  return out;
}

// External commands are injectable for tests: FINANCIAL_SKILLS_GIT / _GH / _CLI.
// shortcut: split on whitespace, so the override command path must not contain spaces.
export function command(name) {
  const defaults = { GIT: 'git', GH: 'gh', CLI: `npx -y ${CLI_PIN}` };
  return (process.env[`FINANCIAL_SKILLS_${name}`] || defaults[name]).trim().split(/\s+/);
}

export function run(cmd, args, opts = {}) {
  const [bin, ...pre] = cmd;
  const r = spawnSync(bin, [...pre, ...args], { encoding: 'utf8', maxBuffer: 64 << 20, ...opts });
  return { code: r.error ? 127 : r.status, stdout: r.stdout ?? '', stderr: r.error ? String(r.error.message) : (r.stderr ?? '') };
}

export function loadManifest(file = manifestPath()) {
  return JSON.parse(readFileSync(file, 'utf8'));
}

// Manifest paths are POSIX on every platform; "x/", "./x" and "x" are the same directory.
const repoPath = (p) => posix.normalize(p).replace(/(.)\/+$/, '$1');
const escapes = (p) => p.includes('\\') || posix.isAbsolute(p) || /^\.\.(\/|$)/.test(repoPath(p));
const holds = (dir, p) => dir === '.' || p === dir || p.startsWith(`${dir}/`);

// Names of the shared directories an entry uses (they sit next to the skill, see sharedSource).
export const sharedNames = (e) => (e.shared ?? []).map(repoPath);

export function validateManifest(data) {
  const errors = [];
  if (!data || !Array.isArray(data.skills)) return ['manifest: "skills" 배열이 없습니다'];
  const seenId = new Map();
  const seenSkill = new Map();
  const sharedFrom = new Map(); // shared name -> [fork@sha, path, first entry]
  const skillDirs = []; // [fork@sha, path, entry]
  data.skills.forEach((e, i) => {
    const at = `skills[${i}]${e?.id ? ` (${e.id})` : ''}`;
    const bad = (msg) => errors.push(`${at}: ${msg}`);
    if (!e || typeof e !== 'object') return bad('객체가 아닙니다');
    for (const k of ['id', 'skill', 'upstream', 'fork', 'branch', 'sha', 'path', 'license']) {
      if (typeof e[k] !== 'string' || !e[k].trim()) bad(`필수 필드 누락: ${k}`);
    }
    if (e.id && !NAME_RE.test(e.id)) bad(`id 형식 오류: ${e.id}`);
    if (e.skill && !NAME_RE.test(e.skill)) bad(`skill 형식 오류: ${e.skill}`);
    if (e.sha && !SHA_RE.test(e.sha)) bad(`sha 는 40자리 소문자 hex 여야 합니다: ${e.sha}`);
    // file:// only for test fixtures (FINANCIAL_SKILLS_ALLOW_FILE_URL=1)
    const urlRe = process.env.FINANCIAL_SKILLS_ALLOW_FILE_URL === '1' ? /^(https|file):\/\// : /^https:\/\//;
    for (const k of ['upstream', 'fork']) if (e[k] && !urlRe.test(e[k])) bad(`${k} URL 은 https:// 여야 합니다: ${e[k]}`);
    if (typeof e.path === 'string' && escapes(e.path)) bad(`path 는 저장소 내부 상대 경로여야 합니다: ${e.path}`);
    const source = `${e.fork}@${e.sha}`;
    if (typeof e.path === 'string') skillDirs.push([source, repoPath(e.path), at]);
    if (!['approved', 'pending'].includes(e.review?.status)) bad('review.status 는 approved|pending 이어야 합니다');
    if (e.review?.status === 'approved' && !e.review.reviewed_at) bad('approved 항목은 review.reviewed_at 이 필요합니다');
    if (e.review?.status === 'approved' && e.review.sha !== e.sha) bad('approved 항목은 review.sha(검토한 commit) 가 sha 와 같아야 합니다');
    for (const a of AGENTS) if (!COMPAT.includes(e.compat?.[a]?.status)) bad(`compat.${a}.status 는 ${COMPAT.join('|')} 이어야 합니다`);
    if (typeof e.comparison?.status !== 'string') bad('comparison.status 가 필요합니다');
    if (e.shared !== undefined) {
      const names = Array.isArray(e.shared) && e.shared.every((n) => typeof n === 'string') ? sharedNames(e) : [];
      if (!names.length || new Set(names).size !== names.length || !names.every((n) => NAME_RE.test(n))) {
        bad('shared 는 중복 없는 디렉터리 이름의 배열이어야 합니다 (필요 없으면 생략)');
      } else if (typeof e.path === 'string') {
        if (repoPath(e.path) === '.') bad('shared 를 쓰는 항목의 path 는 저장소의 하위 디렉터리여야 합니다');
        // One installed copy per name: every entry using it must mean the same directory.
        for (const n of names) {
          const dir = posix.join(posix.dirname(repoPath(e.path)), n);
          const first = sharedFrom.get(n);
          if (!first) sharedFrom.set(n, [source, dir, at]);
          else if (first[0] !== source || first[1] !== dir) bad(`shared "${n}" 의 fork·sha·위치가 ${first[2]} 와 다릅니다`);
        }
      }
    }
    for (const [key, seen] of [['id', seenId], ['skill', seenSkill]]) {
      if (!e[key]) continue;
      if (seen.has(e[key])) bad(`${key} 중복: "${e[key]}" (${seen.get(e[key])} 와 충돌)`);
      else seen.set(e[key], at);
    }
  });
  for (const [n, [source, dir, at]] of sharedFrom) {
    if (seenSkill.has(n)) errors.push(`${at}: shared "${n}" 이 skill 이름과 겹칩니다 (${seenSkill.get(n)})`);
    // A skill inside a shared directory (or the reverse) would be copied and removed along with it.
    for (const [s, path, other] of skillDirs) {
      if (s === source && (holds(dir, path) || holds(path, dir))) errors.push(`${at}: shared "${n}" 의 경로 ${dir} 가 skill 경로 ${path} 와 겹칩니다 (${other})`);
    }
  }
  return errors;
}

// Validate then write via temp file + rename so a failed write never leaves a half manifest.
export function writeManifestAtomic(file, data) {
  const errors = validateManifest(data);
  if (errors.length) throw new Error(`새 매니페스트 검증 실패:\n  ${errors.join('\n  ')}`);
  const tmp = `${file}.tmp-${process.pid}`;
  writeFileSync(tmp, JSON.stringify(data, null, 2) + '\n');
  renameSync(tmp, file);
}

export const tempDir = () => mkdtempSync(join(tmpdir(), 'financial-skills-'));
export const removeDir = (d) => rmSync(d, { recursive: true, force: true });

// Fetch exactly one commit into dir (hooks disabled, nothing executed) and verify HEAD == sha.
export function checkoutAt(url, sha, dir) {
  const git = command('GIT');
  const hooksOff = ['-C', dir, '-c', 'core.hooksPath=/dev/null'];
  const steps = [
    ['git init', ['init', '-q', dir]],
    [`git fetch ${url} ${sha}`, [...hooksOff, 'fetch', '-q', '--depth', '1', url, sha]],
    ['git checkout', [...hooksOff, 'checkout', '-q', '--detach', 'FETCH_HEAD']],
  ];
  for (const [label, args] of steps) {
    // No terminal prompt: a missing/private repo must fail the item, not hang on a username question.
    const r = run(git, args, { env: { ...process.env, GIT_TERMINAL_PROMPT: '0' } });
    if (r.code !== 0) throw new Error(`${label} 실패: ${(r.stderr || r.stdout).trim()}`);
  }
  const head = run(git, ['-C', dir, 'rev-parse', 'HEAD']).stdout.trim();
  if (head !== sha) throw new Error(`checkout SHA 불일치: 기대 ${sha}, 실제 ${head}`);
}

export function skillName(skillMd) {
  const fm = readFileSync(skillMd, 'utf8').match(/^---\r?\n([\s\S]*?)\r?\n---/);
  return fm?.[1].match(/^name:[ \t]*["']?([^"'\r\n]+?)["']?[ \t\r]*$/m)?.[1] ?? null;
}

export function findLicense(...dirs) {
  for (const d of dirs) {
    const f = existsSync(d) && readdirSync(d).find((n) => /^(LICEN[CS]E|COPYING)(\.|$)/i.test(n));
    if (f) return join(d, f);
  }
  return null;
}

const within = (root, p) => p === root || p.startsWith(root + sep);

// skills@1.10.0 skips broken links and links leaving the skill dir; reject them so the
// installed copy can match the pinned tree (and nothing outside the checkout is read).
function checkLinks(checkout, dir) {
  const root = realpathSync(dir);
  if (!within(realpathSync(checkout), root)) throw new Error(`path 가 checkout 밖을 가리킵니다 (symlink): ${dir}`);
  const walk = (d) => {
    for (const n of readdirSync(d, { withFileTypes: true })) {
      const p = join(d, n.name);
      if (n.isSymbolicLink()) {
        let real;
        try { real = realpathSync(p); } catch { throw new Error(`깨진 symlink: ${p.slice(dir.length + 1)}`); }
        if (!within(root, real)) throw new Error(`스킬 디렉터리 밖을 가리키는 symlink: ${p.slice(dir.length + 1)}`);
      } else if (n.isDirectory() && !excluded(n.name, true)) walk(p);
    }
  };
  walk(dir);
}

// Checks that checkout/<path>/SKILL.md exists, its name matches, and a LICENSE file exists.
export function verifySkill(checkout, entry) {
  const dir = join(checkout, repoPath(entry.path)); // a trailing slash would break the relative names in files()
  const md = join(dir, 'SKILL.md');
  if (!existsSync(md)) throw new Error(`SKILL.md 없음: ${entry.path}/SKILL.md`);
  checkLinks(checkout, dir); // before any file content is read
  const name = skillName(md);
  if (name !== entry.skill) throw new Error(`SKILL.md name 불일치: 기대 "${entry.skill}", 실제 "${name}"`);
  if (!findLicense(checkout, dir)) throw new Error('LICENSE 파일 없음');
  for (const n of sharedNames(entry)) {
    const s = sharedSource(dir, n);
    if (!statSync(s, { throwIfNoEntry: false })?.isDirectory()) throw new Error(`shared 디렉터리 없음: ${n}`);
    checkLinks(checkout, s);
  }
  return dir;
}

// shared directories sit next to the skill, in the checkout and when installed (skills import ../<name>).
export const sharedSource = (skillDir, name) => join(dirname(skillDir), name);

// Where skills@1.10.0 -g puts a skill for each agent (verified; see docs/compatibility.md).
export function agentSkillsDir(agent) {
  const home = homedir();
  if (agent === 'claude-code') return join(process.env.CLAUDE_CONFIG_DIR?.trim() || join(home, '.claude'), 'skills');
  if (agent === 'hermes-agent') return join(process.env.HERMES_HOME?.trim() || join(home, '.hermes'), 'skills');
  return join(home, '.agents', 'skills');
}

// What skills@1.10.0 never copies (isExcluded in dist/_chunks/list-state.mjs).
const excluded = (name, isDir) => name === 'metadata.json' || (isDir && ['.git', '__pycache__', '__pypackages__'].includes(name));

// Relative file paths; symlinks are followed like the CLI does (it copies with dereference),
// a symlink cycle is skipped, and a broken link becomes an entry that never compares equal.
function files(dir, skip, base = dir, out = [], seen = new Set()) {
  const real = realpathSync(dir);
  if (seen.has(real)) return out;
  seen = new Set(seen).add(real);
  for (const n of readdirSync(dir, { withFileTypes: true })) {
    const p = join(dir, n.name);
    const st = n.isSymbolicLink() ? statSync(p, { throwIfNoEntry: false }) : n;
    if (!st) { out.push(`${p.slice(base.length + 1)}\0broken`); continue; }
    // Running a skill's Python leaves __pycache__ in the installed copy: not a user edit.
    if (n.name === '__pycache__' && st.isDirectory()) continue;
    if (skip && excluded(n.name, st.isDirectory())) continue;
    if (st.isDirectory()) files(p, skip, base, out, seen);
    else out.push(p.slice(base.length + 1));
  }
  return out;
}

// Copies what sameTree compares. Built next to the target and renamed, so an interrupted copy never
// looks like a conflicting install.
export function copyTree(src, target) {
  const tmp = join(dirname(target), `.${basename(target)}.tmp-${process.pid}`);
  try {
    for (const f of files(src, true)) {
      mkdirSync(dirname(join(tmp, f)), { recursive: true });
      copyFileSync(join(src, f), join(tmp, f));
    }
    renameSync(tmp, target);
  } finally {
    removeDir(tmp);
  }
}

// a = pinned source (CLI exclusions applied), b = installed copy.
export function sameTree(a, b) {
  const fa = files(a, true).sort();
  const fb = files(b, false).sort();
  return fa.length === fb.length && fa.every((f, i) => f === fb[i] && !f.includes('\0') && readFileSync(join(a, f)).equals(readFileSync(join(b, f))));
}
