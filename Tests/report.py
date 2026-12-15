import sys
holdout = "--holdout" in sys.argv
from collections import defaultdict
from pathlib import Path
from statistics import median
from math import ceil

times = defaultdict(list)
for line in Path('.build/cpu.txt').read_text().splitlines():
    clips, name, hits, ms = line.split()
    times[int(clips), name].append(float(ms))
for count in (1, 10, 60):
    old, new = (median(times[count, key]) for key in ('baseline', 'skywake'))
    print(f'{count} clips/min: {old:.1f} → {new:.1f} ms CPU ({old/new:.2f}×)')
    if count == 1 and old/new < 10:
        raise SystemExit('Quiet CPU target missed')

rows = defaultdict(list)
matched = [[], []]
losses = []
duplicates = 0
for line in Path(".build/holdout.txt" if holdout else ".build/accuracy.txt").read_text().splitlines():
    mode, old, new, extra, path = line.split(' ', 4)
    phrase = Path(path).stem.split('-', 1)[1]
    target = phrase in ('Hey Sky', 'Hey Skydive')
    pair = (int(old), int(new))
    present = tuple(x != -9999 for x in pair)
    rows[int(mode), phrase if target else 'negative'].append(present)
    duplicates += int(extra)
    if target and present[0]:
        if not present[1]:
            losses.append((mode, path))
        else:
            for values, delay in zip(matched, pair):
                values.append(delay)
for i, condition in enumerate(('clean', 'room', 'soft')):
    for label, n in [('Hey Sky', 8), ('Hey Skydive', 8), ('negative', 32 if holdout else 80)]:
        sample = rows[i, label]
        if len(sample) != n:
            raise SystemExit(f'Expected {n} {label} trials in {condition}')
        a, b = map(sum, zip(*sample))
        print(f'{condition} {label}: {a} → {b} activations / {n}')
for name, values in zip(('baseline','skywake'), matched):
    print(name, 'matched median / p95 ms', median(values), sorted(values)[ceil(.95*len(values))-1])
false = [pair for (_, label), group in rows.items() if label == 'negative' for pair in group]
a, b = map(sum, zip(*false))
print('Negative activations', a, '→', b, 'Extra detections', duplicates, 'Lost targets', losses)
if not holdout and (losses or b > a or duplicates):
    raise SystemExit('Regression detected')
