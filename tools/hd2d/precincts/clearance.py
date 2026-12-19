"""共用的场地排布。保留净空的单位为米，检查的是整件轮廓，不只是树干。"""

from math import ceil, floor
import numpy as np


class Space:
    def __init__(self, blocked, doors, routes=(), fronts=()):
        self.quarter = np.repeat(np.repeat(blocked, 4, 0), 4, 1)
        self.doors = doors
        self.fronts = fronts
        self.shadows = []
        for a, b, c, d, r in routes:
            x, y, u, v = self.rect(
                (min(a, c) - r, min(b, d) - r, max(a, c) + r, max(b, d) + r)
            )
            z, t = np.mgrid[y:v, x:u] / 4 + 0.125
            s = np.clip(
                ((t - a) * (c - a) + (z - b) * (d - b))
                / max(0.001, (c - a) ** 2 + (d - b) ** 2),
                0,
                1,
            )
            self.quarter[y:v, x:u] |= (
                np.hypot(t - a - s * (c - a), z - b - s * (d - b)) < r + 0.08
            )

    @staticmethod
    def rect(box):
        x, z, u, v = box[:4]
        return (
            max(0, floor(x * 4)),
            max(0, floor(z * 4)),
            min(384, ceil(u * 4)),
            min(384, ceil(v * 4)),
        )

    def place(self, box):
        x, z, u, v, h = box
        if x < 0.2 or z < 0.2 or u > 95.8 or v > 95.8:
            return False
        # 取低于常规 44° 的巡游镜头，投影不能扫过后排门窗，包括不带功能的侧屋。
        top = z - h / 0.78
        for a, b, c in self.fronts:
            if x < c + 0.42 and u > a - 0.42 and v > b and top < b + 0.65:
                return False
        for a, b, c, d in self.shadows:
            if x < c + 0.12 and u > a - 0.12 and v > b and top < d:
                return False
        for a, b in self.doors:
            if (
                x < a + 2.45
                and u > a - 1.75
                and v > b - 0.5
                and z < b + max(2.5, h / 0.96568 + 1)
            ):
                return False
        a, b, c, d = self.rect((x - 0.09, z - 0.09, u + 0.09, v + 0.09))
        if self.quarter[b:d, a:c].any():
            return False
        self.shadows.append((x, top, u, v))
        self.quarter[b:d, a:c] = True
        return True


def pilot(n):
    from districts import lots, roads
    from passages import corridors
    from layout import data, doors, ROOT
    import json

    raw = data(n)
    tiles = json.loads(
        (ROOT / f"content/hd2d/tileset_{raw['tileset_id']}.json").read_text()
    )["tiles"]
    wet = np.array(
        [q["category"] in ("water", "coast", "sail", "hull", "quay") for q in tiles]
    )
    blocked = wet[np.reshape(raw["tiles"], (96, 96))]
    if n == 1:
        blocked[33:47, 32:46] = False
        blocked[:10] = True
    if n == 98:
        blocked[50:52, 56:59] = False
    if n == 94:
        blocked[83:89, 36:47] = True
    for x, z in doors(n).values():
        blocked[z + 1 : z + 4, max(0, x - 1) : x + 3] = True
    for x, z, w, d, _ in lots[n]:
        blocked[z : z + d, x : x + w] = True
    for x, z, w, d in corridors(lots[n]):
        blocked[max(z, 0) : z + d, max(x, 0) : x + w] = True
    x, z = doors(n)[3]
    blocked[z + 2 : z + 6, x - 2 : x + 4] = True
    return Space(
        blocked,
        [(x + 1, z + 2) for x, z in doors(n).values()],
        roads[n],
        [(x, z + d, x + w) for x, z, w, d, _ in lots[n]],
    )


def candidates(limit):
    return sorted(
        (
            (i, j)
            for i in range(-limit, limit + 1)
            for j in range(-limit, limit + 1)
            if i * i + j * j <= limit * limit
        ),
        key=lambda p: p[0] ** 2 + p[1] ** 2,
    )
