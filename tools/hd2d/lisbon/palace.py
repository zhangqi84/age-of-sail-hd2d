"""山城宫苑。主门、折回的厚墙、门楼、宫廷与街坊共用一套石材模数。"""

from math import ceil
from mesh import S, sin, cos, pi, rng, box, rod, face, export


def roof(x, z, y, w, d, h, m="tile"):
    w += 0.5
    d += 0.5
    box("timber", x, z, y - 0.18, w - 0.13, d - 0.13, 0.17)
    box("ridge", x, z, y - 0.06, w, d, 0.12)
    run = max(0.04, (w - d * 0.87) * 0.5)
    for s in S:
        a = (x - s * w / 2, y, z + s * d / 2)
        b = (x + s * w / 2, y, z + s * d / 2)
        c = (x + s * run, y + h, z)
        e = (x - s * run, y + h, z)
        face(
            m,
            [a, b, c, e],
            (0, 1, 0),
            [(0, 0), (w, 0), (w / 2 + run, -d * 0.6), (w / 2 - run, -d * 0.6)],
        )
        face(
            m,
            [b, (b[0], y, z - s * d / 2), c],
            (0, 1, 0),
            [(0, 0), (d, 0), (d / 2, -d * 0.6)],
        )
        for pt, end in [(a, e), (b, c)]:
            rod("ridge", pt, end, 0.084)
    rod("clay", (x - run - 0.18, y + h, z), (x + run + 0.18, y + h, z), 0.125)


def arch(x, z, y, r, t, m="trim", inside="glass", n=12):
    # 自拱脚起拱，券面分块，内壁保留凹进的门扇。
    for i in range(n):
        a = pi * i / n
        b = a + pi / n

        def p(q, rad, depth):
            return (x + rad * cos(q), y + rad * sin(q), z + depth)

        face(inside, [(x, y, z - 0.025), p(a, r, -0.025), p(b, r, -0.025)], (0, 0, 1))
        face(m, [p(a, r, 0), p(a, r + t, 0), p(b, r + t, 0), p(b, r, 0)], (0, 0, 1))
        face(
            "darkstone",
            [p(a, r, 0), p(b, r, 0), p(b, r, -0.1), p(a, r, -0.1)],
            (-cos(a), -sin(a), 0),
        )


def window(x, z, y, w=0.78, h=1.42, balcony=False):
    r = w / 2
    box("darkstone", x, z + 0.035, y - 0.06, w + 0.24, 0.13, h + 0.14)
    box("glass", x, z + 0.11, y, w, 0.08, h - r + 0.01)
    arch(x, z + 0.19, y + h - r, r, 0.12, n=8)
    for s in S:
        box("trim", x + s * (r + 0.06), z + 0.143, y, 0.12, 0.12, h - r)
    box("oak", x, z + 0.18, y, 0.056, 0.042, h)
    box("oak", x, z + 0.18, y + h * 0.6, w, 0.04, 0.06)
    box("trim", x, z + 0.14, y - 0.1, w + 0.44, 0.39, 0.14)
    if balcony:
        box("trim", x, z + 0.32, y - 0.18, w + 0.82, 0.73, 0.18)
        box("iron", x, z + 0.64, y + 0.5, w + 0.73, 0.06, 0.065)
        for i in range(8):
            box("iron", x + (w + 0.68) * (i / 7 - 0.5), z + 0.64, y, 0.044, 0.045, 0.55)


def ensign(x, z, y, w, h):
    box("red", x, z, y, w, 0.085, h)
    box("banner", x, z + 0.058, y + 0.11, w - 0.1, 0.036, h - 0.17)
    for s in S:
        box(
            "gold", x + s * (w * 0.5 - 0.095), z + 0.09, y + 0.08, 0.044, 0.02, h - 0.15
        )
    box("gold", x, z + 0.096, y + 0.15, w, 0.02, 0.065)
    box("ivory", x, z + 0.095, y + 0.47 * h, 0.155 * w, 0.03, 0.37 * h)
    box("ivory", x, z + 0.095, y + 0.6 * h, 0.58 * w, 0.03, 0.13 * w)
    rod("gold", (x - 0.7 * w, y + h, z), (x + 0.7 * w, y + h, z), 0.054)


def flag(x, z, y):
    rod("timber", (x, y, z), (x, y + 3.4, z), 0.07, 0.044)
    rod("gold", (x, y + 3.36, z), (x, y + 3.61, z), 0.127, 0.04)
    for i in range(10):

        def p(u, v):
            return (
                x + u * 2.42,
                y + 3.23 - 1.35 * v - 0.17 * u + 0.09 * sin(u * 6),
                z + 0.21 * sin(u * 8),
            )

        a = i / 10
        b = a + 0.1
        for v, w, m in [(0, 0.12, "gold"), (0.12, 0.88, "banner"), (0.88, 1, "gold")]:
            face(m, [p(a, v), p(b, v), p(b, w), p(a, w)], (0, 0, 1))
            face(m, [p(a, v), p(b, v), p(b, w), p(a, w)], (0, 0, -1))


def parapet(x, z, y, width):
    box("darkstone", x, z, y - 0.29, width, 0.57, 0.24)
    box("trim", x, z, y - 0.09, width, 0.69, 0.13)
    n = max(2, round(width / 1.35))
    for i in range(n):
        u = x + width * ((i + 0.5) / n - 0.5)
        box("stone", u, z, y, 0.75, 0.52, 0.83)
        box("trim", u, z, y + 0.83, 0.82, 0.62, 0.105)


def tower(x, front, w, h, royal=False):
    z = front - w / 2
    box("darkstone", x, z, 0, w + 0.58, w + 0.58, 1.42, 0.29)
    for i in range(ceil((h - 1.4) / 3)):
        y = 1.4 + 3 * i
        box("stone", x, z, y, w, w, min(3, h - y))
    for j in [1.34, h - 0.65, h - 0.32]:
        box("trim", x, z, j, w + 0.22, w + 0.22, 0.16)
    for s in S:
        for i in range(int(h / 0.51)):
            box(
                "trim" if i % 3 else "stone",
                x + s * (w / 2 - 0.17),
                front - 0.19,
                i * 0.51,
                0.48 if i % 2 else 0.68,
                0.52,
                0.482,
            )
        box("shade", x + 1.05 * s, front + 0.02, 2.28, 0.16, 0.08, 0.95)
        window(x + s * 0.81, front, h - 3.1, 0.74, 1.55)
        for v in [-0.25, 0, 0.25]:
            box("shade", x + s * (w / 2 + 0.02), z + v * w, 3.5, 0.055, 0.22, 1.2)
    if royal:
        box("wall", x, z, h, w, w, 2.55)
        for j in S:
            window(x + j * 0.85, front, h + 0.35, 0.95, 1.75, True)
        roof(x, z, h + 2.55, w, w, 1.86)
    else:
        for s in S:
            parapet(x, z + s * (w / 2 - 0.12), h, w + 0.26)
            for i in range(1, round(w / 1.25)):
                box(
                    "stone",
                    x + s * (w / 2 - 0.1),
                    z + w * (i / round(w / 1.25) - 0.5),
                    h,
                    0.55,
                    0.67,
                    0.83,
                )
        box("darkstone", x, z, h - 0.22, w - 0.25, w - 0.25, 0.25)


def gallery(x, front, y, w, d, h, bays):
    box("wall", x, front - d / 2, y, w, d, h)
    for level in [y + 0.12, y + h - 2.8, y + h - 0.32]:
        box("trim", x, front - d / 2, level, w + 0.17, d + 0.23, 0.21)
    for i in range(bays):
        u = x + w * ((i + 0.5) / bays - 0.5)
        window(u, front, y + h - 2.42, 1.05, 1.7, i % 3 == 1)
        box("shade", u, front + 0.04, y, w / bays - 0.44, 0.12, 2.24)
        arch(u, front + 0.15, y + 2.2, (w / bays - 0.44) / 2, 0.15, "trim", "shade")
        for s in S:
            box("trim", u + s * (w / bays - 0.39) / 2, front + 0.07, y, 0.16, 0.3, 2.25)
    roof(x, front - d / 2, y + h, w, d, 2.17)


def fort(write_file=True):
    # 门楼正中 X=0，最南端 Z=0。内廷退让，形成前后三重轮廓。
    for s in S:
        for i in range(14):
            x = s * (8 + 3.25 * (i + 0.5))
            z = -1.09 if i < 4 else -1.75
            box("darkstone", x, z - 1.05, 0, 3.25, 2.6, 1.06)
            box("stone", x, z - 1.05, 1.06, 3.25, 2.12, 3.42)
            box("trim", x, z - 0.03, 1.03, 3.25, 0.25, 0.18)
            if i % 2 == 0:
                box("shade", x, z + 0.06, 2.13, 0.16, 0.1, 0.93)
        parapet(14.5 * s, -1.1, 4.48, 13)
        parapet(37.25 * s, -1.74, 4.48, 32.5)
        tower(s * 6.08, -0.37, 4.94, 8.66)
        tower(s * 21, -0.77, 5.28, 7.42)
        tower(s * 42, -0.63, 4.85, 6.86)
        ensign(s * 6.08, -0.21, 2.67, 1.18, 3.61)
        flag(s * 6.08, -2.1, 8.68)
        gallery(s * 17.4, -5.6, 0.0, 14, 6, 8.3, 6)
        gallery(s * 34, -6.9, 0, 15, 5.2, 6.3, 6)
    # 门廊的券、门钉、分层滴水檐和葡萄牙盾徽
    box("stone", 0, -2.5, 0, 7.8, 4, 6.6)
    for s in S:
        box("darkstone", s * 2.67, -0.46, 0, 1.47, 0.43, 5.53)
        box("trim", s * 1.74, -0.35, 0, 0.42, 0.41, 2.58)
        box("trim", s * 1.76, -0.28, 2.31, 0.64, 0.5, 0.24)
        ensign(s * 2.71, -0.19, 1.68, 0.77, 2.76)
    box("shade", 0, -0.38, 0, 3.03, 0.32, 2.55)
    arch(0, -0.119, 2.51, 1.5, 0.48, "trim", "shade", 21)
    for i in range(17):
        a = pi * i / 17 + 0.013
        b = pi * (i + 1) / 17 - 0.013
        face(
            "stone",
            [
                (r * cos(t), 2.51 + r * sin(t), -0.103)
                for r, t in [(1.52, a), (1.97, a), (1.97, b), (1.52, b)]
            ],
            (0, 0, 1),
        )
    box("oak", 0, -0.18, 0, 2.42, 0.12, 2.36)
    arch(0, -0.091, 2.35, 1.21, 0.07, "iron", "oak")
    for i in [-1, 1]:
        for j in (0.36, 1.12, 2.14):
            box("iron", i * 0.63, -0.117, j, 1.13, 0.08, 0.09)
        rod("gold", (i * 0.26, 1.37, -0.115), (i * 0.26, 1.37, -0.039), 0.088)
    box("iron", 0, -0.09, 0, 0.055, 0.038, 3.52)
    for j in [4.73, 6.52]:
        box("trim", 0, -0.37, j, 7.56, 0.69, 0.2)
    box("banner", 0, -0.3, 4.69, 1.21, 0.41, 1.52)
    box("ivory", 0, -0.065, 4.94, 0.8, 0.06, 1.04)
    for x, y in [(0, 0), (0.23, 0), (-0.23, 0), (0, 0.29), (0, -0.29)]:
        box("blue", x, -0.017, 5.38 + y, 0.16, 0.031, 0.22)
    for j in range(9):
        box("stone", j * 0.8 - 3.2, -0.63, 5.11, 0.17, 0.34, 1.27)
    parapet(0, -0.54, 6.84, 7.55)
    gallery(0.1, -5.33, 3.32, 17.56, 6.6, 7.24, 8)
    tower(-11.12, -4.17, 5.54, 10.05, True)
    tower(10.68, -5.08, 4.8, 8.93, True)
    flag(-11.12, -7, 14.41)
    for x in (-4, 4.95):
        box("wall", x, -9, 8.2, 0.79, 0.83, 4.28)
        box("brick", x, -9, 12.37, 0.98, 1.04, 0.31)
    # 后院分层围合，两端以钟楼、瓦檐和高柏收住视线。
    from garden import tree

    for x in range(-46, 47, 4):
        box("stone", x, -16.2, 0, 4, 2, 5.1)
        parapet(x, -15.38, 5.1, 4)
    for x in (-27, -3, 28):
        tower(x, -13.63, 5.48, 9.3, True)
    for j in range(20):
        x = -46 + j * 4.8
        tree(x, -12.6, "cypress" if j % 3 == 0 else "pine", rng.uniform(1.25, 1.67))
        w = rng.uniform(5.5, 7.72)
        h = rng.uniform(7.1, 11.2)
        z = -22 + rng.uniform(-1.26, 1.39)
        box("wall", x, z, 0, w, 5.64, h)
        roof(x, z, h, w, 5.64, 1.83)
    for s in S:
        for q in [11.3, 16.8, 29.5, 35, 47]:
            tree(s * q, -4, "cypress", 1.33)

    # 保持后景扩展不影响门轴，布局东西等宽。
    return export("alcacova", write_file=write_file)
