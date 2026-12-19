"""重烤里斯本。生成模型及街道，登记城市素材。"""

import argparse
import json
import hashlib
from mesh import ROOT, ART
import palace
import garden
import plan
import paving
import estate


def write(path, d):
    path.write_text(json.dumps(d, ensure_ascii=False, indent=2) + "\n")


def _parse_args(argv=None):
    parser = argparse.ArgumentParser(
        description="重烤里斯本模型与街道，并更新清单与配置。"
    )
    parser.add_argument(
        "--landscape-only",
        action="store_true",
        help="只重建景观、树池与地面，不覆盖已确认的宫堡与建筑 GLB。",
    )
    return parser.parse_args(argv)


def _require_prerequisites(landscape_only):
    manifest = ART / "manifest.json"
    rules = ROOT / "content/hd2d/city_frontages.json"
    patch_file = ROOT / "content/maps/city_patches.json"
    missing = [p for p in (manifest, rules, patch_file) if not p.is_file()]
    if missing:
        joined = ", ".join(str(p.relative_to(ROOT)) for p in missing)
        raise FileNotFoundError(
            f"缺少配套内容基线文件（需先合入 RC-457 定稿包）：{joined}"
        )
    data = json.loads(manifest.read_text())
    front = json.loads(rules.read_text())
    spec = front.get("regions", {}).get("south_europe", {}).get("0")
    if not isinstance(spec, dict):
        raise KeyError("city_frontages.json 缺少 regions.south_europe.0 配置")
    if landscape_only:
        assets = data.get("assets", {})
        for key in ("model:jardins", "plan:pavement"):
            full = "hd2d:city:lisbon:" + key
            if full not in assets:
                raise KeyError(f"城市清单缺少 {full}，无法以 --landscape-only 增量更新")
    return manifest, data, rules, front, spec


def build(argv=None):
    args = _parse_args(argv)
    manifest, data, rules, front, spec = _require_prerequisites(args.landscape_only)
    plan.patch()
    paving.generate()

    def register(name, rel, **kw):
        key = "hd2d:city:lisbon:" + name
        data["assets"][key] = dict(
            id=key,
            file=rel,
            sha256=hashlib.sha256((ART / rel).read_bytes()).hexdigest(),
            **kw,
            region="lisbon",
            source=dict(file="tools/hd2d/lisbon/build.py"),
        )
        return key

    def model(name, size, note):
        return register(
            "model:" + name,
            "lisbon/model/" + name + ".glb",
            kind="model",
            view="3d",
            door_x=0,
            footprint_m=[size[0], size[2]],
            note=note,
            processing="米制网格、按面铺设材质图集。",
        )

    spec["planned_props"] = True
    if args.landscape_only:
        # 宫堡与府邸共用早期生成器的随机流；仅推进随机流而不写出宫堡 GLB，保留已确认建筑校验值。
        palace.fort(write_file=False)
        garden.build()
        spec["planted_site"] = garden.bounds
        for key in ("model:jardins", "plan:pavement"):
            item = data["assets"]["hd2d:city:lisbon:" + key]
            item["sha256"] = hashlib.sha256(
                (ART / item["file"]).read_bytes()
            ).hexdigest()
        write(rules, front)
        write(manifest, data)
        return
    size = palace.fort()
    fort = model("alcacova", size, "里斯本宫堡与城墙")
    gardens = model("jardins", garden.build(), "里斯本果园、行道树、市集与泉池")
    spec.update(street_split=False, whole_plot=True, max_depth=22)
    spec["castle"] = dict(
        blocks=[],
        gate={},
        towers=[],
        claim=[[0, 0, 96, 8]],
        moat=[],
        bridges=[],
        quiet=[],
        aprons=[],
        end_piers=[],
    )
    spec["planted_site"] = garden.bounds
    spec["north_margin"] = 36
    spec["camera_zones"] = [
        dict(
            rect=[0, 0, 96, 21], zoom=3.0, lead=11.6, tilt=0.2, seconds=1.08, margin=0.7
        ),
        dict(
            rect=[24, 20, 50, 12],
            zoom=1.86,
            lead=4.2,
            tilt=0.43,
            seconds=0.9,
            margin=0.7,
        ),
        dict(
            rect=[57, 48, 26, 11],
            zoom=2.75,
            lead=10.5,
            tilt=0.36,
            seconds=0.8,
            margin=0.6,
        ),
        # 活动区带离开回差，街道若覆盖门前会使步行时无法切换府邸镜头。
        *(
            dict(rect=rect, zoom=1.36, lead=1.8, tilt=0.63, seconds=0.82, margin=0.55)
            for rect in (
                [0, 31, 96, 17],
                [0, 48, 57, 11],
                [83, 48, 13, 11],
                [0, 59, 96, 21],
            )
        ),
    ]
    cfg = spec["models"]
    # 仅替换本生成器登记的模型，保留通用街屋及其他手工指定的格位。
    entries = [
        e
        for e in cfg["entries"]
        if e["fit"] == "street"
        and not str(e["model"]).startswith("hd2d:city:lisbon:model:")
    ]

    def plot(key, size, note, cells, **kw):
        entries.insert(
            0,
            dict(
                model=model(key, size, note),
                kinds=["house"],
                fit="street",
                height=size[1],
                cells=cells,
                **kw,
            ),
        )

    plot("solar", estate.residence(), "东区府邸、内院、连廊与冠楼", ["69,49"])
    plot(
        "mercado",
        estate.merchants(),
        "银行与交易所共顶商馆",
        ["31,59", "41,59"],
        second_axis=estate.SECOND_ENTRY,
    )
    plot(
        "oficios",
        estate.trading_house("oficios", -9, 4, "sea"),
        "公会与临街券廊",
        ["38,35"],
    )
    plot(
        "loja",
        estate.trading_house("loja", -9, 4, "brick"),
        "道具店与遮阳棚",
        ["14,47"],
    )
    plot("estalagem", estate.lodge(), "低檐旅馆", ["36,46"])
    plot("alpendre", estate.shelter(), "两处木构市棚", ["88,30", "75,55"])
    for e in entries:
        e.update(ambient=0.79, grade=[0.95, 1.075, 1.07])
    entries.extend(
        [
            dict(
                model=fort,
                kinds=["palace_core"],
                fit="palace",
                center=49,
                front=8,
                meters=1,
                height=size[1],
                ambient=0.71,
                grade=[0.94, 1.08, 1.05],
            ),
            dict(model=gardens, kinds=["site"], fit="site", ambient=0.74),
        ]
    )
    cfg["entries"] = entries
    cfg["requires"] = sorted(
        {
            m
            for e in entries
            for m in (e["model"] if isinstance(e["model"], list) else [e["model"]])
        }
    )
    if (ART / "lisbon/ground.png").exists():
        floor = register(
            "plan:pavement",
            "lisbon/ground.png",
            kind="material",
            size=[3072, 2304],
            pixels_per_meter=32,
            seamless=False,
            processing="石板、卵石、土与草按街坊烘焙，保留水线。",
        )
        spec["pavement"] = dict(texture=floor, width=96, depth=72)
        cfg["requires"].append(floor)
    write(rules, front)
    write(manifest, data)


if __name__ == "__main__":
    build()
