#!/bin/bash

set -euo pipefail

# -----------------------------------------------------------------------------
# gh-setup:env-audit -- read-only audit of every GitHub Actions variable and
# secret a repo can see, across three tiers:
#
#   org          repos/{repo}/actions/organization-{variables,secrets}
#                (org values actually shared with THIS repo)
#   repo         repos/{repo}/actions/{variables,secrets}
#   environment  repositories/{id}/environments/{env}/{variables,secrets}
#                for every environment found under repos/{repo}/environments
#
# Pagination contract (dEitY719/gh-setup-skills#31 F-2): per_page=100, loop
# until an EMPTY page (a GHES caps pages at 30 rows, so "fewer rows than
# asked" is not the last page), drop the total_count line from every page,
# compare collected rows with total_count, hard cap 200 pages.
#
# Every call is a GET and carries --hostname (NF-1 / NF-2). An inaccessible
# tier is reported as such, never as an empty list. Exit: 0 complete,
# 2 report produced but incomplete, 1 fatal (no report).
# -----------------------------------------------------------------------------

MAX_PAGES=200
REPO=""
HOST=""
OUT_DIR="/tmp"
INCOMPLETE=false
WARNS=()

die() {
    printf 'error: %s\n' "$1" >&2
    exit 1
}

warn() {
    printf '%s\n' "$1" >&2
    WARNS+=("$1")
    INCOMPLETE=true
}

print_help() {
    cat <<'EOF'
gh-setup:env-audit -- list every Actions variable/secret a repo can see
(org / repo / every environment), paginated to completion. Read-only.

Usage:
  bash skills/env-audit/lib/env-audit.sh [owner/repo] [--host HOST] [--out-dir DIR]
  bash skills/env-audit/lib/env-audit.sh --self-test | -h | --help

  owner/repo  default: parsed from the cwd's origin remote
  --host      API host (default: origin's host, else github.com)
  --out-dir   existing directory for the two report files (default /tmp)

Exit: 0 complete, 2 report produced but incomplete, 1 fatal.
Full spec: references/help.md
EOF
}

# --- Pure helpers -------------------------------------------------------------

# Percent-encode one URL path segment (environment names may hold spaces or
# slashes). Byte-wise under LC_ALL=C so multibyte names encode as UTF-8.
uri_encode() {
    local LC_ALL=C s="$1" out="" c h i
    for ((i = 0; i < ${#s}; i++)); do
        c="${s:i:1}"
        case "$c" in
        [A-Za-z0-9._~-]) out+="$c" ;;
        *)
            printf -v h '%%%02X' "'$c"
            out+="$h"
            ;;
        esac
    done
    printf '%s' "$out"
}

# Make a value safe inside one markdown table cell.
md_cell() {
    local s="${1//$'\r'/}"
    s="${s//|/\\|}"
    s="${s//$'\n'/<br>}"
    printf '%s' "$s"
}

# Remote URL -> "host owner/repo". https, ssh://, and scp-style git@host:o/r.
parse_remote() {
    local url="$1" host path
    case "$url" in
    ssh://*)
        url="${url#ssh://}"
        url="${url#*@}"
        host="${url%%/*}"
        host="${host%%:*}" # an ssh port is not the API host's port
        path="${url#*/}"
        ;;
    https://* | http://*)
        url="${url#*://}"
        url="${url#*@}"
        host="${url%%/*}"
        path="${url#*/}"
        ;;
    *@*:*)
        url="${url#*@}"
        host="${url%%:*}"
        path="${url#*:}"
        ;;
    *) return 1 ;;
    esac
    path="${path%/}"
    path="${path%.git}"
    valid_repo "$path" || return 1
    [ -n "$host" ] || return 1
    printf '%s %s\n' "$host" "$path"
}

valid_repo() {
    [[ "$1" =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]]
}

# HTTP status -> access label.
classify() {
    case "$1" in
    ok) printf 'ok' ;;
    403) printf 'no access (HTTP 403)' ;;
    404 | 422) printf 'not found (HTTP %s)' "$1" ;;
    *) printf 'error (HTTP %s)' "$1" ;;
    esac
}

# --- Collection ---------------------------------------------------------------

# GET one endpoint to completion. Rows (TSV) go to $3; sets COLLECT_STATUS
# (ok | HTTP code of a page-1 failure) and COLLECT_COUNT. A failure on any page
# >= 2 is fatal: a silently partial list is the bug this skill exists to stop.
collect() {
    local endpoint="$1" jq="$2" out="$3" page=1 body err code total=""
    : >"$out"
    COLLECT_STATUS=ok
    COLLECT_COUNT=0
    while :; do
        if [ "$page" -gt "$MAX_PAGES" ]; then
            die "$endpoint: still non-empty after $MAX_PAGES pages; refusing a partial list"
        fi
        if ! body="$(gh api --hostname "$HOST" "$endpoint?per_page=100&page=$page" --jq "$jq" 2>"$TMP/err" </dev/null)"; then
            err="$(cat "$TMP/err")"
            code="$(printf '%s' "$err" | grep -oE 'HTTP [0-9]{3}' | head -n1 | cut -d' ' -f2 || true)"
            if [ "$page" -gt 1 ]; then
                die "$endpoint page $page failed (HTTP ${code:-?}): ${err:-no detail}; aborting, no partial report"
            fi
            COLLECT_STATUS="${code:-?}"
            return 0
        fi
        [ "$page" -eq 1 ] && total="${body%%$'\n'*}"
        # The first line of EVERY page is total_count; a page holding only it is empty.
        [[ "$body" == *$'\n'* ]] || break
        printf '%s\n' "${body#*$'\n'}" >>"$out"
        page=$((page + 1))
    done
    COLLECT_COUNT="$(wc -l <"$out" | tr -d ' ')"
    if [[ "$total" =~ ^[0-9]+$ ]] && [ "$total" -ne "$COLLECT_COUNT" ]; then
        warn "WARN: $endpoint collected $COLLECT_COUNT rows but total_count=$total"
    fi
}

JQ_VARS='.total_count, ((.variables // [])[] | [.name, (.value // ""), (.updated_at // "")] | @tsv)'
JQ_SECRETS='.total_count, ((.secrets // [])[] | [.name, (.updated_at // "")] | @tsv)'
JQ_ENVS='.total_count, ((.environments // [])[] | [.name] | @tsv)'

# Per-tier state, parallel arrays indexed by tier number.
T_LABEL=()
T_VSTAT=()
T_SSTAT=()
T_VCOUNT=()
T_SCOUNT=()

# $1 label, $2 endpoint prefix (+ "variables" / "secrets"), $3 "org" when a
# 404/422 (owner not an org) is a legitimate answer rather than an incomplete
# report. A 403 is incomplete on every tier, org included.
collect_tier() {
    local i=${#T_LABEL[@]} s
    T_LABEL+=("$1")
    collect "${2}variables" "$JQ_VARS" "$TMP/$i.vars"
    T_VSTAT+=("$COLLECT_STATUS")
    T_VCOUNT+=("$COLLECT_COUNT")
    collect "${2}secrets" "$JQ_SECRETS" "$TMP/$i.secrets"
    T_SSTAT+=("$COLLECT_STATUS")
    T_SCOUNT+=("$COLLECT_COUNT")
    for s in "${T_VSTAT[$i]}" "${T_SSTAT[$i]}"; do
        case "$s" in
        ok) ;;
        404 | 422) [ "${3:-}" = org ] || INCOMPLETE=true ;;
        *) INCOMPLETE=true ;;
        esac
    done
}

# --- Rendering ----------------------------------------------------------------

access_of() {
    local v="${T_VSTAT[$1]}" s="${T_SSTAT[$1]}"
    if [ "$v" = "$s" ]; then
        classify "$v"
    else
        printf 'variables: %s; secrets: %s' "$(classify "$v")" "$(classify "$s")"
    fi
}

count_of() {
    if [ "$1" = ok ]; then printf '%s' "$2"; else printf -- '-'; fi
}

table_vars() {
    local i="$1" line name rest value updated
    if [ "${T_VSTAT[$i]}" != ok ]; then
        printf '_Not collected: %s._\n' "$(classify "${T_VSTAT[$i]}")"
        return
    fi
    if [ "${T_VCOUNT[$i]}" -eq 0 ]; then
        printf '_None (0 variables)._\n'
        return
    fi
    printf '| Name | Value | Updated |\n|------|-------|---------|\n'
    while IFS= read -r line; do
        name="${line%%$'\t'*}"
        rest="${line#*$'\t'}"
        value="${rest%%$'\t'*}"
        updated="${rest#*$'\t'}"
        printf -v value '%b' "$value" # undo @tsv's \t \n \r \\ escapes so the stored value is shown
        printf '| %s | %s | %s |\n' "$(md_cell "$name")" "$(md_cell "$value")" "$(md_cell "$updated")"
    done <"$TMP/$i.vars"
}

table_secrets() {
    local i="$1" line
    if [ "${T_SSTAT[$i]}" != ok ]; then
        printf '_Not collected: %s._\n' "$(classify "${T_SSTAT[$i]}")"
        return
    fi
    if [ "${T_SCOUNT[$i]}" -eq 0 ]; then
        printf '_None (0 secrets)._\n'
        return
    fi
    printf 'Values are never readable through the API; names and update times only.\n\n'
    printf '| Name | Updated |\n|------|---------|\n'
    while IFS= read -r line; do
        printf '| %s | %s |\n' "$(md_cell "${line%%$'\t'*}")" "$(md_cell "${line#*$'\t'}")"
    done <"$TMP/$i.secrets"
}

render_summary() {
    local i n=${#T_LABEL[@]} dups w
    printf '# Actions env audit: %s (%s)\n\n## 1. Summary\n\n' "$REPO" "$HOST"
    printf '| Tier | Access | Variables | Secrets |\n|------|--------|-----------|---------|\n'
    for ((i = 0; i < n; i++)); do
        printf '| %s | %s | %s | %s |\n' "$(md_cell "${T_LABEL[$i]}")" "$(access_of "$i")" \
            "$(count_of "${T_VSTAT[$i]}" "${T_VCOUNT[$i]}")" "$(count_of "${T_SSTAT[$i]}" "${T_SCOUNT[$i]}")"
    done
    [ -n "$ENV_DISCOVERY" ] &&
        printf '| environments | %s (discovery failed) | - | - |\n' "$(classify "$ENV_DISCOVERY")"
    printf '\n'
    case "${T_VSTAT[0]}${T_SSTAT[0]}" in *404* | *422*)
        printf 'Org tier not found: owner is not an organization or not visible to this token.\n\n' ;;
    esac
    printf 'Conflicts (same scope, same name in variables and secrets):'
    local any=false
    for ((i = 0; i < n; i++)); do
        [ "${T_VSTAT[$i]}" = ok ] && [ "${T_SSTAT[$i]}" = ok ] || continue
        dups="$(comm -12 <(cut -f1 "$TMP/$i.vars" | sort -u) <(cut -f1 "$TMP/$i.secrets" | sort -u) | paste -sd, - | sed 's/,/, /g')"
        if [ -n "$dups" ]; then
            $any || printf '\n\n'
            any=true
            printf -- '- %s: %s\n' "$(md_cell "${T_LABEL[$i]}")" "$dups"
        fi
    done
    $any || printf ' none\n'
    if [ "${#WARNS[@]}" -gt 0 ]; then
        printf '\nIncomplete -- totals did not match, the lists below may be missing rows:\n\n'
        for w in "${WARNS[@]}"; do printf -- '- %s\n' "$w"; done
    fi
    printf '\nFiles:\n\n- variables: %s\n- secrets: %s\n' "$VARS_FILE" "$SECRETS_FILE"
}

render_details() {
    local which="$1" i n=${#T_LABEL[@]}
    for ((i = 0; i < n; i++)); do
        printf '\n## %d. %s\n\n' "$((i + 2))" "$(md_cell "${T_LABEL[$i]}")"
        if [ "$which" != secrets ]; then
            [ "$which" = both ] && printf '### Variables\n\n'
            table_vars "$i"
        fi
        if [ "$which" != vars ]; then
            [ "$which" = both ] && printf '\n### Secrets\n\n'
            table_secrets "$i"
        fi
    done
}

# --- Main ---------------------------------------------------------------------

resolve_target() {
    local url parsed=""
    url="$(git remote get-url origin 2>/dev/null || true)"
    [ -n "$url" ] && parsed="$(parse_remote "$url" || true)"
    if [ -z "$REPO" ]; then
        [ -n "$parsed" ] || die "no owner/repo given and no parsable origin remote in $(pwd); pass owner/repo"
        REPO="${parsed#* }"
    fi
    valid_repo "$REPO" || die "repo must be owner/repo, got: $REPO"
    if [ -z "$HOST" ]; then
        HOST="${parsed%% *}"
        [ -n "$HOST" ] || HOST=github.com
    fi
}

main() {
    while [ "$#" -gt 0 ]; do
        case "$1" in
        -h | --help | help) print_help; exit 0 ;;
        --self-test) self_test; exit 0 ;;
        --host) [ -n "${2:-}" ] || die "--host needs a value"; HOST="$2"; shift 2 ;;
        --host=*) HOST="${1#--host=}"; shift ;;
        --out-dir) [ -n "${2:-}" ] || die "--out-dir needs a value"; OUT_DIR="$2"; shift 2 ;;
        --out-dir=*) OUT_DIR="${1#--out-dir=}"; shift ;;
        -*) die "unknown option: $1 (try --help)" ;;
        *) [ -z "$REPO" ] || die "only one owner/repo allowed"; REPO="$1"; shift ;;
        esac
    done
    [ -d "$OUT_DIR" ] || die "--out-dir does not exist: $OUT_DIR"
    resolve_target
    command -v gh >/dev/null 2>&1 || die "gh CLI is not installed"
    gh auth status --hostname "$HOST" >/dev/null 2>&1 ||
        die "gh is not authenticated for $HOST (run: gh auth login --hostname $HOST)"

    TMP="$(mktemp -d)"
    TV="" TS=""
    trap 'rm -rf "$TMP" ${TV:+"$TV"} ${TS:+"$TS"}' EXIT
    local repo_id env
    repo_id="$(gh api --hostname "$HOST" "repos/$REPO" --jq .id 2>/dev/null </dev/null)" ||
        die "cannot read repos/$REPO on $HOST (repo id); check the name and token"
    [[ "$repo_id" =~ ^[0-9]+$ ]] || die "unexpected repo id for $REPO: $repo_id"

    collect_tier "org (shared with repo)" "repos/$REPO/actions/organization-" org
    collect_tier "repo" "repos/$REPO/actions/"

    ENV_DISCOVERY=""
    collect "repos/$REPO/environments" "$JQ_ENVS" "$TMP/envs"
    if [ "$COLLECT_STATUS" != ok ]; then
        ENV_DISCOVERY="$COLLECT_STATUS"
        INCOMPLETE=true
    else
        while IFS= read -r env; do
            [ -n "$env" ] || continue
            printf -v env '%b' "$env" # undo @tsv escapes, as table_vars does
            collect_tier "env: $env" "repositories/$repo_id/environments/$(uri_encode "$env")/"
        done <"$TMP/envs"
    fi

    local base="$OUT_DIR/${REPO//\//-}"
    VARS_FILE="$base-gh-env-variables.md"
    SECRETS_FILE="$base-gh-env-secrets.md"
    umask 077 # the variables file carries values
    # Write fresh mktemp files, then rename: never open a pre-existing file at a
    # predictable /tmp path (another user's file there would receive the values).
    TV="$(mktemp "$OUT_DIR/.env-audit.XXXXXX")"
    TS="$(mktemp "$OUT_DIR/.env-audit.XXXXXX")"
    {
        printf '# Actions variables: %s (%s)\n' "$REPO" "$HOST"
        render_details vars
    } >"$TV"
    {
        printf '# Actions secrets: %s (%s)\n' "$REPO" "$HOST"
        render_details secrets
    } >"$TS"
    # Both temps are written; now rename. Never leave this run's variables
    # file beside a stale secrets file from an earlier run.
    mv -f "$TV" "$VARS_FILE" || die "cannot replace $VARS_FILE (rename of $TV failed)"
    TV=""
    if ! mv -f "$TS" "$SECRETS_FILE"; then
        rm -f "$VARS_FILE" # this run's own output, just moved into place
        die "cannot replace $SECRETS_FILE (rename of $TS failed); removed this run's $VARS_FILE"
    fi
    TS=""
    chmod 600 "$VARS_FILE" "$SECRETS_FILE"
    render_summary
    render_details both
    $INCOMPLETE && exit 2
    exit 0
}

# --- Self-test (offline: a fake gh on PATH) -----------------------------------

self_test() {
    local self t fails=0 rc out
    self="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/$(basename "${BASH_SOURCE[0]}")"
    t="$(mktemp -d)"
    # shellcheck disable=SC2064 # expand $t now
    trap "rm -rf '$t'" EXIT
    check() {
        if eval "$2"; then printf 'ok   %s\n' "$1"; else printf 'FAIL %s\n' "$1"; fails=$((fails + 1)); fi
    }

    # Pure helpers.
    check "uri_encode space+slash" '[ "$(uri_encode "prod eu/1")" = "prod%20eu%2F1" ]'
    check "uri_encode multibyte as UTF-8" '[ "$(uri_encode "배포")" = "%EB%B0%B0%ED%8F%AC" ]'
    check "uri_encode plain" '[ "$(uri_encode "github-pages")" = "github-pages" ]'
    check "md_cell pipe+newline" '[ "$(md_cell "a|b"$'"'"'\n'"'"'"c")" = "a\\|b<br>c" ]'
    check "parse https" '[ "$(parse_remote https://github.com/o/r.git)" = "github.com o/r" ]'
    check "parse https user" '[ "$(parse_remote https://u@ghe.corp/o/r)" = "ghe.corp o/r" ]'
    check "parse scp ssh" '[ "$(parse_remote git@ghe.corp:o/r.git)" = "ghe.corp o/r" ]'
    check "parse ssh://" '[ "$(parse_remote ssh://git@ghe.corp:2222/o/r.git)" = "ghe.corp o/r" ]'
    check "parse rejects junk" '! parse_remote /local/path >/dev/null'

    # Fake gh: data file per endpoint (path with / -> _): line 1 total_count,
    # then rows. Pages are capped at 30 rows and page=K serves rows
    # (K-1)*30+1..K*30, like a GHES. "<key>.fail" = "<page|0> <code>".
    mkdir -p "$t/bin"
    cat >"$t/bin/gh" <<'FAKE'
#!/bin/bash
printf '%s\n' "$*" >>"$FAKE_LOG"
[ "$1" = auth ] && exit 0
[ "$1" = api ] || exit 98
shift
host="" path=""
while [ "$#" -gt 0 ]; do
    case "$1" in
    --hostname) host="$2"; shift 2 ;;
    --jq) shift 2 ;;
    -*) echo "fake gh: non-GET flag $1" >&2; exit 97 ;;
    *) path="$1"; shift ;;
    esac
done
[ -n "$host" ] || { echo "fake gh: no --hostname" >&2; exit 96; }
base="${path%%\?*}" q=""
[ "$base" = "$path" ] || q="${path#*\?}"
page=1 per=30
for kv in ${q//&/ }; do
    case "$kv" in page=*) page="${kv#page=}" ;; per_page=*) per="${kv#per_page=}" ;; esac
done
[ "$per" -gt 30 ] && per=30
key="$FAKE_DATA/${base//\//_}"
if [ -f "$key.fail" ]; then
    read -r fp code <"$key.fail"
    if [ "$fp" = 0 ] || [ "$fp" = "$page" ]; then echo "gh: Fake (HTTP $code)" >&2; exit 1; fi
fi
if [ ! -f "$key" ]; then
    [ "${FAKE_EMPTY:-}" = 1 ] && [ -n "$q" ] && { echo 0; exit 0; }
    echo "gh: Not Found (HTTP 404)" >&2; exit 1
fi
[ -n "$q" ] || { cat "$key"; exit 0; }
head -n1 "$key"
tail -n +2 "$key" | sed -n "$(((page - 1) * per + 1)),$((page * per))p"
FAKE
    chmod +x "$t/bin/gh"

    # $1 case name; data files must already be in $t/$1/data
    # shellcheck disable=SC2034 # rc and out are read by check's eval
    run_case() {
        mkdir -p "$t/$1/data" "$t/$1/out"
        echo 42 >"$t/$1/data/repos_o_r"
        rc=0
        PATH="$t/bin:$PATH" FAKE_DATA="$t/$1/data" FAKE_LOG="$t/$1/log" FAKE_EMPTY="${2:-}" \
            bash "$self" o/r --host h.example --out-dir "$t/$1/out" >"$t/$1/stdout" 2>"$t/$1/stderr" || rc=$?
        out="$(cat "$t/$1/stdout" "$t/$1/stderr")"
    }
    rows() { # $1 file $2 total $3 count $4 name prefix $5 extra cols
        { echo "$2"; for ((k = 1; k <= $3; k++)); do printf '%s%02d%s\n' "$4" "$k" "$5"; done; } >"$1"
    }

    # A: 61 rows on a 30-cap server, org 403 (-> exit 2), 31 paginated envs, conflict.
    local d="$t/a/data"
    mkdir -p "$d"
    rows "$d/repos_o_r_actions_variables" 61 60 VAR $'\tv\t2026-01-01'
    printf 'DUP\tx|y\t2026-01-01\n' >>"$d/repos_o_r_actions_variables" # row 61, page 3
    printf '2\nDUP\t2026-01-01\nTOKEN\t2026-01-01\n' >"$d/repos_o_r_actions_secrets"
    echo "1 403" >"$d/repos_o_r_actions_organization-variables.fail"
    echo "1 403" >"$d/repos_o_r_actions_organization-secrets.fail"
    { echo 31; echo "prod eu/1"; for ((k = 1; k <= 30; k++)); do echo "env$k"; done; } >"$d/repos_o_r_environments"
    # WIN is jq @tsv output for the value C:\x<newline>y.
    printf '2\nDEPLOY\tyes\t2026-01-01\nWIN\tC:\\\\x\\ny\t2026-01-01\n' >"$d/repositories_42_environments_prod%20eu%2F1_variables"
    run_case a 1
    check "A exit 2 (org 403 is incomplete)" '[ "$rc" = 2 ]'
    check "A 61 vars collected past 30-cap" 'grep -qF "| repo | ok | 61 | 2 |" "$t/a/stdout"'
    check "A page 3 row present" 'grep -qF "| DUP | x\|y |" "$t/a/out/o-r-gh-env-variables.md"'
    check "A no WARN" '! grep -q WARN "$t/a/stderr"'
    check "A org 403 no access, not empty" 'grep -qF "| org (shared with repo) | no access (HTTP 403) | - | - |" "$t/a/stdout"'
    check "A org detail says not collected" 'grep -qF "_Not collected: no access (HTTP 403)._" "$t/a/stdout"'
    check "A envs paginated (31)" '[ "$(grep -c "^| env: " "$t/a/stdout")" = 31 ]'
    check "A env name url-encoded" 'grep -qF "repositories/42/environments/prod%20eu%2F1/variables" "$t/a/log"'
    check "A env vars shown" 'grep -qF "| env: prod eu/1 | ok | 2 | 0 |" "$t/a/stdout"'
    check "A @tsv escapes undone" 'grep -qF "| WIN | C:\x<br>y |" "$t/a/stdout"'
    check "A conflict listed" 'grep -qF -- "- repo: DUP" "$t/a/stdout"'
    check "A pipe escaped" 'grep -qF "x\\|y" "$t/a/stdout"'
    check "A every api call has --hostname" '[ -z "$(grep "^api" "$t/a/log" | grep -v -- "--hostname h.example")" ]'
    check "A secrets file has no values" '! grep -q "| v |" "$t/a/out/o-r-gh-env-secrets.md"'
    check "A files mode 600" '[ -n "$(find "$t/a/out/o-r-gh-env-variables.md" "$t/a/out/o-r-gh-env-secrets.md" -perm 600 | sed -n 2p)" ]'

    # B: total_count mismatch -> WARN + exit 2; org 422 -> not found.
    d="$t/b/data"
    mkdir -p "$d"
    rows "$d/repos_o_r_actions_variables" 5 3 V ''
    echo "0 422" >"$d/repos_o_r_actions_organization-variables.fail"
    echo "0 422" >"$d/repos_o_r_actions_organization-secrets.fail"
    run_case b 1
    check "B exit 2" '[ "$rc" = 2 ]'
    check "B WARN line" 'grep -qF "WARN: repos/o/r/actions/variables collected 3 rows but total_count=5" "$t/b/stderr"'
    check "B org 422 not found" 'grep -qF "| org (shared with repo) | not found (HTTP 422) | - | - |" "$t/b/stdout"'
    check "B org note" 'grep -qF "owner is not an organization" "$t/b/stdout"'

    # C: page 2 fails -> exit 1, no report, no files.
    d="$t/c/data"
    mkdir -p "$d"
    rows "$d/repos_o_r_actions_variables" 61 61 V ''
    echo "2 502" >"$d/repos_o_r_actions_variables.fail"
    run_case c 1
    check "C exit 1" '[ "$rc" = 1 ]'
    check "C names page+code" 'grep -qF "page 2 failed (HTTP 502)" "$t/c/stderr"'
    check "C no report" '[ ! -s "$t/c/stdout" ] && [ -z "$(ls "$t/c/out")" ]'

    # D: repo tier 403 -> exit 2, reported as no access.
    d="$t/d/data"
    mkdir -p "$d"
    echo "0 403" >"$d/repos_o_r_actions_variables.fail"
    echo "0 403" >"$d/repos_o_r_actions_secrets.fail"
    run_case d 1
    check "D exit 2" '[ "$rc" = 2 ]'
    check "D repo no access" 'grep -qF "| repo | no access (HTTP 403) | - | - |" "$t/d/stdout"'

    # E: org 404, everything else empty -> exit 0 (complete).
    d="$t/e/data"
    mkdir -p "$d"
    echo "0 404" >"$d/repos_o_r_actions_organization-variables.fail"
    echo "0 404" >"$d/repos_o_r_actions_organization-secrets.fail"
    run_case e 1
    check "E exit 0 (org 404 is complete)" '[ "$rc" = 0 ]'
    check "E org 404 not found" 'grep -qF "| org (shared with repo) | not found (HTTP 404) | - | - |" "$t/e/stdout"'

    [ "$fails" -eq 0 ] || { printf '%d self-test(s) failed\n' "$fails"; exit 1; }
    printf 'all self-tests passed\n'
}

main "$@"
