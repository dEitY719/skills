#!/usr/bin/env bash
# skills/scaffold-repo/lib/test_scaffold_repo.sh — one runnable smoke test for
# scaffold_repo.sh. Not a framework: asserts, plain bash. Run directly:
#   bash skills/scaffold-repo/lib/test_scaffold_repo.sh

set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$HERE/scaffold_repo.sh"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

fail() { echo "FAIL: $1" >&2; exit 1; }

# A fake monorepo, and a HOME without the default checkouts so the fallback
# can never reach a real one.
MONO="$TMP/mono"
mkdir -p "$MONO/.github/plugins" "$MONO/scripts" "$TMP/home" "$TMP/plain"
touch "$MONO/scripts/release.sh"
git init -q "$MONO"
export HOME="$TMP/home"
COMMON=(--owner acme --host github.com --description x --plugin-description y --skill a)

# --- happy path (explicit --monorepo) ----------------------------------
OUT="$(cd "$TMP/plain" && "$SCRIPT" \
  --name demo-skills --plugin demo --monorepo "$MONO" \
  --owner acme --host github.com \
  --description "Demo marketplace" --plugin-description "Demo plugin" \
  --skill zeta --skill alpha)"
REPO="$MONO/plugins/demo-skills"
[ "$OUT" = "$REPO" ] || fail "stdout should print the plugin path"

for f in \
  .claude-plugin/marketplace.json .claude-plugin/plugin.json \
  .codex-plugin/plugin.json .kimi-plugin/plugin.json \
  .hermes-plugin/plugin.yaml .hermes-plugin/__init__.py \
  .opencode/plugins/demo.js .agents/plugins/marketplace.json \
  gemini-extension.json package.json LICENSE .gitignore
do
  [ -f "$REPO/$f" ] || fail "missing $f"
done
for d in skills docs/skill-guides docs/skill-output; do
  [ -d "$REPO/$d" ] || fail "missing dir $d"
done
[ ! -e "$REPO/.github" ] || fail "plugin must not carry .github/ (CI is the monorepo's)"
[ ! -e "$REPO/.git" ] || fail "plugin must not be a git repo"
[ "$(jq -r '."plugin-name"' "$MONO/.github/plugins/demo-skills.json")" = demo ] \
  || fail "monorepo CI config should name the plugin"

# JSON must parse
for j in .claude-plugin/marketplace.json .claude-plugin/plugin.json \
         .codex-plugin/plugin.json .kimi-plugin/plugin.json \
         .agents/plugins/marketplace.json gemini-extension.json package.json
do
  python3 -c "import json,sys; json.load(open(sys.argv[1]))" "$REPO/$j" \
    || fail "invalid JSON: $j"
done

# version/license agreement across all seven version-bearing manifests
python3 - "$REPO" <<'PY'
import json, sys, re, pathlib
repo = pathlib.Path(sys.argv[1])
versions = set()
for rel in [
    ".claude-plugin/plugin.json", ".claude-plugin/marketplace.json",
    ".codex-plugin/plugin.json", ".kimi-plugin/plugin.json",
    "gemini-extension.json", "package.json",
]:
    data = json.loads((repo / rel).read_text())
    v = data["plugins"][0]["version"] if rel.endswith("marketplace.json") else data["version"]
    versions.add(v)
m = re.search(r"^version:\s*(\S+)", (repo / ".hermes-plugin/plugin.yaml").read_text(), re.M)
versions.add(m.group(1))
assert versions == {"0.1.0"}, f"version mismatch: {versions}"

licenses = set()
for rel in [".claude-plugin/plugin.json", ".codex-plugin/plugin.json",
            ".kimi-plugin/plugin.json", "package.json"]:
    licenses.add(json.loads((repo / rel).read_text())["license"])
assert (repo / "LICENSE").read_text().splitlines()[0] == "MIT License"
assert licenses == {"MIT"}, f"license mismatch: {licenses}"
PY

# PascalCase identifier must be valid JS and match the hyphenated plugin key
grep -q "export const DemoPlugin = " "$REPO/.opencode/plugins/demo.js" \
  || fail "PascalCase export not found"

# Hermes sentinel must point at the alphabetically-first --skill (alpha, not zeta)
grep -q '_SENTINEL = ("alpha", "SKILL.md")' "$REPO/.hermes-plugin/__init__.py" \
  || fail "hermes sentinel should pick the first skill alphabetically"

# --- refuses an existing plugin dir, or an existing CI config alone -----
if "$SCRIPT" --name demo-skills --plugin demo --monorepo "$MONO" "${COMMON[@]}" >/dev/null 2>&1; then
  fail "should refuse an existing plugin dir"
fi
echo '{}' >"$MONO/.github/plugins/cfg-skills.json"
if "$SCRIPT" --name cfg-skills --plugin cfg --monorepo "$MONO" "${COMMON[@]}" >/dev/null 2>&1; then
  fail "should refuse an existing CI config"
fi
[ ! -e "$MONO/plugins/cfg-skills" ] || fail "an abort must write nothing"

# --- monorepo discovery --------------------------------------------------
mkdir -p "$MONO/plugins/demo-skills/skills/deep"
OUT="$(cd "$MONO/plugins/demo-skills/skills/deep" && "$SCRIPT" --name top-skills --plugin top "${COMMON[@]}")"
[ "$OUT" = "$MONO/plugins/top-skills" ] || fail "should use the enclosing monorepo, got $OUT"

DEF="$HOME/para/project/skills-monorepo"
mkdir -p "$HOME/para/project/skills" "$DEF/.github/plugins" "$DEF/scripts"
touch "$DEF/scripts/release.sh"
OUT="$(cd "$TMP/plain" && "$SCRIPT" --name home-skills --plugin home "${COMMON[@]}")"
[ "$OUT" = "$DEF/plugins/home-skills" ] || fail "should fall back to the first default that is a monorepo, got $OUT"

if "$SCRIPT" --name x-skills --plugin x --monorepo "$TMP/plain" "${COMMON[@]}" >/dev/null 2>&1; then
  fail "should reject a --monorepo that is not a monorepo"
fi
rm -rf "$DEF"
if (cd "$TMP/plain" && "$SCRIPT" --name none-skills --plugin none "${COMMON[@]}") >/dev/null 2>&1; then
  fail "should abort when no monorepo is found"
fi

# --- descriptions with quotes/backslashes/newlines must not corrupt output
"$SCRIPT" \
  --name quote-skills --plugin quote --monorepo "$MONO" \
  --owner acme --host github.com \
  --description 'She said "hi" \o/' \
  --plugin-description $'multi\nline "desc" with a \\backslash' \
  --skill only >/dev/null
QREPO="$MONO/plugins/quote-skills"
python3 - "$QREPO" <<'PY'
import json, pathlib, sys
repo = pathlib.Path(sys.argv[1])
mkt = json.loads((repo / ".claude-plugin/marketplace.json").read_text())
assert mkt["description"] == 'She said "hi" \\o/', mkt["description"]
plugin = json.loads((repo / ".claude-plugin/plugin.json").read_text())
assert plugin["description"] == 'multi\nline "desc" with a \\backslash', plugin["description"]
PY
grep -q '^description: "multi\\nline \\"desc\\" with a \\\\backslash"$' \
  "$QREPO/.hermes-plugin/plugin.yaml" \
  || fail "hermes plugin.yaml description not safely quoted"

# --- rejects an unsafe identifier instead of emitting a broken manifest --
if "$SCRIPT" --name 'not a repo name!' --plugin demo --monorepo "$MONO" \
     --owner acme --host github.com \
     --description x --plugin-description y --skill a >/dev/null 2>&1; then
  fail "should reject an invalid --name"
fi

# --- host branching: github.com vs GHES (skills#23) ----------------------
# github.com: no note. GHES: a stderr note, no workflow / board-sync.yml
# anywhere, no github.com-only reusable workflow reference, and otherwise the
# same files as github.com with only the host swapped.
HOSTARGS=(--owner acme --description "Demo marketplace" --plugin-description "Demo plugin" --skill a)
"$SCRIPT" --name gh-skills --plugin hosted --monorepo "$MONO" --host github.com \
  "${HOSTARGS[@]}" >/dev/null 2>"$TMP/gh.err"
[ ! -s "$TMP/gh.err" ] || fail "github.com run should print no note: $(cat "$TMP/gh.err")"
"$SCRIPT" --name www-skills --plugin hosted --monorepo "$MONO" --host WWW.GitHub.com \
  "${HOSTARGS[@]}" >/dev/null 2>"$TMP/www.err"
[ ! -s "$TMP/www.err" ] || fail "www.github.com is github.com, not GHES: $(cat "$TMP/www.err")"
"$SCRIPT" --name ghes-skills --plugin hosted --monorepo "$MONO" --host ghes.example.invalid \
  "${HOSTARGS[@]}" >/dev/null 2>"$TMP/ghes.err"
grep -q 'self-hosted runner' "$TMP/ghes.err" || fail "GHES run should note the self-hosted runner"
grep -q 'board-sync' "$TMP/ghes.err" || fail "GHES run should note the missing board-sync"
GHES="$MONO/plugins/ghes-skills"
[ -z "$(find "$GHES" "$MONO/.github" -name 'board-sync.yml' -o -name 'validate.yml')" ] \
  || fail "GHES run must generate no board-sync.yml / validate.yml"
! grep -rqE 'dEitY719|harness-skills|uses:' "$GHES" || fail "GHES output references a github.com-only workflow"
grep -q '"url": "https://ghes.example.invalid/acme"' "$GHES/.claude-plugin/plugin.json" \
  || fail "GHES manifests should carry the GHES host"
cp -r "$MONO/plugins/gh-skills" "$TMP/gh-norm"
find "$TMP/gh-norm" -type f -exec sed -i 's/github\.com/ghes.example.invalid/g; s/gh-skills/ghes-skills/g; s/Gh Skills/Ghes Skills/g' {} +
diff -r "$TMP/gh-norm" "$GHES" >/dev/null || fail "GHES output should differ from github.com only by host"

echo "OK: scaffold_repo.sh smoke test passed"
