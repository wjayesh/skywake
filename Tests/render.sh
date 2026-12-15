#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/speech
for voice in Daniel Samantha Karen Rishi 'Eddy (English (US))' 'Flo (English (US))' 'Reed (English (US))' 'Shelley (English (US))'; do
  for phrase in 'Hey Sky' 'Hey Skydive' 'Hey Scott' 'Hey Skype' 'Hi Sky' 'Hey guys' 'this guy' 'the sky is blue' 'Hey Siri' 'Hey Kai' 'open my messages' 'thanks guys'; do
    path=".build/speech/${voice%% *}-$phrase.wav"
    if [[ ! -s "$path" ]]; then
      say -v "$voice" -o "$path" --file-format=WAVE --data-format=LEI16@16000 "$phrase"
    fi
  done
done
