"""离线MML→OPL寄存器事件；保留原整数规则，采用独立状态对象而非COM内存布局。"""

from dataclasses import dataclass, field
from .music_sequence import (
    WaveState,
    wave,
    s8,
    s16,
    trunc,
    tempo_increment,
    pitch_modulate,
)


@dataclass
class Voice:
    channel: int
    operator: int
    cursor: int
    restart: int
    length: int = 48
    gate: int = 45
    remaining: int = 1
    gate_remaining: int = 0
    loop_start: int = 0
    loop_end: int = 0
    repeats: int = 0
    first: bool = True
    volume: int = 0
    instrument: bytes = bytes(22)
    key_on: bool = False
    sounding: bool = False
    legato: bool = False
    last_note: int = 255
    frequency: int = 0
    base_frequency: int = 0
    articulation: bool = False
    modulation: bool = False
    phase_state: int = 3
    wave_state: WaveState = field(default_factory=WaveState)
    glide_pending: bool = False
    gliding: bool = False
    glide_negative: bool = False
    extent: int = 0
    attenuation: list[int] = field(default_factory=lambda: [63, 63])
    restart_frame: int = 0
    end_frame: int = 0


class Sequencer:
    def __init__(
        self,
        source: bytes,
        starts: list[int | None],
        tables: dict,
        pit_hz: int = 1193182,
    ):
        self.source, self.tables, self.pit_hz = source, tables, pit_hz
        self.tempo = tempo_increment(2, 120, 0)
        self.sequence_phase, self.mod_phase, self.global_counter = 0, 0, 0
        self.noise = [0x37D]  # FMDRV.COM初始5D0；每首离线曲目均从固定初态开始。
        self.irq, self.frame, self.bd = 0, 0, 0
        self.events: list[tuple[int, int, int]] = []
        self.markers: list[dict] = []
        self.voices = [
            Voice(i, (0, 1, 2, 8)[i], start or 0, start or 0)
            for i, start in enumerate(starts[:4])
        ]
        # OPL2：允许波形选择，不开启OPL3扩展模式；初始静音由器件reset提供。
        self.write(1, 0x20)
        self.write(0xBD, 0)

    def write(self, register: int, value: int) -> None:
        self.events.append((self.frame, register, value & 255))

    def key(self, voice: Voice, on: bool) -> None:
        voice.key_on = on
        self.write(0xB0 + voice.channel, (voice.frequency >> 8) | (0x20 if on else 0))
        if on:
            voice.sounding = True
            voice.phase_state = 3
        else:
            voice.gliding = False

    def frequency(self, voice: Voice, value: int) -> None:
        value &= 0x1FFF
        if value != voice.frequency:
            voice.frequency = value
            self.write(0xA0 + voice.channel, value & 255)
            self.write(0xB0 + voice.channel, value >> 8 | (0x20 if voice.key_on else 0))

    def volume(self, voice: Voice) -> None:
        amount = min(127, voice.volume) >> 1
        for i in range(2):
            raw = voice.instrument[5 + i]
            attenuation = min(
                63, (raw & 63) + (amount if i == 1 or voice.instrument[2] & 1 else 0)
            )
            value = (raw & 192) | attenuation
            if value != voice.attenuation[i]:
                voice.attenuation[i] = value
                self.write(0x40 + voice.operator + 3 * i, value)

    def instrument(self, voice: Voice, offset: int) -> None:
        if offset < 220 or offset + 22 > 1122 or (offset - 220) % 22:
            raise ValueError("乐器指针越界")
        voice.instrument = self.source[offset : offset + 22]
        voice.frequency, voice.key_on, voice.sounding = 0, False, False
        for register, value in (
            (0xA0 + voice.channel, 0),
            (0xB0 + voice.channel, 0),
            (0x80 + voice.operator, 15),
            (0x83 + voice.operator, 15),
            (0x40 + voice.operator, 63),
            (0x43 + voice.operator, 63),
        ):
            self.write(register, value)
        registers = (
            0x20 + voice.operator,
            0x23 + voice.operator,
            0xC0 + voice.channel,
            0xE0 + voice.operator,
            0xE3 + voice.operator,
            0x40 + voice.operator,
            0x43 + voice.operator,
            0x60 + voice.operator,
            0x63 + voice.operator,
            0x80 + voice.operator,
            0x83 + voice.operator,
        )
        for register, value in zip(registers, voice.instrument[:11]):
            self.write(register, value)
        voice.attenuation = list(voice.instrument[5:7])
        voice.modulation = bool(voice.instrument[21] and voice.articulation)
        voice.gliding = False
        self.volume(voice)

    def note(self, voice: Voice, pitch: int) -> None:
        # B D2实际测试AH=gate；pitch=0且gate>0的7条也须正常定音。
        # TODO(needs-research): sequence旧叙述称pitch0休止；以冻结原码BD2优先。
        if voice.gate == 0:
            voice.last_note = 255
            if voice.key_on:
                self.key(voice, False)
        else:
            adjusted = pitch + s8(voice.instrument[11])
            block = trunc(adjusted, 12)
            semitone = adjusted - block * 12
            if adjusted < 0:
                block = 0
                if semitone:
                    semitone += 12
                adjusted = semitone
            elif block > 7:
                block, adjusted = 7, semitone + 84
            same_tie = voice.legato and adjusted == voice.last_note
            if not voice.legato and voice.key_on:
                self.key(voice, False)
            if not same_tie:
                voice.last_note = adjusted
                value = self.tables["note_FNUM12"][semitone] | (block << 10)
                self.frequency(voice, value)
                voice.base_frequency = value
                if not voice.legato:
                    self.key(voice, True)
                voice.gliding = False
            if voice.glide_pending:
                voice.gliding = True
        voice.remaining, voice.gate_remaining = voice.length, voice.gate
        voice.legato = voice.gate > voice.length
        voice.glide_pending = False

    def next_note(self, voice: Voice) -> None:
        for _ in range(10000):
            cursor = voice.cursor
            if not 1122 <= cursor < len(self.source):
                raise ValueError("序列指针越界")
            opcode = self.source[cursor]
            voice.cursor += 1
            if opcode < 0xC0:
                if opcode < 0x60:
                    voice.length, voice.gate = self.source[
                        voice.cursor : voice.cursor + 2
                    ]
                    voice.cursor += 2
                    pitch = opcode
                else:
                    pitch = opcode - 0x60
                self.note(voice, pitch)
                voice.first = False
                return
            if opcode < 0xD0 or opcode in (0xFA, 0xFB, 0xFC):
                continue
            if opcode <= 0xDF:
                if opcode == 0xD0:
                    if not voice.loop_start:
                        voice.loop_start = voice.cursor
                elif voice.loop_start:
                    if not voice.repeats:
                        voice.repeats, voice.loop_end = (opcode & 15) + 1, voice.cursor
                    voice.repeats -= 1
                    if voice.repeats:
                        voice.cursor = voice.loop_start
                    else:
                        voice.loop_start = 0
                continue
            if opcode <= 0xED or opcode == 0xF3:
                voice.cursor += 1
            elif opcode in (0xEE, 0xEF):
                value = self.source[voice.cursor] & 1
                mask = 0x80 if opcode == 0xEE else 0x40
                self.bd = (self.bd & ~mask) | (mask if value else 0)
                self.write(0xBD, self.bd)
                voice.cursor += 1
            elif opcode == 0xF0:
                voice.volume = self.source[voice.cursor] & 127
                voice.cursor += 1
                self.volume(voice)
            elif opcode in (0xF1, 0xF2):
                value = self.source[voice.cursor]
                voice.cursor += 1
                new = tempo_increment(opcode - 0xF0, value, self.tempo)
                effective = (
                    value if opcode == 0xF2 else (0x1312D // ((256 - value) * 18)) & 255
                )
                if effective:
                    self.tempo, self.sequence_phase = new, 0
            elif opcode == 0xF4:
                offset = (
                    cursor
                    + int.from_bytes(
                        self.source[voice.cursor : voice.cursor + 2], "little"
                    )
                ) & 65535
                voice.cursor += 2
                self.instrument(voice, offset)
            elif opcode in (0xF5, 0xF6):
                voice.cursor += 2
            elif opcode == 0xF7:
                amplitude, speed = self.source[voice.cursor : voice.cursor + 2]
                voice.cursor += 2
                voice.glide_negative = s8(amplitude) < 0
                magnitude = abs(s8(amplitude))
                voice.extent = self.tables["sequence_F7_range13"][
                    magnitude if magnitude <= 12 else 0
                ]
                voice.wave_state = WaveState(step=32768 // (speed + 1))
                voice.glide_pending = True
                self.frequency(voice, voice.base_frequency)
                self.volume(voice)
            elif opcode in (0xF8, 0xF9):
                voice.articulation = opcode == 0xF8
                voice.modulation = voice.articulation and bool(voice.instrument[21])
                if voice.modulation:
                    voice.phase_state = 3
                elif voice.sounding:
                    self.frequency(voice, voice.base_frequency)
                    self.volume(voice)
            elif opcode == 0xFD:
                if voice.repeats == 1:
                    voice.repeats, voice.loop_start, voice.cursor = 0, 0, voice.loop_end
            elif opcode == 0xFE:
                voice.restart, voice.restart_frame = voice.cursor, self.frame
                self.markers.append(
                    {
                        "slot": voice.channel,
                        "kind": "restart",
                        "frame": self.frame,
                        "source_offset": cursor,
                    }
                )
            elif opcode == 0xFF:
                self.key(voice, False)
                voice.end_frame = self.frame
                self.markers.append(
                    {
                        "slot": voice.channel,
                        "kind": "conditional_end",
                        "frame": self.frame,
                        "restart_frame": voice.restart_frame,
                        "restart_offset": voice.restart,
                        "condition": "external_loop_enabled_and_not_first",
                        "eligible": not voice.first,
                    }
                )
                voice.cursor = 0
                voice.first = False
                return
        raise ValueError("序列无音符循环超出资源预算")

    def sequence_tick(self) -> None:
        for voice in self.voices:
            if not voice.cursor:
                continue
            voice.remaining = (voice.remaining - 1) & 255
            if voice.remaining == 0:
                self.next_note(voice)
            elif voice.gate_remaining:
                voice.gate_remaining -= 1
                if voice.gate_remaining == 0:
                    self.key(voice, False)

    def modulation_tick(self) -> None:
        for voice in self.voices:
            state = voice.wave_state
            if voice.gliding:
                value = wave(state, 4)
                if voice.glide_negative:
                    value = -value
                frequency = pitch_modulate(voice.base_frequency, value, voice.extent)
                self.frequency(voice, frequency)
                if state.phase == 32767:
                    voice.base_frequency, voice.gliding = frequency, False
                continue
            instrument = voice.instrument
            if not voice.modulation:
                state.counter = (state.counter + 1) & 65535
                continue
            state.step = int.from_bytes(instrument[12:14], "little")
            voice.extent = self.tables["pitch_range16"][instrument[16] & 15]
            if not voice.sounding or not state.step:
                voice.phase_state = 3
            elif voice.phase_state:
                if voice.phase_state == 3:
                    voice.phase_state = 1
                    delay = instrument[20]
                    if delay >= 2:
                        # 冻结115F先DEC再乘4，不能照旧文字省略DEC。
                        state.counter = 4 * (delay - 1)
                    else:
                        state.phase, state.direction = 0, 1
                        state.counter = (
                            self.global_counter
                            if delay == 0 and instrument[14] != 4
                            else 0
                        )
                        voice.phase_state = 2
                elif voice.phase_state == 1:
                    state.counter = (state.counter - 1) & 65535
                    if state.counter:
                        continue
                    state.phase, state.direction, voice.phase_state = 0, 1, 2
                if voice.phase_state == 2:
                    value = wave(
                        state, instrument[14] if instrument[14] <= 4 else 0, self.noise
                    )
                    amount = s16(trunc(value * s8(instrument[15]), 127))
                    self.frequency(
                        voice,
                        pitch_modulate(voice.base_frequency, amount, voice.extent),
                    )
                    # 当前全41乐器的18/19权重均0；不虚构标准MIDI包络。
                    if instrument[18] & 15 or instrument[19] & 15:
                        raise ValueError("本源合同外的非零音量调制权重")
            state.counter = (state.counter + 1) & 65535
        self.global_counter = (self.global_counter + 1) & 65535

    def run(self) -> dict:
        while any(voice.cursor for voice in self.voices):
            self.irq += 1
            if self.irq > self.pit_hz * 900 // 4096:
                raise ValueError("单曲超过15分钟资源预算")
            self.frame = self.irq * 4096 * 48000 // self.pit_hz
            self.sequence_phase += self.tempo
            self.mod_phase += 54
            if self.sequence_phase >= 65536:
                self.sequence_phase &= 65535
                self.sequence_tick()
            if self.mod_phase >= 256:
                self.mod_phase &= 255
                self.modulation_tick()
        return {
            "events": self.events,
            "markers": self.markers,
            "end_frame": self.frame,
            "frames": self.frame + 96000,
            "irq_count": self.irq,
        }
