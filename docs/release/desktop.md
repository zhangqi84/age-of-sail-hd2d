# 桌面版发布工程（Windows、macOS）

#326 线 4。移动版排在正式版之后（2026-10-19 用户决定），本文只覆盖 Windows 与 macOS。

## 一、版本号与图标

- **唯一版本号**：`project.godot` 的 `application/config/version`（当前 `0.5.0`，正式版前由用户定）。Windows 预设的 `application/file_version`、`application/product_version` 和 macOS 预设的 `application/short_version`、`application/version` 都留空，Godot 导出时取该值。
- **图标**：正式图标（APP-19，2026-10-24 用户选定 A 黄铜罗盘徽章）由 `art_source/ui/app_icon/export_icon.py` 从同一张源图导出：
  - `project.godot` 的 `application/config/icon` 指向母版 `res://game/ui/icon/app_icon.png`（1024×1024 透明底，留 6% 边）；
  - Windows 预设 `application/icon` 指向 `app_icon.ico`（16–256 七档），macOS 预设指向 `app_icon.icns`（16–1024，含 @2x）；
  - `art_source/ui/app_icon/png/` 下另存 16–1024 各档 PNG，供安装包与商店页使用。
- **启动画面**：`application/boot_splash/image` 指向 `game/ui/icon/boot_splash.png`（1920×1080，深色底中央放简体标题 logo），`bg_color` 与底色一致。启动画面在读语言设置之前显示，只放一版。
- `tools/tests/test_desktop_release_config.py` 守护以上约定。

## 二、渲染器（#45）

- 正式工程：`renderer/rendering_method="forward_plus"`，只有 `rendering_method.mobile="mobile"` 一条平台覆盖，而且只对 Android、iOS 生效。
- 因此 Windows、macOS 桌面导出走 Forward+，不走 Mobile 渲染器。
- #45 是冻结的独立 HD-2D 原型在命令行强制 `--rendering-method mobile` 时出现的一次首启崩溃，之后 6 次复跑都通过。它不影响正式工程的桌面导出。
- 守护：上述测试断言桌面平台没有被覆盖成 mobile。移动版开工时，需要在真机上重新验证 Mobile 渲染器。
- 不退到 OpenGL（DEC-RENDER-FALLBACK，2026-10-23）：`rendering_device/fallback_to_opengl3.windows=false`、`.macos=false`。引擎默认会在 Vulkan/D3D12/Metal 都不可用时改用 Compatibility，桌面版关掉这条，改为报错退出；守护 `test_desktop_does_not_fall_back_to_opengl`。

## 三、导出预设现状

游戏名 2026-11-18 由用户改定为“大航海时代Ⅱ RE”（繁体“大航海時代Ⅱ RE”，罗马数字Ⅱ后接一个半角空格；此前 10-21 定的是“新航海时代2”）：玩家看得到的窗口标题、应用名、版本资源和标题菜单都改；存档目录（`use_custom_user_dir`，`custom_user_dir_name` 固定为 `Godot/app_userdata/NewKoukai2`，与改名前 Godot 默认目录相同）、包标识和导出文件名（`NewKoukai2.app`、`NewKoukai2.exe`、`.pck`）保留，旧存档不受影响。

macOS 包内的可执行文件和数据包随 `config/name` 变为 `Contents/MacOS/大航海时代Ⅱ RE`、`Contents/Resources/大航海时代Ⅱ RE.pck`；外层仍是 `NewKoukai2.app`。脚本要从 `Info.plist` 的 `CFBundleExecutable` 取可执行文件名，不能写死；名字里有半角空格，命令行和脚本里的路径一律加引号。

| 项 | Windows Desktop | macOS |
|---|---|---|
| 架构 | x86_64 | universal |
| 显示名 | 产品名、文件说明“大航海时代Ⅱ RE” | 显示名“大航海时代Ⅱ RE”（取 `config/name_localized`；包内文件名取 `config/name`＝NewKoukai2） |
| 标识 | 不变 | `org.newkoukai2.game`，分类 Games，高分屏开 |
| 存档目录 | `%APPDATA%/Godot/app_userdata/NewKoukai2` | `~/Library/Application Support/Godot/app_userdata/NewKoukai2` |
| 数据包 | `include_filter` 含 `data/*`（#328 起另含 `THIRD_PARTY_LICENSES.txt`）、字库等；`exclude_filter` 排除 tests、tools、docs、prototypes、addons | 同左 |
| 许可文件 | #328 起，`tools/export_game.py` 完整导出后在产物旁写 `licenses/` | 同左 |
| 签名 | `codesign/enable=false` | `codesign/codesign=0`，`notarization/notarization=0` |

## 四、签名与公证所需材料（待用户提供，本线不碰签名设置）

**macOS**（不签名、不公证的包会被 Gatekeeper 拦截，玩家按 [unsigned-apps.md](unsigned-apps.md) 放行）：

1. Apple Developer Program 账号（个人或组织）及 Team ID。
2. “Developer ID Application” 证书和私钥（.p12 及其密码），或已装入本机钥匙串的身份名称。
3. 公证凭据，二选一：
   - App Store Connect API 密钥（Issuer ID、Key ID、.p8 文件）；
   - Apple ID 加 App 专用密码。
4. 确认 bundle identifier（当前 `org.newkoukai2.game`）。
5. 确认版权字符串。
6. 决定是否启用 Hardened Runtime 的例外项。纯 GDScript 工程一般不需要。

**Windows**（不签名会触发 SmartScreen 提示）：

1. 代码签名证书（OV 或 EV）。EV 需要硬件令牌或云签名服务。
2. 时间戳服务器地址。
3. 签名工具：`signtool`（Windows SDK）或 `osslsigncode`，以及在哪台机器上签名。

这些材料都不进仓库。预设里的证书路径、密码等字段由用户在本机填写，或改用环境变量 `GODOT_MACOS_*`、`GODOT_WINDOWS_*`。

## 五、尚未做

- ~~实际导出模板安装、完整 .exe/.app 导出、冒烟~~：已于 2026-10-19 完成，见 [export-smoke.md](export-smoke.md)；统一步骤见 [build.md](build.md)。
- 签名与公证：用户 2026-10-21 决定首发不签名，随包附打开说明（[unsigned-apps.md](unsigned-apps.md)）。2026-12-09 修订：macOS 正式版用用户本机的开发者证书签名并公证（正式出包时做），候选包只做临时签名；Windows 仍不签名，上面 Windows 的材料留给以后。
- 正式应用图标（等美术）。
