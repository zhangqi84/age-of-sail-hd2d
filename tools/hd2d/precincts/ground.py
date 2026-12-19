"""按地块和街道烘焙铺石、土路、草坡与湿岸。水面透明，留给引擎。"""

import json
import numpy as np
from PIL import Image
from districts import roads, courts, lots, props
from layout import ROOT, data, footprint
from paving import ramp, hash2, mix, rect


def generate(n, path):
    m = data(n)
    tiles = json.loads(
        (ROOT / f"content/hd2d/tileset_{m['tileset_id']}.json").read_text()
    )["tiles"]
    wet = np.array(
        [t["category"] in ("water", "coast", "sail", "hull") for t in tiles]
    )[np.array(m["tiles"]).reshape(96, 96)]
    # 原图的内池已用庭园模型替换。只有通往外海的水面留给水面层。
    if n == 1:
        wet[33:47, 32:46] = False
    if n == 98:
        wet[50:52, 56:59] = False
    coast = np.asarray(
        Image.fromarray(wet.astype("f"))
        .resize((24, 24), Image.Resampling.BILINEAR)
        .resize((2304, 2304), Image.Resampling.BICUBIC)
    )
    shoreline = np.asarray(
        Image.fromarray((~wet).astype("f")).resize(
            (2304, 2304), Image.Resampling.BILINEAR
        )
    )
    r = np.random.default_rng(n)
    layers = []
    for k in (1, 5, 21, 104):
        a = r.normal(0, 0.46, (2304 // k, 2304 // k)).astype("f")
        layers.append(
            np.asarray(
                Image.fromarray(a).resize((2304, 2304), Image.Resampling.BICUBIC)
            )
        )

    def piece(i):
        z, x = np.mgrid[i : i + 96, 0:2304].astype("f") / 24
        noise, grain, mid, big = [a[i : i + 96] for a in layers]
        soil = {
            97: [174, 137, 94],
            1: [181, 147, 101],
            94: [171, 149, 119],
            98: [162, 132, 97],
            86: [188, 137, 85],
        }[n]
        verdant = {
            97: [114, 121, 64],
            1: [132, 133, 69],
            94: [110, 125, 69],
            98: [112, 124, 70],
            86: [91, 126, 56],
        }[n]
        stone = {
            97: [134, 130, 119],
            1: [185, 158, 124],
            94: [150, 151, 138],
            98: [153, 145, 127],
            86: [173, 133, 90],
        }[n]
        shade = 0.98 + 0.11 * noise + 0.09 * grain + 0.081 * mid + 0.077 * big

        def distance(plots):
            result = np.full_like(x, 20)
            for a, b, w, d in plots:
                if b + d + 9 < i / 24 or b > i / 24 + 13:
                    continue
                result = np.minimum(result, rect(x, z, a, b, w, d))
            return result

        yard = distance([p[:4] for p in lots[n]])
        court = distance(courts[n])
        objects = distance([footprint(*p) for p in props[n]])
        route = np.full_like(x, 20)
        for a, b, c, d, width in roads[n]:
            if max(b, d) + 11 < i / 24 or min(b, d) > i / 24 + 15:
                continue
            t = ramp(
                ((x - a) * (c - a) + (z - b) * (d - b)) / ((c - a) ** 2 + (d - b) ** 2)
            )
            route = np.minimum(
                route, np.hypot(x - a - t * (c - a), z - b - t * (d - b)) - width
            )
        route = np.maximum(route, 0.23 - yard)
        u = x + grain * 0.021 + noise * 0.01
        v = z + grain * 0.016 + noise * 0.009

        def pavers(a, b):
            q = v / b
            lin = np.floor(q)
            h = u / a + (lin % 2) * 0.5 + hash2(lin, 8) * 0.22
            gap = np.minimum((0.5 - abs(h % 1 - 0.5)) * a, (0.5 - abs(q % 1 - 0.5)) * b)
            return (
                1
                + hash2(np.floor(h), lin) * 0.267
                + np.where(gap < 0.018, -0.28, np.where(gap < 0.048, 0.084, 0))
            )

        seam = grain * 0.24 + mid * 0.41 + big * 0.28
        distance_to_path = np.minimum(route, court)
        meadow = ramp((np.minimum(distance_to_path, yard - 1) + seam - 0.27) * 0.98)
        green = (
            np.array(verdant, "f")
            * (1 + grain * 0.26 + mid * 0.11 + big * 0.19)[:, :, None]
        )
        dirt = np.array(soil, "f") * (1 + 0.088 * grain + 0.072 * mid)[:, :, None]
        rgb = mix(dirt, green, meadow)
        small = pavers(0.39, 0.255) if n == 1 else pavers(0.77, 0.38)
        large = pavers(0.92, 0.49)
        flags = small + (large - small) * ramp(-court * 8)
        if n == 98:
            flags = np.where(abs(route) < 0.35, small, large)
        tone = np.array(stone, "f") * flags[:, :, None]
        strength = ramp((0.22 - distance_to_path - 0.29 * seam) * 3.34)
        if n == 86:
            strength *= 0.11 + 0.52 * ramp(-court * 4)
        elif n == 97:
            # 夯土街面留浅车辙，门坪与排水边带用砖石。
            strength *= (
                0.09 + 0.9 * ramp(-court * 4) + 0.28 * (abs(route) < 0.26) * ramp(court)
            )
            # 院前石坪整铺，砖边收在土路两侧，交汇处让开。
            strength = np.minimum(strength, 1)
            curb = (abs(abs(u - 52) - 2.45) < 0.17) & (v > 23) & (v < 37)
            curb |= (
                (abs(abs(v - 39.5) - 1.94) < 0.14)
                & (u > 17)
                & (u < 80)
                & (route > -0.38)
            )
            strength = np.maximum(strength, curb * 0.83)
            tracks = (abs(abs(v - 39.5) - 0.81) < 0.096) & (x > 15) & (x < 83)
            tracks |= (abs(abs(u - 52) - 0.81) < 0.096) & (z > 21) & (z < 39)
            shade *= 1 - 0.16 * tracks * ramp(court)
        elif n == 98:
            strength *= 0.21 + 0.77 * ramp(-court * 4) + 0.55 * (abs(route) < 0.3)
        rgb = mix(
            rgb, tone, np.maximum(strength, ramp((0.74 - yard) * 2)) * ramp(yard * 12)
        )
        rgb = mix(
            rgb,
            tone * 0.75,
            (abs(route + 0.1) < 0.095)
            * (court > 0.2)
            * (0.36 if n == 86 else 0.12 if n == 97 else 1),
        )
        # 王城花砖及双侧排水带
        if n == 1:
            edge = np.abs(u - 49)
            band = (edge < 3.07) & (v < 45)
            motif = np.abs(u % 1 - 0.5) + np.abs(v % 1 - 0.5) < 0.28
            rgb = mix(
                rgb,
                tone
                * np.where(motif[:, :, None], [0.45, 0.69, 0.71], [1.14, 1.12, 1.06]),
                band,
            )
            rgb = mix(rgb, tone * 0.59, (np.abs(edge - 2.72) < 0.13) & band)
        if n == 94:
            rgb = mix(
                rgb, tone * 0.66, (abs(abs(x - 37) - 2.12) < 0.12) & (v > 39) & (v < 82)
            )
        shade *= 1 - 0.34 * np.exp(-np.maximum(yard, 0) * 2.64)
        shade *= 1 - 0.39 * np.exp(-np.maximum(objects, 0) * 2.47)
        if n == 1:
            shade *= 1 - 0.35 * np.exp(-np.maximum(z - 10, 0) * 1.6) * (x < 71)
        if n in (94, 86, 97, 98):
            margin = ramp((coast[i : i + 96] - 0.017 + 0.016 * grain) * 6)
            shore = (
                np.array([189, 162, 115], "f")
                if n == 86
                else np.array([176, 164, 133], "f")
            ) * (1 + noise * 0.16 + grain * 0.14)[:, :, None]
            rgb = mix(rgb, shore, margin)
        alpha = (
            255
            * ramp((shoreline[i : i + 96] - 0.69 + grain * 0.034) * 4)
            * ramp(np.minimum(x, 96 - x) / 1.45)
        )
        return np.dstack((np.clip(rgb * shade[:, :, None], 0, 255), alpha)).astype(
            "uint8"
        )

    Image.fromarray(np.vstack([piece(i) for i in range(0, 2304, 96)])).save(path)
