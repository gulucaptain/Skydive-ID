# 第三方组件

运行时库和模型沿用 Skydive ID 0.11.8 的文件。校验值见仓库中的 Vendor/SHA256SUMS。
各组件适用其原有许可，随包文本位于应用的 Contents/Resources/licenses。

| 组件 | 用途 | 上游与随附文件 |
| --- | --- | --- |
| sherpa-onnx C API 2.0.4 | 本地推理接口及头文件 | [k2-fsa/sherpa-onnx](https://github.com/k2-fsa/sherpa-onnx) · Apache-2.0 · sherpa-onnx.txt |
| ONNX Runtime 1.28.2 | 运行 ONNX 模型 | [Microsoft ONNX Runtime](https://github.com/microsoft/onnxruntime) · MIT · onnxruntime.txt |
| Silero VAD | 本地人声检测 | [snakers4/silero-vad](https://github.com/snakers4/silero-vad) · MIT · silero-vad.txt |
| ERes2NetV2 | 中文声纹特征提取，16 kHz，192 维 | [模型来源](https://www.modelscope.cn/models/iic/speech_eres2netv2_sv_zh-cn_16k-common/summary) · [3D-Speaker 项目](https://github.com/modelscope/3D-Speaker) · 项目许可证 Apache-2.0 · 3D-Speaker.txt |

ERes2NetV2 的来源取自 ONNX 文件中的元数据。项目代码许可与具体权重的发布授权需分别核对。
模型文件保留原始内容，应用构建时重新签名两个动态库。

Skydive Mic 由本仓库的 Driver/SkydiveMic.c 构建。应用能识别用户已安装的
[BlackHole 2ch](https://github.com/ExistentialAudio/BlackHole)，不包含其代码、驱动、安装程序或图标。
BlackHole 是 Existential Audio Inc. 的产品。Skydive ID 不包含 Skydive 本体。

Microsoft 另行提供 [ONNX Runtime 第三方声明](https://github.com/microsoft/onnxruntime/blob/main/ThirdPartyNotices.txt)。
对外分发前请对照实际构建版本核实转授权和所需声明。
