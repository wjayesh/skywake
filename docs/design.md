# Skywake · Design 1

Say **Hey Sky** or **Hey Skydive** on an unlocked Apple silicon Mac with ChatGPT open. Wait for the voice indicator before speaking the command. Both phrases work without changing settings. A menu bar control shows listening, starting, paused or unavailable. Start paused on first launch. Keep login launch opt-in.

## Audio stays on the Mac until Skydive takes over

    Mic → short memory buffer → sound check every 20 ms
                                    │
                quiet → skip inference
                sound → replay onset → local keyword model
                                             │
                               recheck session and target
                                             │
                                 one Start Voice request
                                             │
                          pause until Skydive goes idle

One warm sherpa-onnx model handles both phrases in one stream. Start with the shared prefix and test the full phrase separately. Include the longer token path if needed. Suppress duplicate triggers across the phrase ending and handoff. Never replay the command into ChatGPT. The microphone stays open while armed. Another person or a recording can trigger it.

Keep 240–540 ms of previous audio to align the start to the model's 320 ms processing intervals. Feed the tail for about one second after sound subsides. In sustained noise, keep decoding. Tune against soft voices before accepting a threshold. Clear all buffered audio and stream state on suspension and device changes. Keep only preferences on disk. No network service, speech transcription, recordings or new permissions.

## Safe activation

Use process, lock, sleep, device and audio notifications with bounded recovery checks. Avoid walking UI controls every second while idle. Keep checking on uncertain transitions and after Stop Voice. Recheck the current session, selected input, permissions, target process and enabled English Start Voice or unmute control at activation. Wait on unknown audio state. Never send global shortcuts. Submit once and confirm within four seconds, then report uncertainty without retrying. Pause on lock, sleep, permission loss, closed ChatGPT or active Skydive. A missing pinned mic stays unavailable. Pausing the helper does not end a Skydive session.

Keep the upstream MIT license and dependency notices. Use a distinct bundle identity and the existing pinned model and libraries. Target macOS 14.2+ on Apple silicon. Microphone and Accessibility are required only for live use. Do not install, grant permissions or turn on login launch during development.

## Evidence and release checks

Offline trial against [upstream 6ce9361](https://github.com/casperamy/hey-skydive/tree/6ce9361a7e0e9c09c44514cf65fb577a4a2b64ec), Hey Sky on Balanced. Median CPU milliseconds per synthetic minute, four runs per variant. Includes gate, stream resets and audio replay. Excludes capture, model load, UI and Skydive.

| Synthetic clips per minute | Original | Gated | CPU reduction factor |
|---|---:|---:|---:|
| 1 | 652.8 | 21.3 | 30.6× |
| 10 | 656.8 | 195.9 | 3.35× |
| 60 | 668.4 | 675.9 | 0.99× |

The single phrase was detected in both versions. The ten-clip sequence produced nine hits including one on Hey Scott. Treat this as an efficiency experiment only. Four synthetic voices, low white noise and repeatable timing cannot establish room accuracy. A fixed threshold risks missing soft voices.

Target at least 10× lower quiet detector CPU. Compare both versions on identical soft, noisy and offset clips, near matches, background speech and both complete wake phrases. Require no loss of baseline positive detections or increased false wakes on the regression set. Check duplicate suppression, lock, pause, device loss and rearming. Report median and p95 delay from phrase end, false wakes per hour and misses per phrase separately. Measure whole-app CPU, wakeups, memory, energy and time to confirmed voice on a live Mac before claiming product gains. Keep live testing separate from offline validation.

[Apple's voice trigger research](https://machinelearning.apple.com/research/voice-trigger) motivates staged detection. [Apple's Mac energy guidance](https://developer.apple.com/library/archive/documentation/Performance/Conceptual/power_efficiency_guidelines_osx/Timers.html) motivates event-driven state checks.
