"""K03：来源指纹与只读材料校验。"""

import hashlib
from pathlib import Path


def sha(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def read_hashes(path: Path) -> dict[str, str]:
    return {
        line.split(maxsplit=1)[1]: line.split(maxsplit=1)[0].lower()
        for line in path.read_text(encoding="utf-8").splitlines()
        if line.strip()
    }


def check_hashes(root: Path, expected: dict[str, str]) -> None:
    for name, digest in expected.items():
        if sha((root / name).read_bytes()) != digest:
            raise ValueError(f"SHA 不一致：{name}")
