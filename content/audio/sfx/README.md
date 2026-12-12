# 原版效果音本地构建说明

本开源仓库**不包含**任何由原版游戏 `MAIN.EXE` / `FMDRV.COM` 派生的效果音成品（`sfx_0.ogg` ～ `sfx_7.ogg`）。

运行时只加载内容流水线输出到 `data/sfx/` 的文件。玩家拥有合法取得的正版 DOS 中文版原件后，执行 `tools/build_content.py`（`sfx` 步骤）即可在**本机**根据 FM 音色参数与驱动时序合同离线合成这 8 个效果音，并连同 `data/sfx/index.json` 一并输出。

- 参数：48000 Hz、单声道、16 位小端参考 PCM、Vorbis quality 0.4；
- 暴风雨音效（`sfx_4.ogg`）自动搜索完整波形周期并记录无缝循环区间；
- 本目录保留 `.gdignore`，避免引擎重复导入。
