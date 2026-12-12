"""世界地图现代化研究：港口真实位置拟合与决策对比示意图（docs/art/world-map.md）。

输入只用项目自己构建出的数据（data/maps/world.json、data/tables/ports.json、
data/initial_state.json、data/text/zh_hans.json）和 real_ports.py 的真实经纬度；
不读取原版图像，不下载任何外部数据。

原版坐标与经纬度换算见 core/rules/world/explore_rules.gd exact_coordinates：
经度 = ((x + 1981) mod 2160) / 6，大于 180 为西经；纬度 = (640 − y) × 8 / 57。

用法：
    python3 tools/art/world_map/world_map_study.py --data <构建出的 data 目录> --out docs/art/world-map
"""

from __future__ import annotations

import argparse
import base64
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

sys.path.insert(0, str(Path(__file__).resolve().parent))
from real_ports import DOUBTFUL, INLAND, REAL  # noqa: E402

W, H = 2160, 1080
FONT_PATH = "/System/Library/Fonts/Hiragino Sans GB.ttc"

# 羊皮纸色板（ui-m4.md 第 1 节）
PARCH = (234, 217, 176)
PARCH_DARK = (201, 176, 122)
INK = (59, 36, 22)
BRASS = (200, 150, 62)
SEA_BLUE = (46, 90, 122)
DISABLED = (154, 138, 106)
RED = (168, 52, 36)


def font(size: int) -> ImageFont.FreeTypeFont:
    return ImageFont.truetype(FONT_PATH, size)


# ---------- 数据 ----------


def load_world(data: Path) -> tuple[np.ndarray, np.ndarray]:
    world = json.loads((data / "maps/world.json").read_text())
    terrain = np.zeros((H, W), np.uint8)
    for part in world["parts"]:
        block = np.frombuffer(base64.b64decode(part["terrain"]), np.uint8).reshape(
            H, 720
        )
        terrain[:, part["member"] * 720 : part["member"] * 720 + 720] = block
    sea = terrain < 0x34
    return terrain, sea


def load_ports(data: Path) -> list[dict]:
    state = json.loads((data / "initial_state.json").read_text())
    text = json.loads((data / "text/zh_hans.json").read_text())["entries"]
    ports = json.loads((data / "tables/ports.json").read_text())["entries"]
    result = []
    for location, entry in zip(state["port_locations"], ports):
        result.append(
            {
                "id": entry["id"],
                "name": text[location["name_text_id"]]["text"],
                "x": entry["world_x"],
                "y": entry["world_y"],
                "visited": location.get("visited", False),
            }
        )
    return result


def real_to_cell(lat: float, lon: float) -> tuple[float, float]:
    return (lon * 6 - 1981) % 2160, 640 - lat * 57 / 8


def residuals(ports: list[dict]) -> list[dict]:
    rows = []
    for port in ports:
        if port["id"] not in REAL:
            continue
        rx, ry = real_to_cell(*REAL[port["id"]])
        dx = (rx - port["x"] + 1080) % 2160 - 1080
        rows.append(
            dict(
                port,
                rx=port["x"] + dx,
                ry=ry,
                dx=dx,
                dy=ry - port["y"],
                inland=port["id"] in INLAND,
                doubtful=port["id"] in DOUBTFUL,
            )
        )
    return rows


# ---------- 薄板样条（real 网格坐标 → 原版网格坐标的位移） ----------


class Tps:
    def __init__(self, src: np.ndarray, disp: np.ndarray, smooth: float = 0.5) -> None:
        self.c = src / 100.0
        n = len(self.c)
        k = self._kernel(self.c, self.c) + smooth * np.eye(n)
        p = np.hstack([np.ones((n, 1)), self.c])
        a = np.zeros((n + 3, n + 3))
        a[:n, :n], a[:n, n:], a[n:, :n] = k, p, p.T
        b = np.zeros((n + 3, 2))
        b[:n] = disp
        self.w = np.linalg.solve(a, b)

    @staticmethod
    def _kernel(a: np.ndarray, b: np.ndarray) -> np.ndarray:
        r2 = ((a[:, None, :] - b[None, :, :]) ** 2).sum(-1)
        with np.errstate(divide="ignore", invalid="ignore"):
            k = 0.5 * r2 * np.log(r2)
        return np.nan_to_num(k)

    def __call__(self, pts: np.ndarray) -> np.ndarray:
        out = np.empty((len(pts), 2))
        n = len(self.c)
        for i in range(0, len(pts), 20000):
            q = pts[i : i + 20000] / 100.0
            k = self._kernel(q, self.c)
            p = np.hstack([np.ones((len(q), 1)), q])
            out[i : i + 20000] = k @ self.w[:n] + p @ self.w[n:]
        return out


def control_points(rows: list[dict]) -> tuple[np.ndarray, np.ndarray]:
    sel = [r for r in rows if not r["inland"] and not r["doubtful"]]
    src = np.array([[r["rx"], r["ry"]] for r in sel])
    disp = np.array([[r["x"] - r["rx"], r["y"] - r["ry"]] for r in sel])
    return src, disp


# ---------- 羊皮纸绘制 ----------


def dilate(mask: np.ndarray) -> np.ndarray:
    out = mask.copy()
    out[1:] |= mask[:-1]
    out[:-1] |= mask[1:]
    out[:, 1:] |= mask[:, :-1]
    out[:, :-1] |= mask[:, 1:]
    return out


def parchment(
    sea: np.ndarray, scale: float, charted: np.ndarray | None = None
) -> Image.Image:
    """sea: 布尔海面格（已裁成区域）；scale: 每格像素数。海岸墨线、近岸两道晕线、陆地加深。"""
    h, w = sea.shape
    land = ~sea
    coast = dilate(land) & sea
    ring1 = dilate(dilate(dilate(land))) & sea
    ring2 = ring1.copy()
    for _ in range(4):
        ring2 = dilate(ring2)
    ring2 &= sea
    edge1 = dilate(ring1) & ~ring1 & sea
    edge2 = dilate(ring2) & ~ring2 & sea
    rgb = np.empty((h, w, 3), np.uint8)
    rgb[:] = PARCH
    rgb[land] = (192, 164, 108)
    rgb[edge2] = (214, 196, 156)
    rgb[edge1] = (190, 168, 125)
    rgb[coast] = INK
    if charted is not None:
        fog = ~charted
        rgb[fog] = (rgb[fog] * 0.35 + np.array(PARCH_DARK) * 0.65).astype(np.uint8)
    img = Image.fromarray(rgb)
    return img.resize((round(w * scale), round(h * scale)), Image.Resampling.BOX)


def crop(arr: np.ndarray, x0: int, y0: int, x1: int, y1: int) -> np.ndarray:
    cols = np.arange(x0, x1) % W
    return arr[y0:y1][:, cols]


def frame(
    img: Image.Image, title: str, caption: list[str], pad: int = 14
) -> Image.Image:
    f_title, f_cap = font(22), font(16)
    cap_h = 24 * len(caption) + 8
    out = Image.new(
        "RGB", (img.width + pad * 2, img.height + pad * 2 + 36 + cap_h), PARCH
    )
    d = ImageDraw.Draw(out)
    d.text((pad, pad - 2), title, fill=INK, font=f_title)
    out.paste(img, (pad, pad + 36))
    d.rectangle(
        [pad - 3, pad + 33, pad + img.width + 2, pad + 36 + img.height + 2],
        outline=BRASS,
        width=3,
    )
    for i, line in enumerate(caption):
        d.text((pad, pad + 44 + img.height + i * 24), line, fill=INK, font=f_cap)
    return out


def hstack(images: list[Image.Image], header: str, footer: str = "") -> Image.Image:
    gap = 12
    width = sum(i.width for i in images) + gap * (len(images) + 1)
    height = max(i.height for i in images) + 60 + (36 if footer else 0)
    out = Image.new("RGB", (width, height), PARCH_DARK)
    d = ImageDraw.Draw(out)
    d.text((gap, 14), header, fill=INK, font=font(26))
    x = gap
    for i in images:
        out.paste(i, (x, 56))
        x += i.width + gap
    if footer:
        d.text((gap, height - 30), footer, fill=INK, font=font(15))
    return out


def vstack(images: list[Image.Image], header: str, footer: str = "") -> Image.Image:
    gap = 12
    width = max(i.width for i in images) + gap * 2
    height = (
        sum(i.height for i in images) + gap * len(images) + 56 + (36 if footer else 0)
    )
    out = Image.new("RGB", (width, height), PARCH_DARK)
    d = ImageDraw.Draw(out)
    d.text((gap, 14), header, fill=INK, font=font(26))
    y = 56
    for i in images:
        out.paste(i, (gap, y))
        y += i.height + gap
    if footer:
        d.text((gap, height - 30), footer, fill=INK, font=font(15))
    return out


def dot(
    d: ImageDraw.ImageDraw, x: float, y: float, r: float, fill, outline=INK
) -> None:
    d.ellipse([x - r, y - r, x + r, y + r], fill=fill, outline=outline)


def label(
    d: ImageDraw.ImageDraw, x: float, y: float, text: str, size: int = 14, color=INK
) -> None:
    f = font(size)
    box = d.textbbox((x, y), text, font=f, anchor="lm")
    d.rectangle([box[0] - 2, box[1] - 1, box[2] + 2, box[3] + 1], fill=PARCH)
    d.text((x, y), text, fill=color, font=f, anchor="lm")


def arrow(d: ImageDraw.ImageDraw, a, b, color, width: int = 2) -> None:
    d.line([a, b], fill=color, width=width)
    v = np.array(b, float) - np.array(a, float)
    n = np.hypot(*v)
    if n < 4:
        return
    v /= n
    p = np.array([-v[1], v[0]])
    tip = np.array(b, float)
    d.polygon(
        [tuple(tip), tuple(tip - 7 * v + 4 * p), tuple(tip - 7 * v - 4 * p)], fill=color
    )


# ---------- 图 ----------


def fig_offsets(sea, rows, out: Path) -> dict:
    s = 0.6
    img = parchment(sea, s)
    d = ImageDraw.Draw(img)
    for r in rows:
        mag = np.hypot(r["dx"], r["dy"])
        color = SEA_BLUE if mag < 12 else (BRASS if mag < 30 else RED)
        if r["doubtful"]:
            color = DISABLED
        a = (r["x"] * s, r["y"] * s)
        b = (r["rx"] * s, r["ry"] * s)
        arrow(d, a, b, color)
        dot(d, *a, 3, INK, INK)
    stats = stats_of(rows)
    cap = [
        "黑点：原版港口位置；箭头指向按原版换算公式（经度=((x+1981) mod 2160)/6，纬度=(640-y)×8/57）得到的真实位置。",
        "蓝：偏差 < 12 格（约 2°）；铜：12–30 格；红：> 30 格；灰：对应地点存疑（圣约翰）。",
        f"沿海港 {stats['n']} 个：均方根 {stats['rms']:.1f} 格，中位 {stats['median']:.1f} 格；"
        f"旧大陆 {stats['old_rms']:.1f} 格，美洲（含太平洋东岸补给港）{stats['new_rms']:.1f} 格。",
    ]
    frame(img, "图 1  原版港口位置与真实位置的偏差（底图为原版通行格）", cap).save(
        out / "fig1_port_offsets.png", optimize=True
    )
    return stats


def stats_of(rows: list[dict]) -> dict:
    sel = [r for r in rows if not r["inland"] and not r["doubtful"]]
    d = np.array([np.hypot(r["dx"], r["dy"]) for r in sel])
    new = np.array([r["x"] > 1400 for r in sel])
    return {
        "n": len(sel),
        "rms": float(np.sqrt((d**2).mean())),
        "median": float(np.median(d)),
        "old_rms": float(np.sqrt((d[~new] ** 2).mean())),
        "new_rms": float(np.sqrt((d[new] ** 2).mean())),
        "new_mean": [
            float(np.mean([r["dx"] for r, m in zip(sel, new) if m])),
            float(np.mean([r["dy"] for r, m in zip(sel, new) if m])),
        ],
        "over12": int((d > 12).sum()),
        "over30": int((d > 30).sum()),
    }


def classify(sea: np.ndarray, x: float, y: float) -> str:
    xi, yi = int(round(x)) % W, int(round(y))
    if not 0 <= yi < H:
        return "出界"
    if sea[yi, xi]:
        near_land = (~crop(sea, xi - 2, max(0, yi - 2), xi + 3, min(H, yi + 3))).any()
        return "近岸海面" if near_land else "外海"
    near_sea = crop(sea, xi - 2, max(0, yi - 2), xi + 3, min(H, yi + 3)).any()
    return "海岸陆地" if near_sea else "内陆"


def fig_q1(sea, rows, out: Path) -> dict:
    """Q1：把港口改到真实位置 —— 两个区域里，真实位置落在原版地形的哪里。"""
    regions = [
        ("加勒比海", 1720, 470, 1960, 630),
        ("地中海西部与伊比利亚", 90, 300, 290, 420),
    ]
    panels = []
    s = 3
    for name, x0, y0, x1, y1 in regions:
        img = parchment(crop(sea, x0, y0, x1, y1), s)
        d = ImageDraw.Draw(img)
        for r in rows:
            if not (x0 <= r["x"] < x1 and y0 <= r["y"] < y1) or r["doubtful"]:
                continue
            a = ((r["x"] - x0) * s, (r["y"] - y0) * s)
            b = ((r["rx"] - x0) * s, (r["ry"] - y0) * s)
            arrow(d, a, b, RED, 2)
            dot(d, *a, 5, BRASS)
            dot(d, *b, 4, RED)
            label(d, a[0] + 8, a[1] - 8, r["name"], 13)
        panels.append(
            frame(img, name, ["铜点：原版港口格；红点：真实位置换算到原版网格。"])
        )
    counts: dict[str, int] = {}
    for r in rows:
        if r["inland"] or r["doubtful"]:
            continue
        k = classify(sea, r["rx"], r["ry"])
        counts[k] = counts.get(k, 0) + 1
    footer = "真实位置落点（沿海港）：" + "，".join(
        f"{k} {v}" for k, v in sorted(counts.items(), key=lambda kv: -kv[1])
    )
    hstack(panels, "Q1 示意  港口若改到真实位置，会落在原版海岸的哪里", footer).save(
        out / "q1_real_port_positions.png", optimize=True
    )
    return counts


def sea_path(
    sea: np.ndarray, a: tuple[int, int], b: tuple[int, int]
) -> list[tuple[int, int]]:
    """区域内 8 邻域广度优先最短路，只用于示意自动寻路，不是原版航路节点图。"""
    from collections import deque

    prev = {a: a}
    queue = deque([a])
    while queue:
        cur = queue.popleft()
        if cur == b:
            break
        for dx in (-1, 0, 1):
            for dy in (-1, 0, 1):
                nxt = (cur[0] + dx, cur[1] + dy)
                if nxt in prev or not (
                    0 <= nxt[0] < sea.shape[1] and 0 <= nxt[1] < sea.shape[0]
                ):
                    continue
                if sea[nxt[1], nxt[0]]:
                    prev[nxt] = cur
                    queue.append(nxt)
    path = [b]
    while path[-1] != a:
        path.append(prev[path[-1]])
    return path[::-1][::3] + [b]


def warp_to_real(sea: np.ndarray, tps: Tps, step: int) -> np.ndarray:
    ys, xs = np.mgrid[0:H:step, 0:W:step]
    pts = np.stack([xs.ravel(), ys.ravel()], 1).astype(float)
    src = pts + tps(pts)
    sx = np.round(src[:, 0]).astype(int) % W
    sy = np.clip(np.round(src[:, 1]).astype(int), 0, H - 1)
    return sea[sy, sx].reshape(xs.shape)


def fig_q2(sea, rows, ports, tps: Tps, out: Path) -> None:
    """Q2：世界地图窗口的底图来源。A 原版网格；B 真实地理（用港口控制点变形示意）。"""
    step = 2
    s = 0.8
    sub = sea[::step, ::step]
    real = warp_to_real(sea, tps, step)
    fleet = next(p for p in ports if p["id"] == 0)
    names = {0, 2, 29, 44, 53, 72, 86, 95, 99, 102, 18}
    imgs = []
    for key, grid, title, cap in [
        (
            "A",
            sub,
            "A  原版网格画成羊皮纸",
            [
                "海岸=原版通行格；港口、舰队、测绘全部原坐标直接画。",
                "不需外部数据，对位误差为零。",
            ],
        ),
        (
            "B",
            real,
            "B  真实地理画成羊皮纸",
            [
                "底图按真实经纬度；港口、舰队经配准换算后画上去。",
                "此处用港口控制点把原版格变形代替真实数据，仅示意形状。",
            ],
        ),
    ]:
        img = parchment(grid, s)
        d = ImageDraw.Draw(img)
        k = s / step
        for p in ports:
            if key == "A":
                x, y = p["x"], p["y"]
            else:
                r = next((r for r in rows if r["id"] == p["id"]), None)
                if r is None or r["doubtful"]:
                    continue
                x, y = r["rx"], r["ry"]
            dot(d, x * k, y * k, 2.5, BRASS)
            if p["id"] in names:
                label(d, x * k + 5, y * k, p["name"], 12)
        fx, fy = (fleet["x"] - 30, fleet["y"] + 10)
        if key == "B":
            r0 = next(r for r in rows if r["id"] == 0)
            fx, fy = r0["rx"] - 30, r0["ry"] + 10
        d.polygon(
            [(fx * k, fy * k - 7), (fx * k - 6, fy * k + 5), (fx * k + 6, fy * k + 5)],
            fill=SEA_BLUE,
            outline=INK,
        )
        imgs.append(frame(img, title, cap))
    vstack(imgs, "Q2 示意  世界地图窗口用什么底图").save(
        out / "q2_world_map_basemap.png", optimize=True
    )


def fig_q3(sea, ports, out: Path) -> None:
    """Q3：世界地图窗口里的港名标签规则。"""
    x0, y0, x1, y1 = 100, 290, 420, 430
    s = 2
    base = crop(sea, x0, y0, x1, y1)
    big = {0, 1, 2, 3, 7, 8, 10, 13, 18, 5, 4, 16}
    visited = {0, 1, 26, 3, 6, 12, 4}
    variants = [
        (
            "A  已知港全部常显，地图缩小时只留大港",
            lambda p, z: p["id"] in big,
            "缩小一级时，只显示 12 个主要港；放大后全部显示并避让。",
        ),
        (
            "B  只显示到访过的港名，其余只画点",
            lambda p, z: p["id"] in visited,
            "未到访港只有点，鼠标悬停或点选才出名字。",
        ),
        (
            "C  平时只画点，悬停或点选时显示",
            lambda p, z: p["id"] == 10,
            "画面最干净；图中演示悬停在那不勒斯。",
        ),
    ]
    panels = []
    for title, show, cap in variants:
        img = parchment(base, s)
        d = ImageDraw.Draw(img)
        for p in ports:
            if not (x0 <= p["x"] < x1 and y0 <= p["y"] < y1):
                continue
            x, y = (p["x"] - x0) * s, (p["y"] - y0) * s
            dot(d, x, y, 4 if p["id"] in big else 3, BRASS)
            if show(p, 0):
                label(d, x + 7, y, p["name"], 14 if p["id"] in big else 12)
        if title.startswith("C"):
            p = next(p for p in ports if p["id"] == 10)
            x, y = (p["x"] - x0) * s, (p["y"] - y0) * s
            d.rectangle([x - 8, y - 8, x + 8, y + 8], outline=SEA_BLUE, width=2)
        panels.append(frame(img, title, [cap]))
    vstack(
        panels,
        "Q3 示意  世界地图窗口里港名怎么显示",
        "海上画面另按 DEC-HD2D-DETAILS：靠近或点选时显示。",
    ).save(out / "q3_port_labels.png", optimize=True)


def fig_q4(sea, ports, out: Path) -> None:
    """Q4：点选航行。A 只用原版两条规则；B 世界地图任意点也能设目的地（偏离原版）。"""
    x0, y0, x1, y1 = 60, 300, 300, 420
    s = 3
    base = crop(sea, x0, y0, x1, y1)
    lisbon = next(p for p in ports if p["id"] == 0)
    marseille = next(p for p in ports if p["id"] == 7)
    pos = (lisbon["x"] - 14, lisbon["y"] + 4)
    origin = (pos[0] - 11, pos[1] - 11)
    panels = []
    for key in "AB":
        img = parchment(base, s)
        d = ImageDraw.Draw(img)
        ox, oy = (origin[0] - x0) * s, (origin[1] - y0) * s
        d.rectangle([ox, oy, ox + 23 * s, oy + 23 * s], outline=SEA_BLUE, width=2)
        label(d, ox, oy - 10, "规则视窗 23×23", 12, SEA_BLUE)
        fx, fy = (pos[0] - x0) * s, (pos[1] - y0) * s
        d.polygon(
            [(fx, fy - 8), (fx - 7, fy + 6), (fx + 7, fy + 6)],
            fill=SEA_BLUE,
            outline=INK,
        )
        for p in ports:
            if x0 <= p["x"] < x1 and y0 <= p["y"] < y1:
                dot(d, (p["x"] - x0) * s, (p["y"] - y0) * s, 4, BRASS)
        mx, my = (marseille["x"] - x0) * s, (marseille["y"] - y0) * s
        label(d, mx + 8, my, "马赛", 14)
        if key == "A":
            tx, ty = fx + 30, fy + 18
            d.line([(fx, fy), (tx, ty)], fill=RED, width=2)
            d.rectangle([tx - 6, ty - 6, tx + 6, ty + 6], outline=RED, width=2)
            label(d, ox, oy + 23 * s + 14, "点视窗内海面：任意点航行", 13, RED)
            d.ellipse([mx - 10, my - 10, mx + 10, my + 10], outline=RED, width=2)
            label(
                d,
                mx - 250,
                my - 34,
                "世界地图点港口：自动到港（需大副有测量）",
                13,
                RED,
            )
            cap = [
                "只把原版的两条入口换成点选：视窗内点海面=任意点航行；",
                "世界地图点已知港=自动到港。视窗外的海面不能直接点。",
            ]
            title = "A  点选只承接原版规则"
        else:
            goal = (250, 392)
            path = sea_path(
                base, (pos[0] - x0, pos[1] - y0), (goal[0] - x0, goal[1] - y0)
            )
            d.line([(px * s, py * s) for px, py in path], fill=RED, width=2)
            tx, ty = (goal[0] - x0) * s, (goal[1] - y0) * s
            d.rectangle([tx - 6, ty - 6, tx + 6, ty + 6], outline=RED, width=2)
            label(d, tx - 200, ty + 22, "世界地图上任意点设目的地", 13, RED)
            cap = [
                "在世界地图上点任意海面也可设目的地，路线经已测绘航路节点自动寻路。",
                "原版没有这个入口：属于产品差异，需要定义失败与停止规则。",
            ]
            title = "B  世界地图任意点（现代差异）"
        panels.append(frame(img, title, cap))
    hstack(panels, "Q4 示意  点选航行与目的地标记").save(
        out / "q4_tap_navigation.png", optimize=True
    )


def initial_charted() -> np.ndarray:
    """ChartRules.initialize：测绘位图 45 行 × 90 列，初始标记行 8–17、列 4–16（每格 24×24 世界格）。"""
    blocks = np.zeros((45, 90), bool)
    blocks[8:18, 4:17] = True
    return np.kron(blocks, np.ones((24, 24), bool))


def fig_q5(sea, ports, out: Path) -> None:
    """Q5：海图（测绘进度）与世界地图分开还是合并。"""
    step, s = 3, 0.5
    sub = sea[::step, ::step]
    charted = initial_charted()[::step, ::step]
    k = s / step
    lisbon = next(p for p in ports if p["id"] == 0)

    def chart_grid(img: Image.Image) -> None:
        d = ImageDraw.Draw(img)
        for gx in range(0, W + 1, 24 * 5):
            d.line([(gx * k, 0), (gx * k, H * k)], fill=PARCH_DARK, width=1)
        for gy in range(0, H + 1, 24 * 5):
            d.line([(0, gy * k), (W * k, gy * k)], fill=PARCH_DARK, width=1)

    def fleet(img: Image.Image) -> None:
        d = ImageDraw.Draw(img)
        fx, fy = (lisbon["x"] - 20) * k, lisbon["y"] * k
        d.polygon(
            [(fx, fy - 7), (fx - 6, fy + 5), (fx + 6, fy + 5)],
            fill=SEA_BLUE,
            outline=INK,
        )

    a_chart = parchment(sub, s, charted)
    chart_grid(a_chart)
    a_world = parchment(sub, s)
    fleet(a_world)
    a = hstack(
        [
            frame(
                a_chart,
                "海图（第 7 项）",
                ["已测绘 24×24 格区块显示，其余加暗；", "点区块看区域细图。"],
            ),
            frame(
                a_world,
                "世界地图（第 9 项）",
                ["全图与舰队位置；", "是否遮挡未测绘区待研究。"],
            ),
        ],
        "A  保留原版两个窗口（MENU26 第 7、9 项）",
    )
    b_img = parchment(sub, s * 1.6, charted)
    kb = s * 1.6 / step
    d = ImageDraw.Draw(b_img)
    fx, fy = (lisbon["x"] - 20) * kb, lisbon["y"] * kb
    d.polygon(
        [(fx, fy - 8), (fx - 7, fy + 6), (fx + 7, fy + 6)], fill=SEA_BLUE, outline=INK
    )
    b = hstack(
        [
            frame(
                b_img,
                "合并地图",
                [
                    "一个可缩放地图，测绘进度是图层，可开关；",
                    "MENU26 第 7、9 项都打开它，只是初始图层不同。",
                ],
            )
        ],
        "B  合并成一个地图窗口（现代差异）",
    )
    vstack(
        [a, b],
        "Q5 示意  海图与世界地图分开还是合并",
        "图中测绘范围为新游戏初始值（ChartRules.initialize）。",
    ).save(out / "q5_chart_and_world_map.png", optimize=True)


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--data", required=True, type=Path)
    ap.add_argument("--out", required=True, type=Path)
    args = ap.parse_args()
    args.out.mkdir(parents=True, exist_ok=True)
    _, sea = load_world(args.data)
    ports = load_ports(args.data)
    rows = residuals(ports)
    src, disp = control_points(rows)
    tps = Tps(src, disp)
    fit = tps(src) - disp
    stats = fig_offsets(sea, rows, args.out)
    counts = fig_q1(sea, rows, args.out)
    fig_q2(sea, rows, ports, tps, args.out)
    fig_q3(sea, ports, args.out)
    fig_q4(sea, ports, args.out)
    fig_q5(sea, ports, args.out)
    stats["tps_residual_rms"] = float(np.sqrt((fit**2).sum(1).mean()))
    stats["real_position_landing"] = counts
    stats["ports"] = [
        {
            k: (round(v, 1) if isinstance(v, float) else v)
            for k, v in r.items()
            if k != "visited"
        }
        for r in rows
    ]
    (args.out / "port_offsets.json").write_text(
        json.dumps(stats, ensure_ascii=False, indent=1)
    )
    print(
        json.dumps(
            {k: v for k, v in stats.items() if k != "ports"},
            ensure_ascii=False,
            indent=1,
        )
    )


if __name__ == "__main__":
    main()
