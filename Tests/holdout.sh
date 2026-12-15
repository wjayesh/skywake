#!/bin/bash
# Separate synthetic speakers and speaking rates. Report, never tune on these.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/holdout
for voice in Moira Tara 'Sandy (English (UK))' 'Rocko (English (US))'; do
  for rate in 150 220; do
    for phrase in 'Hey Sky' 'Hey Skydive' 'Hey Skype' 'Hey Scott' 'hey guys' 'the sky is clear'; do
      path=".build/holdout/${voice%% *}$rate-$phrase.wav"
      if [[ ! -s "$path" ]]; then
        say -v "$voice" -r "$rate" -o "$path" --file-format=WAVE --data-format=LEI16@16000 "$phrase"
      fi
    done
  done
done
.build/check .build/Skywake.app/Contents/Resources .build/holdout/*.wav > .build/holdout.txt
python3 Tests/report.py --holdout
