"""塞维利亚。双院门、几何釉砖带、瓦廊与城墙相连。"""

from mesh import box, rod, face, S
from palace import gallery, roof, parapet, tower, arch, window, flag
from estate import portal, arcade
from garden import plant


def band(x, z, h, w):
    box("sea", x, z, h, w, 0.08, 0.42)
    n = round(w / 0.48)
    for i in range(n):
        u = x + w * ((i + 0.5) / n - 0.5)
        face(
            "ivory",
            [
                (u + a, h + b, z + 0.052)
                for a, b in [(-0.23, 0.21), (0, 0), (0.23, 0.21), (0, 0.42)]
            ],
            (0, 0, 1),
        )
        box("blue", u, z + 0.06, h + 0.145, 0.14, 0.027, 0.14)
    for y in [h, h + 0.42]:
        box("gold", x, z + 0.064, y, w + 0.01, 0.04, 0.053)


def palace():
    # 城墙短翼接门楼。院内横向长廊后退，王宫和东侧宅院分别入街。
    box("stone", -13.5, -13, 0, 71, 25.6, 0.15)
    gallery(-14, -14, 0.1, 61, 7, 8.3, 21)
    for x in (-40, -21, 0, 15):
        tower(x, -12, 6.13, 9.28, True)
    for a, b in [(-49, -5), (5, 22)]:
        mid = (a + b) / 2
        box("darkstone", mid, -2.17, 0, b - a, 2.45, 1.72)
        box("stone", mid, -2.17, 1.7, b - a, 2.32, 3.35)
        parapet(mid, -1.31, 5, b - a)
        for x in range(a + 2, b - 1, 3):
            box("shade", x, -0.971, 3.17, 0.18, 0.17, 0.82)
    for x in (-46, -31, -16, 18, -6, 6):
        tower(x, -0.38, 4.31, 7.42)
        if x in (-46, 18):
            box("stone", x, -11.8, 0, 2.75, 19.85, 5)
            for j in range(13):
                box("trim", x, -2.3 - 1.49 * j, 5, 2.75, 0.71, 0.77)
        else:
            for s in S:
                plant(x + s * 2.72, -7.8, "cypress", 1.25, 0)
    for x in (-38, -24):
        gallery(x, -6.27, 0.13, 11.75, 5.77, 6.58, 5)
        band(x, -6.09, 3.39, 11.68)
    box("wall", 0, -5.29, 0.14, 11.68, 8.06, 8.84)
    box("brick", 0, -1.1, 0, 8.91, 0.64, 8.42)
    for s in S:
        box("trim", s * 4.25, -0.58, 0, 0.42, 0.43, 8.39)
        for i in range(2):
            u = (2.49 + i * 0.78) * s
            box("sea", u, -0.703, 0.28, 0.68, 0.16, 4.69)
            box("trim", u, -0.56, 0.55, 0.24, 0.19, 4.32)
    portal(0, -0.65, 1.74, 2.84)
    for j in range(-3, 4):
        x = j * 1.146
        box("shade", x, -0.7, 5.92, 0.9, 0.13, 1.15)
        arch(x, -0.59, 7.04, 0.45, 0.13, "trim", "shade")
        box("trim", x - 0.52, -0.56, 5.9, 0.14, 0.29, 1.17)
    band(0, -0.47, 5.19, 8.64)
    band(0, -0.48, 7.89, 8.64)
    roof(0, -5.24, 8.98, 12.15, 9.34, 2.83)
    flag(0, -5.15, 11.74)


def villa():
    box("stone", 0, -5, 0, 21.89, 9.88, 0.14)
    gallery(0, -4.51, 0.13, 20.34, 4.82, 6.72, 9)
    band(0, -4.24, 3.47, 20.22)
    for s in S:
        x = 8.12 * s
        box("wall", x, -3.32, 0, 4.7, 5.73, 4.83)
        roof(x, -3.32, 4.86, 4.71, 5.83, 1.88)
        for j in S:
            window(x + j * 0.96, -0.43, 1.52, 0.93, 2.12)
        box("stone", x * 0.53, -0.57, 0, 3.9, 0.67, 1.42)
        box("trim", x * 0.53, -0.57, 1.42, 4.02, 0.74, 0.17)
        plant(s * 4.08, -2.22, "orange", 0.92, 0.17)
    box("wall", 0, -1.62, 0, 5.42, 2.04, 4.06)
    portal(0, -0.54, 1.17, 2.02)
    band(0, -0.48, 3.51, 5.46)
    roof(0, -1.62, 4.17, 5.49, 2.26, 1.23)


def church():
    box("wall", 0, -6.35, 0, 7.35, 11.14, 7.13)
    roof(0, -6.35, 7.13, 7.48, 11.15, 3.12)
    portal(0, -0.68, 1.24, 2.43)
    for s in S:
        box("stone", s * 3.42, -0.75, 0, 0.63, 0.8, 7.18)
        window(s * 2.43, -0.72, 2.16, 0.7, 2.38)
    for r, z, m in [(1.26, -0.65, "stone"), (1.03, -0.53, "glass")]:
        rod(m, (0, 5.48, z), (0, 5.48, z + 0.15), r, n=16)
    for s in S:
        rod(
            "trim",
            (-0.71, 5.48 + s * 0.71, -0.33),
            (0.71, 5.48 - s * 0.71, -0.33),
            0.059,
        )
    box("trim", 0, -0.31, 4.39, 0.103, 0.1, 2.18)
    box("trim", 0, -0.31, 5.43, 2.18, 0.1, 0.103)
    tower(-4.31, -2.03, 3.14, 9.32, True)
    for y in (8.8, 10.6):
        band(-4.31, -1.97, y, 3.16)
    box("iron", -4.31, -3.55, 13.35, 0.16, 0.16, 1.91)
    box("iron", -4.31, -3.55, 14.58, 1.3, 0.16, 0.15)


def shop(key, w, d, offset):
    hi = key in ("botica", "lonja", "patio", "gremio", "azul")
    h = 6.31 if hi else 4.02
    x = offset
    wide = w - 0.72
    front = -0.82
    box("wall", x, -d * 0.5, 0, wide, d - 1.64, h)
    box("stone", x, -d * 0.5, 0, wide + 0.09, d - 1.56, 0.63)
    if hi:
        band(x, -0.77, 3.34, wide)
        n = int(w / 2.38)
        for j in range(n):
            u = x + wide * ((j + 0.5) / n - 0.5)
            window(u, front, 4.09, 0.83, 1.68, j % 3 == 1)
    doors = [0, 10] if key == "posada" else [0]
    for u in doors:
        portal(u, front, 0.97, 1.85)
    left = x - wide / 2
    for end in [u - 1.33 for u in doors] + [x + wide / 2]:
        width = end - left
        if width > 1.5:
            a = (end + left) * 0.5
            if width > 4:
                arcade(a, front, width - 0.19, 1.84, round(width / 2.1))
                if key in ("mercado", "botica", "posada", "gremio"):
                    for i in range(10):
                        b = left + width * i / 10
                        mat = (
                            ("sea" if key in ("mercado", "gremio") else "banner")
                            if i % 2
                            else "ivory"
                        )
                        face(
                            mat,
                            [
                                (b, 3.17, -0.8),
                                (b + width / 10, 3.17, -0.8),
                                (b + width / 10, 2.57, -0.03),
                                (b, 2.57, -0.03),
                            ],
                            (0, 1, 0),
                        )
                        box(mat, b + width / 20, -0.03, 2.36, width / 10, 0.05, 0.22)
            else:
                window(a, front, 1.09, 0.79, 1.52)
        left = end + 2.66
    roof(x, -d * 0.5, h, wide, d - 1.12, min(d * 0.235, 2.07))
    if key in ("posada", "azul", "lonja"):
        box("brick", x + wide * 0.28, -d * 0.54, h - 0.4, 0.77, 0.73, 2.82)
        box("trim", x + wide * 0.28, -d * 0.54, h + 2.4, 0.99, 0.98, 0.26)
