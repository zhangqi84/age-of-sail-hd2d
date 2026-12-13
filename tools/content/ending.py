"""#157：只读锁定的 END 文本使用目录，生成有序引用，不复制原文。"""

from pathlib import Path
from jsonschema import Draft202012Validator
from tools.schema.generate import schemas
from .evidence import Evidence, destination, json_bytes


def sequences(uses: list[dict]) -> dict:
    groups: dict[str, list[dict]] = {}
    for row in uses:
        scene = row.get("scene_id") or ""
        if (
            scene.startswith("dos-zh:ending:protagonist:")
            or scene == "dos-zh:ending:history-generated-text:A29"
            or scene == "dos-zh:ending:extra-175D"
        ):
            groups.setdefault(scene, []).append(row)
    result = {
        "schema": "ending_sequences",
        "schema_version": 1,
        "routes": {},
        "history": [],
        "extra_175d": [],
    }
    for scene, rows in sorted(groups.items()):
        ordered = sorted(rows, key=lambda row: row["route_cue_ordinal"])
        if [row["route_cue_ordinal"] for row in ordered] != list(range(len(ordered))):
            raise ValueError("结局顺序缺项或重复：" + scene)
        entries = []
        for row in ordered:
            call = row.get(
                "call_file_offset", row.get("location", {}).get("call_file_offset")
            )
            if not isinstance(call, int) or not row["text_id"].startswith(
                "dos-zh:END.EXE:"
            ):
                raise ValueError("结局来源缺失：" + scene)
            callee = row.get("callee_file_offset")
            # 175D仍按每条原CALL恢复布局，不从图像表达式猜上下位置。
            if scene.endswith("extra-175D"):
                raw = bytes.fromhex(row["call_raw_hex"])
                if len(raw) != 3 or raw[0] != 0xE8:
                    raise ValueError("175D直接调用编码不符")
                callee = call + 3 + int.from_bytes(raw[1:], "little", signed=True)
            layout = {0x3E01: "upper", 0x3E7F: "lower"}.get(callee, "narration")
            entries.append(
                {
                    "text_id": row["text_id"],
                    "layout": layout,
                    "image": row.get("image_parameter")
                    if row.get("image_parameter") is not None
                    else -1,
                    "source": {"file": "END.EXE", "call_file_offset": call},
                }
            )
        if ":protagonist:" in scene:
            result["routes"][scene.rsplit(":", 1)[1]] = entries
        elif scene.endswith("extra-175D"):
            result["extra_175d"] = entries
        else:
            result["history"] = entries
    if not result["routes"] or not result["history"] or not result["extra_175d"]:
        raise ValueError("结局目录族缺失")
    return result


def build_ending(
    project: Path, original: Path, research: Path | None, verify: bool, repo: Path
) -> dict:
    import json

    evidence = Evidence(original, research, repo)
    if research is not None:
        catalog = sequences(evidence.document("text-catalog/dos-v1/uses.json"))
    else:
        spec_path = repo / "tools/content/specs/ending_sequences.json"
        catalog = json.loads(spec_path.read_text(encoding="utf-8"))
        evidence.source("END.EXE")
    Draft202012Validator(schemas()["ending_sequences"]).validate(catalog)
    protected = tuple(p for p in (original, research) if p is not None)
    destination(project, "data/tables/ending_sequences.json", protected).write_bytes(
        json_bytes(catalog)
    )
    return {
        "verified": verify,
        "errors": [],
        "exceptions": [],
        "sources": evidence.used,
        "counts": {
            "routes": len(catalog["routes"]),
            "history": len(catalog["history"]),
            "extra_175d": len(catalog["extra_175d"]),
        },
    }
