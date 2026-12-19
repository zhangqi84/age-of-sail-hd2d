"""按街区铺设石材，离线烘焙石缝、潮痕和墙根阴影。河面留给水面着色器。"""

import numpy as np
from PIL import Image
from mesh import ART
from plan import trees, gardens, plots, stalls, fountains

# 既有街坊和街道的米制边界。区分广场地坪、大道石带与泥土小径。
routes = [
    (49, 14, 49, 36, 3.43),
    (58.5, 27, 58.5, 39, 1.32),
    (49, 36, 49, 52, 2.91),
    (49, 52, 49, 68, 2.47),
    (3, 50.2, 49, 50.2, 1.84),
    (46, 38.42, 23, 38.42, 1.55),
    (23, 26, 23, 39, 1.71),
    (23, 39, 25.7, 50, 1.42),
    (25.7, 50, 25.7, 62.3, 1.65),
    (8, 62.9, 48, 62.9, 1.63),
    (48, 58, 72, 58, 1.68),
    (70, 51, 70, 67, 1.63),
    (48, 53, 83, 53, 1.48),
    (83, 52, 83, 33, 1.48),
    (69, 32.7, 95, 32.7, 1.4),
    (72.5, 12, 72.5, 32, 1.32),
    (19.8, 12, 19.8, 38, 1.3),
    (4, 27, 92, 27, 1.29),
    (2, 13, 95, 13, 1.36),
    (7, 50, 7, 64, 1.52),
    (21, 62, 19, 72, 1.12),
    (79.8, 67.5, 91, 69, 1.5),
]


def ramp(x):
    return np.clip(x, 0.0, 1.0)


def mix(a, b, w):
    return a + (b - a) * w[:, :, None]


def rect(x, z, a, b, w, d):
    dx = np.abs(x - a - w * 0.5) - w * 0.5
    dy = np.abs(z - b - d * 0.5) - d * 0.5
    return np.maximum(dx, dy)


def hash2(a, b):
    q = (np.int32(a) * 73856093) ^ (np.int32(b) * 19349663)
    q = (q ^ (q >> 13)) * 1274126177
    return ((q ^ (q >> 16)) % 1024).astype("f") / 1024 - 0.5


def bake(y0, noise):
    z, x = np.mgrid[y0 : y0 + 128, 0:3072].astype("f") / 32
    micro, medium, blot, grain = noise
    u = x + grain * 0.009 + medium * 0.023
    v = z + micro * 0.009 + medium * 0.021

    def flags(x, z, sx, sy, col, var, groove):
        y = z / sy
        j = np.floor(y)
        a = x / sx + (j % 2) * 0.5 + hash2(j, 3) * 0.34
        fx = a % 1
        fy = y % 1
        gap = np.minimum(np.minimum(fx, 1 - fx) * sx, np.minimum(fy, 1 - fy) * sy)
        gap = np.minimum(
            gap,
            (np.abs(fx - 0.5) * -sx + sx * 0.5 + np.abs(fy - 0.5) * -sy + sy * 0.5)
            * 0.66
            - 0.012,
        )
        val = 1 + var * hash2(np.floor(a), j) + 0.065 * micro + 0.058 * medium
        val += np.where(gap < groove, -0.31, np.where(gap < groove + 0.022, 0.087, 0))
        return val[:, :, None] * np.array(col, "f")

    grass = (
        np.array([119, 125, 65], "f")
        * (1 + micro * 0.18 + medium * 0.27 + grain * 0.26 + blot * 0.31)[:, :, None]
    )
    dirt = (
        np.array([175, 139, 96], "f")
        * (1 + micro * 0.091 + medium * 0.11 + grain * 0.12 + blot * 0.19)[:, :, None]
    )
    wear = medium * 0.52 + grain * 0.26 + blot * 0.34
    dist = np.full(x.shape, 10, "f")
    for a, b, c, d, r in routes:
        if z.min() > max(b, d) + 5 or z.max() < min(b, d) - 5:
            continue
        t = ramp(
            ((x - a) * (c - a) + (z - b) * (d - b)) / ((c - a) ** 2 + (d - b) ** 2)
        )
        dist = np.minimum(dist, np.hypot(x - a - t * (c - a), z - b - t * (d - b)) - r)
    yard = np.full_like(x, 10)
    for a, b, w, d in plots:
        if z.min() > b + d + 5 or z.max() < b - 5:
            continue
        yard = np.minimum(yard, rect(x, z, a, b, w, d))
    court = np.minimum.reduce(
        [
            rect(x, z, 0, 0, 96, 17),
            rect(x, z, 27, 16, 44, 10),
            rect(x, z, 22, 36.7, 35, 3.53),
            rect(x, z, 5, 48, 48, 4),
            rect(x, z, 58.5, 50.6, 22.5, 4.3),
            rect(x, z, 7, 60.3, 44, 4.6),
            rect(x, z, 25, 64, 45, 10),
            rect(x, z, 66, 63, 30, 9),
        ]
    )
    path = np.minimum(dist, court)
    grassmask = ramp((np.minimum(path, yard - 0.85) + wear - 0.65) * 1.32)
    rgb = mix(dirt, grass, grassmask)
    cobble = flags(
        u + np.sin(v * 1.7) * 0.04,
        v + 0.028 * np.sin(u * 3.6),
        0.32,
        0.217,
        [155, 137, 115],
        0.29,
        0.016,
    )
    slab = flags(u, v, 0.71, 0.43, [176, 160, 135], 0.21, 0.015)
    quay = flags(u + 0.5, v, 0.94, 0.5, [150, 144, 124], 0.26, 0.018)
    hard = ramp((0.4 - path - 0.45 * wear) * 2.5)
    rgb = mix(rgb, cobble, np.maximum(hard, 0.9 * ramp((1.4 - yard + wear) * 1.85)))
    rgb = mix(rgb, slab, ramp((0.015 - court) * 19))
    rgb = mix(rgb, quay, ramp((v - 65.1) * 6) * ramp((u - 24.2) * 6))
    # 狭长侧沟、门槛铺石，广场按同一轴线收口。
    dx = np.abs(u - 49)
    center = flags(v, u, 0.57, 0.32, [155, 130, 99], 0.24, 0.012)
    rgb = mix(rgb, center, ramp((2.28 - dx) * 34) * (v < 66))
    for edge in [2.26, 2.68]:
        rgb = mix(rgb, slab * 0.67, (np.abs(dx - edge) < 0.085) * (v < 65.3))
    rgb = mix(
        rgb,
        quay * 0.88,
        (np.abs(v - 16.71) < 0.14)
        | (np.abs(v - 9.41) < 0.13)
        | (np.abs(v - 64.2) < 0.11),
    )
    rgb = mix(rgb, slab * 0.87, (np.abs(dist + 0.12) < 0.118) * (court > 0.12))
    # 门前罗盘采用砖与砂岩拼砌。外圈放射石块，磨损色与广场相通。
    radius = np.hypot(u - 49, v - 13.02)
    theta = np.arctan2(v - 13.02, u - 49)
    for radius0 in (2.55, 2.94):
        rgb = mix(rgb, quay * 0.71, (np.abs(radius - radius0) < 0.095))
    rgb = mix(rgb, slab * 0.89, (radius < 2.45))
    petal = theta * 4
    point = 2.28 / (np.abs(np.cos(petal)) + 0.035 + 3.53 * np.abs(np.sin(petal)))
    rgb = mix(
        rgb,
        slab
        * np.where(
            (np.sin(8 * theta) > 0)[:, :, None], [0.59, 0.36, 0.25], [0.88, 0.62, 0.4]
        ),
        radius < point,
    )
    rgb = mix(rgb, quay * 0.8, radius < 0.42)
    rgb = mix(rgb, slab * 1.12, radius < 0.25)
    # 磨光车辙与潮湿墙根。
    value = 0.975 + 0.115 * blot + 0.075 * medium + 0.08 * grain
    value += 0.077 * np.exp(-(((dx - 0.93) / 0.21) ** 2)) * (v > 16)
    value *= 1 - 0.26 * np.exp(-np.maximum(yard, 0) * 2.6)
    value *= 1 - 0.3 * np.exp(-np.maximum(v - 8, 0) * 1.76)
    for a, b, w, d in (
        gardens
        + [(a, b, 1, 1) for a, b, _ in trees]
        + [(a - w / 2, b, w, 1) for a, b, w, m in stalls]
    ):
        if b > z.max() + 3 or b + d < z.min() - 3:
            continue
        value *= 1 - 0.35 * np.exp(-np.maximum(rect(x, z, a, b, w, d), 0) * 2.84)
    for a, b, _ in fountains:
        value *= 1 - 0.44 * np.exp(-np.maximum(np.hypot(x - a, z - b) - 1.56, 0) * 2.82)
    alpha = np.where((z > 70.95) & (x < 12.6), 0, 255)
    return np.dstack([np.clip(rgb * value[:, :, None], 0, 255), alpha]).astype("uint8")


def generate():
    rng = np.random.default_rng(22)
    layers = []
    for scale in (2, 8, 96, 1):
        noise = rng.normal(0, 0.52, (2304 // scale, 3072 // scale)).astype("f")
        layers.append(
            np.asarray(
                Image.fromarray(noise).resize((3072, 2304), Image.Resampling.BICUBIC)
            )
        )
    arr = np.concatenate(
        [bake(y, [n[y : y + 128] for n in layers]) for y in range(0, 2304, 128)]
    )
    # 压到当地色阶，避免单个像素在远处闪动。
    img = Image.fromarray(arr).quantize(colors=192, method=2)
    img.save(ART / "lisbon/ground.png")


if __name__ == "__main__":
    generate()
