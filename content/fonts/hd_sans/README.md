# HD-2D 界面字库：思源黑体子集（NK2 Han Sans）

用于 HD-2D 皮肤的界面文字（docs/art/ui-hd2d.md §3）；像素界面与忠实 2D 视图仍用 `../fusion_pixel/`。运行时经 `content/fonts/font_config.json` 的 `hd` 段引用：

| 语言 | 正文（Medium） | 标题（Bold） |
|---|---|---|
| `zh_Hans` | `nk2_han_sans_sc_medium.otf` | `nk2_han_sans_sc_bold.otf` |
| `zh_Hant` | `nk2_han_sans_tc_medium.otf` | `nk2_han_sans_tc_bold.otf` |

## 来源

- 上游：adobe-fonts/source-han-sans 官方发布 2.005R（2025-06-18），https://github.com/adobe-fonts/source-han-sans/releases/tag/2.005R
- 压缩包（2026-10-21 下载，用户批准；原件只放在本机隔离目录，不入库）：

| 文件 | 大小（字节） | SHA256 |
|---|---|---|
| `09_SourceHanSansSC.zip` | 95177106 | `ef7364f7ac2564be1ae9c1d74276de2653fe38b73449070398c4fc0b7e032ff1` |
| `10_SourceHanSansTC.zip` | 95332943 | `28058dc7d729560c5fa5c850e7298905cac8de55c1e33cfd5cb13e3d7408989e` |

- 取用：SC 包 `OTF/SimplifiedChinese/SourceHanSansSC-{Medium,Bold}.otf`，TC 包 `OTF/TraditionalChinese/SourceHanSansTC-{Medium,Bold}.otf`。逐个 SHA256 见 `source.json`，`tools/ci/check_lfs_real.py` 按它核对。
- `.otf` 走 Git LFS（见 `.gitattributes`）。

## 子集化

- 工具：`tools/text/build_hd_fonts.py`，依赖 fontTools（MIT，只在构建时用，不随游戏分发）。
- 取字：运行时文本（内容构建产物 `data/text/`）与仓库内 `content/text/`、`content/text_supplements/` 的全部字符串，加固定基础集（ASCII、常用标点、全角符号、罗马数字、箭头、几何符号，以及界面代码里直接写的数学减号 −、对勾 ✓、扑克花色 ♠♥♦♣），再加常用汉字基底：GB2312 全部 6763 个汉字与 Big5 常用字 5401 个（合并去重 8836 个）。基底保证玩家自己输入的名字和新文案里的常用字都有字形，不必每次加文案都重建。共 9978 个码位，列在 `charset.txt`；字库实际收录 9703 个，其余 275 个是基础集里思源黑体本来就没有的符号。四个字库文件合计约 20.4 MB（加基底前 7.4 MB）。
- 游戏文本里只有原版句点 U+2024（․，繁体文本约一万二千处，也当小数点）思源黑体没有。生成时复制同一字库的 U+2027（‧）字形、整体下移 180 单位（em=1000）作为 U+2024，贴近原版点阵 1.PAT:5 的低位点（TEXT-16）；文本不改。方案对比见 `docs/art/hd-font-period-options.png`（2026-10-25 用户选定 B），重建后对照见 `docs/art/hd-font-period.png`。
- 文本更新后重跑：

```bash
python3 -I tools/text/build_hd_fonts.py --archives <隔离目录> --text <data/text>
```

- 只核对是否需要重跑（不写文件）：`python3 -I tools/text/build_hd_fonts.py --check --text <data/text>`。

## 许可证与改名

- `ofl.txt`：上游 `LICENSE.txt` 原样复制，SIL Open Font License 1.1，保留字体名 “Source”。
- 子集化属于 OFL 所说的修改版本，按 OFL 第 3 条不得再用保留字体名。名称表的族名、全名和 PostScript 名改为 “NK2 Han Sans SC/TC”；版权、许可记录原样保留。
- 致谢与许可全文登记在 `THIRD_PARTY_NOTICES.md`、`tools/export/build_notices.py`。
