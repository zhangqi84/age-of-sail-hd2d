"""沿街器物与树池。合批后逐组保存遮挡包围盒。"""

from math import pi, cos, sin
from mesh import S, box, face, rod, verts, rng
import garden
from garden import border, plant, tuft, pine, leaf, extent
from eastern import lantern, roof
from districts import props
from clearance import pilot, candidates
from mesh import indices
from layout import footprint


def palm(x, z, h):
    shift = rng.uniform(-1.05, 1.05)
    for i in range(12):

        def p(t):
            return (x + shift * sin(t * 1.57), t * h, z + t * 0.42)

        rod(
            "timber" if i % 3 else "oak",
            p(i / 12),
            p((i + 1) / 12),
            0.196 - i * 0.004,
            0.16 - i * 0.004,
        )
    u, y, v = p(1)
    for i in range(14):
        a = i * 2.4
        r = rng.uniform(1.82, 3.74)
        rise = 1.1 if i < 10 else 2.21

        def point(t, s):
            b = 0.44 * s * sin(t * pi) ** 0.61
            return (
                u + cos(a) * r * t - sin(a) * b,
                y + rise * t * 2.3 - t * t * 3.26 - abs(b) * 0.69,
                v + sin(a) * r * t + cos(a) * b,
            )

        for j in range(6):
            t = j / 6
            e = (j + 1) / 6

            for s in S:
                face(
                    "tree" if i < 6 else "leaf" if s > 0 else "green",
                    [point(t, 0), point(e, 0), point(e, s), point(t, s)],
                    (0, 1, 0),
                )
                for k in range(3):
                    t1 = t + k / 18
                    tip = point(t1 + 0.043, s)
                    face(
                        "olive" if i > 9 else "leaf",
                        [
                            point(t1, s * 0.6),
                            point(t1 + 0.052, s * 0.8),
                            (
                                tip[0] + cos(a) * 0.39,
                                tip[1] - 0.19,
                                tip[2] + sin(a) * 0.39,
                            ),
                        ],
                        (0, 1, 0),
                    )
    for s in S:
        tuft(u + s * 0.21, y - 0.33, v, 0.3, 0.33, leaf, 5)


def pine_tree(x, z, s):
    rod("timber", (x, 0, z), (x + 0.26, 2 * s, z), 0.23, 0.17)
    for j in range(3):
        a = j * 2.57
        b = (x + cos(a) * s * (1.43 - 0.4 * j), (2.5 + j * 0.85) * s, z + sin(a) * s)
        rod("timber", (x + 0.26, 1.83 * s, z), b, 0.17, 0.07)
        for k in range(4):
            tuft(
                b[0] + 0.72 * s * cos(k * 1.65),
                b[1] + s * (k % 2) * 0.39,
                b[2] + 0.71 * s * sin(k * 1.65),
                1.04 * s,
                0.69 * s,
                pine,
            )


def cargo(x, z, n):
    for j in range(2):
        u = x + (j - 0.5) * 0.59
        if n == 98 or j == 0:
            h = 0.88 if n == 98 else 0.69
            for y, r, b in [(0, 0.244, 0.296), (h * 0.5, 0.296, 0.253)]:
                rod(
                    "sand" if n in (86, 94) else "oak",
                    (u, y, z),
                    (u, y + h * 0.5, z),
                    r,
                    b,
                    n=10,
                )
            for y in (0.12, h - 0.15):
                rod("timber", (u, y, z), (u, y + 0.061, z), 0.284, n=10)
        else:
            box("oak", u, z, 0, 0.6, 0.79, 0.57)
            for y in [0.05, 0.48]:
                box("timber", u, z, y, 0.64, 0.81, 0.074)
            for a in S:
                box("sand", u + a * 0.17, z, 0.01, 0.055, 0.83, 0.59)


def stall(x, z, n):
    if n == 1:
        garden.stall(x, z - 0.5, 3.1, rng.choice(["sea", "banner", "green"]))
        return
    m = "blue" if n in (97, 98) else "red" if n == 94 else "green"
    for s in S:
        for t in S:
            box("timber", x + s * 1.27, z + t * 0.41, 0, 0.104, 0.1, 2.18)
        face(
            m,
            [
                (x - 1.61, 2.48, z),
                (x + 1.61, 2.48, z),
                (x + 1.61, 2.08, z + s * 0.8),
                (x - 1.61, 2.08, z + s * 0.8),
            ],
            (0, 1, 0),
        )
        box(m, x, z + s * 0.79, 1.88, 3.21, 0.05, 0.21)
    box("oak", x, z, 0, 2.62, 0.93, 0.69)
    for j in range(4):
        u = x + 0.61 * (j - 1.5)
        rod("sand", (u, 0.7, z), (u, 0.91, z), 0.24, 0.315, n=10)
        rod(
            ["fruit", "leaf", "banner", "gold"][j],
            (u, 0.91, z),
            (u, 1.134, z),
            0.274,
            0.102,
            n=8,
        )
    if n == 94:
        lantern(x - 1.32, 1.59, z + 0.74)


def water(x, z, k, n):
    if k == "well":
        for y, r, m in [
            (0, 1.13, "stone"),
            (0.38, 1.04, "darkstone"),
            (0.72, 1.16, "trim"),
        ]:
            rod(m, (x, y, z), (x, y + 0.39, z), r, n=10)
        rod("water", (x, 1.1, z), (x, 1.13, z), 0.91, n=10)
        for s in S:
            box("timber", x + s * 0.91, z, 1, 0.144, 0.15, 1.34)
        rod("oak", (x - 1.14, 2.23, z), (x + 1.14, 2.23, z), 0.092)
        if n == 98:
            roof(x, z, 2.6, 2.75, 2.36, 0.83, "tile")
        return
    w, d = (6.91, 4.92) if k == "pond" else (4.95, 5.88)
    border(x, z, w, d)
    box("water", x, z, 0.36, w - 0.42, d - 0.42, 0.151)
    garden.fountain(x, z, 1.32)
    for s in S:
        for a in S:
            plant(x + s * (w / 2 - 0.53), z + a * (d / 2 - 0.51), "cypress", 0.55, 0.43)


def make(n):
    garden.bounds.clear()
    space = pilot(n)
    chosen = []
    steps = candidates(8)
    for i, (a, b, k) in enumerate(props[n]):
        start = len(verts)
        mark = len(indices)
        x = a + 0.5
        z = b + 0.5
        if k == "tree":
            s = rng.uniform(0.81, 1.16)
            if n == 86:
                if i % 4 == 2 or z < 25:
                    rod("timber", (x, 0, z), (x, 2.4 * s, z), 0.21, 0.12)
                    for j in range(4):
                        tuft(
                            x + 1.04 * cos(j * 1.59),
                            2.3 * s + 0.71 * j,
                            z + 1.12 * sin(j * 1.59),
                            1.93 * s,
                            1.54 * s,
                            leaf,
                        )
                else:
                    palm(x, z, 5.02 * s)
            elif n == 97:
                if (z < 20 and a in (38, 57)) or i % 3 == 0:
                    plant(x, z, "cypress", s, 0.12)
                else:
                    pine_tree(x, z, s)
            elif n == 98 or n == 94 and i % 3:
                pine_tree(x, z, s)
            else:
                border(x, z, 1.17, 1.17)
                plant(x, z, ("cypress", "orange", "pine")[i % 3], s, 0.39)
        elif k == "stand":
            stall(x, z, n)
        elif k == "goods":
            cargo(x, z, n)
        elif k == "cart":
            box("timber", x, z, 0.59, 2.01, 1.21, 0.15)
            for s in S:
                rod(
                    "timber",
                    (x, 0.47, z + s * 0.59),
                    (x, 0.47, z + s * 0.72),
                    0.47,
                    n=12,
                )
                rod("trim", (x, 0.47, z + s * 0.72), (x, 0.47, z + s * 0.79), 0.138)
                box("oak", x - 1.13, z + s * 0.41, 0.72, 1.37, 0.092, 0.1)
                box("sand", x + s * 0.43, z, 0.77, 0.72, 1.03, 0.65)
        elif k == "lamp":
            box("stone", x, z, 0, 0.72, 0.72, 0.47, 0.084)
            box("timber", x, z, 0.45, 0.156, 0.16, 2.79)
            box("timber", x, z, 3.12, 1.53, 0.12, 0.12)
            for s in S:
                lantern(x + 0.54 * s, 2.59, z)
        elif k == "lion":
            box("stone", x, z, 0, 1.05, 1, 0.96)
            box("trim", x, z, 0.91, 1.18, 1.13, 0.12)
            for y, r, t in [(1.03, 0.56, 0.38), (1.67, 0.6, 0.64), (2.13, 0.64, 0.4)]:
                rod("grey", (x, y, z), (x, y + 0.56, z), r, t, 8)
            for s in S:
                box("grey", x + s * 0.37, z + 0.44, 1.04, 0.234, 0.51, 0.81)
                box("darkstone", x + s * 0.223, z + 0.61, 2.09, 0.16, 0.109, 0.13)
            box("stone", x, z + 0.63, 1.84, 0.43, 0.35, 0.26)
        else:
            water(x, z + (2.5 if k == "pool" else 2 if k == "pond" else 0.5), k, n)
        extent(start)
        x0, z0, x1, z1, h = garden.bounds.pop()
        u, v, w, d = footprint(a, b, k)
        for dx, dz in steps:
            bound = [x0 + dx, z0 + dz, x1 + dx, z1 + dz, h]
            if not space.place(
                [
                    min(x0, u) + dx,
                    min(z0, v) + dz,
                    max(x1, u + w) + dx,
                    max(z1, v + d) + dz,
                    h,
                ]
            ):
                continue
            chosen.append((a + dx, b + dz, k))
            garden.bounds.append([round(f, 2) for f in bound])
            if dx or dz:
                for j in range(start, len(verts)):
                    pt = verts[j]
                    verts[j] = (pt[0] + dx, pt[1], pt[2] + dz, *pt[3:])
            break
        else:
            del verts[start:]
            del indices[mark:]
    props[n][:] = chosen
    if n == 94:
        # 石埠只压在原岸上，不延伸可行走边界。
        for j in range(5):
            for k in range(9 - j):
                box(
                    "stone" if (j + k) % 3 else "darkstone",
                    37.5 + k,
                    84 + j * 0.86,
                    0.012,
                    0.988,
                    0.834,
                    0.105 - 0.016 * j,
                )
        for x, z in [(37.5, 86.5), (43.5, 85.6), (40.5, 88.3)]:
            rod("stone", (x, 0, z), (x, 0.46, z), 0.22, 0.19, 8)
            rod("timber", (x, 0.46, z), (x, 0.63, z), 0.15, 0.16, 8)
    return garden.bounds.copy()
