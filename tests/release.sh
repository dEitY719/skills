#!/usr/bin/env bash
# Self-check for scripts/release.sh against local bare mirrors.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export GIT_CONFIG_GLOBAL=/dev/null GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t

git init -q -b main "$tmp/mono"
cd "$tmp/mono"
mkdir scripts
cp "$root"/scripts/release.sh "$root"/scripts/bump_version.py scripts/
for p in a b; do
    d=plugins/$p
    mkdir -p "$d/.claude-plugin" "$d/.hermes-plugin" "$d/skills"
    echo '{"version": "0.1.9"}' >"$d/.claude-plugin/plugin.json"
    echo '{"plugins": [{"version": "0.1.9"}]}' >"$d/.claude-plugin/marketplace.json"
    echo 'version: 0.1.9' >"$d/.hermes-plugin/plugin.yaml"
    echo v1 >"$d/skills/s"
done
git add -A && git commit -qm init
git init -q --bare "$tmp/origin.git" && git remote add origin "$tmp/origin.git" && git push -q origin main
for p in a b; do
    git init -q --bare "$tmp/$p.git"
    git push -q "$tmp/$p.git" "$(git subtree split -q --prefix=plugins/$p):refs/heads/main"
done

run() { bash scripts/release.sh "$tmp" a b >/dev/null 2>&1; }
mirror() { git -C "$tmp/$1.git" show "main:$2"; }
ver() { mirror "$1" .claude-plugin/plugin.json | jq -r .version; }
save() { git commit -qam "$1" && git push -q origin main; }
check() { [ "$1" = "$2" ] || { echo "FAIL  $3: got $1, want $2"; exit 1; }; }

run
check "$(ver a)$(ver b)" 0.1.90.1.9 "no change, no bump"

echo v2 >plugins/a/skills/s && save skill
run
check "$(ver a) $(ver b)" "0.1.10 0.1.9" "only the changed plugin is bumped"
check "$(mirror a skills/s)" v2 "content published"
check "$(mirror a .hermes-plugin/plugin.yaml)" "version: 0.1.10" "yaml bumped"
check "$(git -C "$tmp/origin.git" rev-parse main)" "$(git rev-parse HEAD)" "bump reaches origin"

run
check "$(ver a)" 0.1.10 "rerun does not bump again"

echo doc >plugins/a/README.md && git add -A && save doc
run
check "$(ver a) $(mirror a README.md)" "0.1.10 doc" "docs publish without bump"

sed -i 's/0\.1\.10/0.2.0/' plugins/a/.claude-plugin/*.json
echo v3 >plugins/a/skills/s && save manual
run
check "$(ver a)" 0.2.0 "manual bump wins"

git clone -q "$tmp/a.git" "$tmp/direct"
git -C "$tmp/direct" commit -q --allow-empty -m direct && git -C "$tmp/direct" push -q
# multi-plugin repo: each nested plugin bumps alone, its marketplace entry too
for u in x y; do
    mkdir -p plugins/m/$u/.claude-plugin plugins/m/$u/hooks
    echo '{"version": "0.4.0"}' >plugins/m/$u/.claude-plugin/plugin.json
    echo h1 >plugins/m/$u/hooks/h
done
mkdir -p plugins/m/.claude-plugin
echo '{"plugins": [{"name": "x", "tags": ["t"], "version": "0.4.0"}, {"name": "y", "version": "0.4.0"}]}' >plugins/m/.claude-plugin/marketplace.json
git add -A && save multi
git init -q --bare "$tmp/m.git"
git push -q "$tmp/m.git" "$(git subtree split -q --prefix=plugins/m):refs/heads/main"
echo h2 >plugins/m/x/hooks/h && save multi-change
bash scripts/release.sh "$tmp" m >/dev/null 2>&1
check "$(mirror m .claude-plugin/marketplace.json | jq -r '[.plugins[].version]|join(" ")')" "0.4.1 0.4.0" "nested bump"
check "$(mirror m x/.claude-plugin/plugin.json | jq -r .version)" 0.4.1 "nested manifest"

# brand-new mirror with no main yet: published as-is, no bump
mkdir -p plugins/n/.claude-plugin plugins/n/skills
echo '{"version": "0.1.0"}' >plugins/n/.claude-plugin/plugin.json
echo v1 >plugins/n/skills/s
git add -A && save new-plugin
git init -q --bare "$tmp/n.git"
bash scripts/release.sh "$tmp" n >/dev/null 2>&1 || { echo "FAIL  empty mirror must publish"; exit 1; }
check "$(ver n) $(mirror n skills/s)" "0.1.0 v1" "empty mirror published without bump"
if bash scripts/release.sh "$tmp" missing >/dev/null 2>&1; then echo "FAIL  nonexistent mirror must fail"; exit 1; fi

echo v4 >plugins/a/skills/s && save after-direct
if run; then echo "FAIL  diverged mirror must fail"; exit 1; fi
echo "ok    release behaves"
