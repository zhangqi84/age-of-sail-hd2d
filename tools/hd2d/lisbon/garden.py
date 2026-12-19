"""分枝伞松、柏树和苦橙树。树冠由带明暗层次的低多边形簇组成。"""

from mesh import rng, S, tau, cos, sin, face, box, rod, export
from mesh import verts
from plan import gardens, trees, stalls, fountains


def tuft(x, y, z, r, h, tones, n=7):
    rings = []
    for k, (a, b) in enumerate(
        [(-0.93, 0.42), (-0.21, 0.95), (0.55, 0.79), (0.98, 0.24)]
    ):
        pts = []
        for j in range(n):
            t = tau * (j + 0.21 * k + rng.uniform(-0.09, 0.09)) / n
            d = r * b * rng.uniform(0.8, 1.16)
            pts.append(
                (x + cos(t) * d, y + (a + rng.uniform(-0.13, 0.13)) * h, z + sin(t) * d)
            )
        if rings:
            last = rings[-1]
            for j in range(n):
                m = rng.choice(tones[k - 1])
                face(m, [last[j], last[j - 1], pts[j - 1], pts[j]])
        rings.append(pts)
    face(tones[-1][-1], rings[-1][::-1])
    face(tones[0][0], rings[0])


pine = [["dark"], ["tree", "tree", "dark"], ["tree", "green", "olive"]]
leaf = [["dark"], ["leaf", "leaf", "tree"], ["lit", "leaf", "olive"]]
bounds = []


def extent(start):
    pts = verts[start:]
    bounds.append(
        [round(min(v[i] for v in pts), 2) for i in [0, 2]]
        + [round(max(v[i] for v in pts), 2) for i in [0, 2, 1]]
    )


def tree(x, z, kind, scale=1, y=0):
    start = len(verts)
    plant(x, z, kind, scale, y)
    if 0 < x < 96 and z > 8:
        extent(start)


def plant(x, z, kind, scale, y):
    s = scale * rng.uniform(0.9, 1.08)
    top = 5.1 if kind == "pine" else 2.68
    if kind == "cypress":
        rod("timber", (x, y, z), (x, y + s * 3, z), 0.14, 0.06)
        for i in range(5):
            tuft(
                x + 0.06 * cos(i * 3),
                y + s * (1.54 + i * 0.81),
                z + 0.05 * sin(i * 2),
                s * (0.81 - 0.114 * i),
                s * 1.15,
                pine,
                9,
            )
        return
    trunk = (x + 0.11 * s, y + s * top * 0.62, z - 0.17 * s)
    rod("timber", (x, y, z), trunk, s * 0.23, s * 0.108)
    for j in range(5):
        t = j * tau / 5
        rod(
            "timber",
            (x + cos(t) * 0.44, y, z + sin(t) * 0.44),
            (x, y + 0.62, z),
            0.069,
            0.093,
            5,
        )
    for i in range(7):
        a = tau * i / 7 + 0.1
        d = (1.35 if kind == "pine" else 0.83) * s
        peak = (
            x + cos(a) * d,
            y + s * (top + rng.uniform(-0.54, 0.13)),
            z + sin(a) * d,
        )
        joint = (
            x + 0.64 * cos(a) * d,
            trunk[1] + rng.uniform(-0.3, 0.43),
            z + 0.64 * sin(a) * d,
        )
        rod("timber", trunk, joint, 0.106 * s, 0.077 * s, 5)
        rod("oak", joint, peak, 0.086 * s, 0.046 * s, 5)
        u, v, w = peak
        tuft(u, v, w, 0.91 * d, 0.85 * s, pine if kind == "pine" else leaf)
        for j in range(3):
            b = a + j - 1
            tuft(
                u + cos(b) * d * 0.68,
                v + 0.19 * s,
                w + sin(b) * d * 0.68,
                0.54 * d,
                0.48 * s,
                pine if kind == "pine" else leaf,
                5,
            )
        if kind == "orange":
            for j in range(3):
                t = a + j * 0.63 - 0.6
                rod(
                    "fruit",
                    (u + cos(t) * d, v - 0.19 + j * 0.11, w + sin(t) * d),
                    (u + cos(t) * d, v - 0.06 + j * 0.11, w + sin(t) * d),
                    0.093,
                    0.07,
                    5,
                )
    tuft(
        x,
        y + s * (top + 0.42),
        z,
        1.48 * s if kind == "pine" else s,
        s * 0.95,
        pine if kind == "pine" else leaf,
        9,
    )


def border(x, z, w, d):
    box("darkstone", x, z, 0, w, d, 0.36)
    box("trim", x, z, 0.33, w + 0.09, d + 0.09, 0.145)
    box("grass" if w > 2 else "earth", x, z, 0.465, w - 0.34, d - 0.34, 0.034)


def orchard(x, z, w, d):
    border(x + w / 2, z + d / 2, w, d)
    for s in S:
        for t in S:
            u = x + w / 2 + s * (w / 2 - 0.29)
            v = z + d / 2 + t * (d / 2 - 0.29)
            box("stone", u, v, 0, 0.67, 0.67, 0.83)
            box("trim", u, v, 0.82, 0.78, 0.78, 0.13)
            rod("trim", (u, 0.94, v), (u, 1.33, v), 0.22, 0.075)
    for i in range(w * 5):
        u = x + rng.uniform(0.5, w - 0.5)
        v = z + rng.uniform(0.48, d - 0.48)
        tuft(u, 0.74, v, rng.uniform(0.28, 0.69), rng.uniform(0.27, 0.44), leaf, 5)
        if i % 3 == 0:
            tuft(u, 0.994, v, 0.19, 0.14, [["leaf"], ["bloom"], ["bloom", "ivory"]], 5)
    if w == 17:
        side = 1 if x > 49 else -1
        for a in [1.3, 4.9, 8.9, 14.1]:
            u = x + (a if side > 0 else w - a)
            if a == 1.3:
                for v in [z + 1.55, z + d - 1.55]:
                    tree(u, v, "cypress", 1.12, 0.47)
            else:
                tree(
                    u,
                    z + d / 2 + rng.uniform(-1, 1),
                    "pine" if a == 8.9 else "orange",
                    0.76,
                    0.47,
                )
    else:
        for i in range(4):
            tree(
                x + (i % 2 + 0.5) * w / 2,
                z + (i // 2 + 0.5) * d / 2,
                "pine" if i == 1 else "orange",
                0.78,
                0.46,
            )


def fountain(x, z, r):
    for h, a, b, m in [
        (0, 1, 0.16, "darkstone"),
        (0.15, 0.92, 0.38, "stone"),
        (0.51, 0.97, 0.13, "trim"),
        (0.64, 0.83, 0.026, "water"),
        (0.65, 0.27, 0.46, "trim"),
        (1.1, 0.24, 0.27, "darkstone"),
        (1.36, 0.46, 0.18, "trim"),
        (1.54, 0.36, 0.04, "water"),
        (1.58, 0.11, 0.45, "trim"),
    ]:
        rod(m, (x, h, z), (x, h + b, z), r * a, n=12)
    for i in range(6):
        t = tau * i / 6
        rod(
            "water",
            (x + r * 0.42 * cos(t), 1.52, z + r * 0.42 * sin(t)),
            (x + r * 0.58 * cos(t), 0.66, z + r * 0.58 * sin(t)),
            0.028,
        )


def stall(x, z, w, m):
    for s in S:
        for t in S:
            rod(
                "timber",
                (x + s * w * 0.47, 0, z + 0.5 + t * 0.49),
                (x + s * w * 0.47, 2.42, z + 0.5 + t * 0.49),
                0.056,
            )
    box("oak", x, z + 0.47, 0.03, w, 0.93, 0.8)
    box("timber", x, z + 0.47, 0.82, w + 0.09, 1, 0.099)
    for i in range(9):
        u = x + w * (i / 9 - 0.5)
        a = w / 9
        c = m if i % 2 == 0 else "ivory"
        for t in S:
            face(
                c,
                [
                    (u, 2.74, z + 0.46),
                    (u + a, 2.74, z + 0.46),
                    (u + a, 2.18, z + 0.46 + t * 0.91),
                    (u, 2.18, z + 0.46 + t * 0.91),
                ],
                (0, 1, 0),
            )
        box(c, u + a / 2, z + 1.37, 2.01, a, 0.056, 0.18)
        for j in range(3):
            rod(
                ["fruit", "gold", "green"][i // 3],
                (u + 0.13, 0.9, z + j * 0.24 + 0.22),
                (u + 0.13, 1.1, z + j * 0.24 + 0.22),
                0.13,
                0.087,
                6,
            )


def build():
    for r in gardens:
        orchard(*r)
    for x, z, k in trees:
        border(x + 0.5, z + 0.5, 1, 1)
        tree(x + 0.5, z + 0.5, k, 0.88, 0.45)
    for row in stalls:
        start = len(verts)
        stall(*row)
        extent(start)
    for row in fountains:
        start = len(verts)
        fountain(*row)
        extent(start)
    curtain()
    return export("jardins")


def curtain():
    # 从宫墙的两端转向港口，沿两侧城界接回河岸。外侧坡地只作取景延伸。
    from palace import tower, roof

    for s in S:
        x = 48 + s * 49
        for i in range(21):
            z = 6.4 + i * 3.08
            h = 4.58 if i < 6 else 3.78 if i < 15 else 3.12
            box("stone", x, z, 0, 1.91, 3.09, h)
            box("trim", x, z, h, 1.98, 3.09, 0.18)
            box("darkstone", x + 6.91 * s, z, 0, 12, 3.1, 0.13)
            box("grass", x + 6.91 * s, z, 0.12, 12, 3.1, 0.1)
            for j in S:
                box("stone", x + s * 0.64, z + j * 0.77, h + 0.17, 0.59, 0.75, 0.68)
                box("trim", x + s * 0.64, z + j * 0.77, h + 0.85, 0.68, 0.82, 0.12)
            if i % 4 == 0:
                tower(x + s * 1.7, z + 2.4, 4.7, h + 2.4)
            if i % 3 == 0:
                tree(x + s * rng.uniform(5.6, 8.4), z, "pine", 1.15)
            elif i % 3 == 1:
                a = x + 7.66 * s
                box("wall", a, z, 0, 5.42, 4.4, 4.63)
                roof(a, z, 4.63, 5.42, 4.4, 1.75)
