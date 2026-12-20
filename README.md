<div align="center">

# <img src="assets/logo.png" height="44" align="top" alt="logo"> Skydive ID

### Only Your Voice Reaches Skydive

Touch ID and voiceprint gate for the Skydive voice assistant　|　macOS menu bar app　|　Fully on-device

<p>
<a href="README_zh.md"><img src="https://img.shields.io/badge/README-%E4%B8%AD%E6%96%87-3F5BD8?style=flat-square&labelColor=2D3348&logo=readme&logoColor=white" alt="中文"></a><a href="https://github.com/gulucaptain/Skydive-ID/stargazers"><img src="https://img.shields.io/github/stars/gulucaptain/Skydive-ID?style=flat-square&label=Stars&labelColor=2D3348&color=F0A500&logo=github&logoColor=white" alt="Stars"></a><a href="https://github.com/gulucaptain/Skydive-ID/releases/latest"><img src="https://img.shields.io/badge/macOS-14%2B-D97757?style=flat-square&labelColor=2D3348&logo=apple&logoColor=white" alt="macOS 14+"></a><a href="#-installation"><img src="https://img.shields.io/badge/Apple_Silicon_·_Intel-universal-D97757?style=flat-square&labelColor=2D3348&logo=swift&logoColor=white" alt="Universal"></a><a href="https://github.com/gulucaptain/Skydive-ID/releases"><img src="https://img.shields.io/badge/version-v0.11.0-6E7781?style=flat-square&labelColor=2D3348&logo=semver&logoColor=white" alt="Version"></a>
</p>

<img src="assets/preview.png" width="88%" alt="Skydive ID overview">

</div>
<br>

Skydive turns your speech into actions on your Mac, but it has no idea **who** is speaking. In a shared office, a colleague's "play some music" works just as well as your own command. Skydive ID sits between your microphone and Skydive. It checks that the request comes from you, with a fingerprint, your voiceprint or both, and only then forwards the audio. Everything else reaches Skydive as silence.

> [!TIP]
> **One touch per conversation**: in fingerprint mode you touch Touch ID once when you start talking. The whole conversation is approved until you pause for 8 seconds. Audio spoken while you reach for the sensor is held in memory and released at its original speed, so the first words are not lost.

## ⚡ Quick start

1. Download `Skydive-ID-<version>.pkg` from [Releases](https://github.com/gulucaptain/Skydive-ID/releases/latest) and install it. The package includes the BlackHole 2ch virtual microphone.
2. Open **Skydive ID**, allow the microphone on the **Permissions** page.
3. Pick a mode, click **Turn on microphone**, and set Skydive's input to **BlackHole 2ch**. Then just talk.

## ✨ Features

<table>
<tr>
<td width="33%" valign="top">

### 👆 Touch ID per conversation
The first detected speech asks for Touch ID. Touch within 8 seconds and the whole conversation passes. 8 seconds of silence or 3 minutes ends it.

</td>
<td width="33%" valign="top">

### 〰️ Voiceprint gate
Read for 12 seconds to enroll. Each segment is compared with your voiceprint, and only matching segments are forwarded.

</td>
<td width="33%" valign="top">

### 🔀 Three modes, live switching
Touch ID only, voiceprint only, or Touch ID + voiceprint. Switch from the window or the menu bar while the microphone is on.

</td>
</tr>
<tr>
<td width="33%" valign="top">

### 🪟 No system pop-up
Touch ID runs in Apple's embedded `LAAuthenticationView`: inside the window, or in a small strip at the top right of the active screen.

</td>
<td width="33%" valign="top">

### 📏 Near, mid and far enrollment
Optional extra templates at 20 to 30 cm, 50 to 80 cm and 1 to 2 m, plus short commands such as "pause" or "confirm".

</td>
<td width="33%" valign="top">

### 🔒 On-device only
No cloud and no recordings saved. Only voiceprint vectors are stored. Fingerprint data never leaves the Secure Enclave.

</td>
</tr>
</table>

## 🧠 How it works

```
Physical mic ──▶ Skydive ID ──▶ BlackHole 2ch (virtual mic) ──▶ Skydive
                    │
                    ├─ Silero VAD          detects speech segments
                    ├─ Touch ID session    LocalAuthentication, embedded view
                    └─ ERes2NetV2          speaker embedding via sherpa-onnx
```

* **Routing.** When you turn the microphone on, Skydive ID switches the system default input to BlackHole 2ch and writes only approved frames into it. On quit it restores the input it replaced.
* **Touch ID session.** The first speech starts a conversation and asks for Touch ID. Audio waits in memory. Approved audio is sent at its original speed. Rejected or timed-out audio is dropped.
* **Voiceprint.** The default threshold is 0.50. Adaptive verification can decide after about 0.45 s with short commands (about 1 s without), then re-checks every 96 ms on the last 512 ms. Fixed mode buffers about 1.63 s.
* **Menu bar status.** White is idle, orange is waiting or comparing, green is approved, red is rejected. In dual mode the fingerprint and the waveform change color independently.

## 🚀 Three ways to use it

| Mode | Needs | Who gets through |
|---|---|---|
| 👆 Touch ID only | Touch ID on the Mac or Magic Keyboard | Everything spoken during an approved conversation, including other people |
| 〰️ Voiceprint only | A 12 s voiceprint | Segments that match your voiceprint |
| 👆 + 〰️ Touch ID + voiceprint | Both | Your matching segments, inside an approved conversation |

If people around you talk during your conversation, pick **Touch ID + voiceprint**. An advanced passthrough option without verification exists for debugging. It needs separate confirmation and is never saved as the default.

<details>
<summary>First-time setup in detail</summary>

| Step | What to do |
|---|---|
| 0　Permissions | Allow the microphone. Check that BlackHole 2ch and Touch ID show **Ready**. Microphone access is requested only here. |
| 1　Device | Pick your physical microphone. Turn the mic on once, then off, and confirm Skydive hears nothing. If it still hears you, Skydive is using the physical mic directly. |
| 2　Mode | Touch ID only needs no enrollment. Voiceprint modes need a 12 s reading in a quiet room. Distance and short-command enrollment are optional. |
| 3　Calibrate | In **Try and calibrate**, speak with another person in turns. Raise the threshold if others pass, switch to longer phrases if your short words are blocked. |

</details>

## 📦 Installation

**Requirements**: macOS 14 or later, Apple Silicon or Intel. Touch ID is needed only for fingerprint modes.

```bash
# Verify the download against SHA256.txt in the release
shasum -a 256 Skydive-ID-0.11.0.pkg
```

* The package installs `Skydive ID.app` and the BlackHole 2ch 0.7.1 driver. An existing BlackHole 2ch is left as is. Restart if the installer asks.
* The build is ad-hoc signed and **not notarized**. If macOS blocks it, go to **System Settings → Privacy & Security** and click **Open Anyway**. Enter your admin password only in the system installer.
* To upgrade, stop Skydive listening, quit the old Skydive ID from the menu bar, then install the new version.

## 🛠 Build from source

Requires Xcode Command Line Tools and Swift 6.1 or newer. The build reuses the models, icon and universal libraries from a released app bundle, so put `Skydive ID.app` from a release next to `Source/` first.

```bash
bash Source/prepare.sh                                  # copy models and libs, build a universal app
"Source/Skydive ID.app/Contents/MacOS/Skydive ID" --self-test
```

Regression tests use simulated Touch ID and no physical microphone:

```bash
cd Source
python3 synthetic.py      # synthetic fixture jfk.wav.raw
bash touchTest.sh         # Touch ID session: first speech, 8 s end, cancel
bash routeTest.sh         # routing, device switching, no prompt before routing
bash enrollment.sh        # enrollment and persistence
```

<details>
<summary>Source layout</summary>

```
Source/
├── App.swift          state model, start / stop, mode switching
├── Audio.swift        capture devices and audio pipe
├── Gate.swift         VAD, speaker embedding, voiceprint decisions
├── Touch.swift        Touch ID session and embedded authentication strip
├── BlackHole.swift    virtual mic detection and default input switching
├── Panel.swift        SwiftUI main window
├── Menu.swift         menu bar icon and menu
├── api.h              sherpa-onnx C API header
├── build.sh           universal build and ad-hoc signing
└── *Test.swift / *.sh regression tests (not compiled into the app)
Installer/
└── package.sh         builds the offline .pkg with BlackHole 2ch
```

</details>

## ❓ FAQ

<details>
<summary><b>Do I have to use the system Touch ID dialog?</b></summary>

No. Skydive ID uses Apple's embedded `LAAuthenticationView` from `LocalAuthenticationEmbeddedUI`. If the control cannot get focus, the request stops instead of falling back to the system dialog. Click the menu bar icon to see why.
</details>

<details>
<summary><b>Does it store my fingerprint or recordings?</b></summary>

No. Fingerprint matching happens inside the Secure Enclave, and any finger enrolled on your macOS account passes. Raw audio is never saved. Voiceprint vectors are stored unencrypted in `~/Library/Application Support/VoiceFilter/eres2netv2-v1.json` and can be deleted on the Voiceprint page.
</details>

<details>
<summary><b>Skydive still hears everything.</b></summary>

Skydive must use **BlackHole 2ch** (or the system default input) as its microphone. If it opens the physical microphone directly, Skydive ID cannot control what it hears.
</details>

<details>
<summary><b>"Touch ID is locked".</b></summary>

Press Control + Command + Q to lock the screen and unlock it with your Mac password. Skydive ID never asks for your password.
</details>

<details>
<summary><b>Can I use it on another Mac?</b></summary>

Yes, but enroll again there. Voiceprints are tied to the microphone you enrolled with and are not included in the package.
</details>

## ⚠️ Limitations

> [!WARNING]
> Skydive ID reduces accidental triggers. It is **not** an identity or security control. Fast speaker changes, overlapping speech, background voices, replayed recordings and synthetic speech can get through. Approved segments are forwarded as they are, including other sounds in them. Do not rely on it for shutdown or other high-risk commands, and use Skydive's own stop button to stop a running command.

## 🤝 Contributing

Issues and pull requests are welcome, especially hardware test reports: your Mac model, microphone, mode, and the hint shown in the menu bar. If Skydive ID keeps your Skydive quiet in a busy room, a ⭐ helps others find it.

## 📄 License and acknowledgements

Skydive ID is built on these open-source projects. Their license texts ship in `Skydive ID.app/Contents/Resources/licenses`.

| Component | Use | License |
|---|---|---|
| [sherpa-onnx](https://github.com/k2-fsa/sherpa-onnx) v2.0.4 | On-device inference | Apache-2.0 |
| [ONNX Runtime](https://github.com/microsoft/onnxruntime) | Model runtime | MIT |
| [3D-Speaker ERes2NetV2](https://huggingface.co/csukuangfj/speaker-embedding-models) | Speaker embedding | Apache-2.0 |
| [Silero VAD](https://github.com/snakers4/silero-vad) | Voice activity detection | MIT |
| [BlackHole](https://github.com/ExistentialAudio/BlackHole) 2ch 0.7.1 | Virtual microphone, bundled in the .pkg | GPL-3.0 |

<div align="center">

<a href="https://star-history.com/#gulucaptain/Skydive-ID&Date"><img src="https://api.star-history.com/svg?repos=gulucaptain/Skydive-ID&type=Date" width="600" alt="Star history"></a>

</div>
