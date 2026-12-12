# ruff: noqa: E741
"""阿里（ali）：黄色灯笼裤、深棕布鞋；背面是 3/4 背身（左腿远、右腿近）。

侧面：按若昂第八版的腿形手绘——灯笼裤保持体积、踝口收束、布鞋清楚可辨；远腿压暗（k=0.58）。
正面、背面：_fb 的印章画法（裤管鼓、踝口收束、鞋深棕成块），对侧摆臂。背面近腿始终亮、远腿始终暗，
远脚着地行第 54 行（与待机原画相同）；支撑腿用带褶线的站姿印章 I。
"""

from __future__ import annotations

from . import _fb
from ._lib import OUT, side_all

SLUG = "ali"
PAL = {
    "#": OUT,
    "a": (208, 140, 31),
    "b": (190, 125, 32),
    "c": (151, 98, 28),
    "e": (131, 88, 30),
    "f": (109, 59, 22),
    "h": (109, 59, 22),
    "m": (88, 42, 17),
    "n": (71, 29, 11),
    "d": (71, 29, 11),
    "i": (71, 29, 11),
    "j": (71, 29, 11),
}
# fmt: off
ST = {}  # 侧面（朝左）
ST["fwd"] = (0, ["         #aaabbc#", "        #aaabbbc#", "       #aaabbbc#", "      #aaabbbc#", "     #aaabbbcc#", "     #aabbbcc#",
                 "     ##abbcc##", "   ###hmmn##", "  #hhmmmnnd#", "  #mmmmnndd#", "   ########"])
ST["back"] = (0, ["           #abbbcc#", "            #abbbcc#", "             #abbbcc#", "              #abbbcc#",
                  "              #abbbccc#", "               #abbccc#", "               ##bbcc##", "               #hmmn#",
                  "              #hmmnnd#", "              #mmnnd#", "               ####"])
ST["trail"] = (0, ["          #aabbbc#", "           #abbbcc#", "            #bbbcc##", "            #bbcc#mn#",
                   "             ##cchmnd#", "              ##mmnnd#", "               #mnnd#", "                ###"])
ST["swing"] = (0, ["         #aaabbc#", "         #aaabbc#", "        #aaabbbc#", "        #aaabbcc#", "        #aabbbcc#",
                   "        ##abbcc##", "        #hmmmn#", "       #hmmmnnd#", "       ########"])
ST["knee"] = (0, ["        #aaabbc#", "       #aaabbbc#", "      #aaabbbc##", "      #aabbbc#", "      #aabbcc#", "      ##abbc##",
                  "      #hmmmn#", "     #hmmmnnd#", "     ########"])
ST["kick"] = (0, ["          #aabbbc#", "           #abbbcc##", "            #bbcc#mn#", "            ##cchmmnd#",
                  "              ##mnnd#", "               ####"])
# fmt: on
SIDE = dict(
    seam=47, clip_top=47, X0=19, lx=(18, 45), ST=ST, PAL=PAL, armbox=None, dark_k=0.58
)
SIDE_R = dict(SIDE, X0=21)

# ---------- 正面：左腿第 0 列＝第 24 列；右腿＝左腿镜像（第 0 列＝第 33 列）。中间垂下的腰带布留在身体层 ----------
# fmt: off
AF = {}
AF["S"] = (46, ["  #aabbc", "  #aabbc", " #aaabbc", " #aaabbc", " #aaabbc", "  #aabc#", "  ##bc##", "   #hmn#", "   #hmn#", "  #hmmn#",
                "  ######", "   ###"])
AF["M"] = (46, ["  #aabbc", " #aaabbc", "#aaaabbc", "#aaaabbc", " #aaabbc", "  ##abc#", "   #hmn#", "   #hmn#", "   #hhm#", "   #####"])
AF["P"] = (46, ["  #aabbc", " #aaabbc", "#aaaabbc", "#aaaabbc", " ##aabc##", "    #hmn#", "    #hhm#", "    #####"])
AF["Q"] = (46, ["  #aabbc", "#aaaabbc", "#aaaabbc", " ##aabc##", "    #hmn#", "    #hhm#", "    #####"])
AF["F"] = (47, ["  #aabbc", " #aaabbc", " #aaabbc", " #aaabbc", "  #aabc#", "  ##bc##", "   #hmn#", "   #hmn#", "  #hmmn#", "  ######",
                "   ###"])
AF["T"] = (47, ["  #aabbc", " #aaabbc", " #aaabbc", "  #aabc#", "  ##bc##", "   #hmn#", "   #hmn#", "   #hmn#", "   #####"])
# ---------- 背面（3/4 背身）：两腿第 0 列＝第 24 列 ----------
AL = {}  # 远腿（左）
AL["S"] = (47, ["  #aabbc", "  #aabbc", "  #aabc#", "  ##bc##", "  #hmmn#", "  #hmmn#", "  #hmmn#", "  ######"])
AL["M"] = (47, [" #aaabbc", " #aaabbc", "  ##bc##", "  #hmmn#", "  #hhmn#", "  ######"])
AL["P"] = (47, ["  #aabbc", "  ##abc##", "   #hhmn#", "   ######"])
AL["Q"] = AL["P"]
AL["F"] = (48, ["  #aabbc", "  #aabc#", "  ##bc##", "  #hmmn#", "  #hmmn#", "  #hmmn#", "  ######"])
AL["T"] = (48, ["  #aabbc", "  ##bc##", "  #hmmn#", "  #hhmn#", "  #hhmn#", "  ######"])
AL["I"] = (47, ["  #eEeff", "  #Eefef", "  #efee#", "  ##YW##", "  #Ciij#", "  #iiij#", " #iiiij#", " #######"])
AR = {}  # 近腿（右）
AR["S"] = (47, ["       aaabbbcc#", "       aaabbbcc#", "      #aabbcc#", "       #aabbc#", "       #aabbc#", "       ##abc##",
                "        #hmn#", "        #hmn#", "       #hhmn#", "       ######", "        ###"])
AR["M"] = (47, ["       aaabbbcc#", "       aaabbbcc#", "      #aaabbcc#", "      #aaabbc#", "       ##abc##", "        #hmn#",
                "        #hhm#", "        #hhm#", "        #####"])
AR["P"] = (47, ["       aaabbbcc#", "      #aaabbcc#", "      #aaabbc#", "      ###abc##", "       #hhm#", "       #hhm#",
                "       #####"])
AR["Q"] = (47, ["       aaabbbcc#", "      #aaabbc#", "      ###abc##", "       #hhm#", "       #hhm#", "       #####"])
AR["F"] = (48, AR["S"][1][1:])
AR["T"] = (48, ["       aaabbbcc#", "      #aabbcc#", "       #aabbc#", "       ##abc##", "        #hmn#", "        #hhm#",
                "        #hhm#", "        #####"])
AR["I"] = (47, ["       aLabebcc#", "       aaabbfcc#", "      #aabfcc#", "       #afbbc#", "       #aLbec#", "       ##YWc##",
                "        #Cmn#", "        #hmn#", "       #hhmn#", "       ######", "        ###"])
# fmt: on
# 暗腿的鞋比侧面远腿亮一档（侧面最暗档和轮廓色分不开）；
# I 印章的新字母：E 远腿裤子高光，L 近腿最亮黄，Y W 踝口浅色（原画就有），C 鞋面高光
PALA = dict(PAL, i=(88, 42, 17), j=(71, 29, 11))
DOWN = dict(
    legs=[
        (46, 50, 0, 30),
        (46, 50, 35, 65),
        (51, 51, 0, 31),
        (51, 51, 35, 65),
        (52, 65, 0, 65),
    ],
    ST=_fb.both(AF, 9),
    X0={"L": 24, "R": 33},
    PAL=PALA,
    armL=dict(part=[(38, 38, 24, 24), (39, 42, 24, 26), (43, 43, 24, 25)], side="l"),
    armR=dict(part=[(39, 43, 39, 42), (44, 44, 39, 41)], side="r"),
    mode="front",
)
UP = dict(
    legs=[(47, 48, 24, 35), (49, 49, 24, 36), (50, 65, 0, 65)],
    ST={"L": AL, "R": AR},
    X0={"L": 24, "R": 24},
    PAL=dict(
        PALA,
        E=(151, 98, 28),
        L=(215, 151, 35),
        Y=(209, 154, 60),
        W=(164, 140, 92),
        C=(123, 63, 23),
    ),
    armL=dict(part=[], side="l"),
    armR=dict(part=[(40, 42, 35, 39), (43, 44, 36, 39)], side="r", under="below"),
    mode="nearR",
    far="L",
)


def build(idle, folds=True):
    """idle：方向 → 原待机帧。返回 "<动作>/<方向>" → 帧列表（含改过的正背面 idle）。"""
    zero = [0] * 6
    s = side_all(idle["left"], idle["right"], SIDE, SIDE_R, zero, zero)
    fb = _fb.build_fb(idle["down"], idle["up"], {"down": DOWN, "up": UP})
    s.update({k: v for k, v in fb.items() if k.endswith("/down")})
    s.update(_fb.build_back_folds(idle["up"], UP, folds))
    s["idle/left"] = [idle["left"]]
    s["idle/right"] = [idle["right"]]
    return s
