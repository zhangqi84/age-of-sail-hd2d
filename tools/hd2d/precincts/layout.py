"""按原地图水线清理旧屋。保留门格及门下通行条件，铺装图和阻挡共用同一份平面。"""

import json
import os
from pathlib import Path
from districts import names, lots, props

ROOT = Path(__file__).resolve().parents[3]


def data(n):
    return json.loads(
        (
            Path(os.environ.get("NEWKOUKAI2_DATA", ROOT / "data"))
            / f"maps/city/{n:03d}.json"
        ).read_text()
    )


def doors(n):
    return {
        r["building_id"]: (r["x"], r["y"])
        for r in data(n)["doors"]
        if 0 <= r["x"] < 95 and 0 <= r["y"] < 95 and (r["x"] or r["y"])
    }


def footprint(x, z, k):
    w, d = {
        "well": (3, 2),
        "pool": (5, 6),
        "pond": (7, 5),
        "stand": (3, 1),
        "cart": (3, 1),
    }.get(k, (1, 1))
    return x - w // 2, z, w, d


# 旧港城图块的屋脚虽归类为地面或铺地，左右脚却不能同时踩上去。
# 新街区已重画地坪，保留这些格会在退后的墙外留下隐形阻挡。
OLD_SILLS = {
    0: (34, 40, 206, 110, 111, 112),
    1: (30,),
    3: (22, 25, 26, 30),
    4: (38, 40, 44, 46, 47),
    5: (38, 41),
    6: (25,),
}


def draft(n):
    m = data(n)
    ts = m["tileset_id"]
    wall, base = {1: (93, 114), 94: (74, 51), 97: (74, 51), 98: (73, 49), 86: (61, 64)}[
        n
    ]
    table = json.loads((ROOT / f"content/hd2d/tileset_{ts}.json").read_text())["tiles"]
    fill = []
    # 仅清理旧地面以上建筑及道具，留住泊位、沙岸与船台。
    for y in range(96):
        for x in range(96):
            t = m["tiles"][y * 96 + x]
            kind = table[t]["category"]
            if (
                t in OLD_SILLS.get(ts, ())
                or kind in ("wall", "window", "roof", "door", "sign", "arch", "tree")
                or (
                    n == 1
                    and y < 31
                    or n == 97
                    and table[t].get("prop") in ("cart", "pack_horses")
                )
            ):
                if n == 1 and y >= 69:
                    continue
                if fill and fill[-1][1] == y and fill[-1][0] + fill[-1][2] == x:
                    fill[-1][2] += 1
                else:
                    fill.append([x, y, 1, 1, 4])
    if n == 1:
        fill.extend([[32, 33, 14, 14, 4], [0, 0, 71, 10, 93], [48, 9, 2, 1, 4]])
    used = set()
    for x, z, w, d, key in lots[n]:
        fill.append([x, z, w, d, wall])
        for a in range(x, x + w):
            for b in range(z, z + d):
                assert (a, b) not in used, (n, a, b)
                used.add((a, b))
    ds = doors(n)
    for i, (x, z) in ds.items():
        if i == 5:
            continue
        assert (x, z) in used, (n, i)
        fill.append([x, z + 1, 2, 1, 4])
        # 原版门扇保留在上半格，供降级视图识别。
        for j in range(2):
            fill.append([x + j, z, 1, 1, m["tiles"][96 * z + x + j]])
    for x, z, k in props[n]:
        a, b, w, d = footprint(x, z, k)
        for u in range(a, a + w):
            for v in range(b, b + d):
                assert (u, v) not in used, (n, u, v, k)
                used.add((u, v))
        fill.append([a, b, w, d, base])
    return dict(
        decision="DEC-HARBOR-PILOTS",
        note=names[n][0],
        map_id=n,
        tileset_id=ts,
        fill=fill,
        blocks=[],
        doors=[dict(building_id=i, **{"from": pt}, to=pt) for i, pt in ds.items()],
    )


PILOT_DECISION = "DEC-HARBOR-PILOTS"
COMPACT_DECISIONS = {PILOT_DECISION, "DEC-HARBOR-DISTRICTS"}


def write_patches_file(path, doc):
    head = {k: v for k, v in doc.items() if k != "patches"}
    prefix = json.dumps(head, ensure_ascii=False, indent=2)[:-1].rstrip()
    prefix += ",\n" if head else "\n"
    lines = []
    for entry in doc["patches"]:
        if entry.get("decision") in COMPACT_DECISIONS:
            lines.append(json.dumps(entry, ensure_ascii=False, separators=(",", ":")))
        else:
            lines.append(json.dumps(entry, ensure_ascii=False, indent=2))
    body = ",\n".join("    " + item.replace("\n", "\n    ") for item in lines)
    text = f'{prefix}  "patches": [\n{body}\n  ]\n}}\n'
    assert json.loads(text) == json.loads(json.dumps(doc, ensure_ascii=False))
    path.write_text(text)


def patch():
    path = ROOT / "content/maps/city_patches.json"
    doc = json.loads(path.read_text())
    orig_other = [p for p in doc["patches"] if p.get("decision") != PILOT_DECISION]
    rows = {n: draft(n) for n in names}
    updated = []
    seen = set()
    for entry in doc["patches"]:
        if entry.get("decision") == PILOT_DECISION and entry.get("map_id") in rows:
            mid = entry["map_id"]
            if mid not in seen:
                updated.append(rows[mid])
                seen.add(mid)
            continue
        updated.append(entry)
    missing = [rows[n] for n in names if n not in seen]
    if missing:
        insert_at = next(
            (
                i
                for i, e in enumerate(updated)
                if e.get("decision") == "DEC-HARBOR-DISTRICTS"
            ),
            len(updated),
        )
        updated[insert_at:insert_at] = missing
    doc["patches"] = updated
    pilots = [e for e in doc["patches"] if e.get("decision") == PILOT_DECISION]
    assert len(pilots) == len(names)
    assert {e["map_id"] for e in pilots} == set(names)
    assert [
        p for p in doc["patches"] if p.get("decision") != PILOT_DECISION
    ] == orig_other
    write_patches_file(path, doc)


if __name__ == "__main__":
    patch()
