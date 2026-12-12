#!/usr/bin/env python3
"""通用资源包 .nkp 的读写与命令行（格式见 docs/architecture/nkp-format.md）。

用法：
  nkp.py pack <源目录> <输出.nkp> --pack <包 ID> --kind <类别> --root <根> [--meta <JSON 文件>]
  nkp.py list <包>
  nkp.py check <包>
  nkp.py extract <包> <目录>
"""

from __future__ import annotations

import argparse
import hashlib
import json
import re
import struct
import sys
import zlib
from pathlib import Path

MAGIC = b"NKPACK01"
VERSION = 1
HEADER = struct.Struct("<8sIIIIQII")
ENTRY = struct.Struct("<BBHQII32s")
assert HEADER.size == 40

CODEC_STORE = 0
CODEC_DEFLATE = 1
TYPE_BINARY = 0
TYPE_PNG = 1
TYPE_L8 = 2
TYPE_RGBA8 = 3
TYPE_JSON = 4
TYPE_TEXT = 5
TYPE_GLB = 6
TYPE_AUDIO = 7
# 这些类型本身已经压缩，原样存放
STORED_TYPES = {TYPE_PNG, TYPE_GLB, TYPE_AUDIO}
SUFFIX_TYPES = {
    ".png": TYPE_PNG,
    ".l8": TYPE_L8,
    ".rgba": TYPE_RGBA8,
    ".json": TYPE_JSON,
    ".txt": TYPE_TEXT,
    ".md": TYPE_TEXT,
    ".glb": TYPE_GLB,
    ".ogg": TYPE_AUDIO,
    ".wav": TYPE_AUDIO,
}
ID_PATTERN = re.compile(r"^[a-z0-9_.\-]+(/[a-z0-9_.\-]+)*$")
META_KEYS = ("pack", "kind", "root")


def check_id(entry_id: str) -> None:
    """条目 ID：小写 ASCII 与 _ . / -，不以 / 开头，不含 .. 和空段，1..1024 字节。"""
    raw = entry_id.encode("utf-8")
    if not 1 <= len(raw) <= 1024 or not ID_PATTERN.match(entry_id):
        raise ValueError(f"条目 ID 不合规：{entry_id!r}")
    if any(part in (".", "..") for part in entry_id.split("/")):
        raise ValueError(f"条目 ID 不合规：{entry_id!r}")


def type_for(name: str) -> int:
    return SUFFIX_TYPES.get(Path(name).suffix.lower(), TYPE_BINARY)


def write(path, meta: dict, entries) -> str:
    """写一个包。meta 须含 pack、kind、root；entries 为 (ID, 内容字节, 类型或 None) 的序列。
    相同输入得到逐字节相同的包。返回整包 sha256。"""
    for key in META_KEYS:
        # root 可为空串（条目直接挂在清单目录下）；pack、kind 必须非空
        if not isinstance(meta.get(key), str) or (key != "root" and not meta[key]):
            raise ValueError(f"包元数据缺少 {key}")
    if meta["root"].startswith("/") or ".." in meta["root"].split("/"):
        raise ValueError(f"包元数据 root 不合规：{meta['root']!r}")
    rows = []
    seen = set()
    for entry_id, raw, kind in entries:
        check_id(entry_id)
        if entry_id in seen:
            raise ValueError(f"条目 ID 重复：{entry_id}")
        seen.add(entry_id)
        rows.append(
            (entry_id, bytes(raw), type_for(entry_id) if kind is None else kind)
        )
    rows.sort(key=lambda row: row[0].encode("utf-8"))
    meta_bytes = json.dumps(
        meta, ensure_ascii=False, sort_keys=True, separators=(",", ":")
    ).encode("utf-8")
    data = bytearray()
    index = bytearray()
    at = HEADER.size + len(meta_bytes)
    # 内容相同的条目共用同一段数据（重复帧、镜像前的同图），索引各记一行、偏移相同
    shared = {}
    for entry_id, raw, kind in rows:
        digest = hashlib.sha256(raw).digest()
        if (digest, kind) not in shared:
            codec = CODEC_STORE
            stored = raw
            if kind not in STORED_TYPES:
                packed = zlib.compress(raw, 9)
                if len(packed) < len(raw):
                    codec, stored = CODEC_DEFLATE, packed
            shared[(digest, kind)] = (codec, at + len(data), len(stored))
            data += stored
        codec, offset, stored_length = shared[(digest, kind)]
        name = entry_id.encode("utf-8")
        index += struct.pack("<H", len(name)) + name
        index += ENTRY.pack(codec, kind, 0, offset, stored_length, len(raw), digest)
    index_offset = HEADER.size + len(meta_bytes) + len(data)
    header = HEADER.pack(
        MAGIC, VERSION, 0, len(rows), len(meta_bytes), index_offset, len(index), 0
    )
    blob = header + meta_bytes + bytes(data) + bytes(index)
    Path(path).write_bytes(blob)
    return hashlib.sha256(blob).hexdigest()


class Pack:
    """读包：open 时只解析文件头、元数据与索引；read 按偏移取条目并校验 SHA。"""

    def __init__(self, path, data: bytes | None = None):
        # data 给出时不读文件（导出核对直接读 PCK 里的包），path 只用于报错。
        self.path = Path(path)
        self.data = self.path.read_bytes() if data is None else bytes(data)
        data = self.data
        if len(data) < HEADER.size:
            raise ValueError(f"{path}: 文件太短")
        (
            magic,
            version,
            flags,
            count,
            meta_length,
            index_offset,
            index_length,
            reserved,
        ) = HEADER.unpack_from(data, 0)
        if magic != MAGIC or version != VERSION or flags or reserved:
            raise ValueError(f"{path}: 文件头不符")
        if (
            index_offset + index_length != len(data)
            or HEADER.size + meta_length > index_offset
        ):
            raise ValueError(f"{path}: 索引越界或文件长度不符")
        meta_raw = data[HEADER.size : HEADER.size + meta_length]
        self.meta = json.loads(meta_raw.decode("utf-8")) if meta_length else {}
        if not isinstance(self.meta, dict):
            raise ValueError(f"{path}: 包元数据不是对象")
        data_start = HEADER.size + meta_length
        self.entries = {}
        self.order = []
        at = index_offset
        end = index_offset + index_length
        previous = None
        for _ in range(count):
            if at + 2 > end:
                raise ValueError(f"{path}: 索引截断")
            (length,) = struct.unpack_from("<H", data, at)
            at += 2
            name = data[at : at + length]
            at += length
            if len(name) != length or at + ENTRY.size > end:
                raise ValueError(f"{path}: 索引截断")
            codec, kind, reserved_entry, offset, stored, raw, digest = (
                ENTRY.unpack_from(data, at)
            )
            at += ENTRY.size
            entry_id = name.decode("utf-8")
            check_id(entry_id)
            if previous is not None and name <= previous:
                raise ValueError(f"{path}: 索引没有按 ID 升序或有重复：{entry_id}")
            previous = name
            if codec not in (CODEC_STORE, CODEC_DEFLATE) or reserved_entry:
                raise ValueError(f"{path}: 条目 {entry_id} codec 或保留位不符")
            if codec == CODEC_STORE and stored != raw:
                raise ValueError(f"{path}: 条目 {entry_id} 原样存放但长度不一致")
            if offset < data_start or offset + stored > index_offset:
                raise ValueError(f"{path}: 条目 {entry_id} 偏移越界")
            self.entries[entry_id] = (codec, kind, offset, stored, raw, digest)
            self.order.append(entry_id)
        if at != end:
            raise ValueError(f"{path}: 索引末尾多出 {end - at} 字节")

    def read_stored(self, entry_id: str) -> bytes:
        codec, kind, offset, stored, raw, digest = self.entries[entry_id]
        return self.data[offset : offset + stored]

    def read(self, entry_id: str) -> bytes:
        codec, kind, offset, stored, raw, digest = self.entries[entry_id]
        blob = self.read_stored(entry_id)
        content = zlib.decompress(blob) if codec == CODEC_DEFLATE else blob
        if len(content) != raw or hashlib.sha256(content).digest() != digest:
            raise ValueError(f"{self.path}: 条目 {entry_id} 校验不符")
        return content

    def type_of(self, entry_id: str) -> int:
        return self.entries[entry_id][1]


def pack_directory(source, output, meta: dict) -> tuple[str, int]:
    """把 source 下的全部文件按相对路径打成一个包；返回 (整包 sha256, 条目数)。"""
    source = Path(source)
    files = sorted(
        p for p in source.rglob("*") if p.is_file() and not p.name.startswith(".")
    )
    entries = [(p.relative_to(source).as_posix(), p.read_bytes(), None) for p in files]
    return write(output, meta, entries), len(entries)


def main(argv) -> int:
    parser = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawTextHelpFormatter
    )
    sub = parser.add_subparsers(dest="command", required=True)
    pack = sub.add_parser("pack")
    pack.add_argument("source")
    pack.add_argument("output")
    pack.add_argument("--pack", required=True)
    pack.add_argument("--kind", required=True)
    pack.add_argument("--root", required=True)
    pack.add_argument("--meta")
    for name in ("list", "check"):
        sub.add_parser(name).add_argument("path")
    extract = sub.add_parser("extract")
    extract.add_argument("path")
    extract.add_argument("target")
    args = parser.parse_args(argv)
    if args.command == "pack":
        meta = (
            json.loads(Path(args.meta).read_text(encoding="utf-8")) if args.meta else {}
        )
        meta.update({"pack": args.pack, "kind": args.kind, "root": args.root})
        digest, count = pack_directory(args.source, args.output, meta)
        print(f"{args.output}：{count} 条，sha256 {digest}")
    elif args.command == "list":
        package = Pack(args.path)
        for entry_id in package.order:
            codec, kind, offset, stored, raw, digest = package.entries[entry_id]
            print(f"{entry_id}\t类型 {kind}\tcodec {codec}\t{stored}/{raw}")
    elif args.command == "check":
        package = Pack(args.path)
        for entry_id in package.order:
            package.read(entry_id)
        print(f"核对通过：{len(package.order)} 条")
    elif args.command == "extract":
        package = Pack(args.path)
        target = Path(args.target)
        for entry_id in package.order:
            out = target / entry_id
            out.parent.mkdir(parents=True, exist_ok=True)
            out.write_bytes(package.read(entry_id))
        print(f"解出 {len(package.order)} 条到 {target}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
