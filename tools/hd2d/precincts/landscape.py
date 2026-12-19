"""全港布局。路面、通行保护带和道具净空取自同一张米制平面。"""

from collections import Counter
import io
import random
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from clearance import Space
from passages import corridors
from town import CASTLES, paths
import mesh
import garden
import streets


def distribute(n, snapshot, region):
    base, ds, raw, t, kind, coast, lots, route = snapshot
    stops = []
    rows = []
    wet = coast.copy()
    placed = np.zeros_like(wet)
    protected = np.zeros_like(wet)
    for x, z, w, d, key in lots:
        placed[z : z + d, x : x + w] = True
    if n == 100:
        placed[41:43, 36:42] = True
        placed[41:43, 56:62] = True
        placed[55:57, 58:64] = True
        placed[55:57, 39:47] = True
    if n in CASTLES:
        protected[: CASTLES[n]] = True
    if n == 33:
        protected[49:57, 61:73] = True
    if n == 100:
        protected[49:59, 32:66] = True
        protected[34:43, 34:64] = True
    for key, (a, b) in ds.items():
        protected[b + 1 : b + 5, max(0, a - 2) : a + 4] = True
        if key == 3:
            protected[b + 1 : b + 7, max(0, a - 3) : a + 5] = True
        stops.append((a + 1, b + 1))
        pt = (a, b + 1)
        while pt is not None:
            i, j = pt
            rows.append((i + 1, j + 1.5))
            pt = route[pt]
    # 入口往南小广场连接主街。路宽随共用人流和路口变化。
    lane = Image.new("L", (384, 384))
    draw = ImageDraw.Draw(lane)
    for (a, b), count in Counter(rows).items():
        r = 8 if count > 3 else 6
        x, y = int(a * 4), int(b * 4)
        draw.rectangle((x - r, y - r, x + r - 1, y + r - 1), fill=255)
    for x, y in stops:
        draw.rectangle((x * 4 - 9, y * 4 - 2, x * 4 + 8, y * 4 + 12), fill=255)
    if n == 100:
        draw.line([(156, 164), (156, 182), (237, 182), (237, 164)], 255, 12)
        draw.line([(179, 182), (179, 234), (146, 234)], 255, 14)
        draw.line([(247, 182), (247, 234), (179, 234)], 255, 12)
    if n in CASTLES:
        x, z = ds[5]
        draw.line(
            [(4 * (x + 1), 4 * (z + 1)), (4 * (x + 1), 4 * (CASTLES[n] + 1))], 255, 19
        )
    for x, z, w, d in corridors(lots):
        draw.rectangle((4 * x, 4 * z, 4 * (x + w) - 1, 4 * (z + d) - 1), fill=255)
    no_road = wet | placed
    lane = np.array(lane) > 0
    lane[np.repeat(np.repeat(no_road, 4, axis=0), 4, axis=1)] = False
    fronts = [(x, z + d, x + w) for x, z, w, d, _ in lots]
    space = Space(wet | placed | protected, stops, fronts=fronts)
    space.quarter |= (
        np.asarray(
            Image.fromarray(lane.astype("uint8")).filter(ImageFilter.MaxFilter(5))
        )
        > 0
    )
    # 整体投影间留缝，树干与箱底对应的碰撞格还需避开角色站位。
    ts = raw["tileset_id"]
    marker = [114, 111, 40, 64, 51, 49, 30][ts]
    rand = random.Random(222 + n)
    seed = 1000 + n
    mesh.rng.seed(seed)
    garden.bounds.clear()
    mesh.verts.clear()
    mesh.indices.clear()
    mesh.TEX = small_atlas()
    tropical = region.startswith(
        ("sea_", "india", "swahili", "africa", "americas")
    ) or region in (
        "islamic",
        "sahel",
    )
    candidates = []
    for x, z, w, d, key in lots:
        if key < 0:
            continue
        s = rand.choice([-1, 1])
        for j in range(2):
            u = x + w + 2 if s > 0 else x - 3
            candidates.append(
                (u, z + d + 1, "stand" if j == 0 and key in (0, 1, 4, 6) else "goods")
            )
            candidates.append((u, z + d // 2, "tree"))
            s = -s
    for u, v in stops:
        candidates.extend([(u - 5, v + 4, "tree"), (u + 5, v + 4, "tree")])
    for j in range(36 if n != 100 else 25):
        candidates.append(
            (
                rand.randrange(3, 93),
                rand.randrange(max(5, CASTLES.get(n, 0)), 91),
                "tree",
            )
        )
    done = []
    for i, (a, b, k) in enumerate(candidates):
        if k == "goods" and sum(x[2] == "goods" for x in done) >= 6:
            continue
        start = len(mesh.verts)
        idx = len(mesh.indices)
        x, z = a + 0.5, b + 0.5
        if k == "tree":
            if tropical and i % 4 != 0:
                streets.palm(x, z, rand.uniform(3.35, 5.15))
            elif region in ("japan", "china"):
                streets.pine_tree(x, z, rand.uniform(0.63, 0.92))
            else:
                garden.plant(
                    x,
                    z,
                    "pine"
                    if region == "north_europe"
                    else rand.choice(["orange", "cypress"]),
                    rand.uniform(0.69, 1.05),
                    0,
                )
        elif k == "stand":
            streets.stall(
                x,
                z,
                98
                if region == "japan"
                else 94
                if region == "china"
                else 86
                if tropical
                else 1,
            )
        else:
            streets.cargo(x, z, 86 if tropical else 1)
        garden.extent(start)
        left, back, right, front, h = garden.bounds.pop()
        w = 1 if k == "stand" else 0
        for dx, dz in OFFSETS:
            box = [left + dx, back + dz, right + dx, front + dz, h]
            if not space.place(
                [
                    min(left, a - w) + dx,
                    min(back, b) + dz,
                    max(right, a + w + 1) + dx,
                    max(front, b + 1) + dz,
                    h,
                ]
            ):
                continue
            for j in range(start, len(mesh.verts)):
                pt = mesh.verts[j]
                mesh.verts[j] = (pt[0] + dx, pt[1], pt[2] + dz, *pt[3:])
            garden.bounds.append([round(q, 2) for q in box])
            done.append((a + dx, b + dz, k))
            if n != 100:
                t[b + dz, a + dx - w : a + dx + w + 1] = marker
            break
        else:
            del mesh.verts[start:]
            del mesh.indices[idx:]
    reach = paths(t, ds, raw)
    assert all((a, b + 1) in reach for a, b in ds.values()), n
    return lane, placed, done, garden.bounds.copy()


OFFSETS = sorted(
    ((x, z) for x in range(-5, 6) for z in range(-5, 6) if x * x + z * z <= 25),
    key=lambda p: p[0] * p[0] + p[1] * p[1],
)


def small_atlas():
    if not hasattr(small_atlas, "cache"):
        buf = io.BytesIO()
        Image.open(io.BytesIO(mesh.TEX)).resize(
            (768, 384), Image.Resampling.LANCZOS
        ).save(buf, "JPEG", quality=89)
        small_atlas.cache = buf.getvalue()
    return small_atlas.cache


def paint(n, region, wet, lane, placed, done, path):
    tropical = region.startswith(("sea_", "india", "swahili", "africa", "americas"))
    dry = region in ("sahel", "islamic", "africa_outpost", "ottoman")
    cold = region in ("north_europe", "japan", "china")
    soil = [185, 145, 99] if dry else [164, 133, 92] if tropical else [158, 140, 112]
    grass = [149, 139, 78] if dry else [93, 125, 58] if tropical else [103, 122, 70]
    rock = [185, 155, 113] if dry else [140, 139, 129] if cold else [173, 149, 116]
    if region in ("sea_native", "americas_native", "africa_native"):
        rock = [179, 136, 88]
    size = 1152
    rng = np.random.default_rng(n)

    def resize(a):
        return np.asarray(
            Image.fromarray(np.asarray(a, dtype="f")).resize(
                (size, size), Image.Resampling.BILINEAR
            )
        )

    def blur(a, j):
        return (
            resize(
                np.asarray(
                    Image.fromarray(a.astype("uint8") * 255).filter(
                        ImageFilter.GaussianBlur(j)
                    )
                )
            )
            / 255
        )

    fine = rng.standard_normal((size, size), dtype="f")
    noise = resize(rng.standard_normal((144, 144))) + 0.68 * resize(
        rng.standard_normal((27, 27))
    )
    lane_blur = blur(lane, 0.68)
    path_edge = blur(lane, 7)
    base = blur(placed, 1.6)
    footprints = placed.copy()
    for x, z, k in done:
        footprints[z, x] = True
    shade = blur(footprints, 0.49)
    meadow = np.clip(0.78 + 0.19 * noise - 0.15 * base - 1.48 * path_edge, 0.02, 1)
    if dry:
        meadow *= 0.45
    z, x = np.mgrid[:size, :size].astype("f")
    brick = 6 if cold else 5
    u = (x + 6 * (np.floor(z / brick) % 2)) % 12
    line = ((u < 1) | (z % brick < 1)).astype("f")
    if tropical:
        line *= 0.31
    road = np.clip(lane_blur * 1.23 - 0.12 + fine * 0.045, 0, 1)
    coast = blur(wet, 1.48)
    alpha = 1 - resize(wet)
    out = np.empty((size, size, 4), dtype="uint8")
    for i in range(3):
        dirt = soil[i] + meadow * (grass[i] - soil[i])
        dirt = dirt * (1 - coast) + [195, 168, 125][i] * coast
        field = dirt * (1 - road) + road * rock[i] * (1 - 0.20 * line + 0.05 * (u == 1))
        out[:, :, i] = np.clip(
            field * (1 + fine * 0.054 + noise * 0.061 - 0.35 * shade), 0, 255
        )
    out[:, :, 3] = np.clip((alpha - 0.38) * 490, 0, 255)
    # 量化后保留岸线透明度，大图不占用全色 PNG 的文件体积。
    Image.fromarray(out).quantize(
        192, method=Image.Quantize.FASTOCTREE, dither=Image.Dither.NONE
    ).save(path)
