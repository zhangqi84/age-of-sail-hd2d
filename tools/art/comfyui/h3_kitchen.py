"""MiniMax H3 图生视频的公共开关：Kitchen 注意力、提交前的服务器状态检查、显存最低剩余（主导 2026-10-26）。

- Kitchen：在 UNETLoader 后面插 ModelAttentionBackend（"comfy kitchen attention"，INT8 量化注意力），
  服务侧实测 960×544 快约 31%；1344×768 单挑会话 2026-10-26 试测（若昂 attack_1、20 步、首尾帧、同一种子）：
  PyTorch 140.4 / 140.4 秒，Kitchen 90.2 / 90.2 秒（省 36%），显存最低剩余 465–497 MiB、未 OOM，画面与钉脚、刀光自检无差异，
  所以两档都默认开。各脚本 --kitchen on|off 可强制。显存余量小，必须单任务串行，GPU 上不能有别的负载。
- 提交前读服务器 media-status.json：ready 为 true、mode 为 video、未过期（以服务器时钟比 valid_until）才提交。
  状态文件停更（2026-11-10 实测停在一天前的 strata，主导认可回退）：timestamp 比服务器当前时间早 STATUS_STALE_S 秒以上时，
  改读同目录的 media-active.json（模式切换脚本写的当前模式），mode 为 video 才提交，并打印提示。
"""

from __future__ import annotations

import json
import subprocess

from comfy_run import DEFAULT_SERVER, _http_json

MEDIA_STATUS = r"D:\Qwen部署交接备份\model-switcher\media-status.json"
MEDIA_ACTIVE = r"D:\Qwen部署交接备份\model-switcher\media-active.json"
STATUS_STALE_S = 600  # media-status.json 超过这么久没更新就视为停更
SSH_HOST = "win"
DEFAULT = {
    (960, 544): True,
    (1344, 768): True,
}  # 画幅 → 缺省是否开 Kitchen；未列出的画幅不开


def kitchen_for(width: int, height: int, force: bool | None = None) -> bool:
    return DEFAULT.get((width, height), False) if force is None else force


def kitchen_flag(argv: list[str]) -> bool | None:
    """从命令行取出 --kitchen on|off（原地删掉这两项），没给返回 None。"""
    if "--kitchen" not in argv:
        return None
    i = argv.index("--kitchen")
    on = argv[i + 1] == "on"
    del argv[i : i + 2]
    return on


def use_kitchen(graph: dict, on: bool, unet: str = "unet") -> dict:
    """on 为真时插入 Kitchen 注意力节点，并把所有引用 unet 输出的节点改接到它。"""
    if not on:
        return graph
    for node in graph.values():
        for key, val in node["inputs"].items():
            if val == [unet, 0]:
                node["inputs"][key] = ["attn", 0]
    graph["attn"] = {
        "class_type": "ModelAttentionBackend",
        "inputs": {"model": [unet, 0], "attention": "comfy kitchen attention"},
    }
    return graph


def media_status() -> dict:
    """读服务器上的 media-status.json，附上服务器当前时间 server_now（秒）。"""
    ps = (
        f"$s = Get-Content -Raw -Encoding UTF8 '{MEDIA_STATUS}' | ConvertFrom-Json; "
        "$s | Add-Member -NotePropertyName server_now -NotePropertyValue ([DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds() / 1000.0); "
        "$s | ConvertTo-Json -Depth 4 -Compress"
    )
    out = subprocess.run(
        ["ssh", SSH_HOST, f'powershell.exe -NoProfile -Command "{ps}"'],
        capture_output=True,
        timeout=60,
        check=True,
    )
    return json.loads(out.stdout.decode("utf-8"))


def media_active() -> dict:
    """读服务器上的 media-active.json（{"mode": ..., "time": ...}）。"""
    out = subprocess.run(
        [
            "ssh",
            SSH_HOST,
            f"powershell.exe -NoProfile -Command \"Get-Content -Raw -Encoding UTF8 '{MEDIA_ACTIVE}'\"",
        ],
        capture_output=True,
        timeout=60,
        check=True,
    )
    return json.loads(out.stdout.decode("utf-8"))


def require_video_ready() -> None:
    """不满足 ready、mode=video、未过期就抛错，不提交；media-status.json 停更时回退看 media-active.json。"""
    s = media_status()
    if s.get("server_now", 0) - s.get("timestamp", 0) > STATUS_STALE_S:
        a = media_active()
        age = s.get("server_now", 0) - s.get("timestamp", 0)
        print(
            f"[提示] media-status.json 已 {age / 3600:.1f} 小时未更新，改看 media-active.json：{a}",
            flush=True,
        )
        if a.get("mode") != "video":
            raise RuntimeError(f"服务器不是视频模式（media-active.json）：{a}")
        return
    if (
        not s.get("ready")
        or s.get("mode") != "video"
        or s.get("server_now", 0) > s.get("valid_until", 0)
    ):
        raise RuntimeError(
            f"服务器未就绪：ready={s.get('ready')} mode={s.get('mode')} reason={s.get('reason')}"
        )


def vram_free_mib(server: str = DEFAULT_SERVER) -> int:
    dev = _http_json(f"{server}/system_stats")["devices"][0]
    return int(dev["vram_free"] // (1 << 20))
