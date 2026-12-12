"""PixelLab v2 通用调用：发一次请求、等结果、存图，并记下这次实际扣了多少额度。

用法：python3 tools/art/pixellab/pl.py <接口，如 /map-objects> <参数 json 文件> <输出目录>
- 参数文件里写成 "@<路径>" 的字符串会换成 {"type": "base64", "base64": …, "format": "png"}（图片来源不限，原版图像也可以，用户 2026-10-26）；
- 异步任务按 background_job_id 轮询 /background-jobs；/map-objects 按 object_id 轮询 /map-objects/{id}；
- 输出 out_000.png 起，另写 request.json（参数里的图片只记相对仓库根的路径，不含密钥）和本次额度差；
- "@<路径>" 可写相对仓库根的路径；
- 密钥只从 ~/.config/pixellab/token 读取，不打印。
"""

from __future__ import annotations

import base64
import json
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

API = "https://api.pixellab.ai/v2"
REPO = Path(__file__).resolve().parents[3]


def call(path: str, payload: dict | None = None, raw: bool = False):
    token = (Path.home() / ".config/pixellab/token").read_text().strip()
    req = urllib.request.Request(
        path if path.startswith("http") else API + path,
        data=json.dumps(payload).encode() if payload is not None else None,
        headers={
            "Authorization": f"Bearer {token}",
            "Content-Type": "application/json",
        },
    )
    with urllib.request.urlopen(req, timeout=180) as r:
        body = r.read()
        return body if raw else json.loads(body.decode())


def balance() -> float:
    return float(call("/balance")["subscription"]["generations"])


def expand(v):
    if isinstance(v, str) and v.startswith("@"):
        path = Path(v[1:])
        return {
            "type": "base64",
            "base64": base64.b64encode(
                (path if path.is_absolute() else REPO / path).read_bytes()
            ).decode(),
            "format": "png",
        }
    if isinstance(v, dict):
        return {k: expand(x) for k, x in v.items()}
    if isinstance(v, list):
        return [expand(x) for x in v]
    return v


def rel_paths(v):
    """记录里的 "@<路径>" 一律写成相对仓库根的路径，不把本机绝对路径写进仓库。"""
    if isinstance(v, str) and v.startswith("@"):
        path = Path(v[1:]).resolve()
        return "@" + (
            str(path.relative_to(REPO)) if path.is_relative_to(REPO) else path.name
        )
    if isinstance(v, dict):
        return {k: rel_paths(x) for k, x in v.items()}
    if isinstance(v, list):
        return [rel_paths(x) for x in v]
    return v


def images_in(obj) -> list[bytes]:
    """从任务结果里找出所有 base64 图片。"""
    out: list[bytes] = []
    if isinstance(obj, dict):
        b = obj.get("base64")
        if isinstance(b, str) and len(b) > 100:
            out.append(base64.b64decode(b))
        for k, v in obj.items():
            if k != "base64":
                out += images_in(v)
    elif isinstance(obj, list):
        for v in obj:
            out += images_in(v)
    return out


def main() -> int:
    endpoint, params, outdir = sys.argv[1], Path(sys.argv[2]), Path(sys.argv[3])
    outdir.mkdir(parents=True, exist_ok=True)
    spec = json.loads(params.read_text())
    before = balance()
    try:
        job = call(endpoint, expand(spec))
    except urllib.error.HTTPError as e:
        raise SystemExit(f"请求失败 {e.code}：{e.read().decode()[:800]}")
    record = {
        "endpoint": endpoint,
        "params": rel_paths(spec),
        "response_keys": sorted(job),
    }
    imgs: list[bytes] = []
    if endpoint == "/map-objects":
        oid = job.get("object_id") or job.get("id")
        record["object_id"] = oid
        while True:
            time.sleep(5)
            try:
                meta = call(f"/map-objects/{oid}")
            except urllib.error.HTTPError as e:
                if e.code == 423:
                    continue
                raise SystemExit(f"生成失败 {e.code}：{e.read().decode()[:500]}")
            url = meta.get("download_url")
            if url:
                imgs = (
                    [call(url, raw=True)] if url.startswith("http") else images_in(meta)
                )
                break
            imgs = images_in(meta)
            if imgs:
                break
    else:
        jid = job.get("background_job_id") or job.get("job_id")
        record["job"] = jid
        if jid is None:
            imgs = images_in(job)
        else:
            t0 = time.time()
            while True:
                time.sleep(5)
                if time.time() - t0 > 300:
                    raise SystemExit(f"超时：作业 {jid} 5 分钟未完成")
                r = call(f"/background-jobs/{jid}")
                if r.get("status") == "completed":
                    imgs = images_in(r.get("last_response"))
                    break
                if r.get("status") == "failed":
                    raise SystemExit(
                        f"生成失败：{json.dumps(r.get('last_response'), ensure_ascii=False)[:500]}"
                    )
    for i, b in enumerate(imgs):
        (outdir / f"out_{i:03d}.png").write_bytes(b)
    time.sleep(2)
    record["cost"] = round(before - balance(), 2)
    record["images"] = len(imgs)
    (outdir / "request.json").write_text(
        json.dumps(record, ensure_ascii=False, indent=2) + "\n"
    )
    print(f"{len(imgs)} 张 → {outdir}，扣 {record['cost']} 次")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
