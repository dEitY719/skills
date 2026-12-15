#!/usr/bin/env python3
"""PR·이슈에 eli5-comment 코멘트를 하나만 유지한다 — 처음이면 새로 달고, 다음부터는 같은 코멘트를 고친다.

    python3 <스킬 폴더>/scripts/comment.py --number 42 --key card --body-file body.md          # 미리 보기
    python3 <스킬 폴더>/scripts/comment.py --number 42 --key card --body-file body.md --post   # 실제 게시

- 본문 맨 위에 숨은 표지 `<!-- eli5-comment:<key> -->` 를 넣고, 같은 표지로 시작하는 코멘트를 찾아 고친다.
  표지를 본문 중간에 인용만 한 코멘트(리뷰 등)는 건드리지 않는다.
  그래서 다시 실행해도 코멘트가 늘어나지 않는다. PR 과 이슈는 같은 번호 체계라 --number 하나로 된다.
- 본문의 그림이 모두 커밋 고정 주소(blob/<sha>/<경로>?raw=true)이고 실제로 있는지 게시 전에 확인한다.
  브랜치 이름 주소나 임시 주소(PLACEHOLDER 등)가 있으면 미리 보기에서도 멈춘다.
- --post 가 없으면 아무것도 바꾸지 않고, 할 일과 본문만 보여 준다.
- --repin <sha>: 본문을 새로 받지 않고, 같은 --key 의 기존 코멘트에서 고정 주소의 SHA 만 <sha> 로 바꾼다.
  새 SHA 에 그 경로가 없으면 멈춘다. 머지 후 그림 주소를 base 에 닿는 머지 커밋으로 옮길 때 쓴다.

    python3 <스킬 폴더>/scripts/comment.py --number 42 --key card --repin <머지 커밋 SHA> --post
"""

from __future__ import annotations

import argparse
import json
import re
import subprocess
import sys
import tempfile
from pathlib import Path

IMG = re.compile(
    r"https://[^/\s\"')]+/([^/\s]+)/([^/\s]+)/blob/([0-9a-f]{7,40})/([^?\s\"')]+)"
)


def gh(*args: str) -> str:
    r = subprocess.run(["gh", *args], capture_output=True, text=True)
    if r.returncode != 0:
        raise SystemExit(f"gh {' '.join(args[:3])} 실패: {r.stderr.strip()[:300]}")
    return r.stdout


def default_repo() -> str:
    return gh(
        "repo", "view", "--json", "nameWithOwner", "--jq", ".nameWithOwner"
    ).strip()


# 본문의 그림 주소: <img src="..."> 와 ![...](...) 둘 다 본다.
SRC = re.compile(r"""<img\b[^>]*\bsrc=["']([^"']+)["']|!\[[^\]]*\]\(([^)\s]+)""", re.I)


def check_images(body: str) -> list[str]:
    """그림마다 커밋 고정 주소인지, 그 커밋에 파일이 실제로 있는지 본다. 문제 목록을 돌려준다."""
    problems = []
    for m in SRC.finditer(body):
        url = m.group(1) or m.group(2)
        pinned = IMG.match(url)
        if not pinned:
            problems.append(
                f"커밋 고정 주소(…/blob/<커밋 SHA>/…?raw=true)가 아님: {url}"
            )
            continue
        owner, repo, sha, path = pinned.groups()
        r = subprocess.run(
            [
                "gh",
                "api",
                f"repos/{owner}/{repo}/contents/{path}?ref={sha}",
                "--jq",
                ".size",
            ],
            capture_output=True,
            text=True,
        )
        if r.returncode != 0:
            problems.append(f"저장소에 없음: {owner}/{repo}@{sha[:9]}:{path}")
    return problems


def repin(body: str, sha: str, repo: str) -> str:
    """이 저장소(repo) 의 고정 주소 SHA 만 sha 로 바꾼다. 다른 저장소 주소·경로·쿼리·나머지 글은 그대로 둔다."""
    def swap(m: re.Match) -> str:
        url = m.group(0)
        p = IMG.match(url)
        if not p or f"{p.group(1)}/{p.group(2)}".lower() != repo.lower():
            return url
        return url[: p.start(3)] + sha + url[p.end(3) :]

    return re.sub(r"https://[^\s\"')]+", swap, body)


def find_comment(repo: str, number: int, marker: str) -> dict | None:
    out = gh(
        "api",
        "--paginate",
        f"repos/{repo}/issues/{number}/comments",
        "--jq",
        ".[] | {id, html_url, body}",
    )
    for line in out.splitlines():
        if not line.strip():
            continue
        c = json.loads(line)
        # 게시 경로가 표지를 맨 앞에 붙인다 — 본문 중간에 인용된 표지는 카드가 아니다 (skills#17).
        if (c.get("body") or "").lstrip().startswith(marker):
            return c
    return None


def main() -> None:
    ap = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter
    )
    ap.add_argument("--repo", help="OWNER/REPO (기본값: 현재 저장소)")
    ap.add_argument("--number", type=int, required=True, help="PR 또는 이슈 번호")
    ap.add_argument(
        "--key",
        required=True,
        help="이 코멘트의 이름(예: card, overview). 같은 key 는 같은 코멘트",
    )
    src = ap.add_mutually_exclusive_group(required=True)
    src.add_argument("--body-file", type=Path)
    src.add_argument(
        "--repin",
        metavar="SHA",
        help="기존 --key 코멘트의 고정 주소 SHA 만 이 커밋으로 바꾼다(새 SHA 에 경로가 없으면 멈춤)",
    )
    ap.add_argument(
        "--post", action="store_true", help="실제로 게시한다(없으면 미리 보기만)"
    )
    a = ap.parse_args()

    if not re.fullmatch(r"[A-Za-z0-9_.-]+", a.key):
        raise SystemExit("--key 는 영문·숫자·._- 만 씁니다")
    if a.repin and not re.fullmatch(r"[0-9a-f]{7,40}", a.repin):
        raise SystemExit("--repin 은 커밋 SHA(16진수 7~40자)만 받습니다")
    repo = a.repo or default_repo()
    marker = f"<!-- eli5-comment:{a.key} -->"
    existing = find_comment(repo, a.number, marker)
    if a.repin:
        if not existing:
            raise SystemExit(
                f"--repin: {repo}#{a.number} 에 {marker} 코멘트가 없습니다 — 먼저 --body-file 로 게시하세요"
            )
        old = (existing.get("body") or "").strip()
        ours = [
            p
            for m in SRC.finditer(old)
            if (p := IMG.match(m.group(1) or m.group(2)))
            and f"{p.group(1)}/{p.group(2)}".lower() == repo.lower()
        ]
        if not ours:
            raise SystemExit(f"--repin: 코멘트에 {repo} 의 커밋 고정 그림 주소가 없습니다")
        body = repin(old, a.repin, repo)
    else:
        body = a.body_file.read_text(encoding="utf-8").strip()
        if not body.startswith(marker):
            body = f"{marker}\n{body}"

    problems = check_images(body)
    if problems:
        print(
            "본문 그림에 문제가 있어 멈춥니다 — publish_assets.sh 가 출력한 주소를 쓰세요:",
            file=sys.stderr,
        )
        for m in problems:
            print(f"  - {m}", file=sys.stderr)
        raise SystemExit(1)

    action = (
        f"고침 {existing['html_url']}" if existing else f"새로 닮 {repo}#{a.number}"
    )
    if not a.post:
        print(
            f"[미리 보기] {action}\n----\n{body}\n----\n게시하려면 --post 를 붙여 다시 실행하세요."
        )
        return

    with tempfile.NamedTemporaryFile(
        "w", suffix=".md", delete=False, encoding="utf-8"
    ) as f:
        f.write(body)
        path = f.name
    try:
        if existing:
            url = gh(
                "api",
                "-X",
                "PATCH",
                f"repos/{repo}/issues/comments/{existing['id']}",
                "-F",
                f"body=@{path}",
                "--jq",
                ".html_url",
            )
        else:
            url = gh(
                "api",
                "-X",
                "POST",
                f"repos/{repo}/issues/{a.number}/comments",
                "-F",
                f"body=@{path}",
                "--jq",
                ".html_url",
            )
    finally:
        Path(path).unlink(missing_ok=True)
    print(url.strip())


if __name__ == "__main__":
    main()