# 未签名发布包的打开说明

用户 2026-10-21 决定首发不签名、不公证；2026-12-09 修订为 macOS 正式版签名并公证（正式出包时做）、Windows 不签名。本说明现在用于 Windows 版和 macOS 候选包。玩家第一次打开时 macOS Gatekeeper 和 Windows SmartScreen 会拦截，需要放行一次。

## 随包说明

- 文本放在 `tools/export/how_to_open/macos.txt`、`windows.txt`，写给玩家看。
- `tools/export_game.py` 完整导出桌面预设后，把对应平台的一份复制到产物旁，文件名 `how-to-open.txt`（与 `licenses/` 同级）。移动预设不附。
- 守护：`tools/tests/test_export_game.py::test_desktop_exports_ship_how_to_open_unsigned_app`。
- 打包分发时（zip 或 dmg）要把 `how-to-open.txt` 和应用放在同一层，玩家一解压就能看到。

## 要点

**macOS**

1. 先试“系统设置 → 隐私与安全性 → 仍要打开”。macOS 15 起按住 Control 点按再“打开”的老办法不再放行，只能走系统设置。
2. 提示“已损坏，应移到废纸篓”时，是下载带的隔离属性加上导出包里模板签名的封印已失效（见 [export-smoke.md](export-smoke.md) macOS 一节）。这时系统设置里不会出现“仍要打开”，要在终端执行 `xattr -dr com.apple.quarantine <应用路径>`。
3. 这条命令只去掉本应用的下载标记，不改系统安全设置，也不是改签名。

**Windows**

1. SmartScreen 蓝色窗口点“更多信息 → 仍要运行”。
2. 解压前在压缩包属性里勾“解除锁定”可以少一次拦截。
3. 个别杀毒软件会隔离未签名的新程序，需要玩家手动恢复并加入信任。

## 未验证

- 两个平台“从网上下载 → 解压 → 首次打开”的完整路径都还没在干净环境里走过，是实机用例 [ACC-X-DEVICE-C12](device-matrix.md)。macOS 上第 2 条“已损坏”提示是按封印失效推断的，实测后按实际提示更新文本。
- 以后若改为签名发布，删掉随包说明，或改成只写存档位置。签名所需材料见 [desktop.md](desktop.md) 第四节。
