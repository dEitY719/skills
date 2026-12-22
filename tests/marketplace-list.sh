#!/usr/bin/env bash
# The root marketplace (.claude-plugin/marketplace.json) must list exactly the
# plugins under plugins/: one entry per plugin entry in each
# plugins/<repo>/.claude-plugin/marketplace.json, fetched from the <repo>
# mirror. A plugin at a mirror's root ("./") is a github source; one in a
# subfolder is git-subdir. A repo without a marketplace.json (design-skills,
# financial-skills) is not a plugin and is not listed. The owner comes from the
# root file, so no owner is hardcoded here.
#
# Offline: no network, no gh, no claude.
set -euo pipefail

root=$(git rev-parse --show-toplevel)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

expected() {  # expected <owner> -- entries derived from plugins/
    local m repo
    for m in "$root"/plugins/*/.claude-plugin/marketplace.json; do
        repo=$(basename "$(dirname "$(dirname "$m")")")
        jq -c --arg repo "$1/$repo" '.plugins[] | {name, description, source: (
            if .source == "./" then {source: "github", repo: $repo}
            else {source: "git-subdir", url: $repo, path: (.source | ltrimstr("./"))} end)}' "$m"
    done | jq -S 'sort_by(.name)' -s
}

check() {  # check <marketplace.json> -- 0 when it matches plugins/
    local mp=$1 owner
    [ "$(jq -r .name "$mp")" = skills ] || { echo "marketplace name is not skills"; return 1; }
    owner=$(jq -r .owner.name "$mp")
    expected "$owner" >"$work/want"
    jq -S '.plugins | map({name, description, source}) | sort_by(.name)' "$mp" >"$work/got"
    diff -u "$work/want" "$work/got" || return 1
    # The install id is the entry name; it must equal the plugin.json name.
    local name dir
    while IFS=$'\t' read -r name dir; do
        [ "$(jq -r .name "$root/plugins/$dir/.claude-plugin/plugin.json")" = "$name" ] ||
            { echo "entry $name does not match plugins/$dir/.claude-plugin/plugin.json"; return 1; }
    done < <(jq -r '.plugins[] | [.name, (.source | if .source == "github" then (.repo | split("/")[1])
        else (.url | split("/")[1]) + "/" + .path end)] | @tsv' "$mp")
}

fail=0
if check "$root/.claude-plugin/marketplace.json"; then
    echo "ok    root marketplace lists every plugin under plugins/"
else
    echo "FAIL  root marketplace drifted from plugins/"; fail=1
fi

# The check itself must catch drift: a dropped entry has to fail it.
jq 'del(.plugins[-1])' "$root/.claude-plugin/marketplace.json" >"$work/drift.json"
if check "$work/drift.json" >/dev/null; then
    echo "FAIL  a marketplace missing a plugin passed"; fail=1
else
    echo "ok    a marketplace missing a plugin fails"
fi
exit "$fail"
