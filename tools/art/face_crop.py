"""人物头像 face_156 的统一取框（用户 2026-10-26：头像大小、位置要一致，头发和下巴不能截断，五官居中、鼻子位置固定）。

按人脸关键点定框，不再按半身高度的固定比例：
- 尺子 F = √(眼嘴距 ÷ 0.36 × YuNet 人脸框高)：两种量的比值在 163 张里只差约 5%，取几何平均，减轻张嘴、
  胡子盖住嘴角、仰头的影响；没有框高时只用眼嘴距；
- 一般情况：方框边长 SIDE·F（1.7 倍脸高，头顶到下巴在框内，再留一点肩），鼻尖高度固定在框高 NOSE_Y 处；
- 高头饰（帽子、头巾、王冠、羽饰）：按“头饰顶”和“下巴”两点定框——边长至少放到能装下
  头饰顶（上留 TOP_PAD）到下巴以下 SHOULDER·F；框顶不低于头饰顶，此时鼻尖在框里会略低；
- 横向：按整个头的左右范围（head_span：头顶到嘴之间剪影的最左、最右，含头发、头饰）居中，侧脸也不偏（用户 10-26 定）；
- 框可以超出源图，超出部分透明，不把框推回画内；等比 LANCZOS 缩到 156 − 2·PAD，四边各留 PAD 像素。
- 碰左右框边的单张按 adjust（dx 平移、scale 放大）微调，见 fit_face_edges.py。
关键点由 tools/art/face_landmarks.py 检测后存在 art_source/characters/face_landmarks.json
（含 head_top 头顶、chin 下巴）。
"""

from __future__ import annotations

import math

from PIL import Image

SIDE = 1.7
NOSE_Y = 0.6
TOP_PAD = 0.04
SHOULDER = 0.22
EYE_MOUTH_PER_FACE = 0.36
PAD = 4
SIZE = 156


def face_box(lm: dict) -> list[int]:
    em = math.dist(lm["eye"], lm["mouth"]) / EYE_MOUTH_PER_FACE
    face = math.sqrt(em * lm["face_h"]) if lm.get("face_h") else em
    nx, ny = lm["nose"]
    chin = lm.get("chin") or lm["mouth"][1] + 0.55 * (lm["mouth"][1] - lm["eye"][1])
    top = lm.get("head_top", ny - face)
    span = (chin + SHOULDER * face - top) / (1 - TOP_PAD)
    adj = lm.get("adjust", {})  # fit_face_edges.py 写的单张微调
    side = max(SIDE * face, span) * adj.get("scale", 1.0)
    y0 = min(ny - side * NOSE_Y, top - side * TOP_PAD)
    # 整个头（含头发、头饰）左右居中
    cx = sum(lm["head_span"]) / 2 if lm.get("head_span") else nx
    cx += adj.get("dx", 0.0)
    x0 = cx - side * 0.5
    return [round(x0), round(y0), round(x0 + side), round(y0 + side)]


def render(im: Image.Image, lm: dict, size: int = SIZE) -> tuple[Image.Image, dict]:
    """返回 (头像 RGBA, 变换记录)。im 须已做 alpha 归零处理。"""
    box = face_box(lm)
    crop = im.crop(box)  # 超出源图的部分 Pillow 填 0（透明）
    inner = size - 2 * PAD
    canvas = Image.new("RGBA", (size, size))
    canvas.alpha_composite(crop.resize((inner, inner), Image.LANCZOS), (PAD, PAD))
    k = inner / (box[2] - box[0])

    def out(p):
        return [
            round(PAD + (p[0] - box[0]) * k, 1),
            round(PAD + (p[1] - box[1]) * k, 1),
        ]

    transform = {
        "input_crop_box_original_pixels": box,
        "scaled_size": [inner, inner],
        "destination_offset": [PAD, PAD],
        "filter": "Pillow_LANCZOS",
        "rotation": 0,
        "rule": f"face_crop.py：边长 {SIDE}×脸高（高头饰按头饰顶到下巴放大），横向按整个头的左右范围居中，鼻尖高度 {NOSE_Y}（高头饰时略低）",
    }
    marks = {
        "eyes_px": out(lm["eye"]),
        "mouth_px": out(lm["mouth"]),
        "nose_px": out(lm["nose"]),
    }
    return canvas, {"transform": transform, **marks}
