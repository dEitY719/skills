> 개발은 dEitY719/skills (`plugins/claudecode-mods/`)에서 합니다. 이 저장소는 배포용 읽기 전용 미러입니다.

# claudecode-mods

Claude Code mods (plugins with a hooks module), moved from
[dEitY719/dotfiles](https://github.com/dEitY719/dotfiles) (dEitY719/dotfiles#2502).

| Mod | What it does |
|-----|--------------|
| `skills-map` | `/skills-map` pane: per-skill usage, token cost, on / name-only / user-only / off toggles. On session start it re-projects saved overrides into `settings.json`. |
| `cache-watch` | Records the last prompt-cache touch per session so a status line can show the cache TTL. |

## Install

```sh
claude plugin marketplace add dEitY719/claudecode-mods
claude plugin install skills-map@claudecode-mods
```

Install `cache-watch@claudecode-mods` the same way.

## Requirements

- Claude Code >= 2.1.287 (tested with 2.1.332)
- `python3` (skills-map engine)
- `fzf` (optional: terminal TUI of the engine)

Managed settings can block user mods: `allowManagedModsOnly` refuses mods that are
not managed, and `strictKnownMarketplaces` refuses marketplaces outside its list.
Ask your administrator if the install is refused.

## cache-watch file contract

On each main-thread response that read or wrote the prompt cache, cache-watch writes
`$HOME/.cache/claude-cache-watch/<session_id>` with one line:

```
<lastTouchEpochSec> <ttlSec>
```

`ttlSec` is 3600 when `ENABLE_PROMPT_CACHING_1H=1`, else 300. Old session files are not pruned.

## skills-map plugin skills and saved overrides

Claude Code (checked on 2.1.334) applies no per-skill `skillOverrides` to marketplace plugin skills: they
follow the plugin's on/off only. So plugin skills get plugin on/off (plugins tab), not the four states.

The write commands (`project` on session start, `set`, `apply`, `forget`) keep `skillOverrides` keys
found only in `settings.json`: they adopt them into state instead of dropping them. Read commands
(`list`, `status`, `recommend`) never write; `status` shows such a key as drift until then, and
`sync` (state wins) drops it. A changed value or a key deleted from `settings.json` is still
overwritten from state: change it with `skills-map set` or `skills-map forget <key>...`.
`skills-map status` lists saved overrides that may have no effect (plugin skill keys, skills renamed
or removed by an update).

## skills-map pin sources

Skills referenced by other skills, agents or job manifests are pinned (kept visible).
Extra manifest files to scan are set with `SKILLS_MAP_PIN_SOURCES`: a colon-separated
list of file paths (`~` is expanded; missing files are skipped). It falls back to
`AICRON_MANIFEST`, then `~/dotfiles/shell-common/tools/custom/cron-jobs.json`.

## Development

```sh
pytest tests/                                 # engine tests
(cd skills-map && claude plugin test)         # hook tests
(cd cache-watch && claude plugin test)
claude plugin validate .
```
