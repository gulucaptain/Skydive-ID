# 构建与测试

在 macOS 14 或更高版本上使用近期的 Xcode 命令行工具和 Python 3。先运行 `xcrun swiftc --version` 和 `python3 --version` 确认工具可用。以下命令都在仓库根目录执行。依赖随仓库提供，无需安装额外的包管理器。

| 命令 | 用途 |
| --- | --- |
| `make verify` | 对照 Vendor/SHA256SUMS 检查依赖 |
| `make build` | 构建通用应用和驱动，运行模型自检 |
| `make test` | 构建并运行自动化测试 |
| `make package` | 完成以上步骤，生成、解包检查安装包并写入校验值 |
| `make clean` | 删除本地 .build 目录及其中的安装包 |

产物为 `.build/Skydive ID.app`、`.build/SkydiveMic.driver` 和 `.build/release/`。本地构建默认使用临时签名。测试在当前架构运行，不安装插件。安装与系统级音频验证见[实机清单](Acceptance.md)。

## 代码入口

- Sources/SkydiveID.swift 是应用入口。Fingerprint.swift 管理指纹请求，TouchStream.swift 管理语音暂存和放行。
- Sources/VirtualMicrophone.swift 识别虚拟设备。应用向虚拟设备输出，Skydive 从同一设备读取输入。
- Driver/SkydiveMic.c 实现双声道 48 kHz 回环。Tests/DriverTests.c 在测试进程内加载驱动并检查回传、缺失帧和重启行为。
- Scripts/test.sh 使用合成数据和测试替身检查状态、菜单、路由及音频逻辑。Tests/Optional 下的开发实验依赖额外样本，未纳入默认测试。请勿将私人样本提交到仓库。

更新模型或库时，先记录来源、版本和授权，再替换 Vendor 下对应文件并更新清单。保持原始库不变，签名仅作用于构建副本。修改版本时同步应用和驱动的 Info.plist、Installer/Distribution.xml、安装向导及版本文档。
