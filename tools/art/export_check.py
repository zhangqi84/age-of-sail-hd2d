"""H1 #229：检查导出产物里的美术载荷（只读包内字节，不运行导出程序）。

- 两种导出都要：content/art/export_manifest.json 的每个文件都在包里且 SHA 一致，
  包内清单与工程清单逐字节相同，content/art 的 PNG 没有经引擎导入转换；
  data/manifest.json 列出的每个载荷都在包里且 SHA 一致。
- 发布导出（--mode release）：包里不得有任何原版图像（data/images/ 全部、data/maps/ 下的
  PNG 与 data/font/original/ 下的字模图集），data/manifest.json 也不得再登记它们。
- 调试导出（--mode debug）：保留忠实 2D 所需的原版图像。
- 发布导出另查忠实 2D 视图（M7-16 / HD2D-16）：该视图已在 C1 第二步删除，包里不得再有
  game/views/classic/ 下的文件或旧的 classic 阶段场景。

数据按类别打成 .nkp（docs/architecture/nkp-format.md）：data/packs.json 列出的包先展开成
data/<路径> 条目再做上面的检查；tables、events、maps、images 不得再有散放文件。
支持 .pck、macOS .app 目录与 .zip。分包导出（资源打包设计 §5.3）另查美术只在 art.pck、
音乐音效只在 audio.pck，各包按载入顺序合并后再做上面的检查。

用法：
    python tools/art/export_check.py --export <产物> --mode debug|release
"""

from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import struct
import sys
import zipfile

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from pack import nkp  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
ART_MANIFEST = "content/art/export_manifest.json"
## 12-09 方案二、三：打包时换成无损 WebP 的 PNG（files）与有意不打包的条目（omitted）登记在这张包内转码表里
## （tools/export/split_packs.gd）。
ART_TRANSCODE = "content/art/export_transcode.json"
TRANSCODE_CODECS = ("webp_lossless", "webp_lossy_q90")
## 资源打包设计 §5.3：分包的文件名与各自收的路径前缀（与 PackMount、tools/export/split_packs.gd 一致）。
SPLIT_PACKS = ["art.pck", "audio.pck"]
SPLIT_PREFIXES = {
    "art.pck": "content/art/",
    "audio.pck": ("data/music/", "data/sfx/"),
}
SIGNED_PREFIXES = ("ext_", "patch_")
DATA_MANIFEST = "data/manifest.json"
DATA_PACKS = "data/packs.json"
# 打成 .nkp 的数据类别（tools/pack/pack_data.py CATEGORIES），与导出插件 PACKED_CATEGORIES 一致
PACKED_CATEGORIES = ("tables/", "events/", "maps/", "images/")
CLASSIC_VIEWS = "game/views/classic/"
# C1 第二步删掉的忠实 2D 阶段场景（标题场景两套共用，保留）。
RETIRED_CLASSIC_SCENES = frozenset(
    f"game/scenes/{stage}.tscn" for stage in ("port", "sea", "battle", "duel", "ending")
)


def parse_pck(blob: bytes) -> dict[str, bytes]:
    """Godot 4.7 格式 4：严格读取未加密独立 PCK，校验索引边界和每项 MD5。"""
    if len(blob) < 112:
        raise ValueError("PCK头不完整")
    magic, version, major, _, _, flags = struct.unpack_from("<6I", blob)
    if magic != 0x43504447 or version != 4 or major != 4 or flags & 1:
        raise ValueError("仅支持Godot格式4未加密独立PCK")
    base, directory = struct.unpack_from("<QQ", blob, 24)
    if not 112 <= base <= directory <= len(blob) - 4:
        raise ValueError("PCK目录位置越界")
    count = struct.unpack_from("<I", blob, directory)[0]
    cursor = directory + 4
    entries: dict[str, bytes] = {}
    for _ in range(count):
        if cursor + 4 > len(blob):
            raise ValueError("PCK目录被截断")
        length = struct.unpack_from("<I", blob, cursor)[0]
        cursor += 4
        if not length or cursor + length + 36 > len(blob):
            raise ValueError("PCK条目被截断")
        name = blob[cursor : cursor + length].rstrip(b"\0").decode("utf-8")
        cursor += length
        offset, size = struct.unpack_from("<QQ", blob, cursor)
        cursor += 16
        md5 = blob[cursor : cursor + 16]
        cursor += 16
        entry_flags = struct.unpack_from("<I", blob, cursor)[0]
        cursor += 4
        if entry_flags or name in entries or base + offset + size > directory:
            raise ValueError("PCK条目标志、重复路径或载荷边界无效：" + name)
        payload = blob[base + offset : base + offset + size]
        if hashlib.md5(payload).digest() != md5:
            raise ValueError("PCK条目MD5不符：" + name)
        entries[name] = payload
    if cursor != len(blob):
        raise ValueError("PCK目录尾部未完整消费")
    return entries


def read_pck(path: Path) -> dict[str, bytes]:
    return parse_pck(path.read_bytes())


def _stored(name: str) -> str:
    """PCKPacker 打的包按 res:// 全路径登记，引擎导出的不带前缀；统一成后者。"""
    return name[len("res://") :] if name.startswith("res://") else name


def _is_side_pack(name: str) -> bool:
    return name in SPLIT_PACKS or name.startswith(SIGNED_PREFIXES)


def _pack_order(name: str) -> tuple[int, str]:
    """载入顺序（与 PackMount 相同）：基础 → 美术 → 音频 → 扩展 → 补丁，同类按文件名。"""
    if name in SPLIT_PACKS:
        return (1 + SPLIT_PACKS.index(name), name)
    if name.startswith(SIGNED_PREFIXES[0]):
        return (3, name)
    if name.startswith(SIGNED_PREFIXES[1]):
        return (4, name)
    return (0, name)


def read_packs(path: Path) -> dict[str, dict[str, bytes]]:
    """按载入顺序取出导出产物里的各包（文件名 → 条目）。

    支持 .pck、macOS .app 目录、.zip 和 Windows .exe；分包导出（资源打包设计 §5.3）的
    art.pck、audio.pck、ext_*.pck、patch_*.pck 与基础包放在一起，基础包必须唯一。"""
    blobs: dict[str, bytes] = {}
    if path.is_dir():
        for pack in (path / "Contents/Resources").glob("*.pck"):
            blobs[pack.name] = pack.read_bytes()
    elif path.suffix == ".zip":
        with zipfile.ZipFile(path) as archive:
            for name in archive.namelist():
                if name.endswith(".pck"):
                    blobs[Path(name).name] = archive.read(name)
    else:
        # Windows 导出把数据包放在同名 .pck（未嵌入 exe）；分包放在同一目录。
        base = path.with_suffix(".pck") if path.suffix == ".exe" else path
        blobs[base.name] = base.read_bytes()
        if not _is_side_pack(base.name):
            for pack in base.parent.glob("*.pck"):
                if _is_side_pack(pack.name):
                    blobs[pack.name] = pack.read_bytes()
    if sum(1 for name in blobs if not _is_side_pack(name)) != 1:
        raise ValueError("导出产物里的基础包不唯一")
    packs: dict[str, dict[str, bytes]] = {}
    for name in sorted(blobs, key=_pack_order):
        packs[name] = {
            _stored(key): value for key, value in parse_pck(blobs[name]).items()
        }
    return packs


def merge_packs(packs: dict[str, dict[str, bytes]]) -> dict[str, bytes]:
    """按载入顺序合并，后载入的同路径覆盖先载入的，等于游戏运行时看到的 res://。"""
    merged: dict[str, bytes] = {}
    for entries in packs.values():
        merged.update(entries)
    return merged


def read_export(path: Path) -> dict[str, bytes]:
    return merge_packs(read_packs(path))


def expand_data_packs(entries: dict[str, bytes]) -> tuple[dict[str, bytes], list[str]]:
    """把 data/packs.json 列出的 .nkp 展开成 data/<路径> 条目（逐条按包内 SHA 读出），
    后面的清单与原版图核对照旧；打包类别下不得再有散放文件。"""
    errors = [
        "数据散放文件未打包：" + name
        for name in sorted(entries)
        if name.startswith("data/") and name[5:].startswith(PACKED_CATEGORIES)
    ]
    if DATA_PACKS not in entries:
        return entries, errors + ["包内缺少 " + DATA_PACKS]
    result = dict(entries)
    for row in json.loads(entries[DATA_PACKS])["packs"]:
        name = "data/" + row["file"]
        blob = entries.get(name)
        if blob is None:
            errors.append("包内缺少数据包：" + row["file"])
            continue
        if (
            hashlib.sha256(blob).hexdigest() != row["sha256"]
            or len(blob) != row["size"]
        ):
            errors.append("数据包 SHA 或大小与 packs.json 不符：" + row["file"])
            continue
        try:
            package = nkp.Pack(name, blob)
            root = package.meta.get("root", "")
            for entry_id in package.order:
                path = f"{root}/{entry_id}" if root else entry_id
                result["data/" + path] = package.read(entry_id)
        except ValueError as error:
            errors.append(f"数据包无法读取：{row['file']}：{error}")
    return result, errors


def check_split(packs: dict[str, dict[str, bytes]]) -> list[str]:
    """资源打包设计 §5.3：分包时美术只在 art.pck、音频只在 audio.pck，两个包要同时在。"""
    present = [name for name in SPLIT_PACKS if name in packs]
    if not present:
        return []
    errors = [f"分包不完整，缺少 {name}" for name in SPLIT_PACKS if name not in packs]
    for name, entries in packs.items():
        for key in sorted(entries):
            owner = next(
                (
                    pack
                    for pack, prefix in SPLIT_PREFIXES.items()
                    if key.startswith(prefix)
                ),
                "",
            )
            if name in SPLIT_PACKS and owner != name:
                errors.append(f"{name} 里有不属于它的文件：{key}")
            elif name not in SPLIT_PACKS and owner in packs and not _is_side_pack(name):
                errors.append(f"基础包里仍有应在 {owner} 的文件：{key}")
    return errors


def is_classic_image(relative: str) -> bool:
    """发布包排除的原版图像（相对 data/）：images/ 全部、maps/ 与 font/original/ 下的 PNG。"""
    return relative.startswith("images/") or (
        relative.startswith(("maps/", "font/original/")) and relative.endswith(".png")
    )


def verify_manifest(entries: dict[str, bytes]) -> int:
    """只在包内查找文件；缺载荷与坏SHA均明确失败。"""
    if DATA_MANIFEST not in entries:
        raise ValueError("PCK缺少data/manifest.json")
    manifest = json.loads(entries[DATA_MANIFEST])
    rows = manifest["files"]
    if not rows:
        raise ValueError("PCK内容清单为空")
    seen = set()
    for row in rows:
        relative = row["path"]
        if (
            relative.startswith(("/", "res://", "user://"))
            or "\\" in relative
            or ".." in relative.split("/")
            or relative in seen
        ):
            raise ValueError("PCK清单路径无效：" + relative)
        seen.add(relative)
        name = "data/" + relative
        if name not in entries:
            raise ValueError("PCK缺少清单载荷：" + relative)
        if hashlib.sha256(entries[name]).hexdigest() != row["sha256"]:
            raise ValueError("PCK载荷SHA不符：" + relative)
    return len(rows)


def check_art(entries: dict[str, bytes], expected_manifest: bytes) -> list[str]:
    errors: list[str] = []
    packed = entries.get(ART_MANIFEST)
    if packed is None:
        return ["包内缺少 " + ART_MANIFEST]
    if packed != expected_manifest:
        errors.append("包内美术清单与工程清单不一致")
    transcoded: dict = {}
    omitted: set[str] = set()
    if ART_TRANSCODE in entries:
        table = json.loads(entries[ART_TRANSCODE])
        transcoded = table.get("files", {})
        omitted = set(table.get("omitted", []))
    listed: set[str] = set()
    for row in json.loads(packed)["files"]:
        listed.add(row["path"])
        name = "content/art/" + row["path"]
        swap = transcoded.get(row["path"])
        if row["path"] in omitted:
            if name in entries:
                errors.append("登记为不打包的美术仍在包里：" + row["path"])
        elif name not in entries:
            errors.append("包内缺少美术：" + row["path"])
        elif swap is None:
            if hashlib.sha256(entries[name]).hexdigest() != row["sha256"]:
                errors.append("包内美术 SHA 不符：" + row["path"])
        elif swap.get("codec") not in TRANSCODE_CODECS:
            errors.append("包内美术转码方式未登记：" + row["path"])
        elif swap.get("source_sha256") != row["sha256"]:
            errors.append("包内美术转码的原图 SHA 与清单不符：" + row["path"])
        elif hashlib.sha256(entries[name]).hexdigest() != swap.get("sha256"):
            errors.append("包内美术转码后 SHA 不符：" + row["path"])
        elif entries[name][:4] != b"RIFF" or entries[name][8:12] != b"WEBP":
            errors.append("包内美术登记为 WebP 但不是 WebP：" + row["path"])
    errors += [
        "转码表登记了清单外的美术：" + path
        for path in sorted((set(transcoded) | omitted) - listed)
    ]
    # 现代美术必须是原字节；出现 .import 说明还经过了引擎导入转换。
    errors += [
        "美术经过导入转换：" + name
        for name in sorted(entries)
        if name.startswith("content/art/") and name.endswith(".import")
    ]
    return errors


def check_classic(entries: dict[str, bytes], mode: str) -> list[str]:
    errors: list[str] = []
    try:
        verify_manifest(entries)
    except ValueError as error:
        errors.append(str(error))
    images = sorted(
        name
        for name in entries
        if name.startswith("data/") and is_classic_image(name[5:])
    )
    if mode == "release":
        errors += ["发布包含原版图像：" + name for name in images]
        if DATA_MANIFEST in entries:
            listed = [
                row["path"]
                for row in json.loads(entries[DATA_MANIFEST])["files"]
                if is_classic_image(row["path"])
            ]
            errors += ["发布包清单仍登记原版图像：" + path for path in listed]
    elif not images:
        errors.append("调试包缺少忠实 2D 的原版图像")
    return errors


def _source_name(name: str) -> str:
    """包内名还原成源路径：去掉 .remap，脚本的 .gdc 还原为 .gd。"""
    name = name.removesuffix(".remap")
    return name[:-1] if name.endswith(".gdc") else name


def check_classic_views(entries: dict[str, bytes]) -> list[str]:
    """忠实 2D 视图已删（C1 第二步）：包里不得再出现它的脚本目录或旧场景（防残留文件被导出）。"""
    errors: list[str] = []
    for name in sorted(entries):
        source = _source_name(name)
        if source in RETIRED_CLASSIC_SCENES:
            errors.append("发布包含已删除的忠实 2D 场景：" + name)
        elif source.startswith(CLASSIC_VIEWS):
            errors.append("发布包含忠实 2D 视图脚本：" + name)
    return errors


# 只供内容构建（tools/content/text.py、tools/text/）读取的源文件：运行时不读，不得进任何导出包。
# 审校记录、术语表与补充文本含原版派生文本；glossary/glyph_compat 也不是运行时文本包。
SOURCE_ONLY_PREFIXES = (
    "content/text/review/",
    "content/text/glossary.json",
    "content/text/glyph_compat.json",
    "content/text_supplements/",
)


def check_source_only(entries: dict[str, bytes]) -> list[str]:
    return [
        "导出包含构建专用源文件：" + name
        for name in sorted(entries)
        if name.startswith(SOURCE_ONLY_PREFIXES)
    ]


def check_export(
    entries: dict[str, bytes], expected_manifest: bytes, mode: str, root: Path = ROOT
) -> list[str]:
    if mode not in ("debug", "release"):
        raise ValueError("mode 只能是 debug 或 release")
    views = check_classic_views(entries) if mode == "release" else []
    return (
        check_art(entries, expected_manifest)
        + check_classic(entries, mode)
        + check_source_only(entries)
        + views
    )


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--export", type=Path, required=True, help="导出产物路径")
    parser.add_argument("--mode", choices=("debug", "release"), required=True)
    parser.add_argument("--root", type=Path, default=ROOT, help="仓库根目录")
    args = parser.parse_args(argv)
    packs = read_packs(args.export)
    entries, data_errors = expand_data_packs(merge_packs(packs))
    expected = (args.root / ART_MANIFEST).read_bytes()
    errors = (
        check_split(packs)
        + data_errors
        + check_export(entries, expected, args.mode, args.root)
    )
    for error in errors[:50]:
        print(error, file=sys.stderr)
    if errors:
        print(f"共 {len(errors)} 处问题", file=sys.stderr)
        return 1
    art = len(json.loads(expected)["files"])
    images = sum(
        1 for name in entries if name.startswith("data/") and is_classic_image(name[5:])
    )
    views = sum(1 for name in entries if _source_name(name).startswith(CLASSIC_VIEWS))
    print(
        f"EXPORT_CHECK_OK mode={args.mode} entries={len(entries)} art={art} "
        f"classic_images={images} classic_views={views} packs={','.join(packs)} "
        f"data_packs={len(json.loads(entries[DATA_PACKS])['packs'])}"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
