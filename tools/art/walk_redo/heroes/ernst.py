# ruff: noqa: E741, E731
"""恩斯特（ernst）：驼色长外套，只露紫色裤脚和棕靴。

侧面：下摆前后摆，近侧手臂前后摆（越靠手错得越多）；走路并腿过渡帧用靴尖少伸 1 像素的 swingw。
正面、背面：腿从待机腿里抽行（腿顶向上多垫 2 行），两只手臂交替伸缩，下摆逐行渐变摆 2 像素，
抬腿一侧下缘上提 1。下摆、裤脚、手挪开后露在透明底上的像素补轮廓，挪出来的 1 像素轮廓尖去掉。
"""

from __future__ import annotations

import numpy as np

from ._lib import DIRS, OUT, RUN, WALK, rot, side

SLUG = "ernst"
PAL = {
    "#": OUT,
    "a": (103, 61, 56),
    "b": (78, 39, 65),
    "c": (54, 48, 52),
    "e": (54, 48, 52),
    "f": (54, 48, 52),
    "h": (121, 72, 34),
    "m": (105, 59, 26),
    "n": (82, 52, 29),
    "d": (74, 42, 26),
    "i": (74, 42, 26),
    "j": (62, 35, 24),
}
T = "             #abbc#"
ST = {}
ST["stand"] = (
    -4,
    [
        T,
        T,
        T,
        T,
        T,
        T,
        "             #mmnd#",
        "            #hmmnd#",
        "            #hmmnd#",
        "            #mmnn##",
        "             ####",
    ],
)
ST["fwd"] = (
    -4,
    [
        "             #abbc#",
        "            #abbc#",
        "           #abbc#",
        "          #abbc#",
        "         #abbc#",
        "         #abbc#",
        "         #mmnd#",
        "        #hmmnd#",
        "      ##hmmnd#",
        "     #hhmmnd##",
        "      ######",
    ],
)
ST["back"] = (
    -4,
    [
        "              #abbc#",
        "              #abbc#",
        "              #abbc#",
        "               #abbc#",
        "                #abbc#",
        "                 #abbc#",
        "                 #mnnd#",
        "                 #mnnd#",
        "                #hmnd#",
        "                #mmn#",
        "                 ###",
    ],
)
ST["trail"] = (
    -4,
    [
        "              #abbc#",
        "              #abbc#",
        "              #abbc#",
        "               #abbc#",
        "                #abbc##",
        "                 #bcmnd#",
        "                  ##mnd#",
        "                    ###",
    ],
)
ST["swing"] = (
    -4,
    [
        "             #abbc#",
        "            #abbc#",
        "            #abbc#",
        "           #abbc#",
        "           #abbc#",
        "           #mmnd#",
        "          #hmmnd#",
        "         #hhmmnd#",
        "          ######",
    ],
)
# 走路并腿过渡帧（成品第 0、3 帧）专用：靴尖少伸 1 像素，免得第 54 行在腿前多出 1 个像素的小尖
ST["swingw"] = (-4, ST["swing"][1][:7] + ["          #hmmnd#", "          ######"])
WALK_E = [
    (f.replace("swing", "swingw"), n.replace("swing", "swingw"), b) for f, n, b in WALK
]
ST["knee"] = (
    -4,
    [
        "            #abbc#",
        "           #abbc#",
        "          #abbc#",
        "         #abbc#",
        "         #abbc#",
        "        #hmmnd#",
        "       #hhmmnd#",
        "        ######",
    ],
)
ST["kick"] = (
    -4,
    [
        "              #abbc#",
        "              #abbc#",
        "              #abbc#",
        "               #abbc###",
        "                #bbcmnd#",
        "                 ###mnd#",
        "                    ###",
    ],
)


def legmask(I):  # 朝左：第 51、52 行左边是外套前襟的下角，留给上半身
    m = np.zeros((66, 66), bool)
    m[51:, 31:] = True
    m[53:, :] = True
    return m


def legmask_r(I):  # 右向翻成朝左后：前襟下角到第 51 行
    m = np.zeros((66, 66), bool)
    m[51:, 33:] = True
    m[52:, :] = True
    return m


SIDE = dict(
    seam=51,
    chk=47,
    clip_top=50,
    X0=18,
    lx=(0, 65),
    legmask=legmask,
    ST=ST,
    PAL=PAL,
    armbox=None,
    lean_run=-1,
)
SIDE_R = dict(SIDE, legmask=legmask_r)


# ---------- 下摆摆动（第二版起）、手臂摆动（第三版） ----------
def hshift(img, rows, dx, x0=0, x1=65):
    # 指定行、列窗内的像素水平挪 dx（±1）；窗口边上空出来的一格用窗外相邻像素补
    o = img.copy()
    if dx == 0:
        return o
    for y in rows:
        if dx > 0:
            o[y, x0 + 1 : x1 + 1] = img[y, x0:x1]
            o[y, x0] = img[y, x0 - 1] if x0 > 0 else 0
        else:
            o[y, x0:x1] = img[y, x0 + 1 : x1 + 1]
            o[y, x1] = img[y, x1 + 1] if x1 < 65 else 0
    return o


def vlift(img, y0, x0, x1, y1=65):
    # 列窗内第 y0 行起整体上提 1 行（抽掉第 y0 行），下摆短 1 像素
    o = img.copy()
    o[y0:y1, x0 : x1 + 1] = img[y0 + 1 : y1 + 1, x0 : x1 + 1]
    o[y1, x0 : x1 + 1] = 0
    return o


def rects(rs):
    m = np.zeros((66, 66), bool)
    for y0, y1, x0, x1 in rs:
        m[y0 : y1 + 1, x0 : x1 + 1] = True
    return m


def hshiftn(img, rows, dx, x0=0, x1=65):
    for _ in range(abs(dx)):
        img = hshift(img, rows, 1 if dx > 0 else -1, x0, x1)
    return img


def vwin(img, x0, x1, ya, yb, n):
    # 列窗 x0..x1、行 ya..yb 内整体上提 n（n<0 下落）：上提时抽掉顶上 n 行、底行重复；下落时顶行重复、底下 n 行被盖掉
    o = img.copy()
    xs = slice(x0, x1 + 1)
    if n > 0:
        o[ya : yb - n + 1, xs] = img[ya + n : yb + 1, xs]
        o[yb - n + 1 : yb + 1, xs] = img[yb, xs]
    elif n < 0:
        o[ya - n : yb + 1, xs] = img[ya : yb + n + 1, xs]
        o[ya : ya - n, xs] = img[ya, xs]
    return o


def grad(s, y, y0, y1):
    # 下摆逐行渐变错位：第 y0 行为 0，第 y1 行及以下为 s
    if y <= y0:
        return 0
    v = abs(s) * min(y - y0, y1 - y0) / (y1 - y0)
    return int(v + 0.25) * (1 if s > 0 else -1)


def swing_arm(body, a, n):
    # 正面、背面的手臂：袖子在列窗里伸缩 n 行（手、袖口跟着上提或下落）；上提到顶时手往里收 1，下落时往外放 1
    amp = a.get("amp", 2)
    n = max(-amp, min(amp, n))
    x0, x1, ya, yb = a["win"]
    body = vwin(body, x0, x1, ya, yb, n)
    h0, h1, hx0, hx1 = a["hand"]
    dx = a["inward"] * (1 if n >= 2 else -1 if n < 0 else 0)
    return hshift(body, range(h0 - n, h1 - n + 1), dx, hx0, hx1)


def fb3_frame(I, c, liftL, liftR, bob, sway, hl, arm1, arm2):
    # 腿同第二版（腿顶向上多垫 2 行）；第三版：两只手臂交替伸缩、下摆逐行渐变摆 sway（最多 2）、hl 一侧下缘上提 1
    src = c["legsrc"](I) if "legsrc" in c else I
    body = I.copy()
    cv = np.zeros_like(I)
    for key, lift in (("L", liftL), ("R", liftR)):
        m = rects(c[key])
        body[m] = 0
        m &= src[..., 3] > 0
        top = c.get("top" + key, c["top"])
        seq = c["seq" + key]
        drop = c["drop" + key][: lift + bob]
        rows = [y for i, y in enumerate(seq) if i not in drop]
        for k, y in enumerate(rows):
            cv[top + bob + k][m[y]] = src[y][m[y]]
        ext = c.get("ext" + key, rows[0])
        for e in (1, 2):
            cv[top + bob - e][m[ext]] = src[ext][m[ext]]
    body = swing_arm(body, c["arm1"], arm1)
    body = swing_arm(body, c["arm2"], arm2)
    if hl:
        body = vlift(body, c["hem"], *c["side" + hl], y1=c["hemy1"])
    for y0, y1, x0, x1, amp, g0, g1 in c["hems"]:
        for y in range(y0, y1 + 1):
            body = hshiftn(body, [y], grad(int(sway * amp / 2), y, g0, g1), x0, x1)
    for fn in c.get("post", []):
        body = fn(body, liftL, liftR, sway)
    u = np.roll(body, bob, axis=0)
    if bob:
        u[:bob] = 0
    mm = u[..., 3] > 0
    cv[mm] = u[mm]
    return cv


def fb3(I, c, frames, sway, hl, arm):
    return [
        fb3_frame(I, c, *p, s, h, arm[k], arm[(k + 3) % 6])
        for k, (p, s, h) in enumerate(zip(frames, sway, hl))
    ]


def side3(I, c, frames, sway, arm, lean=0):
    # 下摆前后摆同第二版；第三版：近侧手臂用 hero_lib.shear_arm 前后摆（越靠手错得越多）
    legm = c["legmask"](I)
    out = []
    for fr, dx, a in zip(frames, sway, arm):
        body = I.copy()
        body[legm] = 0
        body = hshift(body, range(c["hem"], 66), dx)
        J = I.copy()
        J[~legm] = body[~legm]
        out += side(J, c, [fr], [a], lean)
    return out


# 侧面手臂框（朝左坐标）：左向手臂贴着背后轮廓（含轮廓列），右向翻面后手臂在身体中间
SIDE = dict(SIDE, hem=48, chk=48, armbox=(34, 39, 41, 47), pivot=38)
SIDE_R = dict(SIDE_R, hem=47, chk=47, armbox=(33, 38, 36, 46), pivot=37)
# 正面、背面：arm1 是看得见手的那只（背面在画面左、正面在画面右），arm2 是另一只；win 列窗与伸缩行，hand 手与袖口的行列
# hems：（行 y0..y1，列 x0..x1，最大摆幅，渐变起止行）；chk 改到手臂伸缩行以上，以下由 frozen_ok、head_ok 断言
DOWN = dict(
    top=51,
    topL=48,
    chk=36,
    hem=46,
    hemy1=50,
    sideR=(33, 65),
    arm1=dict(win=(37, 43, 36, 46), hand=(43, 45, 37, 43), inward=-1),
    arm2=dict(win=(23, 27, 36, 43), hand=(40, 41, 22, 28), inward=1),
    hems=[(46, 50, 34, 65, 2, 44, 48), (45, 47, 24, 33, 1, 44, 46)],
    L=[(48, 57, 26, 31)],
    R=[(51, 57, 33, 38)],
    seqL=[48, 49, 49, 50, 50, 51, 51, 52, 53, 54],
    dropL=[2, 4, 6, 0, 1],
    seqR=[51, 52, 53, 54, 55, 56, 57],
    dropR=[0, 1, 2, 3, 4],
)


def legsrc_up(I):  # 背面右靴第 52 行有 1 个向右凸出的轮廓像素，拉长后成了毛刺，去掉
    o = I.copy()
    o[52, 40] = 0
    return o


UP = dict(
    top=51,
    chk=35,
    hem=48,
    hemy1=50,
    legsrc=legsrc_up,
    sideL=(0, 35),
    sideR=(35, 65),  # sideL 到 35：第二版到 32，抬左腿时第 49 行留下 2 像素橙色小齿
    arm1=dict(win=(23, 28, 36, 46), hand=(41, 44, 22, 29), inward=1),
    arm2=dict(win=(38, 43, 35, 41), hand=(38, 39, 38, 43), inward=0, amp=1),
    hems=[
        (43, 46, 29, 65, 2, 42, 48),
        (47, 47, 28, 65, 2, 42, 48),
        (48, 50, 0, 65, 2, 42, 48),
    ],
    L=[(51, 52, 25, 32), (53, 57, 25, 33)],
    R=[(51, 57, 35, 40)],
    seqL=[51, 52, 53, 54, 55, 56, 57],
    dropL=[2, 3, 1, 4],
    seqR=[51, 52, 52, 53, 53, 53, 54],
    dropR=[2, 4, 5, 0],
)
# 未旋转顺序：0、3 触地。背面先抬右腿（待机右脚本来就高），正面先抬左腿（同理），起步差异最小
UPW = [
    (0, 1, 1),
    (0, 4, 0),
    (0, 2, 0),
    (1, 0, 1),
    (3, 0, 0),
    (2, 0, 0),
]  # 背面左靴只有 7 行，抬 3（加下摆上提）
UPR = [(0, 2, 1), (0, 1, 0), (0, 4, 0), (2, 0, 1), (1, 0, 0), (3, 0, 0)]
DNW = [(1, 0, 1), (4, 0, 0), (2, 0, 0), (0, 1, 1), (0, 4, 0), (0, 2, 0)]
DNR = [(2, 0, 1), (1, 0, 0), (4, 0, 0), (0, 2, 1), (0, 1, 0), (0, 4, 0)]
SW_W = [1, 2, 1, -1, -2, -1]
SW_R = [-1, 1, 2, 1, -1, -2]  # 下摆摆动（±2 为摆到头）：抬腿峰值帧摆到头
HL_UW = [None, "R", None, None, "L", None]
HL_UR = [None, None, "R", None, None, "L"]
HL_DW = [None, None, None, None, "R", None]
HL_DR = [None, None, None, None, None, "R"]  # 正面只有右襟是下摆
ARM_W = [1, 2, 1, 0, -1, 0]
ARM_R = [0, 1, 2, 1, 0, -1]  # arm1 上提行数：对侧腿抬到峰值时上提 2；arm2 错开半个循环
SSW_W = [-1, -1, 0, 1, 1, 0]
SSW_R = [-1, 0, 1, 1, 0, -1]  # 侧面（朝左）：近腿在前下摆往前（-1），近腿在后往后
SARM_W = [2, 1, -1, -2, -1, 1]
SARM_R = [2, 1, -1, -2, -1, 1]  # 侧面近侧手臂：近腿在前手往后（+），近腿在后手往前（-）
CFG = {"left": SIDE, "right": SIDE_R, "down": DOWN, "up": UP}


def build(idle):
    L, R, D, U = [idle[d] for d in DIRS]
    S = {}
    Rf = R[:, ::-1]
    S["walk/left"] = side3(L, SIDE, WALK_E, SSW_W, SARM_W)
    S["run/left"] = side3(L, SIDE, RUN, SSW_R, SARM_R, lean=-1)
    S["walk/right"] = [f[:, ::-1] for f in side3(Rf, SIDE_R, WALK_E, SSW_W, SARM_W)]
    S["run/right"] = [
        f[:, ::-1] for f in side3(Rf, SIDE_R, RUN, SSW_R, SARM_R, lean=-1)
    ]
    S["walk/down"] = fb3(D, DOWN, DNW, [-s for s in SW_W], HL_DW, ARM_W)
    S["run/down"] = fb3(D, DOWN, DNR, [-s for s in SW_R], HL_DR, ARM_R)
    S["walk/up"] = fb3(U, UP, UPW, SW_W, HL_UW, ARM_W)
    S["run/up"] = fb3(U, UP, UPR, SW_R, HL_UR, ARM_R)
    for k in list(S):
        S[k] = rot(S[k], k.split("/")[0])
    for d, I in zip(DIRS, (L, R, D, U)):
        for a in ("walk", "run"):
            S[a + "/" + d] = [
                seal(f, I, SEAL0[d], SEAL0[d] if d in ("up", "down") else CFG[d]["hem"])
                for f in S[a + "/" + d]
            ]
        S["idle/" + d] = [I]
    return S


def _edges(f):
    # 返回（紧贴透明的非轮廓色像素，孤立像素，单像素透明洞）
    op = f[..., 3] > 0
    col = op & ~(f[..., :3] == OUT).all(-1)
    t = ~op
    nb = np.zeros_like(t)
    nb[1:] |= t[:-1]
    nb[:-1] |= t[1:]
    nb[:, 1:] |= t[:, :-1]
    nb[:, :-1] |= t[:, 1:]
    n = np.zeros((66, 66), int)
    for a, s in ((0, 1), (0, -1), (1, 1), (1, -1)):
        n += np.roll(op, s, axis=a)
    return col & nb, op & (n == 0), t & (n >= 4)


def _newleaks(f, I):
    base = _edges(I)[0]
    lk = _edges(f)[0]
    return [
        (int(y), int(x))
        for y, x in zip(*np.where(lk))
        if not base[max(y - 1, 0) : y + 1, max(x - 2, 0) : x + 3].any()
    ]


def _nubs(f, I):
    # 轮廓毛刺：只连着 1 个像素（且那个也是轮廓色）的轮廓像素；待机帧同位置附近本来就有的不算
    def nb(g):
        op = g[..., 3] > 0
        o = op & (g[..., :3] == OUT).all(-1)
        n = np.zeros((66, 66), int)
        no = np.zeros((66, 66), int)
        for a, s_ in ((0, 1), (0, -1), (1, 1), (1, -1)):
            n += np.roll(op, s_, axis=a)
            no += np.roll(o, s_, axis=a)
        return o & (n == 1) & (no == 1)

    base = nb(I)
    return [
        (int(y), int(x))
        for y, x in zip(*np.where(nb(f)))
        if not base[max(y - 2, 0) : y + 2, max(x - 2, 0) : x + 3].any()
    ]


SEAL0 = {
    "left": 39,
    "right": 38,
    "down": 36,
    "up": 35,
}  # 从这一行起检查漏底（手臂挪动的最高行）


def seal(f, I, y0, yn):
    # 下摆、裤脚、手因为挪开而直接露在透明底上的像素（待机帧里原本压在别处，没有描边），改成轮廓色；
    # 挪动后多出来的 1 像素轮廓尖去掉（下摆行起；正面、背面从手臂行起），单像素透明洞补成轮廓色
    o = f.copy()
    for y, x in _newleaks(f, I):
        if y >= y0:
            o[y, x, :3] = OUT
    for _ in range(4):
        nb = [(y, x) for y, x in _nubs(o, I) if y >= yn]
        if not nb:
            break
        for y, x in nb:
            o[y, x] = 0
    for y, x in zip(*np.where(_edges(o)[2])):
        if y >= y0:
            o[y, x] = (*OUT, 255)
    return o
