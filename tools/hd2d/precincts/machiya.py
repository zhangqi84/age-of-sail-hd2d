"""堺的木造町屋。参照 city_japan_b 的 v5 审定图重建。"""

from mesh import box, face, rod, rng, S
from garden import tuft
from eastern import screen


def plank(x, z, w, d, y, rise, stones):
    # 木板搭接顺坡，通长压条。坡上的小石错开，接触处有深色底。
    for s in S:

        def point(a, t):
            return (x + a, y + rise * t, z + s * d * 0.5 * (1 - t))

        count = max(1, round(d / 1.56))
        for j in range(count):
            a = j / count
            b = (j + 1) / count
            m = max(1, round(w / 4.7))
            for i in range(m):
                left = w * (i / m - 0.5)
                right = left + w / m
                face(
                    "tile",
                    [point(left, a), point(right, a), point(right, b), point(left, b)],
                    (0, 1, 0),
                    [(0, 0), (3.2, 0), (3.2, 0.75), (0, 0.75)],
                )
            if j:
                rod("shade", point(-w * 0.5, a), point(w * 0.5, a), 0.039, n=4)
        box("shade", x, z + s * d * 0.5, y - 0.12, w, 0.097, 0.15)
        side = x + s * w * 0.5
        face(
            "wall",
            [
                (side, y - 0.13, z - d * 0.5),
                (side, y - 0.13, z + d * 0.5),
                (side, y + rise, z),
            ],
            (s, 0, 0),
        )
        for t in S:
            rod("shade", point(t * w * 0.5, 0), point(t * w * 0.5, 1), 0.072, n=4)
        if stones:
            for j in range(stones):
                a = w * ((j + 0.34 + rng.uniform(-0.18, 0.31)) / stones - 0.5)
                u, v, b = point(a, rng.uniform(0.18, 0.88))
                rod("shade", (u, v - 0.04, b), (u, v + 0.043, b), 0.176, 0.171, n=6)
                tuft(
                    u,
                    v + 0.067,
                    b,
                    0.136,
                    0.09,
                    [["shade"], ["darkstone"], ["stone"]],
                    5,
                )
    box("timber", x, z, y + rise - 0.013, w + 0.08, 0.27, 0.16)
    box("shade", x, z, y + rise + 0.136, w + 0.11, 0.31, 0.042)


def shop(key, w, d, x):
    row = key in ("nagaya", "row", "work")
    doors = max(2, round(w / 5.34)) if row else 1
    front = -0.83
    wide = w - 0.46
    depth = d - 1.16
    z = front - depth / 2
    tall = key in ("yashiki", "za", "yado", "kin", "ichiba", "tall")
    h = 4.12 if tall else 3.45 if key not in ("low", "work") else 3.17
    # 一层中间留出真门洞，侧间按开间选格子、店板、见世棚。
    box("darkstone", x, z, 0, wide + 0.14, depth + 0.08, 0.125)
    box("timber", x, z - 0.69, 0.1, wide, depth - 1.38, 2.35)
    box("wall", x, z, 2.41, wide, depth, h - 2.41)
    for s in S:
        box("timber", x + s * (wide / 2 - 0.05), z, 0.09, 0.12, depth, h - 0.11)
        for j in range(3):
            box("shade", x + s * wide * 0.5, z, 0.21 + j * 0.95, 0.11, depth, 0.08)
    for yy in [2.34, 2.63, h - 0.22]:
        box("timber", x, front + 0.064, yy, wide + 0.14, 0.199, 0.153)
    spacing = wide / doors
    for i in range(doors):
        a = x + spacing * (i + 0.5 - doors / 2) if row else 0
        box("shade", a, front - 1.32, 0.12, 2.1, 0.1, 2.21)
        box("darkstone", a, front - 0.43, 0.063, 2.09, 2.11, 0.074)
        for s in S:
            box("timber", a + s * 1.038, front - 0.65, 0, 0.117, 1.47, 2.47)
            box("oak", a + s * 1.04, front + 0.083, 0.086, 0.16, 0.18, 2.36)
        # 半暖帘。布的前缘退在柱后，露出门槛。
        for j in range(6):
            u = a + (j - 2.5) * 0.329
            box("trim", u, front - 0.12, 1.956, 0.313, 0.054, 0.413)
            box("sand", u, front - 0.085, 2.23, 0.313, 0.026, 0.04)
        for s in S:
            stop = x + wide * ((i + int(s > 0)) / doors - 0.5)
            span = abs(stop - a) - 1.08
            if span < 0.2:
                continue
            bays = max(1, round(span / 2.12))
            for j in range(bays):
                b = span / bays
                c = a + s * (1.08 + b * (j + 0.5))
                box("timber", c, front - 0.16, 0.12, b, 0.21, 2.24)
                box(
                    "oak",
                    c + s * (b / 2 - 0.065),
                    front + 0.072,
                    0.13,
                    0.144,
                    0.19,
                    2.26,
                )
                if j == 0 and (
                    (
                        s < 0
                        and key in ("za", "ichiba", "work", "sake", "wharf", "yashiki")
                    )
                    or (s > 0 and key in ("mise", "yado", "kin"))
                ):
                    box("shade", c, front, 0.73, b - 0.18, 0.12, 1.51)
                    for k in range(4):
                        box(
                            "oak",
                            c,
                            front + 0.056,
                            1.45 + k * 0.22,
                            b - 0.17,
                            0.068,
                            0.207,
                        )
                    box("oak", c, front + 0.258, 0.72, b - 0.099, 0.79, 0.118)
                    for t in S:
                        box(
                            "timber",
                            c + t * b * 0.38,
                            front + 0.51,
                            0.04,
                            0.094,
                            0.097,
                            0.7,
                        )
                else:
                    screen(c, front + 0.012, 0.64, b - 0.19, 1.59, 0.14, "oak")
                    for k in range(3):
                        box(
                            "oak",
                            c,
                            front + 0.04,
                            0.144 + k * 0.16,
                            b - 0.14,
                            0.076,
                            0.148,
                        )
    count = max(3, round(wide / 1.44))
    for j in range(count):
        a = x + wide * ((j + 0.5) / count - 0.5)
        box("shade", a, front + 0.031, 2.78, 0.123, 0.052, h - 3.048)
    # 二层腰下只有一条连续板庇。
    for j in range(4):
        box(
            "tile",
            x,
            front + 0.11 + j * 0.197,
            2.59 - 0.063 * j,
            wide + 0.23,
            0.206,
            0.076,
        )
    box("shade", x, front + 0.74, 2.355, wide + 0.28, 0.073, 0.089)
    plank(
        x,
        z,
        w - 0.11,
        d - 0.45,
        h,
        min(2.29, d * 0.245),
        max(2, min(5, round(w * 0.41))),
    )
