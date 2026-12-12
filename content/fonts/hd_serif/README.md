# 羊皮纸卡片字库：思源宋体子集（NK2 Han Serif）

用于羊皮纸类卡片：委托卡，以后的乙级短讯卡与甲级大事卡（用户 2026-11-03 定“换宋体”）。界面其余文字仍用 `../hd_sans/` 的思源黑体。运行时经 `content/fonts/font_config.json` 的 `hd_serif` 段引用，界面层取 `UiSkinHd.serif()`：

| 语言 | 正文（Medium） | 标题（Bold） |
|---|---|---|
| `zh_Hans` | `nk2_han_serif_sc_medium.otf` | `nk2_han_serif_sc_bold.otf` |
| `zh_Hant` | `nk2_han_serif_tc_medium.otf` | `nk2_han_serif_tc_bold.otf` |

## 来源

- 上游：adobe-fonts/source-han-serif 官方发布 2.003R，https://github.com/adobe-fonts/source-han-serif/releases/tag/2.003R
- 压缩包（2026-11-03 下载，用户批准；原件只放在本机隔离目录，不入库）：

| 文件 | 大小（字节） | SHA256 |
|---|---|---|
| `09_SourceHanSerifSC.zip` | 138632153 | `8f633642eedf9bf23ab3336faa3d03ce1b56c14d654cd25752bc829c05f79f0d` |
| `10_SourceHanSerifTC.zip` | 138791289 | `c3f741e2da0d553ef729404a7be2febb3679245a918a6f47994cd863ddb268b3` |

- 取用：SC 包 `OTF/SimplifiedChinese/SourceHanSerifSC-{Medium,Bold}.otf`，TC 包 `OTF/TraditionalChinese/SourceHanSerifTC-{Medium,Bold}.otf`。逐个 SHA256 见 `source.json`，`tools/ci/check_lfs_real.py` 按它核对。
- `.otf` 走 Git LFS（见 `.gitattributes`）。

## 子集化

- 工具与取字规则同 `../hd_sans/README.md`：`tools/text/build_hd_fonts.py --family serif`。共 9969 个码位，列在 `charset.txt`。四个字库文件合计 28379864 字节（约 27.1 MiB），即包体增量。
- 原版句点 U+2024 的补字形处理与黑体相同（复制 U+2027 下移 180 单位）。
- 文本更新后重跑：

```bash
python3 -I tools/text/build_hd_fonts.py --family serif --archives <隔离目录> --text <data/text>
```

## 许可证与改名

- `ofl.txt`：上游 `LICENSE.txt` 原样复制，SIL Open Font License 1.1，保留字体名 “Source”。
- 子集化属于 OFL 所说的修改版本，名称表的族名、全名和 PostScript 名改为 “NK2 Han Serif SC/TC”；版权、许可记录原样保留。
- 致谢与许可全文登记在 `THIRD_PARTY_NOTICES.md`、`tools/export/build_notices.py`。
