# ruff: noqa: E741
"""五主角重做帧的公共函数：字符图绘制、侧面拼腿、远腿压暗、摆臂错位、帧序轮转。

印章字符图的字母：a b c 裤亮→暗，h m n d 靴亮→暗，e f 远腿裤，i j 远腿靴，# 轮廓；
空格＝不动，'.'＝擦成透明。帧是 66×66 的 RGBA（numpy uint8），鞋底第 57 行。
变量 I 一律是该方向的待机帧（沿用试验脚本的写法）。
"""

from __future__ import annotations

import numpy as np

OUT = (66, 40, 21)
DIRS = ["left", "right", "down", "up"]


def paint(f, rows, y0, x0, pal):
    """字符图画到帧上：空格＝不动，'.'＝擦成透明。"""
    o = f.copy()
    for j, s in enumerate(rows):
        for i, ch in enumerate(s):
            if ch == " ":
                continue
            o[y0 + j, x0 + i] = (0, 0, 0, 0) if ch == "." else (*pal[ch], 255)
    return o


# ---------- 侧面（按朝左画；右向把待机帧翻成朝左套同一流程再翻回） ----------
# 若昂第八版的腿部印章；各角色可整体借用或覆盖。值是（相对 seam 的起始行偏移, 字符图）
# fmt: off
BASE = {}
BASE["fwd"] = (1, [
    "         #aabbbc#", "        #aabbbc#", "       #aabbbc#", "      #aabbcc#", "     ##hbbcc#", "    #hmmmn##",
    "  ##hmmmnn#", " #hhmmmnnd#", " #mmmmnndd#", "  ###mnndd#", "     #####"])
BASE["back"] = (1, [
    "           #abbcc#", "            #abbcc#", "             #abbcc#", "              #bbccc#", "              ##mnnd##",
    "               #mmnnd#", "               #mmnnd#", "              #hmnnd#", "             #hmmnd#", "             #mmnn#",
    "              ####"])
BASE["trail"] = (0, [
    "          #aabbc#", "           #abbcc#", "            #bbcc##", "            #bcc#mn#", "             ##hmmnd#",
    "              #mmnnd#", "              #mnnd#", "               ###"])
BASE["swing"] = (0, [
    "         #aabbc#", "         #aabbc#", "        #aabbc#", "        #abbcc#", "       ##hmmn##", "       #hmmnnd#",
    "        #mmnnd#", "       #hmmnd#", "      #hmmnnd#", "       ######"])
BASE["knee"] = (0, [
    "        #aabbc#", "       #aabbcc#", "      #aabbc##", "      #hbbc#", "      #hmmn#", "       #mmnd#", "       #mnnd#",
    "      #hmnd#", "      #####"])
BASE["kick"] = (0, [
    "          #aabbc#", "           #abbcc##", "            #bcc#mn#", "            ###hmmnd#", "              #mnnd#",
    "               ###"])
# fmt: on
DARK = str.maketrans(
    {"a": "e", "b": "e", "c": "f", "h": "i", "m": "i", "n": "j", "d": "j"}
)  # 远腿压暗：e f 裤，i j 靴
# 每帧（远腿姿态, 近腿姿态, 整身下沉）；轮转前的顺序，第 0 帧是触地帧
WALK = [
    ("back", "fwd", 1),
    ("trail", "stand", 0),
    ("swing", "stand", 0),
    ("fwd", "back", 1),
    ("stand", "trail", 0),
    ("stand", "swing", 0),
]
RUN = [
    ("kick", "fwd", 1),
    ("swing", "stand", 0),
    ("knee", "back", 0),
    ("fwd", "kick", 1),
    ("stand", "swing", 0),
    ("back", "knee", 0),
]


def shear_arm(up, box, s, pivot):
    """手臂按行水平错位（越靠下错得越多），露出的缝用邻近像素补。"""
    x0, y0, x1, y1 = box
    o = up.copy()
    arm = up[y0 : y1 + 1, x0 : x1 + 1].copy()
    if s == 0 or box is None:
        return o
    for y in range(y0, y1 + 1):
        dx = int(round(s * (y - pivot) / (y1 - pivot))) if y > pivot else 0
        if dx == 0:
            continue
        row = arm[y - y0]
        fill = up[y, x1 + 1] if dx < 0 else up[y, x0 - 1]
        o[y, x0 : x1 + 1] = fill
        xs = np.arange(x0, x1 + 1) + dx
        m = row[:, 3] > 0
        o[y, xs[m]] = row[m]
    return o


def darken(img, I, k=0.72):
    """远腿压暗：每个颜色乘 k 后换成待机帧里已有的最接近的颜色（不引入新颜色）；轮廓色不动。"""
    cols = np.array(
        sorted({tuple(int(v) for v in p[:3]) for p in I[I[..., 3] > 0]}), float
    )
    o = img.copy()
    cache = {}
    for y, x in zip(*np.where(img[..., 3] > 0)):
        rgb = tuple(int(v) for v in img[y, x, :3])
        if rgb == OUT:
            continue
        if rgb not in cache:
            t = np.array(rgb) * k
            cache[rgb] = cols[((cols - t) ** 2).sum(1).argmin()]
        o[y, x, :3] = cache[rgb]
    return o


def side(I, c, frames, arms, lean=0):
    """侧面帧：上半身整体跟着起伏，腿按印章逐帧画。

    c：seam 腿顶行；X0 印章左上角列；lx 腿的列范围（含）；ST 印章；PAL 调色；armbox 摆臂区域；
    可选 legmask、under（垫在腿后面、跟着身体起伏的物件，如剑鞘尖）、airborne、clip_top、dark_k、pivot。
    """
    seam = c["seam"]
    lx0, lx1 = c["lx"]
    legm = np.zeros((66, 66), bool)
    legm[seam:, lx0 : lx1 + 1] = True
    if "legmask" in c:
        legm = c["legmask"](I)
    body = I.copy()
    body[legm] = 0
    under = np.zeros_like(I)
    if "under" in c:
        um = c["under"](I) & ~legm
        under[um] = I[um]
        body[um] = 0
    stand = np.zeros_like(I)
    stand[legm] = I[legm]
    out = []
    for (far, near, bob), arm in zip(frames, arms):
        cv = np.roll(under, bob, axis=0)
        if lean:
            cv = np.roll(cv, lean, axis=1)
        for name, dark in ((far, True), (near, False)):
            if name == "stand" and "stand" not in c["ST"]:
                st = darken(stand, I, c.get("dark_k", 0.72)) if dark else stand
                m = st[..., 3] > 0
                cv[m] = st[m]
                continue
            dy, rows = c["ST"][name]
            y0 = seam + dy
            if name in c.get("airborne", ("fwd", "back")) and bob == 0:
                y0 -= 1  # 跑步腾空：整条腿上提 1
            if dark:
                rows = [r.translate(DARK) for r in rows]
            ct = c.get("clip_top", 0) + bob  # 长外套角色：下摆以上不画腿
            if y0 < ct:
                rows = rows[ct - y0 :]
                y0 = ct
            cv = paint(cv, rows, y0, c["X0"], c["PAL"])
        u = (
            shear_arm(body, c["armbox"], arm, c.get("pivot", 35))
            if c.get("armbox")
            else body.copy()
        )
        u = np.roll(u, bob, axis=0)
        if bob:
            u[:bob] = 0
        if lean:
            u = np.roll(u, lean, axis=1)
        m = u[..., 3] > 0
        cv[m] = u[m]
        out.append(cv)
    return out


def side_all(
    left, right, cfg_l, cfg_r, walk_arms, run_arms, walk=WALK, run=RUN, fn=None
):
    """四组侧面帧（walk/run × left/right），已轮转成成品顺序。fn 缺省为 side。"""
    fn = fn or side
    flip = right[:, ::-1]
    s = {
        "walk/left": fn(left, cfg_l, walk, walk_arms),
        "run/left": fn(left, cfg_l, run, run_arms, lean=-1),
        "walk/right": [f[:, ::-1] for f in fn(flip, cfg_r, walk, walk_arms)],
        "run/right": [f[:, ::-1] for f in fn(flip, cfg_r, run, run_arms, lean=-1)],
    }
    return {k: rot(v, k.split("/")[0]) for k, v in s.items()}


# ---------- 正面、背面：抬腿＝从待机腿里抽行，靴底上移；触地帧整身下移 1 ----------
def fb_frame(I, c, liftL, liftR, bob):
    """c：top 腿顶行；L/R 腿的像素遮罩（[(y0,y1,x0,x1)] 含端点）；drop 抽行顺序；可选 seqL/seqR、legsrc。"""
    src = c["legsrc"](I) if "legsrc" in c else I
    masks = []
    body = I.copy()
    for key in ("L", "R"):
        m = np.zeros((66, 66), bool)
        for y0, y1, x0, x1 in c[key]:
            m[y0 : y1 + 1, x0 : x1 + 1] = True
        body[m] = 0
        masks.append(m & (src[..., 3] > 0))
    cv = np.zeros_like(I)
    for m, lift, key in zip(masks, (liftL, liftR), ("L", "R")):
        seq = c.get("seq" + key) or list(range(c["top"], 58))
        drop = c.get("drop" + key, c["drop"])[: lift + bob]
        rows = [y for i, y in enumerate(seq) if i not in drop]
        for k, y in enumerate(rows):
            ty = c["top"] + bob + k
            mm = m[y]
            cv[ty][mm] = src[y][mm]
    u = np.roll(body, bob, axis=0)
    if bob:
        u[:bob] = 0
    mm = u[..., 3] > 0
    cv[mm] = u[mm]
    return cv


def rot(frames, act):
    """生成顺序第 0 帧是触地帧；轮转成成品顺序（第 0 帧并腿过渡）。走转 2 帧，跑转 1 帧。"""
    n = 2 if act == "walk" else 1
    return frames[n:] + frames[:n]


def rects(rs):
    m = np.zeros((66, 66), bool)
    for y0, y1, x0, x1 in rs:
        m[y0 : y1 + 1, x0 : x1 + 1] = True
    return m
