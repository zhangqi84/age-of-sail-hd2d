"""用临时 SHA 清单和微型 DAT/MES 跑真实读取链。"""

from pathlib import Path

from tools.content.evidence import Evidence
from tools.content.sources import sha
from tools.story.inventory import inspect_sources


def evidence_fixture(root: Path) -> Evidence:
    original, research, inputs = (
        root / "original",
        root / "exports",
        root / "docs/inputs",
    )
    for path in (original, research, inputs):
        path.mkdir(parents=True)
    source = (
        b"SNDT"
        + bytes(12)
        + bytes.fromhex("00000018ffffffff0004ffffa3060008ff000000dc0003002cc80000f2")
    )
    files = {"SNR0.DAT": source, "SNR0.MES": bytes.fromhex("00000004") + b"a\0"}
    for name, data in files.items():
        (original / name).write_bytes(data)
    (inputs / "original-files.sha256").write_text(
        "\n".join(f"{sha(data)}  {name}" for name, data in files.items()) + "\n",
        encoding="utf-8",
    )
    (inputs / "research-exports.sha256").write_text("", encoding="utf-8")
    return Evidence(original, research, root)


def test_inventory_uses_bytes_and_existing_texts(tmp_path):
    result = inspect_sources(
        evidence_fixture(tmp_path), {"dos-zh:SNR0.MES:byte:00000004"}
    )
    assert result["counts"] == {
        "scripts": 1,
        "chapters": 1,
        "sections": 1,
        "entries": 1,
        "nodes": 3,
        "bindings": 1,
        "text_references": 1,
    }
    assert result["errors"] == []
    assert result["nodes"][1]["text_ref"]["MES_offset"] == 4
    assert result["bindings"][0]["bank"] == "public"
    assert result["owners"]["dos-zh:SNR0.DAT:instruction:0000002C"] == [
        "dos-zh:SNR0.DAT:event:0000001C"
    ]


def test_missing_text_keeps_other_diagnostics_and_fails(tmp_path):
    result = inspect_sources(evidence_fixture(tmp_path), set())
    assert result["errors"] == [
        {
            "id": "dos-zh:SNR0.DAT:instruction:00000029",
            "reason": "文本引用缺少已有文案条目",
        }
    ]
    assert len(result["bindings"]) == 1
