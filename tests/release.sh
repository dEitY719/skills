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

sed -i 's/0\.1\.10/0.2.0/' plugins/a/.claude-plugin/*.json plugins/a/.hermes-plugin/plugin.yaml
echo v3 >plugins/a/skills/s && save manual
run
check "$(ver a)" 0.2.0 "manual bump wins"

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

# commits made on the mirror itself: kept by a merge, on this release and later ones
head() { git -C "$tmp/$1.git" rev-parse main; }
split() { git subtree split -q --prefix="plugins/$1"; }
in_mirror() { git -C "$tmp/a.git" merge-base --is-ancestor "$1" main || { echo "FAIL  $2"; exit 1; }; }
direct() { # <file> <content>: commit one file straight to mirror a
    git -C "$tmp/direct" pull -q --ff-only
    mkdir -p "$(dirname "$tmp/direct/$1")"
    echo "$2" >"$tmp/direct/$1"
    git -C "$tmp/direct" add -A && git -C "$tmp/direct" commit -qm direct && git -C "$tmp/direct" push -q
}
check "$(head a)" "$(split a)" "plain mirror gets the split sha itself"
git clone -q -b main "$tmp/a.git" "$tmp/direct"
direct docs/pic.png pic
direct skills/pic.png pic
pic=$(head a)
run
check "$(head a) $(git status --porcelain)" "$pic " "mirror-only files: nothing to publish, no bump"

for v in v4 v5; do
    echo $v >plugins/a/skills/s && save $v
    run || { echo "FAIL  mirror with its own commits must release ($v)"; exit 1; }
    in_mirror "$pic" "mirror commit lost ($v)"
    in_mirror "$(split a)" "split sha not published ($v)"
    check "$(mirror a skills/s) $(mirror a docs/pic.png) $(mirror a skills/pic.png)" "$v pic pic" "merged content"
    merged=$(head a)
    run
    check "$(head a)" "$merged" "rerun after a merge push is a no-op ($v)"
done
check "$(ver a)" 0.2.2 "one bump per changed release"

# same file changed on both sides: fail, leave the mirror alone, still publish the others
direct skills/s theirs
theirs=$(head a)
echo ours >plugins/a/skills/s && echo b2 >plugins/b/skills/s && save conflict
out=$(bash scripts/release.sh "$tmp" a b 2>&1) && { echo "FAIL  conflicting mirror must fail"; exit 1; }
[[ $out == *'::error::'*'mirror a'*skills/s* ]] || { echo "FAIL  conflict not reported: $out"; exit 1; }
check "$(head a) $(mirror b skills/s)" "$theirs b2" "conflict leaves its mirror untouched, others publish"
check "$(git status --porcelain)$(git symbolic-ref --short HEAD)" main "checkout stays clean on main"
check "$(jq -r .version plugins/a/.claude-plugin/plugin.json)" 0.2.2 "conflict bumps nothing"
echo theirs >plugins/a/skills/s && echo new >plugins/a/skills/new && git add -A && save agree
run || { echo "FAIL  must release once both sides agree"; exit 1; }
check "$(ver a) $(mirror a skills/s) $(mirror a skills/new)" "0.2.3 theirs new" "released after the conflict is settled"

# a mirror edit that merges cleanly into a file from here is kept, and reported
direct README.md mirror-doc
echo v6 >plugins/a/skills/s && save v6
out=$(bash scripts/release.sh "$tmp" a 2>&1) || { echo "FAIL  clean mirror edit must release: $out"; exit 1; }
[[ $out == *'::warning::mirror a '*README.md* ]] || { echo "FAIL  mirror edit not reported: $out"; exit 1; }
check "$(ver a) $(mirror a README.md) $(mirror a skills/s)" "0.2.4 mirror-doc v6" "clean mirror edit is kept"

# version changed on the mirror itself: fail instead of publishing under that version
git clone -q -b main "$tmp/b.git" "$tmp/direct-b"
echo b3 >plugins/b/skills/s && save mirror-version
for v in 0.9.0 0.0.1; do
    echo "{\"version\": \"$v\"}" >"$tmp/direct-b/.claude-plugin/plugin.json"
    git -C "$tmp/direct-b" commit -qam version && git -C "$tmp/direct-b" push -q
    own=$(head b)
    out=$(bash scripts/release.sh "$tmp" b 2>&1) && { echo "FAIL  mirror with its own version must fail ($v)"; exit 1; }
    [[ $out == *"::error::mirror b changed the version"*"to $v;"* ]] || { echo "FAIL  mirror version not reported: $out"; exit 1; }
    check "$(head b)" "$own" "mirror with its own version is left untouched ($v)"
    git -C "$tmp/direct-b" revert --no-edit HEAD >/dev/null && git -C "$tmp/direct-b" push -q
done
before=$(jq -r .version plugins/b/.claude-plugin/plugin.json)
run || { echo "FAIL  must release once the mirror version is restored"; exit 1; }
check "$(ver b) $(mirror b skills/s)" "${before%.*}.$((${before##*.} + 1)) b3" "released after the version is restored"

# --force and --mirror count on any line; comments are dropped, then backslash continuations joined
force_pushes() {
    grep -nvE '^[[:space:]]*#' | sed -e ':a' -e '/\\$/{N;s/\\\n[0-9]*:/ /;ta' -e '}' |
        grep -E -e '--force|--mirror|push( .*)? (-[a-z]*f|["'\'']?\+)'
}
for line in 'git push --force' 'git push origin main --force-with-lease' '    --force "$url"' 'git push -f' 'git push -qf origin' 'git push origin +main' 'git push "$url" "+$sha:main"' "git push origin '+main'" 'git push --mirror "$url"' $'git push "$url" \\\n    -f' $'git push \\\n    "$url" \\\n    "+$sha:main"' $'# ends in a backslash \\\ngit push -f'; do
    force_pushes <<<"$line" >/dev/null || { echo "FAIL  force push not detected: $line"; exit 1; }
done
for line in '# never force-push a mirror' '    # not git push --force' 'git push origin main # never force-push'; do
    if force_pushes <<<"$line"; then echo "FAIL  not a force push: $line"; exit 1; fi
done
if force_pushes <scripts/release.sh; then echo "FAIL  release.sh must never force-push"; exit 1; fi
echo "ok    release behaves"
