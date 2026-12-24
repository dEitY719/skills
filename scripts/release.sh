#!/usr/bin/env bash
# Usage: release.sh <mirror-base-url> <plugin-repo>...
# For each plugins/<repo>: patch-bump when its shipped content differs from the
# published mirror at the same version, then split-push to <base>/<repo>.git,
# fast-forward only. Commits made on the mirror itself are kept by pushing a
# merge of both; a merge conflict fails that plugin. Compares against the
# mirror, not the push range, so a failed or skipped run is picked up by the
# next one. git auth is the caller's job.
set -euo pipefail

base=$1
shift
shipped=(skills/ lib/ hooks/ commands/ agents/ bin/ types/)
bot=(-c user.name='github-actions[bot]' -c user.email='41898583+github-actions[bot]@users.noreply.github.com')
declare -A mirror # published main per repo; unset for a brand-new mirror
declare -A held # repos that must not be published

for name; do
    # ls-remote --exit-code: 2 = reachable but no main (a brand-new mirror,
    # published as-is), anything else non-zero = unreachable.
    rc=0
    git ls-remote --exit-code "$base/$name.git" refs/heads/main >/dev/null || rc=$?
    [ "$rc" = 2 ] && continue
    if [ "$rc" != 0 ] || ! git fetch -q "$base/$name.git" main; then
        echo "::error::cannot fetch mirror $name"
        exit 1
    fi
    mirror[$name]=$(git rev-parse FETCH_HEAD)
    # A plugin unit is any directory with a plugin manifest: the repo root, or
    # one level down (a multi-plugin repo). Repos with none only get published.
    for manifest in "plugins/$name/.claude-plugin/plugin.json" "plugins/$name"/*/.claude-plugin/plugin.json; do
        [ -f "$manifest" ] || continue
        dir=${manifest%/.claude-plugin/plugin.json}
        rel=${dir#"plugins/$name"}
        rel=${rel#/}
        rel=${rel:+$rel/}
        published=$(git show "FETCH_HEAD:${rel}.claude-plugin/plugin.json" 2>/dev/null) || continue
        git diff --quiet FETCH_HEAD "HEAD:plugins/$name" -- "${shipped[@]/#/$rel}" && continue
        # Files that exist only on the mirror survive the merge: no bump for them.
        # A conflict bumps nothing: the publish loop below fails that plugin.
        sha=$(git subtree split -q --prefix="plugins/$name")
        tree=$(git merge-tree --write-tree "$sha" "${mirror[$name]}") || continue
        git diff --quiet FETCH_HEAD "$tree" -- "${shipped[@]/#/$rel}" && continue
        theirs=$(jq -r .version <<<"$published")
        ours=$(jq -r .version "$manifest")
        if [ "$theirs" = "$ours" ]; then
            python3 -I "$(dirname "$0")/bump_version.py" "$dir"
        elif [ "$(printf '%s\n' "$theirs" "$ours" | sort -V | tail -n1)" != "$ours" ]; then
            # Bumped on the mirror itself: a merge would keep that version for new content.
            echo "::error::mirror $name is at $theirs, ahead of $dir at $ours; restore $ours on the mirror, versions are bumped only here"
            held[$name]=1
        fi
    done
done

if ! git diff --quiet; then
    git "${bot[@]}" commit -qam 'chore(release): bump plugin versions'
    # main moved: the run for the newer commit releases instead.
    git push -q origin HEAD:main || { echo "::notice::main moved; skipping release"; exit 0; }
fi

fail=0
for name; do
    [ -z "${held[$name]:-}" ] || { fail=1; continue; }
    sha=$(git subtree split -q --prefix="plugins/$name")
    main=${mirror[$name]:-}
    if [ -n "$main" ] && ! git merge-base --is-ancestor "$main" "$sha"; then
        git merge-base --is-ancestor "$sha" "$main" && continue # nothing new
        # merge-tree, not checkout: this script must stay in the working tree.
        if ! tree=$(git merge-tree --write-tree "$sha" "$main"); then
            echo "::error::cannot merge the commits made on mirror $name; resolve by hand:"
            echo "$tree"
            fail=1
            continue
        fi
        sha=$(git "${bot[@]}" commit-tree "$tree" -p "$sha" -p "$main" -m 'chore(release): merge mirror main')
    fi
    git push "$base/$name.git" "$sha:refs/heads/main" || fail=1
done
exit "$fail"
