"""以补丁生效后的设施与水线为准划地块，先给码头、门前、行人和宫城留空。"""

from collections import deque
from pathlib import Path
import json
import numpy as np
from layout import ROOT, data, OLD_SILLS
from passages import space_out, alleys

WORLD = "DEC-HARBOR-DISTRICTS"
REGIONS = json.loads(Path(__file__).with_name("regions.json").read_text())
TILES = [
    json.loads((ROOT / f"content/hd2d/tileset_{i}.json").read_text())["tiles"]
    for i in range(7)
]
PATCH_FILE = ROOT / "content/maps/city_patches.json"
WALL = [93, 91, 183, 61, 74, 73, 75]
GROUND = [4, 5, 6, 4, 4, 4, 6]
# 王城与围墙用原来的专用模型，北区不参加街屋切分。
CASTLES = {2: 33, 8: 32, 29: 33, 33: 32}


# 只有这两座城的门框间仅余两格，旅馆向西移，保留码头出生点和行会位置。
INN_SHIFT = {51: 3, 85: 4}


def original(n):
    raw = data(n)
    ds = {
        int(d["building_id"]): (d["x"], d["y"])
        for d in raw["doors"]
        if 0 <= d["x"] < 95 and 0 <= d["y"] < 95 and (d["x"] or d["y"])
    }
    t = np.array(raw["tiles"]).reshape(96, 96)
    for p in json.loads(PATCH_FILE.read_text())["patches"]:
        if p["map_id"] != n or p["decision"] == WORLD:
            continue
        before = t.copy()
        for x, y, w, h, k in p["fill"]:
            t[y : y + h, x : x + w] = k
        for b in p["blocks"]:
            x, y, w, h = b["from"]
            a, c = b["to"]
            t[c : c + h, a : a + w] = before[y : y + h, x : x + w]
        for q in p["doors"]:
            ds[q["building_id"]] = tuple(q["to"])
    return t, ds, raw


def paths(tiles, ds, raw):
    _, a, b, c = raw["collision_meta"]
    ok = (
        (tiles[1:, :-1] < b)
        & (tiles[1:, 1:] < c)
        & ((tiles[1:, 1:] < a) | (tiles[1:, 1:] >= b))
    )
    x, y = ds[3]
    start = (x, y + 1)
    q = deque([start])
    prev = {start: None}
    while q:
        x, y = q.popleft()
        for k in ((x, y + 1), (x - 1, y), (x + 1, y), (x, y - 1)):
            i, j = k
            if (
                k in prev
                or not (0 <= i < 95 and 0 <= j < 95)
                or not ok[j, i]
                or k in ds.values()
            ):
                continue
            prev[k] = (x, y)
            q.append(k)
    return prev


def plan(n, protect=False):
    base, ds, raw = original(n)
    source = ds.copy()
    if n in INN_SHIFT:
        x, y = ds[4]
        ds[4] = (x - INN_SHIFT[n], y)
    ts = raw["tileset_id"]
    t = base.copy()
    kind = np.array([v["category"] for v in TILES[ts]])[base]
    coast = np.isin(kind, ["water", "sail", "hull", "coast", "quay"])
    keep = coast.copy()
    keep[: CASTLES.get(n, 0)] = True
    floor = GROUND[ts]
    if n == 100:
        keep[49:58, 33:66] = True
        keep[34:44, 34:64] = True
    else:
        t[
            ~keep
            & np.isin(kind, ["wall", "window", "door", "roof", "sign", "arch", "tree"])
        ] = floor
        t[~keep & np.isin(base, OLD_SILLS.get(ts, ()))] = floor
    reserve = keep.copy()
    if n == 33:
        reserve[49:57, 61:73] = True
    for key, (x, y) in ds.items():
        if key == 5:
            continue
        pad = 5 if key == 3 else 3
        reserve[y + 1 : y + 1 + pad, max(0, x - 2) : x + 4] = True
    if protect:
        walk = paths(base, ds, raw)
        for x, y in ds.values():
            pt = (x, y + 1)
            while pt is not None:
                i, j = pt
                reserve[j + 1, i : i + 2] = True
                pt = walk[pt]
    occupied = np.zeros_like(reserve)
    lots = []

    def plot(x, y, w, h, key):
        assert not occupied[y : y + h, x : x + w].any()
        occupied[y : y + h, x : x + w] = True
        reserve[max(0, y - 1) : y + h + 1, max(0, x - 1) : x + w + 1] = True
        lots.append((x, y, w, h, key))

    if n == 100:
        # 原调换过的船台、守卫与两整块民居保留原有占地。
        lots = [
            (36, 37, 6, 4, -1),
            (56, 37, 6, 4, -1),
            (39, 51, 8, 4, 3),
            (58, 51, 6, 4, -1),
        ]
    else:
        # 预留其余门轴，再从大到小枚举，水边和相邻门允许不对称的开间。

        for key, (x, y) in sorted(ds.items(), key=lambda item: item[1][1]):
            if key == 5:
                continue
            unavailable = reserve.copy()
            for other, (a, b) in ds.items():
                if key != other and other != 5:
                    unavailable[max(0, b - 3) : b + 2, max(0, a - 1) : a + 4] = True
            target = {
                7: (15, 10),
                10: (12, 9),
                3: (8, 6),
                2: (8, 6),
                6: (11, 7),
                4: (11, 8),
            }.get(key, (9, 7))
            tw, th = target
            options = []
            for depth in range(3, th + 1):
                for w in range(3, tw + 1):
                    for left in range(1, w - 1):
                        if key == 7 and left * 2 != w:
                            continue
                        start = x + 1 - left
                        if start < 0 or start + w > 96 or y - depth + 1 < 0:
                            continue
                        if unavailable[y - depth + 1 : y + 1, start : start + w].any():
                            continue
                        score = (
                            w
                            + depth * 1.36
                            - abs(left - w / 2) * 1.3
                            - abs(w / depth - tw / th)
                        )
                        options.append((score, start, w, depth))
            if not options:
                raise ValueError((n, key, x, y))
            _, u, w, h = max(options)
            plot(u, y + 1 - h, w, h, key)
        # 第乌造船厂与行会的墙角错开，保留船台原有进深。
        if n == 81:
            lots = [
                (36, z, x + w - 36, d, k)
                if k == 6
                else (x, z, 33 - x, d, k)
                if k == 2
                else (x, z, w, d, k)
                for x, z, w, d, k in lots
            ]
        # 波尔多的府邸和旅馆相接，府邸两侧各收一格，保持门楼对称。
        if n == 27:
            lots = [
                (x + 1, z, w - 2, d, k) if k == 7 else (x, z, w, d, k)
                for x, z, w, d, k in lots
            ]
        lots = space_out(lots, ds)
        # 哈瓦那船台与卡塔尔湿岸紧贴巷口，南侧后墙再退一格，不填水岸。
        if n in (44, 78):
            setback = 4 if n == 44 else 2
            lots = [
                (x, z + 1, w, d - 1, k) if k == setback else (x, z, w, d, k)
                for x, z, w, d, k in lots
            ]
        for i, j, side, x, z, w, d in alleys(lots):
            assert (w if side else d) >= 4, (n, lots[i], lots[j])
        for u, v, w, h, key in lots:
            t[v : v + h, u : u + w] = WALL[ts]
            x, y = ds[key]
            a, b = source[key]
            assert u <= x and x + 2 <= u + w and w >= 3, (n, key)
            t[y, x : x + 2] = base[b, a : a + 2]
            t[y + 1, x : x + 2] = floor
    # 只有码头到各入口全都可通行的街区才进入绘制。
    route = paths(t, ds, raw)
    missing = [k for k, (x, y) in ds.items() if (x, y + 1) not in route]
    if missing and not protect:
        return plan(n, True)
    if missing:
        raise ValueError((n, "未到达门前", missing))
    return base, ds, raw, t, kind, coast, lots, route


if __name__ == "__main__":
    from districts import names

    for i in range(2, 101):
        if i in names:
            continue
        try:
            plan(i)
        except ValueError as e:
            print(e)
