# 运行时字库：Fusion Pixel Font 12px 等宽

#243 起替换原先的 Ark Pixel 12px。Fusion Pixel 以 Ark Pixel 为基础，用其他开源像素字库补齐 CJK 字符，画风一致。运行时只经 `content/fonts/font_config.json` 引用：

| 语言 | 文件 |
|---|---|
| `zh_Hans` | `fusion-pixel-12px-monospaced-zh_hans.otf` |
| `zh_Hant`（含繁体原版） | `fusion-pixel-12px-monospaced-zh_tw.otf`（沿用 Ark Pixel 时的 zh_tw 变体） |

## 来源

- 发布页：https://github.com/TakWolf/fusion-pixel-font/releases/tag/2026.10.16
- 版本：2026.10.16（下载时的最新稳定版）
- 压缩包：https://github.com/TakWolf/fusion-pixel-font/releases/download/2026.10.16/fusion-pixel-font-12px-monospaced-otf-v2026.10.16.zip
  - 大小 35150700 字节
  - SHA256 `42082847da7973b03d666bf6e47d3bd40d5a973e8d0f8ad286d321e6602c916d`
- 入库文件（逐个 SHA256 见 `source.json`，CI 的 `tools/ci/check_lfs_real.py` 按它核对）：
  - `fusion-pixel-12px-monospaced-zh_hans.otf`：`c557a18bf3540a318a0dee16ca5eec5370f0455d0e050f68cc09a667d94a5ca6`
  - `fusion-pixel-12px-monospaced-zh_tw.otf`：`a8c736bf3f707902449fbd1eff7c8ddd16d9294f3b7219fcdc8ab963acda06f9`
- `.otf` 走 Git LFS（见 `.gitattributes`）。

## 许可证

- `ofl.txt`：Fusion Pixel Font 本身，SIL Open Font License 1.1。
- `licenses/`：压缩包里随附的来源字库许可，原样入库：
  - `ark-pixel/ofl.txt`：Ark Pixel Font，OFL 1.1；
  - `cubic-11/ofl.txt`：俐方體11號（Cubic 11），开头是允许自由使用、复制、分发的附加声明，后面是 OFL 1.1；
  - `galmuri/license.txt`：Galmuri，OFL 1.1。

## 未收录的符号

字库没有收录原版 Big5 文本里的 4 个兼容符号（U+223C、U+FE52、U+FE51、U+2117）。这些符号由内容构建期的字形兼容映射替换，见 [docs/text/review.md](../../../docs/text/review.md) 第 6 节。
