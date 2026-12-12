"""调用 PixelLab animate-with-text-v3：以一张起始帧加动作描述生成动画帧（#284 城市 NPC 走路）。

用法：python3 tools/art/pixellab/animate.py <起始帧 png> <输出目录> --action "<动作>" [--frames 8] [--seed 0] [--last <结束帧 png>]
- 密钥从 ~/.config/pixellab/token 读取（只在本机，不进仓库，不打印）；
- 起始帧最大 256×256，来源不限（原版图像也可以，用户 2026-10-26）；
- 输出 frame_000.png 起，另写 request.json（不含密钥）记录参数与作业号。
"""

from __future__ import annotations

import argparse
import base64
import json
import time
import urllib.request
from pathlib import Path

API = "https://api.pixellab.ai/v2"


def call(path: str, payload: dict | None = None) -> dict:
    token = (Path.home() / ".config/pixellab/token").read_text().strip()
    req = urllib.request.Request(
        API + path,
        data=json.dumps(payload).encode() if payload is not None else None,
        headers={
            "Authorization": f"Bearer {token}",
            "Content-Type": "application/json",
        },
    )
    with urllib.request.urlopen(req, timeout=120) as r:
        return json.loads(r.read().decode())


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("first")
    ap.add_argument("out")
    ap.add_argument("--action", required=True)
    ap.add_argument("--frames", type=int, default=8)
    ap.add_argument("--seed", type=int, default=0)
    ap.add_argument("--last", help="结束帧（与起始帧相同即生成首尾闭合的循环）")
    a = ap.parse_args()
    out = Path(a.out)
    out.mkdir(parents=True, exist_ok=True)
    payload = {
        "first_frame": {
            "type": "base64",
            "base64": base64.b64encode(Path(a.first).read_bytes()).decode(),
            "format": "png",
        },
        "action": a.action,
        "frame_count": a.frames,
        "seed": a.seed,
        "no_background": True,
    }
    if a.last:
        payload["last_frame"] = {
            "type": "base64",
            "base64": base64.b64encode(Path(a.last).read_bytes()).decode(),
            "format": "png",
        }
    job = call("/animate-with-text-v3", payload)
    jid = job.get("background_job_id") or job.get("job_id") or job.get("id")
    record = {
        "endpoint": "/animate-with-text-v3",
        "first_frame": a.first,
        "last_frame": a.last,
        "action": a.action,
        "frame_count": a.frames,
        "seed": a.seed,
        "job": jid,
    }
    while True:
        time.sleep(4)
        r = call(f"/background-jobs/{jid}")
        if r.get("status") == "completed":
            break
        if r.get("status") == "failed":
            raise SystemExit(
                f"失败：{json.dumps(r.get('last_response'), ensure_ascii=False)[:500]}"
            )
    imgs = r["last_response"]["images"]
    for i, im in enumerate(imgs):
        b64 = im["base64"] if isinstance(im, dict) else im
        (out / f"frame_{i:03d}.png").write_bytes(base64.b64decode(b64))
    record["images"] = len(imgs)
    (out / "request.json").write_text(
        json.dumps(record, ensure_ascii=False, indent=2) + "\n"
    )
    print(f"{len(imgs)} 帧 → {out}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
