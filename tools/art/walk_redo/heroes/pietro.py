# ruff: noqa: E741
"""皮耶特罗（pietro）：橄榄绿短裤、棕靴，右腿旁挎包；背面是 3/4 背身（左腿远、右腿近）。

侧面：若昂第八版腿形印章，重配色（近腿取他最亮的裤色与靴色，远腿压到最暗），近侧手臂前后摆。
正面：_fb 的印章画法。背面：近腿始终亮、远腿始终暗；远脚着地行第 55 行（待机原画第 54 行），不拉长到 57。
背面支撑腿用带褶线的站姿印章 I（每条腿 1～2 道深色褶线、膝下高光、踝口/靴口细节，远脚脚尖朝外错 1）。
"""

from __future__ import annotations

import numpy as np

from . import _fb
from ._lib import BASE, OUT, side_all

SLUG = "pietro"
PP = {
    "#": OUT,
    "a": (89, 95, 56),
    "b": (89, 95, 56),
    "c": (63, 71, 45),
    "e": (42, 49, 30),
    "f": (25, 26, 15),
    "h": (121, 46, 20),
    "m": (111, 50, 23),
    "n": (98, 41, 18),
    "d": (74, 33, 16),
    "i": (50, 20, 9),
    "j": (40, 16, 7),
}


# ---------- 侧面 ----------
def _legmask(I):
    m = np.zeros((66, 66), bool)
    m[46:, 19:36] = True
    m[47:, 36] = True
    return m


def _legmask_r(I):  # 右向（翻成朝左后）：第 46 行有手，挎包垂到第 50 行，都留给上半身
    m = np.zeros((66, 66), bool)
    m[47:, 19:35] = True
    m[51:, 35:38] = True
    return m


SIDE = dict(
    seam=46,
    X0=19,
    lx=(19, 36),
    legmask=_legmask,
    ST=dict(BASE),
    PAL=PP,
    armbox=(31, 36, 36, 45),
    pivot=37,
    dark_k=0.55,
)
SIDE_R = dict(SIDE, legmask=_legmask_r)
ARM_WALK = [1, 1, 0, -1, -1, 0]  # 手臂错位（像素，正＝向后）
ARM_RUN = [2, 1, -1, -2, -1, 1]

# ---------- 背面（3/4 背身）：左腿远（第 0 列＝第 24 列），右腿近（第 0 列＝第 24 列） ----------
# fmt: off
PBL = {}  # 远腿：着地行第 55 行
PBL["S"] = (47, [" #abbc#", " #abbc#", " #abbc#", " #abbc#", " #hmnd#", " #hmnd#", " #mmnd#", " #mmn##", " #####"])
PBL["M"] = (47, [" #abbc#", "#aabbc#", "#aabbc#", " #hmnd#", " #hmnd#", " #hhmn#", " #####"])
PBL["P"] = (47, ["#aabbc#", "#aabbc#", " ##hmnd#", "  #hhmn#", "  #####"])
PBL["Q"] = (47, ["#aabbc#", " ##hmnd#", "  #hhmn#", "  #####"])
PBL["F"] = (48, [" #abbc#", " #abbc#", " #abbc#", " #hmnd#", " #hmnd#", " #mmnd#", " #mmn##", " #####"])
PBL["T"] = (48, [" #abbc#", " #abbc#", " #hmnd#", " #mmnd#", " #hhmn#", " #hhmn#", " #####"])
PBL["I"] = (47, [" #eGef#", " #Geef#", " #efef#", " #feGf#", " #BiBj#", " #iijj#", " #iBij#", "#iiij##", "######"])
PBR = {}  # 近腿
PBR["S"] = (47, ["       abbbbcc#", "       abbbbcc#", "      #aabbbcc#", "      ###abbcc#", "        #hmmnd#", "        #hmmnd#",
                 "        #mmnnd#", "        #hmmnd#", "        #mmnn##", "        ######", "          ###"])
PBR["M"] = (47, ["       abbbbcc#", "       abbbbccc#", "      #aabbbcc#", "      ###hmmnd#", "        #hmmnd#", "        #mmnnd#",
                 "        #hhmmn#", "        #hhmmn#", "        ######"])
PBR["P"] = (47, ["       abbbbcc#", "       abbbbccc#", "      #aabbbbcc#", "      ##hmmnd##", "       #hmmnd#", "       #hhmmn#",
                 "       #hhmmn#", "       ######"])
PBR["Q"] = (47, ["       abbbbcc#", "       abbbbccc#", "      ##hmmnd##", "       #hmmnd#", "       #hhmmn#", "       #hhmmn#",
                 "       ######"])
PBR["F"] = (48, PBR["S"][1][1:])
PBR["T"] = (48, ["       abbbbcc#", "      #aabbbcc#", "      ###abbcc#", "        #hmmnd#", "        #hmmnd#", "        #mmnnd#",
                 "        #hhmmn#", "        #hhmmn#", "        ######"])
PBR["I"] = (47, ["       oabbecc#", "       abobecr#", "      #aabebcc#", "      ###aebcc#", "        #hVmnd#", "        #hmmnd#",
                 "        #mjjnd#", "        #hmmnd#", "        #mmnn##", "        ######", "          ###"])
# 正面：左腿第 0 列＝第 24 列；右腿是左腿关于第 33 列的镜像（第 0 列＝第 33 列）
PF = {}
PF["S"] = (47, ["  #abbbbc#", "  #abbbbc#", "  #abbbbc#", "  #aabbcc#", "  ##abc##", "   #hmn#", "   #hmn#", "   #mmn#", "   #mnd#",
                "  ##mn##", "  ####"])
PF["M"] = (47, ["  #abbbbc#", " #aabbbbc#", " #aabbbbc#", "  #aabbcc#", "  ###hmn##", "    #hmn#", "    #mmn#", "    #hmn#", "    #####"])
PF["P"] = (47, ["  #abbbbc#", " #aabbbbc#", " #aaabbbc#", "  ###hmn##", "    #hmn#", "    #hmm#", "    #####"])
PF["Q"] = (47, ["  #abbbbc#", " #aabbbbc#", "  ###hmn##", "    #hmn#", "    #hmm#", "    #####"])
PF["F"] = (48, ["  #abbbbc#", "  #abbbbc#", "  #aabbcc#", "  ##abc##", "   #hmn#", "   #hmn#", "   #mmn#", "   #mmn#", "  #hhmn#",
                "  ######"])
PF["T"] = (48, ["  #abbbbc#", "  #abbbbc#", "  #aabbcc#", "  ##abc##", "   #hmn#", "   #mmn#", "   #mmn#", "   #mnd#", "   #####"])
# fmt: on
# 暗腿的靴子比侧面远腿亮一档；I 印章的新字母都取自他的待机帧：G 远腿裤子高光，B 远靴高光，o 橄榄，r 灰绿，V 近靴高光
PPD = dict(PP, i=(74, 33, 16), j=(50, 20, 9))
UP = dict(
    legs=[(47, 48, 25, 37), (49, 65, 0, 65)],
    ST={"L": PBL, "R": PBR},
    X0={"L": 24, "R": 24},
    PAL=dict(
        PPD,
        G=(63, 71, 45),
        B=(98, 41, 18),
        o=(92, 79, 50),
        r=(56, 54, 37),
        V=(136, 54, 24),
    ),
    armL=dict(part=[], side="l"),
    armR=dict(
        part=[(41, 44, 36, 41), (45, 45, 37, 41), (46, 47, 38, 41), (48, 48, 38, 40)],
        side="r",
    ),
    mode="nearR",
    far="L",
)
DOWN = dict(
    legs=[(47, 50, 26, 36), (51, 51, 26, 38), (52, 65, 0, 65)],
    ST=_fb.both(PF, 10),
    X0={"L": 24, "R": 33},
    PAL=PPD,
    armL=dict(
        part=[(40, 42, 22, 26), (43, 44, 23, 26), (45, 46, 24, 27), (47, 47, 25, 25)],
        side="l",
    ),
    armR=dict(part=[(40, 42, 40, 44)], side="r", under="below"),
    mode="front",
)


def build(idle, folds=True):
    """idle：方向 → 原待机帧。返回 "<动作>/<方向>" → 帧列表（含改过的正背面 idle）。"""
    s = side_all(idle["left"], idle["right"], SIDE, SIDE_R, ARM_WALK, ARM_RUN)
    fb = _fb.build_fb(idle["down"], idle["up"], {"down": DOWN, "up": UP})
    s.update({k: v for k, v in fb.items() if k.endswith("/down")})
    s.update(_fb.build_back_folds(idle["up"], UP, folds))
    s["idle/left"] = [idle["left"]]
    s["idle/right"] = [idle["right"]]
    return s
