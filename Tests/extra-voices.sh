#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/fresh
for voice in Aman 'Grandpa (English (US))' 'Grandma (English (UK))' 'Eddy (English (UK))'; do
  for rate in 165 205; do
    for phrase in 'Hey Sky' 'Hey Skydive' 'Hey Scott' 'Hey Skype' 'hey guys' 'the sky is clear'; do
      path=".build/fresh/${voice%% *}$rate-$phrase.wav"
      if [[ ! -s "$path" ]]; then
        say -v "$voice" -r "$rate" -o "$path" --file-format=WAVE --data-format=LEI16@16000 "$phrase"
      fi
    done
  done
done
.build/room .build/Skywake.app/Contents/Resources .build/holdout/*.wav .build/speech/*.wav .build/fresh/*.wav
