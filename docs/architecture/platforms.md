# 多平台

**主要平台：Windows、macOS、Android、iOS**（DEC-PLATFORMS）。Linux 由 Godot 顺带支持，不单独验收。

**备选平台：Nintendo Switch**，不进入主流程，见 §7。

原则：从第一行代码起就按四个主要平台的约束写。之后发布某个平台时，只做打包、平台服务接入和适配测试，不改规则层与流程层。

## 1. 各平台的前提

| 平台 | 导出方式 | 前提 |
|---|---|---|
| Windows、macOS | Godot 官方导出 | macOS 发布需 Apple 开发者账号签名与公证 |
| Android | Godot 官方导出（AAB/APK） | 签名密钥（不入仓库） |
| iOS | Godot 官方导出 Xcode 工程，在 macOS 上构建 | Apple 开发者账号 |

## 2. 技术约束（四个主要平台共同遵守）

| 编号 | 约束 | 原因 |
|---|---|---|
| P1 | 只用 GDScript，不用 C#、GDExtension 或原生插件；确需原生功能时必须先证明四个平台都有实现 | C# 与原生插件在移动端支持受限，是移植的主要障碍 |
| P2 | 渲染器按 [HD-2D 技术方案](hd2d.md) §2 配置：桌面 Forward+、移动端 Mobile；Compatibility 渲染器下按 HD-2D 低档运行（忠实 2D 已在 C1 第二步删除，移动版上线前重议） | 兼顾 HD-2D 效果与老旧安卓设备 |
| P3 | `core/` 的规则只用整数运算，不用浮点 | 保证 x86 与 ARM 上结果逐位一致 |
| P4 | 存档、设置读写都经 K14 的存储后端接口（见 §4）；其他文件只通过 `res://`（只读）和 `user://`（可写）访问 | 移动端有沙盒与系统备份规则 |
| P5 | 路径、文件名小写 ASCII | 安卓、Linux 文件系统区分大小写 |
| P6 | 不调用 `OS.execute`、不依赖命令行参数、不假设有鼠标、键盘、外部浏览器或可退出的窗口 | 移动端不保证 |
| P7 | 全部游戏操作必须**只用触屏**就能完成；键盘、鼠标、手柄是附加方式，桌面版另须保证只用手柄也能完成 | 手机只有触屏；桌面玩家常用手柄 |
| P8 | 文字在 6 英寸手机上可读；最小字号与触控目标尺寸见 K15 | 手机 |
| P9 | 应用可能被系统随时挂起或终止，见 §5 | 移动端 |
| P10 | 第三方资源（字体、音频工具、插件）的许可证必须允许在四个平台的商店分发 | 商店审核 |

## 3. 画面与输入适配（K15）

- 按设备原生分辨率渲染（本条原写给已删除的忠实 2D，界面部分仍适用），按屏幕比例（手机约 19.5:9、平板 4:3、宽屏 16:9 等）铺满，不留边、不拉伸：比例不同时扩大或收窄地图视野，界面锚定安全区（DEC-ART-MODERN，2026-10-16 修订；原“640×400 等比放大并留边”作废）。视野扩大时只显示 `core` 判定可见的内容。HD-2D 画面的比例处理见 hd2d.md §6。
- 原版像素素材能整数倍放大时用整数倍；不能时用最近邻放大加轻微平滑的像素着色器，保证像素不闪烁。界面与文字按原生分辨率渲染。
- 遵守系统安全区（刘海、圆角、手势条）。
- 输入统一为**动作**（确认、取消、方向、菜单、翻页……），由 `game/input/` 映射到键盘、鼠标、手柄、触屏；规则与流程完全不知道输入设备。
- 触屏：菜单项直接点选；城市与航海用虚拟方向键或点击目的地（点击目的地只是连续发出方向动作，规则不变）；最小触控目标约 44 pt。
- 手柄：所有界面都有焦点导航；按键提示图标随设备切换。
- 中文姓名输入：原版选字界面可用触屏与手柄操作，作为全平台通用方式；移动端另外提供系统软键盘输入（经平台服务接口）。

## 4. 平台服务接口 `game/platform/`

所有与平台相关的能力集中在一个接口后面，各平台一个实现。规则层和流程层不直接接触。

```gdscript
@abstract class_name PlatformServices extends RefCounted
func storage() -> SaveBackend                   # 抽象；存档存储后端
func supports_text_input() -> bool             # 系统软键盘是否可用（CONTRACT 19；基类false）
func show_text_input(initial: String, max_chars: int = 0, captions: PackedStringArray = []) -> String # 协程，调用方必须 await（CONTRACT 19）；取消或不支持返回空，由调用方回退到选字界面
func supports_quit() -> bool                    # 抽象；移动端返回 false：不显示“退出游戏”
func button_layout() -> StringName              # 抽象；&"xbox" &"playstation" &"nintendo" &"keyboard" &"touch"
func on_suspend(callback: Callable) -> void     # 登记“系统即将挂起”回调（CONTRACT 15）
func on_resume(callback: Callable) -> void      # 登记“回到前台”回调（CONTRACT 15）
func notify_suspend() -> void                   # 平台通知钩子同步调用已登记的回调
func notify_resume() -> void
func device_tier() -> int                       # 抽象；设备性能档位 0=低 1=中 2=高（CONTRACT 19），供画质自动选择（见 hd2d.md §7）
func supports_window_settings() -> bool        # 桌面true，移动false
func apply_window(settings: Dictionary) -> void
func window_presets() -> Array[Vector2i]
```

实现：桌面 `DesktopPlatformServices`；移动端 `MobilePlatformServices`（Android/iOS 共用，`supports_quit()` 为 false，`button_layout()` 为 `&"touch"`，M4-C 新增）。`PlatformNotificationHook` 把 `NOTIFICATION_APPLICATION_PAUSED`/`RESUMED` 转为 `notify_suspend`/`notify_resume`；桌面窗口关闭请求先同步 `notify_suspend`，再走退出流程。

M5-C移动平台服务（#209，CONTRACT 19）：

- **软键盘**：`show_text_input` 改为协程，基类也让出一帧后返回空，调用方统一 `await`。`captions` 依次为[标题, 确认, 取消]的已本地化文字，平台层不读文案库；返回值已按 `max_chars` 截断，控制字符过滤、去尾部空格、空名判断仍由调用方负责。移动端 `MobilePlatformServices` 在 `DisplayServer.has_feature(FEATURE_VIRTUAL_KEYBOARD)` 时挂一层 `MobileTextInput` 覆盖层（输入框在安全区上部，确认/取消按钮保证只用触屏可结束），显式调用 `DisplayServer.virtual_keyboard_show/hide`；同一时刻只有一个请求，新请求把旧请求按取消返回。`GameUi` 选字界面的“直接输入”在支持软键盘时改走此协程：有效文字直接作为姓名回答，取消或空串回到选字界面；桌面不支持软键盘，仍用界面内输入框，行为不变。覆盖层打开期间 `GameUi` 不处理选字快捷键（空格、0、Esc）。
- **安全区**：`DisplayLayout.safe_rect` 可经 `set_safe_area_source(Callable)` 注入 `[显示安全区Rect2i, 屏幕尺寸Vector2i, 是否移动端bool]`，`reset_safe_area_source()` 复位；换算逻辑为纯函数 `safe_rect_from`，结果约束在 viewport 之内，异常数据退回完整 viewport。
- **设备档位**：编码 0=低、1=中、2=高，对应 hd2d.md §7 低/中/高。桌面固定 2。移动端 `MobilePlatformServices.tier_for(physical, adapter, method)` 保守判断：Compatibility 渲染器、内存未知或低于 3 GiB、已知低端 GPU 为 0；内存不低于 6 GiB 且 GPU 属已知高端系列为 2；其余为 1。内存、GPU 名、渲染方式三个探针可注入。
- **iOS 导出**：`export_presets.cfg` 含 iOS 预设，签名身份、团队 ID、描述文件留空，M8 由用户填写；关闭“文件”App 与 iTunes 共享。存档在 `user://`（iOS 为 App 的 Documents 目录），系统默认会纳入 iCloud/iTunes 备份；逐文件设置 `NSURLIsExcludedFromBackupKey` 需要原生 API，P1 禁止原生插件，GDScript 与导出配置均无法做到，列入[真机验证清单](../validation/mobile-device-checklist.md)待裁定。

M5-B窗口偏好（#161，AppSettings v4）：

- 桌面模式为windowed/fullscreen；预设只取640×400的2/3/4倍（1280×800、1920×1200、2560×1600）中不超过当前屏幕可用区的尺寸。移动端不显示窗口项，`apply_window`为空实现；无头桌面无可信屏幕时安全返回，不据虚构屏幕归一玩家偏好。
- `size=null`表示实际恢复工程默认窗口大小：优先工程window宽高override，未设时用viewport宽高；默认超出屏幕时约束至当前可用区并居中。不会保留之前手动拖大的窗口。显式尺寸不合法或超屏时，将传入Dictionary的size归一为null，发`settings.window_size_normalized`诊断；组合根持有同一window字典可见该结果。
- 启动时先应用偏好，若窗口字典归一发生变化则保存更新后的偏好，保存失败明确诊断；偏好面板提交时先应用/归一，再保存，成功后无需再次应用。平台服务不直接读写设置文件，也不增加存储或返回值接口。
- 用户手动拖动尺寸不自动写偏好，避免频繁写盘；下次启动依已存预设或工程默认恢复。音量窗口是本机偏好，原版五项SessionSettings随存档保存；v4及迁移细节见[persist](modules/persist.md)。
- 批准6230592924覆盖旧工作包的保守限制：Sfx承接本项目脚本合成的现代界面音效，受本机Sfx音量控制，不宣称原版音色还原；未绑定场景允许按独立Windows临时表选曲并诊断，已核DOS调用点优先，无法匹配DOS曲目的场景保持静默并列待查。平台窗口接口与这些播放策略相互独立。

`SaveBackend`（K14 使用，抽象类位于 `core/persist/save_backend.gd`，不让core反向引用game）：

```gdscript
class_name SaveBackend extends RefCounted
func write_atomic(name: String, bytes: PackedByteArray) -> Error   # 原子写入（临时文件改名）
func read(name: String) -> PackedByteArray
func list() -> PackedStringArray
func remove(name: String) -> Error
```

四个主要平台共用 `game/platform/user_dir_save_backend.gd` 中基于 `user://` 的实现；测试内存后端位于 `tests/fixtures/`。先完整写临时文件并flush，再rename发布；保留上个版本的 `<槽>.bak`。路径接受逻辑槽名，拒绝目录穿越。该API不承诺硬件断电持久性。

## 5. 挂起与终止（DEC-PLATFORM-SUSPEND，已确认）

- 收到挂起通知时，若游戏正停在**城市漫步或海上航行的逐步输入**（`city_input` / `sea_input` 正在等待），写挂起保护存档（`suspend`）。此时没有进行中的子流程，状态完整可存。
- 若正停在设施菜单、剧情对话、海战等子流程中间，不写新存档。
- 下次启动若挂起档时间不早于最新有效自动档，提示“继续上次的游戏”；时间相等挂起优先，读入后删除。
- 桌面版也接入同一机制（窗口被关闭时等同挂起），但不作为验收项。

M4-C 实施细节（CONTRACT 15，PR #139）：

- **写入条件**：只在 `city_input`/`sea_input` 正在等待时写 `suspend`。保护点由三项同时判定：视图基类 `is_input_waiting()`（`set_input_waiting` 标记输入协程等待，不看画面、演出或偏好暂停）、`GameSession.phase`（城市须为 PORT、海上须为 SEA）和 `GameSession.step_input_kind`（`&"city"`/`&"sea"`）。`SuspendFlow.write_protect` 条件不符返回 `ERR_UNAVAILABLE`，写成功置 `suspend_written`。设施菜单、对话、海战、单挑等子流程中间不写。
- **启动询问**：标题阶段 `SuspendFlow.offer` 每进程只检查一次。`suspend` 无效时删除并显示失败原因；通过`latest_auto_status()`取三槽中最新的有效自动档，`suspend.saved_at_unix < latest_auto.saved_at_unix`时静默删除（诊断`older_than_auto`）；否则（相等、较新或无有效自动档）询问`save.suspend_continue`。不拿损坏/未来版本/缺包的自动档压过挂起档。
- **删除时机**：选“否”；成功读档（普通读档与挂起恢复共用 `SaveEntryFlow.adopt_loaded`，采用后删除）；恢复失败；回到前台（`on_resume` 且本次写过）；进入新游戏；回标题（`reset_title`）。
- **恢复位置**：城市挂起恢复到港口入口（`resume_point = &"port"`），不还原城市内的站位；海上恢复到原航行位置。这是 DEC-PLATFORM-SUSPEND 下登记的现代平台差异。2026-10-30 起（DEC-CITY-SAVE）城市挂起改写 `resume_point = &"city"` 并记录站位，照完整进港流程恢复后放回原处；组合根仍传 `&"port"`，由 `SuspendFlow.write_protect` 在港内漫步时改写。
- **退出**：桌面关闭先同步写保护档，再由 `GameShutdown` 在安全白名单内（标题、海上存档列表、城市/海上逐步等待）调 `GameSession.abandon_for_quit()` 展开等待链；其他等待直接退出，不唤醒业务、不消耗随机。2026-10-31 起（DEC-CITY-SAVE）白名单加入港内功能菜单的存读档列表：`GameMain._save_suspend` 在该列表停着时也调 `SuspendFlow.write_protect(session, &"port")`，后者在 `manual_save_open` 且港内漫步时放行并改写为 `&"city"`、记站位。
- 未验证：Android 返回键默认 `quit_on_go_back` 可能绕过通知保护，作为移动适配待查；移动真机挂起未测。

M5-A 补充（CONTRACT 16，PR #150）：

- Android 返回键：`project.godot` 设 `application/config/quit_on_go_back=false`，引擎不再直接退出；`PlatformNotificationHook` 收到 `NOTIFICATION_WM_GO_BACK_REQUEST` 时与桌面关闭请求一样，先 `notify_suspend()` 写保护档，再调用退出回调。移动真机仍未测。

M5-C 补充（#207，主导已定）：

- Android 返回键：`PlatformNotificationHook.back_handler` 交给 `GameUiCoordinator.handle_back`。偏好、帮助面板打开时关闭面板；菜单、对话、海战覆盖层中等于“取消”（送一次 `app_cancel`）；只有最外层（城市/海上逐步输入等待、标题菜单）才弹出“要退出游戏吗？”，默认焦点在“否”，再按返回等于“否”。选“是”走 `suspend_and_quit()`：与桌面关闭相同，先同步写挂起保护（条件不符时照旧不写），再退出。系统挂起通知照常写入。没有设置 `back_handler` 的组合保持旧行为（直接挂起并退出）。
- `button_layout()` 只返回本节枚举：桌面无手柄为 `&"keyboard"`，移动端无手柄为 `&"touch"`；连接手柄时按 `Input.get_joy_name` 归为 `&"xbox"`/`&"playstation"`/`&"nintendo"`，认不出的按 Xbox（Godot 的 `JOY_BUTTON_A` 即下方键）。菜单底部按键提示按当前手柄的标识显示对应键名。

M5-B自动档兼容补充（#159，批准6230864539）：

- 自动槽固定为`SaveStore.AUTO_SLOTS`，按空槽、无效槽、最旧有效时间选择；同时间取靠前槽。旧auto校验、写auto1及读回通过后只删除auto；auto.bak永久保留且正常列表不可见，不从孤立备份恢复。删除auto失败的下次启动，仅在auto与auto1字节相同且完整可载入时重试删除，不覆盖auto1。其他已有目标保留并诊断。具体规则见[persist](modules/persist.md) M5-B补充。

## 6. 构建与测试

| 阶段 | 内容 |
|---|---|
| 每个 PR（CI） | `core/` 无头测试（平台无关）；Windows、macOS、Android 导出冒烟测试（能导出、能启动到标题画面） |
| 每晚 / 里程碑 | iOS 导出（macOS 运行器）；HD-2D 性能基准场景在四个平台的目标设备上运行 |
| 里程碑验收 | 各平台实机：分辨率与比例、只用触屏（移动端）或只用手柄（桌面）、挂起与恢复、存档、帧率 |

导出预设 `export_presets.cfg` 入库，但签名密钥、证书、账号信息只放在 CI 机密变量或本机，不入库。

## 7. 备选平台：Nintendo Switch

不进入主流程：不排里程碑，不做验收，不为它增加主流程的工作量。

只记录将来移植时的已知前提，供决策参考：任天堂开发者资格与保密协议、经授权的 Godot 主机移植方案（Godot 开源版不含主机导出）、任天堂审核；主机 SDK 与移植层代码不进本仓库。

现有约束 P1（只用 GDScript）、P3（整数规则）、P4（存储后端接口）、§4 平台服务接口本来就是四个主要平台需要的，它们恰好也不会堵死 Switch，不需要额外工作。
