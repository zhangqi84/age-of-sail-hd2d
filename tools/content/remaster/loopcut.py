"""循环版切割与 Ogg Vorbis 编码（自动查找 ffmpeg 或 oggenc，写入 LOOPSTART/LOOPLENGTH）。"""

import json
import os
import shutil
import subprocess
import sys
from pathlib import Path

SR = 48000
PPQ = 480
XFADE = int(0.05 * SR)
CHECK = 2 * SR


def encode_vorbis(
    wav_path: Path, ogg_path: Path, loop_start: int | None, loop_length: int | None
) -> None:
    """用 ffmpeg（优先）或 oggenc 将 48kHz 立体声 WAV 编为 Ogg Vorbis VBR q5。"""
    ogg_path.parent.mkdir(parents=True, exist_ok=True)
    ffmpeg = os.environ.get("FFMPEG_BIN") or shutil.which("ffmpeg")
    if ffmpeg:
        cmd = [
            ffmpeg,
            "-v",
            "error",
            "-y",
            "-i",
            str(wav_path),
            "-c:a",
            "libvorbis",
            "-q:a",
            "5",
        ]
        if loop_start is not None and loop_length is not None:
            cmd.extend(
                [
                    "-metadata",
                    f"LOOPSTART={loop_start}",
                    "-metadata",
                    f"LOOPLENGTH={loop_length}",
                ]
            )
        cmd.append(str(ogg_path))
        subprocess.run(cmd, check=True)
        return
    oggenc = shutil.which("oggenc")
    if oggenc:
        cmd = [oggenc, "-Q", "-q", "5", "-o", str(ogg_path)]
        if loop_start is not None and loop_length is not None:
            cmd.extend(
                [
                    "-c",
                    f"LOOPSTART={loop_start}",
                    "-c",
                    f"LOOPLENGTH={loop_length}",
                ]
            )
        cmd.append(str(wav_path))
        subprocess.run(cmd, check=True)
        return
    raise RuntimeError("未找到 ffmpeg 或 oggenc，无法编码 Ogg Vorbis 音乐")


def envelope_diff(a, b) -> float:
    import numpy as np

    a, b = a.mean(axis=1), b.mean(axis=1)
    n = 2400
    edges = [50, 100, 200, 400, 800, 1600, 3200, 6400, 12800]
    freqs = np.fft.rfftfreq(n, 1 / SR)

    def bands(seg):
        frames = np.array(
            [seg[i : i + n] * np.hanning(n) for i in range(0, len(seg) - n, n)]
        )
        spectrum = np.abs(np.fft.rfft(frames, axis=1)) ** 2
        return 10 * np.log10(
            np.stack(
                [
                    spectrum[:, (freqs >= lo) & (freqs < hi)].sum(1)
                    for lo, hi in zip(edges, edges[1:])
                ],
                1,
            )
            + 1e-12
        )

    return float(np.abs(bands(a) - bands(b)).mean())


def cut_and_encode(arr: Path, wav: Path, out_base: Path) -> dict:
    import numpy as np
    import soundfile as sf

    plan = json.loads((arr / "plan.json").read_text(encoding="utf-8"))
    x, sr = sf.read(wav, always_2d=True, dtype="float32")
    if sr != SR:
        raise ValueError(f"采样率不符：{sr} != {SR}")
    report = {"track": plan["track"], "scene": plan["scene"]}
    loop_start = loop_length = None
    if plan.get("loop_points_ticks"):
        spt = 60 / plan["bpm"] / PPQ * SR
        ls = int(round(plan["loop_points_ticks"][0] * spt))
        le0 = int(round(plan["loop_points_ticks"][1] * spt))
        ref = x[ls : ls + CHECK].mean(axis=1)
        best, le = None, le0
        for lag in range(-512, 513):
            seg = x[le0 + lag : le0 + lag + CHECK].mean(axis=1)
            if len(seg) < len(ref):
                continue
            err = float(np.mean((seg - ref) ** 2))
            if best is None or err < best:
                best, le = err, le0 + lag
        env = envelope_diff(x[ls : ls + CHECK], x[le : le + CHECK])
        y = x[:le].copy()
        w = np.linspace(0, 1, XFADE)[:, None]
        y[ls : ls + XFADE] = x[le : le + XFADE] * (1 - w) + x[ls : ls + XFADE] * w
        seam = float(np.abs(y[-1] - y[ls]).max())
        report.update(
            {
                "loop_available": True,
                "loop_start_frame": ls,
                "loop_end_frame": le,
                "frames": le,
                "align_lag": le - le0,
                "envelope_diff_db": round(env, 2),
                "seam_step": round(seam, 4),
            }
        )
        loop_start, loop_length = ls, le - ls
    else:
        env = np.abs(x).max(axis=1)
        last = min(len(x), int(np.nonzero(env > 1e-3)[0][-1]) + SR)
        y = x[:last].copy()
        fade = min(len(y), SR // 2)
        y[-fade:] *= np.linspace(1, 0, fade)[:, None]
        report.update(
            {
                "loop_available": False,
                "loop_start_frame": None,
                "loop_end_frame": None,
                "frames": int(last),
            }
        )
    pcm = np.clip(np.round(y * 32767), -32768, 32767).astype("<i2")
    cut_wav = out_base.with_suffix(".cut.wav")
    cut_wav.parent.mkdir(parents=True, exist_ok=True)
    sf.write(cut_wav, pcm, SR, subtype="PCM_16")
    ogg_path = out_base.with_suffix(".ogg")
    encode_vorbis(cut_wav, ogg_path, loop_start, loop_length)
    cut_wav.unlink(missing_ok=True)
    report["seconds"] = round(report["frames"] / SR, 2)
    out_base.with_suffix(".json").write_text(
        json.dumps(report, ensure_ascii=False, indent=1) + "\n", encoding="utf-8"
    )
    return report


def main() -> int:
    if len(sys.argv) != 4:
        raise SystemExit(
            "用法：python -m tools.content.remaster.loopcut <arr_dir> <mixed.wav> <out_base>"
        )
    cut_and_encode(Path(sys.argv[1]), Path(sys.argv[2]), Path(sys.argv[3]))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
