"""M2 完整内容清单；只收口同一次流水线新建的 initial 内容包。"""

import json
import re
from pathlib import Path
from jsonschema import Draft202012Validator
from tools.schema.generate import schemas
from .evidence import json_bytes
from .sources import sha


PAYLOAD_PATTERN = r"^(?:music/remaster/licenses/musescore_general_license\.md|(?:tables/[a-z_]+|initial_state)\.json|(?:maps|images|font|text|music|sfx|events|packs)/(?:[a-z0-9_-]+/)*[a-z0-9_-]+(?:\.idx)?\.(?:json|png|ogg))$"


def finalize(project: Path, repo: Path, reports: dict) -> dict:
    directory = project.resolve() / "data"
    manifest_path, initial_path = (
        directory / "manifest.json",
        directory / "initial_state.json",
    )
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    initial = json.loads(initial_path.read_text(encoding="utf-8"))
    sources = dict(manifest["sources"])
    exceptions = list(manifest["exceptions"])
    for step, report in reports.items():
        for name, digest in report.get("sources", {}).items():
            if name in sources and sources[name] != digest:
                raise ValueError("跨步骤来源SHA冲突：" + name)
            sources[name] = digest
        if step != "initial":
            exceptions.extend(
                {
                    "entity": str(item.get("id", item.get("code", step))),
                    "field": step,
                    "raw": item,
                    "reason": item.get("reason", "研究例外"),
                }
                for item in report.get("exceptions", [])
            )
    # 版本只由产出内容决定（#176）：导入器源码的格式化或重构不改变产物时，
    # 版本不变，冻结场景与存档无需迁移。初态先去掉版本字段再哈希，避免自引用；
    # music/sfx的index.json 含机器编译路径，不参与版本；OGG 使用编码前 PCM 指纹，
    # 避免 Vorbis 浮点编码的平台差异改变版本（#240）。
    initial["meta"]["data_version"] = ""
    version = content_version(directory, initial, sources, sorted(reports))
    initial["meta"]["data_version"] = version
    Draft202012Validator(schemas()["initial_state"]).validate(initial)
    initial_path.write_bytes(json_bytes(initial))
    files = payload_files(directory)
    manifest.update(
        data_version=version,
        sources=sources,
        files=files,
        exceptions=exceptions,
        verified=all(r.get("verified", False) for r in reports.values()),
    )
    Draft202012Validator(schemas()["manifest"]).validate(manifest)
    manifest_path.write_bytes(json_bytes(manifest))
    reports["initial"]["data_version"] = version
    return {
        "verified": manifest["verified"],
        "errors": [],
        "exceptions": [],
        "data_version": version,
        "files": len(files),
        "registered_exceptions": len(exceptions),
        "sha256": sha(manifest_path.read_bytes()),
    }


def refresh_manifest(project: Path) -> dict | None:
    """增量更新已有 data/manifest.json 的 files 校验表（供可选音频追加步骤调用）。"""
    directory = project.resolve() / "data"
    manifest_path = directory / "manifest.json"
    if not manifest_path.is_file():
        return None
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    files = payload_files(directory)
    manifest["files"] = files
    Draft202012Validator(schemas()["manifest"]).validate(manifest)
    manifest_path.write_bytes(json_bytes(manifest))
    return {
        "verified": manifest["verified"],
        "errors": [],
        "exceptions": [],
        "data_version": manifest["data_version"],
        "files": len(files),
        "sha256": sha(manifest_path.read_bytes()),
    }


VERSION_EXCLUDED = {"initial_state.json", "music/index.json", "sfx/index.json"}


def content_version(
    directory: Path, initial: dict, sources: dict, steps: list[str]
) -> str:
    """按产出内容计算数据版本；同样的产物在任何机器、任何工具写法下得到同一版本。"""
    files = [
        row for row in payload_files(directory) if row["path"] not in VERSION_EXCLUDED
    ]
    for family in ("music", "sfx"):
        audio_files = [
            row
            for row in files
            if row["path"].startswith(f"{family}/")
            and not row["path"].startswith("music/remaster/")
            and row["path"].endswith(".ogg")
        ]
        if audio_files:
            index = json.loads(
                (directory / f"{family}/index.json").read_text(encoding="utf-8")
            )
            pcm_hashes: dict[str, str] = {}
            for track in index.get("tracks", []):
                path, digest = track.get("file", ""), track.get("pcm_sha256", "")
                if (
                    path in pcm_hashes
                    or not isinstance(digest, str)
                    or not re.fullmatch(r"[0-9a-f]{64}", digest)
                ):
                    raise ValueError(f"{family} PCM 指纹无效或重复：" + path)
                pcm_hashes[path] = digest
            for row in audio_files:
                if row["path"] not in pcm_hashes:
                    raise ValueError(f"缺少{family} PCM 指纹：" + row["path"])
                # 只替换本次版本计算的临时行；payload_files/manifest 仍保存 OGG 的真实 SHA。
                row["sha256"] = pcm_hashes[row["path"]]
    return (
        "m2-"
        + sha(
            json_bytes(
                {
                    "sources": sources,
                    "files": files,
                    "initial": sha(json_bytes(initial)),
                    "steps": steps,
                }
            )
        )[:24]
    )


def payload_files(directory: Path) -> list[dict]:
    """列举内容载荷，并拒绝白名单之外的生成文件。"""
    files = []
    for path in sorted(directory.rglob("*")):
        if path.resolve() != path or path.is_symlink():
            raise ValueError("内容包内禁止链接：" + str(path))
        if not path.is_file() or path == directory / "manifest.json":
            continue
        relative = path.relative_to(directory).as_posix()
        # 引擎导入控制标记不是内容载荷，只允许明确列出的空文件。
        if (
            relative
            in {
                "images/.gdignore",
                "maps/.gdignore",
                "music/.gdignore",
                "sfx/.gdignore",
            }
            and path.read_bytes() == b""
        ):
            continue
        if not re.fullmatch(PAYLOAD_PATTERN, relative):
            raise ValueError("非法内容产物路径：" + relative)
        files.append({"path": relative, "sha256": sha(path.read_bytes())})
    return files
