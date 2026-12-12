# 开源分支（`oss/main`）长期并行维护指南

本文档规定私有主线 `main`、长期开源分支 `oss/main` 与公开零 LFS GitHub 仓库 `age-of-sail-hd2d` 三者之间的工程化协作与发版流程。

---

## 一、三层架构与职责边界

| 层级 | 仓库 / 分支 | 定位 | LFS 与历史 |
|---|---|---|---|
| 1. 私有主线 | 私有仓 `main` | 完整内部研发主线（含完整历史、内部验收与研究文档） | 保留原有 LFS 与 1800+ 次历史 |
| 2. 长期开源分支 | 私有仓 `oss/main` | 与 `main` 长期并行维护的合规发布分支 | 移除 P0 版权音频与内部隐私目录；保留自有 HD-2D 美术跟踪，确保 `git merge main` 最小冲突 |
| 3. 公开 GitHub 仓库 | `age-of-sail-hd2d` | 面向社区的公开仓库（由脚本自动导出） | **零 Git LFS**、**Orphan 干净历史**；大体积新制资产通过 GitHub Releases 分发 |

---

## 二、分支核心差异（唯一真理源：`tools/oss/policy.py`）

`oss/main` 相对 `main` 的差异全部收敛在以下工程化边界内，避免日常功能开发产生大量合并冲突：

1. **版权受限音频工程化替代**：
   - `oss/main` 永久移除商业 CD 母带（`orig_empty_eyes.ogg`）、22+1 首原版派生交响曲（`track_00..21.ogg`、`story_joao_opening.ogg`）、片头原版配乐分轨（`opening_music.ogg`）与 8 个原版 FM 派生音效（`sfx_0..7.ogg`）。
   - 上述音频全部由 `tools/content/remaster/pipeline.py` 与 `tools/content/sfx.py` 在玩家本机从正版 DOS 原件离线生成。
   - `game/ui/hud/opening_video.gd` 与 `game/audio/music_player.gd` 已做兼容改造：既支持本地合成全量交响版，也支持仅凭 11 首纯原创曲开箱运行。
2. **内部开发与隐私目录隔离**：
   - 移除 `art_source/`、`prototypes/`、`.claude/`、`CLAUDE.md`、`AGENTS.md`、`docs/handover-*.md`、`docs/collaboration/`、`docs/validation/`、`docs/research/` 等非公开目录。
   - 必需的最小化硬件/参数规格（`opl_lut.json`、`original-sfx.json`）沉淀到 `tools/content/specs/`。
3. **零 LFS 资产拆包机制**：
   - 公开仓库不追踪任何大体积二进制美术/字库/音频，全部由 `tools/oss/pack_assets.py` 自动拆为 2 个严格 `<= 2 GB` 的 GitHub Releases 压缩包（`assets-hd2d.zip` + `assets-shared.zip`），社区用户通过 `tools/fetch_assets.py` 一键拉取并做 SHA256 校验。

---

## 三、日常主线迭代 → 同步开源分支 → 发版 SOP

每当私有 `main` 完成一批功能、修复或新美术合并，需要向公开仓库发布新版本（例如 `v0.9.1`）时，在 `oss/main` 工作树按顺序执行以下 4 步：

### 第 1 步：合入主线更新

```bash
git checkout oss/main
git merge main
```

> 若冲突集中在被 `oss/main` 删除的 P0 音频或内部目录，直接保留删除状态；若冲突集中在 `content/music/remaster/index.json` 或 `pool.json`，下一步脚本会自动重新裁剪合规条目。

### 第 2 步：运行自动化同步清理与红线审计

```bash
python3 tools/oss/sync_from_main.py
```

该脚本依据 `tools/oss/policy.py` 自动：
- 清理主线误带回的任何 P0 版权音频与内部隐私目录；
- 裁剪 `index.json`、`pool.json` 并重建 `content/art/export_manifest.json`；
- 执行 `tools/oss/audit.py` 扫描全仓，拦截任何残留本机绝对路径或违禁引用。

### 第 3 步：全量回归验证

```bash
python3 -m pytest -q tools
python3 tools/ci/lint.py
bash tools/run_tests.sh
```

全部通过后提交到 `oss/main` 分支：

```bash
git add -A
git commit -m "chore(oss): 同步主线更新并准备 v0.9.1 开源发布"
```

### 第 4 步：一键导出干净公开仓与 Release 资产包

```bash
python3 tools/oss/export_public.py \
    --public-dir /path/to/out/age-of-sail-hd2d \
    --release-dir /path/to/out/releases \
    --tag v0.9.1 \
    --repo zhangqi84/age-of-sail-hd2d \
    --message "Release v0.9.1" \
    --write-manifest-back
```

执行完成后人工复核并推送：
1. 在公开仓导出目录检查 `git log --oneline`、`git lfs ls-files`（应为空）与 `python3 tools/oss/audit.py --public-mode`；
2. 推送公开仓库并创建 GitHub Release `v0.9.1`，上传 `releases/assets-hd2d.zip`、`releases/assets-shared.zip` 与 `releases/SHA256SUMS.txt`；
3. 若本次更新了 `content/assets-manifest.json`，将其提交回私有 `oss/main`。
