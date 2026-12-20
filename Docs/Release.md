# 1.0 发布流程

## 公开源码前

1. 确认原创代码和图标的授权并更新 LICENSE.md。核实[第三方清单](../THIRD_PARTY.md)中的模型权重、运行库再分发条款及对应版本的声明文件。公开源码也会分发这些文件。
2. 用 `git diff --cached --stat` 和 `git ls-files` 检查范围。排除真实音频、声纹、证书、密钥和构建产物。使用 Git 命令行推送，仓库包含超过 50 MiB 的单文件，见 [GitHub 文件大小说明](https://docs.github.com/en/repositories/working-with-files/managing-large-files/about-large-files-on-github)。
3. 从干净副本运行 `make package`，核对测试日志。默认产物仅用于内部验证。

## 构建正式安装包

在装有完整 Xcode 的发布机上配置 Developer ID Application、Developer ID Installer 证书及公证钥匙串配置。替换下方示例值。此步骤涉及签名服务及向 Apple 提交安装包，详见 [Apple 公证流程](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution)。

```sh
make clean
APP_SIGN_ID='Developer ID Application: NAME (TEAMID)' \
INSTALLER_SIGN_ID='Developer ID Installer: NAME (TEAMID)' make package
cd .build/release
pkg=Skydive-ID-1.0.pkg
pkgutil --check-signature "$pkg"
xcrun notarytool submit "$pkg" --keychain-profile SkydiveNotary --wait
```

只有返回 Accepted 后才继续。若被拒绝，查看公证日志并修复后重新打包。

```sh
xcrun stapler staple "$pkg"
xcrun stapler validate "$pkg"
spctl --assess --type install --verbose=2 "$pkg"
shasum -a 256 "$pkg" > SHA256SUMS
shasum -a 256 -c SHA256SUMS
```

## 发布验收

在 Apple 芯片与 Intel Mac 分别按[实机清单](Acceptance.md)验证。重点覆盖全新安装、重启、旧版升级、关闭后静音、指纹失败时拦截及退出后输入恢复。检查从浏览器下载的正式包能正常安装。

通过后为对应提交创建 v1.0 标签，在 GitHub Releases 发布最终 pkg 和重新生成的 SHA256SUMS。说明系统要求、重启、麦克风权限以及[隐私局限](../PRIVACY.md)。请勿上传临时签名构建。
