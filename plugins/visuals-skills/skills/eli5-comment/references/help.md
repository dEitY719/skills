# visuals:eli5-comment

PR, 이슈, 상위 이슈를 1200px 그림 장으로 설명하고 GitHub 코멘트 하나로 남긴다.
게시 전에는 미리 보기를 보여 주고 확인을 받는다.

## Usage

```
/visuals:eli5-comment [<대상>]
/visuals:eli5-comment -h | --help | help
```

| Option | Description | Default |
|--------|-------------|---------|
| `<대상>` | PR 번호, 이슈 번호, 또는 그 URL. 상위 이슈면 연결된 PR까지 읽는다 | 현재 브랜치의 PR. 없으면 사용자에게 묻는다 |
| `-h`, `--help`, `help` | 이 도움말을 출력하고 멈춘다 | - |

## Usage examples

```
/visuals:eli5-comment 42
/visuals:eli5-comment https://<git-host>/<owner>/<repo>/pull/42
/visuals:eli5-comment
/visuals:eli5-comment 42 올려 줘
```

- `42`: 그림을 만들고 미리 보기를 보여 준다. 확인하면 게시한다.
- URL: 번호 대신 주소로 대상을 지정한다.
- 인자 없음: 현재 브랜치의 PR을 설명한다.
- `올려 줘`: 게시 확인을 생략하고 바로 올린다.

## 스크립트 옵션 (자동화용)

| 명령 | 하는 일 |
|------|---------|
| `publish_assets.sh pr-assets/<주제> <주제> <png...>` | 그림 전용 브랜치에 올리고 커밋 고정 주소를 출력한다 (기본) |
| `publish_assets.sh --in-repo docs/pr-assets <png...>` | 지금 PR 브랜치의 `docs/pr-assets/`에 커밋·push하고 head 커밋 고정 주소를 출력한다. 머지 뒤에도 그림이 남는다 |
| `comment.py --number <PR> --key card --repin <sha> [--post]` | 기존 코멘트의 고정 주소 SHA만 `<sha>`(보통 머지 커밋)로 바꾼다. 새 SHA에 경로가 없으면 멈춘다 |

자세한 순서: [publish.md](publish.md). `gh-flow:wave`는 PR마다 이 두 옵션을 쓴다.

자연어로도 요청한다: "PR에 그림으로 쉽게 설명 달아줘".

## 필요한 것

`gh` 로그인, Python 3, Node 18+, `playwright`(Chromium).
