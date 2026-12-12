# 人工音频夹具

`sine_440.ogg` 是测试专用人工440Hz、48000Hz、单声道、半秒的低音量正弦波，不含原版音乐。

生成PCM：`sample[i] = trunc(2000*sin(2*pi*440*i/48000))`，i为0..23999，逐样本little-endian有符号16bit。用项目离线音乐工具的 `encode input.pcm output.ogg`（libVorbis 1.3.7）编码。测试仅证明原字节解码、清单完整性及播放器行为，不证明原版声音等价。
