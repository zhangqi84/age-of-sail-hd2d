"""验收：无（导出入口与素材完整性门槛自检）
原始图像导出前的失败门。
"""

import hashlib
import json
import pytest
from pathlib import Path

from tools.export_game import (
    DATA_PACKS_ENV,
    copy_how_to_open,
    export_command,
    SPLIT_PRESETS,
    fallback_placeholders,
    pack_dir,
    split_command,
    stage_data_packs,
    text_gaps,
    verify_data,
    verify_text,
)


def test_corrupt_payload_is_rejected_before_export(tmp_path):
    root = tmp_path / "data"
    root.mkdir()
    image = root / "sample.png"
    image.write_bytes(b"verified bytes")
    manifest = {
        "verified": True,
        "files": [
            {
                "path": "sample.png",
                "sha256": hashlib.sha256(image.read_bytes()).hexdigest(),
            }
        ],
    }
    (root / "manifest.json").write_text(json.dumps(manifest), encoding="utf-8")
    verify_data(tmp_path)
    image.write_bytes(b"corrupt")
    with pytest.raises(ValueError, match="SHA"):
        verify_data(tmp_path)


def test_missing_manifest_rejects_export(tmp_path):
    with pytest.raises(FileNotFoundError):
        verify_data(tmp_path)


def test_synthetic_export_requires_explicit_opt_in(tmp_path):
    root = tmp_path / "data"
    root.mkdir()
    payload = root / "initial_state.json"
    payload.write_bytes(b"synthetic")
    manifest = {
        "verified": True,
        "synthetic": True,
        "files": [
            {
                "path": payload.name,
                "sha256": hashlib.sha256(payload.read_bytes()).hexdigest(),
            }
        ],
    }
    (root / "manifest.json").write_text(json.dumps(manifest), encoding="utf-8")
    with pytest.raises(ValueError, match="合成"):
        verify_data(tmp_path)
    verify_data(tmp_path, allow_synthetic=True)
    payload.write_bytes(b"corrupt")
    with pytest.raises(ValueError, match="SHA"):
        verify_data(tmp_path, allow_synthetic=True)


def test_export_command_separates_debug_release_and_pack_only():
    """#229：调试与发布导出的命令行；调试数据包在 --export-debug 后追加 --export-pack。"""
    project, output = Path("proj"), Path("out.pck")
    base = ["godot", "--headless", "--path", str(project.resolve())]
    target = ["macOS", str(output.resolve())]
    assert export_command("godot", project, "macOS", output, False, False) == [
        *base,
        "--export-debug",
        *target,
    ]
    assert export_command("godot", project, "macOS", output, False, True) == [
        *base,
        "--export-debug",
        *target,
        "--export-pack",
        *target,
    ]
    assert export_command("godot", project, "macOS", output, True, False) == [
        *base,
        "--export-release",
        *target,
    ]
    assert export_command("godot", project, "macOS", output, True, True) == [
        *base,
        "--export-pack",
        *target,
    ]


def test_desktop_exports_ship_how_to_open_unsigned_app(tmp_path):
    """首发不签名：桌面产物旁附打开说明，移动预设不附。"""
    for preset, keyword in (("macOS", "隐私与安全性"), ("Windows Desktop", "仍要运行")):
        out = tmp_path / preset / "NewKoukai2.bin"
        out.parent.mkdir()
        target = copy_how_to_open(preset, out)
        assert target == out.parent / "how-to-open.txt"
        assert keyword in target.read_text(encoding="utf-8")
    assert copy_how_to_open("Android", tmp_path / "a.apk") is None


def _text_data(tmp_path, review, ui_entries):
    root = tmp_path / "data/text"
    (root / "ui").mkdir(parents=True)
    index = {"counts": {"review": review}}
    (root / "index.json").write_text(json.dumps(index), encoding="utf-8")
    pack = {"locale": "zh_Hans", "entries": ui_entries}
    (root / "ui/zh_hans.json").write_text(json.dumps(pack), encoding="utf-8")


CLEAN_REVIEW = {
    "machine": 0,
    "stale": [],
    "misfiled": [],
    "outdated_batches": [],
    "unbatched": 0,
}


def test_release_text_gate_passes_fully_reviewed_text(tmp_path):
    """TEXT-14：简体全部 approved、界面包没有未绑定占位时可以发布。"""
    _text_data(tmp_path, CLEAN_REVIEW, {"ui:a": {"text": "甲", "review": "approved"}})
    assert text_gaps(tmp_path) == []
    verify_text(tmp_path)


def test_release_text_gate_rejects_machine_outdated_and_unbound(tmp_path, capsys):
    """TEXT-14：未审校、过期批次和未绑定原文的占位都拦下，兜底键只警告；--allow-text-gaps 只降为警告。"""
    review = dict(CLEAN_REVIEW, machine=6, outdated_batches=["24-new-copy-1"])
    entries = {
        "ui:facility.message": {
            "text": "占位",
            "review": "approved",
            "binding_status": "unbound",
        },
        "ui:pub.dice.hand": {
            "text": "占位",
            "review": "approved",
            "binding_status": "unbound",
        },
        "ui:bank.message": {"review": "machine", "variants": {"100": "dos-zh:x"}},
    }
    _text_data(tmp_path, review, entries)
    gaps = text_gaps(tmp_path)
    assert len(gaps) == 3
    assert "6 条未审校" in gaps[0]
    assert "24-new-copy-1" in gaps[1]
    assert "1 条未绑定" in gaps[2] and "ui:pub.dice.hand" in gaps[2]
    assert "bank" not in gaps[2] and "facility" not in gaps[2], "兜底键不拦"
    assert fallback_placeholders(tmp_path) == ["ui:facility.message"]
    with pytest.raises(ValueError, match="发布文本未达标"):
        verify_text(tmp_path)
    verify_text(tmp_path, allow_gaps=True)
    out = capsys.readouterr().out
    assert out.count("WARNING: 发布文本未达标") == 3
    assert "1 个兜底占位键" in out


def test_release_text_gate_requires_merged_review_counts(tmp_path):
    _text_data(tmp_path, {}, {})
    assert "counts.review" in text_gaps(tmp_path)[0]


def test_split_packs_land_next_to_base_pack():
    """资源打包设计 §5.3：art.pck、audio.pck 与基础包同处；macOS 在 .app 的 Contents/Resources。"""
    assert pack_dir(Path("out/NewKoukai2.exe")) == Path("out")
    assert pack_dir(Path("out/NewKoukai2.app")) == Path(
        "out/NewKoukai2.app/Contents/Resources"
    )
    project = Path("proj")
    assert split_command("godot", project, Path("out/NewKoukai2.app")) == [
        "godot",
        "--headless",
        "--path",
        str(project.resolve()),
        "-s",
        "res://tools/export/pack_tool.gd",
        "--",
        "split",
        "--out",
        str(Path("out/NewKoukai2.app/Contents/Resources").resolve()),
    ]
    assert SPLIT_PRESETS == ("Windows Desktop", "macOS")


def test_stage_data_packs_excludes_classic_images_only_for_release(tmp_path):
    """导出前把数据打成 .nkp 交给导出插件：发布不出 images 包、maps 包去掉原版图块 PNG。"""
    data = tmp_path / "data"
    for relative, content in {
        "tables/goods.json": b"{}",
        "maps/city/lisbon.json": b"{}",
        "maps/tilesets/t.png": b"tile",
        "images/index.json": b"{}",
    }.items():
        (data / relative).parent.mkdir(parents=True, exist_ok=True)
        (data / relative).write_bytes(content)
    release = stage_data_packs(tmp_path, tmp_path / "release", True)
    assert [(row["file"], row["entries"]) for row in release] == [
        ("tables.nkp", 1),
        ("maps.nkp", 1),
    ]
    debug = stage_data_packs(tmp_path, tmp_path / "debug", False)
    assert [(row["file"], row["entries"]) for row in debug] == [
        ("tables.nkp", 1),
        ("maps.nkp", 2),
        ("images.nkp", 1),
    ]
    assert DATA_PACKS_ENV == "NK2_EXPORT_DATA_PACKS"
