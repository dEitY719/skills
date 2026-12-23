#!/usr/bin/env python3
"""eli5-comment 그림 장(sheet)을 JSON 명세에서 HTML 로 만든다. 표준 라이브러리만 쓴다.

    python3 <스킬 폴더>/scripts/build_sheets.py SPEC.json OUT.html

명세 형식은 references/spec.md 에 있다. 장마다 <div class="sheet" id="<id>"> 하나가 되고,
render_png.mjs 가 장마다 PNG 한 장을 찍는다. 스크린샷 경로는 명세 파일 위치 기준이다.
"""

from __future__ import annotations

import base64
import html
import json
import mimetypes
import re
import sys
from pathlib import Path
from typing import Any

CSS = """
*{box-sizing:border-box;margin:0}
body{background:#eef1f5;font-family:"Pretendard","Noto Sans KR","Noto Sans CJK KR","NanumSquareRound","NanumGothic","Malgun Gothic","Apple SD Gothic Neo",sans-serif;color:#16181d}
.sheet{width:1200px;padding:34px 38px 36px;background:#fff;display:grid;gap:20px}
.sheet+.sheet{margin-top:24px}
.kicker{display:flex;justify-content:space-between;align-items:center;gap:16px}
.tag{font-size:14px;font-weight:800;color:#1d4ed8;background:#dbeafe;padding:7px 12px;border-radius:999px;white-space:nowrap}
.page{font-size:14px;font-weight:700;color:#5a606b;text-align:right}
h1{font-size:34px;font-weight:800;line-height:1.25;letter-spacing:-.5px}
h1 small{display:block;font-size:19px;font-weight:600;color:#5a606b;margin-top:8px;letter-spacing:0}
h2{font-size:22px;font-weight:800;margin-bottom:10px}
b{font-weight:800}
code{font-family:"D2Coding","NanumGothicCoding",ui-monospace,monospace;font-size:.88em;background:#f1f3f6;border-radius:6px;padding:1px 6px}
.ref{display:inline-flex;align-items:center;gap:5px;font-size:14px;font-weight:700;color:#1e3a8a;background:#eef4ff;border:1px solid #c7d7fe;border-radius:999px;padding:3px 9px 3px 3px;margin:2px 4px 2px 0;white-space:nowrap}
.ref.plain{padding:3px 9px}
.ref b{display:grid;place-items:center;width:22px;height:22px;border-radius:50%;background:#1d4ed8;color:#fff;font-size:12px}
.mk{display:grid;place-items:center;width:34px;height:34px;border-radius:50%;background:#e11d48;color:#fff;font-weight:800;font-size:18px;box-shadow:0 0 0 3px #fff,0 2px 6px rgba(0,0,0,.35)}
/* 화면 지도 */
.map{display:grid;gap:26px;align-items:start}
.shotbox{position:relative;border:1px solid #d5dbe5;border-radius:14px;overflow:hidden;background:#f4f7fb}
.shotbox img{position:absolute;left:0}
.shotbox .mk{position:absolute}
.legend{display:grid;gap:12px}
.lg{display:grid;grid-template-columns:34px 1fr;gap:12px;align-items:start}
.lg .t{font-size:19px;font-weight:800;line-height:1.3}
.lg .d{font-size:16px;color:#3b4150;line-height:1.45;margin:3px 0 4px}
.hidden{font-size:15px;color:#5a606b;background:#f6f7f9;border-radius:10px;padding:10px 12px;line-height:1.5}
.thumbs{display:grid;gap:16px}
.tb{border:1px solid #d5dbe5;border-radius:14px;overflow:hidden;background:#fff}
.tb .pic{height:196px;background-repeat:no-repeat;border-bottom:1px solid #e3e7ee}
.tb .cap{padding:12px 14px}
.tb .cap .t{font-size:18px;font-weight:800}
.tb .cap .d{font-size:15px;color:#3b4150;line-height:1.45;margin:4px 0 6px}
/* 층 */
.two{display:grid;grid-template-columns:1fr 400px;gap:26px;align-items:start}
.band{border-radius:14px;padding:12px 14px 6px;margin-bottom:12px}
.band h3{font-size:16px;font-weight:800;margin-bottom:6px;display:flex;justify-content:space-between;gap:10px}
.band h3 span{font-weight:600;color:#5a606b;font-size:14px}
.tone-base{background:#fef3c7}.tone-server{background:#e8f0fe}.tone-web{background:#e3f7ea}.tone-other{background:#f3f0ff}
.row{display:grid;grid-template-columns:34px 112px 1fr auto;gap:10px;align-items:center;padding:7px 0;border-top:1px solid rgba(0,0,0,.06)}
.band h3+.row{border-top:0}
.num{display:grid;place-items:center;width:30px;height:30px;border-radius:50%;background:#16181d;color:#fff;font-weight:800;font-size:15px}
.ids{font-size:13px;font-weight:700;color:#5a606b;line-height:1.3}
.what{font-size:16.5px;font-weight:700;line-height:1.35}
.what i{display:block;font-style:normal;font-weight:500;font-size:14px;color:#4b5263;margin-top:2px}
.where{font-size:13px;font-weight:800;padding:4px 9px;border-radius:8px;background:#fff;color:#334155;white-space:nowrap;border:1px solid rgba(0,0,0,.08)}
.side{display:grid;gap:14px}
.box{border:1px solid #d5dbe5;border-radius:14px;padding:16px 18px}
.box h2{font-size:20px}
.callout{font-size:15.5px;line-height:1.6;color:#24324a;background:#f1f5ff;border-radius:12px;padding:12px 14px}
.rule{display:grid;grid-template-columns:28px 1fr;gap:10px;padding:8px 0;border-top:1px solid #edf0f4}
.box h2+.rule{border-top:0}
.rule .k{display:grid;place-items:center;width:26px;height:26px;border-radius:8px;background:#16181d;color:#fff;font-weight:800;font-size:14px}
.rule .t{font-size:16.5px;font-weight:800;line-height:1.35}
.rule .d{font-size:14.5px;color:#3b4150;line-height:1.45;margin-top:2px}
/* 확인·다음 할 일 */
.tiles{display:grid;gap:12px}
.tile{border-radius:14px;background:#ecfdf3;border:1px solid #bbe7cb;padding:14px}
.tile .big{font-size:26px;font-weight:800;color:#15803d;line-height:1.1}
.tile .t{font-size:15.5px;font-weight:800;margin-top:6px}
.tile .d{font-size:14px;color:#3b4150;line-height:1.45;margin-top:4px}
.steps{display:grid;gap:14px}
.step{border:1px solid #d5dbe5;border-radius:14px;padding:16px}
.step .h{display:flex;gap:10px;align-items:center;margin-bottom:10px}
.step .h b{display:grid;place-items:center;width:34px;height:34px;border-radius:50%;background:#1d4ed8;color:#fff;font-size:18px;font-weight:800;flex:none}
.step .h span{font-size:20px;font-weight:800;line-height:1.25}
.item{padding:8px 0;border-top:1px solid #edf0f4}
.step .h+.item,.col h3+.item{border-top:0}
.item .t{font-size:16px;font-weight:800;line-height:1.35}
.item .d{font-size:14.5px;color:#3b4150;line-height:1.45;margin-top:2px}
.warnbox{background:#fff1f2;border:1px solid #fecdd3;border-radius:14px;padding:14px 16px}
.warnbox h2{color:#b91c1c;font-size:18px;margin-bottom:6px}
.warnbox li{font-size:15.5px;line-height:1.55;margin-left:20px}
/* 전·후 */
.ba{display:grid;grid-template-columns:1fr 56px 1fr;align-items:stretch}
.ba .arrow{display:grid;place-items:center;font-size:30px;font-weight:800;color:#5a606b}
.col{border-radius:14px;padding:14px 16px}
.col h3{font-size:18px;font-weight:800;margin-bottom:6px}
.col.before{background:#fff4e6;border:1px solid #fed7aa}.col.before h3{color:#c2410c}
.col.after{background:#ecfdf3;border:1px solid #bbe7cb}.col.after h3{color:#15803d}
.col .item{border-top-color:rgba(0,0,0,.07)}
/* 리뷰 때 정할 것 */
.decide{background:#fffbeb;border:1px solid #fde68a;border-radius:14px;padding:14px 16px}
.decide h2{color:#92400e;font-size:18px;margin-bottom:2px}
.decide h2+.item{border-top:0}
/* 용어 */
.terms{background:#f6f7f9;border-radius:12px;padding:10px 14px;font-size:14.5px;line-height:1.65;color:#3b4150}
.terms .h{font-weight:800;color:#16181d;margin-right:8px}
.terms .tm{display:inline-block;margin-right:16px}
.terms .tm b{color:#16181d}
/* 화면 전·후 */
.cmp{display:grid;grid-template-columns:1fr 1fr;gap:20px;align-items:start}
.cmp .side-h{display:flex;align-items:center;gap:10px;margin-bottom:8px;font-size:15px;color:#4b5263;font-weight:600}
.pill{font-size:15px;font-weight:800;padding:5px 12px;border-radius:999px}
.pill.before{background:#fff4e6;color:#c2410c;border:1px solid #fed7aa}.pill.after{background:#ecfdf3;color:#15803d;border:1px solid #bbe7cb}
.notes{display:grid;grid-template-columns:1fr 1fr;gap:12px 24px}
/* 흐름 전·후(백엔드) */
.flow{display:grid;gap:16px}
.lane{display:grid;grid-template-columns:64px 1fr;gap:12px;align-items:center}
.lane .lb{font-weight:800;font-size:17px;padding:10px 0;border-radius:12px;text-align:center}
.lane.before .lb{background:#fff4e6;color:#c2410c}.lane.after .lb{background:#ecfdf3;color:#15803d}.lane.plain .lb{background:#f1f3f6;color:#334155}
.srow{display:flex;align-items:stretch;flex-wrap:wrap;row-gap:14px}
.st{flex:1 1 0;min-width:140px;border:2px solid #d5dbe5;border-radius:12px;padding:12px 12px 10px;background:#fff;position:relative}
.st .t{font-size:16px;font-weight:800;line-height:1.3}
.st .d{font-size:13.5px;color:#4b5263;margin-top:4px;line-height:1.4}
.st .badge{position:absolute;top:-11px;left:10px;font-size:12px;font-weight:800;padding:2px 8px;border-radius:999px;color:#fff}
.st .mk{position:absolute;top:-14px;right:-10px;width:28px;height:28px;font-size:15px}
.st.changed{border-color:#2563eb;background:#eff6ff}.st.changed .badge{background:#2563eb}
.st.new{border-color:#16a34a;background:#ecfdf3}.st.new .badge{background:#16a34a}
.st.removed{border-color:#ea580c;background:#fff4e6;border-style:dashed}.st.removed .badge{background:#ea580c}
.ar{display:grid;place-items:center;flex:none;width:34px;font-size:22px;font-weight:800;color:#64748b}
.ar small{display:block;font-size:11px;font-weight:700;color:#64748b;max-width:60px;text-align:center;line-height:1.2}
.states{display:flex;gap:14px;font-size:13.5px;font-weight:700;color:#4b5263}
.states span{display:inline-flex;align-items:center;gap:6px}
.states i{display:inline-block;width:14px;height:14px;border-radius:4px;border:2px solid}
"""

INLINE = re.compile(r"\*\*(.+?)\*\*|`([^`]+)`")


def fmt(text: Any) -> str:
    """HTML 이스케이프 후 **굵게** · `코드` 만 살린다. 명세에 생 HTML 을 넣지 않게 한다."""
    if text is None:
        return ""
    out, pos = [], 0
    s = str(text)
    for m in INLINE.finditer(s):
        out.append(html.escape(s[pos : m.start()]))
        if m.group(1) is not None:
            out.append(f"<b>{html.escape(m.group(1))}</b>")
        else:
            out.append(f"<code>{html.escape(m.group(2))}</code>")
        pos = m.end()
    out.append(html.escape(s[pos:]))
    return "".join(out).replace("\n", "<br>")


class Ctx:
    def __init__(self, spec: dict, base: Path) -> None:
        self.base = base
        refs = spec.get("refs") or {}
        self.order = [str(x) for x in refs.get("order", [])]
        self.pos = {n: i for i, n in enumerate(self.order, 1)}
        self._cache: dict[str, str] = {}

    def img(self, path: str) -> str:
        if path not in self._cache:
            p = (self.base / path).resolve()
            if not p.is_file():
                raise SystemExit(f"그림 파일이 없습니다: {p}")
            mime = mimetypes.guess_type(p.name)[0] or "image/png"
            self._cache[path] = (
                f"data:{mime};base64," + base64.b64encode(p.read_bytes()).decode()
            )
        return self._cache[path]

    def img_size(self, path: str) -> tuple[int, int]:
        p = (self.base / path).resolve()
        if not p.is_file():
            raise SystemExit(f"그림 파일이 없습니다: {p}")
        data = p.read_bytes()[:32]
        if data[:8] != b"\x89PNG\r\n\x1a\n":
            raise SystemExit(f"스크린샷은 PNG 만 받습니다(크기 계산용): {path}")
        return int.from_bytes(data[16:20], "big"), int.from_bytes(data[20:24], "big")

    def ref(self, r: Any) -> str:
        key = str(r)
        if key in self.pos:
            return f"<span class='ref'><b>{self.pos[key]}</b>#{html.escape(key)}</span>"
        label = key if not key.isdigit() else f"#{key}"
        return f"<span class='ref plain'>{html.escape(label)}</span>"

    def refs(self, xs: list | None) -> str:
        return "".join(self.ref(x) for x in (xs or []))


def head(sh: dict) -> str:
    sub = f"<small>{fmt(sh['sub'])}</small>" if sh.get("sub") else ""
    return (
        f"<div class='kicker'><span class='tag'>{fmt(sh.get('tag', ''))}</span>"
        f"<span class='page'>{fmt(sh.get('note', ''))}</span></div>"
        f"<h1>{fmt(sh['title'])}{sub}</h1>"
    )


def items(xs: list[dict] | None) -> str:
    return "".join(
        f"<div class='item'><div class='t'>{fmt(x.get('t'))}</div>"
        + (f"<div class='d'>{fmt(x['d'])}</div>" if x.get("d") else "")
        + "</div>"
        for x in (xs or [])
    )


def shot_with_markers(c: Ctx, sh: dict, width: int) -> str:
    """원본 픽셀 좌표(y, 선택 x)로 표시한 빨간 표지를 축소한 스크린샷 위에 얹는다."""
    img = sh["image"]
    w0, h0 = c.img_size(img)
    left = int(sh.get("crop_left", 0))
    right = int(sh.get("crop_right", w0))
    top = int(sh.get("crop_top", 0))
    bottom = int(sh.get("crop_bottom", h0))
    s = width / (right - left)
    height = int(sh.get("box_height") or (bottom - top) * s)
    marks = "".join(
        f"<div class='mk' style='top:{(m['y'] - top) * s - 17:.0f}px;"
        + (f"left:{(m['x'] - left) * s - 17:.0f}px" if "x" in m else "right:8px")
        + f"'>{fmt(m['key'])}</div>"
        for m in sh.get("markers", [])
    )
    return (
        f"<div class='shotbox' style='width:{width}px;height:{height}px'>"
        f"<img src='{c.img(img)}' style='width:{w0 * s:.0f}px;left:{-left * s:.0f}px;top:{-top * s:.0f}px'>{marks}</div>"
    )


def legend(c: Ctx, sh: dict) -> str:
    out = "".join(
        f"<div class='lg'><div class='mk'>{fmt(m['key'])}</div><div><div class='t'>{fmt(m.get('title'))}</div>"
        + (f"<div class='d'>{fmt(m['desc'])}</div>" if m.get("desc") else "")
        + f"{c.refs(m.get('refs'))}</div></div>"
        for m in sh.get("markers", [])
    )
    hid = sh.get("hidden")
    if hid:
        out += f"<div class='hidden'>{fmt(hid.get('text'))} {c.refs(hid.get('refs'))}</div>"
    return out


def thumbs(c: Ctx, sh: dict, total: int = 1124) -> str:
    ts = sh.get("thumbs") or []
    if not ts:
        return ""
    cols = len(ts)
    each = (total - 16 * (cols - 1)) / cols
    cards = []
    for t in ts:
        w0, _ = c.img_size(t["image"])
        cw = t.get("w", w0)
        sc = each / cw
        cards.append(
            f"<div class='tb'><div class='pic' style=\"background-image:url('{c.img(t['image'])}');"
            f'background-size:{w0 * sc:.0f}px auto;background-position:{-t.get("x", 0) * sc:.0f}px {-t.get("y", 0) * sc:.0f}px"></div>'
            f"<div class='cap'><div class='t'>{fmt(t.get('title'))}</div>"
            + (f"<div class='d'>{fmt(t['desc'])}</div>" if t.get("desc") else "")
            + f"{c.refs(t.get('refs'))}</div></div>"
        )
    title = f"<h2>{fmt(sh['thumbs_title'])}</h2>" if sh.get("thumbs_title") else ""
    return f"{title}<div class='thumbs' style='grid-template-columns:repeat({cols},1fr)'>{''.join(cards)}</div>"


def sheet_screen_map(c: Ctx, sh: dict) -> str:
    width = int(sh.get("shot_width", 600))
    return (
        head(sh)
        + f"<div class='map' style='grid-template-columns:{width}px 1fr'>{shot_with_markers(c, sh, width)}"
        f"<div class='legend'>{legend(c, sh)}</div></div>" + thumbs(c, sh)
    )


def sheet_layers(c: Ctx, sh: dict) -> str:
    bands = []
    for b in sh.get("bands", []):
        rows = "".join(
            f"<div class='row'><div class='num'>{fmt(r.get('n', ''))}</div>"
            f"<div class='ids'>{'<br>'.join(fmt(x) for x in r.get('ids', []))}</div>"
            f"<div class='what'>{fmt(r.get('title'))}"
            + (f"<i>{fmt(r['desc'])}</i>" if r.get("desc") else "")
            + "</div>"
            + (
                f"<div class='where'>{fmt(r['where'])}</div>"
                if r.get("where")
                else "<div></div>"
            )
            + "</div>"
            for r in b.get("rows", [])
        )
        note = f"<span>{fmt(b['note'])}</span>" if b.get("note") else ""
        bands.append(
            f"<div class='band tone-{b.get('tone', 'server')}'><h3>{fmt(b.get('title'))}{note}</h3>{rows}</div>"
        )
    side = []
    for box in sh.get("side", []):
        inner = ""
        if box.get("callout"):
            inner += (
                "<div class='callout'>"
                + "<br>".join(fmt(x) for x in box["callout"])
                + "</div>"
            )
        if box.get("rules"):
            inner += "".join(
                f"<div class='rule'><div class='k'>{i}</div><div><div class='t'>{fmt(r.get('t'))}</div>"
                + (f"<div class='d'>{fmt(r['d'])}</div>" if r.get("d") else "")
                + "</div></div>"
                for i, r in enumerate(box["rules"], 1)
            )
        side.append(f"<div class='box'><h2>{fmt(box.get('title'))}</h2>{inner}</div>")
    body = f"<div>{''.join(bands)}</div>"
    if side:
        return (
            head(sh)
            + f"<div class='two'>{body}<div class='side'>{''.join(side)}</div></div>"
        )
    return head(sh) + body


def tiles(sh: dict) -> str:
    ts = sh.get("tiles") or []
    if not ts:
        return ""
    title = f"<h2>{fmt(sh['tiles_title'])}</h2>" if sh.get("tiles_title") else ""
    cards = "".join(
        f"<div class='tile'><div class='big'>{fmt(t.get('big'))}</div><div class='t'>{fmt(t.get('title'))}</div>"
        + (f"<div class='d'>{fmt(t['desc'])}</div>" if t.get("desc") else "")
        + "</div>"
        for t in ts
    )
    return f"{title}<div class='tiles' style='grid-template-columns:repeat({len(ts)},1fr)'>{cards}</div>"


def warnbox(sh: dict) -> str:
    w = sh.get("unverified")
    if not w:
        return ""
    lis = "".join(f"<li>{fmt(x)}</li>" for x in w.get("items", []))
    return f"<div class='warnbox'><h2>{fmt(w.get('title', '확인하지 못한 것'))}</h2><ul>{lis}</ul></div>"


def sheet_checks_next(c: Ctx, sh: dict) -> str:
    steps = sh.get("steps") or []
    st = "".join(
        f"<div class='step'><div class='h'><b>{i}</b><span>{fmt(s.get('title'))}</span></div>{items(s.get('items'))}</div>"
        for i, s in enumerate(steps, 1)
    )
    steps_html = ""
    if steps:
        title = f"<h2>{fmt(sh['steps_title'])}</h2>" if sh.get("steps_title") else ""
        steps_html = f"{title}<div class='steps' style='grid-template-columns:repeat({len(steps)},1fr)'>{st}</div>"
    return head(sh) + tiles(sh) + steps_html + warnbox(sh)


def notes(c: Ctx, xs: list[dict] | None) -> str:
    """표지 설명(키 + 제목 + 설명 + 꼬리표). 화면 전·후와 흐름 그림이 같이 쓴다."""
    if not xs:
        return ""
    return "<div class='notes'>" + legend(c, {"markers": xs}) + "</div>"


def compare(c: Ctx, cmp: dict) -> str:
    """화면 전·후 스크린샷을 나란히 두고, 바뀐 곳에 같은 표지를 찍는다."""
    width = int(cmp.get("shot_width", 552))
    cols = []
    for side, label in (("before", "전"), ("after", "후")):
        part = cmp.get(side)
        if not part:
            cols.append("<div></div>")
            continue
        cap = f"<span>{fmt(part['caption'])}</span>" if part.get("caption") else ""
        cols.append(
            f"<div><div class='side-h'><span class='pill {side}'>{fmt(part.get('label', label))}</span>{cap}</div>"
            f"{shot_with_markers(c, part, width)}</div>"
        )
    title = f"<h2>{fmt(cmp['title'])}</h2>" if cmp.get("title") else ""
    return f"{title}<div class='cmp'>{''.join(cols)}</div>{notes(c, cmp.get('notes'))}"


STATE_LABEL = {"changed": "바뀜", "new": "새로", "removed": "없앰"}


def flow(c: Ctx, fl: dict) -> str:
    """백엔드 처리 흐름을 전·후 두 줄로 그리고, 새로·바뀜·없앰 단계를 색과 표지로 보인다."""
    lanes = []
    marked = False
    for lane in fl.get("lanes", []):
        tone = lane.get("tone", "plain")
        parts = []
        for i, st in enumerate(lane.get("steps", [])):
            if i:
                via = st.get("via")
                parts.append(
                    f"<div class='ar'>→{f'<small>{fmt(via)}</small>' if via else ''}</div>"
                )
            state = st.get("state", "same")
            if state not in ("same", *STATE_LABEL):
                raise SystemExit(
                    f"흐름 단계 state 는 same·changed·new·removed 중 하나입니다(받은 값: {state!r})"
                )
            marked = marked or state in STATE_LABEL
            badge = (
                f"<span class='badge'>{STATE_LABEL[state]}</span>"
                if state in STATE_LABEL
                else ""
            )
            mk = f"<span class='mk'>{fmt(st['key'])}</span>" if st.get("key") else ""
            parts.append(
                f"<div class='st {state}'>{badge}{mk}<div class='t'>{fmt(st.get('t'))}</div>"
                + (f"<div class='d'>{fmt(st['d'])}</div>" if st.get("d") else "")
                + "</div>"
            )
        lanes.append(
            f"<div class='lane {tone}'><div class='lb'>{fmt(lane.get('label', ''))}</div>"
            f"<div class='srow'>{''.join(parts)}</div></div>"
        )
    states = (
        "<div class='states'>"
        "<span><i style='border-color:#16a34a;background:#ecfdf3'></i>새로 생긴 단계</span>"
        "<span><i style='border-color:#2563eb;background:#eff6ff'></i>바뀐 단계</span>"
        "<span><i style='border-color:#ea580c;background:#fff4e6;border-style:dashed'></i>없앤 단계</span>"
        "<span><i style='border-color:#d5dbe5;background:#fff'></i>그대로</span></div>"
        if marked
        else ""
    )
    title = f"<h2>{fmt(fl['title'])}</h2>" if fl.get("title") else ""
    return f"{title}<div class='flow'>{''.join(lanes)}{states}</div>{notes(c, fl.get('notes'))}"


def sheet_change(c: Ctx, sh: dict) -> str:
    """PR 하나: 전 → 후 글, (선택) 표지 붙은 화면 · 작은 화면들 · 화면 전·후 · 처리 흐름 전·후, 확인 타일, 정할 것, 못 한 것."""
    out = head(sh)
    before, after = sh.get("before"), sh.get("after")
    if before or after:
        out += (
            "<div class='ba'>"
            f"<div class='col before'><h3>{fmt((before or {}).get('title', '전'))}</h3>{items((before or {}).get('items'))}</div>"
            "<div class='arrow'>→</div>"
            f"<div class='col after'><h3>{fmt((after or {}).get('title', '후'))}</h3>{items((after or {}).get('items'))}</div>"
            "</div>"
        )
    if sh.get("image"):
        width = int(sh.get("shot_width", 600))
        out += (
            f"<div class='map' style='grid-template-columns:{width}px 1fr'>{shot_with_markers(c, sh, width)}"
            f"<div class='legend'>{legend(c, sh)}</div></div>"
        )
    out += thumbs(c, sh)
    if sh.get("compare"):
        out += compare(c, sh["compare"])
    if sh.get("flow"):
        out += flow(c, sh["flow"])
    return out + tiles(sh) + decide(sh) + warnbox(sh)


def decide(sh: dict) -> str:
    """리뷰 때 정할 것 — 결정할 내용과 이유. 노란 칸."""
    d = sh.get("decide")
    if not d:
        return ""
    return f"<div class='decide'><h2>{fmt(d.get('title', '리뷰 때 정할 것'))}</h2>{items(d.get('items'))}</div>"


def terms(sh: dict) -> str:
    """어려운 말 풀이 한 줄씩. 장 맨 아래에 작게 붙는다."""
    ts = sh.get("terms") or []
    if not ts:
        return ""
    body = "".join(
        f"<span class='tm'><b>{fmt(t.get('t'))}</b> — {fmt(t.get('d'))}</span>"
        for t in ts
    )
    return f"<div class='terms'><span class='h'>이 그림에서 쓰는 말</span>{body}</div>"


KINDS = {
    "screen-map": sheet_screen_map,
    "layers": sheet_layers,
    "checks-next": sheet_checks_next,
    "change": sheet_change,
}


def build(spec: dict, base: Path) -> str:
    c = Ctx(spec, base)
    sheets = []
    ids = set()
    for i, sh in enumerate(spec.get("sheets", []), 1):
        kind = sh.get("kind")
        if kind not in KINDS:
            raise SystemExit(
                f"{i}번째 장: kind 는 {', '.join(KINDS)} 중 하나여야 합니다(받은 값: {kind!r})"
            )
        if not sh.get("title"):
            raise SystemExit(f"{i}번째 장: title(결론 한 문장)이 없습니다")
        sid = sh.get("id") or f"sheet-{i}"
        if not re.fullmatch(r"[A-Za-z0-9_-]+", sid) or sid in ids:
            raise SystemExit(
                f"{i}번째 장: id 는 영문·숫자·-·_ 로 겹치지 않게 적습니다(받은 값: {sid!r})"
            )
        ids.add(sid)
        sheets.append(
            f"<div class='sheet' id='{sid}'>{KINDS[kind](c, sh)}{terms(sh)}</div>"
        )
    if not sheets:
        raise SystemExit("sheets 가 비어 있습니다")
    title = html.escape(spec.get("title", "eli5-comment"))
    return (
        f"<!DOCTYPE html><html lang='ko'><head><meta charset='utf-8'><title>{title}</title>"
        f"<style>{CSS}</style></head><body>{''.join(sheets)}</body></html>"
    )


def main(argv: list[str]) -> None:
    if len(argv) != 3:
        raise SystemExit(__doc__)
    spec_path, out_path = Path(argv[1]), Path(argv[2])
    spec = json.loads(spec_path.read_text(encoding="utf-8"))
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(build(spec, spec_path.parent), encoding="utf-8")
    print(out_path)


if __name__ == "__main__":
    main(sys.argv)