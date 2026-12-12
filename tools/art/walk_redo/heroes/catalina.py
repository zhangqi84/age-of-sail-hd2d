# ruff: noqa: E741
"""卡塔丽娜（catalina）：藏青紧身裤、高筒靴，腿细；腰后剑鞘从腿后垂下。

侧面：若昂第八版腿形印章，重配色（近腿取她最亮的裤色与靴色，远腿压到最暗）；剑鞘尖跟着身体起伏。
正面、背面：_fb 的印章画法；正背面 idle 补袖口和手，腿换成支撑姿态印章。
"""

from __future__ import annotations

import numpy as np

from . import _fb
from ._lib import BASE, OUT, side_all

SLUG = "catalina"
SKIN = (236, 177, 129)
SKIN2 = (224, 141, 91)
CUFF = (221, 207, 188)
CUFF2 = (170, 145, 122)
GREY = (76, 82, 81)
PC = {
    "#": OUT,
    "a": (36, 39, 57),
    "b": (36, 39, 57),
    "c": (29, 34, 52),
    "e": (22, 26, 38),
    "f": (21, 18, 26),
    "h": (148, 80, 45),
    "m": (80, 53, 38),
    "n": (65, 39, 25),
    "d": (63, 30, 17),
    "i": (43, 27, 25),
    "j": (34, 19, 16),
}


# ---------- 侧面 ----------
def _legmask(I):
    m = np.zeros((66, 66), bool)
    m[47:, 18:34] = True
    return m


def _under(I):  # 剑鞘从腿后垂下，尖在第 51、52 行
    m = np.zeros((66, 66), bool)
    m[47:, 34:] = True
    return m


def _legmask_r(I):
    m = np.zeros((66, 66), bool)
    m[47:, :] = True
    return m


def _no_under(I):
    return np.zeros((66, 66), bool)


# 若昂的印章，前腿、后腿不下移（她的腿顶就在第 47 行）
STC = {k: ((0, r) if k in ("fwd", "back") else (d, r)) for k, (d, r) in BASE.items()}
SIDE = dict(
    seam=47,
    X0=18,
    lx=(18, 33),
    legmask=_legmask,
    under=_under,
    ST=STC,
    PAL=PC,
    armbox=None,
    dark_k=0.55,
)
SIDE_R = dict(SIDE, legmask=_legmask_r, under=_no_under)

# ---------- 正面、背面 ----------
# 腿印章：左腿第 0 列＝第 26 列；右腿是左腿的左右镜像（第 0 列＝第 33 列）
# fmt: off
CB = {}  # 背面
CB["S"] = (46, [" #abbc#", " #abbc#", " #abc#", " #abc#", " #hmn#", " #mmn#", " #mmn#", " #mnn#", " #mnd#", " #mmn#", " #####", "  ###"])
CB["M"] = (46, [" #abbc#", "#aabbc#", "#aabc#", " #hhm#", " #hmn#", " #hmn#", " #hmn#", " #hhm#", " #hhm#", " #####"])
CB["P"] = (46, [" #abbc#", "#aabbc#", "#aabbc#", " ##hhm#", "  #hmn#", "  #hhm#", "  #hhm#", "  #####"])
CB["Q"] = (46, [" #abbc#", "#aabbc#", "#aabbc#", " ##hhm#", "  #hhm#", "  #hhm#", "  #####"])
CB["F"] = (47, [" #abbc#", " #abc#", " #abc#", " #hmn#", " #mmn#", " #mmn#", " #mnn#", " #mnd#", " #mmn#", " #####", "  ###"])
CB["T"] = (47, [" #abbc#", " #abbc#", " #abc#", " #hhm#", " #hmn#", " #hmn#", " #hmn#", " #hhm#", " #hhm#", " #####"])
CF = {}  # 正面：靴子 3 像素宽（支撑腿第 28～30 列；抬起腿第 29～31 列，内收 1）
CF["S"] = (46, [" #abbc#", " #abbc#", " #abbc#", " #aabc#", " #hmn#", " #hmn#", " #hmn#", " #hmn#", " #hmn#", " #hhm#", " #####", "  ###"])
CF["M"] = (46, [" #abbc#", "#aabbc#", "#aabbc#", " #aabc#", " ##hhm#", "  #hmn#", "  #hmn#", "  #hmn#", "  #hhm#", "  #####"])
CF["P"] = (46, [" #abbc#", "#aabbc#", "#aaabc#", "#aaabc#", " ##hhm#", "  #hmn#", "  #hhm#", "  #####"])
CF["Q"] = (46, [" #abbc#", "#aabbc#", "#aaabc#", " ##hhm#", "  #hmn#", "  #hhm#", "  #####"])
CF["F"] = (47, [" #abbc#", " #abbc#", " #aabc#", " #hhm#", " #hmn#", " #hmn#", " #hmn#", " #hmn#", " #hmn#", " #hhm#", " #####"])
CF["T"] = (47, [" #abbc#", " #abbc#", " #abc#", " #hmn#", " #hmn#", " #hmn#", " #hmn#", " #hmn#", " #hmn#", " #####"])
# fmt: on
PCD = dict(
    PC, i=(80, 53, 38), j=(63, 30, 17)
)  # 暗腿的靴子比侧面远腿亮一档（侧面最暗档压在轮廓色上分不出靴子）
UP = dict(
    legs=[(46, 65, 27, 65)],
    ST=_fb.both(CB, 7),
    X0={"L": 26, "R": 33},
    PAL=PCD,
    armL=dict(part=[(38, 42, 23, 26)], side="l"),
    armR=dict(part=[(38, 42, 39, 42), (43, 43, 40, 41)], side="r"),
    idle=[
        (42, 24, SKIN),
        (42, 25, SKIN2),
        (41, 41, GREY),
        (42, 40, SKIN2),
        (42, 41, SKIN),
        (42, 42, OUT),
    ],
    mode="back",
)
DOWN = dict(
    legs=[(46, 50, 27, 37), (51, 65, 27, 38)],
    ST=_fb.both(CF, 7),
    X0={"L": 26, "R": 33},
    PAL=PCD,
    armL=dict(part=[(39, 43, 25, 27), (44, 44, 25, 26)], side="l"),
    armR=dict(part=[(39, 43, 38, 41), (44, 44, 39, 40)], side="r"),
    idle=[
        (41, 27, CUFF2),
        (42, 27, SKIN2),
        (41, 38, CUFF2),
        (41, 39, CUFF),
        (42, 39, SKIN),
    ],
    mode="front",
)


def build(idle):
    """idle：方向 → 原待机帧。返回 "<动作>/<方向>" → 帧列表（含改过的正背面 idle）。"""
    zero = [0] * 6
    s = side_all(idle["left"], idle["right"], SIDE, SIDE_R, zero, zero)
    s.update(_fb.build_fb(idle["down"], idle["up"], {"down": DOWN, "up": UP}))
    s["idle/left"] = [idle["left"]]
    s["idle/right"] = [idle["right"]]
    return s
