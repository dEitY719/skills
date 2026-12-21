#!/usr/bin/env bash
# Self-check for lib/review-args.sh (#70): N / #N / GHES URL / github.com URL
# normalization, the /pull/ refusal, remote matching and lane validation; and
# for lib/review-lanes.sh, the per-PC-mode default lanes (skills#34).
#
#   bash lib/review-args.selfcheck.sh
#
# No network: the remotes live in a throwaway git repo. HOME is a throwaway
# directory too, so the caller's ~/.dotfiles-setup-mode never leaks in.
set -u

ROOT=$(cd -- "$(dirname -- "$0")/.." && pwd)
TARGET="$ROOT/lib/review-args.sh"
FAIL=0
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

chk() { # chk <label> <got> <want>
    if [ "$2" = "$3" ]; then
        echo "ok    $1"
    else
        echo "FAIL  $1: got '$2' want '$3'"
        FAIL=1
    fi
}

# run <args...> -> "<rc>|<issue>|<remote>|<host>|<repo>|<lanes>" from inside $TMP/repo
run() {
    local out rc=0
    out=$(cd "$TMP/repo" && HOME="$TMP/home" DOTFILES_SETUP_MODE="${MODE_ENV-}" bash "$TARGET" "$@" 2>/dev/null) || rc=$?
    printf '%s|%s|%s|%s|%s|%s\n' "$rc" \
        "$(printf '%s\n' "$out" | sed -n 's/^issue=//p')" \
        "$(printf '%s\n' "$out" | sed -n 's/^remote=//p')" \
        "$(printf '%s\n' "$out" | sed -n 's/^host=//p')" \
        "$(printf '%s\n' "$out" | sed -n 's/^repo=//p')" \
        "$(printf '%s\n' "$out" | sed -n 's/^lanes=//p')"
}

mkdir -p "$TMP/home"
git init -q "$TMP/repo"
git -C "$TMP/repo" remote add origin https://github.com/Acme/Widget.git
git -C "$TMP/repo" remote add ghes git@ghes.example.com:team/svc.git
ALL=claude,codex,opencode,agy,hermes

# 1. Plain numbers default to origin.
chk "N"                       "$(run 7)"                 "0|7|origin|||$ALL"
chk "#N"                      "$(run '#7')"              "0|7|origin|||$ALL"
chk "N remote"                "$(run 7 ghes)"            "0|7|ghes|||$ALL"
chk "zero refused"            "$(run 0 | cut -d'|' -f1)" "2"
chk "non-number refused"      "$(run abc | cut -d'|' -f1)" "2"
chk "missing issue refused"   "$(run | cut -d'|' -f1)"   "2"

# 2. URLs: host + owner/repo from the URL, the matching remote found.
chk "github.com URL"          "$(run https://github.com/acme/widget/issues/12)" \
    "0|12|origin|github.com|acme/widget|$ALL"
chk "GHES URL"                "$(run https://ghes.example.com/team/svc/issues/3)" \
    "0|3|ghes|ghes.example.com|team/svc|$ALL"
chk "URL fragment + query"    "$(run 'https://github.com/Acme/Widget/issues/12/?x=1#issuecomment-9')" \
    "0|12|origin|github.com|Acme/Widget|$ALL"
chk "URL, no matching remote" "$(run https://github.com/other/repo/issues/5)" \
    "0|5||github.com|other/repo|$ALL"
chk "URL + matching remote"   "$(run https://github.com/acme/widget/issues/12 origin | cut -d'|' -f1-3)" "0|12|origin"
chk "URL + other remote"      "$(run https://github.com/acme/widget/issues/12 ghes | cut -d'|' -f1)" "2"
chk "URL + missing remote"    "$(run https://github.com/acme/widget/issues/12 nope | cut -d'|' -f1)" "2"

# 3. Refusals: a PR URL and any other URL shape.
chk "/pull/ URL refused"      "$(run https://github.com/acme/widget/pull/12 | cut -d'|' -f1)" "2"
msg=$(cd "$TMP/repo" && bash "$TARGET" https://github.com/acme/widget/pull/12 2>&1 >/dev/null)
case "$msg" in *gh-verify:review-all*) chk "/pull/ points at gh-verify:review-all" ok ok ;;
*) chk "/pull/ points at gh-verify:review-all" "$msg" "...gh-verify:review-all..." ;; esac
chk "/discussions/ refused"   "$(run https://github.com/acme/widget/discussions/1 | cut -d'|' -f1)" "2"
chk "/issues/ non-number"     "$(run https://github.com/acme/widget/issues/x | cut -d'|' -f1)" "2"

# 4. Flags.
chk "--ai subset"             "$(run 7 --ai codex,agy | cut -d'|' -f6)" "codex,agy"
chk "--ai single"             "$(run 7 --ai codex | cut -d'|' -f6)" "codex"
chk "--ai=form"               "$(run 7 --ai=claude | cut -d'|' -f6)" "claude"
chk "--ai unknown"            "$(run 7 --ai codex,gpt | cut -d'|' -f1)" "2"
chk "--ai repeated"           "$(run 7 --ai codex,codex | cut -d'|' -f1)" "2"
chk "--ai empty entry"        "$(run 7 --ai codex, | cut -d'|' -f1)" "2"
chk "--ai no value"           "$(run 7 --ai | cut -d'|' -f1)" "2"
chk "--ai= empty value"       "$(run 7 --ai= | cut -d'|' -f1)" "2"
chk "--lanes removed"         "$(run 7 --lanes codex | cut -d'|' -f1)" "2"
chk "--lanes= removed"        "$(run 7 --lanes=codex | cut -d'|' -f1)" "2"
msg=$(cd "$TMP/repo" && bash "$TARGET" 7 --lanes codex 2>&1 >/dev/null)
chk "--lanes says Unknown flag" "$msg" "Unknown flag: --lanes"
chk "--force refused (engine has no bypass)" "$(run 7 --force | cut -d'|' -f1)" "2"
chk "unknown flag"            "$(run 7 --nope | cut -d'|' -f1)" "2"
chk "third positional"        "$(run 7 origin extra | cut -d'|' -f1)" "2"
for h in -h --help help; do
    chk "$h"                  "$(cd "$TMP/repo" && bash "$TARGET" "$h")" "help=1"
done

# 5. Default lanes by PC mode (skills#34). Section 1-4 ran with no mode file.
INTERNAL=claude,claude-onprem,opencode,opencode-onprem,hermes,omp
EXTERNAL=claude,opencode,hermes
mode() { printf '%s' "$1" >"$TMP/home/.dotfiles-setup-mode"; }
lanes() { run 7 "$@" | cut -d'|' -f6; }
chk "mode file missing -> fallback" "$(lanes)" "$ALL"
mode external;  chk "external"                "$(lanes)" "$EXTERNAL"
mode internal;  chk "internal"                "$(lanes)" "$INTERNAL"
mode public;    chk "public (TODO) -> fallback" "$(lanes)" "$ALL"
mode bogus;     chk "unknown mode -> fallback" "$(lanes)" "$ALL"
mode ''; chk "empty mode file -> fallback" "$(lanes)" "$ALL"
printf '3\r\n' >"$TMP/home/.dotfiles-setup-mode"
chk "legacy 3 + CRLF -> external" "$(lanes)" "$EXTERNAL"
mode internal
chk "env DOTFILES_SETUP_MODE wins" "$(MODE_ENV=external lanes)" "$EXTERNAL"
chk "--ai overrides internal list" "$(lanes --ai codex,agy)" "codex,agy"
mode external
chk "--ai overrides external list" "$(lanes --ai codex)" "codex"
chk "--ai takes another mode's lane" "$(lanes --ai omp,claude-onprem)" "omp,claude-onprem"
chk "--ai unknown still refused" "$(run 7 --ai gemini | cut -d'|' -f1)" "2"
if [ "$(id -u)" -ne 0 ]; then
    chmod 000 "$TMP/home/.dotfiles-setup-mode"
    chk "unreadable mode file -> fallback" "$(lanes)" "$ALL"
    chmod 600 "$TMP/home/.dotfiles-setup-mode"
fi
LANES_SH="$ROOT/lib/review-lanes.sh"
chk "--preset default" "$(HOME="$TMP/home" DOTFILES_SETUP_MODE='' bash "$LANES_SH" --preset default)" \
    "claude:default,opencode:default,hermes:default"
chk "--preset bad token refused" "$(bash "$LANES_SH" --preset 'a/b' 2>/dev/null; echo $?)" "2"
chk "--known is the union" "$(bash "$LANES_SH" --known)" \
    "claude,opencode,hermes,claude-onprem,opencode-onprem,omp,codex,agy"
# A copy without the vendored reader beside it cannot read the mode: fallback.
mkdir -p "$TMP/bare" && cp "$LANES_SH" "$TMP/bare/"
chk "no reader -> fallback" "$(HOME="$TMP/home" DOTFILES_SETUP_MODE='' bash "$TMP/bare/review-lanes.sh")" "$ALL"

[ "$FAIL" -eq 0 ] && echo "review-args.sh: all checks passed"
exit "$FAIL"
