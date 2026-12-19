"""样板港的资产、布置和街道登记。运行前设置 NEWKOUKAI2_DATA。"""

import hashlib
import json
import sys
from districts import lots, names, templates
from layout import ROOT, doors, patch

sys.path.insert(0, str(ROOT / "tools/hd2d/lisbon"))
import mesh
import eastern
import andalusia
import streets
import machiya
import quanzhou
import ground
import guanzhong

ART = mesh.ART


def write(p, d):
    p.write_text(json.dumps(d, ensure_ascii=False, indent=2) + "\n")


def build():
    path = ROOT / "content/hd2d/city_frontages.json"
    manifest = ART / "manifest.json"
    patch_file = ROOT / "content/maps/city_patches.json"
    missing = [p for p in (path, manifest, patch_file) if not p.is_file()]
    if missing:
        joined = ", ".join(str(p.relative_to(ROOT)) for p in missing)
        raise FileNotFoundError(
            f"缺少配套内容基线文件（需先合入 RC-457 定稿包）：{joined}"
        )
    # 写任何模型与贴图前先校验全部样板底图存在，避免半途改脏工作树。
    door_maps = {n: doors(n) for n in names}
    front = json.loads(path.read_text())
    art = json.loads(manifest.read_text())
    mesh.DEST = ART / "precincts/model"

    def register(name, file, **kw):
        key = "hd2d:city:precincts:" + name
        art["assets"][key] = dict(
            id=key,
            file=file,
            sha256=hashlib.sha256((ART / file).read_bytes()).hexdigest(),
            region="precincts",
            source=dict(file="tools/hd2d/precincts/build.py"),
            **kw,
        )
        return key

    base = mesh.colors.copy()
    palettes = {
        97: guanzhong.palette,
        1: dict(
            wall="f3dcad", stone="ae835e", brick="a54832", tile="ae4024", ridge="cf7f45"
        ),
        94: dict(
            tile="413f40",
            clay="514e4f",
            ridge="353337",
            wall="e3dcce",
            trim="ccc3b1",
            brick="999795",
            stone="827e7a",
            darkstone="504e50",
            oak="77523b",
            timber="533729",
            shade="28201f",
            ivory="efdfb6",
            red="7c251c",
            banner="b31e16",
        ),
        98: dict(
            tile="392c24",
            shade="291e19",
            ridge="534439",
            wall="cbaa77",
            oak="885a37",
            timber="543727",
            stone="574a40",
            darkstone="4e4439",
        ),
        86: dict(
            clay="9f703b", tile="a4462a", timber="703a22", oak="aa713a", sand="d3ad66"
        ),
    }
    for n, (city, region) in names.items():
        mesh.rng.seed(1522 + n)
        mesh.colors.update(base)
        mesh.colors.update(palettes[n])
        mesh.TEX = mesh.atlas()
        ds = door_maps[n]
        entries = []

        def model(key, fit, **kw):
            code = city + "_" + key
            size = mesh.export(code)
            asset = register(
                "model:" + code,
                "precincts/model/" + code + ".glb",
                kind="model",
                view="3d",
                footprint_m=[size[0], size[2]],
                door_x=0,
                processing="米制建模，单表面材质与分面纹理。",
            )
            entries.append(
                dict(
                    model=asset,
                    fit=fit,
                    height=size[1],
                    ambient=0.76,
                    grade=[0.95, 1.06, 1.04],
                    **kw,
                )
            )

        done = set()
        for x, z, w, d, key in templates[n]:
            if key in done:
                continue
            done.add(key)
            cols = sorted(
                u for u, v in ds.values() if x <= u < x + w and z <= v < z + d
            )
            offset = x + w / 2 - cols[0] - 1 if cols else 0
            if n == 97:
                guanzhong.shop(key, w, d, offset)
            elif n == 94:
                quanzhou.shop(key, w, d, offset)
            elif n == 98:
                machiya.shop(key, w, d, offset)
            elif key == "santa":
                andalusia.church()
            elif key == "casa":
                andalusia.villa()
            elif n == 1:
                andalusia.shop(key, w, d, offset)
            else:
                # 区域共用母模维持原始开间，马六甲缩进的两侧山墙由运行时按门轴贴合地块。
                span, axis = {
                    "slip": (10, 0),
                    "jetty": (10, 0),
                    "spice": (10, -1),
                    "hall": (8, 0),
                }.get(key, (w, offset))
                eastern.shop(key, span, d, axis)
            extra = {"second_axis": cols[1] - cols[0]} if len(cols) == 2 else {}
            model(
                key,
                "street",
                cells=[f"{u},{v}" for u, v, _, _, k in lots[n] if k == key],
                kinds=["house"],
                **extra,
            )
        spec = dict(
            whole_plot=True,
            all=True,
            max_depth=24,
            min_width=3,
            street_split=False,
            keep=False,
        )

        def camera(rect, zoom, lead):
            return dict(
                rect=rect, zoom=zoom, lead=lead, tilt=0.35, seconds=0.84, margin=0.53
            )

        zones = []
        if n == 1:
            andalusia.palace()
            model(
                "alcazar",
                "palace",
                center=49,
                front=10,
                meters=1,
                kinds=["palace_core"],
            )
            spec.update(
                north_margin=35,
                castle=dict(
                    blocks=[],
                    gate={},
                    towers=[],
                    claim=[[0, 0, 71, 10]],
                    gardens=[],
                    moat=[],
                    bridges=[],
                    quiet=[],
                    aprons=[],
                    end_piers=[],
                ),
            )
            zones = [
                camera([0, 0, 72, 24], 3, 11),
                camera([72, 0, 24, 24], 2.06, 6.6),
                camera([0, 24, 96, 72], 1.51, 2.72),
            ]
        elif n == 97:
            zones = [
                camera([0, 0, 96, 26], 2.05, 5.6),
                camera([0, 26, 96, 70], 1.58, 2.83),
            ]
        elif n == 94:
            zones = [
                camera([0, 0, 96, 45], 1.75, 4.1),
                camera([0, 45, 96, 51], 1.58, 2.83),
            ]
        else:
            zones = [camera([0, 0, 96, 96], 1.51 if n == 98 else 1.58, 2.46)]
        spec["camera_zones"] = zones
        spec["planned_props"] = True
        spec["planted_site"] = streets.make(n)
        model("street", "site", kinds=["site"])
        file = "precincts/" + city + ".png"
        ground.generate(n, ART / file)
        requires = [e["model"] for e in entries]
        floor = register(
            "plan:" + city,
            file,
            kind="material",
            size=[2304, 2304],
            pixels_per_meter=24,
            seamless=False,
            processing="街区、树池、码头与水线共用平面图。",
        )
        spec["pavement"] = dict(texture=floor, width=96, depth=96)
        requires.append(floor)
        spec["models"] = dict(enabled=True, requires=requires, entries=entries)
        front["regions"].setdefault(region, {})[str(n)] = spec
    patch()
    write(path, front)
    write(manifest, art)


if __name__ == "__main__":
    build()
