# Skywake

Say **Hey Sky** or **Hey Skydive** to start Skydive voice on your Mac. Wait until the Skydive microphone turns on, then ask your question. Both phrases are always available when armed.

Skywake is an unofficial menu bar app based on [casperamy/hey-skydive at 6ce9361](https://github.com/casperamy/hey-skydive/tree/6ce9361a7e0e9c09c44514cf65fb577a4a2b64ec). It targets Apple silicon, macOS 14.2 or later and English Skydive controls. This is an offline-tested development build. Live activation and power use still need validation.

## Get started

1. Set up Skydive in ChatGPT and leave ChatGPT running. Quit any other wake helper.
2. With Apple Command Line Tools installed, run `./build.sh` to produce `.build/Skywake.app`. To install in your user Applications folder and open it, run `./build.sh --install` instead. Builds fetch [pinned dependencies](THIRD_PARTY.md) and are locally ad hoc signed. Rebuilding may require reauthorizing Accessibility.
3. Choose **Enable Listening** and grant Skywake Microphone and Accessibility. The filled waveform indicates readiness. Use **Test Start Voice** on a non-sensitive desktop to check the handoff. This starts a real session.
4. Say either phrase. After the conversation, tell Skydive to stop listening. Watch for the filled waveform before trying again. Open at Login is optional.

**Pause Listening** in the waveform menu stops the helper. It cannot end an active Skydive session. Stop Skydive separately. The two microphones can have different input settings. Pin a device to prevent automatic switching.

## Privacy

The helper processes short microphone buffers locally and keeps preferences on disk. Accessibility is a broad grant used to inspect Skydive controls and request voice once. Skywake does not require screen recording. Skydive handles audio after activation under its own permissions and data settings. Anyone nearby or a recording can cause a wake. Pause around sensitive conversations, including calls. There is no speaker authentication or automatic session timeout.

## How it works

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
