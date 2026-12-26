#!/bin/sh
set -eu
root=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
mkdir "$tmp/bin"
printf '#!/bin/sh\ncat >/dev/null\nprintf "Verdict: LGTM\\n"\n' > "$tmp/bin/codex"
chmod +x "$tmp/bin/codex"
printf 'review prompt\n' > "$tmp/prompt"
export PATH="$tmp/bin:$PATH" DOTFILES_ROOT="$tmp/no-dotfiles" CLAUDE_PLUGIN_ROOT="$root"
export SHELL_COMMON="$root/lib/vendor/shell-common" DOTFILES_FORCE_INIT=1
export TEST_REVIEW_PROMPT="$tmp/prompt"
bash -c '
set -eu
. "$SHELL_COMMON/functions/gh_pr_review.sh"
. "$SHELL_COMMON/lib/devx_pr_review_all.sh"
command -v gh_pr_review >/dev/null
command -v ai_fanout_run >/dev/null
command -v devx_pr_review_all_fanout >/dev/null
result=$(ai_fanout_run "" 30 codex:thorough bash -c '\'' . "$SHELL_COMMON/lib/ai_cli_run.sh"; _ai_cli_run codex "$TEST_REVIEW_PROMPT" '\'')
[ "$result" = codex:thorough:ok ]
CLAUDE_ENABLED_ACCOUNTS=example
export CLAUDE_ENABLED_ACCOUNTS
[ "$(_ai_cli_resolve_claude_account example)" = "$HOME/.claude-example" ]
'
printf 'ok    standalone review engine loads and executes a stub CLI lane\n'
# skills#33: the vendored registry knows the three lanes, and an omp whose
# --no-tools is not a full tool cut-off is skipped, never run.
cat > "$tmp/bin/omp" <<'EOF'
#!/bin/sh
[ "$1" = --version ] && { echo "$OMP_VERSION"; exit 0; }
printf '%s\n' "$*" > "$OMP_ARGS"
echo 'Verdict: LGTM'
EOF
chmod +x "$tmp/bin/omp"
export OMP_ARGS="$tmp/omp-args"
bash -c '
set -eu
. "$SHELL_COMMON/lib/ai_cli_run.sh"
. "$SHELL_COMMON/lib/gh_pr_reply_targeted_review.sh"
for ai in claude-onprem opencode-onprem omp; do
    _ai_cli_is_known "$ai"
    [ "$(_gh_pr_reply_origin_line "$ai" BLOCKER ACCEPT)" = "$ai:BLOCKER:ACCEPT" ]
done
if OMP_VERSION=omp/19.1.1 _ai_cli_run omp "$TEST_REVIEW_PROMPT" >/dev/null 2>&1; then exit 1; fi
[ ! -e "$OMP_ARGS" ]
OMP_VERSION=omp/19.2.0 _ai_cli_run omp "$TEST_REVIEW_PROMPT" >/dev/null
grep -q -- "--no-tools" "$OMP_ARGS"
'
printf 'ok    new lanes are registered; omp runs only with every tool off\n'
for symbol in _ai_cli_run _ai_cli_mktemp_prompt _ai_cli_estimate_tokens _ai_cli_argv_prompt_or_fail _ai_cli_opencode_model; do
    grep -q "^${symbol}\\(\\)" "$SHELL_COMMON/lib/ai_cli_run.sh"
done
if grep -REn '_gh_pr_review_(run_ai|mktemp_prompt|estimate_tokens|argv_prompt_or_fail|opencode_model)' "$root/skills/review/SKILL.md" "$root/skills/review/references/ai-cli-invocation.md" "$root/skills/review/references/post-comment.md" "$root/skills/review/references/review-material.md"; then
    printf '%s\n' 'review skill still names removed engine helpers' >&2
    exit 1
fi
