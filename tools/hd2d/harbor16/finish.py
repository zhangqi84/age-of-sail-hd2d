"""在 Blender 中生成无缝材质，按面法向铺 UV，按栋合并并打包。"""

import bpy as b
import numpy as np
import json
import os
from pathlib import Path
from mathutils import Vector

repo = Path(__file__).resolve().parents[3]
_out = Path(os.environ.get("BAKE16_DIR", "build/bake16"))
root = _out if _out.is_absolute() else repo / _out
os.chdir(root)
b.ops.wm.read_factory_settings(use_empty=True)
scene = b.context.scene
pal = json.load(open("source/palette.json"))
N = 256
Y, X = np.mgrid[0:N, 0:N] / N
rng = np.random.default_rng(517)


def noise(x, y):
    return np.repeat(np.repeat(rng.normal(size=(y, x)), N // y, 0), N // x, 1)


def frac(x):
    return x % 1


def field(m):
    f = (
        noise(256, 256) * 0.035
        + noise(64, 64) * 0.021
        + noise(16, 16) * 0.025
        + noise(8, 8) * 0.023
        + noise(4, 4) * 0.018
    )
    if m in ["brick", "red", "ashlar", "sand", "rock"]:
        brick = m in ["brick", "red"]
        n = 16 if brick else 8
        y = Y * n
        x = X * (6 if brick else 4) + np.floor(y) * 0.5
        f += rng.normal(size=(n, 8))[np.int32(y), np.int32(x) % 8] * 0.09
        f += np.where(
            (frac(y) < 0.083) | (frac(x) < 0.035), 0.39 if brick else -0.21, 0
        ) + np.where((frac(y) > 0.91) | (frac(x) > 0.963), -0.12, 0)
    elif m in ["tile", "rouge", "terra", "slate", "lead", "copper"]:
        clay = m in ["tile", "rouge", "terra"]
        n = 12 if clay else 9
        y = Y * n
        x = X * (16 if clay else 12) + (0 if clay else np.floor(y) * 0.5)
        f += rng.normal(size=(n, 16))[np.int32(y), np.int32(x) % 16] * 0.079
        f += np.where(frac(y) < 0.10, -0.32, np.where(frac(y) < 0.20, 0.17, 0))
        f += (
            0.178 * np.cos(x * 2 * np.pi) + 0.07 * np.sin(x * 4 * np.pi)
            if clay
            else np.where(frac(x) < 0.067, -0.22, 0)
        )
    elif m in ["oak", "timber", "cedar", "boards", "bamboo", "straw"]:
        n = 16 if m != "straw" else 32
        x = X * n + 0.07 * np.sin(4 * np.pi * Y) * np.cos(4 * np.pi * X)
        f += noise(128, 4) * 0.074 + noise(64, 1) * 0.055 + np.sin(x * 17) * 0.042
        f += np.where(frac(x) < 0.068, -0.29, 0)
        if m == "straw":
            f -= 0.24 * np.exp(-frac(Y * 6) * 7)
    elif m in ["light", "pane", "flag", "iron", "gold"]:
        f *= 0.34
    else:
        f += noise(32, 32) * 0.018 + noise(2, 2) * 0.02
    c = np.array(list(bytes.fromhex(pal[m]))) / 255
    rgb = np.clip(c[None, None, :] * (1 + f[:, :, None]), 0, 1)
    return rgb


fields = {k: field(k) for k in pal}


def atlas(k, materials):
    # 每种材质占一块，边缘留采样带。长墙和大屋面在块内重复铺设。
    pixels = np.empty((1024, 1024, 4), np.float32)
    pixels[:] = [0.54, 0.46, 0.37, 1]
    for j, m in enumerate(materials):
        u, v = (j % 4) * 256, (j // 4) * 256
        pixels[v : v + 256, u : u + 256, :3] = np.tile(fields[m][::2, ::2], (2, 2, 1))
    im = b.data.images.new(k, 1024, 1024, alpha=False)
    im.pixels.foreach_set(pixels.ravel())
    im.update()
    im.filepath_raw = str(root / "work" / ("map_" + k + ".png"))
    im.file_format = "PNG"
    im.save()
    im.pack()
    mat = b.data.materials.new("port_" + k)
    mat.use_nodes = True
    node = mat.node_tree.nodes.new("ShaderNodeTexImage")
    node.image = im
    node.location = (-460, 250)
    bs = mat.node_tree.nodes.get("Principled BSDF")
    mat.node_tree.links.new(node.outputs[0], bs.inputs[0])
    bs.inputs["Roughness"].default_value = 0.84
    return mat


stats = {}
for i, k in enumerate(json.load(open("source/catalog.json"))):
    b.ops.object.select_all(action="DESELECT")
    b.ops.import_scene.gltf(filepath=str(root / "work" / (k + ".glb")))
    objs = [o for o in b.context.selected_objects if o.type == "MESH"]
    for o in objs:
        if o.data.users > 1:
            o.data = o.data.copy()
        m = o.active_material.name.split(".")[0]

    b.context.view_layer.objects.active = objs[0]
    b.ops.object.join()
    obj = b.context.object
    obj.name = k
    b.ops.object.transform_apply(location=True, rotation=True, scale=True)
    mesh = obj.data
    materials = [m.name.split(".")[0] for m in mesh.materials]
    assert len(materials) <= 16, (k, materials)
    mat = atlas(k, materials)
    uv = mesh.uv_layers.new(name="UVMap")
    pos = [v.co for v in mesh.vertices]
    for p in mesh.polygons:
        n = p.normal
        if abs(n.z) > 0.998:
            u, v = Vector((1, 0, 0)), Vector((0, 1, 0))
        else:
            u = Vector((0, 0, 1)).cross(n).normalized()
            v = n.cross(u)
        j = p.material_index
        pts = np.array(
            [
                (
                    pos[mesh.loops[li].vertex_index].dot(u),
                    pos[mesh.loops[li].vertex_index].dot(v),
                )
                for li in p.loop_indices
            ]
        )
        # 共面的三角形以投影矩形为基准，前后两个三角形的贴图连续。
        low = pts.min(axis=0)
        high = pts.max(axis=0)
        center = (low + high) * 0.5
        offset = np.clip(
            (center / 3.4 + 0.5) % 1 - 0.5,
            -np.maximum(0, 0.92 - (high - low) / 6.8),
            np.maximum(0, 0.92 - (high - low) / 6.8),
        )
        uvcoords = (
            (pts - center) / np.maximum(3.4, (high - low) / 1.84) + offset + 1
        ) / 8 + np.array([j % 4, j // 4]) / 4
        for li, coords in zip(p.loop_indices, uvcoords):
            uv.data[li].uv = coords
    mesh.materials.clear()
    mesh.materials.append(mat)
    for p in mesh.polygons:
        p.material_index = 0
    stats[k] = [
        sum(len(p.vertices) - 2 for p in mesh.polygons),
        len(mesh.materials),
        [round(a, 2) for a in obj.dimensions],
    ]
    b.ops.export_scene.gltf(
        filepath=str(root / "models" / (k + ".glb")),
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_image_format="JPEG",
        export_jpeg_quality=86,
    )
    obj.location = ((i % 6) * 28, -(i // 6) * 26, 0)
    for ma in list(b.data.materials):
        if ma.users == 0 and not ma.name.startswith("port_"):
            b.data.materials.remove(ma)
    print("MODEL", k, stats[k], flush=True)
json.dump(stats, open("source/stats.json", "w"))
b.ops.wm.save_as_mainfile(filepath=str(root / "ports.blend"), compress=True)
