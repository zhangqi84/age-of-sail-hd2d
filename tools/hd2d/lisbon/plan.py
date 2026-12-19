"""地图和造景共用一份米制平面。x 向东，z 向南。门位由导入数据保留。"""

import json
from mesh import ROOT

# 两条侧街打开北区，墙前为宫廷广场，南面两片果园夹出大道。
gardens = [(27, 18, 17, 7), (54, 18, 17, 7), (5, 29, 13, 8), (85, 41, 10, 11)]
# DOS 的连续屋顶各自保留为一座。东侧府邸和南侧双门商馆均不再拆分。
plots = [
    (30, 29, 13, 8),
    (52, 28, 5, 8),
    (87, 28, 7, 5),
    (60, 35, 21, 16),
    (30, 40, 14, 8),
    (6, 41, 13, 8),
    (28, 52, 18, 9),
    (9, 57, 9, 7),
    (74, 55, 4, 3),
    (78, 59, 4, 7),
    (53, 63, 4, 6),
]
# 每个非通行树池手工落位，给教堂、交易所和港务所门前各留一条视线。
trees = [
    (24, 18, "pine"),
    (26, 30, "orange"),
    (75, 20, "cypress"),
    (78, 23, "orange"),
    (27, 41, "cypress"),
    (3, 39, "pine"),
    (21, 54, "orange"),
    (21, 46, "cypress"),
    (44, 31, "cypress"),
    (65, 29, "cypress"),
    (54, 44, "orange"),
    (57, 44, "cypress"),
    (60, 62, "orange"),
    (4, 53, "cypress"),
    (2, 55, "cypress"),
    (24, 67, "pine"),
    (7, 66, "cypress"),
    (52, 55, "cypress"),
    (54, 55, "cypress"),
    (64, 61, "orange"),
    (83, 56, "orange"),
    (87, 58, "orange"),
    (92, 22, "pine"),
    (57, 55, "cypress"),
]
stalls = [
    (17, 54, 3.4, "banner"),
    (63, 33, 3.6, "sea"),
    (29, 68, 3.5, "sea"),
    (39, 68, 3.4, "banner"),
    (65, 68, 3.6, "green"),
]
fountains = [
    (16, 17, 1.7),
    (82, 17, 1.7),
]
# 保留码头水线、船槽、设施的门格和立面，下层的树列改成树池。
fill = [
    [0, 8, 48, 3, 4],
    [50, 8, 46, 3, 4],
    [0, 11, 96, 17, 4],
    [4, 28, 17, 12, 10],
    [84, 41, 12, 16, 10],
    [25, 65, 28, 1, 4],
    [57, 65, 11, 1, 4],
    [5, 66, 14, 1, 4],
    [5, 52, 1, 14, 10],
    [56, 39, 3, 13, 4],
    [56, 53, 29, 1, 4],
    [78, 56, 1, 1, 4],
    [26, 37, 24, 3, 4],
    [24, 48, 27, 4, 4],
    [46, 28, 5, 38, 4],
    [29, 61, 21, 4, 4],
    [51, 56, 22, 3, 4],
    [6, 49, 20, 3, 4],
    [68, 52, 5, 13, 4],
    [29, 10, 40, 1, 4],
    [19, 28, 5, 13, 4],
]
# 用连续地基接上已有立面，不动门与标牌格。
# 原府邸冠楼画在二层屋面上；统一地基后交给整座模型表现高差。
fill.extend(
    [
        [60, 35, 21, 13, 166],
        [60, 31, 21, 4, 10],
        [87, 28, 7, 5, 166],
        # 府邸南侧退开棚屋，酒馆东墙让出通道。
        [74, 53, 4, 2, 4],
        [74, 55, 4, 3, 166],
        [52, 28, 5, 6, 166],
        [57, 28, 1, 8, 4],
        [6, 41, 13, 6, 166],
        [30, 29, 13, 6, 166],
        [6, 48, 8, 1, 166],
        [30, 36, 8, 1, 166],
    ]
)
fill.extend([*r, 114] for r in gardens)
fill.extend([x, z, 1, 1, 114] for x, z, k in trees)
fill.extend([round(x - w / 2), z, round(w), 1, 114] for x, z, w, m in stalls)
fill.extend([x - 1, z - 1, 2, 2, 114] for x, z, r in fountains)


def patch():
    p = ROOT / "content/maps/city_patches.json"
    # 保留其他港口补丁的缩进以及逐行批注，仅替换本图这一项。
    source = p.read_text()
    document = json.loads(source)
    patches = document["patches"]
    doors = [
        {"building_id": i, "from": [x, z], "to": [x, z]}
        for i, x, z in [
            (5, 48, 7),
            (3, 54, 67),
            (4, 36, 46),
            (7, 69, 49),
            (0, 41, 59),
            (8, 31, 59),
        ]
    ]
    row = dict(
        decision="DEC-LISBON-ALCACOVA",
        note="里斯本宫城、果园、集市与码头街道共用通行底图。",
        map_id=0,
        tileset_id=0,
        fill=fill,
        blocks=[],
        doors=doors,
    )
    decoder = json.JSONDecoder()
    pos = source.index("[", source.index('"patches"')) + 1
    encoded = json.dumps(row, ensure_ascii=False)
    for index, patch in enumerate(patches):
        pos = source.index("{", pos)
        _, end = decoder.raw_decode(source, pos)
        if patch["decision"] == row["decision"]:
            patches[index] = row
            text = source[:pos] + encoded + source[end:]
            break
        pos = end
    else:
        separator = "," if patches else ""
        text = source[:pos] + separator + "\n    " + encoded + source[pos:]
        patches.append(row)
    assert json.loads(text) == document
    p.write_text(text)
