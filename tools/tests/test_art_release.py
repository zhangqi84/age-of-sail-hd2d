"""验收：无（#229 H1 现代美术打包清单、导出产物检查与素材覆盖统计的工具自检）"""

from __future__ import annotations

import hashlib
import json
from pathlib import Path
import re
import struct
import subprocess

import pytest

from tools.art import art_manifest, coverage, export_check
from tools.pack import nkp

ROOT = Path(__file__).resolve().parents[2]


def _png(path: Path, payload: bytes = b"\x89PNG fixture") -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(payload)


def _art_fixture(tmp_path: Path) -> Path:
    art = tmp_path / "content/art"
    _png(art / "shared/endings/e0_bg.png", b"e0")
    _png(art / "hd2d/characters/joao/idle/down/frame_000.png", b"f0")
    (art / "shared/index.json").write_text(
        json.dumps({"assets": {"ending:e0_bg": "endings/e0_bg.png"}}), encoding="utf-8"
    )
    manifest = {
        "assets": {
            "e0_bg": {
                "file": "e0_bg.png",
                "sha256": hashlib.sha256(b"e0").hexdigest(),
                "source": {"file": "art_source/x.png", "sha256": "0" * 64},
            }
        }
    }
    (art / "shared/endings/manifest.json").write_text(
        json.dumps(manifest), encoding="utf-8"
    )
    (art / "shared/endings/e0_bg.png.import").write_text("[remap]", encoding="utf-8")
    return art


def test_manifest_lists_every_file_with_sha_and_skips_editor_files(tmp_path):
    art = _art_fixture(tmp_path)
    document = art_manifest.build(art)
    paths = [row["path"] for row in document["files"]]
    assert paths == sorted(paths)
    assert "shared/endings/e0_bg.png" in paths
    assert "shared/endings/e0_bg.png.import" not in paths
    row = next(row for row in document["files"] if row["path"] == "shared/index.json")
    assert (
        row["sha256"]
        == hashlib.sha256((art / "shared/index.json").read_bytes()).hexdigest()
    )
    assert art_manifest.main(["--root", str(tmp_path)]) == 0
    assert art_manifest.main(["--root", str(tmp_path), "--check"]) == 0
    _png(art / "shared/endings/h1.png", b"h1")
    assert art_manifest.main(["--root", str(tmp_path), "--check"]) == 1, (
        "新增素材后清单过期"
    )


def test_manifest_rejects_sha_conflict_pointer_and_unsafe_path(tmp_path):
    art = _art_fixture(tmp_path)
    _png(art / "shared/endings/e0_bg.png", b"changed")
    with pytest.raises(ValueError, match="记录的 SHA 不符: shared/endings/e0_bg.png"):
        art_manifest.build(art)
    art = _art_fixture(tmp_path / "pointer")
    _png(art / "shared/ui/a.png", b"version https://git-lfs.github.com/spec/v1\n")
    with pytest.raises(ValueError, match="LFS 指针"):
        art_manifest.build(art)
    art = _art_fixture(tmp_path / "unsafe")
    _png(art / "shared/ui/Upper.png")
    with pytest.raises(ValueError, match="小写 ASCII"):
        art_manifest.build(art)


def test_repository_art_manifest_is_current():
    sample = ROOT / "content/art/shared/endings/h1.png"
    if sample.read_bytes().startswith(art_manifest.POINTER):
        pytest.skip("content/art 仍是 LFS 指针")
    assert art_manifest.main(["--check"]) == 0


def _inventory() -> dict:
    return {
        "groups": [
            {
                "group": "ending",
                "id": "ending:{key}",
                "file": "endings/{key}.png",
                "items": ["e0_bg", "h1"],
                "set": "shared",
            },
            {
                "dir": "characters/{slug}/{state}/{dir}",
                "group": "sprite",
                "id": "original:person:{n}:{state}:{dir}",
                "lookup": "path",
                "product": {
                    "dir": ["down", "up"],
                    "hero": [{"n": 0, "slug": "joao"}],
                    "state": ["idle"],
                },
                "set": "hd2d",
            },
        ],
        "pending": [{"group": "city", "note": "未定"}],
    }


def test_glb_model_directories_are_hidden_from_editor_import():
    """运行时用 GLTFDocument 读 .glb 原字节；目录缺 .gdignore 时编辑器导入会把内嵌贴图解成本地 png，
    让清单“是否最新”检查误红（11-17 城市四区各解出一批）。"""
    tracked = subprocess.run(
        ["git", "ls-files", "content/art/**/*.glb"],
        cwd=ROOT,
        capture_output=True,
        text=True,
        check=True,
    ).stdout.split()
    folders = sorted({str(Path(path).parent) for path in tracked})
    assert folders
    missing = [
        folder for folder in folders if not (ROOT / folder / ".gdignore").is_file()
    ]
    assert not missing, f"放 .glb 的目录要带 .gdignore：{missing}"


def test_coverage_counts_delivered_missing_and_unpackaged(tmp_path):
    art = _art_fixture(tmp_path)
    art_manifest.main(["--root", str(tmp_path)])
    items, pending = coverage.evaluate(tmp_path, _inventory())
    status = {item.id: item.status for item in items}
    assert status == {
        "ending:e0_bg": coverage.DELIVERED,
        "ending:h1": coverage.MISSING,
        "original:person:0:idle:down": coverage.DELIVERED,
        "original:person:0:idle:up": coverage.MISSING,
    }
    assert pending == [{"group": "city", "note": "未定"}]
    _png(art / "shared/endings/h1.png", b"h1")
    items, _ = coverage.evaluate(tmp_path, _inventory())
    # RC-329：文件放好了但 index.json 没登记，运行时拿不到，仍算缺失。
    assert {item.id: item.status for item in items}["ending:h1"] == coverage.MISSING
    (art / "shared/index.json").write_text(
        json.dumps(
            {
                "assets": {
                    "ending:e0_bg": "endings/e0_bg.png",
                    "ending:h1": "endings/h1.png",
                }
            }
        ),
        encoding="utf-8",
    )
    items, _ = coverage.evaluate(tmp_path, _inventory())
    assert {item.id: item.status for item in items}["ending:h1"] == coverage.UNPACKAGED
    document = coverage.report(tmp_path, items, pending)
    assert document["total"] == {
        "delivered": 2,
        "missing": 1,
        "required": 4,
        "unpackaged": 1,
    }
    assert document["missing"] == ["original:person:0:idle:up"]
    assert "已交付 2，缺失 1，未入导出清单 1" in coverage.markdown(document)


def test_coverage_requires_index_mapping_unless_group_loads_by_path(tmp_path):
    """RC-329：运行时只查 index.json；按模板放好、进了导出清单但没登记映射的文件不算交付。"""
    art = _art_fixture(tmp_path)
    _png(art / "shared/endings/h1.png", b"h1")
    art_manifest.main(["--root", str(tmp_path)])
    inventory = _inventory()
    status = {
        item.id: item.status for item in coverage.evaluate(tmp_path, inventory)[0]
    }
    assert status["ending:h1"] == coverage.MISSING
    inventory["groups"][0]["lookup"] = "path"
    status = {
        item.id: item.status for item in coverage.evaluate(tmp_path, inventory)[0]
    }
    assert status["ending:h1"] == coverage.DELIVERED


def test_coverage_cli_writes_report_and_strict_gate(tmp_path):
    out = tmp_path / "report"
    assert coverage.main(["--out", str(out)]) == 0
    document = json.loads((out / "art_coverage.json").read_text(encoding="utf-8"))
    assert document["total"]["required"] == sum(
        sum(counts.values()) for counts in document["groups"].values()
    )
    assert (out / "art_coverage.md").is_file()
    if document["total"]["missing"]:
        assert coverage.main(["--out", str(out), "--strict"]) == 1


def test_coverage_rejects_duplicate_ids(tmp_path):
    inventory = _inventory()
    inventory["groups"][0]["items"] = ["e0_bg", "e0_bg"]
    with pytest.raises(ValueError, match="重复"):
        coverage.evaluate(tmp_path, inventory)


def test_inventory_covers_every_modern_resolve_call_site():
    """新的 shared/hd2d 解析调用点必须登记到需求清单；index.json 的映射也必须有需求。"""
    inventory = json.loads((ROOT / coverage.INVENTORY).read_text(encoding="utf-8"))
    listed = {
        path
        for group in inventory["groups"] + inventory["pending"]
        for path in group.get("code", [])
    }
    for path in listed:
        assert (ROOT / path).is_file(), path
    pattern = re.compile(r"\.resolve\([^)]*&\"(shared|hd2d)\"")
    callers = {
        path.relative_to(ROOT).as_posix()
        for path in (ROOT / "game").rglob("*.gd")
        if pattern.search(path.read_text(encoding="utf-8"))
    }
    assert callers and callers <= listed, sorted(callers - listed)
    items, _ = coverage.evaluate(ROOT)
    assert coverage.unlisted(ROOT, items) == []


def _pck(entries: dict[str, bytes]) -> bytes:
    payload = bytearray()
    index = bytearray(struct.pack("<I", len(entries)))
    for name, data in entries.items():
        encoded = name.encode()
        encoded += b"\0" * (-len(encoded) % 4)
        index += struct.pack("<I", len(encoded)) + encoded
        index += struct.pack("<QQ", len(payload), len(data))
        index += hashlib.md5(data).digest() + struct.pack("<I", 0)
        payload += data
    header = struct.pack("<6IQQ", 0x43504447, 4, 4, 7, 2, 2, 112, 112 + len(payload))
    return bytes(header.ljust(112, b"\0") + payload + index)


def _export_entries(*, release: bool) -> tuple[dict[str, bytes], bytes]:
    art = {"shared/ui/a.png": b"ui"}
    art_doc = json.dumps(
        {
            "files": [
                {"path": p, "sha256": hashlib.sha256(b).hexdigest()}
                for p, b in art.items()
            ]
        }
    ).encode()
    data = {
        "tables/goods.json": b"{}",
        "font/original/index.json": b"{}",
        "sfx/index.json": b'{"tracks":[{"id":4,"file":"sfx/sfx_4.ogg"}]}',
        "sfx/sfx_4.ogg": b"synthetic ogg bytes",
    }
    if not release:
        data |= {
            "images/index.json": b"{}",
            "maps/tilesets/t.png": b"tile",
            "font/original/1.png": b"glyph",
        }
    rows = [
        {"path": p, "sha256": hashlib.sha256(b).hexdigest()} for p, b in data.items()
    ]
    entries = {"data/manifest.json": json.dumps({"files": rows}).encode()}
    entries |= {"data/" + p: b for p, b in data.items()}
    entries |= {"content/art/" + p: b for p, b in art.items()}
    entries[export_check.ART_MANIFEST] = art_doc
    return entries, art_doc


def test_export_check_accepts_debug_and_release_packs(tmp_path):
    for release in (False, True):
        entries, art_doc = _export_entries(release=release)
        path = tmp_path / f"{release}.pck"
        path.write_bytes(_pck(entries))
        parsed = export_check.read_export(path)
        assert parsed == entries
        mode = "release" if release else "debug"
        assert export_check.check_export(parsed, art_doc, mode) == []


SOURCE_ONLY_SAMPLES = (
    "content/text/review/records/01-main-1.json",
    "content/text/glossary.json",
    "content/text/glyph_compat.json",
    "content/text_supplements/city_prompts.json",
)
SOURCE_ONLY_FILTERS = (
    "content/text/review/*",
    "content/text/glossary.json",
    "content/text/glyph_compat.json",
    "content/text_supplements/*",
)


@pytest.mark.parametrize("name", SOURCE_ONLY_SAMPLES)
def test_export_check_rejects_build_only_text_sources_in_any_pack(name):
    for release in (False, True):
        entries, art_doc = _export_entries(release=release)
        entries[name] = b"{}"
        mode = "release" if release else "debug"
        errors = export_check.check_export(entries, art_doc, mode)
        assert errors == ["导出包含构建专用源文件：" + name]


def test_runtime_text_packages_are_not_flagged():
    entries, art_doc = _export_entries(release=True)
    for name in (
        "content/text/ui/zh_hans.json",
        "content/text/story_modern/zh_hans.json",
    ):
        entries[name] = b"{}"
    assert export_check.check_export(entries, art_doc, "release") == []


def test_presets_exclude_build_only_text_sources():
    presets = (ROOT / "export_presets.cfg").read_text(encoding="utf-8")
    filters = re.findall(r'^exclude_filter="([^"]*)"', presets, re.M)
    assert filters
    for row in filters:
        assert set(SOURCE_ONLY_FILTERS) <= set(row.split(","))
    for sample in SOURCE_ONLY_SAMPLES:
        assert (ROOT / sample).is_file(), "样例须是仓库里真实存在的源文件"


def test_export_check_reads_windows_pack_next_to_exe(tmp_path):
    entries, art_doc = _export_entries(release=True)
    (tmp_path / "NewKoukai2.exe").write_bytes(b"MZ not a pack")
    (tmp_path / "NewKoukai2.pck").write_bytes(_pck(entries))
    parsed = export_check.read_export(tmp_path / "NewKoukai2.exe")
    assert parsed == entries
    assert export_check.check_export(parsed, art_doc, "release") == []


def test_export_check_flags_classic_images_in_release_and_missing_art():
    entries, art_doc = _export_entries(release=False)
    errors = export_check.check_export(entries, art_doc, "release")
    assert "发布包含原版图像：data/images/index.json" in errors
    assert "发布包含原版图像：data/maps/tilesets/t.png" in errors
    assert "发布包含原版图像：data/font/original/1.png" in errors
    assert "发布包清单仍登记原版图像：images/index.json" in errors
    entries, art_doc = _export_entries(release=True)
    assert export_check.check_export(entries, art_doc, "debug") == [
        "调试包缺少忠实 2D 的原版图像"
    ]
    del entries["content/art/shared/ui/a.png"]
    entries["content/art/shared/ui/b.png.import"] = b"[remap]"
    errors = export_check.check_export(entries, art_doc, "release")
    assert errors == [
        "包内缺少美术：shared/ui/a.png",
        "美术经过导入转换：content/art/shared/ui/b.png.import",
    ]
    entries, art_doc = _export_entries(release=True)
    entries["content/art/shared/ui/a.png"] = b"changed"
    assert export_check.check_art(entries, art_doc) == [
        "包内美术 SHA 不符：shared/ui/a.png"
    ]
    assert export_check.check_art(entries, b"{}")[0] == "包内美术清单与工程清单不一致"


def test_export_check_accepts_omitted_art_only_when_absent_and_listed():
    entries, art_doc = _export_entries(release=True)
    name = "content/art/shared/ui/a.png"
    entries[export_check.ART_TRANSCODE] = json.dumps(
        {"files": {}, "omitted": ["shared/ui/a.png"]}
    ).encode()
    assert export_check.check_art(entries, art_doc) == [
        "登记为不打包的美术仍在包里：shared/ui/a.png"
    ]
    del entries[name]
    assert export_check.check_art(entries, art_doc) == []
    entries[export_check.ART_TRANSCODE] = json.dumps(
        {"files": {}, "omitted": ["shared/ui/a.png", "shared/ui/gone.png"]}
    ).encode()
    assert export_check.check_art(entries, art_doc) == [
        "转码表登记了清单外的美术：shared/ui/gone.png"
    ]


def test_export_check_accepts_lossless_webp_swap_registered_in_transcode_table():
    entries, art_doc = _export_entries(release=True)
    name = "content/art/shared/ui/a.png"
    source_sha = hashlib.sha256(entries[name]).hexdigest()
    webp = b"RIFF\x10\x00\x00\x00WEBPVP8L fixture"
    table = {
        "shared/ui/a.png": {
            "codec": "webp_lossless",
            "sha256": hashlib.sha256(webp).hexdigest(),
            "size": len(webp),
            "source_sha256": source_sha,
        }
    }
    entries[name] = webp
    entries[export_check.ART_TRANSCODE] = json.dumps({"files": table}).encode()
    assert export_check.check_art(entries, art_doc) == []
    # 方案一的 q90 有损同样认，没登记的编码方式要报出来。
    for codec, expected in (
        ("webp_lossy_q90", []),
        ("webp_lossy_q50", ["包内美术转码方式未登记：shared/ui/a.png"]),
    ):
        table["shared/ui/a.png"]["codec"] = codec
        entries[export_check.ART_TRANSCODE] = json.dumps({"files": table}).encode()
        assert export_check.check_art(entries, art_doc) == expected
    table["shared/ui/a.png"]["codec"] = "webp_lossless"
    entries[export_check.ART_TRANSCODE] = json.dumps({"files": table}).encode()
    # 包内字节被改、原图 SHA 对不上、不是 WebP、登记了清单外的文件，都要报出来。
    entries[name] = webp + b"x"
    assert export_check.check_art(entries, art_doc) == [
        "包内美术转码后 SHA 不符：shared/ui/a.png"
    ]
    entries[name] = webp
    table["shared/ui/a.png"]["source_sha256"] = "0" * 64
    entries[export_check.ART_TRANSCODE] = json.dumps({"files": table}).encode()
    assert export_check.check_art(entries, art_doc) == [
        "包内美术转码的原图 SHA 与清单不符：shared/ui/a.png"
    ]
    fake = b"\x89PNG not webp"
    table["shared/ui/a.png"] |= {
        "source_sha256": source_sha,
        "sha256": hashlib.sha256(fake).hexdigest(),
    }
    table["shared/ui/gone.png"] = dict(table["shared/ui/a.png"])
    entries[name] = fake
    entries[export_check.ART_TRANSCODE] = json.dumps({"files": table}).encode()
    assert export_check.check_art(entries, art_doc) == [
        "包内美术登记为 WebP 但不是 WebP：shared/ui/a.png",
        "转码表登记了清单外的美术：shared/ui/gone.png",
    ]


@pytest.mark.parametrize("release", [False, True])
@pytest.mark.parametrize("relative", ["sfx/index.json", "sfx/sfx_4.ogg"])
def test_export_sfx_payload_requires_archive_bytes_and_matching_sha(release, relative):
    entries, art_doc = _export_entries(release=release)
    mode = "release" if release else "debug"
    assert export_check.check_export(entries, art_doc, mode) == []
    entries["data/" + relative] = b"changed"
    errors = export_check.check_export(entries, art_doc, mode)
    assert any("载荷SHA不符：" + relative in error for error in errors)
    del entries["data/" + relative]
    errors = export_check.check_export(entries, art_doc, mode)
    assert any("缺少清单载荷：" + relative in error for error in errors)


@pytest.mark.parametrize(
    "pointer_sha,registered,expected",
    [
        ("a" * 64, True, coverage.DELIVERED),
        ("b" * 64, True, coverage.UNPACKAGED),
        ("a" * 64, False, coverage.UNPACKAGED),
    ],
)
def test_coverage_matches_lfs_oid_at_the_exact_manifest_path(
    tmp_path, pointer_sha, registered, expected
):
    art = _art_fixture(tmp_path)
    art_manifest.main(["--root", str(tmp_path)])
    manifest = art / "export_manifest.json"
    doc = json.loads(manifest.read_text(encoding="utf-8"))
    for row in doc["files"]:
        if row["path"] == "shared/endings/e0_bg.png":
            row["sha256"] = "a" * 64
            if not registered:
                row["path"] = "shared/endings/other.png"
    manifest.write_text(json.dumps(doc), encoding="utf-8")
    _png(
        art / "shared/endings/e0_bg.png",
        (
            "version https://git-lfs.github.com/spec/v1\noid sha256:"
            + pointer_sha
            + "\nsize 123\n"
        ).encode(),
    )
    items, _ = coverage.evaluate(tmp_path, _inventory())
    assert {item.id: item.status for item in items}["ending:e0_bg"] == expected


def test_ui_hd2d_callers_are_listed():
    """UI-27：直接按 ui:hd2d.* 取图的界面脚本都要登记在 ui_hd2d 组的 code 里。"""
    inventory = json.loads((ROOT / coverage.INVENTORY).read_text(encoding="utf-8"))
    group = next(g for g in inventory["groups"] if g["group"] == "ui_hd2d")
    pattern = re.compile(r'&"hd2d\.|"ui:hd2d\.|StringName\("hd2d\.')
    callers = {
        path.relative_to(ROOT).as_posix()
        for path in (ROOT / "game").rglob("*.gd")
        if pattern.search(path.read_text(encoding="utf-8"))
    }
    assert callers and callers <= set(group["code"]), sorted(
        callers - set(group["code"])
    )
    for path in group["code"]:
        assert (ROOT / path).is_file(), path


def test_ui_hd2d_manifest_parts_cover_out_of_band_entries():
    """ui_hd2d 清单不怕重跑 build_ui_hd2d.py（2026-11-11）：
    不由 build_ui_hd2d 引入的生成模块产出的条目，必须逐条登记在 art_source/ui/hd2d/manifest_parts/*.json（与清单完全一致），
    片段里的烧字 id 必须在清单 text_baked_exceptions 里。完整核对（重算 items()，需 cv2）用 build_ui_hd2d.py --check。"""
    hd = ROOT / "art_source/ui/hd2d"
    if not hd.is_dir():
        pytest.skip("开源分支不含 art_source/，跳过生成源码片段核对")
    doc = json.loads(
        (ROOT / "content/art/shared/ui_hd2d/manifest.json").read_text(encoding="utf-8")
    )
    by_id = {e["id"]: e for e in doc["assets"]}
    builder = (hd / "build_ui_hd2d.py").read_text(encoding="utf-8")
    modules = set(re.findall(r"^\s*import (\w+)", builder, re.M)) | {"build_ui_hd2d"}
    part_ids: set[str] = set()
    for f in sorted((hd / "manifest_parts").glob("*.json")):
        part = json.loads(f.read_text(encoding="utf-8"))
        for e in part["assets"]:
            assert e["id"] not in part_ids, (f.name, e["id"])
            part_ids.add(e["id"])
            assert by_id.get(e["id"]) == e, (f.name, e["id"])
        assert set(part.get("text_baked_exceptions", [])) <= set(
            doc["text_baked_exceptions"]
        ), f.name
    stray = sorted(
        e["id"]
        for e in doc["assets"]
        if Path(e.get("source_file", "")).stem not in modules
        and e["id"] not in part_ids
    )
    assert not stray, stray


def _split(entries: dict[str, bytes]) -> dict[str, dict[str, bytes]]:
    """资源打包设计 §5.3：把一份完整条目按分包规则拆成基础包、art.pck、audio.pck。"""
    packs: dict[str, dict[str, bytes]] = {
        "NewKoukai2.pck": {},
        "art.pck": {},
        "audio.pck": {},
    }
    for name, payload in entries.items():
        if name.startswith("content/art/"):
            packs["art.pck"]["res://" + name] = payload
        elif name.startswith(("data/music/", "data/sfx/")):
            packs["audio.pck"]["res://" + name] = payload
        else:
            packs["NewKoukai2.pck"][name] = payload
    return packs


def test_export_check_merges_split_packs_next_to_exe(tmp_path):
    entries, art_doc = _export_entries(release=True)
    (tmp_path / "NewKoukai2.exe").write_bytes(b"MZ not a pack")
    for name, pack in _split(entries).items():
        (tmp_path / name).write_bytes(_pck(pack))
    packs = export_check.read_packs(tmp_path / "NewKoukai2.exe")
    assert list(packs) == ["NewKoukai2.pck", "art.pck", "audio.pck"], "按载入顺序"
    assert export_check.check_split(packs) == []
    merged = export_check.merge_packs(packs)
    assert merged == entries, "PCKPacker 的 res:// 前缀统一去掉"
    assert export_check.check_export(merged, art_doc, "release") == []


def test_export_check_reads_split_packs_inside_macos_app(tmp_path):
    entries, _ = _export_entries(release=True)
    resources = tmp_path / "NewKoukai2.app/Contents/Resources"
    resources.mkdir(parents=True)
    for name, pack in _split(entries).items():
        (resources / name).write_bytes(_pck(pack))
    assert export_check.read_export(tmp_path / "NewKoukai2.app") == entries


def test_check_split_flags_misplaced_and_missing_packs():
    entries, _ = _export_entries(release=True)
    packs = _split(entries)
    packs["NewKoukai2.pck"]["content/art/shared/ui/stray.png"] = b"x"
    packs["art.pck"]["data/tables/goods.json"] = b"{}"
    errors = export_check.check_split(
        {
            name: {export_check._stored(k): v for k, v in pack.items()}
            for name, pack in packs.items()
        }
    )
    assert "基础包里仍有应在 art.pck 的文件：content/art/shared/ui/stray.png" in errors
    assert "art.pck 里有不属于它的文件：data/tables/goods.json" in errors
    del packs["audio.pck"]
    assert "分包不完整，缺少 audio.pck" in export_check.check_split(packs)


def test_export_check_rejects_two_base_packs(tmp_path):
    entries, _ = _export_entries(release=True)
    resources = tmp_path / "A.app/Contents/Resources"
    resources.mkdir(parents=True)
    (resources / "one.pck").write_bytes(_pck(entries))
    (resources / "two.pck").write_bytes(_pck(entries))
    with pytest.raises(ValueError, match="基础包不唯一"):
        export_check.read_packs(tmp_path / "A.app")


def test_split_presets_carry_feature():
    presets = (ROOT / "export_presets.cfg").read_text(encoding="utf-8")
    for preset in ("Windows Desktop", "macOS"):
        block = presets.split(f'name="{preset}"', 1)[1].split("[preset.", 1)[0]
        assert 'custom_features="split_packs"' in block, preset


def _data_pack(files: dict[str, bytes], category: str) -> bytes:
    import tempfile

    with tempfile.TemporaryDirectory() as folder:
        path = Path(folder) / "p.nkp"
        nkp.write(
            path,
            {"pack": "data." + category, "kind": "data", "root": category},
            [(name, content, None) for name, content in files.items()],
        )
        return path.read_bytes()


def _packed_data(entries: dict[str, bytes]) -> dict[str, bytes]:
    """把 _export_entries 的散放数据类别打成 .nkp，与 tools/export_game.py 导出的形态一致。"""
    result = {}
    groups: dict[str, dict[str, bytes]] = {}
    for name, content in entries.items():
        relative = name[5:] if name.startswith("data/") else ""
        if relative.startswith(export_check.PACKED_CATEGORIES):
            category, _, entry = relative.partition("/")
            groups.setdefault(category, {})[entry] = content
        else:
            result[name] = content
    rows = []
    for category, files in groups.items():
        blob = _data_pack(files, category)
        result[f"data/{category}.nkp"] = blob
        rows.append(
            {
                "file": f"{category}.nkp",
                "sha256": hashlib.sha256(blob).hexdigest(),
                "size": len(blob),
                "pack": "data." + category,
                "root": category,
                "entries": len(files),
            }
        )
    result[export_check.DATA_PACKS] = json.dumps({"packs": rows}).encode()
    return result


def test_expand_data_packs_restores_paths_for_debug_and_release():
    """数据打成 .nkp 后（nkp-format.md），展开回 data/<路径> 再做清单与原版图核对。"""
    for release in (False, True):
        entries, art_doc = _export_entries(release=release)
        packed = _packed_data(entries)
        assert "data/tables/goods.json" not in packed
        expanded, errors = export_check.expand_data_packs(packed)
        assert errors == []
        for name, content in entries.items():
            assert expanded[name] == content
        mode = "release" if release else "debug"
        assert export_check.check_export(expanded, art_doc, mode) == []


def test_expand_data_packs_flags_loose_tampered_and_classic_in_pack():
    entries, art_doc = _export_entries(release=True)
    loose = export_check.expand_data_packs(entries)[1]
    assert "数据散放文件未打包：data/tables/goods.json" in loose
    assert "包内缺少 data/packs.json" in loose
    packed = _packed_data(entries)
    packed["data/tables.nkp"] = packed["data/tables.nkp"][:-1] + b"x"
    assert export_check.expand_data_packs(packed)[1] == [
        "数据包 SHA 或大小与 packs.json 不符：tables.nkp"
    ]
    debug, _ = _export_entries(release=False)
    expanded, errors = export_check.expand_data_packs(_packed_data(debug))
    assert errors == []
    release_errors = export_check.check_export(expanded, art_doc, "release")
    assert "发布包含原版图像：data/maps/tilesets/t.png" in release_errors, (
        "包里的原版图也查得到"
    )
