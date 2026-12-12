"""按人脸关键点统一重出头像 face_156（face_crop.py 的规则），并更新各人物 manifest 的 assets.face。

用法：python3 tools/art/refit_faces.py [--check]
- 读 art_source/characters/face_landmarks.json（tools/art/face_landmarks.py 生成）；源图 SHA 与记录不符的报错跳过。
- 源图先把 alpha<=4 归零（与各导出脚本一致），再按关键点取框；只改 face_156.png 与 manifest 的 assets.face，
  bust_512 不动。manifest 里旧的 face_center_px、face_in_upper_third 等按旧框算的字段删去，换成新框下的
  eyes_px、mouth_px、nose_px。
- --check：只核对现有 face_156.png 是否与按规则重出的一致，不写文件。
- --only <slug> ...：只处理这些人物（新增单个立绘时用，不必解开所有人物的源图包）。
"""

from __future__ import annotations

import argparse
import hashlib
import io
import json
import sys
from pathlib import Path

from PIL import Image, ImageFilter

sys.path.insert(0, str(Path(__file__).resolve().parent))
import defringe as defringe_mod  # noqa: E402
import face_crop  # noqa: E402

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "art_source"))
import source_packs  # noqa: E402  源图在 art_source/_packs 的包里，用到时解包

REPO = Path(__file__).resolve().parents[2]
PORTRAITS = REPO / "content/art/shared/portraits"
LANDMARKS = REPO / "art_source/characters/face_landmarks.json"
STALE = ("face_center_px", "face_in_upper_third", "eyes_px", "canvas")


def clean(
    im: Image.Image, defringe: int | None = None, decon: bool = False
) -> Image.Image:
    """alpha<=4 归零；manifest 带 defringe_alpha 时（导出脚本写入，去浅色光晕）同样去掉低于阈值的边，内收 1 像素、羽化 0.8 像素；
    另带 defringe_decontaminate 时改为外缘去色（defringe.py，与导出脚本一致）。"""
    im = im.convert("RGBA")
    a = im.getchannel("A").point(lambda v: 0 if v <= 4 else v)
    if defringe and decon:
        im.putalpha(a)
        return defringe_mod.decontaminate(im, defringe)
    if defringe:
        a = (
            a.point(lambda v: 255 if v >= defringe else 0)
            .filter(ImageFilter.MinFilter(3))
            .filter(ImageFilter.GaussianBlur(0.8))
        )
    im.putalpha(a)
    return im


def png_bytes(im: Image.Image) -> bytes:
    buf = io.BytesIO()
    im.save(buf, format="PNG", optimize=True)
    return buf.getvalue()


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--check", action="store_true")
    ap.add_argument("--only", nargs="+", help="只处理这些人物目录")
    a = ap.parse_args()
    marks = json.loads(LANDMARKS.read_text(encoding="utf-8"))
    bad = 0
    for slug, lm in sorted(marks.items()):
        if a.only and slug not in a.only:
            continue
        d = PORTRAITS / slug
        mf = d / "manifest.json"
        src = REPO / lm["source"]
        source_packs.ensure(src)
        if not mf.is_file() or not src.is_file():
            print("缺文件", slug)
            bad += 1
            continue
        if hashlib.sha256(src.read_bytes()).hexdigest() != lm["source_sha256"]:
            print("源图 SHA 不符，需重跑 face_landmarks.py", slug)
            bad += 1
            continue
        meta = json.loads(mf.read_text(encoding="utf-8"))
        defringe = meta.get("defringe_alpha")
        face, info = face_crop.render(
            clean(Image.open(src), defringe, bool(meta.get("defringe_decontaminate"))),
            lm,
        )
        data = png_bytes(face)
        target = d / "face_156.png"
        if a.check:
            if not target.is_file() or target.read_bytes() != data:
                print("与规则不一致", slug)
                bad += 1
            continue
        target.write_bytes(data)
        m = json.loads(mf.read_text(encoding="utf-8"))
        asset = m.setdefault("assets", {}).setdefault("face", {})
        for key in STALE:
            asset.pop(key, None)
        asset |= {
            "file": "face_156.png",
            "size": [face_crop.SIZE, face_crop.SIZE],
            "mode": "RGBA",
            "format": "RGBA PNG",
            "sha256": hashlib.sha256(data).hexdigest(),
            "alpha_bbox": list(face.getbbox() or (0, 0, 0, 0)),
            "anchor_px": [face_crop.SIZE / 2, face_crop.SIZE],
            **info,
            "landmarks": {
                "file": "art_source/characters/face_landmarks.json",
                "detector": lm["detector"],
            },
        }
        mf.write_text(
            json.dumps(m, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
        )
    n = len(a.only) if a.only else len(marks)
    print(("核对" if a.check else "重出"), n, "张，问题", bad)
    return 1 if bad else 0


if __name__ == "__main__":
    raise SystemExit(main())
