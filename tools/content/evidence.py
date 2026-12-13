"""M2：只读输入与研究合同的统一 SHA 链；不信任证据中的绝对路径。"""

import json
from pathlib import Path, PurePosixPath

from .sources import read_hashes, sha


class Evidence:
    def __init__(self, original: Path, research: Path | None, repo: Path):
        self.original, self.research, self.repo = original, research, repo
        self.original_hashes = read_hashes(repo / "docs/inputs/original-files.sha256")
        self.research_hashes = (
            read_hashes(repo / "docs/inputs/research-exports.sha256")
            if research is not None
            else {}
        )
        self.used: dict[str, str] = {}

    def _read(self, path: Path, expected: str, key: str) -> bytes:
        value = path.read_bytes()
        if sha(value) != expected:
            raise ValueError(f"SHA 不一致：{key}")
        self.used[key] = expected
        return value

    def source(self, name: str) -> bytes:
        return self._read(self.original / name, self.original_hashes[name], name)

    def document(self, relative: str):
        key = "exports/" + relative
        return json.loads(
            self._read(self.research / relative, self.research_hashes[key], key)
        )

    def supplement(self, family: str, filename: str):
        for group in self.document("resource-catalog/dos-v1/contract-supplements.json"):
            for item in group["documents"]:
                raw = item["path"].replace("\\", "/")
                if "/" + family + "/" in raw and raw.endswith("/" + filename):
                    relative = "artifacts/" + raw.split("/artifacts/", 1)[1]
                    path = self.research.parent / relative
                    return json.loads(self._read(path, item["sha256"], relative))
        raise ValueError(f"缺少经锁定的研究补充：{family}/{filename}")


def destination(project: Path, relative: str, protected: tuple[Path, ...] = ()) -> Path:
    rel = PurePosixPath(relative)
    if (
        rel.is_absolute()
        or ".." in rel.parts
        or rel.parts[0] not in ("data", "build", "game")
    ):
        raise ValueError("非法输出路径")
    path = project.resolve() / relative
    if path.resolve() != path or path.exists():
        raise ValueError(f"输出已存在或经过链接：{relative}")
    for source in protected:
        if source is None:
            continue
        if path.is_relative_to(source.resolve()) or source.resolve().is_relative_to(
            path
        ):
            raise ValueError("输出与只读材料重叠")
    path.parent.mkdir(parents=True, exist_ok=True)
    return path


def json_bytes(value) -> bytes:
    return (
        json.dumps(value, ensure_ascii=False, sort_keys=True, indent=2) + "\n"
    ).encode("utf-8")
