"""泉州。比照精修版 jn_shop、jn_house、jn_court_s、jn_dock 的街向与开间重新建模。"""

from mesh import S, box, face, rod
from eastern import lantern


def roof(x, z, w, d, h, parapet):
    # 硬山双坡，四段举折。每米四道瓦，垄线从檐口连到脊顶。
    rise = d * 0.246
    profile = [(0, 0), (0.2, 0.1), (0.5, 0.38), (0.8, 0.74), (1, 1)]
    cols = round(w * 4)
    for s in S:

        def p(i, j):
            t, f = profile[j]
            u = i / cols - 0.5
            return (
                x + u * w,
                h + f * rise + (2 * abs(u)) ** 14 * (0.072 + 0.16 * t),
                z + s * d / 2 * (1 - t),
            )

        for j in range(4):
            for i in range(cols):
                a, b, c, e = p(i, j), p(i + 1, j), p(i + 1, j + 1), p(i, j + 1)
                f = 3.2 * (profile[j + 1][0] - profile[j][0])
                face(
                    "tile",
                    [a, b, c, e],
                    (0, 1, 0),
                    [(0, f), (0.063, f), (0.063, 0), (0, 0)],
                )
                # 半圆盖瓦，折线高光与板瓦接缝错开。
                rod("clay", a, e, 0.042, n=5)
                if j == 0:
                    rod("ridge", a, b, 0.077, n=6)
                    rod("clay", a, (a[0], a[1] - 0.015, a[2] + s * 0.09), 0.059, n=6)
                if j == 3 and s == 1:
                    rod("ridge", e, c, 0.156, n=7)
                    rod(
                        "clay",
                        (e[0], e[1] + 0.143, z),
                        (c[0], c[1] + 0.143, z),
                        0.063,
                        n=6,
                    )
            for i in [0, cols]:
                u, v = p(i, j), p(i, j + 1)
                face(
                    "wall",
                    [u, v, (v[0], h - 0.19, v[2]), (u[0], h - 0.19, u[2])],
                    (1 if i else -1, 0, 0),
                )
                if not parapet:
                    rod("ridge", u, v, 0.09, n=5)
    box("shade", x, z, h - 0.15, w, d, 0.151)
    if parapet:
        for s in S:
            u = x + s * (w / 2 + 0.088)
            # 两侧封火墙向街面伸出，三叠山墙由独立的瓦帽压顶。
            for k, (f, r) in enumerate([(1, 0.36), (0.68, 0.72), (0.34, 1.0)]):
                cap = h + rise * r + 0.46
                span = d * f + 0.38
                box(
                    "wall",
                    u,
                    z,
                    0 if not k else h,
                    0.28,
                    span,
                    cap if not k else cap - h,
                    0.007 * k,
                )
                box("ridge", u, z, cap, 0.40, span + 0.17, 0.12)
                for t in S:
                    box("clay", u + t * 0.126, z, cap + 0.12, 0.088, span + 0.17, 0.088)
                if not k:
                    box("darkstone", u, z, 0, 0.32, span + 0.03, 0.48)


def window(x, z, y, w, h, cols=3):
    box("shade", x, z, y, w, 0.075, h)
    box("ivory", x, z + 0.042, y + 0.056, w - 0.1, 0.031, h - 0.11)
    for j in range(1, cols):
        box("timber", x + w * (j / cols - 0.5), z + 0.071, y, 0.036, 0.041, h)
    for j in (1, 2):
        box("timber", x, z + 0.072, y + h * j / 3, w, 0.042, 0.032)


def slab(x, z, w, d, h):
    box("wall", x, z - d / 2, 0, w, d, h)
    box("darkstone", x, z - d / 2, 0, w + 0.042, d + 0.042, 0.47)
    box("trim", x, z + 0.03, 0.47, w, 0.057, 0.11)
    box("trim", x, z + 0.01, h - 0.42, w, 0.047, 0.21)


def sign(x, z, y):
    box("gold", x, z, y, 1.64, 0.065, 0.45)
    box("shade", x, z + 0.046, y + 0.048, 1.54, 0.055, 0.35)


def door(x, z, y, w, h, mat):
    box("shade", x, z, y, w + 0.25, 0.16, h + 0.13)
    for j in range(10):
        box(mat, x + (j - 4.5) * w / 10, z + 0.086, y, w * 0.096, 0.07, h)
    for s in S:
        rod(
            "gold",
            (x + s * 0.128, y + 1, z + 0.115),
            (x + s * 0.128, y + 1, z + 0.168),
            0.05,
            n=8,
        )


def residence(x, w, d, dock):
    h = 3.02 if dock else 3.21
    z = -0.48
    slab(x, z, w - 0.21, d - 0.89, h)
    roof(x, -d / 2, w, d, h, False)
    door(x, z, 0.26 if dock else 0.07, 1.46, 2.13, "oak")
    for s in S:
        window(x + s * (w / 4 + 0.43), z + 0.042, 1.03, min(1.31, w / 2 - 1.36), 1.12)
        box("red", x + s * 0.995, z + 0.062, 0.42, 0.154, 0.065, 1.53)
        if dock:
            lantern(x + s * 1.31, 2.34, -0.15, 0.147)
    if dock:
        box("ridge", x, z + 0.19, 2.55, 2.26, 0.61, 0.14)
        for j in range(2):
            box("stone", x, z + 0.175, 0.14 * j, 2.15 - j * 0.19, 0.47 - j * 0.18, 0.14)


def courtyard(w, d, temple):
    h = 4.44
    z = -0.86
    slab(0, z, w - 0.54, d - 1.41, h)
    roof(0, -d / 2, w - 0.65, d - 0.46, h, True)
    box("brick", 0, z + 0.12, 0, 4.01, 0.31, 2.73)
    box("stone", 0, z + 0.38, 0, 2.46, 0.67, 0.17)
    door(0, z + 0.33, 0.17, 1.94, 2.28, "red" if temple else "shade")
    for s in S:
        lantern(s * 1.51, 2.16, z + 0.58, 0.155)
        for i in range(3):
            for j in range(3):
                rod(
                    "gold",
                    (s * (0.23 + i * 0.265), 0.67 + 0.56 * j, z + 0.45),
                    (s * (0.23 + i * 0.265), 0.67 + 0.56 * j, z + 0.494),
                    0.026,
                    n=6,
                )
    box("ridge", 0, z + 0.36, 2.64, 3.82, 0.84, 0.134)
    for j in range(17):
        u = (j - 8) * 0.221
        rod("clay", (u, 2.78, z + 0.8), (u, 2.96, z), 0.069, n=6)
    sign(0, z + 0.09, 3.14)


def storefront(x, w, d, bays, h, variant):
    z = -0.74
    slab(x, z, w - 0.33, d - 1.24, h)
    roof(x, -d / 2, w - 0.59, d - 0.46, h, True)
    box("shade", x, z + 0.077, 0.27, w - 0.62, 0.16, 2.03)
    span = (w - 0.75) / bays
    for j in range(bays):
        k = j - bays // 2
        u = x + span * k
        if k or variant:
            window(u, z + 0.057, 3.02, min(span * 0.61, 1.16), 0.87)
        else:
            sign(x, z + 0.094, 3.2)
        for a in range(8):
            if not k and a in (3, 4, 5):
                continue
            box(
                "timber" if not k or abs(k) == 2 else "oak",
                u + span * ((a + 0.5) / 8 - 0.5),
                z + 0.18,
                0.32,
                span / 8 - 0.017,
                0.084,
                1.98,
            )
        if abs(k) == (1 if bays == 3 else 2):
            window(u, z + 0.245, 1.14, span - 0.19, 1.02, 5)
        for s in S:
            if s == 1 or j == 0:
                col = u + s * span / 2
                box("timber", col, z + 0.219, 0.31, 0.13, 0.178, 2.02)
                box("stone", col, z + 0.22, 0.31, 0.165, 0.195, 0.28)
    for s in S:
        lantern(x + s * (span / 2 + 0.19), 1.98, z + 0.45, 0.146)
    box("timber", x, z + 0.34, 2.31, w - 0.6, 0.81, 0.18)
    for i in range(4):
        box("oak", x, z + 0.68 - 0.19 * i, 2.48 + i * 0.058, w - 0.58, 0.214, 0.061)
    box(
        "red",
        x + (1 if variant else -1) * (w / 2 - 0.62),
        z + 0.19,
        2.81,
        0.34,
        0.094,
        1.06,
    )
    for i in range(bays * 2):
        box(
            "stone",
            x + (i + 0.5 - bays) * span / 2,
            z + 0.266,
            0,
            span / 2 - 0.014,
            0.63,
            0.32,
        )


def shop(key, w, d, mid):
    if key in ("temple", "guild"):
        courtyard(w, d, key == "temple")
    elif key == "docks":
        residence(0, w - 0.15, d - 0.17, True)
    elif key in ("inn", "bank", "wines"):
        # 同一地块内的矮宅和高铺各有自己的屋面，功能门始终位于高铺中轴。
        width = 2 * (mid + w / 2)
        small = w - width
        residence(-width / 2 - small / 2, small - 0.12, 5.35, False)
        storefront(0, width, d, 3, 4.71, key == "inn")
    else:
        storefront(
            0,
            w,
            d,
            5 if key == "market" else 3,
            4.64 if key != "yard" else 4.1,
            key == "salon",
        )
