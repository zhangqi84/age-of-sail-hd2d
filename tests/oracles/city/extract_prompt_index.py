"""Read-only city hint indexes; D: defaults are local evidence, override with CLI paths."""

import argparse
import hashlib
import json
import struct
from pathlib import Path

p = argparse.ArgumentParser()
p.add_argument("--input", type=Path, default=Path("D:/DK2/references/dos-chinese/game"))
p.add_argument(
    "--evidence",
    type=Path,
    default=Path(
        "D:/DK2-Rebuild/artifacts/evidence/parallel-dos-message-map-hints/audit.json"
    ),
)
p.add_argument("--ports", default="0:130")
p.add_argument("--output", type=Path, required=True)
a = p.parse_args()
lo, hi = map(int, a.ports.split(":"))
assert 0 <= lo <= hi <= 130
b = (a.input / "MAIN.EXE").read_bytes()
m = (a.input / "MESSAGE.DAT").read_bytes()
d = b[0x3D350:]
j = json.loads(a.evidence.read_bytes())


def sha(z):
    return hashlib.sha256(z).hexdigest()


assert sha(b) == "5854c3fc79c53e7cdb7c6ed70ed5eb01d251786a886060c6846d468453a499bc"
assert sha(m) == "f232fe2835b0dc216830b3bf92721b34df0932313f1deb8916a689e3089eabd8"
assert (
    sha(a.evidence.read_bytes())
    == "7f944b631ba12561167100fe3f05e3ee6a751052d2d07865d50f0f4382352c95"
)
for k in j["blocks"]:
    raw = bytes.fromhex(k["raw_hex"])
    assert b[k["start"] : k["start"] + len(raw)] == raw
ids = set(range(578, 582)) | set(range(616, 642)) | set(range(642 + lo, 642 + hi))
texts = [
    dict(
        message_id=i,
        text_id=f"dos-zh:MESSAGE.DAT:byte:{int.from_bytes(m[2 * i : 2 * i + 2], 'big'):08X}",
    )
    for i in sorted(ids)
]
ports = []
for i in range(lo, hi):
    L = d[0x5F54 + 22 * i : 0x5F54 + 22 * (i + 1)]
    E = d[0x6A80 + 37 * i : 0x6A80 + 37 * (i + 1)] if i < 100 else None
    ports.append(
        dict(
            stable_id=f"CT3-PROMPT-PORT:{i:03}",
            port=i,
            nation=L[21] & 7,
            colonial_label=bool(L[21] & 128),
            selector1_mid=642 + i,
            selector6_mid=619 + i % 3,
            specialty_goods_byte=E[26] if E else None,
            economy_present=E is not None,
        )
    )
out = dict(
    sources={
        str(a.input / "MAIN.EXE"): sha(b),
        str(a.input / "MESSAGE.DAT"): sha(m),
        str(a.evidence): sha(a.evidence.read_bytes()),
    },
    selectors=[
        dict(stable_id=f"CT3-PROMPT-SELECTOR:{i + 1}", file_offset=v + 0x5200)
        for i, v in enumerate(struct.unpack("<8H", b[0xB738:0xB748]))
    ],
    ports=ports,
    texts=texts,
    verified_saved_raw_blocks=len(j["blocks"]),
    saved_local_cases=len(j["probes"]),
    runtime_confirmed=False,
    unknowns=[
        "natural reachability of each combination",
        "ship stock all-FF lifecycle",
        "economy access for ports >=100",
        "calendar model naming conflict",
        "application G mapping",
    ],
)
a.output.parent.mkdir(parents=True, exist_ok=True)
assert not a.output.exists(), "Choose a fresh output path to preserve previous evidence"
a.output.write_text(json.dumps(out, ensure_ascii=False, indent=2), encoding="utf8")
print(
    f"{len(ports)} ports, {len(texts)} text IDs, 8 selectors, {len(j['blocks'])} verified raw blocks"
)
