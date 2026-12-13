"""#32：原版16×14字形图集。白色前景/透明背景是字形掩码，不是场景配色。"""

from pathlib import Path
from PIL import Image
from .evidence import Evidence, destination, json_bytes
from .image_output import planar
from .sources import sha


def glyph_address(code: int) -> tuple[str, int, int] | None:
    """MAIN 4554/46E0；92首字节减法保留BYTE回绕，非CP932/Big5。"""
    if 0x8130 <= code <= 0xAF68:
        name = "1.PAT"
    elif 0xB030 <= code <= 0xD8C3:
        name = "2.PAT"
    else:
        return None
    lead, trail = divmod(code, 256)
    slot = 0x2228
    if lead == 0x82:
        if 0xA0 <= trail <= 0xF3:
            slot = trail - 0xA0 + 235
    else:
        base = (
            0
            if lead == 0x81
            else ((lead - (0x92 if lead >= 0x91 else 0x81)) & 255) * 188 + 590
            if lead < 0xB0
            else (lead - 0xB0) * 188
        )
        for low, high, first in (
            (0x30, 0x39, 1),
            (0x41, 0x5A, 11),
            (0x61, 0x7A, 37),
            (0x80, 0xFD, 63),
        ):
            if low <= trail <= high:
                slot = base + trail - low + first
                break
    index = slot - 1
    return name, slot, index * 28 + index // 18 * 8


def glyph_pixels(raw: bytes) -> bytes:
    if len(raw) != 28:
        raise ValueError("字形必须有28字节")
    return planar(raw, 8, 1)


def build_font(
    project: Path, original: Path, research: Path | None, verify: bool, repo: Path
) -> dict:
    import json

    evidence = Evidence(original, research, repo)
    if research is not None:
        catalog = evidence.document("resource-catalog/dos-v1/catalog.json")["resources"]
        review = evidence.document(
            "text-catalog/dos-v1/glyph-review/original-glyph-evidence.json"
        )
        checks = evidence.document("text-catalog/dos-v1/glyph-source-checks.json")
        anomalies = evidence.document(
            "text-catalog/dos-v1/glyph-review/six-original-encoding-anomalies.json"
        )
    else:
        catalog = None
        review = []
        checks = []
        anomalies = json.loads(
            (repo / "tools/content/specs/font_anomalies.json").read_text(
                encoding="utf-8"
            )
        )
    files = {name: evidence.source(name) for name in ("1.PAT", "2.PAT")}
    protected = tuple(p for p in (original, research) if p is not None)
    glyphs, atlases, errors, exceptions = {}, [], [], []
    for name, data in files.items():
        count = 6086 if name == "1.PAT" else 7650
        if catalog is not None:
            entries = [
                x
                for x in catalog
                if x["kind"] == "glyph-original-bitmap" and x["file"] == name
            ]
            if len(entries) != count:
                raise ValueError("研究字形数量不一致")
        else:
            entries = [
                {
                    "resource_id": f"MOD01:DOS-CH:{name}:GLYPH:{slot:04d}",
                    "selector": {"glyph_index": slot},
                    "locator": {"offset": (slot - 1) * 28 + (slot - 1) // 18 * 8},
                }
                for slot in range(1, count + 1)
            ]
        atlas = Image.new("RGBA", (64 * 16, ((count + 63) // 64) * 14))
        for row in entries:
            slot = row["selector"]["glyph_index"]
            offset = (slot - 1) * 28 + (slot - 1) // 18 * 8
            raw = data[offset : offset + 28]
            if (
                verify
                and catalog is not None
                and (
                    offset != row["locator"]["offset"] or sha(raw) != row["span_sha256"]
                )
            ):
                errors.append(row["resource_id"])
            pixels = glyph_pixels(raw)
            pos = [(slot - 1) % 64 * 16, (slot - 1) // 64 * 14]
            rgba = bytes(c for bit in pixels for c in (255, 255, 255, 255 * bit))
            atlas.paste(Image.frombytes("RGBA", (16, 14), rgba), tuple(pos))
            glyphs[f"{name}:{slot}"] = {
                "id": row["resource_id"],
                "file": f"font/original/{name[0]}.png",
                "position": pos,
                "size": [16, 14],
                "raw_sha256": sha(raw),
            }
        path = destination(project, f"data/font/original/{name[0]}.png", protected)
        atlas.save(path)
        atlases.append(
            {
                "file": f"font/original/{name[0]}.png",
                "sha256": sha(path.read_bytes()),
                "glyphs": count,
            }
        )
    if verify and research is not None:
        for row in checks:
            raw = files[row["file"]][row["offset"] : row["offset"] + 28]
            if sha(raw) != row["raw_sha256"]:
                errors.append(row["glyph_key"])
        for row in review:
            raw = files[row["font"]][row["file_offset"] : row["file_offset"] + 28]
            expected = bytes(int(c) for line in row["point_matrix16x14"] for c in line)
            if glyph_pixels(raw) != expected:
                errors.append(row["glyph_key"])
    codes = {}
    for code in range(0x8130, 0xD8C4):
        address = glyph_address(code)
        if address is not None:
            name, slot, offset = address
            if offset + 28 <= len(files[name]):
                codes[f"{code:04x}"] = f"{name}:{slot}"
    for row in anomalies:
        raw = evidence.source(row["source"])
        at = row["source_offset"]
        if raw[at : at + 2].hex() != row["raw_hex"]:
            raise ValueError("越界字码源位置不一致")
        address = glyph_address(int(row["raw_hex"], 16))
        exceptions.append(
            {
                "text_id": row["text_id"],
                "source_offset": at,
                "code": row["raw_hex"],
                "action": "advance_without_draw"
                if address is None
                else "reuse_previous_glyph",
                "advance_cells": 2,
                "address": address,
                "evidence": "research-gap-closure-2026-10-15.md/6处越界字码",
            }
        )
    result = {
        "verified": verify and not errors,
        "counts": {
            "glyphs": len(glyphs),
            "codes": len(codes),
            "review_pixels": len(review),
            "source_checks": len(checks),
        },
        "atlases": atlases,
        "glyphs": glyphs,
        "codes": codes,
        "exceptions": exceptions,
        "errors": errors,
        "sources": evidence.used,
    }
    destination(project, "data/font/original/index.json", protected).write_bytes(
        json_bytes(result)
    )
    # #129：3543C..35473的字类范围与35771当前页缓冲分开；原字码不作编码猜测。
    from .research_129 import build as build_name_tables

    name_output = project / "build/research_129"
    names = build_name_tables(original, research, name_output, verify)
    destination(
        project, "data/font/original/name_selectors.json", protected
    ).write_bytes((name_output / "name-selector-tables.json").read_bytes())
    result["name_selectors"] = names["counts"]
    result["sources"].update(
        {
            (
                "exports/" + name if name.startswith("resource-catalog/") else name
            ): digest
            for name, digest in names["inputs"].items()
        }
    )
    return result
