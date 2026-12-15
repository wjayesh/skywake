#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
./build.sh
clang++ -std=c++17 -fobjc-arc -ISources Tests/voice.mm -framework Cocoa -framework CoreAudio -o .build/voice-test
.build/voice-test
./Tests/render.sh
resources=.build/Skywake.app/Contents/Resources
.build/rearm "$resources" ".build/speech/Samantha-Hey Sky.wav" ".build/speech/Samantha-Hey Skydive.wav"
clips=()
for phrase in 'Hey Sky' 'Hey Skydive' 'Hey Scott' 'Hey Skype'; do
  for voice in Daniel Karen Rishi Samantha; do clips+=(".build/speech/$voice-$phrase.wav"); done
done
.build/bench "$resources" "${clips[@]}" | tee .build/cpu.txt
.build/check "$resources" .build/speech/*.wav > .build/accuracy.txt
python3 Tests/report.py
.build/room "$resources" .build/speech/*.wav
