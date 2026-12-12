"""侧面（朝左）走、跑帧：上半身与佩剑取自待机帧固定不动，腿换成逐像素手绘的姿态印章，近腿亮、远腿暗。

朝右的帧把右向待机帧左右翻转后套同一组印章再翻回去（保住右向自己的脸）。印章是若昂的腿，
其他主角按同样的格式另画一组印章（腿的颜色见 pixels.PALETTE）。
"""

from __future__ import annotations

import numpy as np

from . import pixels

# 印章左缘所在列（画布 x）。
X0 = 18
# 腰线：这一行以下是腿。
WAIST = 46
# 远腿换暗色。
DARK = str.maketrans({"a": "e", "b": "e", "c": "f", "h": "n", "m": "d", "n": "d"})
# 姿态印章：名字 → (起始行, 字符图)。fwd 触地前腿、back 触地后腿（踮脚蹬地）、trail 后抬屈膝、
# swing 前摆离地、knee 跑步收腿、kick 跑步后踢；另有 stand 表示待机帧的原腿。
STAMPS = {
    "fwd": (
        47,
        [
            "         #aabbbc#",
            "        #aabbbc#",
            "       #aabbbc#",
            "      #aabbcc#",
            "     ##hbbcc#",
            "    #hmmmn##",
            "  ##hmmmnn#",
            " #hhmmmnnd#",
            " #mmmmnndd#",
            "  ###mnndd#",
            "     #####",
        ],
    ),
    "back": (
        47,
        [
            "           #abbcc#",
            "            #abbcc#",
            "             #abbcc#",
            "              #bbccc#",
            "              ##mnnd##",
            "               #mmnnd#",
            "               #mmnnd#",
            "              #hmnnd#",
            "             #hmmnd#",
            "             #mmnn#",
            "              ####",
        ],
    ),
    "trail": (
        46,
        [
            "          #aabbc#",
            "           #abbcc#",
            "            #bbcc##",
            "            #bcc#mn#",
            "             ##hmmnd#",
            "              #mmnnd#",
            "              #mnnd#",
            "               ###",
        ],
    ),
    "swing": (
        46,
        [
            "         #aabbc#",
            "         #aabbc#",
            "        #aabbc#",
            "        #abbcc#",
            "       ##hmmn##",
            "       #hmmnnd#",
            "        #mmnnd#",
            "       #hmmnd#",
            "      #hmmnnd#",
            "       ######",
        ],
    ),
    "knee": (
        46,
        [
            "        #aabbc#",
            "       #aabbcc#",
            "      #aabbc##",
            "      #hbbc#",
            "      #hmmn#",
            "       #mmnd#",
            "       #mnnd#",
            "      #hmnd#",
            "      #####",
        ],
    ),
    "kick": (
        46,
        [
            "          #aabbc#",
            "           #abbcc##",
            "            #bcc#mn#",
            "            ###hmmnd#",
            "              #mnnd#",
            "               ###",
        ],
    ),
}


# 走：每帧 (远腿, 近腿, 下沉像素)；下沉 1 的是触地帧。
WALK = [
    ("back", "fwd", 1),
    ("trail", "stand", 0),
    ("swing", "stand", 0),
    ("fwd", "back", 1),
    ("stand", "trail", 0),
    ("stand", "swing", 0),
]
WALK_ARMS = [1, 1, 0, -1, -1, 0]
# 跑：fwd、back 在不下沉的帧里整条腿上提 1 像素（腾空）。
RUN = [
    ("kick", "fwd", 1),
    ("swing", "stand", 0),
    ("knee", "back", 0),
    ("fwd", "kick", 1),
    ("stand", "swing", 0),
    ("back", "knee", 0),
]
RUN_ARMS = [2, 1, -1, -2, -1, 1]


def parts(idle: np.ndarray, sword_x: int) -> tuple[np.ndarray, np.ndarray, list[str]]:
    """拆待机帧：上半身（腰线以上）、腰线以下 sword_x 列往右的佩剑、待机腿的字符图。"""
    upper = idle.copy()
    upper[WAIST:] = 0
    sword = np.zeros_like(idle)
    sword[WAIST:, sword_x:] = idle[WAIST:, sword_x:]
    stand = pixels.to_text(idle, WAIST, 58, X0, sword_x + 1)
    stand = ["".join(" " if char == "." else char for char in row) for row in stand]
    return upper, sword, stand


def frames(
    idle: np.ndarray,
    poses: list[tuple[str, str, int]],
    arms: list[int],
    arm_box: tuple[int, int, int, int],
    lean: int = 0,
    sword_x: int = 35,
) -> list[np.ndarray]:
    """按 poses 逐帧拼：佩剑随下沉移动，先贴远腿再贴近腿，最后盖上（摆臂、下沉、前倾后的）上半身。"""
    upper, sword, stand = parts(idle, sword_x)
    out = []
    for (far, near, bob), arm in zip(poses, arms):
        canvas = np.roll(sword, bob, axis=0)
        for name, dark in ((far, True), (near, False)):
            y0, rows = (WAIST, stand) if name == "stand" else STAMPS[name]
            if name in ("fwd", "back") and bob == 0:
                y0 = WAIST
            if dark:
                rows = [row.translate(DARK) for row in rows]
            canvas = pixels.paint(canvas, rows, y0, X0)
        top = pixels.shear_arm(upper, arm_box, arm, 35)
        top = np.roll(top, bob, axis=0)
        if bob:
            top[:bob] = 0
        if lean:
            top = np.roll(top, lean, axis=1)
        solid = top[..., 3] > 0
        canvas[solid] = top[solid]
        out.append(canvas)
    return out
