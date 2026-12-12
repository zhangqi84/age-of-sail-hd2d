# ruff: noqa: E741
"""正面、背面的印章画法（卡塔丽娜、皮耶特罗、阿里共用）。

两条腿用手绘印章（裤管＋靴子），抬起/近处的腿提亮、另一条压暗；抬腿帧靴子上移 4～5 行并向内收 1；
两臂按对侧摆动（前臂连手整块上提 2／下落 1，内外错 1）。idle 的腿也换成两腿支撑姿态 S 的印章，
走的并腿过渡帧（第 0、3 帧）支撑腿与 idle 逐像素一致，起步、停步不换色。

配置 c 的键：legs 腿部区域（从待机帧里擦掉）；ST {'L','R'} → {姿态: (起始行, 字符图)}；X0 两腿印章左列；
PAL 调色；armL/armR {part 前臂连手的矩形, side, under}；mode 'front'/'back'/'nearL'/'nearR'；
far 远腿（先画）；idle 额外补的袖口、手像素 [(y, x, rgb)]。姿态：S 支撑、M/P/Q 抬腿、F/T 触地落脚/蹬地。
"""

from __future__ import annotations

import numpy as np

from ._lib import DARK, OUT, paint, rects

N0 = (0, 0)


def mir(rows, W):
    return [r.ljust(W)[::-1] for r in rows]


def both(st, W):
    """右腿印章＝左腿印章左右镜像（宽 W）。"""
    return {"L": st, "R": {k: (y, mir(r, W)) for k, (y, r) in st.items()}}


def isout(f):
    return (f[..., :3] == OUT).all(-1) & (f[..., 3] > 0)


def nb4(t):
    n = np.zeros_like(t)
    n[1:] |= t[:-1]
    n[:-1] |= t[1:]
    n[:, 1:] |= t[:, :-1]
    n[:, :-1] |= t[:, 1:]
    return n


def leaks(f):
    """非轮廓色像素直接贴着透明。"""
    a = f[..., 3] > 0
    return a & nb4(~a) & ~isout(f)


def movepart(J, a, dy, dx):
    """前臂连手整块挪动。

    a：part 前臂连手（含它自己的轮廓）的矩形列表；side 'l'/'r'；under 'clear'（腾出处透明）或 'below'（用正下方像素补）。
    dy<0 上提（盖住上臂最下几行）；dy>0 下落（顶上几行原样留着，等于袖子拉长）；dx 横错（正＝朝右）。
    """
    if (dy == 0 and dx == 0) or not a["part"]:
        return J
    m = rects(a["part"]) & (J[..., 3] > 0)
    ys, xs = np.where(m)
    yf = int(ys.min())
    o = J.copy()
    cleared = np.zeros((66, 66), bool)
    for y, x in zip(ys, xs):
        if dy > 0 and y < yf + dy and dx == 0:
            continue
        if a.get("under", "clear") == "below":
            yb = int(np.where(m[:, x])[0].max()) + 1
            o[y, x] = J[yb, x]
        else:
            o[y, x] = 0
            cleared[y, x] = True
    o[ys + dy, xs + dx] = J[ys, xs]
    cleared[ys + dy, xs + dx] = False
    if dy > 0 and dx:  # 下落并横错：顶上腾出的几行用前臂第一行补（跟着错位）
        for k in range(dy):
            r = m[yf]
            xr = np.where(r)[0]
            o[yf + k, xr + dx] = J[yf, xr]
            cleared[yf + k, xr + dx] = False
    # 夹在身体和手臂之间的缝：用靠身体一侧的像素补
    inner = 1 if a["side"] == "l" else -1
    for y, x in zip(*np.where(cleared)):
        if o[y, x, 3] == 0 and o[y, x + inner, 3] > 0 and o[y, x - inner, 3] > 0:
            o[y, x] = o[y, x + inner]
    return o


def fbx(I, c, spec):
    """spec 每帧 (左腿姿态, 左腿提亮, 右腿姿态, 右腿提亮, 下沉, 左臂(dy,朝内), 右臂(dy,朝内))。"""
    legm = rects(c["legs"])
    body0 = I.copy()
    body0[legm] = 0
    base = leaks(I)
    out = []
    for pl, bl, pr, br, bob, (ly, lx), (ry, rx) in spec:
        body = movepart(body0, c["armL"], ly, lx)
        body = movepart(body, c["armR"], ry, -rx)
        cv = np.zeros_like(I)
        legs = sorted(
            (("L", pl, bl), ("R", pr, br)),
            key=lambda t: (t[2], t[0] != c.get("far", "L")),
        )  # 先画暗腿/远腿
        for key, pose, bright in legs:
            y0, rows = c["ST"][key][pose]
            if not bright:
                rows = [r.translate(DARK) for r in rows]
            cv = paint(cv, rows, y0, c["X0"][key], c["PAL"])
        u = np.roll(body, bob, axis=0)
        if bob:
            u[:bob] = 0
        m = u[..., 3] > 0
        cv[m] = u[m]
        # 补轮廓：新露在透明底上的非轮廓像素往外补一格轮廓；待机帧同位置本来就贴着透明的不管
        lk = leaks(cv) & ~np.roll(base, bob, axis=0)
        a = cv[..., 3] > 0
        for y, x in zip(*np.where(lk)):
            for yy, xx in ((y - 1, x), (y + 1, x), (y, x - 1), (y, x + 1)):
                if 0 <= yy <= 57 and 0 <= xx < 66 and not a[yy, xx]:
                    cv[yy, xx] = (*OUT, 255)
        out.append(cv)
    return out


def _pose(L, R, bob, aL, aR):
    return (L[0], L[1], R[0], R[1], bob, aL, aR)


def _b(p):
    return (p, True)


def _d(p):
    return (p, False)


def seq(kind, mode):
    """成品顺序。走：触地帧 1、4；跑：触地帧 2、5。走的过渡帧（0、3）支撑腿用亮色，与 idle 一致。

    mode：'front'（抬起/落在前面的腿亮）、'back'（抬起/在后的腿亮）、'nearL'/'nearR'（3/4 视角：近腿始终亮）。
    """
    T, b, d = _pose, _b, _d
    up2, up1, dn1, dnO = (-2, 1), (-1, 0), (1, 0), (1, -1)
    tF, tT = (b, d) if mode == "front" else (d, b)
    if kind == "walk":
        s = [
            T(b("S"), b("M"), 0, N0, N0),
            T(tT("T"), tF("F"), 1, dn1, up1),
            T(b("P"), d("S"), 0, dnO, up2),
            T(b("M"), b("S"), 0, N0, N0),
            T(tF("F"), tT("T"), 1, up1, dn1),
            T(d("S"), b("P"), 0, up2, dnO),
        ]
    else:
        s = [
            T(d("S"), b("Q"), 0, up2, dnO),
            T(d("S"), b("M"), 0, up1, dn1),
            T(tT("T"), tF("F"), 1, dn1, up1),
            T(b("Q"), d("S"), 0, dnO, up2),
            T(b("M"), d("S"), 0, dn1, up1),
            T(tF("F"), tT("T"), 1, up1, dn1),
        ]
    if mode.startswith("near"):
        s = [
            (pl, mode == "nearL", pr, mode == "nearR", bob, aL, aR)
            for (pl, bl, pr, br, bob, aL, aR) in s
        ]
    return s


def with_idle_patch(I, c):
    """待机帧补上配置里的袖口、手像素。"""
    o = I.copy()
    for y, x, v in c.get("idle", []):
        o[y, x] = (*v, 255)
    return o


def new_idle(I, c, pose="S"):
    """idle：袖口、手补丁＋两腿支撑姿态印章。"""
    m = c["mode"]
    bl, br = (m == "nearL", m == "nearR") if m.startswith("near") else (True, True)
    return fbx(with_idle_patch(I, c), c, [(pose, bl, pose, br, 0, N0, N0)])[0]


def build_fb(down, up, cfg):
    """正面、背面全部帧：{'idle/down','idle/up','walk/down',...} → 帧列表。cfg {'down','up'}。"""
    s = {}
    for d, I in (("down", down), ("up", up)):
        c = cfg[d]
        s["idle/" + d] = [new_idle(I, c)]
        J = with_idle_patch(I, c)
        for act in ("walk", "run"):
            s[act + "/" + d] = fbx(J, c, seq(act, c["mode"]))
    return s


def swap_pose(spec, old, new):
    """把姿态 old 换成 new（例如支撑腿 S 换成带褶线的 I）。"""
    return [tuple(new if v == old else v for v in p) for p in spec]


def build_back_folds(up, c, folds=True):
    """3/4 背身（阿里、皮耶特罗）：idle 与 walk 第 0、3 帧的支撑腿用褶线站姿印章 I。

    folds=True（缺省）时 walk、run 所有支撑腿（姿态 S）都换成 I，起步、停步褶纹不再消失；
    folds=False 只换 idle 与 walk 第 0、3 帧（试验成品 v6，用来核对整理后的脚本）。
    """
    walk = seq("walk", c["mode"])
    run = seq("run", c["mode"])
    if folds:
        walk = swap_pose(walk, "S", "I")
        run = swap_pose(run, "S", "I")
    else:
        walk = [
            swap_pose([p], "S", "I")[0] if i in (0, 3) else p
            for i, p in enumerate(walk)
        ]
    return {
        "idle/up": [new_idle(up, c, pose="I")],
        "walk/up": fbx(up, c, walk),
        "run/up": fbx(up, c, run),
    }
