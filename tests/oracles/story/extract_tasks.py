"""Frozen task/ending ID index plus independent integer vectors, not a DOS replay."""

import argparse
import hashlib
import json
from pathlib import Path


def build(research: Path, original: Path) -> dict:
    root = research / "story-code-contract/dos-v1"
    inputs = {}

    def read(relative):
        path = root / relative
        inputs[relative] = hashlib.sha256(path.read_bytes()).hexdigest()
        return json.loads(path.read_text(encoding="utf-8-sig"))

    modes = []
    for row in read("families/tasks/contracts.json"):
        modes.append(
            {
                "id": row["id"],
                "mode": row["mode"],
                "branches": [
                    {
                        "id": b["transition_id"],
                        "nodes": [n["DOS_node_id"] for n in b.get("DOS_node_refs", [])],
                    }
                    for b in row["branches"]
                ],
            }
        )
    endings = []
    for row in read("families/dispatch/endings.json"):
        raw = (original / row["node_id"].split(":")[1]).read_bytes()
        assert hashlib.sha256(raw).hexdigest() == row["source_sha256"]
        at = row["source_offset"]
        assert raw[at : at + 2].hex() == row["raw_hex"]
        endings.append(
            {k: row[k] for k in ["node_id", "stage_id", "source_sha256", "parameter"]}
        )
    # Independent direct integer expressions from arithmetic.json, not imported game code.
    read("families/tasks/arithmetic.json")
    percentages = [
        {"old": n, "factor": k, "expected": 10 * ((k * (n // 10)) // 10)}
        for n in [0, 1, 9, 10, 11, 19, 99, 101, 49999, 50000, 65535]
        for k in [8, 9]
    ]
    fame = [
        {"old": a, "reward": b, "expected": min((a + b) & 65535, 50000)}
        for a in [0, 49999, 50000, 65535]
        for b in [1, 200, 65535]
    ]
    message = (original / "MESSAGE.DAT").read_bytes()
    message_sha = hashlib.sha256(message).hexdigest()
    assert (
        message_sha
        == "f232fe2835b0dc216830b3bf92721b34df0932313f1deb8916a689e3089eabd8"
    )
    inputs["MESSAGE.DAT"] = message_sha
    codes = [
        0x152,
        *range(0x19A, 0x1A2),
        0x253,
        0x254,
        0x255,
        0x256,
        0x258,
        0x259,
        0x25C,
        0x25D,
        0x25E,
        0x25F,
        0x260,
        0x261,
        0x262,
        0x265,
        0x266,
        0x36F,
        0x370,
        0x3A3,
        0x3A4,
    ]
    texts = [
        {
            "code": code,
            "id": "dos-zh:MESSAGE.DAT:byte:%08X"
            % int.from_bytes(message[code * 2 : code * 2 + 2], "big"),
        }
        for code in codes
    ]
    return {
        "original_execution": False,
        "sources": inputs,
        "modes": modes,
        "endings": endings,
        "texts": texts,
        "independent_formula_vectors": {"percentages": percentages, "fame": fame},
    }


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--research", type=Path, required=True)
    p.add_argument("--original", type=Path, required=True)
    p.add_argument("--output", type=Path, required=True)
    a = p.parse_args()
    if a.output.exists():
        raise SystemExit("output exists; preserve frozen results")
    a.output.parent.mkdir(parents=True, exist_ok=True)
    a.output.write_text(
        json.dumps(build(a.research, a.original), ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )


if __name__ == "__main__":
    main()
