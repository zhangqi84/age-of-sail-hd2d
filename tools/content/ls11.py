"""LS10/LS11 共用解码算法；REQ-M01-IDENTITY，仅读入字节，不执行原程序。

格式依据：研究 mod01_dos_ls_import.py 的 encoding-branch-coverage 合同。
目录自 0x110 起，每项为大端压缩长度、输出长度、文件偏移；0 长度结束。
"""

from dataclasses import dataclass
from struct import unpack_from


class FormatError(ValueError):
    """容器不完整、非法回引用或资源预算超限。"""


@dataclass(frozen=True)
class Member:
    index: int
    offset: int
    packed_size: int
    unpacked_size: int
    data: bytes


class CodeReader:
    """MSB 优先；宽度由连续1加终止0编码，再跟同宽尾数。"""

    def __init__(self, source: bytes) -> None:
        self.source = source
        self.cursor = 0

    def bit(self) -> int:
        byte, shift = divmod(self.cursor, 8)
        if byte >= len(self.source):
            raise FormatError("压缩位流截断")
        self.cursor += 1
        return (self.source[byte] >> (7 - shift)) & 1

    def code(self) -> int:
        width = 1
        while self.bit() == 1:
            width += 1
            if width > 32:
                raise FormatError("变长码超过32位")
        tail = 0
        for _ in range(width):
            tail = tail * 2 + self.bit()
        return (1 << width) - 2 + tail


def _expand(payload: bytes, size: int, dictionary: bytes) -> bytes:
    if len(payload) == size:
        return payload
    reader = CodeReader(payload)
    result = bytearray()
    while len(result) < size:
        token = reader.code()
        if token < 256:
            result.append(dictionary[token])
            continue
        distance = token - 256
        count = reader.code() + 3
        if not 1 <= distance <= len(result):
            raise FormatError("回引用距离无效")
        if count > size - len(result):
            raise FormatError("回引用超出声明输出长度")
        # 必须逐字节前向复制，以实现重叠回引用。
        for _ in range(count):
            result.append(result[-distance])
    return bytes(result)


def decode(source: bytes, *, max_output_bytes: int = 64 * 1024 * 1024) -> list[Member]:
    """解析两种真实签名；在分配解压缓冲前验证全部目录项及总预算。"""
    if len(source) < 0x114 or source[:4] not in (b"LS10", b"LS11"):
        raise FormatError("未知签名或容器头截断")
    if max_output_bytes < 0:
        raise FormatError("输出预算不能为负")
    cursor = 0x110
    directory: list[tuple[int, int, int]] = []
    total = 0
    while True:
        if cursor + 4 > len(source):
            raise FormatError("目录缺少结束标记")
        packed = unpack_from(">I", source, cursor)[0]
        if packed == 0:
            cursor += 4
            break
        if cursor + 12 > len(source) or len(directory) >= 65536:
            raise FormatError("目录截断或成员过多")
        packed, size, offset = unpack_from(">III", source, cursor)
        total += size
        if total > max_output_bytes:
            raise FormatError("解压长度超过输出预算")
        directory.append((packed, size, offset))
        cursor += 12
    for packed, _, offset in directory:
        if offset < cursor or offset + packed > len(source):
            raise FormatError("成员跨度落入目录或超过文件末尾")
    return [
        Member(
            i,
            offset,
            packed,
            size,
            _expand(source[offset : offset + packed], size, source[0x10:0x110]),
        )
        for i, (packed, size, offset) in enumerate(directory)
    ]
