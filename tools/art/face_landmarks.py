"""检测人物立绘源图的人脸关键点，写 art_source/characters/face_landmarks.json（供 face_crop.py、refit_faces.py 用）。

用法：python3 tools/art/face_landmarks.py --model <face_detection_yunet_2023mar.onnx>
- 依赖 opencv-python-headless（≥4.8，带 cv2.FaceDetectorYN），不在仓库依赖里，跑之前单独装；模型是 OpenCV 官方
  opencv_zoo 的 YuNet（face_detection_yunet_2023mar.onnx，约 230 KB），只在本机，不入库。
- 范围：content/art/shared/portraits/ 下 portrait_*、generic_*、clerk_*、patron_* 四类目录（固定 KAO 头像、随机通用池、酒馆酒客（2026-11-19）、
  设施店员，店员 RC-165 起补头像），另加单挑引导陪练 old_sailor，按各自 manifest 的 source.file 读源图，透明底先垫 #c8c8cd 中灰再检测；多张脸取框面积最大的。
- 记录双眼中点、两嘴角中点、鼻尖、YuNet 人脸框高 face_h 与框底 chin（约下巴）、头顶 head_top（含头饰，按剪影）、整个头的左右范围 head_span（源图像素）与源图 SHA；YuNet 检不出的，用 MANUAL 里人工补的值（注明来源）。
- 源图换了（SHA 变了）要重跑。--only <前缀> 只检测这些目录（如 clerk_），其余条目原样保留，免得换了 OpenCV
  版本把已定稿的头像也挪动。
"""

from __future__ import annotations

import argparse
import hashlib
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "art_source"))
import source_packs  # noqa: E402  源图在 art_source/_packs 的包里，用到时解包

REPO = Path(__file__).resolve().parents[2]
PORTRAITS = REPO / "content/art/shared/portraits"
OUT = REPO / "art_source/characters/face_landmarks.json"
# YuNet 检不出（仰头大笑、眯眼）：2026-10-26 用 MediaPipe BlazeFace（blaze_face_short_range）的双眼、鼻尖、嘴中心补
MANUAL = {
    "portrait_109": {
        "eye": [424.2, 230.2],
        "mouth": [456.5, 294.1],
        "nose": [435.9, 266.2],
        "detector": "mediapipe_blaze_face_short_range（YuNet 未检出，人工采用）",
    },
    # 单挑引导陪练老水手：2026-11-11 美术本机无 YuNet，在 3 倍放大网格图上人工量取（双眼中点、鼻尖、两嘴角中点）
    "old_sailor": {
        "eye": [469.0, 148.0],
        "mouth": [465.0, 211.0],
        "nose": [472.0, 183.0],
        "detector": "人工标注（2026-11-11，3 倍网格图量取）",
    },
    # RC-351 欧洲王宫大臣：2026-11-21 本机 OpenCV 4.6 读不了 YuNet 2023mar 模型，在 3 倍放大网格图上人工量取
    "clerk_palace_minister_0": {
        "eye": [469.0, 202.5],
        "mouth": [465.0, 283.0],
        "nose": [458.0, 248.0],
        "detector": "人工标注（2026-11-21，3 倍网格图量取；本机 OpenCV 4.6 不支持 YuNet 2023mar）",
    },
    # RC-351 奥斯曼大维齐尔：同上，2 倍网格图量取（嘴被胡须遮住，取胡须下唇线中点）
    "clerk_palace_minister_2": {
        "eye": [466.0, 261.0],
        "mouth": [457.0, 330.0],
        "nose": [457.0, 302.0],
        "detector": "人工标注（2026-11-21，2 倍网格图量取；本机 OpenCV 4.6 不支持 YuNet 2023mar）",
    },
}


def head_top(im: Image.Image, rec: dict) -> int:
    """头顶（含帽子、头巾、王冠、羽饰）：鼻尖左右各 0.9 个眼嘴距 ÷ 0.36 的竖条里，剪影（alpha>32）最上一行。"""
    face = (rec["mouth"][1] - rec["eye"][1]) / 0.36
    x0 = max(0, int(rec["nose"][0] - 0.9 * face))
    x1 = min(im.width, int(rec["nose"][0] + 0.9 * face))
    a = np.array(im.getchannel("A"))[: int(rec["nose"][1]), x0:x1] > 32
    rows = np.where(a.any(1))[0]
    return int(rows[0]) if len(rows) else 0


def head_span(im: Image.Image, rec: dict) -> list[float]:
    """整个头的左右范围：头顶到嘴的各行里，剪影（alpha>32）在鼻尖左右各 0.9 个脸高窗口内的最左、最右
    （含头发、帽子、头巾，脖子以下的长发和肩不算）。"""
    face = (rec["mouth"][1] - rec["eye"][1]) / 0.36
    x0 = max(0, int(rec["nose"][0] - 0.9 * face))
    x1 = min(im.width, int(rec["nose"][0] + 0.9 * face))
    a = (
        np.array(im.getchannel("A"))[rec["head_top"] : int(rec["mouth"][1]) + 1, x0:x1]
        > 32
    )
    cols = np.where(a.any(0))[0]
    if not len(cols):
        return [rec["nose"][0], rec["nose"][0]]
    return [float(x0 + cols[0]), float(x0 + cols[-1])]


def sources(
    prefixes: tuple[str, ...] = (
        "portrait_",
        "generic_",
        "clerk_",
        "old_sailor",
        "patron_",
    ),
):
    for mf in sorted(PORTRAITS.glob("*/manifest.json")):
        slug = mf.parent.name
        if not slug.startswith(prefixes):
            continue
        m = json.loads(mf.read_text(encoding="utf-8"))
        source = m.get("source", {})
        base = (
            REPO if source.get("path_basis") == "repository_root" else mf.parent
        )  # 店员清单按仓库根写
        src = (base / source.get("file", "")).resolve()
        source_packs.ensure(src)
        if src.is_file():
            yield slug, src


def main() -> int:
    import cv2  # 只在检测时需要

    ap = argparse.ArgumentParser()
    ap.add_argument("--model", required=True, type=Path)
    ap.add_argument("--only", nargs="+", help="只检测这些前缀的目录，其余条目保留")
    a = ap.parse_args()
    det = cv2.FaceDetectorYN.create(str(a.model), "", (320, 320), 0.5, 0.3, 5)
    old = json.loads(OUT.read_text(encoding="utf-8")) if OUT.is_file() else {}
    only = tuple(a.only) if a.only else None
    result = {k: v for k, v in old.items() if not k.startswith(only)} if only else {}
    for slug, src in sources(only) if only else sources():
        im = Image.open(src).convert("RGBA")
        bg = Image.new("RGBA", im.size, (200, 200, 205, 255))
        bg.alpha_composite(im)
        bgr = cv2.cvtColor(np.array(bg.convert("RGB")), cv2.COLOR_RGB2BGR)
        det.setInputSize(im.size)
        _, faces = det.detect(bgr)
        rec = {
            "source": src.relative_to(REPO).as_posix(),
            "source_sha256": hashlib.sha256(src.read_bytes()).hexdigest(),
        }
        if faces is not None and len(faces):
            f = [float(v) for v in max(faces, key=lambda r: r[2] * r[3])]
            rec |= {
                "eye": [round((f[4] + f[6]) / 2, 1), round((f[5] + f[7]) / 2, 1)],
                "mouth": [round((f[10] + f[12]) / 2, 1), round((f[11] + f[13]) / 2, 1)],
                "nose": [round(f[8], 1), round(f[9], 1)],
                "face_h": round(f[3], 1),
                "chin": round(f[1] + f[3], 1),
                "detector": "opencv_yunet_2023mar",
                "score": round(f[14], 3),
            }
        elif slug in MANUAL:
            rec |= MANUAL[slug]
        else:
            print("未检出", slug)
            continue
        rec["head_top"] = head_top(im, rec)
        rec["head_span"] = head_span(im, rec)
        if "adjust" in old.get(slug, {}):  # fit_face_edges.py 的单张微调，重检时保留
            rec["adjust"] = old[slug]["adjust"]
        result[slug] = rec
    OUT.write_text(
        json.dumps(dict(sorted(result.items())), ensure_ascii=False, indent=1) + "\n",
        encoding="utf-8",
    )
    print(len(result), OUT.relative_to(REPO))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
