# ruff: noqa: E741, E731
"""奥托（otto）：长外套盖到小腿，高筒靴。

侧面：下摆随步子摆动（前襟顶出、后摆甩后），触地帧下摆后缘向后上方逐级收起、前襟下角略抬；近腿压暗。
正面、背面：两臂按对侧随步上提/下落并内外错位（补出袖口和手）；背面抬腿一侧的肩连手臂下沉 1；
下摆从腰带往下逐行渐变错位、最下错 2 列；抬腿一侧下摆上提露出靴筒。头部（发、脸、颈）逐像素不动。
正背面 idle 补上摆臂中立位的袖口和手，停步不闪。
"""

from __future__ import annotations

import numpy as np

from ._lib import DARK, DIRS, OUT, RUN, WALK, darken, fb_frame, paint, rot

SLUG = "otto"
PAL = {
    "#": OUT,
    "a": (32, 42, 63),
    "b": (24, 32, 51),
    "c": (16, 25, 42),
    "e": (20, 31, 49),
    "f": (16, 25, 42),
    "h": (56, 53, 58),
    "m": (42, 37, 37),
    "n": (33, 32, 35),
    "d": (21, 18, 27),
    "i": (23, 25, 30),
    "j": (17, 11, 14),
}
# ---------- 侧面腿部印章（朝左；第 0 列＝X0；高筒靴，全用靴色）；(起始行, 字符图) ----------
ST = {}
ST["fwd"] = (
    50,
    [  # 触地前腿：脚跟着地、脚尖微翘
        "         #hmnd#",
        "        #hmnd#",
        "       #hmnd#",
        "      #hmnd#",
        "     #hmnd#",
        "  ##hmmnd#",
        " #hhmmnd#",
        "  ######",
    ],
)
ST["back"] = (
    50,
    [  # 触地后腿：踮脚蹬地
        "                #hmnd#",
        "                 #hmnd#",
        "                  #hmnd#",
        "                   #mmnd#",
        "                   #mmnd#",
        "                  #hmmnd#",
        "                 #hmmnd#",
        "                  #####",
    ],
)
ST["trail"] = (
    51,
    [  # 后抬：屈膝，靴子抬在身后
        "                #hmn#",
        "                 #hmnd##",
        "                  #hmmnd#",
        "                   #mmnd#",
        "                    #mnd#",
        "                     ###",
    ],
)
ST["swing"] = (
    51,
    [  # 前摆：离地 1 像素
        "          #hmnd#",
        "         #hmnd#",
        "        #hmnd#",
        "      ##hmnd#",
        "     #hmmnd#",
        "      ######",
    ],
)
ST["knee"] = (
    50,
    [  # 跑步腾空的前腿：提膝，离地 2 像素
        "       #hmnd#",
        "      #hmnd#",
        "      #hmnd#",
        "     #hmnd#",
        "    #hmmnd#",
        "    #######",
    ],
)
ST["kick"] = (
    50,
    [  # 跑步触地时的后腿：靴子甩在身后
        "                 #hmn#",
        "                  #hm###",
        "                   ##hmnd#",
        "                     #mmnd#",
        "                     #mnd#",
        "                      ###",
    ],
)


def rnd(v):
    return int(np.sign(v) * np.floor(abs(v) + 0.5))


def shear(img, x0, x1, y0, y1, A, anchor):
    # 下摆按行水平错位：第 y0 行几乎不动，第 y1 行错 A 列（负＝朝左）。anchor='l'：接缝在 x0（后摆），'r'：接缝在 x1（前襟）。
    # 离开接缝时空出的缝用接缝处那一列补；靠向接缝时挤掉接缝旁的列。
    o = img.copy()
    for y in range(y0, y1 + 1):
        d = rnd(A * (y - y0 + 1) / (y1 - y0 + 1))
        if d == 0:
            continue
        seg = img[y, x0 : x1 + 1].copy()
        new = np.zeros_like(seg)
        n = abs(d)
        if d > 0:
            if anchor == "l":
                new[n:] = seg[:-n]
                new[:n] = seg[0]
            else:
                new[n:] = seg[:-n]
        else:
            if anchor == "r":
                new[:-n] = seg[n:]
                new[-n:] = seg[-1]
            else:
                new[:-n] = seg[n:]
        o[y, x0 : x1 + 1] = new
    return o


def squash(img, x0, x1, r, y1):
    # 下摆上提 1 行：在 x0..x1 列里抽掉第 r 行，下面各行上移，第 y1 行腾空
    o = img.copy()
    o[r:y1, x0 : x1 + 1] = img[r + 1 : y1 + 1, x0 : x1 + 1]
    o[y1, x0 : x1 + 1] = 0
    return o


def seal(f, y0=44):
    # 补轮廓：第 y0 行以下，凡是贴着透明的非轮廓像素一律改成轮廓色（下摆与腿错开后露出的断口）
    a = f[..., 3] > 0
    t = ~a
    nb = np.zeros_like(a)
    nb[1:] |= t[:-1]
    nb[:-1] |= t[1:]
    nb[:, 1:] |= t[:, :-1]
    nb[:, :-1] |= t[:, 1:]
    m = a & nb & ~(f[..., :3] == OUT).all(-1)
    m[:y0] = False
    o = f.copy()
    o[m] = (*OUT, 255)
    return o


def despur(u, ref, y0=44, y1=52):
    # 去毛刺：下摆错位后冒出来的单格轮廓尖（三面透明、只连着一格轮廓），待机帧同一位置本来就有的不动
    o = u.copy()
    a = u[..., 3] > 0
    p = np.pad(a, 1)
    n4 = p[:-2, 1:-1].astype(int) + p[2:, 1:-1] + p[1:-1, :-2] + p[1:-1, 2:]
    m = a & (n4 == 1) & (u[..., :3] == OUT).all(-1) & ~(ref[..., 3] > 0)
    m[:y0] = False
    m[y1 + 1 :] = False
    o[m] = 0
    return o


def over(cv, u):
    m = u[..., 3] > 0
    cv[m] = u[m]
    return cv


def hemline(cv, u, y0=50):
    # 下摆底边：外套最下一行内容的正下方若既没有外套也没有腿，就在那里补一格轮廓（腿迈开后裆下不漏底，也不吃掉下摆的颜色）
    a = u[..., 3] > 0
    c = a & ~(u[..., :3] == OUT).all(-1)
    free = ~a & ~(cv[..., 3] > 0)
    m = np.zeros_like(a)
    m[1:] = c[:-1] & free[1:]
    m[:y0] = False
    cv[m] = (*OUT, 255)
    return cv


# ---------- 侧面 ----------
def oside(I, c, frames, poses, lean=0):
    # poses 每帧 (F 前襟错位, B 后摆错位, lift 下摆是否上提 1 行)
    body = I.copy()
    body[53:] = 0
    stand = np.zeros_like(I)
    stand[53:] = I[53:]
    for y in (50, 51, 52):
        stand[y] = stand[53]  # 站立腿往上延伸到外套里面，下摆掀开时不漏底
    standd = darken(stand, I, 0.72)
    out = []
    for (far, near, bob), (F, B, lift) in zip(frames, poses):
        cv = np.zeros_like(I)
        for name, dark in ((far, True), (near, False)):
            if name == "stand":
                over(cv, standd if dark else stand)
                continue
            y0, rows = c["ST"][name]
            if name in ("fwd", "back") and bob == 0:
                y0 -= 1  # 跑步腾空：整条腿上提 1
            if dark:
                rows = [r.translate(DARK) for r in rows]
            cv = paint(cv, rows, y0, c["X0"], c["PAL"])
        u = body
        if lift:
            u = squash(u, 0, 65, c["lrow"], 52)
        fx, fy0, fy1 = c["flap"]
        tx, ty0, ty1 = c["tail"]
        u = shear(u, 0, fx, fy0, fy1, F, "r")
        u = shear(u, tx, 65, ty0, ty1, B, "l")
        u = despur(u, body)
        if lift:  # v3 触地帧：下摆底边不再是一条直线——后缘向后上方逐级收起（被后腿带起），前襟下角略抬
            for x0, x1, h in c["cut"]:
                u[c["hem"] + 1 - h : 53, x0 : x1 + 1] = 0
        u = np.roll(u, bob, axis=0)
        if bob:
            u[:bob] = 0
        if lean:
            u = np.roll(u, lean, axis=1)
        out.append(seal(over(hemline(cv, u), u)))
    return out


SIDE = dict(
    hem=52,
    cut=[(0, 24, 2), (25, 26, 1), (32, 33, 1), (34, 35, 2), (36, 37, 3), (38, 65, 4)],
    seam=53,
    X0=18,
    ST=ST,
    PAL=PAL,
    flap=(29, 46, 52),
    tail=(34, 44, 52),
    lrow=47,
    chk=44,
    lean_run=-1,
)
SIDE_R = dict(
    SIDE,
    hem=51,
    cut=[(0, 25, 1), (33, 35, 1), (36, 65, 2)],
    X0=20,
    chk=46,
    flap=(31, 46, 52),
    tail=(34, 50, 52),
    lrow=51,
)  # 右向待机帧手垂在后摆上方，后摆只动手以下 3 行
SW = [
    (-2, 2, 1),
    (-1, 1, 0),
    (0, 0, 0),
] * 2  # 走：触地时下摆最开（前襟顶出、后摆甩后、相对身体上提 1），随后收回
SR = [(-2, 2, 1), (-1, 1, 0), (-2, 3, 0)] * 2  # 跑：腾空帧甩得最开


# ---------- 正面、背面（v3：摆臂、肩线微倾、下摆整片甩动、靴子抬高） ----------
def skirt(J, c, A):
    # 下摆整行水平错位：腰带行 y0 不动，越靠下错得越多，最下一行 y1 错 A 列；rows2 是腿顶行里不属于腿的边角，跟着最下一行走
    if not A:
        return J
    y0, y1 = c["skirt"]
    o = J.copy()
    for y in range(y0 + 1, y1 + 1):
        d = rnd(A * (y - y0) / (y1 - y0))
        if d:
            o[y] = np.roll(J[y], d, axis=0)
    for x0, x1, y, anchor in c.get("skirt2", []):
        o = shear(o, x0, x1, y, y, A, anchor)
    return o


def hemup(J, I, c, key, n, s):
    # 抬腿一侧下摆上提 n 行：该侧下摆最下 n 行清掉，腿所在的列露出靴筒（复制待机帧靴筒那一行）；下摆新的底边由 seal3 描轮廓
    x0, x1, y1, (fx0, fx1, fy) = c[key]
    o = J.copy()
    o[y1 - n + 1 : y1 + 1, max(0, x0 + s) : x1 + s + 1] = 0
    for y in range(y1 - n + 1, y1 + 1):
        o[y, fx0 : fx1 + 1] = I[fy, fx0 : fx1 + 1]
    return o


def arm(J, a, dy, dx, tilt):
    # 一只手臂：tilt＝肩连同整条手臂下沉 1；dy＝前臂连手上提(负)/下落(正)；dx＝前臂连手横错（正＝朝右）
    # a: xs 手臂列范围(含外侧轮廓)，ysh 肩顶起找行，yel 肘行（在这里抽行/补行），yb 手臂最下一行（含底部轮廓），yf 前臂起始行，side 'l'/'r'
    x0, x1 = a["xs"]
    yel, yb = a["yel"], a["yb"]
    o = J.copy()
    if tilt:
        tx0, tx1 = a.get("txs", a["xs"])
        for x in range(tx0, tx1 + 1):
            ys = np.where(J[a["ysh"] :, x, 3] > 0)[0]
            if not len(ys):
                continue
            t = a["ysh"] + int(ys[0])
            if t > yb:
                continue
            o[t + 1 : yb + 2, x] = J[t : yb + 1, x]
            o[t, x] = 0
        yb += 1
        yel += 1
    P = o.copy()
    if dy > 0:
        o[yel + dy : yb + dy + 1, x0 : x1 + 1] = P[yel : yb + 1, x0 : x1 + 1]
        for k in range(dy):
            o[yel + k, x0 : x1 + 1] = P[yel, x0 : x1 + 1]
    elif dy < 0:
        n = -dy
        o[yel : yb - n + 1, x0 : x1 + 1] = P[yel + n : yb + 1, x0 : x1 + 1]
        for k in range(n):
            o[yb - k, x0 : x1 + 1] = P[yb + 1, x0 : x1 + 1]
        # 手臂上提后腾出的几行：夹在里面的轮廓（四邻都不透明）换成身体一侧的衣色，免得手下面糊成一块棕色
        xs = range(x1, x0 - 1, -1) if a["side"] == "l" else range(x0, x1 + 1)
        for y in range(yb - n, yb + 1):
            for x in xs:
                if (
                    tuple(o[y, x, :3]) == OUT
                    and o[y, x, 3]
                    and o[y - 1, x, 3]
                    and o[y + 1, x, 3]
                    and o[y, x - 1, 3]
                    and o[y, x + 1, 3]
                ):
                    xi = x + 1 if a["side"] == "l" else x - 1
                    if tuple(o[y, xi, :3]) != OUT:
                        o[y, x] = o[y, xi]
    yb2 = yb + dy
    if dx:
        P = o.copy()
        yf = a["yf"] + (1 if tilt else 0) + dy
        seg = P[yf : yb2 + 1, x0 : x1 + 1].copy()
        o[yf : yb2 + 1, x0 : x1 + 1] = 0
        if (dx > 0) == (a["side"] == "r"):  # 朝外：内侧空出的一列用身体那一列补
            if a["side"] == "r":
                o[yf : yb2 + 1, x0] = P[yf : yb2 + 1, x0 - 1]
            else:
                o[yf : yb2 + 1, x1] = P[yf : yb2 + 1, x1 + 1]
        ys, xs = np.where(seg[..., 3] > 0)
        o[yf + ys, x0 + xs + dx] = seg[ys, xs]
    if "hand" in a:
        hy, hx, rows, pal = a["hand"]
        o = paint(o, rows, hy + dy + (1 if tilt else 0), hx + dx, pal)
    return o


def seal3(f, ref, c, bob):
    # 补轮廓：手臂、下摆动过以后贴着透明的非轮廓像素改成轮廓色；头部区域（headmask）不碰
    a = f[..., 3] > 0
    t = ~a
    nb = np.zeros_like(a)
    nb[1:] |= t[:-1]
    nb[:-1] |= t[1:]
    nb[:, 1:] |= t[:, :-1]
    nb[:, :-1] |= t[:, 1:]
    m = a & nb & ~(f[..., :3] == OUT).all(-1)
    m &= ~np.roll(c["head"], bob, axis=0)
    o = f.copy()
    o[m] = (*OUT, 255)
    return o


def ofb3(I, c, frames, poses):
    # poses 每帧 (sway 下摆横摆, hl/hr 左/右侧下摆上提行数, (dyL,dxL,tiltL), (dyR,dxR,tiltR))
    out = []
    for (lL, lR, bob), (sway, hl, hr, pL, pR) in zip(frames, poses):
        J = skirt(I.copy(), c, sway)
        if hl and "hemL" in c:
            J = hemup(J, I, c, "hemL", hl, sway)
        if hr and "hemR" in c:
            J = hemup(J, I, c, "hemR", hr, sway)
        J = arm(J, c["armL"], *pL)
        J = arm(J, c["armR"], *pR)
        if "post" in c:
            J = c["post"](J, I, sway, hl, hr, pL, pR)
        f = fb_frame(J, c, lL, lR, bob)
        if "sole" in c:
            for lift, key in ((lL, "L"), (lR, "R")):
                if lift >= c["sole"]["min"]:
                    f = c["sole"]["fn"](f, key, lift, bob)
        out.append(seal3(f, I, c, bob))
    return out


def headmask(rows, extra=()):
    m = np.zeros((66, 66), bool)
    m[:rows] = True
    for y0, y1, x0, x1 in extra:
        m[y0 : y1 + 1, x0 : x1 + 1] = True
    return m


HP = {
    "c": (149, 130, 117),
    "t": (123, 82, 62),
    "F": (201, 130, 85),
    "w": (197, 190, 192),
    "s": (233, 173, 130),
    "#": OUT,
}
DOWN = dict(
    top=50,
    L=[(50, 50, 28, 31), (51, 51, 27, 31), (52, 52, 27, 31), (53, 57, 25, 31)],
    R=[(50, 57, 33, 39)],
    drop=[0, 1, 2, 3, 4],
    seqL=[50, 51, 52, 52, 53, 53, 54, 55],  # 正面待机左脚只到第 55 行，重复 2 行落地
    skirt=(45, 49),
    skirt2=[
        (0, 27, 50, "r"),
        (0, 26, 51, "r"),
        (0, 26, 52, "r"),
        (40, 65, 50, "l"),
        (40, 65, 51, "l"),
    ],
    armL=dict(
        xs=(20, 24),
        txs=(21, 24),
        ysh=27,
        yel=36,
        yb=43,
        yf=38,
        side="l",
        hand=(41, 22, ["cw", "Fs"], HP),
    ),
    armR=dict(xs=(40, 45), txs=(41, 45), ysh=28, yel=37, yb=46, yf=40, side="r"),
    head=headmask(27, [(27, 33, 26, 38)]),
    chk=27,
)
UP = dict(
    top=52,
    L=[(52, 57, 26, 31)],
    R=[(52, 57, 34, 40)],
    drop=[0, 1, 2, 3, 4],
    skirt=(44, 51),
    hemL=(0, 32, 51, (26, 31, 53)),
    hemR=(33, 65, 51, (35, 39, 53)),
    armL=dict(
        xs=(20, 25),
        txs=(20, 26),
        ysh=28,
        yel=36,
        yb=44,
        yf=39,
        side="l",
        hand=(41, 22, ["wwc", "sF", "FF"], HP),
    ),
    armR=dict(
        xs=(39, 45),
        txs=(40, 45),
        ysh=28,
        yel=36,
        yb=44,
        yf=39,
        side="r",
        hand=(41, 41, ["cww", " Fs", " FF"], HP),
    ),
    head=headmask(28),
    chk=28,
)
Z = (0, 0, 0)


def mk(legs, sway, hem, up, dn, tilt=1):
    # 由半个周期（右腿抬起的三帧）镜像出整圈：legs 抬腿量，sway 下摆横摆（负＝朝左，摆向支撑腿），hem 抬腿侧下摆上提，
    # up 对侧手臂 (dy,dx朝内为正)，dn 抬腿侧手臂 (dy,dx朝外为正)
    F = []
    P = []
    for k in range(3):
        b = 1 if k == 0 else 0
        F.append((0, legs[k], b))
        (uy, ux), (dy_, dx_) = up[k], dn[k]
        P.append(
            (
                sway[k],
                0,
                hem[k],
                (uy, ux, 0),
                (dy_, dx_, tilt if (dy_ or tilt == 2) else 0),
            )
        )
    for k in range(3):
        b = 1 if k == 0 else 0
        F.append((legs[k], 0, b))
        (uy, ux), (dy_, dx_) = up[k], dn[k]
        P.append(
            (
                -sway[k],
                hem[k],
                0,
                (dy_, -dx_, tilt if (dy_ or tilt == 2) else 0),
                (uy, -ux, 0),
            )
        )
    return F, P


# 背面：抬腿侧的肩和手臂下沉、手落下并朝外；对侧手臂上提并朝内
UW = mk(
    [1, 4, 2],
    [-1, -2, 0],
    [0, 1, 0],
    [(-1, 0), (-2, 1), (0, 0)],
    [(0, 0), (1, 1), (0, 0)],
)
UR = mk(
    [2, 4, 3],
    [-1, -2, -1],
    [1, 2, 1],
    [(-1, 0), (-2, 1), (-1, 0)],
    [(1, 0), (1, 1), (1, 0)],
)
# 正面（v4）：与背面同向——抬腿对侧的手上提并朝内，抬腿一侧的手下落并朝外；不做肩倾
DW = mk(
    [1, 4, 2],
    [-1, -2, 0],
    [0, 1, 0],
    [(-1, 0), (-2, 1), (0, 0)],
    [(1, 0), (2, 1), (0, 0)],
    tilt=0,
)
DR = mk(
    [2, 4, 3],
    [-1, -2, -1],
    [1, 2, 1],
    [(-1, 0), (-2, 1), (-1, 0)],
    [(1, 0), (2, 1), (1, 0)],
    tilt=0,
)
CFG = {"left": SIDE, "right": SIDE_R, "down": DOWN, "up": UP}


def build(idle):
    L, R, D, U = [idle[d] for d in DIRS]
    S = {}
    Rf = R[:, ::-1]
    S["walk/left"] = oside(L, SIDE, WALK, SW)
    S["run/left"] = oside(L, SIDE, RUN, SR, lean=-1)
    S["walk/right"] = [f[:, ::-1] for f in oside(Rf, SIDE_R, WALK, SW)]
    S["run/right"] = [f[:, ::-1] for f in oside(Rf, SIDE_R, RUN, SR, lean=-1)]
    S["walk/down"] = ofb3(D, DOWN, *DW)
    S["run/down"] = ofb3(D, DOWN, *DR)
    S["walk/up"] = ofb3(U, UP, *UW)
    S["run/up"] = ofb3(U, UP, *UR)
    for k in list(S):
        S[k] = rot(S[k], k.split("/")[0])
    for d, I in zip(DIRS, (L, R, D, U)):
        S["idle/" + d] = [I]
    for d, I in (("down", D), ("up", U)):
        S["idle/" + d] = [newidle(I, CFG[d])]  # v4：正背面 idle 补袖口和手
    return S


def newidle(I, c):
    # 摆臂中立位（不提不落不错位）的手臂＝原待机帧＋袖口和手的印章
    return arm(arm(I, c["armL"], 0, 0, 0), c["armR"], 0, 0, 0)
