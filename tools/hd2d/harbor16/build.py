"""港城建筑试制。米制，Z 向上，门朝 -Y，经 Blender 输出到 Godot 的 +Z。"""

import subprocess
import json
import os
from math import sin, cos, pi
from pathlib import Path
from concurrent.futures import ThreadPoolExecutor

REPO = Path(__file__).resolve().parents[3]
_out = Path(os.environ.get("BAKE16_DIR", "build/bake16"))
OUT = _out if _out.is_absolute() else REPO / _out
OUT.mkdir(parents=True, exist_ok=True)
if not (OUT / ".gdignore").exists():
    (OUT / ".gdignore").write_text("")
os.chdir(OUT)
pal = dict(
    lime="f2e1bb",
    chalk="fff0d5",
    ochre="d69552",
    rose="ce795a",
    clay="bf7850",
    mud="995334",
    rock="928479",
    ashlar="c3b5a1",
    sand="d0a273",
    brick="ac503a",
    red="8c3828",
    oak="633921",
    timber="432922",
    cedar="a55f35",
    boards="854833",
    gold="efb34e",
    iron="403532",
    pane="263540",
    light="fec36b",
    tile="af4d32",
    terra="c96943",
    slate="455568",
    lead="657880",
    copper="42857c",
    blue="2d6274",
    green="406b54",
    straw="c18e4c",
    bamboo="c68747",
    indigo="364e68",
    verm="a13522",
    flag="a53524",
    rouge="9e412e",
)


def fmt(v):
    if isinstance(v, (tuple, list)):
        return (
            ("(" if isinstance(v, tuple) else "[")
            + ",".join(map(fmt, v))
            + (")" if isinstance(v, tuple) else "]")
        )
    return ("%.5f" % v).rstrip("0").rstrip(".") if isinstance(v, float) else str(v)


def part(m, s):
    c = tuple(i / 255 for i in bytes.fromhex(pal[m]))
    lines.append(f'p{len(lines)} = {s} | mat("{m}",color={fmt(c)})')


def box(m, x, y, z, w, d, h):
    if min(w, d, h) > 0:
        part(m, f"box({fmt(w)},{fmt(d)},{fmt(h)},at={fmt((x, y, z + h / 2))})")


def cyl(m, x, y, z, r, h, n=16, r1=None):
    p = "cyl(" + fmt(r) if r1 is None else "cone(" + fmt(r) + "," + fmt(r1)
    part(m, f"{p},{fmt(h)},segs={n},at={fmt((x, y, z + h / 2))})")


def rod(m, *pts, r=0.045):
    part(m, "tube(" + fmt(list(pts)) + ",r=" + fmt(r) + ",segs=6)")


def face(m, pts, y, t):
    part(
        m,
        "extrude2d("
        + fmt(pts)
        + ","
        + fmt(-y - t / 2)
        + ","
        + fmt(-y + t / 2)
        + ") | rot(90,0,0)",
    )


def sheet(m, pts, t=0.08):
    part(m, "sheet(" + fmt(pts) + ",t=" + fmt(t) + ")")


def span(x, w, n):
    return [x + w * ((i + 0.5) / n - 0.5) for i in range(n)]


S = [-1, 1]


def arch(m, x, y, z, w, h, t=0.12, k=0.42):
    a = w / 2
    face(
        m,
        [(x - a, z), (x + a, z)]
        + [
            (x + a * cos(i * pi / 10), z + h - k * w * (1 - sin(i * pi / 10)))
            for i in range(11)
        ],
        y,
        t,
    )


def portal(x, y, z, w=1.35, h=2.25, m="ashlar", door="oak", arched=True):
    f = arch if arched else box
    f(m, x, y - 0.075, z, w + 0.43, h + 0.25, 0.24) if arched else f(
        m, x, y - 0.075, z, w + 0.43, 0.24, h + 0.25
    )
    f("timber", x, y - 0.21, z, w + 0.1, h + 0.07, 0.06) if arched else f(
        "timber", x, y - 0.21, z, w + 0.1, 0.06, h + 0.07
    )
    f(door, x, y - 0.25, z, w, h, 0.06) if arched else f(
        door, x, y - 0.25, z, w, 0.06, h
    )
    box("rock", x, y - 0.24, z, w + 0.28, 0.56, 0.11)
    box("iron", x, y - 0.3, z + 0.08, 0.035, 0.04, h - 0.1)
    for a in S:
        for v in [0.22, 0.68]:
            box("iron", x + a * w * 0.335, y - 0.294, z + v * h, w * 0.32, 0.042, 0.075)
        box("gold", x + a * 0.104, y - 0.33, z + 0.43 * h, 0.07, 0.06, 0.115)
    if arched:
        box(m, x, y - 0.235, z + h - 0.05, 0.26, 0.13, 0.38)


def win(x, y, z, w=0.78, h=1.22, trim="chalk", sh="", arc=False, gl="pane", cross=True):
    if arc:
        arch(trim, x, y - 0.045, z, w + 0.21, h + 0.16, 0.14)
        arch(gl, x, y - 0.127, z + 0.045, w, h - 0.02, 0.052)
    else:
        box(trim, x, y - 0.05, z, w + 0.18, 0.135, h + 0.12)
        box(gl, x, y - 0.125, z + 0.05, w, 0.055, h - 0.018)
    if cross:
        box(trim, x, y - 0.16, z + 0.04, 0.055, 0.045, h - 0.045)
        box(trim, x, y - 0.16, z + 0.56 * h, w, 0.045, 0.056)
    box(trim, x, y - 0.1, z - 0.055, w + 0.34, 0.3, 0.105)
    if sh:
        for s in S:
            box(sh, x + s * w * 0.735, y - 0.09, z + 0.02, w * 0.41, 0.08, h)


def side(x, y, z, w, d, n, trim="chalk", h=1.08):
    for s in S:
        for b in span(y, d * 0.86, n):
            a = x + s * w / 2
            box(trim, a + s * 0.035, b, z, 0.115, 0.93, h + 0.18)
            box("pane", a + s * 0.1, b, z + 0.06, 0.035, 0.75, h - 0.025)
            box(trim, a + s * 0.13, b, z + 0.055, 0.04, 0.05, h)
            box(trim, a + s * 0.08, b, z - 0.04, 0.22, 1.05, 0.105)


def body(x, y, z, w, d, h, wall, trim="ashlar", plinth="rock", corn=True):
    box(wall, x, y, z, w, d, h)
    if plinth:
        box(plinth, x, y, z, w + 0.14, d + 0.14, 0.33)
    if corn:
        box(trim, x, y, z + h - 0.225, w + 0.21, d + 0.21, 0.14)
        box(trim, x, y, z + h - 0.092, w + 0.39, d + 0.39, 0.13)


def hip(x, y, z, w, d, h, m="tile", ridge=None):
    if ridge is None:
        ridge = max(0.08, w - d * 0.78)

    def rect(w, d):
        return [
            (x + i * w / 2, y + j * d / 2)
            for i, j in [(-1, -1), (1, -1), (1, 1), (-1, 1)]
        ]

    box("timber", x, y, z - 0.1, w - 0.04, d - 0.04, 0.12)
    part(m, "loft(" + fmt([(z, rect(w, d)), (z + h, rect(ridge, 0.055))]) + ",t=0)")
    box(m, x, y, z + h - 0.04, ridge + 0.17, 0.2, 0.145)
    for i in S:
        for j in S:
            rod(
                m,
                (x + i * w / 2, y + j * d / 2, z),
                (x + i * ridge / 2, y, z + h),
                r=0.079,
            )


def gable(x, y, z, w, d, h, m, wall, trim="timber", e=0.24):
    for s in S:
        face(
            wall,
            [(x - w / 2, z - 0.05), (x + w / 2, z - 0.05), (x, z + h)],
            y + s * (d / 2 - 0.06),
            0.12,
        )
        pts = [(x + s * (w / 2 + e), z - h * 2 * e / w), (x, z + h)]
        face(m, [*pts, (x, z + h + 0.12), (pts[0][0], pts[0][1] + 0.12)], y, d + 2 * e)
        for j in S:
            rod(
                trim,
                (pts[0][0], y + j * (d / 2 + e), pts[0][1]),
                (x, y + j * (d / 2 + e), z + h + 0.07),
                r=0.09,
            )
    box(m, x, y, z + h, w * 0.047, d + 2 * e + 0.11, 0.18)


def chimney(x, y, z, h, m="brick"):
    box(m, x, y, z, 0.53, 0.58, h)
    box(m, x, y, z + h - 0.2, 0.71, 0.74, 0.16)
    for a in S:
        cyl(m, x + 0.147 * a, y, z + h, 0.124, 0.31, 8)


def balcony(x, y, z, w, m="iron", d=0.61):
    box("ashlar", x, y - d / 2, z - 0.14, w + 0.22, d + 0.13, 0.16)
    for a in span(x, w, round(w * 5)):
        box(m, a, y - d, z, 0.044, 0.045, 0.62)
    for h in [0.12, 0.57]:
        box(m, x, y - d, z + h, w, 0.08, 0.07)
    for a in S:
        box(m, x + a * w * 0.49, y - d / 2, z + 0.57, 0.08, d, 0.07)


def gallery(x, y, z, w, h, n, wall="lime", trim="ashlar", depth=0.95):
    # 拱廊由拱肩和柱构成，留空供侧向透光。
    b = w / n
    r = (b - 0.25) / 2
    v = h - r - 0.23
    for i in range(n + 1):
        a = x - w / 2 + i * b
        box(trim, a, y, z, 0.255, depth * 0.58, v)
        for dh in [0, v - 0.13]:
            box(trim, a, y, z + dh, 0.405, depth * 0.73, 0.16)
    for a in span(x, w, n):
        p = [
            (a + r * cos(i * pi / 12), z + v + r * sin(i * pi / 12)) for i in range(13)
        ]
        face(
            wall,
            [
                (a - b / 2, z + v),
                *reversed(p),
                (a + b / 2, z + v),
                (a + b / 2, z + h),
                (a - b / 2, z + h),
            ],
            y,
            depth * 0.57,
        )
        rod(trim, *[(xx, y - depth * 0.3, zz) for xx, zz in p], r=0.068)
    box(trim, x, y + 0.22, z + h - 0.12, w + 0.34, depth + 1.02, 0.15)


def banner(x, y, z, m="flag"):
    cyl("oak", x, y, z, 0.048, 2.1, 8)
    cyl("gold", x, y, z + 2.09, 0.082, 0.16, 8)
    sheet(
        m,
        [
            [
                (x, y, z + 2),
                (x + 0.75, y - 0.19, z + 1.89),
                (x + 1.54, y + 0.06, z + 2.04),
            ],
            [
                (x, y, z + 1.23),
                (x + 0.75, y - 0.19, z + 1.11),
                (x + 1.54, y + 0.06, z + 1.32),
            ],
        ],
        0.026,
    )


def shop(x, y, z, w, m):
    for i, a in enumerate(span(x, w, 7)):
        u = w / 14
        sheet(
            m if i % 2 == 0 else "lime",
            [
                [(a - u, y, z), (a + u, y, z)],
                [(a - u, y - 1, z - 0.44), (a + u, y - 1, z - 0.44)],
            ],
            0.04,
        )
        box(m if i % 2 == 0 else "lime", a, y - 1, z - 0.58, 2 * u, 0.046, 0.14)
    for s in S:
        rod("oak", (x + s * w * 0.46, y, z - 1), (x + s * w * 0.46, y - 1, z - 0.46))


def north(kind):
    step = kind in ["dutch", "hanse", "flanders"]
    timber = kind in ["tudor", "norman"]
    wood = kind == "bergen"
    w = 5.45
    d = 7
    y = -3.5
    wall = dict(
        tudor="lime",
        norman="ochre",
        bergen="boards",
        hanse="red",
        flanders="brick",
        dutch="brick",
    )[kind]
    roof = (
        "slate"
        if kind in ["tudor", "flanders"]
        else "rouge"
        if kind == "norman"
        else "tile"
    )
    trim = (
        "timber"
        if timber
        else "cedar"
        if wood
        else "sand"
        if kind == "hanse"
        else "chalk"
    )
    h = 5.32 if timber or wood else 7.48
    body(0, 0, 0, w, d, h, wall, trim)
    gable(0, 0, h, w, d, 3.65, roof, wall, trim, 0.035 if step else 0.28)
    if step:
        for j in S:
            for i in range(6):
                if i == 0 and j == 1:
                    continue
                a = i * 0.475
                u = h + 4.16 - i * 0.615
                box(wall, j * a, y - 0.124, h - 0.22, 0.49, 0.33, u - h + 0.22)
                box(trim, j * a, y - 0.123, u, 0.605, 0.49, 0.15)
        if kind == "hanse":
            for a in span(0, 4.8, 5):
                v = h + 4.65 - abs(a) * 1.23
                box("brick", a, y - 0.32, h - 0.16, 0.29, 0.29, v - h)
                cyl("copper", a, y - 0.32, v - 0.19, 0.29, 0.73, 4, 0.015)
        win(0, y - 0.305, h + 0.44, 0.84, 1.5, trim, arc=True)
        rod("oak", (0, y - 0.33, h + 2.49), (0, y - 1.28, h + 2.49), r=0.095)
        rod("iron", (0, y - 1.17, h + 2.49), (0, y - 1.17, h + 1.94), r=0.031)
    else:
        box(trim, 0, y - 0.1, h - 0.09, w + 0.42, 0.22, 0.21)
        win(0, y, h + 0.6, 0.95, 1.13, trim)
        for a in S:
            rod(trim, (a * 2.1, y - 0.08, h), (a * 0.44, y - 0.08, h + 2.4), r=0.09)
    if timber:
        for s in S:
            for a in span(0, d, 6):
                box(trim, s * w / 2, a, 0, 0.13, 0.17, h)
            for a in span(0, w + 0.16, 9):
                box(trim, a, y, 0, 0.137, 0.157, h)
            for a in [-2.56, 1.57]:
                rod(trim, (a, y - 0.085, 2.66), (a + 0.96, y - 0.085, 3.52), r=0.085)
            box(trim, 0, y, 3.41, w + 0.05, 0.18, 0.12)
    if not wood:
        chimney(1.54, 1.81, h + 0.77, 2.68)
    for level in range(1, round(h / 2.55)):
        box(trim, 0, 0, 2.51 * level, w + 0.24, d + 0.24, 0.17)
        side(0, 0, 2.51 * level + 0.71, w, d, 3, trim)
        for i, a in enumerate(span(0, 4.84, 3)):
            win(
                a,
                y,
                2.51 * level + 0.69,
                1.14,
                1.35,
                trim,
                arc=kind == "flanders",
                gl="light" if i == 2 and level == 1 else "pane",
            )
    portal(0, y, 0, 1.15, 2.11, trim, "cedar", step)
    for s in S:
        win(1.75 * s, y, 0.73, 1.02, 1.24, trim, arc=step)
    if timber or wood:
        shop(-1.6, y - 0.1, 2.34, 2.02, "green" if timber else "ochre")
    if kind == "tudor":
        box("timber", 0, y - 0.29, 2.84, 2.06, 0.66, 1.96)
        for a in [-0.54, 0, 0.54]:
            win(a, y - 0.62, 3.12, 0.44, 1.32, "oak", gl="light" if a == 0 else "pane")
        hip(0, y - 0.28, 4.82, 2.34, 1.16, 0.53, "slate")
        for a in S:
            rod("timber", (a * 0.84, y, 2.23), (a * 0.84, y - 0.6, 2.88), r=0.09)


jobs = {}


def model(key, label, fn, *args):
    global lines
    lines = []
    fn(*args)
    jobs[key] = label
    Path("source/" + key + ".sculta").write_text("\n".join(lines) + "\n")


for k, t in zip(
    "tudor norman dutch flanders hanse bergen".split(),
    "伦敦·都铎木构 南特·赭墙木构 阿姆斯特丹·吊梁行栈 安特卫普·石带砖楼 吕贝克·砖砌尖山 卑尔根·木板货栈".split(),
):
    model(k, t, north, k)


def south(kind):
    ven = kind == "venice"
    gen = kind == "liguria"
    colony = kind in ["havana", "bahia"]
    w = 8.5 if ven or gen else 7.2
    d = 6
    y = -3
    h = 8.29 if ven or gen else 5.68
    wall, trim, sh, roof = dict(
        lisboa=("chalk", "sand", "blue", "tile"),
        andalus=("ochre", "lime", "green", "rouge"),
        liguria=("rose", "lime", "green", "rouge"),
        venice=("rose", "chalk", "", "terra"),
        havana=("ochre", "lime", "blue", "tile"),
        bahia=("lime", "blue", "green", "terra"),
        provence=("sand", "ashlar", "blue", "tile"),
        dalmatia=("ashlar", "lime", "green", "tile"),
    )[kind]
    body(0, 0, 0, w, d, h, wall, trim)
    hip(0, 0, h, w + 0.72, d + 0.68, 2.02, roof)
    if ven or gen:
        for s in S:
            for i in range(16):
                box(
                    trim,
                    s * (w / 2 - 0.16),
                    y - 0.054,
                    0.51 * i,
                    0.49 if i % 2 else 0.33,
                    0.15,
                    0.48,
                )
        for a in span(0, 6.4, 3):
            portal(a, y, 0, 1.54, 2.37, trim, "oak") if abs(a) < 0.1 else win(
                a, y, 0.68, 1.05, 1.62, trim, "green", True
            )
        for z in [2.86, 5.59]:
            box(trim, 0, 0, z, w + 0.21, d + 0.2, 0.13)
            for a in span(0, 4.02, 4) if ven else span(0, 7.68, 5):
                win(a, y, z + 0.44, 0.79, 1.81, trim, arc=True)
            if ven:
                for a in S:
                    win(a * 3.08, y, z + 0.46, 0.93, 1.76, trim, "green", True)
            balcony(0, y, z + 0.4, 4.4 if ven else 2.4, "chalk" if ven else "iron")
            side(0, 0, z + 0.53, w, d, 3, trim, 1.48)
        for s in S:
            x = s * 2.56
            box("brick", x, 1, h + 1, 0.57, 0.57, 1.7)
            cyl("brick", x, 1, h + 2.67, 0.39, 0.6, 8, 0.56)
            cyl(trim, x, 1, h + 3.25, 0.59, 0.14, 8)
    else:
        box(trim, 0, 0, 2.76, w + 0.15, d + 0.15, 0.16)
        for a in span(0, 6.67, 3):
            win(a, y, 3.43, 0.89, 1.52, trim, sh, kind == "andalus")
        if colony or kind == "andalus":
            gallery(0, y - 1, 0, w - 0.05, 2.87, 3, wall, trim)
            balcony(0, y, 3.01, w, "oak", 1.42)
            if colony:
                for a in span(0, w + 0.52, 4):
                    box("oak", a, y - 1.36, 3.02, 0.135, 0.14, 2.41)
                hip(0, y - 0.62, 5.36, w + 0.32, 2.06, 0.56, roof)
        else:
            balcony(0, y, 3.34, 1.9)
            chimney(2, 1.32, h + 0.56, 2.2, wall)
            if kind == "lisboa":
                box("sand", 0, y - 0.038, 0.31, w, 0.093, 0.48)
        portal(0, y, 0, 1.29, 2.32, trim, "oak")
        for s in S:
            win(s * 2.19, y, 0.94, 0.97, 1.21, trim, sh)
        if kind == "provence":
            shop(-2.18, y - 0.16, 2.51, 2.72, "red")
        for z in [0.92, 3.48]:
            side(0, 0, z, w, d, 3, trim, 1.28)


for k, t in zip(
    "lisboa andalus liguria venice dalmatia provence havana bahia".split(),
    "里斯本·蓝釉白墙 塞维利亚·赭色骑楼 热那亚·商人邸 威尼斯·联拱宅 拉古萨·石砌街屋 马赛·百叶商铺 哈瓦那·木廊宅 巴西海岸·灰泥外廊".split(),
):
    model(k, t, south, k)


def merlon(x, y, z, w, d, m, n, side=True):
    box(m, x, y, z, w + 0.24, d + 0.24, 0.21)
    for s in S:
        for a in span(x, w, n):
            box(m, a, y + s * (d / 2 - 0.09), z + 0.2, w / n * 0.54, 0.36, 0.54)
        if side:
            for a in span(y, d, max(2, round(d * n / w)))[1:-1]:
                box(m, x + s * (w / 2 - 0.09), a, z + 0.2, 0.36, w / n * 0.54, 0.54)


def dome(x, y, z, r, m, point=1.0):
    cyl("ashlar", x, y, z, r, 0.46, 20)
    cyl(m, x, y, z + 0.37, r * 1.06, 0.18, 20)
    for i in range(6):
        a = i * pi / 12
        b = (i + 1) * pi / 12
        cyl(
            m,
            x,
            y,
            z + 0.55 + r * point * sin(a),
            r * cos(a),
            r * point * (sin(b) - sin(a)),
            20,
            max(0.018, r * cos(b)),
        )
    cyl("gold", x, y, z + 0.52 + r * point, 0.094, 0.78, 8, 0.028)
    cyl("gold", x, y, z + 0.79 + r * point, 0.19, 0.21, 8, 0.11)


def turret(x, y, r, h, wall, top, n=16):
    cyl(wall, x, y, 0, r, h, n)
    cyl("rock", x, y, 0, r * 1.14, 0.79, n, r * 1.02)
    for z in [h * 0.48, h - 0.63, h - 0.27]:
        cyl("ashlar" if wall != "brick" else "red", x, y, z, r + 0.11, 0.18, n)
    for j in range(0, n, 2 if n == 16 else 1):
        a = 2 * pi * (j + 0.5) / n
        for z in [h * 0.36, h * 0.69]:
            part(
                "pane",
                f"box(0.17,0.09,0.83) | rot(0,0,{fmt(a * 180 / pi)}) | move({fmt(x + r * 0.98 * sin(a))},{fmt(y - r * 0.98 * cos(a))},{fmt(z)})",
            )
    if top == "cap":
        dome(x, y, h, r, "lead", 0.85)
    elif top:
        cyl("slate", x, y, h, r * 1.21, 0.32, n, r)
        cyl("slate", x, y, h + 0.32, r, r * 2.03, n, 0.045)
        cyl("gold", x, y, h + 0.31 + r * 2.03, 0.082, 0.53, 8)
    else:
        for j in range(10):
            a = pi * j / 5
            box(wall, x + r * 0.87 * sin(a), y - r * 0.87 * cos(a), h, 0.36, 0.4, 0.49)


def london():
    body(0, 1.64, 0, 10.9, 7.95, 10.48, "ashlar", "chalk")
    merlon(0, 1.64, 10.48, 10.9, 7.95, "lime", 12)
    hip(0, 1.64, 10.51, 8.87, 5.88, 0.78, "lead", 5.82)
    for x in [-2.77, 2.77]:
        chimney(x, 2.57, 10.83, 1.22, "ashlar")
    for a in span(0, 8.58, 5):
        for z in [4.98, 8.18]:
            win(a, -2.345, z, 0.78, 1.3, "chalk", arc=True)
    for a in [-3.38, 0, 3.38]:
        box("lime", a, -2.4, 0, 0.4, 0.32, 10.45)
    for z in [5, 8.2]:
        side(0, 1.64, z, 10.9, 7.95, 3, "chalk", 1.25)
    for s in S:
        for j in S:
            x = s * 5.05
            y = 1.64 + j * 3.69
            if s == 1 and j == 1:
                turret(x, y, 1.21, 12.6, "ashlar", "cap")
            else:
                body(x, y, 0, 1.82, 1.82, 12.06, "ashlar", "lime")
                win(x, y - 0.91, 10.26, 0.49, 0.98, "chalk", arc=True)
                dome(x, y, 12.06, 0.95, "lead", 1)
    for s in S:
        turret(s * 2.14, -5.54, 1.29, 5.72, "rock", False)
        box("rock", s * 4.6, -4.92, 0, 5, 1.29, 3.78)
        merlon(s * 4.6, -4.92, 3.78, 5, 1.29, "ashlar", 6)
        box("rock", s * 6.55, -1.7, 0, 1.08, 6.12, 3.47)
    box("rock", 0, -5.03, 0, 4.17, 1.96, 4.54)
    portal(0, -6.02, 0, 2.11, 3.37, "ashlar")
    merlon(0, -5.03, 4.54, 4.17, 1.96, "ashlar", 5)
    banner(-5.05, 5.33, 13.71)


def muiden():
    for s in S:
        box("brick", s * 6, 0, 0, 1.2, 9, 5.4)
        merlon(s * 6, 0, 5.4, 1.2, 9, "brick", 2)
        for j in S:
            turret(s * 6, j * 4.34, 1.55, 8.45 + j * 0.77, "brick", True)
    body(0, 3.12, 0, 11.98, 3.76, 7.06, "brick", "red")
    hip(0, 3.12, 7.06, 12.32, 4.41, 3.09, "slate", 9.64)
    for a in span(0, 8.7, 3):
        win(a, 1.22, 5.04, 0.68, 1.26, "sand", arc=True)
        box("brick", a, 1.89, 7.3, 1.26, 1.75, 1.46)
        gable(a, 1.89, 8.76, 1.29, 1.88, 0.97, "slate", "brick", e=0.08)
        win(a, 1.01, 7.64, 0.48, 0.82, "sand")
    box("brick", 0, -4.26, 0, 12, 1.36, 4.54)
    merlon(0, -4.26, 4.54, 12, 1.36, "red", 14)
    body(0, -4.5, 0, 4.04, 3.06, 6.25, "brick", "red")
    hip(0, -4.5, 6.25, 4.61, 3.59, 2.26, "slate")
    portal(0, -6.04, 0, 2.05, 3.41, "sand")
    for s in S:
        win(s * 0.8, -6.04, 4.39, 0.56, 1.03, "sand")
        for a in [3.08, 4.08]:
            box("pane", s * a, -4.96, 2.89, 0.14, 0.1, 0.81)
    banner(0, -4.5, 8.47)


model("white_tower", "伦敦·白塔与门楼", london)
model("muiden", "阿姆斯特丹·穆伊登水堡", muiden)


def palace(kind):
    isl = kind == "topkapi"
    gen = kind == "ducale"
    sev = kind == "alcazar"
    m = "sand" if sev else "ashlar" if gen else "lime"
    trim = "chalk" if not sev else "ochre"
    if isl:
        for s in S:
            box("ashlar", s * 5.76, 0, 0, 6.22, 1.62, 4.57)
            merlon(s * 5.76, 0, 4.57, 6.22, 1.62, "lime", 8)
            turret(s * 2.99, -0.86, 1.16, 8.75, "lime", True, 8)
            body(s * 4.68, 2.76, 0, 5.52, 4.44, 4.29, "lime")
            for a in [3.37, 6.02]:
                dome(a * s, 2.81, 4.29, 1.37, "lead")
        body(0, 0, 0, 5.62, 4, 6.63, "ashlar", "lime")
        hip(0, 0, 6.63, 6.36, 4.57, 1.08, "lead")
        portal(0, -2, 0, 2.61, 3.95, "chalk")
        box("green", 0, -2.09, 4.52, 3.53, 0.17, 0.87)
        for a in span(0, 2.85, 5):
            face(
                "gold",
                [(a - 0.16, 4.95), (a, 4.74), (a + 0.16, 4.95), (a, 5.16)],
                -2.19,
                0.045,
            )
        for a in S:
            box("flag", a * 1.95, -2.15, 2.4, 0.51, 0.09, 1.83)
            cyl("gold", a * 1.95, -2.23, 3.5, 0.16, 0.05, 12)
        return
    h = 7.76 if gen else 5.96
    for z in [1.34, 3.86, 6.13] if gen else [1.24, 3.87]:
        side(0, 1, z, 16.31, 6, 3, trim)
    body(0, 1, 0, 16.31, 6, h, m, trim)
    hip(0, 1, h, 16.94, 6.62, 2.03, "tile")
    gallery(0, -3.36, 0, 11.63 if sev else 16.18, 3.12, 6 if sev else 9, m, trim, 1.79)
    for a in span(0, 15.72, 9):
        win(a, -2, 1, 0.71, 1.31, "sand", arc=True)
        win(a, -2, 3.86, 0.83, 1.51, trim, arc=True)
        if gen:
            win(a, -2, 6.13, 0.77, 1.16, trim, arc=True)
    box(trim, 0, -2.67, 3.1, 12.12 if sev else 16.52, 1.73, 0.27)
    if gen:
        box(trim, 0, 1, 5.78, 16.54, 6.26, 0.17)
        for a in span(0, 16.22, 19):
            for s in S:
                face(
                    "ashlar",
                    [
                        (a, -0.01 + h),
                        (a + 0.29 * s, h - 0.02),
                        (a + 0.29 * s, h + 0.68),
                        (a, h + 0.4),
                    ],
                    -2.19,
                    0.38,
                )
        body(-6.42, -0.71, 0, 3.99, 5.91, 11.85, "rock", "ashlar")
        for z in [4.66, 7.55, 10.18]:
            for a in [-7.06, -5.78]:
                win(a, -3.7, z, 0.62, 1.06, "sand", arc=True)
        merlon(-6.42, -0.71, 11.85, 4, 5.98, "ashlar", 5)
        body(-6.42, -0.4, 11.92, 2.26, 2.66, 2.31, "brick", "sand")
        hip(-6.42, -0.4, 14.23, 2.79, 3, 1.86, "slate", 0.15)
        banner(-6.42, -0.4, 16.15, "flag")
        box("ashlar", 0, -3.54, 0, 4.66, 2.99, 4.23)
        portal(0, -5.05, 0, 2.28, 3.42, "lime")
        balcony(0, -2.08, 4.26, 4.53, "chalk", 3.08)
    elif sev:
        for s in S:
            body(7.14 * s, -1.45, 0, 3.54, 5.66, 7.61, "sand", "ochre")
            merlon(7.14 * s, -1.45, 7.61, 3.54, 5.66, "sand", 5)
            for z in [2, 5.36]:
                win(7.14 * s, -4.3, z, 0.7, 1.39, "lime", arc=True)
        body(0, -3, 0, 5.65, 3.41, 7.65, "ochre", "sand")
        for j in range(4):
            box(
                "red" if j % 2 == 0 else "lime",
                0,
                -4.77 - j * 0.042,
                0.32,
                4.72 - j * 0.28,
                0.13,
                3.92 - j * 0.14,
            )
        portal(0, -5, 0, 2.13, 3.26, "sand", "timber", False)
        for a in span(0, 3.94, 3):
            win(a, -4.71, 4.63, 0.83, 1.36, "lime", arc=True, cross=False)
        for j in range(3):
            box(
                ["blue", "lime", "blue"][j], 0, -4.77, 6.39 + j * 0.18, 5.52, 0.16, 0.16
            )
        hip(0, -3, 7.65, 6.74, 4.8, 1.44, "tile")
        for a in span(0, 5.36, 13):
            box("oak", a, -4.98, 7.08, 0.17, 0.68, 0.59)
        hip(1.4, 1.71, 7.17, 4.8, 4.1, 1.38, "tile", 1.03)
    else:
        body(-5.98, -1.23, 0, 5.62, 6.91, 9.43, "lime", "sand")
        for z in [1.34, 4.18, 7.13]:
            for a in span(-5.98, 4.89, 3):
                win(a, -4.7, z, 0.77, 1.44, "sand", arc=True)
            side(-5.98, -1.23, z, 5.62, 6.91, 3, "sand", 1.44)
        for s in S:
            box("ashlar", -5.98 + 2.62 * s, -4.69, 0, 0.42, 0.38, 9.31)
        hip(-5.98, -1.23, 9.43, 6.23, 7.44, 1.68, "tile", 0.35)
        banner(-5.98, -1.23, 11.06)
        body(0, -3.5, 0, 3.77, 2.4, 5.24, "lime", "sand")
        portal(0, -4.71, 0, 2.08, 3.36, "sand")
        face("lime", [(-2, 5.22), (2, 5.22), (0, 6.4)], -4.6, 0.45)
        for s in S:
            rod("sand", (2.04 * s, -4.85, 5.21), (0, -4.85, 6.46), r=0.13)
        for a in span(4.8, 6.3, 4):
            balcony(a, -2.04, 3.73, 1.19, "iron")
    for s in S:
        box("flag", s * 1.58, -5.27 if sev else -5.17, 1.93, 0.54, 0.075, 1.99)
        box("gold", s * 1.58, -5.32 if sev else -5.22, 3.39, 0.38, 0.05, 0.08)


for k, t in zip(
    "ribeira alcazar ducale topkapi".split(),
    "里斯本·里贝拉宫 塞维利亚·王宫 热那亚·总督宫 伊斯坦布尔·迎礼门".split(),
):
    model(k, t, palace, k)


def church(south):
    m = "lime" if south else "brick"
    t = "sand" if south else "ashlar"
    roof = "tile" if south else "slate"
    body(0, 0, 0, 6.15, 9, 6.35, m, t)
    gable(0, 0, 6.35, 6.17, 9, 2.51, roof, m, t)
    for s in S:
        body(3.5 * s, 0, 0, 2.03, 8, 3.84, m, t)
        hip(3.5 * s, 0, 3.84, 2.41, 8.55, 0.77, roof)
        side(0, 0, 1.21, 9, 8, 4, t, 1.96)
        for a in span(0, 8.12, 5):
            box(t, 4.58 * s, a, 0, 0.49, 0.36, 3.74)
        box(t, 2.68 * s, -4.52, 0, 0.4, 0.4, 6.31)
    portal(0, -4.52, 0, 2.01, 3.28, t)
    for r, y, c in [(1.2, -4.62, t), (0.96, -4.72, "blue")]:
        part(c, f"cyl({r},0.19,segs=24,axis=y,at=(0,{y},5.24))")
    for i in range(8):
        rod(
            t,
            (0, -4.82, 5.24),
            (0.91 * cos(i * pi / 4), -4.82, 5.24 + 0.91 * sin(i * pi / 4)),
            r=0.048,
        )
    box(t, 0, -4.63, 8.82, 0.15, 0.15, 1.35)
    box(t, 0, -4.63, 9.47, 0.84, 0.16, 0.15)
    x = -4.32
    y = -2.86
    body(x, y, 0, 2.89, 3.25, 9.47, m, t)
    for z in [4.2, 7.38]:
        for a in [-0.56, 0.56]:
            win(x + a, y - 1.64, z, 0.57, 1.5, t, arc=True, cross=False)
        side(x, y, z, 2.89, 3.25, 2, t, 1.49)
    if south:
        dome(x, y, 9.47, 1.34, "tile")
    else:
        hip(x, y, 9.47, 3.47, 3.78, 4.26, "copper", 0.16)
        cyl("gold", x, y, 13.8, 0.08, 0.92)


model("belfry", "北海·砖砌钟楼教堂", church, False)
model("igreja", "伊比利亚·玫瑰窗教堂", church, True)


def east(kind):
    indian = kind == "gujarat"
    sw = kind == "lamu"
    cairo = kind == "cairo"
    ot = kind == "bursa"
    mud = kind == "sahel"
    m = (
        "clay"
        if mud
        else "rose"
        if indian
        else "lime"
        if ot or sw
        else "sand"
        if cairo
        else "chalk"
    )
    t = (
        "mud"
        if mud
        else "cedar"
        if ot
        else "sand"
        if sw
        else "lime"
        if indian or cairo
        else "ashlar"
    )
    w = 7.4
    h = 5.97 if not cairo else 8.68
    body(0, 0, 0, w, 6, h, m, t, "rock" if not mud else "mud", not mud)
    if ot:
        hip(0, 0, h, 8.76, 7.38, 1.94, "tile")
        box("timber", 0, 0, 2.79, 8, 6.51, 0.24)
        box("ochre", 0, 0, 3, 7.81, 6.35, 2.82)
        for a in span(0, 7.62, 7):
            box("oak", a, -3.2, 3, 0.11, 0.12, 2.89)
        chimney(2.1, 1, h + 0.63, 2, "lime")
    else:
        for s in S:
            box(m, 0, s * 2.89, h, 7.46, 0.28, 0.56)
            box(m, s * 3.59, 0, h, 0.28, 6, 0.56)
        if not mud:
            body(1.3, 1.1, h, 3.14, 2.72, 1.86, m, t, None)
            box("oak", 1.3, -0.29, h, 1, 0.14, 1.64)
            if indian:
                for s in S:
                    for j in S:
                        cyl(
                            "sand", -2.16 + s * 0.86, -1.52 + j * 0.8, h, 0.105, 2.27, 8
                        )
                box(t, -2.16, -1.52, h + 2.21, 2.45, 2.42, 0.22)
                dome(-2.16, -1.52, h + 2.4, 0.94, "sand", 1.1)
            if sw:
                hip(1.3, 1.1, h + 1.86, 4, 3.51, 1.31, "straw")
    if mud:
        for a in span(0, 7.21, 5):
            box(m, a, -3.04, 0, 0.48, 0.68, h + 0.94)
            cyl(m, a, -3.04, h + 0.94, 0.34, 0.56, 4, 0.084)
        for z in [2.81, 5.56]:
            for a in span(0, 7.14, 15):
                rod("timber", (a, -3, z), (a, -3.56, z), r=0.079)
        for a in span(0, 6, 4):
            win(a, -3, 3.65, 0.45, 0.92, "mud", cross=False)
    else:
        for z in [3.51, 6.48] if cairo else [3.48]:
            side(0, 0, z, 7.81 if ot else w, 6, 3, t)
            for a in span(0, 6.32, 3):
                if ot or cairo or indian:
                    dep = 0.88 if cairo or a == 0 else 0.46
                    box(
                        "oak" if not indian else "sand",
                        a,
                        -3 - dep / 2,
                        z - 0.37,
                        1.94,
                        dep,
                        2.18,
                    )
                    for xx in span(a, 1.63, 3):
                        win(
                            xx,
                            -3 - dep,
                            z,
                            0.36,
                            1.25,
                            "cedar" if not indian else "lime",
                            arc=indian,
                        )
                    if cairo:
                        for xx in span(a, 1.64, 14):
                            box("oak", xx, -3.18 - dep, z, 0.052, 0.055, 1.16)
                    hip(
                        a,
                        -3 - dep / 2,
                        z + 1.78,
                        2.21,
                        dep + 1,
                        0.39,
                        "tile" if ot else "oak" if cairo else "sand",
                    )
                    for j in S:
                        rod(
                            t,
                            (a + j * 0.68, -2.98, z - 1.17),
                            (a + j * 0.68, -3 - dep, z - 0.38),
                            r=0.098,
                        )
                else:
                    win(
                        a,
                        -3,
                        z,
                        0.89,
                        1.54,
                        "sand" if sw else "blue",
                        "green" if sw else "",
                        True,
                    )
            if sw:
                balcony(0, -3, 3.26, 6.35, "cedar", 1)
        for s in S:
            win(s * 2.35, -3, 0.99, 0.76, 1.19, t, arc=True)
        if kind == "maghreb":
            dome(-1.98, 0.83, h, 1.51, "chalk")
            for a in span(0, 7.2, 12):
                box(m, a, -2.89, h + 0.53, 0.29, 0.31, 0.33)
    portal(0, -3, 0, 1.43, 2.31, t, "cedar" if sw else "oak", not mud)
    if sw:
        for a in S:
            box("lime", a * 1.77, -3.36, 0, 1.43, 0.74, 0.51)


def mosque():
    body(0, 1.5, 0, 8.5, 6, 4.86, "lime", "sand")
    dome(0, 1.5, 4.86, 3.04, "lead")
    gallery(0, -3.56, 0, 8.5, 3.36, 5, "lime", "sand", 1.48)
    for a in span(0, 7.83, 3):
        dome(a, -2.48, 3.42, 1.17, "lead")
    portal(0, -1.5, 0, 1.82, 2.8, "sand")
    for a in S:
        win(a * 2.69, -1.5, 1.5, 0.84, 1.58, "sand", arc=True)
    side(0, 1.5, 1.32, 8.5, 6, 4, "sand", 1.54)
    x = -4.81
    y = -1
    cyl("ashlar", x, y, 0, 1.04, 4.17, 8, 0.77)
    cyl("lime", x, y, 4.16, 0.67, 6, 12, 0.49)
    for z in [6.28, 9.15]:
        cyl("sand", x, y, z, 0.64, 0.42, 12, 1.03)
        cyl("ashlar", x, y, z + 0.42, 1.04, 0.52, 12)
    cyl("lead", x, y, 10.14, 0.68, 2.84, 12, 0.04)
    cyl("gold", x, y, 12.9, 0.077, 0.51)


for k, t in zip(
    "bursa maghreb cairo lamu gujarat sahel".split(),
    "奥斯曼·木构凸窗 北非·白灰平顶 开罗·木格挑窗 斯瓦希里海岸·石宅 古吉拉特·挑窗凉亭 萨赫勒·夯土木梁".split(),
):
    model(k, t, east, k)
model("cami", "奥斯曼·穹顶礼拜堂", mosque)


def hut(kind):
    roundhut = kind in ["guinea", "taino"]
    if roundhut:
        cyl("clay" if kind == "guinea" else "bamboo", 0, 0, 0, 2.55, 2.59, 20)
        cyl("mud", 0, 0, 0, 2.63, 0.35, 20)
        cyl("straw", 0, 0, 2.46, 3.42, 2.93 if kind == "guinea" else 3.62, 20, 0.35)
        cyl("straw", 0, 0, 5.25 if kind == "guinea" else 5.94, 0.48, 0.49, 12, 0.13)
        for i in range(12):
            x = 2.95 * sin((i + 0.5) * pi / 6)
            y = 2.95 * cos((i + 0.5) * pi / 6)
            cyl("oak", x, y, 0, 0.089, 2.76, 6)
        box("timber", 0, -2.53, 0, 1.29, 0.18, 2.15)
        box("pane", 0, -2.64, 0, 1.08, 0.12, 1.98)
        return
    stilt = kind in ["malay", "insular"]
    h = 1.58 if stilt else 0.23
    m = "bamboo" if kind in ["bohio", "insular"] else "boards"
    w = 6.44
    d = 4.96
    if stilt:
        for a in span(0, 7.93, 5):
            for b in span(-0.35, 7.04, 4):
                cyl("timber", a, b, 0, 0.121, h, 8)
        for s in S:
            rod("oak", (s * 3.19, -3, 0), (s * 1.64, -3, h), r=0.09)
    box("oak", 0, -0.56, h - 0.23, 7.34, 6.96, 0.24)
    body(0, 0, h, w, d, 2.76, m, "oak", None)
    for a in span(0, 8.05, 5):
        cyl("cedar", a, -3.79, h, 0.092, 2.4, 8)
        if stilt and abs(a) > 1:
            box("oak", a * 0.76, -3.79, h + 0.72, 1.74, 0.1, 0.085)
    portal(0, -2.48, h, 1.01, 2.04, "oak", "timber", False)
    for s in S:
        win(1.95 * s, -2.49, h + 0.78, 0.9, 1.16, "timber", "cedar")
    for i in range(6 if stilt else 1):
        box(
            "cedar",
            0,
            -4.1 - 0.29 * i,
            h - (i + 1) * h / 6 if stilt else 0,
            1.45,
            0.37,
            h / 6 if stilt else 0.18,
        )
    roof = "tile" if kind == "cochin" else "straw"
    if kind in ["malay", "stockade"]:
        gable(0, 0, h + 2.77, w, 5, 3.24, roof, m, "timber", 0.54)
        for a in span(0, 2, 7):
            box("timber", a, -2.58, h + 3.21, 0.117, 0.12, 1.21)
        for s in S:
            rod("oak", (0, -3.04, h + 6.04), (s * 0.48, -3.04, h + 6.64), r=0.085)
    else:
        hip(0, 0, h + 2.76, 8.03, 6.37, 3.18 if kind != "cochin" else 2.16, roof, 3.65)
    hip(0, -3.02, h + 2.19, 7.74, 2.85, 0.88, roof, 6.36)
    if kind == "cochin":
        hip(0, 0, h + 3.84, 5.73, 4.03, 1.84, "tile", 2.47)
    if kind == "stockade":
        for s in S:
            for a in span(2.57 * s, 2.83, 8):
                cyl("oak", a, -4.21, 0, 0.16, 1.4, 7)
                cyl("cedar", a, -4.21, 1.4, 0.16, 0.34, 7, 0.01)


for k, t in zip(
    "guinea malay insular stockade bohio cochin".split(),
    "几内亚湾·圆屋 马六甲·架空木屋 香料群岛·高脚屋 沿岸补给站·木栅仓 加勒比·茅草棚屋 科钦·重檐瓦屋".split(),
):
    model(k, t, hut, k)


def market(k):
    french = k == "loire"
    low = k == "alfama"
    dutch = k == "weigh"
    eng = k == "inn"
    wall = (
        "sand"
        if french
        else "chalk"
        if low
        else "brick"
        if dutch
        else "ochre"
        if eng
        else "ashlar"
    )
    trim = "timber" if eng else "ashlar" if low else "lime"
    roof = "slate" if french or dutch else "tile" if eng else "terra" if low else "red"
    w = 8.4
    h = 3.2 if low else 5.36
    body(0, 0, 0, w, 5.32, h, wall, trim)
    hip(0, 0, h, 9, 6.12, 1.61 if low else 3.13, roof, 6.52)
    if not low:
        side(0, 0, 3.15, w, 5.32, 3, trim)
        for x in span(0, 8, 5):
            win(x, -2.67, 3.16, 0.87, 1.48, trim, arc=dutch)
        for i, x in enumerate(span(0, 7.91, 3)):
            if eng and i != 1:
                continue
            box(wall, x, -2, h + 0.06, 1.38, 1.81, 1.38)
            gable(x, -2, h + 1.44, 1.39, 1.84, 1, roof, wall, trim, 0.085)
            win(x, -2.92, h + 0.21, 0.71, 1, trim, arc=french)
        box(trim, 0, 0, 2.65, w + 0.34, 5.66, 0.17)
        chimney(-2.86, 0.75, h + 1.22, 2.65, wall)
    portal(0, -2.68, 0, 1.57, 2.3, trim, "cedar")
    for a in S:
        win(
            a * 2.67,
            -2.69,
            0.86,
            1.18,
            1.22,
            trim,
            "green" if not eng else "cedar",
            True,
        )
    if french:
        turret(-4.28, -1.96, 1.11, 6.31, "ashlar", True, 8)
    elif low:
        chimney(2.61, 1.32, 3.71, 2.18, "chalk")
        side(0, 0, 1, w, 5.32, 2)
        shop(-2.67, -2.88, 2.55, 2.66, "ochre")
    elif eng:
        for x in span(0, 9.44, 6):
            box("timber", x, -2.74, 0.05, 0.15, 0.22, 5.31)
        for x in span(0, 7.12, 10):
            box("timber", x, -3.34, 2.78, 0.076, 0.11, 0.81)
        balcony(0, -2.74, 2.91, 7.61, "timber", 0.79)
        shop(-2.54, -2.9, 2.44, 2.62, "flag")
    else:
        gallery(0, -3.84, 0, 8.36, 2.83, 3, wall, trim, 1.34)
        balcony(0, -2.73, 2.89, 8.28, "iron", 1.52)
        if dutch:
            body(0, 0, h + 2.6, 1.29, 1.29, 1.71, "brick", trim, None)
            hip(0, 0, h + 4.32, 1.93, 1.93, 1.62, "copper", 0.1)
            banner(0, 0, h + 5.88)
        else:
            box("ochre", 0, -2.69, 4.98, 8.4, 0.16, 0.19)
            for s in S:
                chimney(s * 2.73, 0.16, 7.67, 1.59, "sand")


for k, t in zip(
    "inn weigh loire alfama catalan".split(),
    "英格兰·木廊旅店 低地·市集秤房 卢瓦尔河·梯塔宅 里斯本·单层街铺 加泰罗尼亚·石拱行会".split(),
):
    model(k, t, market, k)


def rest(k):
    if k == "fort":
        body(0, 0, 0, 12.2, 7.22, 3.84, "sand", "ashlar")
        merlon(0, 0, 3.84, 12.2, 7.26, "ashlar", 12)
        body(0, 1.38, 3.86, 7.66, 3.58, 2.21, "lime", "sand")
        hip(0, 1.38, 6.1, 8.25, 4.12, 1.16, "tile")
        for x in span(0, 7.16, 5):
            win(x, -0.41, 4.46, 0.54, 1.01, "sand", arc=True)
        for s in S:
            for j in S:
                cyl("rock", s * 5.72, j * 3.35, 0, 2.1, 4.48, 8, 1.47)
                cyl("ashlar", s * 5.72, j * 3.35, 4.46, 1.54, 0.44, 8)
                cyl("sand", s * 5.72, j * 3.35, 4.87, 0.81, 1.61, 8)
                cyl("tile", s * 5.72, j * 3.35, 6.48, 1.06, 1, 8, 0.06)
        portal(0, -3.64, 0, 2.18, 3.02, "lime")
        banner(0, 1.38, 7.34)
    elif k == "masjid":
        body(0, 0, 0, 8, 6, 4.3, "lime", "sand")
        hip(0, 0, 4.3, 8.36, 6.52, 1.47, "green")
        gallery(0, -4, 0, 8, 3.44, 5, "sand", "lime", 1.52)
        portal(0, -3, 0, 1.79, 2.81, "blue")
        side(0, 0, 1.26, 8, 6, 4)
        body(-4.17, -2.26, 0, 2.47, 2.87, 8.46, "sand", "lime")
        for z in [4.15, 6.52]:
            for x in [-4.67, -3.67]:
                win(x, -3.71, z, 0.51, 1.26, "chalk", arc=True, cross=False)
        box("blue", -4.17, -2.26, 7.97, 2.6, 2.94, 0.29)
        body(-4.17, -2.26, 8.46, 1.37, 1.49, 1.31, "lime", "sand")
        hip(-4.17, -2.26, 9.77, 1.81, 1.84, 1.18, "green", 0.13)
        cyl("gold", -4.17, -2.26, 10.92, 0.093, 0.71)
    elif k == "wind":
        body(0, 0, 0, 6.64, 6.26, 4.23, "sand", "chalk")
        for s in S:
            box("lime", s * 3.23, 0, 4.22, 0.24, 6.31, 0.54)
        for s in S:
            box("lime", 0, s * 3.03, 4.22, 6.6, 0.24, 0.54)
        portal(0, -3.14, 0, 1.36, 2.39, "chalk")
        for a in S:
            win(a * 2.16, -3.14, 1.58, 0.79, 1.43, "chalk", arc=True)
        side(0, 0, 1.33, 6.64, 6.26, 3)
        body(1.68, 1.26, 4.21, 2.24, 2.4, 3.95, "lime", "sand")
        for s in S:
            for x in span(1.68, 1.91, 4):
                box("timber", x, 1.26 + 1.21 * s, 6.1, 0.29, 0.06, 1.58)
            for y in span(1.26, 2, 4):
                box("timber", 1.68 + 1.13 * s, y, 6.1, 0.06, 0.29, 1.58)
        shop(0, -3.23, 2.99, 3.82, "red")
    elif k == "long":
        body(0, 0, 0, 8.5, 4.46, 2.16, "boards", "oak")
        hip(0, 0, 2.16, 9.64, 6, 3.34, "straw", 5.79)
        for a in span(0, 9.56, 7):
            cyl("timber", a, -2.65, 0, 0.112, 2.56, 8)
        portal(0, -2.27, 0, 1.01, 1.86, "oak", "timber", False)
        for x in [-2.52, 2.52]:
            box("timber", x, -2.26, 1.04, 1.13, 0.18, 0.53)


for k, t in zip(
    "fort masjid wind long".split(),
    "大西洋·石砌海堡 马格里布·方塔礼拜堂 波斯湾·风塔宅 岛屿·长屋".split(),
):
    model(k, t, rest, k)


def low_house(k):
    # 屋脊退向街边，让出北侧设施的视线。无门户采用货窗。
    northern = k in ["store", "croft"]
    flat = k in ["courtyard", "coral", "adobe", "sun"]
    wall, roof, t = dict(
        store=("brick", "rouge", "oak"),
        croft=("lime", "tile", "timber"),
        shed=("sand", "tile", "lime"),
        courtyard=("lime", "tile", "sand"),
        coral=("chalk", "straw", "sand"),
        adobe=("clay", "straw", "mud"),
        sun=("lime", "tile", "sand"),
        malabar=("boards", "tile", "oak"),
        caney=("bamboo", "straw", "oak"),
        factory=("ashlar", "tile", "sand"),
        mudwall=("mud", "straw", "cedar"),
    )[k]
    w = 5.65
    body(0, 0, 0, w, 5, 2.68, wall, t, "rock" if k != "caney" else "oak")
    if flat:
        for j in S:
            box(wall, j * 2.69, 0, 2.68, 0.26, 5, 0.44)
            box(wall, 0, j * 2.38, 2.68, w, 0.26, 0.44)
        if k in ["coral", "adobe"]:
            for x in span(0, 5.46, 10):
                rod("oak", (x, -2.45, 2.35), (x, -2.89, 2.35), r=0.068)
    elif northern:
        gable(0, 0, 2.69, w, 5, 1.65, roof, wall, t, 0.15)
        win(0, -2.5, 2.79, 0.59, 0.71, t, cross=False)
        if k == "croft":
            for x in span(0, 5.54, 5):
                box(t, x, -2.55, 0, 0.13, 0.15, 2.68)
            for a in S:
                rod(t, (a * 2.5, -2.55, 2.69), (0, -2.55, 4.29), r=0.085)
    else:
        hip(0, 0, 2.68, 6.26, 5.77, 1.28 if roof == "tile" else 2.38, roof, 2.41)
    if k in ["caney", "mudwall"]:
        box("timber", 0, -2.53, 0, 1.4, 0.2, 2.19)
        box("pane", 0, -2.68, 0, 1.18, 0.21, 2.07)
    else:
        portal(0, -2.5, 0, 1.42, 2.21, t, "cedar", not northern)
    for a in S:
        win(
            a * 1.86,
            -2.51,
            0.97,
            0.78,
            1.06,
            t,
            cross=k not in ["adobe", "caney", "mudwall"],
        )
    side(0, 0, 0.97, w, 5, 2, t, 0.92)
    if k in ["sun", "malabar", "factory"]:
        for a in span(0, 6.67, 4):
            box("oak", a, -3.42, 0, 0.14, 0.14, 2.46)
        hip(0, -2.94, 2.37, 6.02, 1.91, 0.54, roof, 4.86)


def minaret():
    low_house("adobe")
    for a in [-2.37, -1.39, 1.39, 2.37]:
        box("clay", a, -2.57, 0, 0.34, 0.49, 3.72)
        cyl("clay", a, -2.57, 3.63, 0.24, 0.56, 4, 0.06)
    for i in range(5):
        r = 1.18 - 0.144 * i
        box("clay", 0, 0.03, 2.66 + i * 0.85, 2 * r, 2 * r, 0.87)
        for x in span(0, 2 * r, 4):
            rod(
                "timber",
                (x, -r + 0.12, 3.17 + i * 0.85),
                (x, -r - 0.32, 3.17 + i * 0.85),
                r=0.056,
            )
    cyl("sand", 0, 0.03, 6.9, 0.18, 0.67, 6, 0.04)


model("sahel_hall", "萨赫勒·土筑礼拜堂", minaret)
model("taino", "加勒比·圆锥草顶屋", hut, "taino")
for k, t in zip(
    "store croft shed courtyard coral adobe sun malabar caney factory mudwall".split(),
    "北海砖栈 北海木构小屋 瓦顶小铺 内院小屋 珊瑚石宅 土坯平房 遮阳棚屋 马拉巴尔商铺 加勒比长屋 石砌商站 林地土屋".split(),
):
    model(k, t, low_house, k)


def make(k):
    p = "source/" + k + ".sculta"
    out = "work/" + k + ".glb"
    if (
        os.path.isfile(out)
        and Path(out + ".src").is_file()
        and Path(out + ".src").read_bytes() == Path(p).read_bytes()
    ):
        return
    with open("work/" + k + ".log", "w") as f:
        r = subprocess.run(
            ["sculta", "eval", "--scene", "--out", out, p], stdout=f, stderr=f
        )
    if r.returncode:
        raise RuntimeError(k)
    else:
        Path(out + ".src").write_bytes(Path(p).read_bytes())
        print("OK", k, flush=True)


Path("source/palette.json").write_text(json.dumps(pal))
Path("source/catalog.json").write_text(json.dumps(jobs, ensure_ascii=False, indent=1))
with ThreadPoolExecutor(4) as pool:
    list(pool.map(make, jobs))
