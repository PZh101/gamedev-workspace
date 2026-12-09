# 音效素材授权清单

所有素材均为 **CC0（公有领域）**，可商用、无需署名；本清单仅作来源溯源。

| 文件（`assets/audio/` 下） | 来源 | 许可证 |
|---|---|---|
| `ui/*.ogg`（click / confirmation / back / close） | https://kenney.nl/assets/interface-sounds | CC0（见 `LICENSE-Kenney.txt`） |
| `impact/impactMetal_medium_*.ogg` | https://kenney.nl/assets/impact-sounds | CC0（见 `LICENSE-Kenney.txt`） |
| `engine/engine_idle.wav`（怠速层，基频 44Hz） | https://opengameart.org/content/racing-car-engine-sound-loops （原文件 `loop_0.wav`） | CC0 |
| `engine/engine_low.wav`（低速层，基频 61Hz） | 同上（原文件 `loop_1.wav`） | CC0 |
| `engine/engine_mid.wav`（中速层，基频 65Hz） | 同上（原文件 `loop_2.wav`） | CC0 |
| `engine/engine_high.wav`（高速层，基频 71Hz） | 同上（原文件 `loop_3.wav`） | CC0 |
| `ambient/wind_loop.ogg` | https://opengameart.org/content/wind （原包 `Wind.ogg`） | CC0 |
| `ambient/rain_loop.ogg` | https://opengameart.org/content/rain-loopable （原包 `1.ogg`） | CC0 |

检索与下载日期：2026-12-07。逐条确认过来源页面的授权标记均为 CC0；
`wind` 与 `rain-loopable` 两个来源页未提供独立 license 文本，以 OGA 页面的 CC0 标记为准。

> 注意：OGA 上另一款《Car Engine Loop 96kHz》为 **CC-BY 3.0**（需署名），未采用；
> 若后续替换素材，请保持 CC0 口径并同步更新本表。

## 引擎分层循环素材的加工说明

`engine_idle/low/mid/high.wav` 四段素材由 OGA 原文件经 `tools/engine_loop_fix.mjs` 加工：

1. **容器修复**：原文件的 chunk 布局非标准（`fmt` 之后是 `LIST` 元数据块，
   原始 PCM 直接跟在后面、没有 `data` 块），Godot 的 WAV 导入器读不到，
   导入结果是 0 帧 —— 等于素材一直是坏的。工具重写为标准 RIFF/WAVE。
2. **起点校正**：PCM 起点不在块边界上，前面几个字节是元数据尾巴。
   工具按「整段最大阶跃最小」定位到真实音频起点。
3. **无缝循环**：原始录音的切片起点落在波形中间，直接循环会"咔"一声。
   工具对首尾做 8ms 等功率交叉淡化，使循环回到开头时波形自然延续。
   加工后接缝跳变 0.006~0.011，低于素材内部相邻样本差的常态量级。

> 两段来自爱给网（aigei.com）的引擎音效（`engine_daily` / `engine_v8_idle`）
> 授权未确认，且素材本身是"整段加速→减速"的一次性录音 —— 循环播放必然
> 反复出现"加速再减速"，与实际驾驶状态无关，因此已不再使用并从项目中移除。
