# Offline measurements · Skywake 0.1

The comparison uses the upstream Hey Sky tokens with one trailing blank and Balanced sensitivity against the shipping two-blank Skywake stream. Both run the same CPU model. Results are from a single Apple silicon Mac. [Trial data](results/) contains only synthetic clip names, timings and counts.

## CPU time per replayed minute

| Clips per minute | Baseline | Skywake | Baseline / Skywake |
|---:|---:|---:|---:|
| 1 | 663.2 ms | 22.5 ms | 29.43× |
| 10 | 667.6 ms | 202.0 ms | 3.31× |
| 60 | 680.1 ms | 676.5 ms | 1.01× |

[Benchmark](../Tests/bench.cpp) medians use four runs per version in alternating pairs, including replay, stream resets and gain control. The dense sequence mixes targets and distractors one second apart and can truncate the last clip. Its hit totals are not accuracy scores. Quiet savings amount to about 0.64 CPU seconds per minute. Model startup, live microphone, UI and Skydive are excluded.

## Detection

Each clip appears in three conditions with different onset offsets. Room simulation adds attenuation, reflections and noise. Soft clips use 3% amplitude in silence. The eight tuning voices informed threshold selection. Four other voices at 150 and 220 words per minute form a separate test with a different mix of near matches.

| Set | Upstream targets | Skywake targets | Upstream false wakes | Skywake false wakes |
|---|---:|---:|---:|---:|
| Tuning | 30/48 | 46/48 | 26/240 | 17/240 |
| Separate voices | 21/48 | 29/48 | 7/96 | 4/96 |

On separate voices, Skywake caught 16/24 Hey Sky and 13/24 Hey Skydive. Clean detection stayed at 11/16 and room detection at 9/16. Soft detection rose from 1/16 to 9/16. No previously detected targets were lost. On the tuning set there were three new soft false wakes where the baseline had none. These short synthetic trials cannot estimate false wakes per hour.

On targets detected by both systems, median and p95 delay on separate voices rose from 317 and 554 ms to 339 and 668 ms. Tuning medians were 256 and 374 ms. Delay uses the first matching frame relative to the last sample above 0.005 magnitude before attenuation. It excludes wall time for the UI handoff. A faster one-blank configuration triggered 31 times on tuning negatives, so the default prioritizes fewer false wakes.

## Live checks still needed

On a non-sensitive Mac, verify minimized and active Skydive, both phrases, stopping and rearming, lock and sleep, unplugged pinned input, permission loss and no repeated press. Compare matched idle, office speech and call periods with the same device and volume. Measure process CPU, wakeups, memory and energy, time to confirmed start, misses per phrase and accidental starts per hour. Keep private audio out of logs.

## Room sensitivity

Room filters low-frequency noise before measuring activity, boosts the filtered audio for the detector only, and waits for four trailing blanks. This setting does not change the system input volume. It can increase the delay before voice starts. Switch back to More sensitive in the waveform menu to restore the previous detector settings.

The room replay normalizes synthetic utterance levels and adds the same continuous low-frequency and white noise to both versions. Each utterance is replayed at two onset offsets. The input arrives in 237-sample blocks to exercise buffering across 320-sample frames. The tests use the tuning clips, the earlier synthetic holdout, and four additional voices at 165 and 205 words per minute. These comparisons informed selection of Room and are no longer independent validation.

| Result | More sensitive | Room |
| --- | ---: | ---: |
| Hey Sky | 34/48 | 36/48 |
| Hey Skydive | 28/48 | 39/48 |
| False activations on distractors | 21/288 | 18/288 |

The shorter phrase regressed on the additional voices from 13/16 to 12/16. Clip counts do not estimate personal accuracy or false triggers per hour. Use `make tst` to regenerate the comparison. No user microphone audio is part of this test.
