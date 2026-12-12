"""#17 MML源事件与整数调制。只在离线内容构建中使用，不是运行时解释器。"""

from dataclasses import dataclass


def s16(value: int) -> int:
    value &= 65535
    return value - 65536 if value & 32768 else value


def s8(value: int) -> int:
    return (value & 127) - (value & 128)


def trunc(value: int, divisor: int) -> int:
    return (-1 if value < 0 else 1) * (abs(value) // divisor)


def parse_events(raw: bytes, start: int, end: int) -> list[dict]:
    """B92共享长度；FC/FD/FE优先采用v1纠错覆盖层。"""
    events, cursor = [], start
    sizes = {
        0xEE: 2,
        0xEF: 2,
        0xF0: 2,
        0xF1: 2,
        0xF2: 2,
        0xF3: 2,
        0xF4: 3,
        0xF5: 3,
        0xF6: 3,
        0xF7: 3,
    }
    while cursor < end:
        opcode = raw[cursor]
        length = (
            3
            if opcode < 0x60
            else 2
            if 0xE0 <= opcode <= 0xED
            else sizes.get(opcode, 1)
        )
        if cursor + length > end:
            raise ValueError("MML事件截断")
        row = {
            "offset": cursor,
            "opcode": opcode,
            "length": length,
            "raw_hex": raw[cursor : cursor + length].hex(),
        }
        if opcode == 0xF4:
            row["instrument"] = (
                cursor + int.from_bytes(raw[cursor + 1 : cursor + 3], "little")
            ) & 65535
        events.append(row)
        cursor += length
        if opcode == 0xFF:
            break
    if cursor != end or not events or events[-1]["opcode"] != 0xFF:
        raise ValueError("MML序列终止/跨度不一致")
    return events


def tempo_increment(kind: int, value: int, previous: int) -> int:
    if kind == 1:
        value = (0x1312D // ((256 - value) * 18)) & 255
    return previous if value == 0 else value * 17998 // 100


@dataclass
class WaveState:
    phase: int = 0
    step: int = 0
    direction: int = 1
    counter: int = 0


def wave(state: WaveState, mode: int, noise: list[int] | None = None) -> int:
    """F66..102F：五种波形的顺序按100C表，不按函数地址排序。"""
    if not state.step:
        return state.phase
    old = state.phase
    delta = s16(state.step * state.direction * (2 if mode == 2 else 1))
    value = s16(old + delta)
    crossed = bool((old ^ value) & 0x8000)
    if mode == 1:
        period = 32767 // state.step
        if not period:
            raise ValueError("波形周期除数为零")
        state.phase = -32768 if (state.counter // period) & 1 else 32767
        value = state.phase
    elif mode == 3:
        period = (32767 // state.step) | 1
        seed = noise if noise is not None else [0]
        if s16(state.counter) % period == 0:
            product = s16(seed[0]) * 899
            seed[0] = product - trunc(product, 32767) * 32767
        value = seed[0]
    elif mode == 2:
        if crossed and (state.direction ^ value) & 0x8000:
            state.direction = -state.direction
            value = old
        state.phase = value
    elif mode == 4:
        state.phase = 32767 if old == 32767 or crossed else value
        value = state.phase
    else:
        state.phase = -old if crossed else value
        value = old if crossed else value
    return -32767 if value == -32768 else value


def pitch_modulate(base: int, amount: int, extent: int) -> int:
    """103D..10A4：正分支两次整除，负分支保留16位加法进位再共同缩放。"""
    fnum, block = base & 1023, base & 0x1C00
    if amount >= 0:
        value = fnum + ((fnum * amount // 32767) * extent // 32767)
        while value > 1023:
            if block >= 0x1C00:
                value, block = 1023, 0x1C00
                break
            block += 1024
            value >>= 1
    else:
        scaled = ((-amount) * extent // 32767) & 65535
        divisor, dividend = scaled + 32767, fnum * 32767
        if divisor > 65535:
            divisor >>= 1
            dividend >>= 1
        value = dividend // divisor
    return value | block
