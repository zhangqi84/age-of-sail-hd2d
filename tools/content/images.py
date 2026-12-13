"""#14：按资源合同导入图像；缺少色表时只保留索引，不制造默认配色。"""

import struct
import json
from pathlib import Path
from .evidence import Evidence, destination, json_bytes
from .image_output import planar, safe_name, write_image, write_shader_indices
from .ls11 import decode
from .sources import sha
from .palette_audit import palette_audit


def brg4_palette(raw: bytes, invert: int) -> list[list[int]]:
    if len(raw) != 48 or max(raw) > 15 or invert not in (0, 1):
        raise ValueError("GRAPH色表必须为16项BRG4")
    values = bytes(15 - v if invert else v for v in raw)
    return [
        [values[n + 1] * 4, values[n + 2] * 4, values[n] * 4] for n in range(0, 48, 3)
    ]


def graph_palettes(evidence: Evidence, palette_contracts: dict | None = None) -> dict:
    main = evidence.source("MAIN.EXE")
    cases = (
        palette_contracts["cases"]
        if palette_contracts is not None
        else evidence.supplement("mod01-dos-graph-import", "palette-contracts.json")[
            "cases"
        ]
    )
    result = {}
    for table, offset, label in ((0, 0x45F86, "DS8C36-init"), (1, 0x475FC, "DSA2AC")):
        raw = main[offset : offset + 48]
        for invert in (0, 1):
            rgb6 = brg4_palette(raw, invert)
            expected = next(
                c
                for c in cases
                if c["target_file_offset"] == offset and c["reverse_DS_C2D6"] == invert
            )
            if raw.hex() != expected["raw_hex"] or rgb6 != expected["dac_rgb6"]:
                raise ValueError("GRAPH色表与独立DAC合同不一致")
        result[table] = {
            "id": "MAIN.EXE:PALETTE:" + label,
            "file_offset": offset,
            "raw_sha256": sha(raw),
            "invert": 0,
            "rgb6": brg4_palette(raw, 0),
            "condition": "DS:C2D6=0且DS:8C36仍为初始值"
            if table == 0
            else "新游戏固定DS:A2AC调用点",
        }
    return result


def build_m014(
    project: Path, data: bytes, repo: Path, protected: tuple[Path, ...]
) -> dict:
    """补充排查79个无重叠源区间；不采用研究脚本诊断用VGA色表。"""
    path = repo / "tests/oracles/content/m014_partition.json"
    contract = json.loads(path.read_text(encoding="utf-8"))
    if sha(data) != contract["member_sha256"]:
        raise ValueError("M014成员SHA不一致")
    cursor, entries = 0, []
    for block in contract["blocks"]:
        offset, size = int(block["off"], 16), block["len"]
        raw = data[offset : offset + size]
        if offset != cursor or sha(raw) != block["sha256"]:
            raise ValueError("M014区间空洞、重叠或SHA不一致")
        cursor += size
        pixels = planar(
            raw[:72] if block["fmt"] == "cursor" else raw, 8, block["planes"], False
        )
        if len(pixels) != block["w"] * block["h"]:
            raise ValueError("M014几何不一致")
        identifier = f"MOD01:DOS-CH:DATA1.LZW:M014:BLOCK:{offset:04X}"
        filename = "build/images/" + safe_name(identifier)
        destination(project, filename + ".indices", protected).write_bytes(pixels)
        entry = {
            "id": identifier,
            "offset": offset,
            "bytes": size,
            "sha256": sha(raw),
            "indices": filename + ".indices",
            "indices_sha256": sha(pixels),
            "size": [block["w"], block["h"]],
            "palette_id": None,
            "palette_policy": "由使用方决定",
            "users": block["users"],
            "unreferenced": not block["users"],
            "note": block["note"],
            "origin": [0, 0],
            "composition": {"format": block["fmt"]},
        }
        if block["fmt"] == "cursor":
            mask = planar(raw[72:], 8, 1)
            destination(project, filename + ".and_mask", protected).write_bytes(mask)
            entry["composition"].update(
                and_mask=filename + ".and_mask",
                operation="保留AND掩码与图像；不将逻辑合成擅自降为alpha",
            )
        # 逻辑AND掩码不冒充alpha；PNG只承载图像索引，组合接口另行保留。
        entry.update(
            write_shader_indices(
                project,
                "images/unbound",
                identifier,
                block["w"],
                block["h"],
                pixels,
                protected=protected,
            )
        )
        entries.append(entry)
    if cursor != len(data) or len(entries) != 79:
        raise ValueError("M014未达到79块全覆盖")
    return {
        "blocks": entries,
        "oracle_sha256": sha(path.read_bytes()),
        "unreferenced_bytes": sum(x["bytes"] for x in entries if x["unreferenced"]),
    }


def decode_words(raw: bytes, dictionary: bool) -> tuple[int, int, bytes]:
    """MOD01 WORD-CODECS：160字虚拟行距，4位面字；所有引用须已写入。"""
    header = 20 if dictionary else 4
    if len(raw) < header:
        raise ValueError("图像头截断")
    width, height = struct.unpack_from("<HH", raw)
    if not (0 < width <= 640 and 0 < height <= 2048):
        raise ValueError("图像尺寸越界")
    table = struct.unpack_from("<8H", raw, 4) if dictionary else ()
    cursor, units = header, (width + 3) // 4
    words: dict[int, int] = {}

    def byte() -> int:
        nonlocal cursor
        if cursor == len(raw):
            raise ValueError("图像命令截断")
        value = raw[cursor]
        cursor += 1
        return value

    for y in range(height):
        x = 0
        while x < units:
            command = byte()
            source = None
            if command & 128:
                count = (command & 15) + 1
                source = (
                    y * 160
                    + x
                    - (((command >> 4) & 3) + 1) * (160 if command & 64 else 1)
                )
            elif not dictionary:
                count = ((command >> 4) & 7) + 1
                value = ((command & 15) << 8) | byte()
            else:
                count, mode = (command & 7) + 1, command & 120
                if mode == 0:
                    value = 0
                elif command & 64:
                    value = table[(mode >> 3) & 7]
                elif mode == 56:
                    value = byte() * 256 + byte()
                else:
                    b = byte()
                    value = (
                        b,
                        (b & 15) | ((b & 240) << 4),
                        (b & 15) | ((b & 240) << 8),
                        b << 4,
                        ((b & 15) << 4) | ((b & 240) << 8),
                        b << 8,
                    )[(mode - 8) // 8]
            if count > units - x:
                raise ValueError("图像行越界")
            for _ in range(count):
                if source is not None:
                    if source not in words:
                        raise ValueError("图像回引用未写入位置")
                    value = words[source]
                    source += 1
                words[y * 160 + x] = value
                x += 1
    if cursor != len(raw):
        raise ValueError("图像跨度未完全消费")
    pixels = bytes(
        sum(
            ((words[y * 160 + x // 4] >> (p * 4 + 3 - x % 4)) & 1) << p
            for p in range(4)
        )
        for y in range(height)
        for x in range(width)
    )
    return width, height, pixels


def decode_character(raw: bytes) -> tuple[bytes, bytes]:
    if len(raw) != 640:
        raise ValueError("人物帧必须为640字节")
    pixels, alpha = bytearray(1024), bytearray(1024)
    for quadrant in range(4):
        part = raw[quadrant * 160 : (quadrant + 1) * 160]
        color, mask = planar(part[:128], 256, 4), planar(part[128:], 256, 1)
        for y in range(16):
            for x in range(16):
                src = y * 16 + x
                dst = (y + quadrant // 2 * 16) * 32 + x + quadrant % 2 * 16
                pixels[dst], alpha[dst] = color[src], 255 * (1 - mask[src])
    return bytes(pixels), bytes(alpha)


def decode_view(row: dict, raw: bytes) -> tuple[int, int, bytes, bytes | None]:
    rep, kind = row["representation"], row["kind"]
    width, height = rep.get("width"), rep.get("height")
    if kind == "compressed-image":
        width, height, pixels = decode_words(
            raw, rep["source_format"] == "word-dictionary20"
        )
    elif kind == "indexed-mask-frame":
        pixels, alpha = decode_character(raw)
        return 32, 32, pixels, alpha
    elif kind == "3-plane-grouped-image":
        width, height = (64, 80) if row["selector"]["member"] < 128 else (48, 48)
        pixels = planar(raw, 8, 3)
    elif kind == "indexed-subimage":
        pixels = planar(raw, 8, 4)
    elif kind == "indexed-tile-bank":
        # M011 regular为128块16x16；ship为16像素块，不混用位面排列。
        regular = row["selector"]["partition"] == "REGULAR"
        pixels = planar(raw, 256 if regular else 16, 4, not regular)
        width, height = 16, len(pixels) // 16
    else:
        planes = 1 if kind in ("mask", "binary-index-view") else 4
        if rep.get("source_format", "").startswith("3 "):
            planes = 3
        pixels = planar(raw, 8, planes, False)
    if len(pixels) != width * height:
        raise ValueError("图像解码尺寸不一致")
    return width, height, pixels, None


def build_images(
    project: Path, original: Path, research: Path | None, verify: bool, repo: Path
) -> dict:
    evidence = Evidence(original, research, repo)
    if research is not None:
        catalog = evidence.document("resource-catalog/dos-v1/catalog.json")["resources"]
        palettes = evidence.document("city-navigation/dos-v2/resources/palettes.json")
        portrait_recipe = evidence.supplement(
            "mod01-dos-ls-import", "raw-five-layer-interface.json"
        )
        palette_contracts = None
    else:
        img_spec = json.loads(
            (repo / "tools/content/specs/images_catalog.json").read_text(
                encoding="utf-8"
            )
        )
        pal_spec = json.loads(
            (repo / "tools/content/specs/maps_palettes.json").read_text(
                encoding="utf-8"
            )
        )
        catalog = img_spec["resources"]
        palettes = pal_spec["palettes"]
        portrait_recipe = img_spec["portrait_recipe"]
        palette_contracts = img_spec["palette_contracts"]
    day = palettes[2]
    palette = [
        [(v << 2) | (v >> 4) for v in rgb]
        for rgb in day["MOD01_normalized_RGB6_by_invert"][0]
    ]
    originals, members = {}, {}
    assets, views, exceptions, errors, raw_components = [], [], [], [], []
    kinds = {
        "compressed-image",
        "indexed-mask-frame",
        "3-plane-grouped-image",
        "indexed-subimage",
        "indexed-tile-bank",
        "planar-image",
        "mask",
        "indexed-image-view",
        "binary-index-view",
        "raw-component",
    }
    protected = tuple(p for p in (original, research) if p is not None)
    graph = graph_palettes(evidence, palette_contracts)
    for row in catalog:
        if row["kind"] not in kinds:
            continue
        identifier, name = row["resource_id"], row["file"]
        if name not in originals:
            originals[name] = evidence.source(name)
        data, loc = originals[name], row["locator"]
        if row["kind"] == "3-plane-grouped-image" or loc["space"] == "decoded-member":
            if name not in members:
                members[name] = decode(data)
            index = (
                row["selector"]["member"]
                if row["kind"] == "3-plane-grouped-image"
                else loc["member"]
            )
            data = members[name][index].data
        raw = (
            data
            if row["kind"] == "3-plane-grouped-image"
            else data[loc["offset"] : loc["offset"] + loc["length"]]
        )
        if row["kind"] == "raw-component":
            if sha(raw) != row["representation"]["sha256"]:
                raise ValueError("合成头像组件源SHA不一致")
            target = "build/images/" + safe_name(identifier) + ".bin"
            destination(project, target, protected).write_bytes(raw)
            raw_components.append(
                {
                    "id": identifier,
                    "raw": target,
                    "sha256": sha(raw),
                    "selector": row["selector"],
                    "locator": loc,
                    "source": {
                        "file": name,
                        "sha256": evidence.used[name],
                        "locator": loc,
                    },
                    "palette_id": None,
                    "format": "raw-format2-component",
                }
            )
            exceptions.append(
                {
                    "id": identifier,
                    "reason": "raw_format2_external_representation",
                    "diagnostic": "同字节五层接口已保留，未将Windows格式/配色推广为DOS已上色视图",
                }
            )
            continue
        try:
            width, height, pixels, alpha = decode_view(row, raw)
            expected = row["representation"].get(
                "sha256", row["representation"].get("pixel_sha256")
            )
            if verify and sha(pixels) != expected:
                raise ValueError("研究索引SHA不一致")
            if (
                verify
                and alpha is not None
                and sha(alpha) != row["representation"]["alpha"]["sha256"]
            ):
                raise ValueError("研究遮罩SHA不一致")
            target = "build/images/" + safe_name(identifier) + ".indices"
            destination(project, target, protected).write_bytes(pixels)
            view = {
                "id": identifier,
                "size": [width, height],
                "indices": target,
                "indices_sha256": sha(pixels),
                "source": {
                    "file": name,
                    "sha256": evidence.used[name],
                    "locator": loc,
                    "raw_sha256": sha(raw),
                },
                "palette_id": None,
            }
            if alpha is not None:
                destination(project, target + ".alpha", protected).write_bytes(alpha)
                view["alpha_sha256"] = sha(alpha)
            asset_start = len(assets)
            if name == "CHAR.LZW" and alpha is not None:
                # 城市场景日间色表；夜间等色表保留显式变体接口，不推广到其他图像族。
                entry = write_image(
                    project,
                    "images/characters",
                    identifier,
                    width,
                    height,
                    pixels,
                    palette,
                    day["id"] + ":INVERT:0",
                    alpha,
                    {"operation": "character_mask", "scene_variant": "city_day"},
                    protected=protected,
                )
                assets.append(entry)
                view["palette_id"] = day["id"] + ":INVERT:0"
            elif identifier.endswith(("GRAPH2:TABLE:0", "GRAPH2:TABLE:1")):
                selected = graph[int(identifier.rsplit(":", 1)[1])]
                colors = [
                    [(v * 255 + 31) // 63 for v in rgb] for rgb in selected["rgb6"]
                ]
                assets.append(
                    write_image(
                        project,
                        "images/graph2",
                        identifier,
                        width,
                        height,
                        pixels,
                        colors,
                        selected["id"],
                        alpha,
                        {
                            "operation": "same_index_palette",
                            "condition": selected["condition"],
                            "invert": 0,
                        },
                        protected=protected,
                    )
                )
                view["palette_id"] = selected["id"]
                view["condition"] = selected["condition"]
            else:
                # TODO(needs-research): 资源入口仍要求外部色表，禁止用诊断图推断。
                view.update(
                    write_shader_indices(
                        project,
                        "images/unbound",
                        identifier,
                        width,
                        height,
                        pixels,
                        alpha,
                        protected,
                    )
                )
                exceptions.append(
                    {
                        "id": identifier,
                        "reason": "palette_required",
                        "diagnostic": "资源合同未绑定具体场景色表，保留已核验索引",
                    }
                )
            for asset in assets[asset_start:]:
                asset["source"] = view["source"]
                view.update(
                    {
                        key: asset[key]
                        for key in (
                            "shader_indexed_file",
                            "shader_index_encoding",
                            "sha256_shader_indexed",
                        )
                    }
                )
            views.append(view)
        except ValueError as exc:
            errors.append({"id": identifier, "error": str(exc)})
    partition = build_m014(project, members["DATA1.LZW"][14].data, repo, protected)
    for block in partition["blocks"]:
        block["source"] = {
            "file": "DATA1.LZW",
            "sha256": evidence.used["DATA1.LZW"],
            "locator": {
                "space": "decoded-member",
                "member": 14,
                "offset": block["offset"],
                "length": block["bytes"],
            },
            "raw_sha256": block["sha256"],
        }
    exceptions.extend(
        {
            "id": block["id"],
            "reason": "palette_required",
            "diagnostic": "M014色表由使用方决定，已保留索引与组合",
        }
        for block in partition["blocks"]
    )
    result = {
        "verified": verify and not errors,
        "counts": {
            "indexed_views": len(views),
            "dual_png": len(assets),
            "raw_components": len(raw_components),
            "shader_indexed_png": len(views) + len(partition["blocks"]),
        },
        "portrait": {"recipe": portrait_recipe, "components": raw_components},
        "graph_palettes": list(graph.values()),
        "palette_bindings": palette_audit(views + raw_components + partition["blocks"]),
        "assets": assets,
        "views": views,
        "exceptions": exceptions,
        "errors": errors,
        "sources": evidence.used,
        "m014": partition,
    }
    # classic 按原始 PNG 读取并核 SHA；禁止 Godot 导入替换，导出预设原样包含 data。
    destination(project, "data/images/.gdignore", protected).write_bytes(b"")
    destination(project, "data/images/index.json", protected).write_bytes(
        json_bytes(result)
    )
    return result
