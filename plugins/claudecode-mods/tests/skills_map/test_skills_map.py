"""skills-map engine (skills-map/bin/skills_map.py, dEitY719/dotfiles#2461).

Every test builds a throwaway CLAUDE_CONFIG_DIR + HOME + XDG dirs and a fake
'claude' CLI, so nothing touches the real account.
"""

from __future__ import annotations

import hashlib
import importlib.util
import json
import os
import shutil
import socket
import stat
import subprocess
import sys
import time
from datetime import datetime, timedelta, timezone
from pathlib import Path
from types import ModuleType

import pytest

ROOT = Path(__file__).resolve().parents[2]
ENGINE = ROOT / "skills-map/bin/skills_map.py"

FAKE_CLAUDE = """#!{py}
import json, sys
db = {db!r}
plugins = json.load(open(db))
args = sys.argv[1:]
if args[:3] == ["plugin", "list", "--json"]:
    print(json.dumps(plugins))
elif args[:2] in (["plugin", "enable"], ["plugin", "disable"]):
    for p in plugins:
        if p["id"] == args[2]:
            p["enabled"] = args[1] == "enable"
    json.dump(plugins, open(db, "w"))
else:
    sys.exit(1)
"""


def iso(days_ago: float) -> str:
    return (datetime.now(timezone.utc) - timedelta(days=days_ago)).isoformat().replace("+00:00", "Z")


def skill(d: Path, name: str, desc: str, body: str = "") -> None:
    d.mkdir(parents=True)
    (d / "SKILL.md").write_text(f"---\nname: {name}\ndescription: {desc}\n---\n{body}\n")


class Env:
    def __init__(self, tmp: Path) -> None:
        self.tmp = tmp
        self.home = tmp / "home"
        self.cfg = tmp / "acct"
        (self.home / ".claude/skills/decoy").mkdir(parents=True)
        (self.home / ".claude/skills/decoy/SKILL.md").write_text("---\nname: decoy\ndescription: x\n---\n")
        for n in ("foo", "bar", "baz"):
            skill(self.cfg / "skills" / n, n, f"{n} does things")
        skill(self.cfg / "skills/alpha", "alpha", "calls beta", "Run Skill(beta) then finish.")
        skill(self.cfg / "skills/beta", "beta", "helper")
        p1, p2 = tmp / "plugins/p1", tmp / "plugins/p2"
        skill(p1 / "skills/x", "x", "plugin skill x")
        skill(p2 / "skills/y", "y", "chains into x", "Then call p1:x.")
        self.db = tmp / "plugins.json"
        self.db.write_text(
            json.dumps(
                [
                    {"id": "p1@m", "enabled": True, "installPath": str(p1)},
                    {"id": "p2@m", "enabled": True, "installPath": str(p2)},
                ]
            )
        )
        self.claude = tmp / "claude"
        self.claude.write_text(FAKE_CLAUDE.format(py=sys.executable, db=str(self.db)))
        self.claude.chmod(self.claude.stat().st_mode | stat.S_IEXEC)
        # projection target: Claude Code reads <cfg>/settings.json, not settings.local.json (#2488)
        self.target = self.cfg / "settings.json"
        self.target.write_text('{"env": {"A": "1"}, "permissions": {"allow": ["x"]}}\n')
        self.local = self.cfg / "settings.local.json"
        self.local.write_text('{"model": "opus"}\n')
        proj = self.cfg / "projects/p"
        proj.mkdir(parents=True)
        recs = [
            {"uuid": "1", "timestamp": iso(1), "message": {"content": [tu("foo")]}},
            {"uuid": "2", "timestamp": iso(2), "message": {"content": [tu("foo")]}},
            {"uuid": "3", "timestamp": iso(3), "message": {"content": "<command-name>/foo</command-name>"}},
            {"uuid": "4", "timestamp": iso(1), "message": {"content": "<command-name>/clear</command-name>"}},
            {"uuid": "5", "timestamp": iso(45), "message": {"content": [tu("foo")]}},
            {"uuid": "6", "timestamp": iso(1), "message": {"content": [tu("p1:x")]}},
            {"uuid": "7", "message": {"content": [tu("bar")]}},
            # api-request-blob repeats an assistant message without a timestamp: never counted
            {"type": "api-request-blob", "message": {"content": [tu("foo")]}},
        ]
        (proj / "s.jsonl").write_text("\n".join(json.dumps(r) for r in recs) + "\n")
        # a resumed session copies record 1 into a second file: counted once
        (proj / "s2.jsonl").write_text(json.dumps(recs[0]) + "\n")

    def env(self) -> dict[str, str]:
        return {
            "PATH": os.environ["PATH"],
            "HOME": str(self.home),
            "CLAUDE_CONFIG_DIR": str(self.cfg),
            "XDG_CONFIG_HOME": str(self.tmp / "xdg-config"),
            "XDG_CACHE_HOME": str(self.tmp / "xdg-cache"),
            "SKILLS_MAP_CLAUDE": str(self.claude),
            "SKILLS_MAP_PIN_SOURCES": str(self.tmp / "none.json"),
        }

    def run(self, *args: str, env: dict[str, str] | None = None) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            [sys.executable, "-I", str(ENGINE), *args],
            capture_output=True,
            text=True,
            env=env or self.env(),
            cwd=self.tmp,
            stdin=subprocess.DEVNULL,
            check=False,
        )

    def listing(self) -> dict[str, dict[str, object]]:
        r = self.run("list", "--json", "--refresh")
        assert r.returncode == 0, r.stderr
        return {s["name"]: s for s in json.loads(r.stdout)["skills"]}


def tu(name: str) -> dict[str, object]:
    return {"type": "tool_use", "name": "Skill", "input": {"skill": name}}


@pytest.fixture
def e(tmp_path: Path) -> Env:
    return Env(tmp_path)


def digest(*paths: Path) -> str:
    return hashlib.sha256(b"".join(p.read_bytes() for p in paths)).hexdigest()


def test_list_json_fields_and_sources(e: Env) -> None:
    rows = e.listing()
    assert {"foo", "bar", "baz", "alpha", "beta", "p1:x", "p2:y"} <= set(rows)
    for r in rows.values():
        assert {"state", "source", "uses", "last_used", "tokens", "pinned_by"} <= set(r)
    assert rows["p1:x"]["source"] == "plugin:p1"
    assert rows["foo"]["source"] == "skill"


def test_claude_config_dir_is_the_only_account_read_or_written(e: Env) -> None:
    before = sorted(p.relative_to(e.home) for p in e.home.rglob("*"))
    rows = e.listing()
    assert "decoy" not in rows
    assert e.run("set", "baz", "name-only").returncode == 0
    assert sorted(p.relative_to(e.home) for p in e.home.rglob("*")) == before


def test_usage_counts_by_event_time(e: Env) -> None:
    rows = e.listing()
    assert rows["foo"]["uses"] == 3  # 2 Skill tool_use + 1 /foo; the 45-day-old record is outside the window
    assert rows["p1:x"]["uses"] == 1
    assert rows["bar"]["uses"] == 0  # record without a timestamp is skipped
    assert "clear" not in rows
    r = e.run("list", "--json", "--refresh")
    assert "without a readable timestamp" in r.stderr


def test_set_writes_settings_json_preserving_keys(e: Env) -> None:
    r = e.run("set", "foo", "user-only")
    assert "(applies now)" in r.stdout
    assert r.returncode == 0, r.stderr
    obj = json.loads(e.target.read_text())
    assert obj["skillOverrides"] == {"foo": "user-invocable-only"}
    assert obj["env"] == {"A": "1"} and obj["permissions"] == {"allow": ["x"]}
    assert (e.cfg / "settings.json.skills-map.bak").exists()
    assert json.loads(e.local.read_text()) == {"model": "opus"}  # never written


def test_broken_json_is_never_written(e: Env) -> None:
    e.target.write_text("{broken")
    r = e.run("set", "foo", "user-only")
    assert r.returncode == 1
    assert e.target.read_text() == "{broken"


def test_pinned_skill_refuses_demotion_unless_forced(e: Env) -> None:
    assert e.listing()["beta"]["pinned_by"] == ["alpha"]
    r = e.run("set", "beta", "user-only")
    assert r.returncode == 1 and "pinned by alpha" in r.stderr
    assert e.run("set", "beta", "user-only", "--force").returncode == 0


def test_plugin_referenced_by_another_plugin_refuses_off(e: Env) -> None:
    r = e.run("plugin", "p1", "off", "--yes")
    assert r.returncode == 1 and "pinned by p2:y" in r.stderr
    assert json.loads(e.db.read_text())[0]["enabled"] is True
    r = e.run("plugin", "p2", "off", "--yes")
    assert r.returncode == 0, r.stderr
    assert json.loads(e.db.read_text())[1]["enabled"] is False


def test_settings_and_backup_keep_private_mode(e: Env) -> None:
    e.target.chmod(0o600)
    assert e.run("set", "foo", "name-only").returncode == 0
    assert stat.S_IMODE(e.target.stat().st_mode) == 0o600
    assert stat.S_IMODE((e.cfg / "settings.json.skills-map.bak").stat().st_mode) == 0o600


def test_user_only_skill_still_pins_its_callees(e: Env) -> None:
    assert e.run("set", "alpha", "user-only").returncode == 0
    assert e.listing()["beta"]["pinned_by"] == ["alpha"]


def test_sync_does_not_disable_a_pinned_plugin(e: Env) -> None:
    e.listing()
    state = next((e.tmp / "xdg-config/skills-map").glob("state-*.json"))
    st = json.loads(state.read_text())
    st["plugins"]["p1"] = False
    state.write_text(json.dumps(st))
    r = e.run("sync")
    assert r.returncode == 1 and "pinned by p2:y" in r.stderr
    assert json.loads(e.db.read_text())[0]["enabled"] is True


def test_plugin_off_with_usage_needs_yes_when_non_interactive(e: Env) -> None:
    r = e.run("plugin", "p1", "off", "--force")
    assert r.returncode == 1 and "--yes" in r.stderr


def test_recommend_is_read_only_and_never_off(e: Env) -> None:
    e.listing()  # first run creates the state file (import)
    state = next((e.tmp / "xdg-config/skills-map").glob("state-*.json"))
    before = digest(e.target, state)
    r = e.run("recommend", "--top", "2")
    assert r.returncode == 0, r.stderr
    assert digest(e.target, state) == before
    assert "-> off" not in r.stdout
    assert "foo: on -> on" not in r.stdout
    assert "baz: on -> user-only" in r.stdout
    assert "beta: on -> name-only" in r.stdout  # pinned stays model-invocable


def test_apply_needs_yes_then_writes(e: Env) -> None:
    assert e.run("apply").returncode == 1
    r = e.run("apply", "--yes")
    assert r.returncode == 0, r.stderr
    assert "applied (applies now)" in r.stdout
    ov = json.loads(e.target.read_text())["skillOverrides"]
    assert ov["baz"] == "user-invocable-only" and ov["beta"] == "name-only"
    assert "foo" not in ov  # already on


def test_set_plugin_skill_points_to_plugin_command(e: Env) -> None:
    r = e.run("set", "p1:x", "off")
    assert r.returncode == 2 and "skills-map plugin p1" in r.stderr


def test_unknown_skill_suggests_names(e: Env) -> None:
    r = e.run("set", "fooo", "on")
    assert r.returncode == 2 and "foo" in r.stderr


def test_first_run_imports_and_drift_converges(e: Env) -> None:
    e.target.write_text('{"skillOverrides": {"bar": "name-only"}}\n')
    assert e.listing()["bar"]["state"] == "name-only"
    assert json.loads(e.target.read_text()) == {"skillOverrides": {"bar": "name-only"}}
    assert e.run("status").stdout.strip() == "no drift"
    # partial write: state changed, projection not (crash between the two writes)
    state = next((e.tmp / "xdg-config/skills-map").glob("state-*.json"))
    st = json.loads(state.read_text())
    st["overrides"]["baz"] = "user-invocable-only"
    state.write_text(json.dumps(st))
    assert "skillOverrides.baz" in e.run("status").stdout
    assert e.run("sync").returncode == 0
    assert e.run("status").stdout.strip() == "no drift"
    assert json.loads(e.target.read_text())["skillOverrides"]["baz"] == "user-invocable-only"


def test_wiped_projection_is_drift_and_sync_recreates(e: Env) -> None:
    assert e.run("set", "foo", "name-only").returncode == 0
    e.target.write_text('{"env": {"A": "1"}}\n')  # setup.sh SSOT copy drops skillOverrides
    assert "skillOverrides.foo" in e.run("status").stdout
    assert e.run("sync").returncode == 0
    assert json.loads(e.target.read_text())["skillOverrides"] == {"foo": "name-only"}


def test_projection_target_is_settings_json(e: Env, monkeypatch: pytest.MonkeyPatch) -> None:
    for k, v in e.env().items():
        monkeypatch.setenv(k, v)
    sm = load_engine()
    assert sm.settings_path().name == "settings.json"
    monkeypatch.setenv("SKILLS_MAP_SETTINGS", "settings.local.json")
    assert sm.settings_path().name == "settings.local.json"
    assert "custom settings" in sm.timing_note()


def test_custom_projection_does_not_claim_live_reload(e: Env) -> None:
    env = {**e.env(), "SKILLS_MAP_SETTINGS": "settings.local.json"}
    for args in (("set", "foo", "user-only"), ("apply", "--yes")):
        r = e.run(*args, env=env)
        assert r.returncode == 0, r.stderr
        assert "custom settings" in r.stdout
        assert "applies now" not in r.stdout


def test_project_rebuilds_wiped_projection_from_state(e: Env) -> None:
    assert e.run("project").returncode == 0  # no state yet: no-op, nothing created
    assert not list((e.tmp / "xdg-config").glob("**/state-*.json"))
    assert e.run("set", "foo", "off").returncode == 0
    e.target.write_text('{"env": {"A": "1"}}\n')
    r = e.run("project")
    assert r.returncode == 0 and "projected 1" in r.stdout, r.stderr
    assert json.loads(e.target.read_text()) == {"env": {"A": "1"}, "skillOverrides": {"foo": "off"}}
    r = e.run("project")
    assert r.returncode == 0 and r.stdout == ""  # up to date: silent, no rewrite


def test_first_run_imports_legacy_local_overrides(e: Env) -> None:
    e.local.write_text('{"skillOverrides": {"bar": "name-only"}}\n')
    assert e.listing()["bar"]["state"] == "name-only"
    assert e.run("sync").returncode == 0
    assert json.loads(e.target.read_text())["skillOverrides"] == {"bar": "name-only"}


def test_project_migrates_legacy_local_overrides_without_state(e: Env) -> None:
    e.local.write_text('{"skillOverrides": {"bar": "name-only"}}\n')  # upgrade: only setup.sh ran
    r = e.run("project")
    assert r.returncode == 0 and "projected 1" in r.stdout, r.stderr
    assert json.loads(e.target.read_text())["skillOverrides"] == {"bar": "name-only"}


def test_empty_settings_overrides_do_not_revive_legacy(e: Env) -> None:
    e.target.write_text('{"skillOverrides": {}}\n')
    e.local.write_text('{"skillOverrides": {"bar": "name-only"}}\n')
    assert e.listing()["bar"]["state"] == "on"


def test_no_transcripts_refuses_recommend(e: Env) -> None:
    for f in (e.cfg / "projects/p").iterdir():
        f.unlink()
    (e.cfg / "projects/p").rmdir()
    (e.cfg / "projects").rmdir()
    r = e.run("recommend", "--refresh")
    assert r.returncode == 1 and "no usage evidence" in r.stderr


def test_empty_transcript_dir_is_no_evidence(e: Env) -> None:
    for f in (e.cfg / "projects/p").iterdir():
        f.unlink()
    r = e.run("apply", "--yes")
    assert r.returncode == 1 and "no usage evidence" in r.stderr
    assert "skillOverrides" not in json.loads(e.target.read_text())


def test_same_plugin_name_from_two_marketplaces_stays_distinct(e: Env) -> None:
    db = json.loads(e.db.read_text())
    db.append({"id": "p1@other", "enabled": True, "installPath": db[0]["installPath"]})
    e.db.write_text(json.dumps(db))
    rows = e.listing()
    assert {"p1@m:x", "p1@other:x"} <= set(rows)
    assert e.run("plugin", "p1@other", "off", "--yes", "--force").returncode == 0
    assert [p["enabled"] for p in json.loads(e.db.read_text())] == [True, True, False]


def test_missing_claude_cli_keeps_flat_skills(e: Env) -> None:
    e.claude.unlink()
    rows = e.listing()
    assert "foo" in rows and "p1:x" not in rows
    assert e.run("plugin", "p1", "off").returncode == 1


def test_store_merge_dedupes_and_skips_scanned_window(e: Env) -> None:
    now = time.time()
    store = e.tmp / "store.json"
    rec = {"skill": "baz", "source": "user", "ts": (now + 60) * 1000}
    store.write_text(json.dumps([rec, rec, {"skill": "baz", "source": "user", "ts": (now - 3600) * 1000}]))
    r = e.run("list", "--json", "--refresh", "--with-store", str(store))
    rows = {s["name"]: s for s in json.loads(r.stdout)["skills"]}
    assert rows["baz"]["uses"] == 1


def test_store_from_socket_stdin_as_the_mods_pane_passes_it(e: Env) -> None:
    rec = {"skill": "baz", "source": "userSettings", "ts": (time.time() + 60) * 1000}
    writer, reader = socket.socketpair()
    with writer, reader:
        writer.sendall(json.dumps([rec]).encode())
        writer.shutdown(socket.SHUT_WR)
        r = subprocess.run(
            [sys.executable, "-I", str(ENGINE), "list", "--json", "--refresh", "--with-store", "-"],
            stdin=reader,
            capture_output=True,
            text=True,
            env=e.env(),
            cwd=e.tmp,
            check=False,
        )
        assert r.returncode == 0, r.stderr
        assert {s["name"]: s for s in json.loads(r.stdout)["skills"]}["baz"]["uses"] == 1


def test_invalid_store_warns(e: Env) -> None:
    store = e.tmp / "bad-store.json"
    store.write_text("{}")
    r = e.run("list", "--json", "--with-store", str(store))
    assert r.returncode == 0
    assert "unreadable: transcript counts only" in r.stderr


def test_frontmatter_skips_comments_and_folds_blocks() -> None:
    sm = load_engine()
    fm = sm.frontmatter("---\nname: wave  # trailing\n# note: x\ndescription: >-\n  one\n  two\n---\nbody")
    assert fm == {"name": "wave", "description": "one two"}


def load_engine() -> ModuleType:
    spec = importlib.util.spec_from_file_location("skills_map", ENGINE)
    assert spec and spec.loader
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def test_failed_projection_rolls_state_back(e: Env, monkeypatch: pytest.MonkeyPatch) -> None:
    for k, v in e.env().items():
        monkeypatch.setenv(k, v)
    sm = load_engine()
    old = {"version": 1, "overrides": {"foo": "on"}, "plugins": {}}
    sm.save_state(old)

    def boom(*_: object, **__: object) -> None:
        raise sm.Refused("disk full")

    monkeypatch.setattr(sm, "write_overrides", boom)
    with pytest.raises(sm.Refused):
        sm.commit({"version": 1, "overrides": {"foo": "off"}, "plugins": {}}, old)
    assert json.loads(sm.state_path().read_text()) == old


def test_concurrent_writer_wins_with_exit_3(e: Env, monkeypatch: pytest.MonkeyPatch) -> None:
    for k, v in e.env().items():
        monkeypatch.setenv(k, v)
    sm = load_engine()
    n = {"i": 0}

    def other_writer(p: Path) -> None:
        n["i"] += 1
        p.write_text(json.dumps({"model": f"changed-{n['i']}"}))

    monkeypatch.setattr(sm, "before_replace", other_writer)
    with pytest.raises(sm.Refused) as exc:
        sm.write_overrides({"foo": "name-only"})
    assert exc.value.code == 3
    assert n["i"] == 3  # first try + 2 retries
    assert json.loads(e.target.read_text()) == {"model": "changed-3"}


# --- account resolution without CLAUDE_CONFIG_DIR (#2467) -----------------------


def accounts(home: Path, *names: str) -> None:
    for n in names:
        (home / n).mkdir(parents=True, exist_ok=True)
        (home / n / "settings.json").write_text("{}\n")


def no_cfg_env(e: Env) -> dict[str, str]:
    env = e.env()
    del env["CLAUDE_CONFIG_DIR"]
    return env


def test_account_candidates_skip_shared_backups_and_files(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setenv("HOME", str(tmp_path))
    accounts(tmp_path, ".claude", ".claude-work", ".claude-shared", ".claude-backups")
    (tmp_path / ".claude-nosettings").mkdir()  # no settings.json: not an account
    (tmp_path / ".claude.json").write_text("{}")
    (tmp_path / ".claude.json.backup").write_text("{}")
    sm = load_engine()
    assert sm.account_candidates() == [tmp_path / ".claude", tmp_path / ".claude-work"]


def test_default_account_has_the_newest_transcript(tmp_path: Path) -> None:
    accounts(tmp_path, ".claude", ".claude-personal", ".claude-work")
    for n, age in ((".claude", 300), (".claude-work", 10), (".claude-personal", 100)):
        f = tmp_path / n / "projects/p/s.jsonl"
        f.parent.mkdir(parents=True)
        f.write_text("{}\n")
        os.utime(f, (time.time() - age, time.time() - age))
    sm = load_engine()
    cands = sorted(tmp_path.glob(".claude*"))
    assert sm.default_account(cands) == tmp_path / ".claude-work"
    assert sm.default_account([tmp_path / ".claude-personal", tmp_path / ".claude"]) == tmp_path / ".claude-personal"


def test_picker_enter_takes_default_and_number_picks(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    accounts(tmp_path, ".claude", ".claude-work")
    f = tmp_path / ".claude-work/projects/p/s.jsonl"
    f.parent.mkdir(parents=True)
    f.write_text("{}\n")
    sm = load_engine()
    cands = [tmp_path / ".claude", tmp_path / ".claude-work"]
    answers = iter(["", "9", "1"])
    monkeypatch.setattr("builtins.input", lambda _="": next(answers))
    assert sm.pick_account(cands) == tmp_path / ".claude-work"
    assert sm.pick_account(cands) == tmp_path / ".claude"  # out-of-range "9" re-asks, then "1"


def test_picker_eof_refuses_instead_of_defaulting(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    accounts(tmp_path, ".claude", ".claude-work")
    sm = load_engine()

    def eof(_: str = "") -> str:
        raise EOFError

    monkeypatch.setattr("builtins.input", eof)
    with pytest.raises(sm.Refused):
        sm.pick_account([tmp_path / ".claude", tmp_path / ".claude-work"])


def test_default_account_without_any_transcript_is_the_first(tmp_path: Path) -> None:
    accounts(tmp_path, ".claude", ".claude-work")
    sm = load_engine()
    assert sm.default_account([tmp_path / ".claude", tmp_path / ".claude-work"]) == tmp_path / ".claude"


def test_symlinked_alias_counts_once(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setenv("HOME", str(tmp_path))
    accounts(tmp_path, ".claude-work")
    (tmp_path / ".claude").symlink_to(tmp_path / ".claude-work")
    sm = load_engine()
    assert sm.account_candidates() == [tmp_path / ".claude"]


def test_tty_picks_account_and_keeps_stdout_clean(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch, capsys: pytest.CaptureFixture[str]
) -> None:
    monkeypatch.setenv("HOME", str(tmp_path))
    monkeypatch.delenv("CLAUDE_CONFIG_DIR", raising=False)
    accounts(tmp_path, ".claude", ".claude-work")
    sm = load_engine()
    monkeypatch.setattr(sm.sys.stdin, "isatty", lambda: True)
    monkeypatch.setattr(sm.sys.stdout, "isatty", lambda: True)
    monkeypatch.setattr("builtins.input", lambda _="": "2")
    sm.resolve_account()
    assert os.environ["CLAUDE_CONFIG_DIR"] == str(tmp_path / ".claude-work")
    out = capsys.readouterr()
    assert out.out == "" and ".claude-work" in out.err


def test_non_tty_multi_account_warns_once_and_reads_default_claude(e: Env) -> None:
    accounts(e.home, ".claude", ".claude-work", ".claude-shared")
    r = e.run("list", "--json", "--refresh", env=no_cfg_env(e))
    assert r.returncode == 0, r.stderr
    warns = [ln for ln in r.stderr.splitlines() if "CLAUDE_CONFIG_DIR" in ln]  # other lines: e.g. "no transcript"
    assert len(warns) == 1 and ".claude-work" in warns[0]
    names = {s["name"] for s in json.loads(r.stdout)["skills"]}
    assert "decoy" in names and "foo" not in names


def test_non_tty_write_refuses_when_default_claude_is_not_an_account(e: Env) -> None:
    accounts(e.home, ".claude-work", ".claude-personal")  # ~/.claude has no settings.json
    before = digest(*sorted(p for p in e.home.rglob("*") if p.is_file()))
    r = e.run("set", "decoy", "off", env=no_cfg_env(e))
    assert r.returncode == 1 and "set it" in r.stderr
    assert digest(*sorted(p for p in e.home.rglob("*") if p.is_file())) == before
    r = e.run("list", env=no_cfg_env(e))  # reads still fall back, with the warning
    assert r.returncode == 0 and "not an account" in r.stderr


def test_single_candidate_is_used_silently(e: Env) -> None:
    shutil.rmtree(e.home / ".claude")
    accounts(e.home, ".claude-work")
    skill(e.home / ".claude-work/skills/solo", "solo", "only account")
    r = e.run("list", env=no_cfg_env(e))
    assert r.returncode == 0, r.stderr
    assert "CLAUDE_CONFIG_DIR" not in r.stderr
    assert "solo" in r.stdout


def test_table_header_names_the_account(e: Env) -> None:
    r = e.run("list")
    assert r.returncode == 0, r.stderr
    assert str(e.cfg) in r.stdout.splitlines()[0]


def test_project_adopts_settings_only_keys_instead_of_dropping(e: Env) -> None:
    # #2: a hand edit to settings.json used to vanish on the next SessionStart 'project'.
    assert e.run("set", "foo", "off").returncode == 0
    e.target.write_text('{"skillOverrides": {"foo": "on", "bar": "name-only", "p1:x": "name-only", "junk": 7}}\n')
    r = e.run("project")
    assert r.returncode == 0, r.stderr
    assert "adopted 2" in r.stderr and "bar" in r.stderr and "p1:x" in r.stderr
    ov = json.loads(e.target.read_text())["skillOverrides"]
    assert ov == {"bar": "name-only", "foo": "off", "p1:x": "name-only"}  # state wins on foo
    state = json.loads(next((e.tmp / "xdg-config/skills-map").glob("state-*.json")).read_text())
    assert state["overrides"]["p1:x"] == "name-only"
    r = e.run("project")
    assert r.returncode == 0 and r.stdout == "" and "adopted" not in r.stderr  # now silent


def test_status_shows_no_effect_overrides_and_forget_clears_them(e: Env) -> None:
    assert e.run("set", "foo", "name-only").returncode == 0
    e.target.write_text('{"skillOverrides": {"foo": "name-only", "p1:x": "off", "gone": "off"}}\n')
    assert e.run("project").returncode == 0  # adopts p1:x and gone
    r = e.run("status")
    assert r.returncode == 0, r.stderr
    assert r.stdout.startswith("no drift")  # adopted keys are not drift
    assert "skillOverrides.p1:x: plugin skill key" in r.stdout
    assert "skillOverrides.gone: no skill gone" in r.stdout
    assert "foo" not in r.stdout.split("overrides to check", 1)[1]
    j = json.loads(e.run("status", "--json").stdout)
    assert j["drift"] == [] and len(j["stale"]) == 2
    assert len(json.loads(e.run("list", "--json").stdout)["stale"]) == 2
    assert e.run("sync").returncode == 0  # stale keys never make sync fail
    r = e.run("forget", "p1:x", "gone")
    assert r.returncode == 0 and "forgot 2" in r.stdout, r.stderr
    assert json.loads(e.target.read_text())["skillOverrides"] == {"foo": "name-only"}
    assert "overrides to check" not in e.run("status").stdout
    r = e.run("forget", "nope")
    assert r.returncode == 2 and "no saved override: nope" in r.stderr
    assert e.run("set", "bar", "off").returncode == 0
    r = e.run("forget", "bar", "bar")  # duplicate key: no KeyError traceback
    assert r.returncode == 0 and "forgot 1" in r.stdout, r.stderr


def test_reads_never_adopt_and_status_shows_settings_only_key_as_drift(e: Env) -> None:
    assert e.run("set", "foo", "off").returncode == 0
    e.target.write_text('{"skillOverrides": {"foo": "off", "bar": "name-only"}}\n')
    state = next((e.tmp / "xdg-config/skills-map").glob("state-*.json"))
    before = digest(state, e.target)
    for args in (("list",), ("list", "--json"), ("status",), ("status", "--json"), ("recommend",)):
        r = e.run(*args)
        assert r.returncode == 0 and "adopted" not in r.stderr, (args, r.stderr)
    assert digest(state, e.target) == before
    assert "skillOverrides.bar: settings=name-only state=None" in e.run("status").stdout
    assert e.run("sync").returncode == 0  # sync: state wins, drops the settings-only key
    assert json.loads(e.target.read_text())["skillOverrides"] == {"foo": "off"}


def test_set_keeps_hand_added_key_and_forget_does_not_readopt(e: Env) -> None:
    assert e.run("set", "foo", "off").returncode == 0
    e.target.write_text('{"skillOverrides": {"foo": "off", "bar": "name-only"}}\n')
    r = e.run("set", "baz", "off")  # a write between the hand edit and the next project
    assert r.returncode == 0 and "adopted 1" in r.stderr, r.stderr
    assert json.loads(e.target.read_text())["skillOverrides"] == {"bar": "name-only", "baz": "off", "foo": "off"}
    r = e.run("set", "foo", "on")  # the key this command changes is not reported as "state wins"
    assert r.returncode == 0 and "state wins" not in r.stderr, r.stderr
    r = e.run("forget", "bar")
    assert r.returncode == 0 and "adopted" not in r.stderr, r.stderr
    assert "bar" not in json.loads(e.target.read_text())["skillOverrides"]


def test_project_adopts_alias_warns_on_unknown_and_on_reverted_value(e: Env) -> None:
    assert e.run("set", "foo", "off").returncode == 0
    e.target.write_text('{"skillOverrides": {"foo": "on", "bar": "user-only", "junk": "hidden"}}\n')
    r = e.run("project")
    assert r.returncode == 0, r.stderr
    assert "unknown value" in r.stderr and "junk" in r.stderr and "bar" not in next(ln for ln in r.stderr.splitlines() if "state wins" in ln)
    assert "state wins" in r.stderr and "foo" in r.stderr
    assert json.loads(e.target.read_text())["skillOverrides"] == {"bar": "user-invocable-only", "foo": "off"}


def test_set_on_plugin_skill_explains_claude_code_ignores_it(e: Env) -> None:
    e.listing()
    r = e.run("set", "p1:x", "name-only")
    assert r.returncode == 2 and "ignores per-skill overrides" in r.stderr and "plugin p1 on|off" in r.stderr


def test_project_completes_an_interrupted_forget_instead_of_readopting(e: Env) -> None:
    assert e.run("set", "foo", "off").returncode == 0
    assert e.run("set", "bar", "off").returncode == 0
    # crash inside 'forget bar': state saved (with its pending removal), settings not yet rewritten
    state = next((e.tmp / "xdg-config/skills-map").glob("state-*.json"))
    st = json.loads(state.read_text())
    del st["overrides"]["bar"]
    st["pending_removal"] = ["bar"]
    state.write_text(json.dumps(st))
    r = e.run("project")
    assert r.returncode == 0 and "adopted" not in r.stderr, r.stderr
    assert json.loads(e.target.read_text())["skillOverrides"] == {"foo": "off"}
    assert "pending_removal" not in json.loads(state.read_text())
