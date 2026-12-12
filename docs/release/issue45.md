# #45 Mobile 渲染器首次启动异常：复现记录与 Windows 交接

## 原记录

- 来源：#45 与 `docs/validation/m3-0.md`。
- 环境：Windows，RTX 4090，Vulkan 1.4.351。
- 对象：冻结的独立 HD-2D 原型 `hd2d_spike.exe`。
- 过程：先跑一次 Forward+ 冒烟，再第一次用 `--rendering-method mobile` 启动同一个程序。
- 现象：
  - 引擎还没写出启动信息就退出，日志为空，退出码 `0xc000041d`；
  - Windows 应用事件 1000 记录同一进程 `0xc0000005`，模块 `hd2d_spike.exe`，偏移 `0x29aa856`。
- 之后：独立复跑通过；Codex-R1 又复跑 6 次（Forward+ 1 次、Mobile 5 次），全部通过。
- 根因未知。

正式工程的桌面导出用 Forward+，`rendering_method.mobile` 只对 Android/iOS 生效（#329 已加守护测试）。所以 #45 只影响将来的移动版，也影响用户在桌面上手动加 `--rendering-method mobile` 启动的情况。

## 推测

“先 Forward+、第一次 Mobile 崩溃、之后复跑都通过”，最可疑的是 **Mobile 渲染管线第一次编译着色器**，也就是着色器缓存为冷的情况。后续复跑都已经有了缓存。因此复现时每一轮都要先清空本游戏的着色器缓存。

## macOS 本机复现（2026-10-21）：未复现

- 程序：main `c378c41e` 加 #395、#404 的发布导出包（`NewKoukai2.app`，未签名、没有做签名副本），直接运行包内的可执行文件。
- 脚本：`tools/export/issue45_repro.sh`。
  - 开始前把已有的 `shader_cache` 改名备份，每轮只删本脚本生成的缓存，结束后恢复原样。
  - 每轮的顺序：冷缓存下 Forward+ 1 次 → Mobile 连跑 3 次；再清一次缓存，直接 Mobile 1 次。
- 结果：5 轮共 25 次启动，再加脚本定稿后复核 1 轮 5 次，**全部退出 0 并出现 `NK2_SMOKE_TITLE_READY`，日志里没有 ERROR**。
  - Forward+ 的日志：`Metal 4.0 - Forward+ - Apple M4 (Apple9)`；
  - Mobile 的日志：`Metal 4.0 - Forward Mobile - Apple M4 (Apple9)`，说明确实切到了 Mobile 渲染器；
  - 耗时：Forward+ 3.0–3.7 秒，Mobile 2.6–3.2 秒。
- macOS 用的是 Metal，与原问题的 Vulkan 驱动路径不同，所以这次“未复现”不能排除 Windows 上的问题。

## Windows 脚本自检（2026-10-21）

- 本线经 `ssh win` 把脚本拷到 `E:/NewKoukai2-tools/issue45/`，先用 PowerShell 5.1 做语法解析，0 处错误。
  - 脚本需保存为带 BOM 的 UTF-8；不带 BOM 时，5.1 会把中文注释按本地编码读错，报 4 处解析错误。
- 再用线 4 早先的 Windows 发布导出包（`E:/NewKoukai2-tools/line4-export/`）跑 1 轮：
  - 冷缓存下 Forward+ 1 次、Mobile 3 次、冷缓存直接 Mobile 1 次，**5/5 退出 0 并出现标题就绪**；
  - Forward+ 的日志：`Vulkan 1.4.351 - Forward+ - RTX 4090`；Mobile 的日志：`Vulkan 1.4.351 - Forward Mobile - RTX 4090`；
  - 耗时：Forward+ 4.0 秒，Mobile 3.4–3.6 秒。
- 这只是验证脚本本身能用，不算正式复现。正式复现按下节跑 vulkan、d3d12 各 10 轮。

## Windows 复现步骤（交 Windows 服务器上的会话执行）

**准备**
1. 在 Windows 上从最新 main 完整构建内容。
2. 发布导出：

```powershell
python tools/export_game.py --project . --godot <godot.exe> --preset "Windows Desktop" --output E:\NewKoukai2-tools\issue45\NewKoukai2.exe --release --check-art
```

3. 也可以用 macOS 导出的 `NewKoukai2.exe` 和 `.pck`。拷过去后要核对两端 SHA256 一致。
4. 想拿到带符号的调用栈，就额外导出一份调试包（不加 `--release`），并在启动参数里加 `--verbose`。

**运行脚本**（窗口会放到屏幕外，不打扰桌面）：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tools\export\issue45_repro.ps1 -Exe E:\NewKoukai2-tools\issue45\NewKoukai2.exe -Out E:\NewKoukai2-tools\issue45\vulkan -Rounds 10
```

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tools\export\issue45_repro.ps1 -Exe E:\NewKoukai2-tools\issue45\NewKoukai2.exe -Out E:\NewKoukai2-tools\issue45\d3d12 -Rounds 10 -Drivers d3d12
```

**脚本做什么**
- 每轮先删除本游戏的着色器缓存 `%APPDATA%\Godot\app_userdata\NewKoukai2\shader_cache`。不碰显卡驱动的缓存，也不碰其他程序。
- 每轮依次启动：Forward+ 1 次 → Mobile 3 次 → 再清一次缓存 → 直接 Mobile 1 次。
- 每次启动都记录退出码、是否出现标题就绪、耗时、日志字节数、渲染器行，以及同一时段的应用崩溃事件（1000 号，按 `NewKoukai2` 过滤）。
- 结果写进 `summary.csv`，末尾按组合打印失败次数。

**判读**
- 某次退出码为 `0xc000041d` 或 `0xc0000005`，或者日志为 0 字节，就算复现。复现时要保留：
  - 对应的 `.log`；
  - 1000 号事件全文（模块名、偏移）；
  - `%LOCALAPPDATA%\CrashDumps` 或 WER 报告目录（`%ProgramData%\Microsoft\Windows\WER\ReportArchive`）里的转储。
- 冷缓存下 Vulkan 10 轮、D3D12 10 轮都没复现，就在 #45 记“正式工程 Windows 导出未复现”。是否关闭由主导决定。用户已决定移动版排在正式版之后，#45 可延到移动版阶段处理。
- 还可以加一组“全新用户目录”的对照：整体改名 `%APPDATA%\Godot\app_userdata\NewKoukai2`，跑完再改回来，模拟玩家第一次安装。这一步会影响该机器上的存档，执行前先确认那台机器上没有要保留的存档。
