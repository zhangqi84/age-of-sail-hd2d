<p align="center">
  <img src="docs/assets/wechat_qrcode.jpg" alt="微信公众号扫码关注" width="220" />
</p>
<p align="center">
  <strong>请关注公众号，获取更多信息</strong>
</p>

---

# Age of Sail HD-2D (`age-of-sail-hd2d`)

一个基于 **Godot 4.7.2 (GDScript)** 开发的经典大航海题材 **HD-2D 现代开源重制引擎与自制美术/音乐工程**。

> **开发状态提示**
>
> 本项目目前仍存在不少 Bug，包括游戏运行性能以及一些菜单的交互细节都还在持续打磨中，后续会不断更新迭代。欢迎通过 GitHub Issues 反馈遇到的问题与改进建议。

> **重要合规与 BYOG（Bring Your Own Game）声明**
>
> 本项目为**纯非商业开源技术重制与学习研究工程**，与原版游戏版权方无任何关联。
>
> 本仓库及 GitHub Releases **不包含任何原版 DOS 游戏文件、原始数据、原版剧本、商业原声母带、原版旋律派生音乐或原版 FM 派生音效**。运行完整游戏需要您**自备合法取得的正版 DOS 中文版原件**，并在您的本地计算机上通过本仓库开源构建脚本离线生成运行时 `data/` 目录。

---

## 项目亮点

- **HD-2D 现代画面**：使用 Godot 4.7.2 Forward+ 渲染管线打造 3D 城市场景、72 区块世界海面、海战/单挑 3D 演出与高分现代 UI。
- **严格分层架构**：规则层（`core/`，纯整数确定性逻辑，可无头运行与回归测试）与表现层（`game/`，场景、UI、音频）完全解耦。
- **零 Git LFS 仓库设计**：公开源码仓库仅保留纯代码、配置与构建脚本（数十 MB，无需消耗任何 Git LFS 流量）；约 2.6 GB 的自制 HD-2D 美术、字库与 11 首纯原创配乐通过 **GitHub Releases 资产包**免费分发，并附纯标准库一键拉取与 SHA256 校验脚本。
- **开源本地音频合成链**：内置开源交响重编与 OPL3 FM 合成流水线，玩家在本地提供正版 `D2.MML`、`MAIN.EXE` 与 `FMDRV.COM` 即可在本机离线生成原汁原味的交响配乐与效果音。

---

## 快速开始（三步运行）

### 环境要求

- **Godot Engine**：`4.7.2.stable` 标准版（无需 .NET/C#）
- **Python**：`3.11+`（构建 `data/` 需要 `pillow`、`jsonschema`、`opencc-python-reimplemented`）
- **可选（用于本地交响配乐与原版 FM 效果音补全）**：`FluidSynth`、`ffmpeg`、MIT 授权音色库 `MuseScore_General.sf3`、C 编译器

### 第 1 步：克隆开源源码仓库（零 LFS）

```bash
git clone https://github.com/zhangqi84/age-of-sail-hd2d.git
cd age-of-sail-hd2d
```

### 第 2 步：拉取并校验自制 HD-2D 美术与原创配乐包

```bash
python3 tools/fetch_assets.py
```

脚本会从 GitHub Releases 自动下载 `assets-hd2d.zip`（约 1.4 GB）与 `assets-shared.zip`（约 1.2 GB），逐包核对 `content/assets-manifest.json` 中的 SHA256 校验值后安全解压到 `content/`。

> 若已手动下载两个压缩包到本地目录（如 `./releases`），可执行离线模式：
> ```bash
> python3 tools/fetch_assets.py --local-dir ./releases
> ```

### 第 3 步：在本地从正版 DOS 原件一键构建完整 `data/` 并启动

```bash
# 安装构建依赖
pip install pillow jsonschema opencc-python-reimplemented

# 一键构建并校验全部运行时数据（零私有研究目录依赖，仅需您的正版 DOS 中文版原件目录）
python3 tools/build_content.py \
    --project . \
    --original /path/to/your-dos-original-files \
    --verify

# 导入资源并启动游戏
godot --headless --path . --editor --import
godot --path .
```

上述构建命令会自动核对您本地 DOS 原件的完整性（比对 `docs/inputs/original-files.sha256`），基于仓库内置纯技术规格（`tools/content/specs/`）一次性生成完整的 `data/` 运行时目录（包含全部数据表、初始状态、130 座城市地图与世界海图、图像与字库、7,377 条简体/繁体文本、结局序列、6 位主角剧情脚本、扩展包、11 首纯原创交响配乐以及 `data/manifest.json`）。

> 若需重新全量构建，请先删除旧的 `data/` 与 `build/` 目录再执行上述命令。开发运行也支持通过 `godot --path . -- --data=/path/to/data` 或环境变量 `NEWKOUKAI2_DATA` 指定运行时数据目录。

### 可选：补全本地交响重编配乐与原版 FM 效果音

完成第 3 步后游戏已可完整运行（使用仓库自带的 11 首纯原创地域/航海/港口交响配乐）。如需进一步还原原版 22+1 首交响改编配乐、片头配乐与 8 个原版 FM 效果音，可任选以下方式（构建脚本会自动更新 `data/manifest.json`）：

1. **本地交响重编 22+1 首原版背景音乐与片头配乐分轨**（仅需正版 `D2.MML` + `FluidSynth` + `ffmpeg` + MIT `MuseScore_General.sf3`）：
   ```bash
   pip install mido numpy soundfile pedalboard pyloudnorm
   python3 -m tools.content.remaster.pipeline \
       --original /path/to/your-dos-original-files \
       --soundfont /path/to/MuseScore_General.sf3 \
       --project .
   ```
   （也可在第 3 步直接带上环境变量 `REMASTER_SOUNDFONT=/path/to/MuseScore_General.sf3` 一次完成。）

2. **本地合成 8 个原版 FM 效果音**（仅需正版 `MAIN.EXE` 与 `FMDRV.COM`）：
   ```bash
   # 先编译本机 OPL 离线渲染工具（需要 C 编译器）
   python3 tools/build_music_tool.py
   # 增量补全 data/sfx/ 并自动刷新 data/manifest.json
   MUSIC_TOOL=/path/to/opl-render python3 tools/build_content.py \
       --only sfx \
       --project . \
       --original /path/to/your-dos-original-files \
       --verify
   ```
   （也可在第 3 步直接带上环境变量 `MUSIC_TOOL=/path/to/opl-render` 一次完成。）

### 导出独立可执行文件（Windows `.exe` / macOS `.app`）

完成上述步骤并安装 Godot `4.7.2.stable` 官方导出模板后，可直接打包出独立运行包（含 `art.pck`、`audio.pck`、`licenses/` 与打开说明）。

> 若希望将本地合成的 22+1 首原版交响配乐与 8 个 FM 效果音一并打入发布包的 `audio.pck`，请先完成上一节的可选音频补全，再执行下方导出命令。

```bash
# 导出 Windows x86_64 可执行程序
python3 tools/export_game.py \
    --project . \
    --godot godot \
    --preset "Windows Desktop" \
    --output dist/windows/AgeOfSailHD2D.exe \
    --release

# 导出 macOS Universal .app 应用包
python3 tools/export_game.py \
    --project . \
    --godot godot \
    --preset "macOS" \
    --output dist/macos/AgeOfSailHD2D.app \
    --release
```

### 从旧版本升级（如 0.9.0 → 0.9.5）

若之前已拉取过旧版本，升级时请同步更新代码、重拉对应版本的 Release 资产包，并清理旧的 `data/` 与 `build/` 后重新构建：

```bash
git pull
python3 tools/fetch_assets.py
rm -rf data build
python3 tools/build_content.py \
    --project . \
    --original /path/to/your-dos-original-files \
    --verify
# （可选）按需补全本地交响配乐或 FM 效果音后，再重新导入资源
godot --headless --path . --editor --import
```

---

## 测试与质量检查

```bash
# Godot GUT 单元、流程与界面测试
bash tools/run_tests.sh

# Python 工具链与开源合规单元测试
python3 -m pytest -q tools

# GDScript / Python 代码风格与索引一致性检查
python3 tools/ci/lint.py

# 开源红线与合规审计
python3 tools/oss/audit.py
```

---

## 目录结构

| 目录 | 说明 |
|---|---|
| `core/` | 规则层：模型、静态数据、规则、流程、编排、存档（无画面依赖，可无头运行） |
| `game/` | 表现层：组合根、HD-2D 视图（`views/hd2d/`）、UI（`ui/`）、输入与音频 |
| `content/` | 索引配置与纯原创/新制素材挂载点（大二进制资产由 `tools/fetch_assets.py` 注入） |
| `data/` | 本地由正版原件离线构建生成的运行时数据（被 `.gitignore` 忽略，永不入库） |
| `tools/` | 本地内容构建、本地交响重编（`tools/content/remaster/`）、资产拉取与测试脚本 |
| `tests/` | GUT 单元测试、流程测试、场景夹具与验收用例 |
| `docs/` | 架构设计、HD-2D 技术方案、构建与开源分支维护文档 |
| `addons/` | GUT 单元测试框架（导出发布包时排除） |

---

## 开源许可与第三方致谢

- **源代码与构建脚本**：采用 **GNU General Public License v3.0（GPL-3.0）**，全文见 [`LICENSE`](LICENSE)。
- **本项目自制美术、现代文本与 11 首纯原创交响配乐**：采用 **Creative Commons Attribution-ShareAlike 4.0 International（CC BY-SA 4.0）**，详见 [`ASSET_LICENSE`](ASSET_LICENSE)。
- **第三方字体、音色库与公有领域/CC0 素材致谢**：完整列表与许可原文见 [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md) 与 [`THIRD_PARTY_LICENSES.txt`](THIRD_PARTY_LICENSES.txt)。
