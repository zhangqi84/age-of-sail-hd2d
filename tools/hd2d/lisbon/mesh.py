"""里斯本街景烘焙。米制，+Z 朝街。整件一个材质，石缝和瓦垄按米展开。"""

from math import pi, cos, sin, sqrt, hypot
import json
import struct
import io
import random
from pathlib import Path
import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[3]
ART = ROOT / "content/art/hd2d/city"
DEST = ART / "lisbon/model"
rng = random.Random(1522)
S = (-1, 1)
tau = pi * 2
colors = dict(
    stone="ab9575",
    darkstone="917e61",
    trim="d7bf97",
    wall="efd9af",
    tile="a83c21",
    clay="d56d42",
    ridge="e09053",
    shade="402d26",
    timber="69402a",
    oak="91522f",
    iron="363235",
    sea="266c79",
    glass="203339",
    banner="a62629",
    gold="eeb347",
    ivory="fff2ce",
    earth="776043",
    sand="b69a6e",
    grass="72853b",
    leaf="4e742f",
    lit="899834",
    dark="254e30",
    tree="2d593b",
    fruit="ff9320",
    bloom="d74449",
    blue="245885",
    water="347c7b",
    grey="778473",
    olive="768747",
    brick="a55835",
    red="85352b",
    green="406846",
)
mats = list(colors)


def atlas():
    rand = np.random.default_rng(21)
    n = 256
    out = Image.new("RGB", (8 * n, 4 * n))
    y, x = np.mgrid[:n, :n] / n
    for i, (m, c) in enumerate(colors.items()):
        a = rand.normal(0, 0.044, (n, n))
        for size in [4, 16, 32]:
            a += (
                rand.normal(0, 0.027, (size, size))
                .repeat(n // size, 0)
                .repeat(n // size, 1)
            )
        if m in ("darkstone", "stone", "brick"):
            j = 12 if m == "brick" else 8
            u = x * (j // 2) + (np.floor(y * j) % 2) * 0.5
            v = y * j
            a += rand.normal(0, 0.077, (j, j))[np.int32(v), np.int32(u)]
            dx = np.minimum(u % 1, 1 - u % 1) * 2
            dy = np.minimum(v % 1, 1 - v % 1)
            d = np.minimum(dx, dy) + rand.normal(0, 0.011, (n, n))
            a += np.where(d < 0.042, -0.28, np.where(d < 0.079, 0.12, 0))
        if m in ("tile", "clay"):
            u = x * 52
            v = y * 18
            a += (
                0.19 * np.cos(tau * u)
                + np.where(v % 1 < 0.11, -0.4, np.where(v % 1 < 0.23, 0.15, 0))
                + 0.095 * np.sin(tau * v)
            )
            a += rand.normal(0, 0.08, (18, 52))[np.int32(v), np.int32(u)]
        if m in ("oak", "timber"):
            u = x * 18 + 0.09 * np.cos(17 * y)
            a += 0.1 * np.cos(u * 16) + np.where(u % 1 < 0.1, -0.36, 0)
        if m in ("lit", "leaf", "dark", "tree", "grass", "olive", "green"):
            a += rand.normal(0, 0.13, (64, 64)).repeat(4, 0).repeat(4, 1)
        tile = np.clip(np.array(list(bytes.fromhex(c))) * (1 + a[:, :, None]), 0, 255)
        out.paste(Image.fromarray(tile.astype("uint8")), (n * (i % 8), n * (i // 8)))
    f = io.BytesIO()
    out.save(f, "JPEG", quality=91, subsampling=0)
    return f.getvalue()


TEX = atlas()
verts = []
indices = []


def face(mat, points, axis=None, uv=None):
    a, b, c = points[:3]
    x, y, z = (b[i] - a[i] for i in range(3))
    u, v, w = (c[i] - a[i] for i in range(3))
    nx, ny, nz = y * w - z * v, z * u - x * w, x * v - y * u
    mag = sqrt(nx * nx + ny * ny + nz * nz)
    if mag < 1e-8:
        return
    sign = -1 if axis and nx * axis[0] + ny * axis[1] + nz * axis[2] < 0 else 1
    nx, ny, nz = (i * sign / mag for i in (nx, ny, nz))
    if uv is None:
        uv = [
            (p[0] if abs(nx) < abs(nz) else p[2], -p[1])
            if abs(ny) < 0.92
            else (p[0], p[2])
            for p in points
        ]
    idx = mats.index(mat)
    u0 = min(i[0] for i in uv)
    v0 = min(i[1] for i in uv)
    du = max(3.2, max(i[0] for i in uv) - u0)
    dv = max(3.2, max(i[1] for i in uv) - v0)
    base = len(verts)
    for (xx, yy, zz), (uu, vv) in zip(points, uv):
        verts.append(
            (
                xx,
                yy,
                zz,
                nx,
                ny,
                nz,
                (idx % 8 + 0.01 + 0.98 * (uu - u0) / du) / 8,
                (idx // 8 + 0.01 + 0.98 * (vv - v0) / dv) / 4,
            )
        )
    for i in range(1, len(points) - 1):
        indices.extend(
            [base, base + i, base + i + 1]
            if sign > 0
            else [base, base + i + 1, base + i]
        )


def box(m, x, z, y, w, d, h, taper=0):
    def layer(y, t):
        return [
            (x + s * (w / 2 - t), y, z + k * (d / 2 - t))
            for s, k in [(-1, -1), (-1, 1), (1, 1), (1, -1)]
        ]

    lo = layer(y, 0)
    hi = layer(y + h, taper)
    face(m, hi)
    if y > 0.01:
        face(m, lo[::-1])
    for i in range(4):
        j = (i + 1) % 4
        face(m, [lo[i], lo[j], hi[j], hi[i]])


def rod(m, a, b, r, rt=None, n=7):
    if rt is None:
        rt = r
    x, y, z = [j - i for i, j in zip(a, b)]
    length = sqrt(x * x + y * y + z * z)
    if length < 0.001:
        return
    dx, dy, dz = x / length, y / length, z / length
    flat = hypot(dx, dz)
    u = (dz / flat, 0, -dx / flat) if flat > 0.0001 else (1, 0, 0)
    v = (dy * u[2], dz * u[0] - dx * u[2], -dy * u[0])

    def ring(p, r):
        return [
            tuple(
                p[j] + r * (u[j] * cos(tau * i / n) + v[j] * sin(tau * i / n))
                for j in range(3)
            )
            for i in range(n)
        ]

    lo, hi = ring(a, r), ring(b, rt)
    face(m, hi)
    face(m, lo[::-1])
    for i in range(n):
        face(m, [lo[i - 1], lo[i], hi[i], hi[i - 1]])


def ensure_dest(dest=None):
    target = DEST if dest is None else dest
    target.mkdir(parents=True, exist_ok=True)
    ignore = target / ".gdignore"
    if not ignore.exists():
        ignore.write_text("")
    return target


def export(name, write_file=True):
    a = np.asarray(verts, dtype="<f4")
    size = a[:, :3].max(0) - a[:, :3].min(0)
    parts = [a[:, :3], a[:, 3:6], a[:, 6:8], np.asarray(indices, dtype="<u4")]
    buf = bytearray()
    views = []
    access = []
    for i, v in enumerate(parts):
        views.append(dict(buffer=0, byteOffset=len(buf), byteLength=v.nbytes))
        buf.extend(v.tobytes())
        access.append(
            dict(
                bufferView=i,
                componentType=5125 if i == 3 else 5126,
                count=len(v),
                type=["VEC3", "VEC3", "VEC2", "SCALAR"][i],
            )
        )
        if i == 0:
            access[-1].update(min=v.min(0).tolist(), max=v.max(0).tolist())
    views.append(dict(buffer=0, byteOffset=len(buf), byteLength=len(TEX)))
    buf.extend(TEX)
    buf.extend(bytes(-len(buf) % 4))
    data = dict(
        asset={"version": "2.0"},
        scene=0,
        scenes=[dict(nodes=[0])],
        nodes=[dict(mesh=0, name=name)],
        meshes=[
            dict(
                primitives=[
                    dict(
                        attributes=dict(POSITION=0, NORMAL=1, TEXCOORD_0=2),
                        indices=3,
                        material=0,
                    )
                ]
            )
        ],
        materials=[
            dict(
                pbrMetallicRoughness=dict(
                    baseColorTexture=dict(index=0),
                    metallicFactor=0,
                    roughnessFactor=0.92,
                )
            )
        ],
        images=[dict(bufferView=4, mimeType="image/jpeg")],
        textures=[dict(source=0)],
        accessors=access,
        bufferViews=views,
        buffers=[dict(byteLength=len(buf))],
    )
    js = json.dumps(data, separators=(",", ":")).encode()
    js += b" " * (-len(js) % 4)
    if write_file:
        f = ensure_dest() / (name + ".glb")
        f.write_bytes(
            struct.pack(
                "<4sIII4s", b"glTF", 2, 28 + len(js) + len(buf), len(js), b"JSON"
            )
            + js
            + struct.pack("<I4s", len(buf), b"BIN\0")
            + buf
        )
        print(name, len(indices) // 3, "三角面", size)
    verts.clear()
    indices.clear()
    return [round(float(q), 3) for q in size]
