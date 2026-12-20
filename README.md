<div align="center">

# <img src="assets/logo.png" height="44" align="top" alt="logo"> Skydive ID

### Only Your Voice Reaches Skydive

Touch ID and voiceprint gate for the Skydive voice assistant　|　macOS menu bar app　|　Fully on-device

<p>
<a href="README_zh.md"><img src="https://img.shields.io/badge/README-%E4%B8%AD%E6%96%87-3F5BD8?style=flat-square&labelColor=2D3348&logo=readme&logoColor=white" alt="中文"></a><a href="https://github.com/gulucaptain/Skydive-ID/stargazers"><img src="https://img.shields.io/github/stars/gulucaptain/Skydive-ID?style=flat-square&label=Stars&labelColor=2D3348&color=F0A500&logo=github&logoColor=white" alt="Stars"></a><a href="https://github.com/gulucaptain/Skydive-ID/releases/latest"><img src="https://img.shields.io/badge/macOS-14%2B-D97757?style=flat-square&labelColor=2D3348&logo=apple&logoColor=white" alt="macOS 14+"></a><a href="#-installation"><img src="https://img.shields.io/badge/Apple_Silicon_·_Intel-universal-D97757?style=flat-square&labelColor=2D3348&logo=swift&logoColor=white" alt="Universal"></a><a href="https://github.com/gulucaptain/Skydive-ID/releases"><img src="https://img.shields.io/badge/version-v1.0-6E7781?style=flat-square&labelColor=2D3348&logo=semver&logoColor=white" alt="Version"></a>
</p>

<img src="assets/preview.png" width="88%" alt="Skydive ID overview">

</div>
<br>

Skydive turns your speech into actions on your Mac, but it has no idea **who** is speaking. In a shared office, a colleague's "play some music" works just as well as your own command. Skydive ID sits between your microphone and Skydive. It checks that the request comes from you, with a fingerprint, your voiceprint or both, and only then forwards the audio. Everything else reaches Skydive as silence.

> [!TIP]
> **One touch covers 3 minutes**: touch Touch ID within 8 seconds of starting to speak. Audio spoken while you reach for the sensor is held in memory and released at its original speed, so the first words are not lost. Every detected voice then extends the approval to 3 minutes from that moment. Click **立即锁定** (Lock now) when you leave your desk.

## ⚡ Quick start

The app's interface is in Chinese. English names are given in parentheses.

1. Download `Skydive-ID-1.0.pkg` from [Releases](https://github.com/gulucaptain/Skydive-ID/releases/latest), install it and restart when asked. The package includes the **Skydive Mic** virtual microphone, so no extra audio driver or model download is needed.
2. Open **Skydive ID**, allow the microphone on the **权限** (Permissions) page and note the name of the virtual microphone.
3. On **连接 Skydive** (Connect Skydive), pick your physical microphone and a mode, then click **开始使用吧** (Start). Set Skydive's input to the virtual microphone. First check that Skydive hears nothing while Skydive ID is off, then start talking.

See the [user guide](Docs/Guide.md) (Chinese) for detailed steps, troubleshooting and uninstalling.

## ✨ Features

<table>
<tr>
<td width="33%" valign="top">

### 👆 Touch ID that renews itself
Touch within 8 seconds of speaking. After that, each detected voice extends the approval by 3 minutes. The menu shows the time left.

</td>
<td width="33%" valign="top">

### 〰️ Voiceprint gate
Read for about 12 seconds to enroll. Each segment is compared with your voiceprint, and only matching segments are forwarded.

</td>
<td width="33%" valign="top">

### 🔀 Three modes
Touch ID only, voiceprint only, or Touch ID + voiceprint. Switching modes clears the previous approval.

</td>
</tr>
<tr>
<td width="33%" valign="top">

### 🎙 Virtual microphone included
The package ships the Skydive Mic driver, built from this repository. Macs that already have BlackHole 2ch keep using it.

</td>
<td width="33%" valign="top">

### 📏 Near, office and far enrollment
Optional extra templates at three distances, plus short commands such as "pause" or "confirm".

</td>
<td width="33%" valign="top">

### 🔒 On-device only
No account, telemetry or cloud recognition. Raw audio is not written to disk; only voiceprint features are stored. macOS handles Touch ID.

</td>
</tr>
</table>

## 🧠 How it works

```
Physical mic ──▶ Skydive ID ──▶ Skydive Mic (virtual mic) ──▶ Skydive
                    │
                    ├─ Silero VAD     detects speech segments
                    ├─ Touch ID       LocalAuthentication, system prompt by default
                    └─ ERes2NetV2     speaker embedding via sherpa-onnx
```

* **Routing.** Once started, only approved audio frames are written to the virtual microphone. Everything else is silence. On a normal quit, Skydive ID tries to restore the previous input device.
* **Touch ID.** The first speech asks for Touch ID while audio waits in memory. Approved audio is sent at its original speed. Cancelled, timed-out or failed audio is dropped. Locking the screen, sleep and switching users stop forwarding.
* **Voiceprint.** The default threshold is 0.50 and can be tuned in **试说与校准** (Try and calibrate). The score is not a probability of identity.
* **Menu bar status.** White is idle, blue is preparing, orange means Touch ID was requested, green is approved, red is rejected.

## 🚀 Three ways to use it

| Mode | Needs | Who gets through |
|---|---|---|
| 👆 Touch ID only | Touch ID on the Mac or Magic Keyboard | Everything spoken while approved, including other people |
| 〰️ Voiceprint only | About 12 s of enrollment | Segments that match your voiceprint |
| 👆 + 〰️ Touch ID + voiceprint | Both | Your matching segments, while approved |

If people around you talk during your conversation, pick **Touch ID + voiceprint**.

## 📦 Installation

**Requirements**: macOS 14 or later, Apple Silicon or Intel. Touch ID is needed only for fingerprint modes.

```bash
# Verify the download against SHA256SUMS in the release
shasum -a 256 Skydive-ID-1.0.pkg
```

* The package installs `Skydive ID.app` and the Skydive Mic driver. Restart if the installer asks.
* Prefer a signed and notarized release. If macOS says it cannot verify the developer, stop the installation.
* To upgrade, stop Skydive listening and quit the old Skydive ID from the menu bar. Existing voiceprints are kept. Check the input device and silence again after upgrading.

## 🛠 Build from source

Requires macOS 14, Xcode Command Line Tools and Python 3. Models and runtime libraries are in `Vendor/`, so nothing else is downloaded. From the repository root:

```bash
make verify    # check Vendor/ against Vendor/SHA256SUMS
make test      # build and run the automated tests
make package   # build the installer into .build/release/
```

Local builds are ad-hoc signed, not Developer ID signed or notarized, and do not install the driver or change system input. See [Build and test](Docs/Development.md) and [Release process](Docs/Release.md) (both in Chinese).

<details>
<summary>Repository layout</summary>

| Path | Contents |
| --- | --- |
| Sources/ | SwiftUI interface, Touch ID, voiceprint matching, menu and audio routing |
| Driver/ | Skydive Mic Core Audio HAL plug-in source and configuration |
| Resources/, Tools/ | App configuration, icon and icon tools |
| Vendor/ | Two models, universal runtime libraries, C header, licenses and checksums |
| Installer/, Scripts/ | Installer pages, build, test and packaging scripts |
| Tests/, Docs/ | Automated tests, user documentation and the hardware acceptance checklist |

</details>

## ❓ FAQ

<details>
<summary><b>Does it store my fingerprint or recordings?</b></summary>

No. macOS handles Touch ID and the app only reads the result, so any finger enrolled on your account passes. Raw audio is not written to disk. Voiceprint features are stored unencrypted in `~/Library/Application Support/VoiceFilter/eres2netv2-v1.json` and can be cleared on the **声纹** (Voiceprint) page. See [Local data and limits](PRIVACY.md) (Chinese).
</details>

<details>
<summary><b>Skydive still hears me when Skydive ID is off.</b></summary>

Skydive must use the virtual microphone (Skydive Mic or BlackHole 2ch) as its input. If it opens the physical microphone directly, Skydive ID cannot control what it hears.
</details>

<details>
<summary><b>Can I use it on another Mac?</b></summary>

Yes, but enroll again there. Voiceprints are tied to the microphone you enrolled with and are not included in the package.
</details>

## ⚠️ Limitations

> [!WARNING]
> Skydive ID reduces accidental triggers. It is **not** an identity or security control. In Touch ID only mode, other people's voices also extend the approval and are forwarded. Overlapping speech, replayed recordings, synthetic speech, short words and background noise can all cause mistakes, and audio already sent cannot be taken back. Keep a separate confirmation step for high-risk commands, and use Skydive's own stop button to stop a running command.

## 🤝 Contributing

Issues and pull requests are welcome, especially hardware test reports: your Mac model, microphone, mode, and the hint shown in the menu bar. Please do not commit personal recordings or voiceprint files.

## 📄 License and acknowledgements

See [LICENSE.md](LICENSE.md) for the license status of Skydive ID's original code. Third-party components keep their own licenses, listed in [THIRD_PARTY.md](THIRD_PARTY.md). Their license texts ship in `Skydive ID.app/Contents/Resources/licenses`.

| Component | Use | License |
|---|---|---|
| [sherpa-onnx](https://github.com/k2-fsa/sherpa-onnx) C API 2.0.4 | On-device inference | Apache-2.0 |
| [ONNX Runtime](https://github.com/microsoft/onnxruntime) 1.28.2 | Model runtime | MIT |
| [3D-Speaker ERes2NetV2](https://www.modelscope.cn/models/iic/speech_eres2netv2_sv_zh-cn_16k-common/summary) | Speaker embedding | See [THIRD_PARTY.md](THIRD_PARTY.md) |
| [Silero VAD](https://github.com/snakers4/silero-vad) | Voice activity detection | MIT |

Skydive ID detects an existing [BlackHole 2ch](https://github.com/ExistentialAudio/BlackHole) installation but contains none of its code or installers. Skydive ID does not include Skydive itself.

<div align="center">

<a href="https://star-history.com/#gulucaptain/Skydive-ID&Date"><img src="https://api.star-history.com/svg?repos=gulucaptain/Skydive-ID&type=Date" width="600" alt="Star history"></a>

</div>
