# 发布构建说明（桌面版）

对应审计 M7-23 与[交付门槛](release-gate.md)的文档部分。从一份干净的检出到可以分发的 Windows、macOS 发布包，一次走完；主导机器上出正式候选包的一键脚本见第九节。分项细节仍在原文档：内容构建见 [content-build.md](../validation/content-build.md)，导出与冒烟记录见 [export-smoke.md](export-smoke.md)，预设与签名见 [desktop.md](desktop.md)，性能见 [perf.md](perf.md)。

## 一、环境

| 项 | 要求 | 说明 |
|---|---|---|
| Godot | 官方 4.7.2.stable 标准版 | `godot --version` 必须是 `4.7.2.stable.official.*`；不用 .NET 版 |
| 导出模板 | 官方 `Godot_v4.7.2-stable_export_templates.tpz` | 核对同页 `SHA512-SUMS.txt`；解压到 Godot 默认模板目录（macOS 为 `~/Library/Application Support/Godot/export_templates/4.7.2.stable`） |
| Python | 3.11 及以上 | `pip install -r tools/requirements.txt`（锁定版本） |
| Git LFS | 已安装并登录 | 字体、现代美术、音效、交响音乐都在 LFS |
| 原版文件与研究包 | 只在主导机器 `../NewKoukai2-research/` | 完整内容构建必需；不进仓库 |
| 音乐工具 | `MUSIC_TOOL` 指向 OPL 渲染器 | 见 content-build.md“音乐工具准备” |

## 二、取代码与素材

```bash
git clone https://github.com/zhangqi84/NewKoukai2.git
```

```bash
git lfs pull --include="content/**"
```

```bash
python tools/ci/check_lfs_real.py
```

最后一条确认 LFS 文件都是实际内容而不是指针。

## 三、内容构建

运行时数据 `data/` 由原版文件离线构建，不进仓库。完整 12 步：

```bash
python tools/build_content.py --project <新输出目录> --original <DOS中文原件目录> --research <研究exports目录> --only ls,tables,initial,maps,images,font,text,ending,music,story,sfx,packs --verify
```

- 输出目录必须不存在；报告在 `<输出目录>/build/content-report.json`，`data/manifest.json` 的 `verified` 必须为 true。
- 把 `<输出目录>/data` **实拷**到仓库根的 `data/`（导出越界检查不接受符号链接）。
- 主导机器上可以直接用评审工具链 `nk2-review/bin/build.sh <工作树> <输出名>`，它做同样的事并写逐文件 SHA。

## 四、导入与自测

```bash
godot --headless --path . --editor --import
```

```bash
bash tools/run_tests.sh
```

```bash
python -m pytest -q tools
```

```bash
python tools/ci/lint.py
```

```bash
python tools/ci/acc_trace.py
```

`run_tests.sh` 会在日志出现 `ERROR:` 时判失败。全部通过再导出。

## 五、导出

先确认第三方许可清单是最新的（`tools/export_game.py` 会检查，不是最新就拒绝导出）。`--check` 只检查不改写；不是最新时去掉 `--check` 重新生成并提交：

```bash
python tools/export/build_notices.py --check
```

macOS（universal）：

```bash
python tools/export_game.py --project . --godot godot --preset macOS --output <输出>/macos/NewKoukai2.app --release --check-art
```

Windows（x86_64）：

```bash
python tools/export_game.py --project . --godot godot --preset "Windows Desktop" --output <输出>/windows/NewKoukai2.exe --release --check-art
```

- `--release`：发布导出。导出插件加 `art_release` 特性，排除 `data/images/` 等原版图像，运行时 ArtResolver 严格模式、视图恒为 HD-2D。
- 文本发布门（TEXT-14）：`--release` 先核对默认语言（简体）文本，要求审校全部 `approved`、没有 `stale`/`outdated_batches`、界面包里没有未绑定原文的占位条目（`binding_status: unbound`）；不达标就拒绝导出并列出问题。兜底键（`city.message`、`combat.message`、`facility.message`、`story.message`，只在遇到未登记消息号时出现）不拦，只打印 `WARNING:` 和清单。内部测试包可加 `--allow-text-gaps`，问题改为 `WARNING:` 打印，不能当正式发布包。本地冒烟（`tools/ci/local_export_smoke.py`）带这个参数。
- **分包**（[资源打包设计](../architecture/asset-packaging.md) §5.3）：两个桌面预设都带 `split_packs` 特性，基础包只放脚本、场景、字库、核心数据与文本；导出后 `tools/export_game.py` 再调 `godot -s res://tools/export/pack_tool.gd -- split --out <目录>`，按 `content/art/export_manifest.json` 打 `art.pck`、按 `data/manifest.json` 的 `music/`、`sfx/` 条目打 `audio.pck`，逐项核 SHA。包放在基础包旁边：Windows 在 exe 同目录，macOS 在 `.app/Contents/Resources`。游戏启动时 autoload `Packs`（`game/platform/pack_mount.gd`）在 `_init()` 里按“美术 → 音频 → 扩展 `ext_*.pck` → 补丁 `patch_*.pck`”的顺序载入；同一类按文件名排序，后载入的覆盖先载入的。缺包只报错不退出，画面会缺图缺声，冒烟要看日志里有没有“缺少资源包”。
- **数据打包**（[nkp-format.md](../architecture/nkp-format.md)）：导出前 `tools/export_game.py` 把 `data/` 的 `tables`、`events`、`maps`、`images` 按类别重新打成 `.nkp`，放到临时目录，经环境变量 `NK2_EXPORT_DATA_PACKS` 交给导出插件；这四类的散放文件不再进包。工程数据目录散放或已打包都行，导出不改它。发布导出不出 `images` 包，`maps` 包去掉原版图块 PNG。导出日志有一行 `NK2_DATA_PACKS tables.nkp=… events.nkp=… maps.nkp=…`。
- `--check-art`：导出后用 `tools/art/export_check.py` 读基础包加旁边的分包，先核对各包只装自己那一类（美术不在基础包、`art.pck` 只有 `content/art/`、`audio.pck` 只有音乐音效），再把 `data/packs.json` 列出的数据包展开、合起来检查美术载荷（四个打包类别不得再有散放文件）；应出现 `EXPORT_CHECK_OK mode=release … classic_images=0 packs=NewKoukai2.pck,art.pck,audio.pck`（macOS 基础包名取可执行文件名）。
- 导出日志里出现 `ERROR:` 即失败，不产出可发布的包。
- 产物旁会生成 `licenses/`（第三方清单、许可全文、引擎许可）和 `how-to-open.txt`（未签名应用打开说明，见 [unsigned-apps.md](unsigned-apps.md)）。
- 签名：导出预设不签名（`codesign/codesign=0`），不改预设里的签名设置，不给 Godot 编辑器或模板做改签名副本。2026-12-09 起：出包脚本最后一步 `make_dist.py` 对发布目录 `dist/macos` 里的应用做临时签名（`codesign --force --deep --sign -`）并 `--verify --deep --strict` 校验，不过就停止出包（主导 12-09 放开，范围只限这一步）；原因是导出包里留着模板签名却没有资源封印，带下载标记时系统直接拒绝启动。macOS 正式版用用户的开发者证书签名并公证，在正式出包时由安装包脚本做（用户 12-09 定）；Windows 不签名。
- 资源包不加密（用户 2026-11-07 决定）。

### 扩展包与补丁包签名

扩展包 `ext_*.pck`、补丁包 `patch_*.pck` 必须带同名 `.sig`（整包 SHA-256 的 RSA-4096 签名，PKCS#1 v1.5），游戏用基础包里 `PackSignature.PUBLIC_KEY` 验签，不通过就不载入。美术包、音频包与基础包同批发出，不验签。

- **私钥**只放发布机（主导 Mac）：`~/Library/Application Support/NewKoukai2-release/pack_signing_key.pem`，权限 600，**不进仓库、不进任何工作树、不传服务器**。要另做离线备份；丢了就只能换公钥重发基础包，已发的扩展包和补丁包全部要重签。
- 签名：`godot --headless --path . -s res://tools/export/pack_tool.gd -- sign --key <私钥> <包>…`，在包旁写出 `.sig`。
- 换密钥（只在私钥泄露或丢失时）：`… pack_tool.gd -- keygen --private <新私钥文件>`，把打印出的公钥 PEM 换进 `game/platform/pack_signature.gd`，走 PR 合入后重出基础包。
- 补丁包用 Godot 的 Patching（Base Packs）导出：导出预设“Patches”里选上一版的基础包，只导出变化的文件，产物改名 `patch_<三位版本序号>.pck` 后签名。

**改发布形态的 PR 合入后，RC 要重跑载入和导出验证**：第五节导出加 `--check-art`、第六节带窗口冒烟，确认日志里没有“缺少资源包”“签名无效”，画面有图有声。

## 六、冒烟

一次跑完三平台导出与本机冒烟（M7-29，CI 停用期间每个 PR 合并前在主导机器跑）：

```bash
python tools/ci/local_export_smoke.py --out <新输出目录> --release
```

- macOS 主机：macOS 导出后无头启动到 `NK2_SMOKE_TITLE_READY`；Windows 只验证导出；Android 默认跳过（加 `--android` 且本机配好 SDK 才导出调试包）。
- 加 `--windows-host <ssh主机>` 时把 Windows 产物拷到那台机器并在那里冒烟。
- 结果写在 `<输出目录>/local_export_smoke.json`，命令日志在同目录 `local_export_smoke.log`。

带窗口、真实渲染器的冒烟（单独跑一次）：

```bash
<输出>/macos/NewKoukai2.app/Contents/MacOS/NewKoukai2 -- --smoke-title
```

日志应有 `Metal … Forward+` 和 `NK2_SMOKE_TITLE_READY`。可执行文件名取自 `Info.plist` 的 `CFBundleExecutable`。

## 七、打包分发

| 平台 | 分发内容 |
|---|---|
| macOS | `NewKoukai2.app`（`art.pck`、`audio.pck` 已在 `Contents/Resources` 里）、`how-to-open.txt`、`licenses/` 打成一个 zip |
| Windows | `NewKoukai2.exe`、`NewKoukai2.pck`、`art.pck`、`audio.pck`、`how-to-open.txt`、`licenses/` 打成一个 zip |

两个 zip 都可以另放 `README.txt`（版本说明）和 `known-issues.txt`（已知问题），内容分别取自 [release-notes.md](release-notes.md) 第二节（繁体用 [release-notes.zh_hant.md](release-notes.zh_hant.md)）和 [known-issues.md](known-issues.md) 第一、二节。

下载页的版本说明用 [release-notes.md](release-notes.md) 第二节，贴之前按它第一节核对；已知问题链接到 [known-issues.md](known-issues.md)。

存档目录（改名前后不变）：macOS `~/Library/Application Support/Godot/app_userdata/NewKoukai2`，Windows `%APPDATA%/Godot/app_userdata/NewKoukai2`。

## 八、发布前核对

- [ ] `data/manifest.json` 的 `data_version` 记入 [M7 验收总记录](m7-acceptance.md)；
- [ ] 第四节全部通过，并附日志；
- [ ] `local_export_smoke.py` 三平台结果（Windows 只导出时写明）；
- [ ] 导出日志 `EXPORT_CHECK_OK`，`classic_images=0`，`packs=` 列出基础包、`art.pck`、`audio.pck`；
- [ ] 版本号 `project.godot` 的 `application/config/version` 已改成首发的 `0.9.0`（用户 2026-10-31 定）；
- [ ] 实机用例按 [device-matrix.md](device-matrix.md) 记录。
- [ ] [版本说明](release-notes.md)第一节已逐条核对，简繁两版同步；[已知问题清单](known-issues.md)与当时的台账一致。

## 九、正式候选包一键出包（主导机器）

线 6 出 RC 包用 `line6-wt/run_rc4.sh <输出目录名>`（在 `<local-release-worktree> 下运行），把第三至七节串成一条命令，并加了出包前全量复验和存档目录保护。脚本先 `source nk2-review/bin/env.sh` 取得 `godot`、Python 环境，然后依次：

1. **切到最新 main**：线 6 的出包工作树 `line6-wt/g18` 临时 `checkout --detach origin/main`。脚本开头打印出包前所在的分支，出完要手动 `git -C line6-wt/g18 switch <原分支>` 切回。
2. **出包前全量复验**：`nk2-review/bin/remote/rgut.sh <工作树> <输出名>-full --shards ${RC_SHARDS:-8}`，在 Windows 服务器上跑全部 GUT 分片和全部场景。任何失败都会中止出包，日志在 `<输出>/logs/full-verify.log`。
3. **内容构建**：`nk2-review/bin/build.sh <工作树> main-rc4` 重建数据，再用 `rsync -a --delete` 实拷进工作树的 `data/`（同第三节，导出检查不接受符号链接）。
4. **导入**：`godot --headless --path . --editor --import`。
5. **严格走查**：`python tools/art/release_walkthrough.py --data <工作树>/data --out <输出>/walk`，按发布严格模式走一遍关键画面，确认美术都能取到。
6. **许可清单检查**：`python tools/export/build_notices.py --check`。
7. **发布导出**：macOS、Windows 各跑一次第五节的 `tools/export_game.py … --release --check-art`。**不带 `--allow-text-gaps`**，文本发布门不达标就导出失败。
8. **Windows 调试版（内部用）**：把同一套 `NewKoukai2.pck`、`art.pck`、`audio.pck` 用 `cp -c` 复制到 `<输出>/windows/debug/`，配上 Godot 官方调试模板 `windows_debug_x86_64.exe`、`windows_debug_x86_64_console.exe`，供 Codex 在 Windows 上查脚本错误。这份不发布。
9. **带窗口冒烟**：先把本机存档目录（`~/Library/Application Support/Godot/app_userdata/NewKoukai2`）用 `cp -cRp` 备份，再以 `--smoke-title` 启动 macOS 包，要求日志出现 `Metal` 和 `NK2_SMOKE`，没有 `SCRIPT ERROR`。跑完用 `rsync` 还原存档目录并核对一致，避免冒烟改动开发者自己的存档。

每一步的退出码都打印成 `import 0`、`walk 0`、`macos 0`、`windows 0` 这样的一行，日志都在 `<输出>/logs/`。全部为 0、导出日志里有 `EXPORT_CHECK_OK`、冒烟日志里有 `NK2_SMOKE_TITLE_READY`，才算出包成功。之后按第七节打包，产物同时放到服务器的 `D:\nk2-rc\RCn\` 供 Codex 测试。

几点说明：

- 输出目录名不能和草稿目录（`rc*-prompt*`）或工作树目录（`g数字`）同名，脚本会拒绝。
- 工作树可以是稀疏检出、不含 `art_source/`。游戏和导出都不读它，只有单挑源帧对照用例会因此变成 pending。
- 复制美术或包内文件一律用 `cp -c`（APFS 克隆），不占额外磁盘。

