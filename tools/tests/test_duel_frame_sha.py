"""验收：无（工具自检：单挑索引色帧与动作清单的 sha256 一致；RC1 严格走查缺 original:person:0:duel:defend_2，2026-10-26）。

ArtResolver 读单挑帧时按动作清单（content/art/hd2d/duel/<人物>/manifest.json）逐帧校验 sha256，
一帧不符整段判缺。合并冲突取舍不当会让帧文件和清单各留一个版本，这里逐帧复查；
迁移成动作包（duel_pack.py）后改查整包 sha256。
"""

from __future__ import annotations

import hashlib
import json
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[2]
DUEL = ROOT / "content/art/hd2d/duel"
LFS_POINTER = b"version https://git-lfs.github.com/spec/"


def _manifests() -> list[Path]:
    return sorted(
        p
        for p in DUEL.glob("*/manifest.json")
        if "states" in json.loads(p.read_text(encoding="utf-8"))
    )


@pytest.mark.parametrize("manifest", _manifests(), ids=lambda p: p.parent.name)
def test_frame_sha_matches_manifest(manifest: Path) -> None:
    data = json.loads(manifest.read_text(encoding="utf-8"))
    bad = []
    for state, spec in data["states"].items():
        if "pack" in spec:
            # 动作包（duel_pack.py）：整包 sha256 记在清单；逐帧像素由包头 sha256 守，GUT 逐帧复核。
            blob = (manifest.parent / spec["pack"]).read_bytes()
            if blob.startswith(LFS_POINTER):
                pytest.skip("动作包是 LFS 指针，本机没有载荷")
            if hashlib.sha256(blob).hexdigest() != spec["sha256"]:
                bad.append(spec["pack"])
            continue
        for index, row in enumerate(spec.get("frame_list", [])):
            blob = (manifest.parent / spec["dir"] / f"{index:03d}.png").read_bytes()
            if blob.startswith(LFS_POINTER):
                pytest.skip("帧是 LFS 指针，本机没有载荷")
            if row.get("sha256") and hashlib.sha256(blob).hexdigest() != row["sha256"]:
                bad.append(f"{state}/{index:03d}")
    assert not bad, f"{manifest.parent.name} 帧文件与动作清单 sha256 不符：{bad}"
