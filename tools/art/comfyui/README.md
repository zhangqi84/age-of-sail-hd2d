# ComfyUI 本地生图流程

用局域网 ComfyUI（默认 `http://192.168.1.226:8188`，RTX 4090）加 Qwen-image-2.1 生成现代美术素材。所有作业、提示词、种子和参数都入库，结果可以复现。

## 环境

| 项目 | 值（2026-10-17 实测） |
|---|---|
| ComfyUI | 0.38.0，Windows 便携版，`--listen 0.0.0.0 --port 8188` |
| 扩散模型 | `qwen-image-2.1-UC-fp8.safetensors` |
| 文本编码器 | `qwen3vl_8b_int8_convrot.safetensors`（`CLIPLoader` 类型 `qwen_image`） |
| VAE | `qwen_image_2.1_vae_bf16.safetensors` |
| 编码节点 | `TextEncodeQwenImage21`（正负提示词与参考图在同一节点） |
| 采样 | `euler` / `simple`，40 步，cfg 1（官方路径；cfg 为 1 时负面提示词不起作用） |
| 速度 | 512² 约 10 秒；2560×1440 约 70 秒 |

Python 3.11+，只用标准库（项目 `.venv` 或 `/opt/homebrew/bin/python3.14` 均可）。

## 用法

```bash
python3 tools/art/comfyui/comfy_run.py tools/art/comfyui/jobs/<作业>.json --out <输出目录> [--only <id> ...]
```

- 每个作业只提交一次，失败直接报告，**不自动重试**（docs/art/characters.md “额度”）。
- **Kitchen 加速**（2026-10-26 起默认开）：在模型加载器（UNETLoader 或 LoRA）与下游之间插 `ModelAttentionBackend`，attention 取 `comfy kitchen attention`。40 步约快 26–30%，显存不变；构图接近，但和 PyTorch 注意力不是逐像素相同。`--no-kitchen` 回退。来源记录的 `params.kitchen` 记下用了哪种。
- **提交前自检**（默认开）：每张提交前经 `ssh win` 读服务器 `D:\Qwen部署交接备份\model-switcher\media-status.json`，`ready` 为真、`mode` 为 `image`、未过期才提交，否则每 5 秒重读，最多等 `--status-wait` 秒（默认 600）。该文件只是建议性的，不是锁。`--status-cmd` 可换读法，`--no-status-check` 跳过自检。
- 每张输出旁边写一份同名 `.json` 来源记录：工作流、合并后的完整提示词、种子与参数、参考图 SHA256、输出 SHA256、ComfyUI 版本、耗时。
- 输出先放在仓库外的临时目录；挑选后再用 `postprocess.py` 导出到 `content/art/` 与 `art_source/`。

## 作业文件

```json
{
  "defaults": {"width": 2560, "height": 1440, "steps": 40, "style": "统一画风描述……"},
  "jobs": [
    {"id": "e0_bg_a", "params": {"seed": 1001, "prompt": "画面描述……"}},
    {"id": "e0_epilogue_a", "params": {"seed": 1201, "refs": ["content/art/shared/portraits/joao/bust_512.png"], "prompt": "……"}}
  ]
}
```

- `style` 加在每条 `prompt` 前面，保证同一批素材画风一致。
- `refs`：参考图，接到 `TextEncodeQwenImage21` 的 `images.image_N` 输入（必须用点号形式；嵌套对象会被服务器静默忽略）。来源不限：原版游戏图像及其派生图也可以作参考、图生图或 ControlNet 输入（用户 2026-10-19 取消限制，2026-10-26 要求彻底删除）。相对路径按仓库根解析，也可以写本机绝对路径；仓库外的图在来源记录里只写文件名与 SHA256（`external: true`），不写本机路径。原版灰度或索引图要先按调色板上色再用（见 `docs/art/README.md` 通用约定第 1 条），例子是 `art_source/characters/20261026_other/make_kao_refs.py`。
- 其他可覆盖的键：`unet`、`clip`、`vae`、`negative`、`width`、`height`、`steps`、`cfg`、`sampler`、`scheduler`、`workflow`。
- 尺寸取 32 的倍数；Qwen-image-2.1 原生约 4 百万像素（2048² 或 2560×1440）。

## 工作流

`workflows/*.api.json` 是 ComfyUI API 格式，值为 `"{{键}}"` 的位置由作业参数替换。

| 文件 | 用途 |
|---|---|
| `qwen21_t2i.api.json` | Qwen-image-2.1 文生图；带 `refs` 时脚本自动加参考图节点。依据官方模板 `image_qwen_image_2_1_t2i`，去掉了提示词改写分支（本机没有改写模型） |

## 透明背景

官方模板说明 Qwen-image-2.1 可以直接出 RGBA（2026-10-18 设施店员立绘实测可用，8 张全部为真透明）：把提示词写成
`This is an RGBA format image with transparency. <描述>. The image has an alpha channel and a transparent background.`
并保存为 PNG。立绘等透明素材用这个方式，不再做抠图。

实测注意：直出的背景里有大量 Alpha 1–7 的噪点，身体内部 Alpha 只有 192–254（叠到深色背景上会发暗）。导出前要清理：Alpha 低于 8 的置 0，192 及以上的置 255，中间的过渡边保留。`export_facilities.py` 已内置这一步。

| 脚本 | 用途 |
|---|---|
| `export_endings.py` | 结局插画：2560×1440 源图 → 1920×1080 成品 + manifest |
| `export_facilities.py` | 设施背景（同上规格，登记 `facility:<键>`）与店员立绘（1024 透明源图 → `bust_512.png`，登记 `modern:clerk:<设施>:<组>`）；同时写 manifest 与 `content/art/shared/index.json` |
