"""曲面瓦顶、桁架、悬挂物与架空商屋。各户从街门中心向后建造。"""

from math import sin, cos
from mesh import S, rod, box, face


def lantern(x, y, z, r=0.24):
    rod("iron", (x, y, z), (x, y + 0.58, z), 0.028)
    for i, (h, j, t, u) in enumerate(
        [
            (-0.39, -0.25, 0.48, 0.54),
            (-0.25, -0.14, 0.68, 1),
            (-0.14, 0.15, 1, 1),
            (0.15, 0.26, 1, 0.66),
            (0.26, 0.35, 0.54, 0.5),
        ]
    ):
        rod(
            "banner" if 0 < i < 4 else "gold",
            (x, y + h, z),
            (x, y + j, z),
            t * r,
            u * r,
            10,
        )
    for h in (-0.18, 0.18):
        rod("clay", (x, y + h, z), (x, y + h + 0.022, z), r * 0.94, n=10)
    rod("banner", (x, y - 0.35, z), (x, y - 0.62, z), 0.04, 0.065)


def roof(x, z, y, w, d, h, style, hip=False):
    # 横向翘角和纵向起坡分别取样，瓦面沿坡连续展开。南洋屋面改用纵向的干草纹理。
    sea = style == "sea"
    skin = "clay" if sea else "tile"
    lip = "timber" if sea else "ridge"
    lift = 0.18 if sea else 0.025
    narrow = min(w * 0.3, d * 0.36) if hip else 0

    def pt(t, f, s):
        # f 从檐口向正脊。角部还要向外伸展。
        return (
            x + t * (w / 2 - f * narrow),
            y + h * f + lift * abs(t) ** 5 * (1 - 0.38 * f),
            z + s * d * 0.5 * (1 - f),
        )

    nx = max(8, round(w / 0.65))
    ny = 2
    for s in S:
        for i in range(nx):
            a = i * 2 / nx - 1
            b = (i + 1) * 2 / nx - 1
            for j in range(ny):
                v = j / ny
                e = (j + 1) / ny
                face(
                    skin,
                    [pt(a, v, s), pt(b, v, s), pt(b, e, s), pt(a, e, s)],
                    (0, 1, 0),
                    [(u * 2.5, -f * 3.2) for u, f in [(a, v), (b, v), (b, e), (a, e)]],
                )
            p, q = pt(a, 0, s), pt(b, 0, s)
            face(
                "timber",
                [p, q, (q[0], q[1] - 0.22, q[2]), (p[0], p[1] - 0.22, p[2])],
                (0, 0, s),
            )
            rod(lip, p, q, 0.085, n=5)
            if s == 1:
                rod(lip, pt(a, 1, s), pt(b, 1, s), 0.16, n=6)
            if sea:
                for j in range(3):
                    u = p[0] + (q[0] - p[0]) * j / 3
                    rod(
                        "sand",
                        (u, p[1], p[2]),
                        (u, p[1] - 0.27 - 0.075 * sin(i + j), p[2] + s * 0.09),
                        0.045,
                        0.022,
                        4,
                    )
        if hip:
            for j in range(ny):
                a, b = j / ny, (j + 1) / ny
                face(
                    skin,
                    [pt(s, a, -1), pt(s, a, 1), pt(s, b, 1), pt(s, b, -1)],
                    (0, 1, 0),
                    [(t * 2, -a * 3) for t in [-1, 1]]
                    + [(t * 2 * (1 - b), -b * 3) for t in [1, -1]],
                )
        else:
            face(
                "wall" if not sea else "oak",
                [pt(s, 0, 1), pt(s, 0, -1), pt(s, 1, 1)],
                (s, 0, 0),
            )
        for t in S:
            for j in range(ny):
                rod(lip, pt(t, j / ny, s), pt(t, (j + 1) / ny, s), 0.102, n=5)
        if sea:
            p = pt(s, 1, 1)
            q = (p[0] + s * 0.27, p[1] + 0.31, p[2])
            rod(lip, p, q, 0.19, 0.127)
            rod(lip, q, (q[0] + s * 0.07, q[1] + 0.33, q[2]), 0.125, 0.035)
    box("timber", x, z, y - 0.23, w - 0.19, d - 0.18, 0.21)


def screen(x, z, y, w, h, spacing, wood="timber"):
    box("glass", x, z, y, w, 0.095, h)
    for i in range(max(2, int(w / spacing)) + 1):
        a = x + w * (i / max(2, int(w / spacing)) - 0.5)
        box(wood, a, z + 0.07, y, 0.054, 0.078, h)
    for j in [0, 0.25, 0.79, 1]:
        box(wood, x, z + 0.088, y + h * j, w + 0.13, 0.092, 0.068)


def curtains(x, z, y, w, mat):
    for j in range(5):
        a = x + w * ((j + 0.5) / 5 - 0.5)
        box(mat, a, z, y - 0.67, w / 5 - 0.025, 0.052, 0.67 + 0.028 * cos(j * 3))
        if j % 2 == 0:
            rod(
                "ivory",
                (a, y - 0.33, z + 0.025),
                (a, y - 0.33, z + 0.044),
                min(0.12, w / 15),
                n=10,
            )
            rod(
                mat,
                (a, y - 0.33, z + 0.044),
                (a, y - 0.33, z + 0.047),
                min(0.081, w / 22),
                n=8,
            )
    rod("timber", (x - w * 0.56, y, z), (x + w * 0.56, y, z), 0.048)


def portal(x, z, y=0, mat="red"):
    box("shade", x, z, y, 2, 0.12, 2.57)
    for s in S:
        box(mat, x + s * 0.445, z + 0.082, y, 0.855, 0.11, 2.32)
        for k in (0.22, 1.86, 2.19):
            box("timber", x + s * 0.453, z + 0.155, y + k, 0.87, 0.05, 0.092)
        box("timber", x + s * 0.99, z + 0.138, y, 0.145, 0.215, 2.6)
        rod(
            "gold",
            (x + s * 0.172, y + 1.1, z + 0.125),
            (x + s * 0.172, y + 1.1, z + 0.25),
            0.075,
        )
    box("trim", x, z + 0.18, y, 2.27, 0.59, 0.11)
    box("timber", x, z + 0.13, y + 2.37, 2.19, 0.23, 0.18)


def bays(x, z, y, w, h, axes, wood, step=2.08):
    # 门轴左右分别排开间，窗口不会切进门框。
    left = x - w / 2
    for stop in [a - 1.16 for a in axes] + [x + w / 2]:
        size = stop - left
        if size > 0.73:
            n = max(1, round(size / step))
            for j in range(n):
                u = left + size * (j + 0.5) / n
                screen(
                    u,
                    z + 0.045,
                    y + 0.63,
                    size / n - 0.32,
                    h - 0.99,
                    0.235,
                    wood,
                )
            for j in range(n + 1):
                box(wood, left + j * size / n, z + 0.063, y, 0.125, 0.18, h)
        left = stop + 2.32


def shop(key, w, d, x):
    raised = 0.68
    h = {"spice": 3.55, "kopi": 3.31, "slip": 2.82, "jetty": 3.37, "hut": 2.74}.get(
        key, 2.93
    )
    cap = h + raised
    doorz = -1.58
    back = -d + 0.52
    length = doorz - back
    mid = (doorz + back) / 2
    wide = w - 1.13
    wood = "timber"
    plaster = "wall" if key in ("hall", "jetty") else "oak"
    for i in range(5):
        for j in S:
            u = x + wide * (i / 4 - 0.5)
            box("timber", u, mid + j * length * 0.49, 0, 0.19, 0.19, raised)
    box("timber", x, mid + 0.34, raised - 0.19, wide + 0.6, length + 0.79, 0.2)
    for i in range(4):
        box("oak", 0, -0.31 - i * 0.32, 0, 2.15, 0.36, 0.17 * (i + 1))
    for s in S:
        rod("timber", (s * 1.05, 0.42, -0.2), (s * 1.05, 1.08, -1.3), 0.065)
    box(plaster, x, mid, raised, wide, length, cap - raised)
    box("timber", x, mid, raised, wide + 0.14, length + 0.14, 0.23)
    for j in [raised + 0.21, cap - 0.28]:
        box(wood, x, mid, j, wide + 0.2, length + 0.22, 0.15)
    bays(x, doorz, raised, wide, h - 0.17, [0], wood)
    portal(0, doorz + 0.07, raised, wood)
    for s in S:
        rod("timber", (1.46 * s, 0, doorz + 0.58), (1.46 * s, cap, doorz + 0.58), 0.098)
    if key in ("spice", "hall", "longhouse"):
        curtains(
            0,
            doorz + 0.32,
            3.12,
            2.3,
            {"hall": "red", "longhouse": "sea", "spice": "banner"}[key],
        )
    rise = min(3.23, d * 0.395)
    if key in ("longhouse", "slip"):
        rise *= 0.72
    if key in ("hall", "jetty"):
        rise *= 0.67
    roof(
        x,
        mid,
        cap,
        w - 0.14,
        d - 0.67,
        rise,
        "tile" if key in ("hall", "jetty") else "sea",
        key not in ("hall", "slip"),
    )
    if key in ("kopi", "spice"):
        roof(
            x,
            mid - 0.19,
            cap + rise * 0.63,
            w * 0.43,
            d * 0.41,
            rise * 0.59,
            "sea",
            True,
        )
    if key in ("spice", "longhouse", "jetty"):
        mat = {"spice": "red", "jetty": "sea"}.get(key, "green")
        y = 2.67 + raised
        for a, b in [(x - wide * 0.5, -1.26), (1.26, x + wide * 0.5)]:
            if b - a < 0.5:
                continue
            face(
                mat,
                [
                    (a, y + 0.27, doorz),
                    (b, y + 0.27, doorz),
                    (b, y - 0.29, doorz + 0.93),
                    (a, y - 0.29, doorz + 0.93),
                ],
                (0, 1, 0),
            )
            box(mat, (a + b) / 2, doorz + 0.93, y - 0.49, b - a, 0.06, 0.21)
            for u in [a + 0.1, b - 0.1]:
                box("timber", u, doorz + 0.85, 0, 0.08, 0.08, y - 0.29)
    for s in S:
        box("timber", x + s * wide * 0.42, doorz + 0.48, raised, 0.128, 0.14, h)
        for j in range(4):
            box(
                "oak",
                x + s * (wide * 0.35 + j * 0.21),
                doorz + 0.54,
                raised,
                0.078,
                0.1,
                0.63,
            )
        box(
            "timber",
            x + s * (wide * 0.35 + 0.33),
            doorz + 0.54,
            raised + 0.66,
            0.96,
            0.11,
            0.085,
        )
