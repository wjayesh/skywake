# Skywake — “Hey Sky” wake word for ChatGPT Skydive on macOS

Say **“Hey Sky”** or **“Hey Skydive”** to start a hands-free voice session with ChatGPT Skydive on your Mac. Skywake listens for both wake words locally using sherpa-onnx. Once Skydive’s microphone turns on, ask your question.

Skywake is an unofficial menu bar app for **Apple silicon, macOS 14.2 or newer and English Skydive controls**. For spoken answers, pair it with [Skyvoice](https://github.com/wjayesh/skyvoice). Each app works independently.

## Install from source

Set up Skydive in ChatGPT, install Apple Command Line Tools and quit other wake helpers. Leave ChatGPT running.

```sh
git clone https://github.com/wjayesh/skywake.git
cd skywake
./build.sh --install
```

The installer downloads and verifies [pinned dependencies](THIRD_PARTY.md), signs the app locally and opens it from `~/Applications`. Run `./build.sh` without the flag to build in `.build` only.

1. Open the waveform menu and choose **Enable Listening**. Allow **Microphone** and **Accessibility** when prompted. Rebuilding can require fresh approval.
2. Wait for the filled waveform, say either wake phrase, then wait for Skydive’s microphone before speaking your request.
3. Tell Skydive to stop listening when finished. The waveform returns when Skywake is ready again. **Open at Login** is optional.

## If a wake phrase is missed

Choose **Test Start Voice** on a non-sensitive desktop. This starts a real Skydive session. If it works, check your selected input and sensitivity. If it fails, check Accessibility access and confirm that you can start voice in Skydive itself.

For a noisy desk, choose **Sensitivity → Room**. It filters low frequencies, boosts the remaining speech signal locally and waits for more evidence at the end of the phrase. The filled waveform means armed, the ellipsis means a start request is being checked, and the microphone means Skydive voice is already active.

**Pause Listening** in the waveform menu stops the helper. It cannot end an active Skydive session. Stop Skydive separately. The two microphones can have different input settings. Pin a device to prevent automatic switching.

## Privacy

The helper processes short microphone buffers locally and keeps preferences on disk. Accessibility is a broad grant used to inspect Skydive controls and request voice once. Skywake does not require screen recording. Skydive handles audio after activation under its own permissions and data settings. Anyone nearby or a recording can cause a wake. Pause around sensitive conversations, including calls. There is no speaker authentication or automatic session timeout.

## How it works

A single 3.3 million parameter Zipformer model runs through sherpa-onnx. The helper skips inference during quiet stretches and keeps a short buffer so the start of a word survives the sound check.

    Input → 20 ms sound check → quiet → skip model work
                      ↓ sound
            replay buffered onset → one local keyword model
                                        ↓ match
                  verify session, input and Skydive controls
                                        ↓
                   one start request → wait for confirmation
                                        ↓
                       suspend until Skydive goes idle

[WakeStream](Sources/WakeStream.hpp) retains up to 540 ms before the onset and checks the first 100 ms for soft speech. It catches up in the same stream and keeps decoding for about a second after sound subsides. [Listener](Sources/Listener.mm) clears that stream when capture stops while keeping the model warm. [Main](Sources/Main.mm) uses device and process notifications. It checks every half second while waiting for voice to stop and every five seconds when armed. [VoiceControl](Sources/VoiceControl.mm) checks the target again and allows four seconds for confirmation. The waveform menu shows the time since capture became ready. UI changes or shared audio services may delay rearming.

## Verification

Run `make chk` and `make tst` with Python 3 and the macOS voices in [render.sh](Tests/render.sh) and [holdout.sh](Tests/holdout.sh). Tests synthesize files in `.build` and never start the microphone or Skydive. See [measurements](docs/measurements.md), [design](docs/design.md), and [license](LICENSE).


## Credits

Based on [casperamy/hey-skydive at 6ce9361](https://github.com/casperamy/hey-skydive/tree/6ce9361a7e0e9c09c44514cf65fb577a4a2b64ec). See the [MIT license](LICENSE) and [third-party notices](THIRD_PARTY.md).
