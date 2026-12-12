"""Chinese29208 formula transcription vectors, not independent or runtime evidence."""

import argparse
import hashlib
import json
from pathlib import Path

p = argparse.ArgumentParser()
p.add_argument("--input", type=Path, required=True)
p.add_argument("--output", type=Path, required=True)
a = p.parse_args()
digest = hashlib.sha256(a.input.read_bytes()).hexdigest()
assert digest == "5854c3fc79c53e7cdb7c6ed70ed5eb01d251786a886060c6846d468453a499bc"
rows = []
for x in [0, 718, 719, 720, 1438, 1440, 2158]:
    for y in [0, 50, 1078]:
        for tx, ty in [(0, -10), (2158, 1080), (1000, 50), (x, 50)]:
            q = (
                tx - 2160
                if x < 720 and tx >= 1440
                else tx + 2160
                if x >= 1440 and tx < 720
                else tx
            )
            out = [tx, ty]
            if x % 720 == 0 and x > q:
                out[0] = x - 2
            elif x % 720 == 718 and q > x:
                out[0] = x + 2
            elif y == 0 and ty < y:
                out[1] = -2
            elif y == 1078 and ty > y:
                out[1] = 1080
            rows.append({"source": [x, y], "target": [tx, ty], "expected": out})
assert not a.output.exists()
a.output.write_text(
    json.dumps(
        {
            "source_sha256": digest,
            "address": "CH29208..292A6",
            "kind": "static formula vectors, not runtime oracle",
            "cases": rows,
        },
        indent=2,
    )
    + "\n",
    encoding="utf-8",
)
