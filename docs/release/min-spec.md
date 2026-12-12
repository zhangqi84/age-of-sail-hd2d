# 桌面最低配置与渲染器回退

对应审计 RELEASE-X1。用户已定三项（登记在 [产品决策](../product-decisions.md)）：

- 渲染器回退选方案 A（DEC-RENDER-FALLBACK，2026-10-23，实施见 #497）；
- 桌面默认画质先优化高档再定（DEC-DESKTOP-QUALITY，2026-10-23）；
- 海上高档用 FXAA 代替 2× 多重采样，1440p 及以上关原生景深（DEC-SEA-HIGH-QUALITY，2026-10-24，实施见 #507）。

最低配置的具体数字仍待实机数据。

## 一、现状

- 10-22 调查时 `project.godot` 只设 `renderer/rendering_method="forward_plus"`（移动端覆盖为 mobile），没有设渲染驱动和回退项。Godot 4.7.2 的默认值（2026-10-22 在空工程里读出）：
  - `rendering_device/driver.windows = vulkan`，`fallback_to_d3d12 = true`：Windows 先用 Vulkan，不行再用 D3D12；
  - `driver.macos = metal`，`fallback_to_vulkan = true`：macOS 先用 Metal，不行再用 MoltenVK；
  - `fallback_to_opengl3 = true`：以上都不行时**自动退到 OpenGL 3（Compatibility）**。
  所以按默认值，在不支持 Vulkan / D3D12 / Metal 的机器上，发布包会以 Compatibility 启动并加载 HD-2D 视图，结果没人测过（可能黑屏、着色器报错或极慢）。#497 已按方案 A 关掉桌面的这一级回退，见第二节。
- 实测过的机器只有两台：Apple M4（macOS，Metal Forward+）和 RTX 4090（Windows，Vulkan Forward+）。macOS 包是 universal，但没在 Intel Mac 上跑过。
- [hd2d.md](../architecture/hd2d.md) 第 2 节规定 Compatibility 渲染器只提供忠实 2D；而发布包恒用 HD-2D、严格模式不读原版图像（DEC-ART-RELEASE），审计 M7-16 还要从发布包排除 classic 视图。所以**不支持 Vulkan / D3D12 / Metal 的机器上，发布包没有可用的画面路径**。
- 帧时间（Apple M4，HD 皮肤，开垂直同步，p50/p95 ms，详见 [perf.md](perf.md) 第五节）：
  - 10-23 线 6 实测：中、低档 1080p/1440p 全部舞台 60 FPS；高档海上 1080p 约 31 ms、1440p 约 38 ms，达不到 60 FPS。
  - 10-24 海图会话用同一夹具复测高档海上（#503 树扇区切块剔除 + #507 FXAA 与 1440p 关景深，都已合）：

    | 天气 | 1080p 高档 | 1440p 高档 |
    |---|---|---|
    | 白天 | 15.6 / 16.2 | 约 17.7 |
    | 夜晚 | 16.6 / 17.1 | 未测 |
    | 暴风 | 14.6 / 14.9 | 未测 |

    高档海上显存 1080p 346→288 MiB、1440p 501→384 MiB。
  - 海战、单挑：10-23 的高档数据被盖住的海上舞台拖累（#501 修），显存另有约 70 MiB 是海上区块贴图（#504 修），旧数字不作结论。
  - **10-24 线 6 补测（[perf.md](perf.md) 第六节，main `1e63efce`）**：
    - 1080p 三档全部舞台 60 FPS（高档海上夜晚 p50 17.1 ms，约 58 FPS）；
    - 1440p 低、中档全部舞台 60 FPS，高档只有海上不够：白天约 54、夜晚约 50、暴风约 54 FPS；
    - 显存超预算：1080p 高档海战 442、单挑 577 MiB；1440p 高档海上约 416、海战 668、单挑 906 MiB；中档海战、单挑也超过 256 MiB。
- 画质：偏好里新增了画质档位（M7-25，#495），`DesktopPlatformServices.device_tier()` 自 #640（DEC-DESKTOP-QUALITY）起按画面高度选默认档：≤1200 高档，>1200 中档，虚拟显卡与软件渲染低档。2026-10-28 海图会话 1440p 实测印证：高档海上白天 p50 21.2 ms、夜晚 24.5 ms，掉帧 9%～43%；中档所有舞台 p50 16.7 ms，掉帧 0%（nk2-review/logs/nav23/r17/fb_1440_{high,medium}.json）。

## 二、渲染器回退：三个方案

| 方案 | 做法 | 好处 | 代价 |
|---|---|---|---|
| **A. 不回退，明确报错（推荐首发）** | 项目设置关掉退到 OpenGL 的回退；不满足 Vulkan 1.x / D3D12 / Metal 时由引擎弹窗提示“显卡驱动不支持”后退出；在发布说明和 `how-to-open.txt` 写清显卡要求 | 不需要新画面路径；行为可预期，不会出现半残画面 | 老显卡、虚拟机、远程桌面玩不了 |
| B. 回退到 Compatibility，HD-2D 低档子集 | 允许回退；HD-2D 视图在 Compatibility 下关阴影、泛光、移轴，只画几何与公告板 | 覆盖面最大 | 线 1 要逐个视图在 GL 下验证着色器与性能；hd2d.md 第 2 节要改；工作量大 |
| C. 回退到 Compatibility，用忠实 2D | 发布包保留 classic 视图，只在回退时启用 | 现成代码 | 与 M7 完成标准“发布包不含忠实 2D”和 DEC-ART-RELEASE 冲突，需用户改决策 |

**用户 2026-10-23 选定 A**（B 留到正式版后视反馈再议）。实施情况：

1. ✅ #497：`project.godot` 设 `rendering_device/fallback_to_opengl3.windows=false`、`.macos=false`（Windows 上 D3D12 与 Vulkan 仍互为回退；移动端保持默认）；
2. ❌ 待做（随 Windows 实机恢复）：实测一次“强制不支持”时的提示：Windows 用 `--rendering-driver opengl3` 之外的办法模拟（如禁用显卡驱动的虚拟机），确认引擎弹窗文字可懂、进程退出码非 0；
3. 🟡 #497 已在 `how-to-open.txt` 写明显卡要求和不支持时的表现；最低配置数字定了再补。

## 三、最低配置：怎么定

先列草案，数字要用帧时间夹具在实机上补：

| 项 | Windows（草案） | macOS（草案） |
|---|---|---|
| 系统 | Windows 10 64 位（22H2）或 11 | macOS 13 Ventura 及以上 |
| 处理器 | 4 核 64 位 | Apple 芯片；Intel Mac 待测 |
| 显卡 | 支持 Vulkan 1.2 或 Direct3D 12 的独立显卡或较新的核显（待测：Intel Iris Xe、AMD Radeon 680M 一类） | Apple M1 及以上 |
| 内存 | 8 GB | 8 GB |
| 硬盘 | 2 GB 可用空间 | 2 GB 可用空间 |
| 推荐（60 FPS、1080p、中档） | 待 Windows 基准 | Apple M4 已实测达标；M1/M2 待测 |

定数据的办法（第 4 组夹具，本批加的 `--view=hd2d`、`--tier` 与 `scene_frame_bench.gd`）：

1. ~~在 M4 上跑 1080p、1440p × 低/中/高三档全舞台~~：2026-10-23 已跑，M4 能以中档 60 FPS 跑完全部舞台，高档不行；
2. Windows 恢复实机验收后，在 RTX 4090 与一台核显笔记本上跑同样的矩阵；
3. 以“1080p 低档全舞台 p95 ≤ 33 ms（30 FPS 底线）”为最低配置，以“1080p 高档 p95 ≤ 16.7 ms”为推荐配置——这两条门槛也需要用户认可；
4. 据此改 `device_tier()`：例如核显默认中档、软件渲染或虚拟显卡默认低档（`RenderingServer.get_video_adapter_type()` 可区分独显、核显、虚拟、CPU）。

## 四、决定与待决

已定（2026-10-23 用户，经主导转达）：

1. 渲染器回退：方案 A（DEC-RENDER-FALLBACK）。
2. 桌面默认画质：2026-10-23 先不改（仍为高档）；**2026-10-26 用户批准下面的提议**，`device_tier()` 已按此实现（不超过 1200 像素高默认高档、超过默认中档，虚拟显卡与软件渲染默认低档；核显暂不单独降档，因为 Apple 芯片的显卡也是集成显卡）。原文：`device_tier()` 先不改（仍为高档）。海图会话（海上）、线 5（海战）、线 1（单挑）先把高档降到 60 FPS 与显存预算内，线 6 补测后再定默认档位（DEC-DESKTOP-QUALITY）。
3. 海上高档：FXAA 代替 2× 多重采样（只改海上，城市、海战不变）；画面高度超过 1200 像素时关原生景深，1080p 保留（DEC-SEA-HIGH-QUALITY）。

补测（2026-10-24 已做，见 perf.md 第六节）：海上白天、夜晚、暴风与海战、单挑 × 1080p/1440p × 三档，含显存。事先定的提议规则：

- 若高档在 M4 上全部舞台 1080p p95 ≤ 16.7 ms、显存 ≤ 384 MiB：桌面默认保持高档，只在核显或虚拟显卡上降档（第三节第 4 条）；
- 若只有 1440p 或个别舞台超线：默认高档，帧率不达标的舞台在说明里写“1440p 建议中档”，或请用户决定默认中档。

结果落在第二种。线 6 提议：**画面高度不超过 1200 像素默认高档，超过 1200 默认中档**（与 #507 关景深的分界一致），核显与虚拟显卡另按第三节第 4 条降档。前提是海战、单挑高档显存降到预算内，或者桌面显存预算按实测改定。

仍待决：

1. 桌面各档显存预算是否沿用 384 / 256 MiB（默认档位已于 2026-10-26 定）；核显是否另行降档；
2. 最低配置的帧率门槛（上面第三节第 3 条）；
3. 是否要买或借一台核显 Windows 笔记本做最低配置实测（Windows 实机目前暂缓）。
