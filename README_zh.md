<div align="center">

# <img src="assets/logo.png" height="44" align="top" alt="logo"> Skydive ID

### 只有你的声音，才能叫动 Skydive

给 Skydive 语音助手加上指纹与声纹鉴权　|　macOS 菜单栏小工具　|　全部本机处理

<p>
<a href="README.md"><img src="https://img.shields.io/badge/README-English-3F5BD8?style=flat-square&labelColor=2D3348&logo=readme&logoColor=white" alt="English"></a><a href="https://github.com/gulucaptain/Skydive-ID/stargazers"><img src="https://img.shields.io/github/stars/gulucaptain/Skydive-ID?style=flat-square&label=Stars&labelColor=2D3348&color=F0A500&logo=github&logoColor=white" alt="Stars"></a><a href="https://github.com/gulucaptain/Skydive-ID/releases/latest"><img src="https://img.shields.io/badge/macOS-14%2B-D97757?style=flat-square&labelColor=2D3348&logo=apple&logoColor=white" alt="macOS 14+"></a><a href="#-安装"><img src="https://img.shields.io/badge/Apple_Silicon_·_Intel-universal-D97757?style=flat-square&labelColor=2D3348&logo=swift&logoColor=white" alt="Universal"></a><a href="https://github.com/gulucaptain/Skydive-ID/releases"><img src="https://img.shields.io/badge/version-v0.11.0-6E7781?style=flat-square&labelColor=2D3348&logo=semver&logoColor=white" alt="Version"></a>
</p>

<img src="assets/preview.png" width="88%" alt="Skydive ID 概览">

</div>
<br>

在办公室用 Skydive 语音控制电脑，最怕的不是它听不懂，而是它太听话。Skydive 的提问没有鉴权，谁开口都算数：旁边同事一句“放首歌”，它也照做。Skydive ID 夹在麦克风和 Skydive 中间，用指纹、声纹或两者一起确认是你在提问，才把声音转发给 Skydive。没通过鉴权的声音，Skydive 听到的只是静音。

> [!TIP]
> **一次对话只按一次指纹**：指纹模式下，开口时轻触 Touch ID，整段对话放行，停顿 8 秒才算这次聊完。等你按指纹的这几秒，语音先在内存里暂存，通过后按原速发出，开头的话不会丢。

## ⚡ 快速开始

1. 从 [Releases](https://github.com/gulucaptain/Skydive-ID/releases/latest) 下载 `Skydive-ID-<版本>.pkg` 并安装，安装包自带 BlackHole 2ch 虚拟麦克风。
2. 打开 **Skydive ID**，在「权限」页允许麦克风。
3. 选一种鉴权方式，点「开启麦克风」，把 Skydive 的输入设为 **BlackHole 2ch**，然后直接提问。

## ✨ 功能

<table>
<tr>
<td width="33%" valign="top">

### 👆 按对话验证指纹
检测到开口就请求 Touch ID，8 秒内轻触，整段对话放行。停顿 8 秒或满 3 分钟结束本次对话。

</td>
<td width="33%" valign="top">

### 〰️ 声纹鉴权
朗读 12 秒完成注册。之后每段语音都和你的声纹比对，只转发匹配的片段。

</td>
<td width="33%" valign="top">

### 🔀 三种模式，随时切换
仅指纹、仅声纹、指纹 + 声纹。开着麦克风也能在窗口或菜单栏直接切换。

</td>
</tr>
<tr>
<td width="33%" valign="top">

### 🪟 不弹系统大窗
使用 Apple 嵌入式 `LAAuthenticationView`：在窗口内验证，或在鼠标所在屏幕右上角显示小验证条。

</td>
<td width="33%" valign="top">

### 📏 近、中、远三档补录
可选补录 20–30 厘米、50–80 厘米、1–2 米三档声纹，以及“暂停”“确认”这类短指令。

</td>
<td width="33%" valign="top">

### 🔒 全部本机处理
不联网，不保存原始录音，只保存声纹特征。指纹数据始终留在 Secure Enclave 里。

</td>
</tr>
</table>

## 🧠 工作原理

```
实体麦克风 ──▶ Skydive ID ──▶ BlackHole 2ch（虚拟麦克风）──▶ Skydive
                  │
                  ├─ Silero VAD        检测人声片段
                  ├─ Touch ID 会话     LocalAuthentication 嵌入式控件
                  └─ ERes2NetV2        说话人特征，经 sherpa-onnx 推理
```

* **音频路由**：开启麦克风时，系统默认输入切到 BlackHole 2ch，只有通过鉴权的音频帧会写进去。退出时恢复切换前的输入设备。
* **指纹会话**：第一次开口开始一段对话并请求 Touch ID，期间语音在内存暂存。通过后按原速发出，拒绝或超时则丢弃。
* **声纹比对**：默认阈值 0.50。自适应验证开启短指令时最早约 0.45 秒判定（关闭时约 1 秒），之后每约 96 毫秒用最近 512 毫秒复核。固定模式缓冲约 1.63 秒。
* **菜单栏状态**：白色待机，橙色等待或比对中，绿色通过，红色拦截。双验证时指纹和波形各自变色。

## 🚀 三种用法

| 模式 | 需要 | 谁的声音会被转发 |
|---|---|---|
| 👆 仅指纹 | Mac 或妙控键盘上的 Touch ID | 已验证对话期间的所有声音，包括旁人 |
| 〰️ 仅声纹 | 12 秒声纹 | 和你声纹匹配的片段 |
| 👆 + 〰️ 指纹 + 声纹 | 两者都要 | 已验证对话中，和你声纹匹配的片段 |

对话时身边有人说话，请选「指纹 + 声纹」。高级选项里还有「无验证直接传输」，仅供排查使用，需另行确认，也不会被记为默认方式。

<details>
<summary>第一次使用的详细步骤</summary>

| 步骤 | 做什么 |
|---|---|
| 0　权限 | 允许麦克风，确认 BlackHole 2ch 和 Touch ID 显示「已就绪」。麦克风权限只在这一页申请。 |
| 1　选设备 | 选择实体麦克风。先开再关一次麦克风，确认 Skydive 听不到声音。若还能听到，说明 Skydive 直接用了实体麦克风。 |
| 2　选方式 | 仅指纹无需注册。声纹模式需在安静处朗读 12 秒，多距离补录和短指令可跳过。 |
| 3　试说校准 | 在「试说与校准」和另一个人轮流说话。旁人误放时调高阈值，本人短词常被拦时改用短句。 |

</details>

## 📦 安装

**系统要求**：macOS 14 或更高版本，Apple Silicon 或 Intel。只有指纹模式需要 Touch ID。

```bash
# 与发布页的 SHA256.txt 核对
shasum -a 256 Skydive-ID-0.11.0.pkg
```

* 安装包会安装 `Skydive ID.app` 和 BlackHole 2ch 0.7.1 驱动，已装过 BlackHole 2ch 的电脑会跳过驱动。安装器提示重启时请重启。
* 当前为本地临时签名，**未公证**。被系统拦截时，到「系统设置 → 隐私与安全性」底部点「仍要打开」。管理员密码只在系统安装器里输入。
* 升级前先停止 Skydive 监听，从菜单栏退出旧版 Skydive ID，再安装新版。

## 🛠 从源码构建

需要 Xcode Command Line Tools 和 Swift 6.1 或更高版本。构建会复用发布版 app 里的模型、图标和通用库，所以先把发布版的 `Skydive ID.app` 放在 `Source/` 旁边。

```bash
bash Source/prepare.sh                                  # 复制模型和库，构建通用版 app
"Source/Skydive ID.app/Contents/MacOS/Skydive ID" --self-test
```

回归测试使用模拟的 Touch ID，不需要实体麦克风：

```bash
cd Source
python3 synthetic.py      # 生成合成测试音频 jfk.wav.raw
bash touchTest.sh         # 指纹会话：开口请求、停顿 8 秒结束、取消
bash routeTest.sh         # 路由、设备切换、路由前不弹指纹
bash enrollment.sh        # 声纹注册与持久化
```

<details>
<summary>源码结构</summary>

```
Source/
├── App.swift          状态模型、开启 / 关闭、模式切换
├── Audio.swift        采集设备与音频管线
├── Gate.swift         VAD、说话人特征、声纹判定
├── Touch.swift        指纹会话与嵌入式验证条
├── BlackHole.swift    虚拟麦克风检测与默认输入切换
├── Panel.swift        SwiftUI 主窗口
├── Menu.swift         菜单栏图标与菜单
├── api.h              sherpa-onnx C API 头文件
├── build.sh           通用版构建与临时签名
└── *Test.swift / *.sh 回归测试（不编译进应用）
Installer/
└── package.sh         打包带 BlackHole 2ch 的离线安装包
```

</details>

## ❓ 常见问题

<details>
<summary><b>指纹验证一定要走系统弹窗吗？</b></summary>

不用。Skydive ID 使用 `LocalAuthenticationEmbeddedUI` 里的嵌入式 `LAAuthenticationView`。控件拿不到焦点时会停止本次验证，不会改用系统大弹窗，点菜单栏图标可以查看原因。
</details>

<details>
<summary><b>会保存我的指纹或录音吗？</b></summary>

不会。指纹比对在 Secure Enclave 内完成，系统账户里录入的任何指纹都能通过。原始语音不落盘。声纹向量未加密保存在 `~/Library/Application Support/VoiceFilter/eres2netv2-v1.json`，可以在「声纹」页删除。
</details>

<details>
<summary><b>Skydive 还是什么都能听到？</b></summary>

Skydive 的麦克风必须是 **BlackHole 2ch**（或系统默认输入）。如果 Skydive 直接打开实体麦克风，Skydive ID 就控制不了它听到什么。
</details>

<details>
<summary><b>提示「Touch ID 已锁定」怎么办？</b></summary>

按 Control + Command + Q 锁屏，再用 Mac 登录密码解锁。Skydive ID 不会向你索取密码。
</details>

<details>
<summary><b>能换一台 Mac 用吗？</b></summary>

可以，但要在新电脑上重新注册。声纹和注册时使用的麦克风绑定，安装包里不带个人声纹。
</details>

## ⚠️ 使用边界

> [!WARNING]
> Skydive ID 用来减少误触发，**不是**身份认证或安全措施。快速换人、多人重叠、背景人声、录音回放和合成音都可能漏过；已通过的片段会原样发出，包括其中的其他声音。“关机”这类高风险指令别全交给它，需要立刻停下时，直接用 Skydive 的停止按钮。

## 🤝 参与贡献

欢迎提 Issue 和 PR，尤其是实机测试反馈：请附上 Mac 型号、麦克风、所用模式，以及菜单栏里显示的提示。如果 Skydive ID 让你的 Skydive 在吵闹的办公室里安静下来，欢迎点个 ⭐，让更多人看到。

## 📄 许可与致谢

Skydive ID 基于以下开源项目，许可文本随附在 `Skydive ID.app/Contents/Resources/licenses`。

| 组件 | 用途 | 许可 |
|---|---|---|
| [sherpa-onnx](https://github.com/k2-fsa/sherpa-onnx) v2.0.4 | 本机推理 | Apache-2.0 |
| [ONNX Runtime](https://github.com/microsoft/onnxruntime) | 模型运行时 | MIT |
| [3D-Speaker ERes2NetV2](https://huggingface.co/csukuangfj/speaker-embedding-models) | 说话人特征 | Apache-2.0 |
| [Silero VAD](https://github.com/snakers4/silero-vad) | 人声检测 | MIT |
| [BlackHole](https://github.com/ExistentialAudio/BlackHole) 2ch 0.7.1 | 虚拟麦克风，随安装包提供 | GPL-3.0 |

<div align="center">

<a href="https://star-history.com/#gulucaptain/Skydive-ID&Date"><img src="https://api.star-history.com/svg?repos=gulucaptain/Skydive-ID&type=Date" width="600" alt="Star history"></a>

</div>
