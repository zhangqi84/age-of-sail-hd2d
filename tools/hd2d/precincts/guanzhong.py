"""明代西安府的关中街屋。+Z 临街，以游戏门轴为原点。"""

from mesh import S, box, face, rod
from eastern import lantern

palette = dict(
    brick="696962",
    stone="938e80",
    darkstone="4b4c46",
    wall="c09965",
    trim="d0b68a",
    tile="454e52",
    clay="576267",
    ridge="31393e",
    oak="89502b",
    timber="4b2d22",
    red="873125",
    banner="c33620",
    ivory="f3d89d",
    blue="284454",
    gold="daa453",
    shade="251d17",
    leaf="606b34",
    lit="93923b",
    tree="40502c",
)


def pitch(x, z, w, run, y, rise, s, wing=False):
    # 屋面依次过檐口、下金檩和脊檩。厦房旋转九十度，水落院内。
    def pt(u, t, h):
        a, b = u * w, s * run * (1 - t)
        return x + (b if wing else a), y + h * rise, z + (a if wing else b)

    levels = [(0, 0), (0.36, 0.26), (1, 1)]
    count = round(w * 3.3)
    for (a, h), (b, k) in zip(levels, levels[1:]):
        corners = [(-0.5, a, h), (0.5, a, h), (0.5, b, k), (-0.5, b, k)]
        face(
            "tile",
            [pt(*p) for p in corners],
            (0, 1, 0),
            [(u * w, t * run) for u, t, _ in corners],
        )
        for i in range(count + 1):
            u = i / count - 0.5
            rod("clay" if i % 4 else "ridge", pt(u, a, h), pt(u, b, k), 0.048, n=5)
        for side in S:
            u = side * 0.5
            lower, upper = pt(u, a, h), pt(u, b, k)
            face(
                "brick",
                [
                    lower,
                    upper,
                    (upper[0], y - 0.14, upper[2]),
                    (lower[0], y - 0.14, lower[2]),
                ],
                (0, 0, side) if wing else (side, 0, 0),
            )
            rod("stone", lower, upper, 0.11, n=4)
    rod("timber", pt(-0.5, 0, 0), pt(0.5, 0, 0), 0.12, n=6)


def roof(x, z, w, d, y, rise):
    for s in S:
        pitch(x, z, w, d / 2, y, rise, s)
    top = y + rise
    box("ridge", x, z, top - 0.045, w + 0.18, 0.34, 0.21)
    box("clay", x, z, top + 0.16, w + 0.22, 0.39, 0.09)
    for s in S:
        u = x + s * (w / 2 - 0.19)
        box("ridge", u, z, top + 0.23, 0.42, 0.36, 0.2, 0.055)
        box("clay", u + s * 0.09, z, top + 0.42, 0.21, 0.25, 0.12, 0.046)


def lattice(x, z, y, w, h):
    box("timber", x, z, y, w, 0.085, h)
    box("ivory", x, z + 0.048, y + 0.12, w - 0.18, 0.025, h - 0.24)
    for j in range(1, 6):
        box("timber", x + (j / 6 - 0.5) * w, z + 0.072, y, 0.052, 0.04, h)
    for t in (0.28, 0.68, 0.8):
        box("timber", x, z + 0.072, y + t * h, w, 0.045, 0.047)


def gateway(z, y, formal):
    w = 2.16 if formal else 1.72
    box("shade", 0, z, 0.14, w + 0.31, 0.22, 2.53)
    for s in S:
        box(
            "red" if formal else "oak",
            s * w * 0.249,
            z + 0.12,
            0.17,
            w * 0.48,
            0.12,
            2.31,
        )
        for j in range(3):
            for k in range(4 if formal else 1):
                rod(
                    "gold" if formal else "iron",
                    (s * w * (0.08 + j * 0.16), 0.52 + 0.55 * k, z + 0.18),
                    (s * w * (0.08 + j * 0.16), 0.52 + 0.55 * k, z + 0.23),
                    0.046,
                    n=6,
                )
        rod("gold", (s * 0.17, 1.31, z + 0.18), (s * 0.17, 1.31, z + 0.25), 0.097, n=8)
        box("stone", s * (w / 2 + 0.22), z + 0.25, 0, 0.34, 0.42, 0.48, 0.04)
        if formal:
            lantern(s * 1.69, y - 0.73, z + 0.45, 0.28)
    box("gold", 0, z + 0.22, y - 0.58, 1.95, 0.1, 0.47)
    box("blue", 0, z + 0.29, y - 0.53, 1.81, 0.06, 0.37)
    for j in range(2):
        box("stone", 0, z + 0.48 - j * 0.18, 0.1 * j, 2.49 - j * 0.13, 0.46, 0.105)


def hall(x, front, w, d, y, formal=False, street=True, material="wall"):
    z = front - d / 2
    wall = front - 0.86
    box(material, x, z - 0.19, 0, w - 0.19, d - 1.34, y)
    box("darkstone", x, z - 0.13, 0, w - 0.13, d - 1.18, 0.59)
    box("stone", x, wall + 0.19, 0, w - 0.15, 0.74, 0.24)
    box("timber", x, wall + 0.08, y - 0.46, w - 0.17, 0.46, 0.36)
    box("red" if formal else "oak", x, wall + 0.35, y - 0.36, w - 0.09, 0.16, 0.13)
    for s in S:
        edge = x + s * (w / 2 - 0.16)
        box("brick", edge, z, 0, 0.28, d - 0.52, y)
        box("stone", edge, front - 0.23, 0.08, 0.38, 0.27, 0.58, 0.022)
        # 门轴不居中时分别分配两边的开间。
        inner = 1.39 if formal else 1.15
        bays = max(1, round((abs(edge) - inner) / 2.15))
        step = (abs(edge) - inner) / bays
        for j in range(bays + 1):
            u = s * (inner + step * j)
            if j < bays:
                rod(
                    "red" if formal else "timber",
                    (u, 0.25, wall + 0.39),
                    (u, y - 0.13, wall + 0.39),
                    0.102,
                    n=8,
                )
                box("stone", u, wall + 0.39, 0.18, 0.31, 0.31, 0.31, 0.028)
                box("oak", u, wall + 0.39, y - 0.42, 0.45, 0.41, 0.15)
                if step > 1:
                    lattice(u + s * step / 2, wall + 0.042, 0.94, step - 0.27, 1.33)
    if street:
        gateway(wall, y, formal)
    else:
        lattice(0, wall + 0.068, 0.34, 2.53, 2.23)
    roof(x, z, w, d, y, 0.63 + d * 0.161)


def wing(s, outer, z, w, d):
    # 外侧高墙，内侧低檐，院落由两排单坡厢房夹成。
    low = 2.88
    high = low + w * 0.44
    inside = outer - s * w
    box("wall", outer - s * (w - 0.51) / 2, z, 0, w - 0.51, d - 0.13, low)
    box("brick", outer, z, 0, 0.27, d, high)
    box("clay", outer, z, high, 0.41, d + 0.1, 0.18)
    box("timber", inside + s * 0.37, z, low - 0.29, 0.36, d, 0.23)
    for j in range(5):
        a = z + d * (j / 4 - 0.5) * 0.93
        box("timber", inside + s * 0.26, a, 0, 0.14, 0.14, low)
        if j < 4:
            box("oak", inside + s * 0.49, a + d * 0.117, 0.5, 0.09, d * 0.17, 1.71)
    pitch(outer, z, d, w, low, high - low, -s, True)


def manor(w, d):
    rear = d - 5.32
    hall(0, -rear, w, 5.32, 4.68, True, False, "brick")
    hall(0, 0, 5.9, 3.66, 3.75, True, True, "brick")
    court = (rear + 3.69) / 2
    box("stone", 0, -court, 0.01, 6.84, rear - 3.69, 0.07)
    box("trim", 0, -court, 0.085, 1.98, rear - 3.69, 0.02)
    for s in S:
        wing(s, s * (w / 2 - 0.17), -court, 3.5, rear - 3.74)
        a = w / 2 - 2.95
        u = s * (2.95 + a / 2)
        box("brick", u, -2.32, 0, a, 2.68, 2.81)
        box("darkstone", u, -0.99, 0, a, 0.16, 0.48)
        box("stone", u, -0.99, 2.48, a, 0.21, 0.15)
        box("wall", u, -0.99, 0.79, a - 0.72, 0.08, 1.38)
        roof(u, -2.32, a, 3.24, 2.84, 0.74)
        for j in range(4):
            box("stone", s * 2.8, -court + (j - 1.5) * 1.89, 0.08, 0.59, 1.65, 0.12)


def shop(key, w, d, x):
    if key == "manor":
        manor(w, d)
        return
    if key in ("inn", "bazaar", "bank", "store"):
        # 前店后宅，店后保留天井和朝院落水的单坡房。
        end = d - 3.14
        # 酒楼的后进挑高一层，有临院木栏与遮雨披檐。
        if key == "inn":
            hall(x, -end, w, 3.14, 6.13, False, False)
            box("timber", x, -end - 0.39, 2.98, w, 0.72, 0.24)
            for j in range(5):
                u = x + (j - 2) * (w - 0.43) / 5
                lattice(u, -end - 0.82, 3.62, (w - 0.43) / 5 - 0.16, 1.65)
            for j in range(23):
                box(
                    "red",
                    x + (j / 22 - 0.5) * (w - 0.37),
                    -end - 0.1,
                    3.2,
                    0.058,
                    0.08,
                    0.64,
                )
            box("red", x, -end - 0.1, 3.83, w - 0.2, 0.12, 0.09)
            pitch(x, -end - 0.72, w - 0.18, 0.77, 2.88, 0.51, 1)
        else:
            hall(x, -end, w, 3.14, 4.32 if key == "bazaar" else 3.6, False, False)
        # 院中铺石，不让草坪直接穿进天井。
        box("stone", x, -(end + 3.65) / 2, 0.01, w - 0.43, end - 3.64, 0.07)
        for s in S:
            wing(
                s,
                x + s * (w / 2 - 0.16),
                -(end + 3.65) / 2,
                min(2.45, w * 0.25),
                end - 3.72,
            )
        d = 3.64
    formal = key in ("bank", "guild", "bazaar")
    h = {"quay": 3.43, "yard": 3.16, "lodge": 3.54, "inn": 3.8, "oracle": 3.11}.get(
        key, 3.68 if formal else 3.25
    )
    hall(x, 0, w, d, h, formal, True, "brick" if formal or key == "quay" else "wall")
    if key in ("bazaar", "store", "yard"):
        # 临街板台与堆货留在柱间，避开两个门格。
        for side in S:
            span = w / 2 + side * x - 2.21
            if span < 1.42:
                continue
            u = side * (1.66 + span / 2)
            box("timber", u, -0.44, 0.21, span, 0.62, 0.64)
            box("oak", u, -0.44, 0.85, span + 0.1, 0.72, 0.13)
            for j in range(int(span / 0.48)):
                a = u - span / 2 + 0.27 + j * 0.48
                if key == "yard":
                    rod("oak", (a, 0.98, -0.45), (a, 1.38, -0.45), 0.18, 0.154, n=10)
                else:
                    mat = ["red", "blue", "gold", "green"][j % 4]
                    rod(mat, (a, 1.15, -0.72), (a, 1.15, -0.23), 0.18, n=10)
                    rod("ivory", (a, 1.15, -0.24), (a, 1.15, -0.21), 0.069, n=7)
    if key in ("inn", "store", "quay", "lodge", "yard", "bazaar"):
        for s in S:
            u = x + s * (w / 2 - 0.64)
            rod("timber", (u, h - 0.23, -0.66), (u, h - 0.23, -0.03), 0.051)
            mat = {
                "inn": "banner",
                "quay": "blue",
                "yard": "sand",
                "lodge": "blue",
                "store": "red",
                "bazaar": "gold",
            }[key]
            box(mat, u, -0.13, h - 1.77, 0.58, 0.055, 1.52)
            for t in (0.12, 1.29):
                box("ivory", u, -0.09, h - 1.77 + t, 0.54, 0.045, 0.056)
            if key == "inn":
                lantern(u - s * 0.94, h - 0.82, -0.31)
