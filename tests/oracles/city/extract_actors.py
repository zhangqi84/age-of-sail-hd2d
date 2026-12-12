"""#96: export numeric city actors and doors from frozen evidence; never run originals."""

import argparse
import hashlib
import json
from pathlib import Path

SOURCES = {
    "initial-actors.json": "471c23ad78c2c7d53989b6477f8c8b97c955cbb9504459015892a22dcaaa4501",
    "doors.json": "61f16fdd16da868c1eaa6021beaccfd30a9d095d177ccf8db7bf2aeeb2c5ede1",
}


def export(research: Path, output: Path) -> None:
    if output.exists():
        raise ValueError("use a new isolated output")
    documents = {}
    for name, expected in SOURCES.items():
        raw = (
            research / "exports/city-navigation/dos-v2/resources" / name
        ).read_bytes()
        if hashlib.sha256(raw).hexdigest() != expected:
            raise ValueError(f"source SHA mismatch: {name}")
        documents[name] = json.loads(raw)
    cities = []
    for port in range(130):
        stable = f"MOD05:DOS-CH:CITY:{port:03d}"
        doors = [
            {"building_id": d["building"], "x": d["x"], "y": d["y"]}
            for d in documents["doors.json"]
            if d["city_id"] == stable
        ]
        actors = [
            {
                "slot": a["slot"],
                "type_or_direction": a["initial_type_or_direction"],
                "x": a["initial_x"],
                "y": a["initial_y"],
            }
            for a in documents["initial-actors.json"]
            if a["city_id"] == stable
        ]
        assert len(doors) == 12 and len(actors) == 8
        cities.append(
            {"id": port, "stable_id": stable, "doors": doors, "actors": actors}
        )
    result = {
        "sources": SOURCES,
        "kind": "published_static_initial_state_not_runtime_playback",
        "address": "DOS-CH MAIN DD3B..DE53",
        "cities": cities,
    }
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(
        json.dumps(result, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--research", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    export(args.research, args.output)
