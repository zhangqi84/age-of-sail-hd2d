# 简体文案复核：机检、复核记录与批次

依据 [DEC-TEXT-REVIEW](../product-decisions.md)（#233），工作包 M6-A #232，任务 #234。本文说明分级复核用到的工具、复核记录怎样存储和合进数据、批次怎样划分，以及首次全量机检的结果。译名对照表见 [glossary.md](glossary.md)。

## 1. 分级复核与工具

| 级别 | 做什么 | 工具 |
|---|---|---|
| 1 机检 | 全量检查字库覆盖、控制符与占位符、文本绑定、长度风险、简繁结构 | `tools/text/checks.py` |
| 2 主导预审 | 按批次逐条对照繁体原文，标出问题条目 | `tools/text/export_review.py` 导出本地审阅页 |
| 3 用户审 | 主导标出的条目、全部新写文案、按批随机抽样 | 同上 |
| 记录 | 审定条目记为 `approved`，记复核人、批次、日期 | `content/text/review/records/` + 内容构建合并 |

```sh
# 机检（输出只含 text_id、检查项与数字/码位，可附在 Issue/PR）
python tools/text/checks.py --data <构建输出>/data --out <scratchpad>/machine-check.json
# 主导预审导出（含原文，只能写到 scratchpad 或 local/，脚本拒绝写进仓库其他位置）
python tools/text/export_review.py --data <构建输出>/data --out <scratchpad>/text-review
# 复核覆盖统计
python tools/text/review.py status --data <构建输出>/data
# 重新生成译名对照表（保留人工填写的建议、状态、依据）
python tools/text/glossary.py --data <构建输出>/data --research <研究 exports 目录>
```

## 2. 机检项

| 检查项 | 严重度 | 含义 |
|---|---|---|
| `font_missing` | error | 字符不在运行时字库里。字库以 `content/fonts/font_config.json` 为准（与 `FontResolver` 同源）：简体查 `fusion-pixel-12px-monospaced-zh_hans.otf`，繁体与繁体原版查 `fusion-pixel-12px-monospaced-zh_tw.otf`。只解析 cmap，映射到 .notdef 的不算覆盖 |
| `glyph_marker` | error | 转录里仍是未定字形的原字码标记 `⟦CODE:xxxx⟧`，游戏会原样显示 |
| `placeholder_mismatch` | error | 简体（或校勘后繁体）的占位符格式、来源、个数、顺序与繁体原文不一致；剧情改写的占位符集合与被改写原文不一致 |
| `control_mismatch` | error | 控制符种类或原字节序列与繁体原文不一致 |
| `control_position` | error | 控制符位置越出文本或顺序倒置 |
| `control_order` | error | 控制符与占位符的相对先后与原文不一致 |
| `binding_missing` | error | 数据表、初始状态、剧情事件、界面别名、剧情改写、`core/`/`game/` 代码里引用的 text_id，或代码里引用的 `ui:` 键，在某个语言包里不存在 |
| `structure_mismatch` | error | 三个中文包条目集合、`name_parts`、绑定/控制/字面量/来源 SHA 不一致；界面包、改写包简繁的键集合与别名结构不一致 |
| `exceeds_field` | error | 定长字段超容量（NAME.TBL 姓名片段最多 12 字节宽） |
| `binding_unbound` | warning | 界面键标了 `binding_status: unbound/blocked`，尚未绑定原文 |
| `length_grew` | warning | 简体比繁体原文宽（整条或某行；繁体 Big5 一字两字节，宽度即原文跨度） |
| `length_new_copy` | warning | 剧情改写比被改写原文宽；`ui:menu.*` 新写菜单文案比原版最宽菜单文案宽 |
| `residual_traditional` | warning | 简体正文残留繁体字（单字 OpenCC 转换会变的字） |
| `non_chinese_converted` | warning | 含假名的图像文字被繁简转换改了字形 |
| `legacy_punctuation` | info | 用了原版句点 `․`（U+2024） |
| `trailing_padding` | info | 行尾有补齐空格 |

原版正文由文本框自动折行，没有统一行宽，所以长度风险以“比原文宽”判定，不设绝对行宽。

## 3. 复核记录的存储

全部是**只新增**的项目自有数据，不改原版字节层、text_id 与已有文本：

- `content/text/review/batches.json`：批次划分（第 4 节），由 `tools/text/review.py plan` 生成。每批只记 `sources`、首末 text_id、条数和成员列表 SHA；成员由当前文本按“来源 + 首末 text_id”重算，不入库原文。
- `content/text/review/records/<批次 ID>.json`：该批的 approved 记录。

```json
{
  "schema": "text_review_records",
  "version": 1,
  "batch": "07-menu-1",
  "records": [
    {
      "text_id": "dos-zh:MENU.DAT:byte:000008B8",
      "locale": "zh_Hans",
      "status": "approved",
      "reviewer": "用户",
      "date": "2026-10-20",
      "sha256": "<复核时简体条目的指纹>"
    }
  ]
}
```

- **指纹**：简体条目 `text`、`controls`、`bindings` 的规范 JSON 的 SHA-256（`review.fingerprint`），不含原文。文本之后若被修改（例如按对照表替换译名），指纹不再匹配，该条自动退回 `machine` 并在统计里记为 `stale`，必须重新复核。
- 复核对象：原版简体包全部条目、界面包里自有文案（有 `text`、无 `text_id`/`variants` 的键）、剧情改写包全部条目。界面别名键随所引原文复核，不单独成条。
- 记录文件格式不对、缺复核人或日期、同一 text_id 重复、指向不存在的文本时，内容构建直接报错。

### 署名与“待线 3 复核”

界面文案由各线拟稿，线 3（文本线）复核。各线用本机脚本 `review_fix.sh` 补记录：

- 线 3 跑时署“文本线（Claude）”。
- 别的线跑时署自己的线名，依据自动加“待线 3 复核”，表示线 3 还没看过。线 3 复核后改署文本线，依据写“线 3 于 MM-DD 复核（原依据：……）”。
- 线 3 已在会话里就这些键回过复核意见、别的线照意见改字时，带 `LINE3_OK=<MM-DD>`（线 3 回意见的日期）跑，直接署文本线。**只在线 3 确实回过意见时才能用**，初稿不得用，不得自己给自己署名；每次使用记进线 3 的本机日志，线 3 抽查。
- `python3 tools/text/pending_line3.py [--list]` 统计仍带“待线 3 复核”的记录（简体记录与繁体改写都查）。`tools/ci/lint.py` 每次打印这个条数，但不因此失败。
- **出 RC 包前的硬闸**：`python3 tools/text/pending_line3.py --strict` 非 0 即失败，待线 3 复核必须为 0（主导 2026-11-27 定）。

### 合进数据

内容构建的 `text` 步骤读取上述文件：

- 指纹匹配的简体条目写成 `"review": "approved"`，并加 `"review_record": {"batch", "reviewer", "date"}`；其余保持 `"review": "machine"`。界面包与剧情改写包的简体输出（`data/text/ui/zh_hans.json`、`data/text/story_modern/zh_hans.json`）同样处理；仓库里的源文件不改。
- `data/text/index.json` 与构建报告的 `counts.review` 给出覆盖统计：`total`、`approved`、`machine`、`stale`、`misfiled`（记录批次与当前划分不符）、`batches`、`outdated_batches`（成员条数或 SHA 已变的批次）、`unbatched`，以及逐批 `by_batch`。
- `tools/ci/ui_coverage.py` 报告增加 `review_counts`（界面包源文件的审校标记分布）。
- `zh_Hant`、`zh_Hant_original` 的 `approved` 表示原文层（原版转录与已审校勘），不经本流程。发布构建要求默认语言（简体）全部 `approved`（[K04](../architecture/modules/text.md) §4）。

### 繁体显示层改写（DEC-ORIGINAL-TEXT-FIX）

原版中文把意思译反的句子（例如 RC-104：委托进度追问选“是”走放弃分支，原文却问“还做吗”），按用户 2026-10-29 定的 DEC-ORIGINAL-TEXT-FIX 改回原意，规则不变：

- 简体照常写 `rewrite` 复核记录（`records/<批次>.json`）。
- 繁体显示层（`zh_Hant`）的改写写在 `content/text/review/zh_hant_rewrites.json`（schema `text_hant_rewrites`），字段与简体 `rewrite` 相同，另加必填 `basis`（写明理由与 DEC 编号）。构建只改 `zh_Hant` 包，条目附 `rewrite_record`；`zh_Hant_original` 保留原文。
- 繁体没有复核状态可以退回，所以改前指纹对不上时不记 stale，直接报错，构建失败。生成记录用 `tools.text.review.make_hant_rewrite`（定稿用 ⏎ 标出换行控制的位置）。
- 统计里 `counts.review.zh_hant_rewritten` 列出改写的 text_id。

## 4. 批次划分

按来源文件或场景分组，每组均分成 200–400 条一批；不足 200 条的来源与相邻场景合批。新增来源（如扩展包文本）必须先在 `tools/text/review.py` 的 `GROUPS` 登记，否则 `plan` 报错。**已开审的批次不要重新切分**；之后新增的文本若落进已有批次范围，该批会标 `outdated`，由主导决定补审方式。

当前 24 批，共 9629 条（原版 7401 + 第 24 批现代新写文案 2228）。条数以 `content/text/review/batches.json` 为准；第 24 批随新写文案增长，下表是 2026-11-28 的数：

| 批次 | 范围 | 条数 |
|---|---|---:|
| 01–03 | 主程序界面、表项与提示（MAIN.EXE） | 395 / 394 / 394 |
| 04–06 | 城市、设施与航海对话（MESSAGE.DAT） | 341 / 341 / 340 |
| 07 | 菜单文案（MENU.DAT） | 289 |
| 08 | 发现物名称与说明（COLONY.DAT） | 200 |
| 09 | 随机姓名片段与物品说明（NAME.TBL、ITEM.MES） | 292 |
| 10 | 序章、片头片尾、结局与图像文字（SNR0.MES、OPEN.EXE、END.EXE、KOUKAI2.DAT、图像转录） | 304 |
| 11–13 | 剧情脚本 SNR1.MES | 392 × 3 |
| 14–16 | 剧情脚本 SNR2.MES | 306 / 306 / 305 |
| 17–18 | 剧情脚本 SNR3.MES | 266 × 2 |
| 19 | 剧情脚本 SNR4.MES | 234 |
| 20 | 剧情脚本 SNR5.MES | 326 |
| 21–23 | 剧情脚本 SNR6.MES | 309 / 309 / 308 |
| 24 | 现代新写文案（界面包、剧情改写包） | 2228 |

第 24 批全部是新写文案，按 DEC-TEXT-REVIEW 须由用户全审。

### 合并 main 后的批次冲突

改界面文案或剧情改写包的 PR 都会改第 24 批的条数和指纹，几个 PR 先后合入时，`batches.json` 和 `records/24-new-copy-1.json` 会冲突。在合入 main 的工作树根目录运行：

```bash
python -m tools.text.rebatch --stage
```

- 复核记录冲突：取两侧并集；同一 text_id 两侧都有时取日期较新的一条，日期相同取本分支一侧。
- `batches.json`：只按仓库里的界面包、剧情改写包重算第 24 批的条数与 `ids_sha256`，不需要构建数据。首末 text_id 只放宽、不收窄。原版来源的批次不动。
- 某个 PR 删了界面键或剧情改写键时，指向它的旧复核记录会让构建失败：命令会删掉这类记录，并在输出 JSON 的 `pruned` 里列出。原版文本的记录不动。
- `--stage` 会把改动的文件 `git add`。结果只由当前文件决定，重复运行不再改动任何文件。

这一步只修批次，不生成复核记录：新文案仍要先审、再 `confirm`。

## 5. 首次全量机检结果

数据版本 `m2-3089a071774d9725d9f4bd83`（本任务构建）。条目数按（语言, text_id）计。

| 检查项 | 严重度 | 简体 | 繁体 | 繁体原版 | 说明 |
|---|---|---:|---:|---:|---|
| `font_missing` | error | 684 | 2163 | 2099 | 简体缺 83 个码位，繁体缺 164 个，见下 |
| `glyph_marker` | error | 3 | 3 | 3 | SNR3、SNR5 共 3 条含 `⟦CODE:D8C6⟧` |
| 占位符、控制符、绑定、结构、定长字段 | error | 0 | 0 | 0 | 全部通过；引用 text_id 5548 个，来自 35 个文件 |
| `binding_unbound` | warning | 19 | — | — | 界面键尚未绑定原文（既有登记） |
| `length_grew` | warning | 0 | 0 | — | 逐字转换不改变宽度 |
| `length_new_copy` | warning | 1 | 1 | — | 剧情改写 `story:modern.snr1_00000032.mentor` 比原文宽 |
| `residual_traditional` | warning | 2 | — | — | 发现物“乾陵”（专名，误报）、`ui:help.sea` 含“報” |
| `non_chinese_converted` | warning | 1 | — | — | 结局日文图像文字（ENDGRP 054–055）被转成简体字形 |
| `legacy_punctuation` | info | 3754 | — | — | 原版句点 `․` |
| `trailing_padding` | info | 254 | — | — | 行尾补齐空格（多为发现物、物品说明） |

**字库缺字是最大的问题**：当前 Ark Pixel 12px 等宽字库缺“然、热、杀、班、势、即、姿、恐、施、旅、既、概……”等常用字（简体 83 个码位，繁体还缺“沒、艦、錢、幣、擊……”共 164 个）。游戏在桌面上可能由引擎的系统字体回退补字，但字形风格不一致，移动端回退结果也不可控。需要另开任务决定：换字库/补字、合成后备字库，或接受系统回退。

> **已处理（#243）**：运行时字库整体换成 Fusion Pixel Font 12px 等宽 v2026.10.16（OFL-1.1，以 Ark Pixel 为基础补齐 CJK）。换库后汉字全部覆盖，只剩 4 个 Big5 兼容符号未收录，由构建期字形兼容映射处理（见第 6 节），`font_missing` 降为 0。

全部问题清单（只含 text_id 与检查项）随审阅导出放在 scratchpad 的 `text-review/machine-check.json`，不入库。

## 6. 字形兼容映射（glyph_compat，#243）

原版 Big5 文本转成 Unicode 时，少数符号落在兼容区码位上，运行时字库 Fusion Pixel 没有收录，直接显示会画成方框。内容构建的 `text` 步骤按 `content/text/glyph_compat.json` 把它们换成字库里有的等价字符，对 `zh_Hant_original`、`zh_Hant`、`zh_Hans` 三个显示层都生效：

| 原码位 | 替换为 | 原版用法 |
|---|---|---|
| U+223C `∼` | U+FF5E `～` | 数值范围，如“５～１０公尺” |
| U+FE52 `﹒` | U+00B7 `·` | 人名分隔 |
| U+FE51 `﹑` | U+3001 `、` | 口吃语气里的停顿 |
| U+2117 `℗` | `(P)` | 结局图像文字里的录音版权行 |
| U+2022 `•` | U+00B7 `·` | 人名间隔号；字库有字形，但与现代文案、简体的“·”不统一（2026-12-06 主导定）。原版句点 U+2024 `․` 按 TEXT-16 保留，不在此表 |

- 这是渲染修正，不是产品差异：只换显示码位，不改文意。
- 每个条目的 `source_sha256` 和原始字节层不变；控制符位置随替换长度同步平移（`℗`→`(P)` 多 2 个字符），占位符不受影响。
- 每次替换在 `data/text/index.json` 的 `glyph_compat` 里登记一行：`kind`（固定为 `glyph_compat`）、`text_id`、`locale`、`from`、`to`、`count`、`reason`；`counts.glyph_compat` 是登记行数。
- 映射在复核合并之前执行，复核指纹按替换后的显示文本计算。
- 以后换字库或发现新的未收录兼容符号，只在映射表里加一行，并写明理由。

## 7. 按地区改写的台词（已批准的产品差异）

### 中国港口的道观（DEC-2026-10-21，10-22）

图块组 4（中国）的教会改为道观，画面、店员和对话同步改。文本侧的做法：

- 台词：`core/flows/economy/facilities/facility_text.gd` 的 `FacilityText.church(code, tileset)` 在组 4 把原版消息号换成道观键，其他组照原版取 MESSAGE.DAT。组 2 的清真寺仍是原版 802..808。原版消息号的选取、随机、扣款与参数位都不变。

  | 原版号 | 用途 | 道观键 |
  |---|---|---|
  | 90 | 拒绝伊斯兰国主角（沿用教会判定） | `ui:facility.taoist.refuse` |
  | 92 | 祈祷 | `ui:facility.taoist.pray` |
  | 93 | 捐献金额询问 | `ui:facility.taoist.donate` |
  | 94 | 捐献答谢（现金除以捐款大于 10） | `ui:facility.taoist.thanks` |
  | 95 | 捐献答谢（现金除以捐款不超过 10） | `ui:facility.taoist.thanks_generous` |
  | 96 | 离开时告别 | `ui:facility.taoist.farewell` |

  原版 91“欢迎你来到神的面前”在中文流程里没有调用，所以不改写。
- 设施名与称呼：`FacilityView.icon_key` 在组 4 返回 `church_taoist`（#442），名牌和 HD 标题显示 `ui:facility.name.church_taoist`（道观），店员称呼取 `ui:facility.speaker` 的 `church_taoist` 变体（道士）。图标、背景与道士立绘见 `docs/art/facilities.md` 的中国变体。
- 用语：道士自称“贫道”，称主角“施主”，用“无量天尊”“福生无量天尊”、三清、真武大帝、香火钱、功德等词，不出现神、主、天国、阿门等基督教用语。简繁两套都写，复核记录在 `24-new-copy-1`。
