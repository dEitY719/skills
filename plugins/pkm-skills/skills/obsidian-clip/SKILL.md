---
name: obsidian-clip
description: >-
  URL·YouTube·로컬 문서(pdf/docx/xlsx/pptx) 1건을 markitdown 으로 변환해 고정 vault
  ~/para/project/obsidian-para/99-Inbox 에 Web Clipper 형식 md 로 클립한다. agent-reach
  설치 시 YouTube 는 yt-dlp 로(설명·자막·채널). Use for /pkm:obsidian-clip <input>,
  "이 URL/영상/문서 볼트 인박스에 클립", "clip this to my vault". Do NOT use for AI
  세션 클립 (pkm:obsidian-clip-session) or 북마크 (pkm:karakeep-add).
disable-model-invocation: true
allowed-tools: Bash, Read
license: MIT
compatibility:
  network: required for URLs
metadata:
  model_recommendation:
    tier: haiku
    reason: "the helper converts; the agent checks the content and summarizes it"
    claude: prefer
    non_claude: advisory-only
---

# pkm:obsidian-clip — URL / YouTube / document → vault Inbox

## Help

If arg #1 is `-h`/`--help`/`help`, output `references/help.md` verbatim and
stop. No network calls, no file writes.

**Stop-on-error policy** — any failure (missing `<input>`, missing vault, a
non-zero exit from `lib/clip.py`) stops the run at that step; there is no
retry and no fallback in prose — the script owns every path decision.

## Step 1: Args

`SKILL_DIR` = this file's directory. Positional `<input>` (required, exactly
one: URL or local file path); env `OBSIDIAN_CLIP_NO_PROBE=1` skips the
login-wall redirect probe (opt-out for a public page it wrongly refuses).
Missing `<input>` → print `Run /pkm:obsidian-clip -h for usage.` and stop.

The vault is fixed: `~/para/project/obsidian-para`, whatever the cwd,
`$OBSIDIAN_VAULT_DIR` or setup mode. There is no `--vault`: if the user passes
one, hand it to the script anyway (`... "$INPUT" --vault <path>`) so it stops
with `[FAIL] --vault 는 지원하지 않는다` — never drop it silently.

## Step 2: Clip

```bash
python3 "${SKILL_DIR}/lib/clip.py" "$INPUT"
```

When the user asks to skip the login-wall probe, prefix the call with
`OBSIDIAN_CLIP_NO_PROBE=1`.

The script checks dependencies and the fixed vault, classifies the input,
rejects duplicates and name collisions, converts, and writes one Web Clipper
note under `99-Inbox/`. With agent-reach and yt-dlp, YouTube uses yt-dlp;
a failure warns and falls back to markitdown. Empty or failed conversions write
nothing. Paths, formats, dependency hints, and messages: `references/help.md`.
Error lines expose only the exception class (or tool exit code) and host.

## Step 3: Verify and summarize

Read the newly created note before reporting success. If it contains only a login,
JavaScript, access-denied, or other placeholder instead of the requested content,
remove only the note just created and report a failure. Do not invent a summary.
Otherwise fill `### 핵심 요약` with a concise, faithful summary grounded in the
converted body. Leave `### 왜 저장했나` and `### 액션 아이템` empty unless the
user supplies that intent. Never change the converted source body.

## Step 4: Report

Show **every output line verbatim** (`[OK]` / `[WARN]` / `[TIP]` / `[FAIL]` /
`Next:`). Never hide a `[WARN]` or the agent-reach `[TIP]` line — a truncated
YouTube description, a yt-dlp fallback and each unmapped `upload://` link are
the user's cue to check the note. On success the script's
last line is `/ingest <path>`; keep it last.

## Constraints

- **Never commit, stage or sync the vault.** The file write is the whole job;
  obsidian-git picks the note up (`vault backup:`).
- Never overwrite a pre-existing note, never copy the original file or download
  images, and never run `/ingest`.
- Never install `markitdown`, `agent-reach` or `yt-dlp`, never run
  `agent-reach doctor` for the user, never pass yt-dlp cookies.
- Never disable certificate verification; a TLS failure gets the
  `REQUESTS_CA_BUNDLE` hint instead.
- Never run the `Next: 원인 상세: markitdown ...` command yourself: its raw
  stderr can carry session tokens. Relay the line; the user runs it.
- One input per run; comments (posts after the first) are not collected.

## Related Skills

- [[pkm:obsidian-clip-session]] clips an AI session into `99-Inbox/ai-session/`;
  this skill clips a page, video or document into `99-Inbox/`.
- [[pkm:karakeep-add]] bookmarks a URL in Karakeep instead of the vault.
