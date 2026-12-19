"""里斯本东府、商馆及市棚。各栋以第一扇可进门为局部横轴原点，正面朝南。"""

from mesh import box, rod, S, face, export
from palace import window, roof, arch
from garden import border, plant, fountain

# 银行与交易所共用南街的一栋长屋，入口间隔十格。
SECOND_ENTRY = 10.0


def portal(x, z, r=0.93, y=1.86):
    box("timber", x, z + 0.055, 0, r * 2, 0.13, y)
    arch(x, z + 0.17, y, r, 0.22, "trim", "oak", 16)
    for s in S:
        box("oak", x + s * r * 0.5, z + 0.114, 0, r - 0.04, 0.05, y)
        box("trim", x + s * (r + 0.107), z + 0.08, 0, 0.215, 0.3, y)
        box("stone", x + s * (r + 0.1), z + 0.11, 0, 0.32, 0.31, 0.33)
        box("trim", x + s * (r + 0.125), z + 0.105, y - 0.09, 0.38, 0.36, 0.16)
        for h in (0.28, y - 0.31):
            box("iron", x + s * r * 0.58, z + 0.156, h, r * 0.78, 0.056, 0.075)
        rod(
            "gold",
            (x + s * 0.17, 1.15, z + 0.135),
            (x + s * 0.17, 1.15, z + 0.206),
            0.068,
            n=8,
        )
    box("iron", x, z + 0.157, 0, 0.044, 0.035, y + r)
    box("trim", x, z + 0.16, y + r - 0.04, 0.26, 0.19, 0.38, 0.04)
    box("stone", x, z + 0.16, 0, 2 * r + 0.67, 0.52, 0.13)


def arcade(x, z, w, h, n):
    bay = w / n
    for j in range(n):
        a = x - w * 0.5 + bay * (j + 0.5)
        r = (bay - 0.38) * 0.5
        box("shade", a, z + 0.036, 0.15, 2 * r, 0.08, h - 0.1)
        arch(a, z + 0.125, h, r, 0.16, "trim", "shade")
        box("timber", a, z + 0.106, 0.18, r * 1.46, 0.04, h - 0.06)
        for s in S:
            box("trim", a + s * (r + 0.076), z + 0.12, 0, 0.16, 0.28, h)
            box("stone", a + s * (r + 0.09), z + 0.14, 0, 0.22, 0.36, 0.41)
            box("trim", a + s * (r + 0.085), z + 0.14, h - 0.15, 0.22, 0.31, 0.16)


def hall(x, z, w, d, h, n):
    box("stone", x, z - d / 2, 0, w, d, 3.51)
    box("wall", x, z - d / 2, 3.5, w, d, h - 3.5)
    arcade(x, z, w, 2.22, n)
    for y in (3.37, h - 0.32):
        box("trim", x, z - d / 2, y, w + 0.19, d + 0.19, 0.21)
    for i in range(n):
        u = x + w * ((i + 0.5) / n - 0.5)
        window(u, z, 4.02, 1.06, 1.84, True)
    roof(x, z - d / 2, h, w, d, 1.89)


def residence():
    # 21×16 格独立府宅。正厅在内院北端，两翼沿院收回，街门保持原位置。
    box("stone", 0.5, -8, 0.005, 20.95, 15.94, 0.115)
    box("trim", 0, -4.51, 0.12, 12.7, 8.34, 0.054)
    for s in S:
        box("brick", s * 1.53, -4.4, 0.174, 0.093, 8.5, 0.02)
        box("brick", 0, -4.58 + s * 3.1, 0.174, 12.7, 0.096, 0.02)
        x = -6.27 if s < 0 else 6.75
        hall(x, -8.47, 6.58 if s < 0 else 7.55, 6.94, 6.76, 3)
        u = 8.02 * s + 0.36
        box("wall", u, -6.03, 0, 3.93, 8.93, 3.35)
        box("trim", u, -6.03, 2.98, 4.1, 9.06, 0.25)
        roof(u, -6.03, 3.43, 3.97, 8.96, 1.42)
        for j in range(2):
            window(u + (j - 0.5) * 1.66, -1.56, 0.73, 0.85, 1.58)
        for i in range(4):
            box("trim", u - s * 2.13, -2.02 - i * 1.84, 0, 0.32, 0.32, 3.13)
        border(s * 4.17, -4.6, 2.25, 5.55)
        for k in range(5):
            x = s * (4.12 + 0.44 * (-1) ** k)
            rod("leaf", (x, 0.5, -6.6 + k), (x, 0.95, -6.6 + k), 0.48, 0.39, 8)
            rod("bloom", (x, 0.95, -6.6 + k), (x, 1.03, -6.6 + k), 0.14, 0.09)
        plant(s * 4.8, -6.19, "cypress", 0.88, 0.4)
        plant(s * 4.03, -3.03, "orange", 0.69, 0.38)
        # 低栏墙与主门分开，镜头能看到内院铺地与正厅。
        length = 7.48 if s < 0 else 8.48
        a = s * (2.52 + length * 0.5)
        box("stone", a, -0.55, 0, length, 0.74, 1.02)
        box("trim", a, -0.55, 1.02, length, 0.84, 0.18)
        box("trim", a, -0.55, 1.73, length, 0.52, 0.13)
        for j in range(19):
            box("trim", a + length * (j / 19 - 0.47), -0.55, 1.18, 0.14, 0.22, 0.56)
        for j in range(3):
            u = s * (2.78 + j * (length - 0.61) * 0.5)
            box("trim", u, -0.55, 0, 0.58, 0.88, 2.05)
            box("stone", u, -0.55, 2.05, 0.72, 0.97, 0.17)
            rod("trim", (u, 2.22, -0.55), (u, 2.62, -0.55), 0.22, 0.06)
    # 冠楼高出两翼，大开间联拱和木门均朝向门轴。
    box("stone", 0, -11.23, 0, 6.43, 8.53, 3.5)
    box("wall", 0, -11.23, 3.5, 6.43, 8.53, 6.93)
    portal(0, -6.96, 1.12, 2.02)
    for s in S:
        window(2.42 * s, -6.96, 1.05, 0.7, 1.4)
        box("trim", s * 3.09, -6.96, 0, 0.32, 0.35, 10.45)
        box("blue", s * 2.66, -6.93, 4.02, 0.21, 0.1, 5.47)
    for j in [-1, 0, 1]:
        window(j * 1.58, -6.94, 4.07, 1.04, 2.07, True)
        window(j * 1.58, -6.94, 7.58, 1.07, 1.95)
    for y in [3.48, 6.64, 10.08]:
        box("trim", 0, -11.23, y, 6.84, 8.85, 0.26)
    roof(0, -11.23, 10.5, 6.55, 8.69, 2.84)
    fountain(0, -4.55, 1.05)
    box("wall", 0, -1.13, 0, 5.23, 1.51, 3.99)
    box("stone", 0, -1.15, 0, 5.25, 1.54, 0.5)
    for s in S:
        box("trim", 2.39 * s, -0.33, 0.02, 0.42, 0.39, 3.98)
        box("blue", 1.85 * s, -0.33, 0.53, 0.21, 0.12, 3.33)
    portal(0, -0.38, 1.16, 2.05)
    box("trim", 0, -1.11, 3.91, 5.56, 1.92, 0.22)
    roof(0, -1.11, 4.18, 5.6, 1.56, 0.91)
    return export("solar")


def merchants():
    box("wall", 5, -4.65, 0, 17.4, 8, 4.26)
    box("stone", 5, -0.64, 0, 17.46, 0.15, 0.49)
    for x in (0, SECOND_ENTRY):
        portal(x, -0.52, 0.92, 1.71)
    for x in (-2.47, 2.33, 4.11, 5.89, 7.67, 12.47):
        window(x, -0.64, 0.94, 0.81, 1.38)
        for s in S:
            box("sea", x + s * 0.61, -0.52, 0.94, 0.27, 0.15, 1.32)
    for i in range(9):
        box("timber", -3 + i * 2, -0.48, 3.31, 0.12, 0.37, 0.53)
    box("trim", 5, -0.58, 3.09, 17.44, 0.33, 0.18)
    box("timber", 5, -0.64, 3.82, 17.54, 0.46, 0.19)
    roof(5, -4.65, 4, 17.45, 8.24, 1.71)
    return export("mercado")


def trading_house(name, lo, hi, canvas):
    w = hi - lo
    mid = (hi + lo) / 2
    box("wall", mid, -4.31, 0, w - 0.68, 6.64, 5.54)
    box("stone", mid, -4.31, 0, w - 0.62, 6.68, 0.56)
    box("trim", mid, -4.3, 3.03, w - 0.39, 6.76, 0.2)
    portal(0, -0.99, 0.93, 1.82)
    for i in range(5):
        window(mid + (i - 2) * 2.35, -0.97, 3.51, 0.83, 1.46, i == 3)
    arcade(lo + 3.68, -0.98, 5.75, 1.73, 3)
    window(2.28, -0.98, 1, 0.74, 1.42)
    roof(mid, -4.31, 5.54, w - 0.56, 6.7, 1.66)
    for i in range(11):
        a = lo + 0.68 + i * 0.56
        m = "ivory" if i % 2 else canvas
        face(
            m,
            [
                (a, 2.97, -0.89),
                (a + 0.56, 2.97, -0.89),
                (a + 0.56, 2.47, -0.04),
                (a, 2.47, -0.04),
            ],
            (0, 1, 0),
        )
        box(m, a + 0.28, -0.045, 2.27, 0.56, 0.064, 0.21)
    for a in (lo + 0.79, lo + 6.71):
        box("oak", a, -0.16, 0, 0.098, 0.1, 2.48)
    return export(name)


def lodge():
    box("wall", 0, -4.24, 0, 13.35, 7.01, 3.95)
    box("stone", 0, -4.24, 0, 13.41, 7.12, 0.48)
    portal(0, -0.72, 0.91, 1.7)
    for s in S:
        for i in range(3):
            x = s * (2.28 + i * 1.68)
            window(x, -0.72, 1, 0.8, 1.45)
            box("green", x - s * 0.68, -0.57, 1, 0.34, 0.11, 1.45)
        box("brick", s * 4.71, -4.41, 3.14, 0.64, 0.8, 2.54)
        box("trim", s * 4.71, -4.41, 5.57, 0.85, 0.93, 0.22)
    roof(0, -4.24, 3.93, 13.38, 7.11, 1.53)
    return export("estalagem")


def shelter():
    box("oak", 0, -2, 0.02, 5.86, 3.54, 0.14)
    for s in S:
        for t in S:
            x = s * 2.66
            z = -2 + t * 1.52
            box("timber", x, z, 0.1, 0.22, 0.22, 2.32)
            box("stone", x, z, 0, 0.4, 0.4, 0.45)
            rod("oak", (x, 1.42, z), (x - 0.83 * s, 2.34, z), 0.082)
        for j in range(3):
            rod(
                "oak",
                (s * (1.85 - 0.7 * j), 0.15, -2.63),
                (s * (1.85 - 0.7 * j), 1.14, -2.63),
                0.336,
                n=10,
            )
    roof(0, -2, 2.44, 5.78, 3.48, 1.17)
    return export("alpendre")
