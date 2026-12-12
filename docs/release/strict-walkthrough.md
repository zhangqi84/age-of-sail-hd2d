# 发布严格模式走查与 V7 收口（2026-10-23）

对应审计 M7-16、HD2D-16、ART-18、M7-17。线 6 第 3 组。

## 一、发布包排除忠实 2D 视图

- 导出插件 `addons/raw_classic_export/raw_export.gd` 在发布导出时按 `ViewSet` 计算要排除的文件：
  - 某阶段在 `HD2D_SCENES` 里有不同于 classic 的场景，它的 classic 场景（`game/scenes/<阶段>.tscn`）不进包；
  - `game/views/classic/` 下只保留仍在用的 classic 场景直接引用的脚本。
  - 线 1 给某阶段补上 HD-2D 场景后，对应 classic 文件自动排除，不用再改插件。
- `tools/art/export_check.py` 增加同一规则的检查（`classic_view_rules`、`check_classic_views`），发布包含禁用场景或 classic 脚本即报错；`EXPORT_CHECK_OK` 行多一项 `classic_views=`。
- 现状：线 1 已把结局视图挪到 `game/views/common/ending_view.gd` 并登记 `game/scenes/hd2d/ending.tscn`，所以港口、海上、海战、单挑、结局五个阶段的 classic 场景和 `game/views/classic/` 全部脚本都不进发布包。标题场景两套共用，不算 classic。

## 二、发布导出与冒烟

本机 macOS（Apple M4），工程基于 main `658120e5`，数据 `main-1022b`（data_version `m2-84e194150b23f1bc8fa35189`），命令：

```bash
python tools/ci/local_export_smoke.py --out <输出> --release --platforms macos,windows
```

| 平台 | 导出 | 冒烟 | 导出检查 | 产物 |
|---|---|---|---|---|
| macOS | 成功，`classic_views_excluded=19`、`classic_images_excluded=1904`、`art_files=3031` | 无头启动到 `NK2_SMOKE_TITLE_READY` | `EXPORT_CHECK_OK mode=release entries=4395 art=3031 classic_images=0 classic_views=0` | `NewKoukai2.app` 923 MB，旁有 `how-to-open.txt`、`licenses/` |
| Windows | 成功 | 未运行（本机不能运行 Windows 产物；Windows 实机按用户决定暂缓） | 同上 | `NewKoukai2.exe` 104 MB + `NewKoukai2.pck` 760 MB |

- 排除 classic 视图后，发布包启动到标题没有报错，说明全局类缓存里残留的 classic 类名不影响启动。
- 数据包从 10-21 的 353.7 MB 涨到 760 MB，主要是现代美术从 1879 个增加到 3031 个（海上区块、单挑精灵等），不是本组改动带来的。
- 顺带修了 `tools/ci/local_export_smoke.py` 的一个缺陷：Godot 不会替导出建目录，脚本在导出前先建平台子目录（首次真实运行时两平台都因此失败）。

## 三、严格模式全阶段走查（M7-17）

工具：`tools/art/release_walkthrough.py`。源码工程里用 `NEWKOUKAI2_VIEWS=release` 跑场景（ArtResolver 严格模式、视图恒为 HD-2D），每个场景单独一个 Godot 进程，收集严格缺图、HD-2D 占位诊断和实际实例化的视图脚本，再并上 `tools/art/coverage.py` 的需求清单缺失项。

```bash
python tools/art/release_walkthrough.py --data <内容目录> --out <输出>
```

| 阶段 | 场景 | 退出码 | 严格缺图 | 走了 classic 视图 |
|---|---|---:|---:|---|
| 港口、海上 | `joao_e2e_save_load_no_battle.json` | 0 | 0 | 无 |
| 海战 | `joao_constructed_battle.json` | 0 | 0 | 无 |
| 单挑 | `joao_constructed_duel.json` | 0 | 1：`original:person:7:duel:idle` | 无 |

**HD-2D 占位诊断**：港口、海上、海战、单挑四个 HD-2D 视图在搭建时都会无条件记一条 `view.hd2d_placeholder`（键分别为 city、sea、battle、duel）。这是 V0 时代留下的阶段级标记，不对应具体缺哪张图，所以不能据此判断素材齐不齐。建议线 1 去掉这四处无条件诊断，或改成只在真的用了占位几何时记。

**需求清单缺失（coverage.py，284 项）**：

| 需求组 | 缺失 |
|---|---:|
| 单挑对手 `hd2d_duel_rival` | 80 |
| 主角单挑 `hero_duel` | 50 |
| 海上港口 `hd2d_sea_port` | 27 |
| 剧情人物（全身、半身、头像各 24） | 72 |
| 剧情插画 `story_illustration` | 21 |
| 结局插画 `ending_illustration` | 19 |
| 结局说话人 `ending_speaker` | 8 |
| 单挑舞台 `hd2d_duel_stage` | 6 |
| 海上港口补给 `hd2d_sea_port_supply` | 1 |

完整逐项清单见工具输出的 `coverage/art_coverage.md`。

## 四、还没覆盖

- **结局与剧情演出没有走严格模式**：场景夹具在结局前结束，剧情演出由 StoryDirector 播放，不经 ScenarioViewHarness。需求清单已列出结局与剧情缺的 120 项（剧情人物 72、剧情插画 21、结局插画 19、结局说话人 8 等），但运行时的严格缺图没有实测。
- **没在导出的发布包里跑到标题以后**：导出包不带测试夹具，只能冒烟到标题；港口以后的严格走查是在源码工程里用同一严格规则跑的。
- 冒烟是无头 `gl_compatibility`，没截发布包的 HD 界面画面；HD 皮肤默认值由 #461 的单测覆盖。
