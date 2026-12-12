"""M3E六设施：中文版本锁、数值/ID独立转录；合成边界非原机历史。"""

import argparse
import hashlib
import json
import struct
from pathlib import Path

SHA = "5854c3fc79c53e7cdb7c6ed70ed5eb01d251786a886060c6846d468453a499bc"
MESSAGE_SHA = "f232fe2835b0dc216830b3bf92721b34df0932313f1deb8916a689e3089eabd8"


def trunc(a, b):
    return (abs(a) // b) * (-1 if a < 0 else 1)


def s32(value):
    return (value + 2**31) % 2**32 - 2**31


def build(main, messages):
    if hashlib.sha256(main).hexdigest() != SHA:
        raise ValueError("MAIN SHA不符")
    if hashlib.sha256(messages).hexdigest() != MESSAGE_SHA:
        raise ValueError("MESSAGE SHA不符")
    # 中文DS:B49A专用9WORD，第10项为相邻回调IP，明确不是平方外推。
    ranks = list(struct.unpack_from("<10H", main, 0x487EA))
    ids = [
        49,
        78,
        82,
        86,
        87,
        88,
        89,
        90,
        92,
        93,
        94,
        95,
        140,
        142,
        162,
        163,
        236,
        237,
        238,
        239,
        240,
        241,
        242,
        243,
        245,
        246,
        247,
        299,
        300,
        301,
        302,
        326,
        327,
        328,
        329,
        332,
        333,
        458,
        459,
        460,
        461,
        462,
        463,
        530,
        545,
        546,
        547,
        754,
        802,
        804,
        805,
        806,
        807,
        853,
        929,
    ]
    text_ids = {}
    for index in ids:
        offset = struct.unpack_from(">H", messages, index * 2)[0]
        text_ids[str(index)] = f"dos-zh:MESSAGE.DAT:byte:{offset:08X}"
    quotes = []
    # 中文2EEB7/2EF2A：独立signed除法，乘积低32，禁止直接从GD回读快照。
    for price in [-32768, -3, -1, 0, 1, 2, 3, 999, 32767]:
        base = trunc(price, 2) * 100
        for charm in [0, 1, 99, 100, 200, 255]:
            quotes.append(
                dict(
                    price=price,
                    charm=charm,
                    base=base,
                    counter=s32(base + trunc(s32(charm * base), 200)),
                )
            )
    experience = [
        dict(level=level, exp=exp, gap=(30 * min(level, 18) ** 2 - exp) % 65536)
        for level in [0, 1, 17, 18, 19, 100, 255]
        for exp in [0, 1, 9719, 9720, 9721, 65535]
    ]
    return dict(
        source_sha256=SHA,
        message_sha256=MESSAGE_SHA,
        method="中文代码公式独立Python转录，输入合成，非原版运行/回放",
        rank_table_offset=0x487EA,
        rank_thresholds=ranks,
        text_ids=text_ids,
        quotes=quotes,
        experience=experience,
    )


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--original", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    result = build(
        (args.original / "MAIN.EXE").read_bytes(),
        (args.original / "MESSAGE.DAT").read_bytes(),
    )
    args.out.parent.mkdir(parents=True, exist_ok=True)
    args.out.write_text(
        json.dumps(result, ensure_ascii=False, indent=2) + "\n", encoding="utf8"
    )


if __name__ == "__main__":
    main()
