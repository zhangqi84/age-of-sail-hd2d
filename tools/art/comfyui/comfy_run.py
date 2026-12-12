"""通过 ComfyUI HTTP API 批量生成美术素材，并逐张写来源记录。

用法：
    python3 tools/art/comfyui/comfy_run.py tools/art/comfyui/jobs/<作业文件>.json --out <输出目录>

作业文件格式见 tools/art/comfyui/README.md。脚本只用 Python 标准库。
每个作业只提交一次，失败直接报告，不自动重试（docs/art/characters.md “额度”）。

- Kitchen 加速（服务侧 2026-10-26 交付，用户同意启用）：默认在模型链的加载器（UNETLoader 或 LoRA）与下游之间插一个
  ModelAttentionBackend 节点，attention 取 "comfy kitchen attention"。实测 40 步快约 26–30%，显存不变；构图接近，但和
  PyTorch 注意力不是逐像素相同。用 --no-kitchen 回退（不插节点）。来源记录的 params.kitchen 记下用了哪一种。
- 提交前自检：每张提交前读服务器的模式状态文件（--status-cmd，默认经 ssh win 读
  D:/Qwen部署交接备份/model-switcher/media-status.json）。ready 为真、mode 为 image、未过期才提交，否则每 5 秒重读，
  最多等 --status-wait 秒后放弃本张。该文件每秒刷新、有效期 5 秒，只是建议性的，不是锁。--no-status-check 跳过自检。
"""

from __future__ import annotations

import argparse
import hashlib
import json
import shlex
import subprocess
import sys
import time
import urllib.parse
import urllib.request
import uuid
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[2]
DEFAULT_SERVER = "http://192.168.1.226:8188"
DEFAULT_STATUS_CMD = 'ssh -o ConnectTimeout=10 win type "D:\\Qwen部署交接备份\\model-switcher\\media-status.json"'
KITCHEN_ATTENTION = "comfy kitchen attention"
MODEL_LOADERS = ("UNETLoader", "LoraLoader", "LoraLoaderModelOnly")

# Qwen-image-2.1 默认参数；作业里的同名键会覆盖。
DEFAULTS = {
    "unet": "qwen-image-2.1-UC-fp8.safetensors",
    "clip": "qwen3vl_8b_int8_convrot.safetensors",
    "vae": "qwen_image_2.1_vae_bf16.safetensors",
    "negative": "",
    "width": 1024,
    "height": 1024,
    "steps": 40,
    "cfg": 1.0,
    "sampler": "euler",
    "scheduler": "simple",
}


def _http_json(url: str, payload: dict | None = None, timeout: float = 30.0) -> dict:
    data = None
    headers = {}
    if payload is not None:
        data = json.dumps(payload).encode("utf-8")
        headers["Content-Type"] = "application/json"
    request = urllib.request.Request(url, data=data, headers=headers)
    with urllib.request.urlopen(request, timeout=timeout) as response:
        return json.loads(response.read().decode("utf-8"))


def _fill(node: object, params: dict) -> object:
    """把整串为 "{{键}}" 的值替换成参数（保留数字类型）；其他字符串里的占位符按文本替换。"""
    if isinstance(node, dict):
        return {k: _fill(v, params) for k, v in node.items() if k != "_comment"}
    if isinstance(node, list):
        return [_fill(v, params) for v in node]
    if isinstance(node, str):
        if node.startswith("{{") and node.endswith("}}") and node.count("{{") == 1:
            key = node[2:-2]
            if key not in params:
                raise KeyError(f"作业缺少参数：{key}")
            return params[key]
        for key, value in params.items():
            node = node.replace("{{" + key + "}}", str(value))
        return node
    return node


def add_kitchen(graph: dict) -> dict:
    """在模型链最后一个加载器（UNETLoader 或 LoRA）之后插 ModelAttentionBackend，把它下游的模型输入改接到新节点。"""
    loaders = {
        k for k, node in graph.items() if node.get("class_type") in MODEL_LOADERS
    }
    tails = [
        k
        for k in loaders
        if not any(
            other.get("class_type") in MODEL_LOADERS
            and other["inputs"].get("model") == [k, 0]
            for other in graph.values()
        )
    ]
    for tail in tails:
        node_id = f"kitchen_{tail}"
        for node in graph.values():
            for key, value in node.get("inputs", {}).items():
                if value == [tail, 0] and key == "model":
                    node["inputs"][key] = [node_id, 0]
        graph[node_id] = {
            "class_type": "ModelAttentionBackend",
            "inputs": {"model": [tail, 0], "attention": KITCHEN_ATTENTION},
        }
    return graph


# media-status.json 停更（2026-11-10 起服务器上的状态写入服务停了）：valid_until 过期超过这么久就视为停更，
# 改读 media-active.json（模式切换脚本写的 {"mode": ..., "time": ...}），mode=image 即放行并打印提示；与 h3_kitchen 一致
STATUS_STALE_S = 600
MEDIA_ACTIVE_CMD = [
    "ssh",
    "-o",
    "ConnectTimeout=10",
    "win",
    'powershell.exe -NoProfile -Command "Get-Content -Raw -Encoding UTF8 '
    "'D:\\Qwen部署交接备份\\model-switcher\\media-active.json'\"",
]


def media_active() -> dict:
    out = subprocess.run(
        MEDIA_ACTIVE_CMD, capture_output=True, timeout=30, check=True
    ).stdout
    return json.loads(out.decode("utf-8-sig"))


def wait_ready(status_cmd: str, max_wait: float) -> None:
    """读服务器模式状态文件，ready、image 模式、未过期才返回；否则每 5 秒重读，超时抛错。
    状态文件停更（过期超过 STATUS_STALE_S 秒）时改看 media-active.json，mode=image 即返回。"""
    deadline = time.time() + max_wait
    last = ""
    while True:
        try:
            out = subprocess.run(
                shlex.split(status_cmd), capture_output=True, timeout=30, check=True
            ).stdout
            status = json.loads(out.decode("utf-8-sig"))
            valid_until = float(status.get("valid_until", 0))
            fresh = time.time() <= valid_until + 2.0  # 留 2 秒时钟差
            if status.get("ready") and status.get("mode") == "image" and fresh:
                return
            last = f"ready={status.get('ready')} mode={status.get('mode')} reason={status.get('reason')} 新鲜={fresh}"
            if time.time() - valid_until > STATUS_STALE_S:
                active = media_active()
                print(
                    f"[提示] media-status.json 已过期 {(time.time() - valid_until) / 3600:.1f} 小时，"
                    f"改看 media-active.json：{active}",
                    flush=True,
                )
                if active.get("mode") == "image":
                    return
                last = f"media-status.json 停更，media-active.json 为 {active}"
        except (subprocess.SubprocessError, OSError, ValueError) as error:
            last = f"读不到状态文件：{error}"
        if time.time() >= deadline:
            raise RuntimeError(f"服务器未就绪，放弃提交（{last}）")
        print(f"[等待] 服务器未就绪：{last}", flush=True)
        time.sleep(5)


def build_prompt(workflow_name: str, params: dict) -> dict:
    template = json.loads(
        (HERE / "workflows" / workflow_name).read_text(encoding="utf-8")
    )
    return _fill(template, params)


def upload_reference(server: str, path: Path) -> tuple[str, str]:
    """上传参考图到 ComfyUI input 目录，返回 (服务器上的文件名, SHA256)。"""
    blob = path.read_bytes()
    digest = hashlib.sha256(blob).hexdigest()
    name = f"nk2_ref_{digest[:16]}{path.suffix.lower()}"
    boundary = uuid.uuid4().hex
    body = b"".join(
        [
            f'--{boundary}\r\nContent-Disposition: form-data; name="overwrite"\r\n\r\ntrue\r\n'.encode(),
            f'--{boundary}\r\nContent-Disposition: form-data; name="image"; filename="{name}"\r\n'
            "Content-Type: application/octet-stream\r\n\r\n".encode(),
            blob,
            f"\r\n--{boundary}--\r\n".encode(),
        ]
    )
    request = urllib.request.Request(
        f"{server}/upload/image",
        data=body,
        headers={"Content-Type": f"multipart/form-data; boundary={boundary}"},
    )
    with urllib.request.urlopen(request, timeout=60) as response:
        return json.loads(response.read().decode("utf-8"))["name"], digest


def attach_references(server: str, graph: dict, refs: list[str]) -> list[dict]:
    """把参考图接到 TextEncodeQwenImage21 的 images.image_N 输入（点号形式，嵌套形式会被忽略）。"""
    encoder = next(
        node for node in graph.values() if node["class_type"] == "TextEncodeQwenImage21"
    )
    vae_id = next(
        key for key, node in graph.items() if node["class_type"] == "VAELoader"
    )
    encoder["inputs"]["vae"] = [vae_id, 0]
    used = []
    for index, ref in enumerate(refs, start=1):
        # 参考图不限来源：原版图像及其派生物也可以（用户 2026-10-19 取消限制，2026-10-26 要求彻底删除）。
        # 相对路径按仓库根解析；仓库外的图（如本机原版数据目录）只记文件名与 SHA，不把本机路径写进来源记录。
        path = (REPO / ref).resolve()
        if not path.is_file():
            raise ValueError(f"参考图不存在：{ref}")
        recorded = (
            path.relative_to(REPO).as_posix() if REPO in path.parents else path.name
        )
        server_name, digest = upload_reference(server, path)
        node_id = f"ref{index}"
        graph[node_id] = {"class_type": "LoadImage", "inputs": {"image": server_name}}
        encoder["inputs"][f"images.image_{index}"] = [node_id, 0]
        used.append(
            {"file": recorded, "sha256": digest, "external": REPO not in path.parents}
        )
    return used


def run_job(
    server: str,
    job: dict,
    defaults: dict,
    out_dir: Path,
    poll: float,
    kitchen: bool = True,
    status_cmd: str = "",
    status_wait: float = 600.0,
) -> dict:
    params = {
        k: v
        for k, v in {**DEFAULTS, **defaults, **job.get("params", {})}.items()
        if not k.startswith("_")
    }
    params.pop("workflow", None)
    refs = params.pop("refs", [])
    params.setdefault("prefix", f"nk2/{job['id']}")
    prompt_parts = [params.pop("style", ""), params["prompt"]]
    params["prompt"] = " ".join(p.strip() for p in prompt_parts if p and p.strip())
    workflow_name = job.get("workflow", defaults.get("workflow", "qwen21_t2i.api.json"))
    graph = build_prompt(workflow_name, params)
    references = attach_references(server, graph, refs) if refs else []
    if kitchen:
        add_kitchen(graph)
    if status_cmd:
        wait_ready(status_cmd, status_wait)

    client_id = uuid.uuid4().hex
    queued = _http_json(f"{server}/prompt", {"prompt": graph, "client_id": client_id})
    if queued.get("node_errors"):
        raise RuntimeError(f"{job['id']}：工作流校验失败 {queued['node_errors']}")
    prompt_id = queued["prompt_id"]
    started = time.time()
    print(f"[提交] {job['id']} prompt_id={prompt_id}", flush=True)

    while True:
        history = _http_json(f"{server}/history/{prompt_id}")
        if prompt_id in history:
            entry = history[prompt_id]
            status = entry.get("status", {})
            if status.get("status_str") == "error":
                raise RuntimeError(
                    f"{job['id']}：生成失败 {json.dumps(status.get('messages'), ensure_ascii=False)[:800]}"
                )
            if status.get("completed"):
                break
        time.sleep(poll)
    elapsed = round(time.time() - started, 1)

    images = []
    for node_output in entry["outputs"].values():
        images.extend(node_output.get("images", []))
    if not images:
        raise RuntimeError(f"{job['id']}：没有输出图像")

    out_dir.mkdir(parents=True, exist_ok=True)
    files = []
    for index, image in enumerate(images):
        query = urllib.parse.urlencode(
            {
                "filename": image["filename"],
                "subfolder": image.get("subfolder", ""),
                "type": image.get("type", "output"),
            }
        )
        with urllib.request.urlopen(f"{server}/view?{query}", timeout=120) as response:
            blob = response.read()
        suffix = f"_{index}" if len(images) > 1 else ""
        name = f"{job['id']}_s{params['seed']}{suffix}.png"
        (out_dir / name).write_bytes(blob)
        files.append({"file": name, "sha256": hashlib.sha256(blob).hexdigest()})

    record = {
        "id": job["id"],
        "workflow": workflow_name,
        "references": references,
        "params": {
            **{k: v for k, v in params.items() if k != "prefix"},
            "kitchen": KITCHEN_ATTENTION if kitchen else "pytorch",
        },
        "prompt_id": prompt_id,
        "elapsed_s": elapsed,
        "outputs": files,
        "comfyui": defaults.get("_comfyui_version", ""),
        "generated_at": time.strftime("%Y-%m-%dT%H:%M:%S%z"),
    }
    (out_dir / f"{job['id']}_s{params['seed']}.json").write_text(
        json.dumps(record, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )
    print(
        f"[完成] {job['id']} {elapsed}s → {', '.join(f['file'] for f in files)}",
        flush=True,
    )
    return record


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("jobs", type=Path, help="作业文件（JSON）")
    parser.add_argument("--out", type=Path, required=True, help="输出目录")
    parser.add_argument("--server", default=DEFAULT_SERVER)
    parser.add_argument("--only", nargs="*", help="只跑指定 id 的作业")
    parser.add_argument("--poll", type=float, default=2.0, help="轮询间隔（秒）")
    parser.add_argument(
        "--kitchen",
        action=argparse.BooleanOptionalAction,
        default=True,
        help="插 Kitchen 注意力节点（默认开；--no-kitchen 回退 PyTorch 注意力）",
    )
    parser.add_argument(
        "--status-cmd", default=DEFAULT_STATUS_CMD, help="读服务器模式状态文件的命令"
    )
    parser.add_argument(
        "--status-check",
        action=argparse.BooleanOptionalAction,
        default=True,
        help="提交前自检服务器就绪（默认开）",
    )
    parser.add_argument(
        "--status-wait", type=float, default=600.0, help="自检最多等多少秒"
    )
    args = parser.parse_args()

    spec = json.loads(args.jobs.read_text(encoding="utf-8"))
    defaults = dict(spec.get("defaults", {}))
    stats = _http_json(f"{args.server}/system_stats")
    defaults["_comfyui_version"] = stats["system"]["comfyui_version"]

    failures = 0
    records = []
    for job in spec["jobs"]:
        if args.only and job["id"] not in args.only:
            continue
        try:
            records.append(
                run_job(
                    args.server,
                    job,
                    defaults,
                    args.out,
                    args.poll,
                    kitchen=args.kitchen,
                    status_cmd=args.status_cmd if args.status_check else "",
                    status_wait=args.status_wait,
                )
            )
        except Exception as error:  # 逐个报告，不重试
            failures += 1
            print(f"[失败] {job['id']}：{error}", file=sys.stderr, flush=True)
    print(f"共 {len(records)} 张成功，{failures} 张失败")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
