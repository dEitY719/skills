#!/usr/bin/env bash
# skills/structure-refactor/lib/refactor_apply.sh — deterministic apply engine
# for the M1,M3,M5-M7,M10,M11 (mono-1 -> single) / R1,R2,R4,R5 fixes over a
# claude-plugin marketplace repo (packaging-skills#8, #32).
#
# Reuses structure-check's structure_check.sh for mode-aware plugin/skill
# discovery (its MODE/PLUGINS/SKILLS/GIT context lines) instead of
# re-deriving that logic here — one implementation scores and fixes a repo,
# not two prose specs (packaging-skills#8's Check-12 FAIL). It also reuses
# rename-repo's parse_remote.sh for host/owner/repo parsing (Pages
# activation + R5 link URLs). Both are vendored byte-for-byte into
# lib/vendor/ so a single-skill install still runs (packaging-skills#29);
# tests/vendor-drift.sh fails if a copy drifts from its original.
#
# R1's real guide content comes from delegating to /visuals:visualize, an AI
# skill invocation that cannot live in a shell script. SKILL.md Step 4 must
# call that FIRST, for every skill missing docs/skill-guides/<s>.html, before
# invoking this script — this script only ever writes the documented TODO
# fallback stub for whatever guide is still missing afterward (delegation
# unavailable or failed). It never calls /visuals:visualize itself.
#
# ponytail: M2/M4/M8/M9 FAILs have no auto-fix defined in
# references/plan-and-report-templates.md (a missing plugin root, a stray
# SKILL.md outside skills/<s>/, or a malformed plugins[].source shape all
# need a human decision, not a guess) — this script reports nothing for them
# and leaves the WARN/FAIL standing; re-run `structure-check` to see it.
#
# Usage:
#   refactor_apply.sh <repo-path> --mode single|mono --scope mp|op [--apply]
#
# Output (stdout):
#   MODE <single|mono>
#   SCOPE <mp|op>
#   ROOTS <root ...>            (repo-relative, or "(none)")
#   [<ID>] <verb>  <detail>     one line per pending change, in apply order
#   ...
#   SUMMARY applied=<n> created=<n> sourced=<n> pruned=<n> stubbed=<n> renamed=<n> linked=<n> pages=<activated|active|warn|skip|n/a> converted=<0|1>
#
# `applied` is the sum of the per-category counts below — actual changes
# made, not plan lines attempted (0 on a dry run, and a plan line whose write
# failed or whose fix skipped a specific element does not inflate it). An
# empty plan is success (idempotent: nothing left to fix), never a failure.
#
# Exit: 0 on a normal run (dry-run or apply, any plan size); 64 bad usage;
# 66 <repo-path> not a directory; 127 jq/git missing.
# shellcheck disable=SC2153,SC2154 # HOST/OWNER/REPO come from the %q-quoted
# eval of parse_remote.sh's stdout (see the `eval "$remote_vars"` call site
# below, resolved once and reused by both Pages activation and R5), not a
# typo of the local `repo` variable.
set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CHECK="$HERE/vendor/structure_check.sh"
PARSE_REMOTE="$HERE/vendor/parse_remote.sh"

usage() {
    echo "usage: refactor_apply.sh <repo-path> --mode single|mono --scope mp|op [--apply]" >&2
}

repo=""
mode=""
scope=""
apply=0

while [ $# -gt 0 ]; do
    case "$1" in
    --mode)
        mode="${2:-}"
        shift 2
        ;;
    --scope)
        scope="${2:-}"
        shift 2
        ;;
    --apply)
        apply=1
        shift
        ;;
    -*)
        usage
        exit 64
        ;;
    *)
        [ -z "$repo" ] || {
            usage
            exit 64
        }
        repo="$1"
        shift
        ;;
    esac
done

[ -n "$repo" ] || {
    usage
    exit 64
}
case "$mode" in single | mono) ;; *)
    usage
    exit 64
    ;;
esac
case "$scope" in mp | op) ;; *)
    usage
    exit 64
    ;;
esac

if [ ! -d "$repo" ]; then
    echo "error: no such directory: $repo" >&2
    exit 66
fi

for bin in jq git; do
    command -v "$bin" >/dev/null 2>&1 || {
        echo "error: $bin is required but was not found in PATH" >&2
        exit 127
    }
done

repo="$(cd "$repo" && pwd)"
repo_base="$(basename "$repo")"

# ---- discovery: reuse structure_check.sh's context lines --------------------
eval_out="$(bash "$CHECK" "$repo" "--$mode" 2>/dev/null)"
plugins_line="$(grep -m1 '^PLUGINS ' <<<"$eval_out" | cut -d' ' -f2-)"
skills_line="$(grep -m1 '^SKILLS ' <<<"$eval_out" | cut -d' ' -f2-)"

ROOTS=()
if [ "$mode" = single ]; then
    # single mode has exactly one possible root: the repo itself. Unlike the
    # read-only evaluator (which only counts "." once plugin.json exists — a
    # bootstrap chicken/egg it can live with), the fixer's whole job is to
    # create what's missing, so "." is always a candidate root here.
    ROOTS=(".")
elif [ "$plugins_line" != "(none)" ]; then
    read -r -a _plugin_names <<<"$plugins_line"
    for p in "${_plugin_names[@]}"; do ROOTS+=("plugins/$p"); done
fi

SKILL_PAIRS=()
if [ "$skills_line" != "(none)" ]; then
    read -r -a _pairs <<<"$skills_line"
    for pr in "${_pairs[@]}"; do
        # Split on the LAST colon, not the first: a plugin directory name
        # containing one (unusual, but a real directory name) would
        # otherwise get truncated at its first colon while the extra
        # segment leaked into $s. The R4 loop below already skips any
        # entry whose *skill* name still contains a colon (Apply rule 7 —
        # that shape needs a human, not a guess), so this only ever
        # improves the plugin-name case without reopening that one (agy
        # review, PR #20 round 7).
        s="${pr##*:}"
        if [ "$mode" = single ]; then
            SKILL_PAIRS+=(". $s")
        else
            SKILL_PAIRS+=("plugins/${pr%:*} $s")
        fi
    done
fi

# ---- plan + counters --------------------------------------------------------
plan=()
created=0
sourced=0
pruned=0
stubbed=0
renamed=0
linked=0
converted=0
pages_status="n/a"

add_plan() { plan+=("$1"); }

emit() {
    echo "MODE $mode"
    echo "SCOPE $scope"
    if [ "${#ROOTS[@]}" -gt 0 ]; then
        echo "ROOTS ${ROOTS[*]}"
    else
        echo "ROOTS (none)"
    fi
    if [ "${#plan[@]}" -gt 0 ]; then
        printf '%s\n' "${plan[@]}"
    fi
    # `applied` sums what actually changed, not `${#plan[@]}` (plan lines
    # attempted) — a plan line whose write failed, or whose fix skipped a
    # specific element (the M7 nameless-element case below), must not report
    # a success that didn't happen (codex review, PR #20 round 3).
    local pages_applied=0
    [ "$pages_status" = "activated" ] && pages_applied=1
    applied=$((created + sourced + pruned + stubbed + renamed + linked + pages_applied + converted))
    echo "SUMMARY applied=$applied created=$created sourced=$sourced pruned=$pruned stubbed=$stubbed renamed=$renamed linked=$linked pages=$pages_status converted=$converted"
}

# Literal (non-regex) substring replace over a file — plugin names may carry
# regex metacharacters, so sed/awk gsub would need escaping. Prints 1 when the
# file changed.
_replace_literal() {
    local f="$1" from="$2" to="$3" t
    t="$(mktemp)"
    cp -p "$f" "$t" && chmod u+w "$t" # mktemp is 0600: keep the target mode; u+w so a read-only target is still rewritable (also below)
    awk -v from="$from" -v to="$to" '{
        out = ""; s = $0
        while ((i = index(s, from)) > 0) { out = out substr(s, 1, i - 1) to; s = substr(s, i + length(from)) }
        print out s
    }' "$f" >"$t" && ! cmp -s "$t" "$f" && mv "$t" "$f" && echo 1
    rm -f "$t"
}

# _replace_bare_root_in_comments FILE PR — on comment lines only (first
# non-blank is "#" or "//"), a bare "PR/" (not followed by a path character)
# names the old plugin root, which after M11 is the repo root (#35).
_replace_bare_root_in_comments() {
    local f="$1" from="$2/" t
    t="$(mktemp)"
    cp -p "$f" "$t" && chmod u+w "$t"
    awk -v from="$from" '/^[[:space:]]*(#|\/\/)/ {
        out = ""; s = $0
        while ((i = index(s, from)) > 0) {
            if (substr(s, i + length(from), 1) ~ /[-A-Za-z0-9._*]/) out = out substr(s, 1, i - 1 + length(from))
            else out = out substr(s, 1, i - 1) "repo root"
            s = substr(s, i + length(from))
        }
        $0 = out s
    } { print }' "$f" >"$t" && ! cmp -s "$t" "$f" && mv "$t" "$f"
    rm -f "$t"
}

# ---- M11: mono (exactly 1 plugin root) → single conversion (#32) ------------
# Runs when the TARGET is single (--mode single: SKILL.md picks it for a
# detected mono repo with one plugin root, since M11 FAILs every mono layout)
# but the DETECTED layout (structure_check.sh, no mode flag) is mono with
# exactly one plugin root. mono with 2+ roots needs a repo split (human); an
# already-single repo never enters this block (no-op). Conversion is the
# whole run: the other M/R fixes are computed against the post-conversion
# layout, so re-run with --mode single afterwards. Never overwrites an
# existing destination.
# Detection re-runs the checker without a mode flag, so only pay for it when
# the target is single.
det_mode="" det_plugins="(none)"
if [ "$mode" = single ]; then
    det_out="$(bash "$CHECK" "$repo" 2>/dev/null)"
    det_mode="$(grep -m1 '^MODE ' <<<"$det_out" | cut -d' ' -f2)"
    det_plugins="$(grep -m1 '^PLUGINS ' <<<"$det_out" | cut -d' ' -f2-)"
fi
read -r -a _det_names <<<"$det_plugins"
if [ "$det_mode" = mono ] && [ "${#_det_names[@]}" -eq 1 ] && [ "$det_plugins" != "(none)" ]; then
    p="${_det_names[0]}"
    pr="plugins/$p"
    ROOTS=("$pr")
    mode="mono→single"
    is_git=0
    git -C "$repo" rev-parse --is-inside-work-tree >/dev/null 2>&1 && is_git=1
    mv_verb="mv    "
    [ "$is_git" -eq 1 ] && mv_verb="git mv"

    # (src dst) pairs, in apply order: skills, plugin.json, harness manifests,
    # shared scripts.
    moves=()
    _dir_moves() {
        [ -d "$repo/$pr/$1" ] || return 0
        local e
        while IFS= read -r e; do moves+=("$pr/$1/$e" "$1/$e"); done < <(ls -A "$repo/$pr/$1")
    }
    _dir_moves skills
    [ -f "$repo/$pr/.claude-plugin/plugin.json" ] &&
        moves+=("$pr/.claude-plugin/plugin.json" ".claude-plugin/plugin.json")
    # The R12 list, read from the checker so the two never drift (#27). Only
    # manifests that exist move; missing ones stay an R12 WARN. A manifest dir
    # moves whole (.hermes-plugin/__init__.py), and GEMINI.md follows
    # gemini-extension.json (its contextFileName).
    read -r -a harness_manifests < <(sed -n 's/^HARNESS_MANIFESTS=(\(.*\))$/\1/p' "$CHECK")
    [ "${#harness_manifests[@]}" -gt 0 ] || echo "warn: HARNESS_MANIFESTS not found in $CHECK — manifests not moved" >&2
    rm_subs=(skills scripts .claude-plugin)
    root_files=()
    for m in "${harness_manifests[@]}"; do
        case "$m" in
        */*)
            rm_subs+=("${m%%/*}")
            _dir_moves "${m%%/*}"
            ;;
        *) [ -f "$repo/$pr/$m" ] && root_files+=("$m") ;;
        esac
    done
    [ -f "$repo/$pr/gemini-extension.json" ] && [ -f "$repo/$pr/GEMINI.md" ] && root_files+=(GEMINI.md)
    # Non-R12 harness files a plugin root also ships (#29): Kimi, OpenCode and
    # Agents manifests move too. Prose/docs (README, docs/, CLAUDE.md, LICENSE,
    # tests/) stay behind for a human merge, reported by the not-empty warning.
    # Unlike the R12 set these never block the conversion: one the root already
    # has (a mono root's own AGENTS.md, package.json, .agents/) stays behind.
    for m in .kimi-plugin .opencode .agents; do
        [ -d "$repo/$pr/$m" ] || continue
        clash=0
        while IFS= read -r e; do
            { [ -e "$repo/$m/$e" ] || [ -L "$repo/$m/$e" ]; } && { clash=1; break; }
        done < <(ls -A "$repo/$pr/$m")
        if [ "$clash" -eq 1 ]; then
            echo "warn: $m/ already has these entries — $pr/$m/ left in place" >&2
        else
            rm_subs+=("$m")
            _dir_moves "$m"
        fi
    done
    for m in package.json AGENTS.md; do
        [ -f "$repo/$pr/$m" ] || continue
        if [ -e "$repo/$m" ] || [ -L "$repo/$m" ]; then
            echo "warn: $m already exists — $pr/$m left in place" >&2
        elif [ -L "$repo/$pr/$m" ]; then
            # AGENTS.md -> CLAUDE.md: CLAUDE.md does not move, so at the root the
            # link would dangle or silently retarget to the root's own file.
            echo "warn: $pr/$m is a symlink (its target does not move) — left in place" >&2
        else
            root_files+=("$m")
        fi
    done
    for m in "${root_files[@]}"; do moves+=("$pr/$m" "$m"); done
    _dir_moves scripts

    conflicts=()
    for ((i = 0; i < ${#moves[@]}; i += 2)); do
        [ -e "$repo/${moves[i + 1]}" ] && conflicts+=("${moves[i + 1]}")
    done

    # Text files whose path references get rewritten (pre-move paths): the
    # moved skills/scripts/manifests, README.md, docs/ and .github/ (CI). The
    # rule per reference kind is in references/plan-and-report-templates.md (#35).
    ref_files=()
    while IFS= read -r f; do ref_files+=("$f"); done < <(
        cd "$repo" || exit
        ref_scope=()
        for d in "${rm_subs[@]/#/$pr/}" "${root_files[@]/#/$pr/}" README.md docs .github; do [ -e "$d" ] && ref_scope+=("$d"); done
        [ "${#ref_scope[@]}" -eq 0 ] || grep -rlIF -- "$pr/" "${ref_scope[@]}"
    )

    add_plan "[M11] convert  mono → single ($pr)"
    if [ "${#conflicts[@]}" -gt 0 ]; then
        add_plan "[M11] blocked  destination exists: ${conflicts[*]} — resolve by hand, nothing moved"
        echo "warn: M11 conversion blocked — destination(s) already exist: ${conflicts[*]}" >&2
        emit
        exit 0
    fi
    for ((i = 0; i < ${#moves[@]}; i += 2)); do
        add_plan "[M11] $mv_verb  ${moves[i]} → ${moves[i + 1]}"
    done
    [ -e "$repo/.claude-plugin/marketplace.json" ] &&
        add_plan "[M11] rewrite  marketplace.json: source → \"./\", remove pluginRoot"
    add_plan "[M11] rmdir    $pr/{$(IFS=,; echo "${rm_subs[*]}")}/ $pr/ plugins/ (if empty)"
    [ "${#ref_files[@]}" -gt 0 ] &&
        add_plan "[M11] fix      path references to $pr/ in ${#ref_files[@]} file(s)"

    if [ "$apply" -eq 1 ]; then
        # _mv src dst: git mv inside a work tree (keeps history), plain mv
        # as the fallback. Also used, reversed, for the rollback below.
        _mv() {
            { [ "$is_git" -eq 1 ] && git -C "$repo" mv -- "$1" "$2" 2>/dev/null; } ||
                mv -- "$repo/$1" "$repo/$2"
        }
        ok=1 made_dirs=()
        for ((i = 0; i < ${#moves[@]}; i += 2)); do
            src="${moves[i]}" dst="${moves[i + 1]}"
            d="$(dirname "$dst")"
            [ -d "$repo/$d" ] || { mkdir -p "$repo/$d" && made_dirs+=("$d"); }
            if ! _mv "$src" "$dst"; then
                # Roll back the moves already made, newest first, so the tree
                # returns to its pre-run layout (#34).
                rb_ok=1
                for ((j = i - 2; j >= 0; j -= 2)); do
                    # Recreate the source parent first: a reverse move into a
                    # vanished parent would fail for git mv and mv alike.
                    mkdir -p "$repo/$(dirname "${moves[j]}")"
                    _mv "${moves[j + 1]}" "${moves[j]}" || {
                        rb_ok=0
                        echo "warn: M11 rollback failed: ${moves[j + 1]} → ${moves[j]} — restore by hand" >&2
                    }
                done
                for ((j = ${#made_dirs[@]} - 1; j >= 0; j--)); do rmdir "$repo/${made_dirs[j]}" 2>/dev/null; done
                if [ "$rb_ok" -eq 1 ]; then
                    echo "warn: M11 move failed: $src → $dst — conversion rolled back, nothing moved (converted=0)" >&2
                else
                    echo "warn: M11 move failed: $src → $dst — rollback incomplete, see git status (converted=0)" >&2
                fi
                ok=0
                break
            fi
        done

        if [ "$ok" -eq 1 ]; then
            mfj="$repo/.claude-plugin/marketplace.json"
            if [ -e "$mfj" ] && jq empty "$mfj" >/dev/null 2>&1; then
                tmp="$(mktemp)"
                cp -p "$mfj" "$tmp" && chmod u+w "$tmp"
                # Only sources naming this plugin dir become "./"; url sources
                # and anything else are left alone.
                jq --arg pr "$pr" '
                  def islocal: type == "string" and ((ltrimstr("./") | rtrimstr("/")) == $pr);
                  del(.pluginRoot, .metadata.pluginRoot)
                  | if (.plugins | type) == "array" then
                      .plugins |= map(
                        if islocal then "./"
                        elif type == "object" then
                          del(.pluginRoot) | if (.source | islocal) then .source = "./" else . end
                        else . end)
                    else . end
                ' "$mfj" >"$tmp" && mv "$tmp" "$mfj" || echo "warn: M11 marketplace.json rewrite failed: $mfj" >&2
                rm -f "$tmp"
            fi

            for sub in "${rm_subs[@]}"; do
                [ -d "$repo/$pr/$sub" ] && { rmdir "$repo/$pr/$sub" 2>/dev/null ||
                    echo "warn: $pr/$sub/ not empty — left in place" >&2; }
            done
            rmdir "$repo/$pr" 2>/dev/null || echo "warn: $pr/ not empty (unmoved files) — left in place" >&2
            rmdir "$repo/plugins" 2>/dev/null || true

            for f in "${ref_files[@]}"; do
                # ref_files holds PRE-move paths: "plugins/<p>/skills/a/x.py"
                # minus the "plugins/<p>/" prefix IS its post-move path
                # ("skills/a/x.py"); README.md, docs/, .github/ carry no prefix.
                case "$f" in "$pr/"*) f="${f#"$pr/"}" ;; esac
                # Rewriting through a symlink would replace it with a copy.
                [ -L "$repo/$f" ] && { echo "warn: $f is a symlink — its target is not rewritten, review by hand" >&2; continue; }
                for sub in "${rm_subs[@]}"; do
                    _replace_literal "$repo/$f" "$pr/$sub/" "$sub/" >/dev/null
                done
                for m in "${root_files[@]}"; do
                    _replace_literal "$repo/$f" "$pr/$m" "$m" >/dev/null
                done
                # Markdown "#" lines are headings, not comments: prose keeps
                # its bare root mention for a human to reword.
                case "$f" in *.md) ;; *) _replace_bare_root_in_comments "$repo/$f" "$pr" ;; esac
                grep -qF -- "$pr/" "$repo/$f" && echo "warn: $f still mentions $pr/ — review by hand" >&2
            done
            # Files outside the rewrite scope (configs, other root files) are
            # only reported, never rewritten — their meaning needs a human.
            (cd "$repo" && grep -rlIF --exclude-dir=.git -- "$pr/" . 2>/dev/null) | while IFS= read -r f; do
                case " ${ref_files[*]#"$pr/"} " in *" ${f#./} "*) continue ;; esac
                echo "warn: ${f#./} mentions $pr/ (not auto-fixed) — review by hand" >&2
            done
            converted=1
        fi
    fi
    emit
    exit 0
fi

# Drop trailing blank lines before an R5 append, so N separate appends across
# N skills (or across repeated runs that each still had something missing)
# never accumulate more than the one blank-line separator each append adds.
_trim_trailing_blank() {
    local f="$1" t
    t="$(mktemp)"
    cp -p "$f" "$t" && chmod u+w "$t"
    awk '{a[NR]=$0} END{n=NR; while (n>0 && a[n]=="") n--; for (i=1;i<=n;i++) print a[i]}' "$f" >"$t" && mv "$t" "$f"
}

# ---- M5 (+ per-root scaffolding dirs from Apply rule 1) ---------------------
mkdir_needed=()
[ -d "$repo/docs/skill-guides" ] || mkdir_needed+=("docs/skill-guides")
[ -d "$repo/docs/skill-output" ] || mkdir_needed+=("docs/skill-output")
# The top-level .claude-plugin/ (marketplace.json's home) is only a *separate*
# directory from any plugin root in mono mode. In single mode the one plugin
# root IS the repo root ("."), so the loop below already covers it via
# "$root/.claude-plugin" == "./.claude-plugin" — checking it again here would
# double-plan (and, worse, double-count `created`) the exact same mkdir.
if [ "$mode" != single ]; then
    [ -d "$repo/.claude-plugin" ] || mkdir_needed+=(".claude-plugin")
fi
for root in "${ROOTS[@]}"; do
    [ -d "$repo/$root/.claude-plugin" ] || mkdir_needed+=("$root/.claude-plugin")
    [ -d "$repo/$root/skills" ] || mkdir_needed+=("$root/skills")
done
for d in "${mkdir_needed[@]}"; do
    add_plan "[M5] mkdir   $d/"
    if [ "$apply" -eq 1 ]; then
        if mkdir -p "$repo/$d"; then
            created=$((created + 1))
        else
            echo "warn: mkdir failed: $repo/$d" >&2
        fi
    fi
done

# ---- M1: marketplace.json skeleton ------------------------------------------
# `-s` (exists AND non-empty), not `-e`: `jq empty` treats a 0-byte file as
# trivially valid (no JSON values to reject), so an empty marketplace.json
# would otherwise be mistaken for an already-correct one and never repaired.
mf="$repo/.claude-plugin/marketplace.json"
if [ ! -s "$mf" ]; then
    if [ "$mode" = single ]; then
        plugins_json='[{"source":"./"}]'
    else
        names=()
        for root in "${ROOTS[@]}"; do names+=("$(basename "$root")"); done
        if [ "${#names[@]}" -gt 0 ]; then
            plugins_json="$(jq -n --args '$ARGS.positional | map("./plugins/" + .)' "${names[@]}")"
        else
            # No plugins/*/ discovered yet — an empty mono repo is
            # `packaging:scaffold-repo`'s job, not this skill's (CLAUDE.md).
            # Inventing a plugin name here (e.g. the repo basename) would
            # write a marketplace.json pointing at a plugins/<name>/ that
            # doesn't exist and that M3 (which only iterates the roots
            # discovered *before* this skeleton is written) never creates
            # either — an honest empty array beats a dangling reference
            # (codex review, PR #20 round 6).
            plugins_json='[]'
        fi
    fi
    add_plan "[M1] create  .claude-plugin/marketplace.json (skeleton)"
    if [ "$apply" -eq 1 ]; then
        mkdir -p "$repo/.claude-plugin"
        if jq -n --arg name "$repo_base" --argjson plugins "$plugins_json" \
            '{name: $name, plugins: $plugins}' >"$mf"; then
            created=$((created + 1))
        else
            echo "warn: failed to write $mf" >&2
        fi
    fi
fi

# ---- M3: per-root plugin.json skeleton --------------------------------------
for root in "${ROOTS[@]}"; do
    pj="$repo/$root/.claude-plugin/plugin.json"
    if [ ! -s "$pj" ]; then
        pname="$(basename "$root")"
        [ "$root" = "." ] && pname="$repo_base"
        add_plan "[M3] create  $root/.claude-plugin/plugin.json (skeleton)"
        if [ "$apply" -eq 1 ]; then
            mkdir -p "$(dirname "$pj")"
            if jq -n --arg name "$pname" '{name: $name, version: "0.0.0"}' >"$pj"; then
                created=$((created + 1))
            else
                echo "warn: failed to write $pj" >&2
            fi
        fi
    fi
done

# ---- M6: README.md stub ------------------------------------------------------
if [ ! -e "$repo/README.md" ]; then
    add_plan "[M6] create  README.md (stub)"
    if [ "$apply" -eq 1 ]; then
        if printf '# %s\n' "$repo_base" >"$repo/README.md"; then
            created=$((created + 1))
        else
            echo "warn: failed to write $repo/README.md" >&2
        fi
    fi
fi

# ---- M7: plugins[].source injection (mandatory; runs under --mp and --op) --
# Apply rule 3b. The fix is naturally idempotent (only touches elements
# missing `source`), so it runs unconditionally on any valid marketplace.json
# rather than needing structure_check.sh's FAIL verdict first.
plugins_type="$(jq -r '(.plugins // []) | type' "$mf" 2>/dev/null || echo "")"
# jq's `map` on a JSON *object* iterates its values and returns an *array* —
# it silently drops the keys and changes plugins from object to array. A
# marketplace.json with a non-array `plugins` (an object, string, whatever)
# is M1/M3's territory, not something M7 can safely "fix" by reshaping the
# field — skip it entirely rather than risk exactly that corruption (codex
# review, PR #20 round 5, reproduced with `"plugins":{"slot":{"name":"x"}}`).
if [ -e "$mf" ] && jq empty "$mf" >/dev/null 2>&1 && [ "$plugins_type" = "array" ]; then
    missing_before="$(jq '[(.plugins // [])[] | select(type=="object") | select(has("source")|not)] | length' "$mf" 2>/dev/null || echo 0)"
    if [ "${missing_before:-0}" -gt 0 ]; then
        add_plan "[M7] source  marketplace.json ← plugins[].source 주입 ($missing_before)"
        if [ "$apply" -eq 1 ]; then
            tmp="$(mktemp)"
            cp -p "$mf" "$tmp" && chmod u+w "$tmp"
            jq --arg mode "$mode" '
              (.plugins // []) |= map(
                if (type == "object") and (has("source") | not) then
                  ((.homepage // .repository // "")) as $g
                  | if ($g | type == "string") and ($g | endswith(".git")) then
                      . + {source: "url", url: $g}
                    elif $mode == "mono" and ((.name // "") == "") then
                      # no name to derive a "./plugins/<name>" path from, and
                      # no git-URL fallback either — injecting "./plugins/"
                      # would be a worse-than-nothing bogus source. Leave the
                      # element as-is; M7 stays a FAIL for a human to name it.
                      .
                    else
                      . + {source: (if $mode == "mono" then "./plugins/" + .name else "./" end)}
                    end
                else
                  .
                end
              )
            ' "$mf" >"$tmp" && mv "$tmp" "$mf"
            # Count from the post-transform file rather than assuming the
            # transform fixed everything: a skipped nameless element (above)
            # or a failed `mv` (disk full, permissions) must not inflate
            # `sourced` past what the file actually gained.
            missing_after="$(jq '[(.plugins // [])[] | select(type=="object") | select(has("source")|not)] | length' "$mf" 2>/dev/null || echo "$missing_before")"
            sourced=$((sourced + missing_before - missing_after))
            [ "${missing_after:-0}" -eq 0 ] || echo "warn: $missing_after plugins[] element(s) in $mf still missing source (no name/homepage/repository to derive one from) — needs a human" >&2
        fi
    fi
fi

# ---- M10: unknown plugin.json field prune (mandatory) -----------------------
# Apply rule 3c. SSOT for the whitelist: structure-check's
# lib/structure_check.sh KNOWN_PLUGIN_JSON_FIELDS — kept in step by hand
# (bump both on a manifest-schema change) since sourcing that script would
# re-run its whole top-level evaluation.
KNOWN_PLUGIN_JSON_FIELDS='["name","version","description","author","homepage","repository","license","keywords"]'
for root in "${ROOTS[@]}"; do
    pj="$repo/$root/.claude-plugin/plugin.json"
    [ -e "$pj" ] || continue
    jq empty "$pj" >/dev/null 2>&1 || continue
    unknown_n="$(jq --argjson k "$KNOWN_PLUGIN_JSON_FIELDS" \
        '[keys[] | select(. as $x | $k | index($x) | not)] | length' "$pj" 2>/dev/null || echo 0)"
    if [ "${unknown_n:-0}" -gt 0 ]; then
        add_plan "[M10] prune  $root/.claude-plugin/plugin.json ← 미지원 필드 제거 (.bak 백업, $unknown_n)"
        if [ "$apply" -eq 1 ]; then
            if ! cp "$pj" "$pj.bak"; then
                # No verified backup -> do not run the destructive prune.
                # Losing fields we promised to recover via .bak is worse
                # than leaving this plugin.json's M10 FAIL standing.
                echo "warn: could not create $pj.bak — skipping the M10 prune for $pj (never prune without a verified backup)" >&2
            else
                tmp="$(mktemp)"
                cp -p "$pj" "$tmp" && chmod u+w "$tmp"
                jq --argjson k "$KNOWN_PLUGIN_JSON_FIELDS" \
                    'with_entries(select(.key as $x | $k | index($x)))' "$pj" >"$tmp" && mv "$tmp" "$pj"
                # Count from the post-transform file, not the pre-transform
                # plan count — a failed `mv` must not claim fields were
                # pruned that are still sitting in $pj.
                unknown_after="$(jq --argjson k "$KNOWN_PLUGIN_JSON_FIELDS" \
                    '[keys[] | select(. as $x | $k | index($x) | not)] | length' "$pj" 2>/dev/null || echo "$unknown_n")"
                pruned=$((pruned + unknown_n - unknown_after))
                [ "${unknown_after:-0}" -eq 0 ] || echo "warn: $unknown_after unknown field(s) still in $pj — prune failed, .bak kept at $pj.bak" >&2
            fi
        fi
    fi
done

# ---- --op only: R1 fallback stub, R2 stub, Pages, R4 rename, R5 links ------
if [ "$scope" = op ]; then
    # R1 — fallback stub only (real guides are SKILL.md's job, before this
    # script runs; see the header note).
    for pair in "${SKILL_PAIRS[@]}"; do
        s="${pair#* }"
        g="$repo/docs/skill-guides/$s.html"
        if [ ! -e "$g" ]; then
            add_plan "[R1] visualize docs/skill-guides/$s.html (→ /visuals:visualize; TODO stub if unavailable)"
            if [ "$apply" -eq 1 ]; then
                mkdir -p "$(dirname "$g")"
                if printf '<!-- TODO: claude-plugin guide for %s -->\n<!-- 이 가이드는 /visuals:visualize 로 채우세요 (placeholder stub). -->\n' "$s" >"$g"; then
                    stubbed=$((stubbed + 1))
                else
                    echo "warn: failed to write $g" >&2
                fi
            fi
        fi
    done

    # R2 — usage placeholder stub.
    for pair in "${SKILL_PAIRS[@]}"; do
        s="${pair#* }"
        if [ ! -e "$repo/docs/skill-output/$s-usage.html" ] && [ ! -e "$repo/docs/skill-output/$s-usage.md" ]; then
            add_plan "[R2] stub    docs/skill-output/$s-usage.md"
            if [ "$apply" -eq 1 ]; then
                mkdir -p "$repo/docs/skill-output"
                if printf '<!-- TODO: %s usage sample — fill with /visuals:visualize -->\n' "$s" >"$repo/docs/skill-output/$s-usage.md"; then
                    stubbed=$((stubbed + 1))
                else
                    echo "warn: failed to write $repo/docs/skill-output/$s-usage.md" >&2
                fi
            fi
        fi
    done

    # Remote resolution (once) — feeds both GitHub Pages activation below and
    # R5's Pages-URL guide link. parse_remote.sh already fails softly (no
    # stdout) when there's no git repo or no `origin` remote, so a separate
    # up-front git-repo/remote check would only re-test what it re-tests.
    remote_ok=0
    if remote_vars="$( (cd "$repo" && bash "$PARSE_REMOTE" origin) 2>/dev/null)"; then
        eval "$remote_vars"
        remote_ok=1
    fi

    # GitHub Pages activation — soft-fail: no remote, no `gh`, or a `gh`
    # error all warn (or stay n/a) and never abort the run.
    if [ "$remote_ok" -eq 1 ] && command -v gh >/dev/null 2>&1; then
        add_plan "[Pages] enable GitHub Pages (default branch, path=/docs) if inactive"
        if [ "$apply" -eq 1 ]; then
            # Ask GitHub for the repo's actual default branch rather than
            # assuming "main" — a repo on "master" or anything else would
            # otherwise get a Pages activation request naming a branch that
            # doesn't exist (agy review, PR #20 round 5). Falls back to
            # "main" only if the lookup itself fails; either way the POST
            # below is already soft-fail, so a wrong guess still just warns.
            default_branch="$(gh api --hostname "$HOST" "repos/$OWNER/$REPO" --jq .default_branch 2>/dev/null)"
            [ -n "$default_branch" ] || default_branch="main"
            if gh api --hostname "$HOST" "repos/$OWNER/$REPO/pages" >/dev/null 2>&1; then
                pages_status="active"
            elif jq -cn --arg branch "$default_branch" '{source:{branch:$branch,path:"/docs"}}' |
                gh api --hostname "$HOST" "repos/$OWNER/$REPO/pages" -X POST --input - >/dev/null 2>&1; then
                pages_status="activated"
            else
                pages_status="warn"
                echo "warn: GitHub Pages activation failed (missing token scope or unreachable host) — continuing" >&2
            fi
        else
            pages_status="skip"
        fi
    fi

    # R4 — naming correction: rewrite name: to the bare directory basename.
    # Never git mv the directory (public invocation path); skip entirely
    # when the basename itself carries a colon (Apply rule 7).
    for pair in "${SKILL_PAIRS[@]}"; do
        root="${pair%% *}"
        s="${pair#* }"
        case "$s" in *:*) continue ;; esac
        sm="$repo/$root/skills/$s/SKILL.md"
        [ -f "$sm" ] || continue
        # Mirrors structure_check.sh's _frontmatter()/check_R4 name extraction
        # (same M10 sourcing tradeoff as KNOWN_PLUGIN_JSON_FIELDS above: that
        # script is invoked as a subprocess for discovery, not sourced, so its
        # functions aren't in scope here).
        fm="$(awk 'NR==1{if($0=="---"){f=1;next}else{exit}} f&&$0=="---"{exit} f{print}' "$sm")"
        name="$(grep -m1 '^name:' <<<"$fm" | sed -E "s/^name:[[:space:]'\"]*//; s/[[:space:]'\"]*\$//")"
        if [ -n "$name" ] && [ "$name" != "$s" ]; then
            add_plan "[R4] rename  $root/skills/$s/SKILL.md name: $name → $s"
            if [ "$apply" -eq 1 ]; then
                # awk, not `sed -i "0,/re/{…}"` — that address-range form is
                # GNU-only and errors on BSD/macOS sed. Confined to the
                # frontmatter block (between the first two `---` lines) so a
                # `name:`-looking line in the body is never touched, and only
                # the first frontmatter `name:` is rewritten.
                rtmp="$(mktemp)"
                cp -p "$sm" "$rtmp" && chmod u+w "$rtmp"
                if awk -v newname="name: $s" '
                    NR==1 && $0=="---" { infm=1; print; next }
                    infm && $0=="---" { infm=0; print; next }
                    infm && !done && /^name:/ { print newname; done=1; next }
                    { print }
                ' "$sm" >"$rtmp" && mv "$rtmp" "$sm"; then
                    renamed=$((renamed + 1))
                else
                    echo "warn: failed to rewrite name: in $sm" >&2
                fi
            fi
        fi
    done

    # R5 — README link backfill (guide link uses the Pages URL when a
    # remote is resolvable; falls back to a relative path otherwise — there
    # is no Pages URL to build without one, same soft-fail spirit as Pages
    # activation above).
    if [ -f "$repo/README.md" ]; then
        pages_base=""
        if [ "$remote_ok" -eq 1 ]; then
            case "$HOST" in
            github.com) pages_base="https://$OWNER.github.io/$REPO" ;;
            *) pages_base="https://$HOST/pages/$OWNER/$REPO" ;;
            esac
        fi
        for pair in "${SKILL_PAIRS[@]}"; do
            s="${pair#* }"
            missing=()
            if ! grep -qF "skill-guides/$s.html" "$repo/README.md"; then
                if [ -n "$pages_base" ]; then
                    missing+=("- \`$s\` ([visual guide ↗]($pages_base/skill-guides/$s.html))")
                else
                    missing+=("- \`$s\` ([visual guide ↗](docs/skill-guides/$s.html))")
                fi
            fi
            if ! grep -qF "skill-output/$s-usage.html" "$repo/README.md" &&
                ! grep -qF "skill-output/$s-usage.md" "$repo/README.md"; then
                missing+=("- \`$s\` usage: [usage](docs/skill-output/$s-usage.md)")
            fi
            if [ "${#missing[@]}" -gt 0 ]; then
                add_plan "[R5] link    README.md ← $s guide/usage 링크 추가"
                if [ "$apply" -eq 1 ]; then
                    _trim_trailing_blank "$repo/README.md"
                    if {
                        printf '\n'
                        printf '%s\n' "${missing[@]}"
                    } >>"$repo/README.md"; then
                        linked=$((linked + ${#missing[@]}))
                    else
                        echo "warn: failed to append to $repo/README.md" >&2
                    fi
                fi
            fi
        done
    fi
fi

# ---- emit ---------------------------------------------------------------
emit
exit 0
