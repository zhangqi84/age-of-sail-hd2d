"""头像微调：头或头饰碰到 face_156 左右框边的，按单张调水平位置，必要时放大边长，写进 face_landmarks.json 的 adjust。

用法：python3 tools/art/fit_face_edges.py [--only <前缀> ...]（之后跑 refit_faces.py）
- --only 只重算这些前缀的条目（如 clerk_），其余条目的 adjust 原样保留。
- 头的左右范围：头顶（head_top）到嘴这几行里，剪影（alpha>32）在鼻尖左右各 2.0 个脸高窗口内的最左、最右
  （比 head_span 的窗口宽，能量到蓬发、宽檐帽）。
- 要求左右各留至少 MARGIN（占边长）的空：放得下就只平移（dx），放不下就把边长放大到刚好放下（scale），再居中。
- 结果是 {"dx": 源图像素, "scale": 倍数, "reason": …}，face_crop.face_box 读取；face_landmarks.py 重跑时保留 adjust。
"""

from __future__ import annotations

import json
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
import face_crop  # noqa: E402

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "art_source"))
import source_packs  # noqa: E402  源图在 art_source/_packs 的包里，用到时解包

REPO = Path(__file__).resolve().parents[2]
LANDMARKS = REPO / "art_source/characters/face_landmarks.json"
MARGIN = 0.035


def main() -> int:
    only = (
        tuple(sys.argv[sys.argv.index("--only") + 1 :])
        if "--only" in sys.argv
        else None
    )
    marks = json.loads(LANDMARKS.read_text(encoding="utf-8"))
    changed = 0
    for slug, lm in marks.items():
        if only and not slug.startswith(only):
            continue
        lm.pop("adjust", None)
        x0, _, x1, _ = face_crop.face_box(lm)
        side = x1 - x0
        face = math.dist(lm["eye"], lm["mouth"]) / face_crop.EYE_MOUTH_PER_FACE
        source_packs.ensure(REPO / lm["source"])
        im = Image.open(REPO / lm["source"])
        a = np.array(im.convert("RGBA").getchannel("A")) > 32
        w0 = max(0, int(lm["nose"][0] - 2.0 * face))
        w1 = min(a.shape[1], int(lm["nose"][0] + 2.0 * face))
        cols = np.where(a[lm["head_top"] : int(lm["mouth"][1]) + 1, w0:w1].any(0))[0]
        if not len(cols):
            continue
        left, right = w0 + cols[0], w0 + cols[-1]
        m = MARGIN * side
        if left >= x0 + m and right <= x1 - m:
            continue
        need = (right - left) + 2 * m
        scale = max(1.0, math.ceil(need / side * 100) / 100)
        dx = round((left + right) / 2 - (x0 + x1) / 2, 1)
        lm["adjust"] = {
            "dx": dx,
            "scale": scale,
            "reason": "头或头饰碰左右框边，按头的左右范围平移"
            + ("并放大" if scale > 1 else ""),
        }
        changed += 1
    LANDMARKS.write_text(
        json.dumps(marks, ensure_ascii=False, indent=1) + "\n", encoding="utf-8"
    )
    print("微调", changed, "张")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
