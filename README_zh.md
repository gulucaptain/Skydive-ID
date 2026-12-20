<div align="center">

# <img src="assets/logo.png" height="44" align="top" alt="logo"> Skydive ID

### 只有你的声音，才能叫动 Skydive

给 Skydive 语音助手加上指纹与声纹鉴权　|　macOS 菜单栏小工具　|　全部本机处理

<p>
<a href="README.md"><img src="https://img.shields.io/badge/README-English-3F5BD8?style=flat-square&labelColor=2D3348&logo=readme&logoColor=white" alt="English"></a><a href="https://github.com/gulucaptain/Skydive-ID/stargazers"><img src="https://img.shields.io/github/stars/gulucaptain/Skydive-ID?style=flat-square&label=Stars&labelColor=2D3348&color=F0A500&logo=github&logoColor=white" alt="Stars"></a><a href="https://github.com/gulucaptain/Skydive-ID/releases/latest"><img src="https://img.shields.io/badge/macOS-14%2B-D97757?style=flat-square&labelColor=2D3348&logo=apple&logoColor=white" alt="macOS 14+"></a><a href="#-安装"><img src="https://img.shields.io/badge/Apple_Silicon_·_Intel-universal-D97757?style=flat-square&labelColor=2D3348&logo=swift&logoColor=white" alt="Universal"></a><a href="https://github.com/gulucaptain/Skydive-ID/releases"><img src="https://img.shields.io/badge/version-v1.0-6E7781?style=flat-square&labelColor=2D3348&logo=semver&logoColor=white" alt="Version"></a>
</p>

<img src="assets/preview.png" width="88%" alt="Skydive ID 概览">

</div>
<br>

在办公室用 Skydive 语音控制电脑，最怕的不是它听不懂，而是它太听话。Skydive 的提问没有鉴权，谁开口都算数：旁边同事一句“放首歌”，它也照做。Skydive ID 夹在麦克风和 Skydive 中间，用指纹、声纹或两者一起确认是你在提问，才把声音转发给 Skydive。没通过鉴权的声音，Skydive 听到的只是静音。

> [!TIP]
> **按一次指纹，管 3 分钟**：开口后 8 秒内轻触 Touch ID，等待期间的语音先在内存里暂存，通过后按原速发出，开头的话不会丢。之后每次检测到人声，授权都会续到 3 分钟后。离开座位时点「立即锁定」即可。

## ⚡ 快速开始

1. 从 [Releases](https://github.com/gulucaptain/Skydive-ID/releases/latest) 下载 `Skydive-ID-1.0.pkg` 并安装，按提示重启。安装包自带 **Skydive Mic** 虚拟麦克风，无需另装音频驱动或模型。
2. 打开 **Skydive ID**，在「权限」页允许麦克风，记下虚拟麦克风的名称。
3. 在「连接 Skydive」选择实体麦克风和验证方式，点 **开始使用吧**。把 Skydive 的输入设为刚才的虚拟麦克风，先确认关闭时 Skydive 听不到声音，再开始提问。

详细步骤、排错和卸载见[用户指南](Docs/Guide.md)。

## ✨ 功能

<table>
<tr>
<td width="33%" valign="top">

### 👆 指纹授权自动续期
开口后 8 秒内完成 Touch ID。验证通过后，每次检测到人声续期 3 分钟，菜单里能看到剩余时间。

</td>
<td width="33%" valign="top">

### 〰️ 声纹鉴权
朗读约 12 秒完成注册。之后每段语音都和你的声纹比对，只转发匹配的片段。

</td>
<td width="33%" valign="top">

### 🔀 三种模式，随时切换
仅指纹、仅声纹、指纹 + 声纹。切换模式会清空旧授权。

</td>
</tr>
<tr>
<td width="33%" valign="top">

### 🎙 自带虚拟麦克风
安装包附带 Skydive Mic 驱动，源码就在本仓库。已经装了 BlackHole 2ch 的电脑会继续沿用它。

</td>
<td width="33%" valign="top">

### 📏 多距离补录
可选补录近距离、办公距离、远距离三档声纹，以及“暂停”“确认”这类短指令。

</td>
<td width="33%" valign="top">

### 🔒 全部本机处理
没有账号、遥测或云端识别。不主动保存原始录音，只保存声纹特征。指纹由 macOS 处理。

</td>
</tr>
</table>

## 🧠 工作原理

```
实体麦克风 ──▶ Skydive ID ──▶ Skydive Mic（虚拟麦克风）──▶ Skydive
                  │
                  ├─ Silero VAD        检测人声片段
                  ├─ Touch ID          LocalAuthentication，默认使用系统提示
                  └─ ERes2NetV2        说话人特征，经 sherpa-onnx 推理
```

* **音频路由**：开始使用后，只有通过鉴权的音频帧会写入虚拟麦克风，其余时间输出静音。正常退出时尝试恢复原来的输入设备。
* **指纹授权**：第一次开口请求 Touch ID，期间语音暂存在内存里。通过后按原速发出，取消、超时或未通过则丢弃。锁屏、睡眠和切换用户会停止转发。
* **声纹比对**：默认阈值 0.50，可在「试说与校准」里调整。分数不是身份概率。
* **菜单栏状态**：白色待机，蓝色准备中，橙色已请求 Touch ID，绿色通过，红色未通过。

## 🚀 三种用法

| 模式 | 需要 | 谁的声音会被转发 |
|---|---|---|
| 👆 仅指纹 | Mac 或妙控键盘上的 Touch ID | 授权期间的所有声音，包括旁人 |
| 〰️ 仅声纹 | 约 12 秒声纹 | 和你声纹匹配的片段 |
| 👆 + 〰️ 指纹 + 声纹 | 两者都要 | 授权期间，和你声纹匹配的片段 |

对话时身边有人说话，请选「指纹 + 声纹」。

## 📦 安装

**系统要求**：macOS 14 或更高版本，Apple Silicon 或 Intel。只有指纹模式需要 Touch ID。

```bash
# 与发布页的 SHA256SUMS 核对
shasum -a 256 Skydive-ID-1.0.pkg
```

* 安装包会安装 `Skydive ID.app` 和 Skydive Mic 驱动。安装器提示重启时请重启。
* 请优先使用已签名、公证的正式发行包。若 macOS 提示无法验证来源，请停止安装。
* 升级前先停止 Skydive 监听，从菜单栏退出旧版 Skydive ID。升级会保留旧版的声纹数据，升级后请重新检查输入设备和静音。

## 🛠 从源码构建

需要 macOS 14、Xcode Command Line Tools 和 Python 3。模型和运行库已放在 `Vendor/`，无需额外下载。在仓库根目录运行：

```bash
make verify    # 对照 Vendor/SHA256SUMS 检查依赖
make test      # 构建并运行自动化测试
make package   # 生成安装包，输出到 .build/release/
```

本地构建使用临时签名，未做 Developer ID 签名或公证，不会安装驱动或修改系统输入。详见[构建与测试](Docs/Development.md)和[发布流程](Docs/Release.md)。

<details>
<summary>仓库结构</summary>

| 路径 | 内容 |
| --- | --- |
| Sources/ | SwiftUI 界面、Touch ID、声纹比对、菜单及音频路由 |
| Driver/ | Skydive Mic 的 Core Audio HAL 插件源码和配置 |
| Resources/、Tools/ | 应用配置、图标及生成工具 |
| Vendor/ | 两份模型、通用运行库、C 头文件、许可证及校验值 |
| Installer/、Scripts/ | 安装向导、构建、测试及打包脚本 |
| Tests/、Docs/ | 自动化测试、用户说明及实机验收清单 |

</details>

## ❓ 常见问题

<details>
<summary><b>会保存我的指纹或录音吗？</b></summary>

不会。Touch ID 由 macOS 处理，应用只读取认证结果，当前账户录入的其他手指也能通过。原始语音不主动写入文件。声纹特征未加密保存在 `~/Library/Application Support/VoiceFilter/eres2netv2-v1.json`，可以在「声纹」页清除。详见[本地数据与使用边界](PRIVACY.md)。
</details>

<details>
<summary><b>关闭后 Skydive 还是能听到？</b></summary>

Skydive 的输入必须是虚拟麦克风（Skydive Mic 或 BlackHole 2ch）。如果 Skydive 直接用了实体麦克风，Skydive ID 就控制不了它听到什么。
</details>

<details>
<summary><b>能换一台 Mac 用吗？</b></summary>

可以，但要在新电脑上重新注册。声纹和注册时使用的麦克风绑定，安装包里不带个人声纹。
</details>

## ⚠️ 使用边界

> [!WARNING]
> Skydive ID 用来减少误触发，**不是**身份认证或安全措施。仅指纹模式下，旁人的声音也会续期和转发。重叠语音、录音回放、合成音、短词和环境噪声都可能引发误判；已发出的音频无法撤回。高风险指令请保留独立的确认步骤，需要立刻停下时，直接用 Skydive 的停止按钮。

## 🤝 参与贡献

欢迎提 Issue 和 PR，尤其是实机测试反馈：请附上 Mac 型号、麦克风、所用模式，以及菜单栏里显示的提示。请勿提交个人录音或声纹文件。

## 📄 许可与致谢

Skydive ID 原创代码的授权状态见 [LICENSE.md](LICENSE.md)。第三方组件保留原有许可，详见[第三方组件](THIRD_PARTY.md)，许可文本随附在 `Skydive ID.app/Contents/Resources/licenses`。

| 组件 | 用途 | 许可 |
|---|---|---|
| [sherpa-onnx](https://github.com/k2-fsa/sherpa-onnx) C API 2.0.4 | 本机推理 | Apache-2.0 |
| [ONNX Runtime](https://github.com/microsoft/onnxruntime) 1.28.2 | 模型运行时 | MIT |
| [3D-Speaker ERes2NetV2](https://www.modelscope.cn/models/iic/speech_eres2netv2_sv_zh-cn_16k-common/summary) | 说话人特征 | 见 [THIRD_PARTY.md](THIRD_PARTY.md) |
| [Silero VAD](https://github.com/snakers4/silero-vad) | 人声检测 | MIT |

Skydive ID 能识别用户已安装的 [BlackHole 2ch](https://github.com/ExistentialAudio/BlackHole)，但不包含其代码或安装程序。Skydive ID 不包含 Skydive 本体。

<div align="center">

<a href="https://star-history.com/#gulucaptain/Skydive-ID&Date"><img src="https://api.star-history.com/svg?repos=gulucaptain/Skydive-ID&type=Date" width="600" alt="Star history"></a>

</div>
