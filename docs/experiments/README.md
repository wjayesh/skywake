# Offline feasibility experiments

Disposable experiments, separate from the planned Mac app. These use the MIT [upstream detector](https://github.com/casperamy/hey-skydive/blob/6ce9361a7e0e9c09c44514cf65fb577a4a2b64ec/Sources/Detector.hpp) and its pinned build dependencies. No microphone, Skydive control or private audio. The CPU trial excludes capture and startup and uses an in-memory array in place of a live circular buffer.

In a scratch directory with Detector.hpp, c-api.h, model files named as in the upstream app, and extracted libraries under static/lib, generate 16 mono PCM clips with macOS say at 16 kHz and signed 16-bit little endian. Use Daniel, Karen, Rishi and Samantha in that order for each of Hey Sky, Hey Skydive, Hey Scott and Hey Skype, grouped by phrase. Pass those 16 headerless clips in that exact order. The probes assume valid inputs.

    clang++ -std=c++17 -O2 timed.cpp static/lib/*.a -framework Foundation -framework Accelerate -framework CoreML -o timed
    ./timed *-Sky.wav.pcm *-Skydive.wav.pcm *-Scott.wav.pcm *-Skype.wav.pcm

times.txt contains CPU times for a low white noise bed with one clip, ten clips and 60 clips (cycled). The frames counter omits replay, which is included in CPU time. Zero stride means a clip starts every second. The last clip may be cut short. Numbers are repeated measurements of the same input, not independent accuracy samples.

The two other probes use isolated clips in silence. Balanced at normal volume recognized all eight target phrases and all four Hey Skype clips. The stricter sensitivity preset still triggered on all four Skype clips. In tail.cpp the level field is trailing blanks. Three blanks preserved eight target hits and reduced Skype hits to two. Five lost a target. At 3% input amplitude even ungated Balanced lost all eight positives. These are tuning observations, not holdout results.
