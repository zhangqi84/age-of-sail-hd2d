"""真实地形配准试验：把 ETOPO 2022 高程配准到原版世界网格（docs/art/world-map.md 第 3.2 节）。

只做若昂切片航线一带（北纬 30–46°、西经 15° 至东经 10°）。步骤：

1. 用港口控制点拟合薄板样条（原版网格 → 真实位置），复用 world_map_study.py；
2. 按每格 N 个采样把 ETOPO 高程取到原版网格坐标上（双线性）；
3. 海岸以原版通行格为准：原版陆地格一律高于 0、海格一律低于 0；
   离原版海岸 BAND 格以内，用原版海岸距离场与真实高程混合，越近海岸越以距离场为准；
4. 生物群系按原版沙漠地形码、真实高程与坡度、离岸距离和真实纬度推出（暂定规则，
   没有真实地表覆盖数据）；
5. 输出 16 位高度图（米 + 32768）、群系索引图、对比图和一致性统计。

外部数据不入库，放在 --etopo、--coastline 指向的本机独立目录（从仓库根目录运行，不在数据目录里运行）；
读取只用标准库与 numpy 自写的解析器，
不执行数据里的任何内容。

用法：
    python3 tools/art/world_map/world_relief.py \\
        --data <构建出的 data 目录> \\
        --etopo <ETOPO_2022 15s 步长 2 的区域 NetCDF> \\
        --coastline <ne_10m_coastline.zip> \\
        --out <产物目录> --figures docs/art/world-map
"""

from __future__ import annotations

import argparse
import io
import json
import struct
import sys
import zipfile
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parent))
from world_map_study import (  # noqa: E402
    INK,
    PARCH,
    Tps,
    font,
    hstack,
    frame,
    load_ports,
    load_world,
    residuals,
    vstack,
)

# 若昂切片区域（原版网格坐标，含港口外围余量）
X0, X1 = 90, 238
Y0, Y1 = 313, 426
SAMPLES = 8  # 每格采样数
BAND = 3.5  # 海岸混合带宽度（格）
LAND_MIN = 2.0  # 原版陆地格最低高度（米）
SEA_MAX = -2.0  # 原版海格最高高度（米）
BIOMES = [
    "temperate",
    "mediterranean",
    "boreal",
    "tundra",
    "desert",
    "rainforest",
    "savanna",
    "rock",
    "beach",
    "cliff",
    "coast_rock",
]
SEA_INDEX = 255


# ---------- 读取外部数据（只用标准库与 numpy） ----------


def read_netcdf3(path: Path) -> dict[str, np.ndarray]:
    """读 NetCDF-3 经典格式（CDF\\x01/\\x02），返回变量名到数组；只支持本试验用到的类型。"""
    raw = path.read_bytes()
    if raw[:3] != b"CDF" or raw[3] not in (1, 2):
        raise ValueError("不是 NetCDF-3 经典格式")
    offset64 = raw[3] == 2
    pos = 4

    def u32() -> int:
        nonlocal pos
        value = struct.unpack(">I", raw[pos : pos + 4])[0]
        pos += 4
        return value

    def name() -> str:
        nonlocal pos
        n = u32()
        text = raw[pos : pos + n].decode()
        pos += (n + 3) // 4 * 4
        return text

    sizes = {1: 1, 2: 1, 3: 2, 4: 4, 5: 4, 6: 8}
    dtypes = {1: ">i1", 2: "S1", 3: ">i2", 4: ">i4", 5: ">f4", 6: ">f8"}

    def skip_attrs() -> None:
        nonlocal pos
        tag, count = u32(), u32()
        if tag == 0:
            return
        for _ in range(count):
            name()
            kind, n = u32(), u32()
            pos += (n * sizes[kind] + 3) // 4 * 4

    u32()  # numrecs
    tag, count = u32(), u32()
    dims = []
    for _ in range(count if tag else 0):
        dims.append((name(), u32()))
    skip_attrs()
    tag, count = u32(), u32()
    result = {}
    for _ in range(count if tag else 0):
        var = name()
        ndims = u32()
        ids = [u32() for _ in range(ndims)]
        skip_attrs()
        kind = u32()
        u32()  # vsize
        begin = struct.unpack(">Q", raw[pos : pos + 8])[0] if offset64 else u32()
        if offset64:
            pos += 8
        shape = tuple(dims[i][1] for i in ids)
        n = int(np.prod(shape)) if shape else 1
        data = np.frombuffer(raw, dtypes[kind], n, begin)
        result[var] = data.reshape(shape).astype(np.float64)
    return result


def read_shp_lines(zip_path: Path, member_suffix: str = ".shp") -> list[np.ndarray]:
    """读 zip 里的 Shapefile 折线或多边形，返回每段 (n, 2) 的经纬度数组。"""
    with zipfile.ZipFile(zip_path) as archive:
        member = next(n for n in archive.namelist() if n.endswith(member_suffix))
        raw = archive.read(member)
    stream = io.BytesIO(raw)
    stream.seek(100)
    parts_out: list[np.ndarray] = []
    while True:
        header = stream.read(8)
        if len(header) < 8:
            break
        length = struct.unpack(">i", header[4:])[0] * 2
        content = stream.read(length)
        kind = struct.unpack("<i", content[:4])[0]
        if kind not in (3, 5):
            continue
        num_parts, num_points = struct.unpack("<ii", content[36:44])
        starts = list(struct.unpack(f"<{num_parts}i", content[44 : 44 + 4 * num_parts]))
        base = 44 + 4 * num_parts
        pts = np.frombuffer(content, "<f8", num_points * 2, base).reshape(-1, 2)
        for i, start in enumerate(starts):
            end = starts[i + 1] if i + 1 < num_parts else num_points
            parts_out.append(pts[start:end])
    return parts_out


# ---------- 坐标 ----------


def cell_to_lonlat(x: np.ndarray, y: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    lon = ((x + 1981) % 2160) / 6.0
    lon = np.where(lon > 180, lon - 360, lon)
    return lon, (640 - y) * 8 / 57


def lonlat_to_cell(lon: np.ndarray, lat: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    return (lon * 6 - 1981) % 2160, 640 - lat * 57 / 8


def fit_inverse(rows: list[dict]) -> tuple[Tps, Tps]:
    """原版 → 真实与真实 → 原版两个方向的薄板样条，控制点为沿海港。"""
    sel = [r for r in rows if not r["inland"] and not r["doubtful"]]
    game = np.array([[r["x"], r["y"]] for r in sel], float)
    real = np.array([[r["rx"], r["ry"]] for r in sel], float)
    return Tps(game, real - game), Tps(real, game - real)


def bilinear(
    grid: np.ndarray, lat0: float, lon0: float, step: float, lat, lon
) -> np.ndarray:
    fy = (lat - lat0) / step
    fx = (lon - lon0) / step
    iy = np.clip(np.floor(fy).astype(int), 0, grid.shape[0] - 2)
    ix = np.clip(np.floor(fx).astype(int), 0, grid.shape[1] - 2)
    ty = np.clip(fy - iy, 0, 1)
    tx = np.clip(fx - ix, 0, 1)
    a = grid[iy, ix] * (1 - tx) + grid[iy, ix + 1] * tx
    b = grid[iy + 1, ix] * (1 - tx) + grid[iy + 1, ix + 1] * tx
    return a * (1 - ty) + b * ty


# ---------- 距离场与混合 ----------


def chamfer(mask: np.ndarray) -> np.ndarray:
    """mask 内每点到 mask 外最近点的近似欧氏距离（两遍 3-4 倒角，单位为采样）。"""
    inf = 1e9
    d = np.where(mask, inf, 0.0)
    h, w = d.shape
    a, b = 1.0, 1.4142
    for y in range(h):
        row = d[y]
        if y > 0:
            up = d[y - 1]
            row = np.minimum(row, up + a)
            row[1:] = np.minimum(row[1:], up[:-1] + b)
            row[:-1] = np.minimum(row[:-1], up[1:] + b)
        for x in range(1, w):
            if row[x - 1] + a < row[x]:
                row[x] = row[x - 1] + a
        d[y] = row
    for y in range(h - 1, -1, -1):
        row = d[y]
        if y < h - 1:
            down = d[y + 1]
            row = np.minimum(row, down + a)
            row[1:] = np.minimum(row[1:], down[:-1] + b)
            row[:-1] = np.minimum(row[:-1], down[1:] + b)
        for x in range(w - 2, -1, -1):
            if row[x + 1] + a < row[x]:
                row[x] = row[x + 1] + a
        d[y] = row
    return d


def smoothstep(t: np.ndarray) -> np.ndarray:
    t = np.clip(t, 0, 1)
    return t * t * (3 - 2 * t)


def value_noise(shape: tuple[int, int], cell: int, seed: int) -> np.ndarray:
    rng = np.random.default_rng(seed)
    gh, gw = shape[0] // cell + 2, shape[1] // cell + 2
    grid = rng.random((gh, gw))
    ys, xs = np.mgrid[0 : shape[0], 0 : shape[1]] / cell
    iy, ix = ys.astype(int), xs.astype(int)
    ty, tx = smoothstep(ys - iy), smoothstep(xs - ix)
    a = grid[iy, ix] * (1 - tx) + grid[iy, ix + 1] * tx
    b = grid[iy + 1, ix] * (1 - tx) + grid[iy + 1, ix + 1] * tx
    return a * (1 - ty) + b * ty


# ---------- 主流程 ----------


def build(data: Path, etopo: Path) -> dict:
    terrain, sea = load_world(data)
    rows = residuals(load_ports(data))
    to_real, to_game = fit_inverse(rows)
    nc = read_netcdf3(etopo)
    z, lat_axis, lon_axis = nc["z"], nc["latitude"], nc["longitude"]
    if lat_axis[0] > lat_axis[-1]:
        z, lat_axis = z[::-1], lat_axis[::-1]
    step = float(lat_axis[1] - lat_axis[0])

    w, h = (X1 - X0) * SAMPLES, (Y1 - Y0) * SAMPLES
    gy, gx = np.mgrid[0:h, 0:w]
    gx = X0 + (gx + 0.5) / SAMPLES
    gy = Y0 + (gy + 0.5) / SAMPLES
    pts = np.stack([gx.ravel(), gy.ravel()], 1)
    real = pts + to_real(pts)
    lon, lat = cell_to_lonlat(real[:, 0], real[:, 1])
    z_real = bilinear(z, lat_axis[0], lon_axis[0], step, lat, lon).reshape(h, w)
    lat = lat.reshape(h, w)

    cx = np.floor(gx).astype(int) % 2160
    cy = np.floor(gy).astype(int)
    sea_s = sea[cy, cx]
    desert_s = terrain[cy, cx] == 0x59
    land_s = ~sea_s
    d_land = chamfer(land_s) / SAMPLES  # 陆地点到海的距离（格）
    d_sea = chamfer(sea_s) / SAMPLES
    signed = np.where(land_s, d_land, -d_sea)

    w_land = smoothstep(signed / BAND)
    w_sea = smoothstep(-signed / BAND)
    profile_land = LAND_MIN + 25.0 * signed
    profile_sea = SEA_MAX + 12.0 * signed  # signed 为负
    height = np.where(
        land_s,
        np.maximum(
            LAND_MIN,
            w_land * np.maximum(z_real, LAND_MIN) + (1 - w_land) * profile_land,
        ),
        np.minimum(
            SEA_MAX, w_sea * np.minimum(z_real, SEA_MAX) + (1 - w_sea) * profile_sea
        ),
    )

    # 对照：原版地形码程序生成（离岸距离 + 平滑噪声，hd2d-sea.md 第 2 节现路线）
    noise = (
        value_noise((h, w), SAMPLES * 6, 7) * 0.7
        + value_noise((h, w), SAMPLES * 2, 11) * 0.3
    )
    procedural = np.where(
        land_s,
        LAND_MIN + np.minimum(signed, 12) * 40 * (0.4 + noise),
        SEA_MAX - np.minimum(-signed, 10) * 30,
    )

    # 生物群系（暂定规则）
    gyy, gxx = np.gradient(height, 1.0 / SAMPLES * 15600.0)  # 每格约 15.6 km
    slope = np.hypot(gxx, gyy)
    biome = np.full((h, w), BIOMES.index("mediterranean"), np.uint8)
    biome[lat > 43.5] = BIOMES.index("temperate")
    biome[(lat < 32.0) | desert_s] = BIOMES.index("desert")
    biome[(height > 1400) | (slope > 0.06)] = BIOMES.index("rock")
    near = land_s & (signed < 0.75)
    biome[near & (slope <= 0.02)] = BIOMES.index("beach")
    biome[near & (slope > 0.02)] = BIOMES.index("cliff")
    biome[near & (slope > 0.02) & (height < 30)] = BIOMES.index("coast_rock")
    biome[sea_s] = SEA_INDEX

    # 一致性：原版格海陆 与 产物海陆
    raw_mismatch_cells = mismatch_cells(z_real > 0, sea_s)
    out_mismatch_cells = mismatch_cells(height > 0, sea_s)
    return {
        "terrain": terrain,
        "sea": sea,
        "height": height,
        "raw": z_real,
        "procedural": procedural,
        "biome": biome,
        "sea_s": sea_s,
        "to_game": to_game,
        "rows": rows,
        "stats": {
            "region_cells": [X0, Y0, X1, Y1],
            "samples_per_cell": SAMPLES,
            "band_cells": BAND,
            "cells": int((X1 - X0) * (Y1 - Y0)),
            "raw_mismatch_cells": raw_mismatch_cells,
            "output_mismatch_cells": out_mismatch_cells,
            "output_mismatch_samples": int(((height > 0) == sea_s).sum()),
            "height_range_m": [float(height.min()), float(height.max())],
            "biome_share": {
                BIOMES[i] if i != SEA_INDEX else "sea": round(
                    float((biome == i).mean()), 4
                )
                for i in np.unique(biome)
            },
        },
    }


def mismatch_cells(land_pred: np.ndarray, sea_s: np.ndarray) -> dict:
    """按格统计：取格内多数采样的海陆，与原版格比较。"""
    h, w = land_pred.shape
    land_frac = land_pred.reshape(h // SAMPLES, SAMPLES, w // SAMPLES, SAMPLES).mean(
        (1, 3)
    )
    original_sea = sea_s[::SAMPLES, ::SAMPLES]
    land_as_sea = int(((land_frac < 0.5) & ~original_sea).sum())
    sea_as_land = int(((land_frac >= 0.5) & original_sea).sum())
    return {"original_land_as_sea": land_as_sea, "original_sea_as_land": sea_as_land}


# ---------- 绘制 ----------

SEA_RAMP = [(-4000, (46, 90, 122)), (-200, (88, 140, 160)), (-2, (157, 191, 176))]
LAND_RAMP = [
    (0, (196, 196, 140)),
    (200, (170, 172, 110)),
    (700, (186, 160, 110)),
    (1500, (150, 120, 92)),
    (3000, (210, 205, 200)),
]


def ramp(values: np.ndarray, stops) -> np.ndarray:
    xs = np.array([s[0] for s in stops], float)
    out = np.empty(values.shape + (3,))
    for c in range(3):
        out[..., c] = np.interp(values, xs, [s[1][c] for s in stops])
    return out


def shade(height: np.ndarray) -> np.ndarray:
    gy, gx = np.gradient(np.maximum(height, 0) * 0.004)
    n = np.stack([-gx, -gy, np.ones_like(gx)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    light = np.array([-1.0, -1.0, 1.4])
    light /= np.linalg.norm(light)
    return np.clip(n @ light, 0, 1)


def render(height: np.ndarray, sea_s: np.ndarray | None = None) -> Image.Image:
    land = height > 0
    rgb = np.where(land[..., None], ramp(height, LAND_RAMP), ramp(height, SEA_RAMP))
    s = shade(height)
    rgb = np.where(land[..., None], rgb * (0.55 + 0.6 * s[..., None]), rgb)
    if sea_s is not None:
        edge = np.zeros_like(sea_s)
        edge[1:] |= sea_s[1:] != sea_s[:-1]
        edge[:, 1:] |= sea_s[:, 1:] != sea_s[:, :-1]
        rgb[edge] = INK
    return Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8))


def render_biome(biome: np.ndarray, sea_s: np.ndarray) -> Image.Image:
    colors = {
        "temperate": (150, 170, 100),
        "mediterranean": (176, 168, 104),
        "desert": (222, 196, 138),
        "rock": (140, 124, 110),
        "beach": (236, 220, 170),
        "cliff": (110, 90, 76),
        "coast_rock": (90, 84, 80),
    }
    rgb = np.empty(biome.shape + (3,), np.uint8)
    rgb[:] = (157, 191, 176)
    for key, color in colors.items():
        rgb[biome == BIOMES.index(key)] = color
    img = render_overlay(Image.fromarray(rgb), sea_s)
    return img


def render_overlay(img: Image.Image, sea_s: np.ndarray) -> Image.Image:
    arr = np.array(img)
    edge = np.zeros_like(sea_s)
    edge[1:] |= sea_s[1:] != sea_s[:-1]
    edge[:, 1:] |= sea_s[:, 1:] != sea_s[:, :-1]
    arr[edge] = INK
    return Image.fromarray(arr)


def draw_coastline(
    img: Image.Image, parts: list[np.ndarray], to_game: Tps, color
) -> None:
    d = ImageDraw.Draw(img)
    lon0, lat1 = cell_to_lonlat(np.array([X0 - 20.0]), np.array([Y0 - 20.0]))
    for part in parts:
        lon, lat = part[:, 0], part[:, 1]
        if lon.max() < -20 or lon.min() > 15 or lat.max() < 26 or lat.min() > 50:
            continue
        rx, ry = lonlat_to_cell(lon, lat)
        pts = np.stack([rx, ry], 1)
        game = pts + to_game(pts)
        xs = (game[:, 0] - X0) * SAMPLES
        ys = (game[:, 1] - Y0) * SAMPLES
        d.line(list(zip(xs, ys)), fill=color, width=2)


def port_marks(img: Image.Image, rows: list[dict]) -> None:
    d = ImageDraw.Draw(img)
    f = font(16)
    for r in rows:
        if X0 <= r["x"] < X1 and Y0 <= r["y"] < Y1:
            x, y = (r["x"] + 0.5 - X0) * SAMPLES, (r["y"] + 0.5 - Y0) * SAMPLES
            d.ellipse(
                [x - 6, y - 6, x + 6, y + 6], fill=(200, 150, 62), outline=INK, width=2
            )
            box = d.textbbox((x + 10, y), r["name"], font=f, anchor="lm")
            d.rectangle([box[0] - 2, box[1] - 1, box[2] + 2, box[3] + 1], fill=PARCH)
            d.text((x + 10, y), r["name"], fill=INK, font=f, anchor="lm")


def crop_zoom(
    img: Image.Image, x0: int, y0: int, x1: int, y1: int, scale: int
) -> Image.Image:
    box = (
        (x0 - X0) * SAMPLES,
        (y0 - Y0) * SAMPLES,
        (x1 - X0) * SAMPLES,
        (y1 - Y0) * SAMPLES,
    )
    part = img.crop(box)
    return part.resize(
        (part.width * scale // 2, part.height * scale // 2), Image.Resampling.NEAREST
    )


def figures(result: dict, coast: list[np.ndarray], out: Path) -> None:
    st = result["stats"]
    sea_s = result["sea_s"]
    proc = render(result["procedural"], sea_s)
    raw = render(result["raw"], sea_s)
    final = render(result["height"], sea_s)
    draw_coastline(raw, coast, result["to_game"], (168, 52, 36))
    for img in (proc, raw, final):
        port_marks(img, result["rows"])
    scale = 0.55
    size = (round(proc.width * scale), round(proc.height * scale))
    m = st["raw_mismatch_cells"]
    o = st["output_mismatch_cells"]
    panels = [
        frame(
            proc.resize(size, Image.Resampling.LANCZOS),
            "A  原版地形码程序生成（现路线）",
            ["起伏 = 离岸距离 × 平滑噪声；墨线为原版通行格海岸。"],
        ),
        frame(
            raw.resize(size, Image.Resampling.LANCZOS),
            "B  真实高程配准后、未按原版修正",
            [
                "红线：Natural Earth 真实海岸经同一配准换到原版网格。",
                f"与原版海陆不符：原版陆地成海 {m['original_land_as_sea']} 格，原版海成陆 {m['original_sea_as_land']} 格。",
            ],
        ),
        frame(
            final.resize(size, Image.Resampling.LANCZOS),
            "C  配准并按原版海岸修正（推荐产物）",
            [
                f"不符格数：{o['original_land_as_sea'] + o['original_sea_as_land']}（共 {st['cells']} 格）；"
                f"海岸带 {BAND} 格内以原版距离场为准。",
            ],
        ),
    ]
    top = hstack(
        panels[:2], "真实地形配准试验：若昂切片航线（北纬 30–46°，西经 15° 至东经 10°）"
    )
    bottom = hstack(
        [
            panels[2],
            frame(
                render_biome(result["biome"], sea_s).resize(
                    size, Image.Resampling.NEAREST
                ),
                "D  群系索引（暂定规则）",
                [
                    "地中海、温带、沙漠、岩地、沙滩、岩壁、海岸礁石；无真实地表覆盖数据。"
                ],
            ),
        ],
        "",
    )
    vstack([top, bottom], "").quantize(256).save(
        out / "relief_trial_iberia.png", optimize=True
    )

    # 直布罗陀海峡放大：A 与 C 对照
    zoom = [
        frame(
            crop_zoom(proc, 130, 365, 170, 395, 3),
            "A 现路线（放大）",
            ["直布罗陀海峡、塞维利亚、休达"],
        ),
        frame(
            crop_zoom(final, 130, 365, 170, 395, 3),
            "C 配准修正后（放大）",
            ["瓜达尔基维尔河谷、里夫山、内华达山脉可辨"],
        ),
    ]
    hstack(zoom, "直布罗陀海峡一带放大对照").save(
        out / "relief_trial_gibraltar.png", optimize=True
    )


def save_products(result: dict, out: Path) -> None:
    out.mkdir(parents=True, exist_ok=True)
    h16 = np.clip(np.round(result["height"]) + 32768, 0, 65535).astype(np.uint16)
    Image.fromarray(h16).save(out / "height_iberia.png")
    Image.fromarray(result["biome"]).save(out / "biome_iberia.png")
    meta = dict(
        result["stats"],
        encoding="height_m = value - 32768；biome 索引见 biomes，255 为海",
        biomes=BIOMES,
    )
    (out / "relief_iberia.json").write_text(
        json.dumps(meta, ensure_ascii=False, indent=1)
    )


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--data", required=True, type=Path)
    ap.add_argument("--etopo", required=True, type=Path)
    ap.add_argument("--coastline", required=True, type=Path)
    ap.add_argument("--out", required=True, type=Path)
    ap.add_argument("--figures", required=True, type=Path)
    args = ap.parse_args()
    result = build(args.data, args.etopo)
    coast = read_shp_lines(args.coastline)
    save_products(result, args.out)
    args.figures.mkdir(parents=True, exist_ok=True)
    figures(result, coast, args.figures)
    (args.figures / "relief_trial_stats.json").write_text(
        json.dumps(result["stats"], ensure_ascii=False, indent=1)
    )
    print(json.dumps(result["stats"], ensure_ascii=False, indent=1))


if __name__ == "__main__":
    main()
