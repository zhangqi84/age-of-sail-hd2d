"""#31 地图导入。MOD05 resources；世界三遍规则见 DOS EN 282AA/277C0/284F9。"""

import json
import base64
from pathlib import Path
from jsonschema import Draft202012Validator
from .evidence import Evidence, destination, json_bytes
from .image_output import planar, write_image
from .ls11 import decode
from .sources import sha
from .palette_audit import palette_audit


def city_selection(port: int, selectors: bytes) -> tuple[int, int]:
    if not 0 <= port < 130:
        raise ValueError("港口编号越界")
    result = (port, selectors[port]) if port < 100 else (100, 3)
    if not 0 <= result[1] < 7:
        raise ValueError("图块组越界")
    return result


def foot_passable(left: int, right: int, meta: list[int]) -> bool:
    # MOD05 B276..B2DF/B316..B35C：两脚判定不同，不能只导出单格布尔。
    return left < meta[2] and right < meta[3] and (right < meta[1] or right >= meta[2])


def decode_world(data: bytes, columns: int = 30, rows: int = 45) -> bytes:
    count, width = columns * rows, columns * 12
    cursor = count * 2
    result = bytearray(width * rows * 12)
    for block in range(count):
        if (
            cursor >= len(data)
            or int.from_bytes(data[block * 2 : block * 2 + 2], "little") + count * 2
            != cursor
        ):
            raise ValueError("世界块目录或跨度不一致")
        header = data[cursor]
        cursor += 1
        kind = header & 7
        pixels = bytearray(
            15
            if kind == 4
            or (kind == 0 and n % 12 < 6)
            or (kind == 1 and n % 12 >= 6)
            or (kind == 2 and n // 12 < 6)
            or (kind == 3 and n // 12 >= 6)
            else 0
            for n in range(144)
        )
        if not header & 128:
            mask = data[cursor : cursor + 18]
            cursor += 18
            if len(mask) != 18:
                raise ValueError("世界修正位图截断")
            for n in range(144):
                if mask[n // 8] & (128 >> (n % 8)):
                    if cursor >= len(data):
                        raise ValueError("世界修正值截断")
                    pixels[n] = data[cursor]
                    cursor += 1
        for y in range(12):
            start = (block // columns * 12 + y) * width + block % columns * 12
            result[start : start + 12] = pixels[y * 12 : y * 12 + 12]
    if cursor != len(data):
        raise ValueError("世界数据存在未解析尾部")
    return bytes(result)


def expand_world(
    large: bytes, columns: int, rows: int, quads: bytes, coast: bytes
) -> bytes:
    if len(large) != columns * rows or len(quads) != 1024 or len(coast) != 512:
        raise ValueError("世界地形输入尺寸不符")
    width, height = columns * 2, rows * 2
    expanded, placed = bytearray(width * height), bytearray(width * height)
    for y in range(height):
        for x in range(width):
            tile = large[(y // 2) * columns + x // 2]
            quadrant = (y % 2) * 2 + x % 2
            raw = (
                (65 if tile & (8 >> quadrant) else 0)
                if tile < 16
                else quads[tile * 4 + quadrant]
            )
            raw = 0 if raw > 128 else raw
            n = y * width + x
            expanded[n] = raw
            placed[n] = 0 if tile >= 16 and raw < 0x34 else raw
    land = bytes(int(t >= 0x29) for t in placed)
    offsets = [(-1, -1), (-1, 0), (-1, 1), (0, 1), (1, 1), (1, 0), (1, -1), (0, -1)]
    for y in range(height):
        band = y // 24
        climate = 16 if band in (0, 44) else 0 if 14 <= band <= 30 else 8
        for x in range(width):
            n = y * width + x
            if placed[n] >= 0x59:
                continue
            signature = 0
            for dx, dy in offsets:
                signature = (signature << 1) | land[
                    min(height - 1, max(0, y + dy)) * width
                    + min(width - 1, max(0, x + dx))
                ]
            value = coast[signature | (0 if land[n] else 256)]
            desert = any(
                placed[ny * width + nx] == 0x59
                for nx, ny in [(x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)]
                if 0 <= nx < width and 0 <= ny < height
            )
            placed[n] = 0 if value == 0 else value + (24 if desert else climate)
    for y in range(height):
        for x in range(width):
            if large[(y // 2) * columns + x // 2] >= 19:
                placed[y * width + x] = expanded[y * width + x]
    return bytes(placed)


def build_maps(
    project: Path, original: Path, research: Path | None, verify: bool, repo: Path
) -> dict:
    evidence = Evidence(original, research, repo)
    if research is not None:
        catalog = {
            r["resource_id"]: r
            for r in evidence.document("resource-catalog/dos-v1/catalog.json")[
                "resources"
            ]
        }
        cities = evidence.document("city-navigation/dos-v2/resources/cities.json")
        doors = evidence.document("city-navigation/dos-v2/resources/doors.json")
        palettes = evidence.document("city-navigation/dos-v2/resources/palettes.json")
        palette_select = evidence.document(
            "city-navigation/dos-v2/resources/palette-select.json"
        )
    else:
        catalog = {}
        cities = []
        doors = []
        spec = json.loads(
            (repo / "tools/content/specs/maps_palettes.json").read_text(
                encoding="utf-8"
            )
        )
        palettes = spec["palettes"]
        palette_select = spec["palette_select"]
    for selection_row in palette_select:
        selection_row["variant_id"] = (
            selection_row["palette_id"] + ":INVERT:" + str(selection_row["DAC_invert"])
        )
    # 默认日间 O0；仍保留所有昼夜色表给 K15。
    palette = palettes[2]
    colors = [
        tuple((v << 2) | (v >> 4) for v in rgb)
        for rgb in palette["MOD01_normalized_RGB6_by_invert"][0]
    ]
    maps = decode(evidence.source("PORTMAP.LZW"))
    chips = decode(evidence.source("PORTCHIP.LZW"))
    selection, za = evidence.source("CHIP_NO.DAT"), evidence.source("ZA_DAT.DAT")
    world = decode(evidence.source("WORLDMAP.LZW"))
    data = decode(evidence.source("DATA1.LZW"))
    protected = tuple(p for p in (original, research) if p is not None)
    city_schema = json.loads(
        (repo / "tools/schema/city-map.schema.json").read_text("utf-8")
    )
    # 创建输出之前检查整个子目录是否经过链接或与原件重叠。
    destination(project, "data/maps/index.json", protected)
    assets = []
    for group in range(7):
        pixels = planar(chips[group * 2].data, 256, 4)
        rid = f"MOD01:DOS-CH:PORTCHIP.LZW:M{group * 2:03}"
        if (
            verify
            and catalog
            and sha(pixels) != catalog[rid]["representation"]["sha256"]
        ):
            raise ValueError("图块像素与研究不一致")
        atlas = bytes(
            pixels[((y // 16) * 16 + x // 16) * 256 + (y % 16) * 16 + x % 16]
            for y in range(240)
            for x in range(256)
        )
        assets.append(
            write_image(
                project,
                "maps/tilesets",
                rid,
                256,
                240,
                atlas,
                colors,
                palette["id"] + ":INVERT:0",
                composition={"source": rid, "params": {"columns": 16, "tile_size": 16}},
                protected=protected,
            )
        )
        assets[-1]["source"] = {
            "file": "PORTCHIP.LZW",
            "sha256": evidence.used["PORTCHIP.LZW"],
            "member": group * 2,
            "decoded_member_sha256": sha(chips[group * 2].data),
        }
    for port in range(130):
        map_id, tileset = city_selection(port, selection)
        grid, meta = maps[map_id].data, chips[tileset * 2 + 1].data
        if len(grid) != 9216 or len(meta) != 4:
            raise ValueError("城市地图或元数据长度不符")
        entry = {
            "schema": "city_map",
            "schema_version": 1,
            "id": port,
            "map_id": map_id,
            "tileset_id": tileset,
            "width": 96,
            "height": 96,
            "tiles": list(grid),
            "collision_meta": list(meta),
            "doors": [],
        }
        for building in range(12):
            x, y = za[map_id * 24 + building * 2 : map_id * 24 + building * 2 + 2]
            # 门号即设施分派号，包括码头设施；是否出海由设施流程决定。
            entry["doors"].append({"building_id": building, "x": x, "y": y})
            if verify and doors:
                expected = doors[port * 12 + building]
                if (
                    expected["port_id"],
                    expected["building"],
                    expected["x"],
                    expected["y"],
                ) != (port, building, x, y):
                    raise ValueError("门选择与研究不一致")
        if (
            verify
            and cities
            and (
                sha(grid) != cities[port]["map"]["decoded_member_sha256"]
                or list(meta) != cities[port]["threshold_values"]
            )
        ):
            raise ValueError("城市地图与研究不一致")
        Draft202012Validator(city_schema).validate(entry)
        destination(project, f"data/maps/city/{port:03}.json", protected).write_bytes(
            json_bytes(entry)
        )
    expected_world = json.loads(
        (repo / "tests/oracles/content/world_terrain.json").read_text(encoding="utf-8")
    )["terrain_sha256"]
    parts = []
    for member in world:
        grid = decode_world(member.data)
        rid = f"MOD01:DOS-CH:WORLDMAP.LZW:M{member.index:03}"
        if verify and catalog and sha(grid) != catalog[rid]["representation"]["sha256"]:
            raise ValueError("世界元图块与研究不一致")
        terrain = expand_world(grid, 360, 540, data[18].data, data[10].data)
        if verify and sha(terrain) != expected_world[member.index]:
            raise ValueError("世界地形与独立参考实现不一致")
        parts.append(
            {
                "member": member.index,
                "width": 720,
                "height": 1080,
                "encoding": "base64-u8",
                "metatiles": base64.b64encode(grid).decode("ascii"),
                "metatiles_sha256": sha(grid),
                "terrain": base64.b64encode(terrain).decode("ascii"),
                "passable": base64.b64encode(
                    bytes(tile < 0x34 for tile in terrain)
                ).decode("ascii"),
                "passable_sha256": sha(bytes(tile < 0x34 for tile in terrain)),
                "terrain_sha256": sha(terrain),
                "source": rid,
            }
        )
    destination(project, "data/maps/world.json", protected).write_bytes(
        json_bytes(
            {
                "schema": "world_map",
                "schema_version": 1,
                "width": 2160,
                "height": 1080,
                "parts": parts,
                "visibility": "静态全显露地形；港口/村落发现状态由K07/K10叠加，不进入此静态层",
                "navigation": "passable为单格tile<0x34；舰队2x2占地与动态碰撞由K07判定",
            }
        )
    )
    destination(project, "data/maps/palettes.json", protected).write_bytes(
        json_bytes(palettes)
    )
    destination(project, "data/maps/palette_select.json", protected).write_bytes(
        json_bytes(palette_select)
    )
    world_schema = json.loads(
        (repo / "tools/schema/world-map.schema.json").read_text(encoding="utf-8")
    )
    Draft202012Validator(world_schema).validate(
        json.loads((project / "data/maps/world.json").read_text(encoding="utf-8"))
    )
    destination(project, "data/maps/.gdignore", protected).write_bytes(b"")
    (project / "data/maps/index.json").write_bytes(
        json_bytes(
            {
                "assets": assets,
                "cities": 130,
                "doors": 1560,
                "palette_bindings": palette_audit(assets),
            }
        )
    )
    return {
        "verified": verify,
        "errors": [],
        "exceptions": [],
        "counts": {"cities": 130, "doors": 1560, "tilesets": 7, "world_parts": 3},
        "sources": evidence.used,
        "assets": assets,
        "palette_bindings": palette_audit(assets),
    }
