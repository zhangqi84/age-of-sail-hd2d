"""按已登记的实际模型外沿核查路面，不把脚下的一格当作树冠或摊篷。"""

import json
import sys
from itertools import combinations
import numpy as np
from clearance import Space, pilot
from districts import names
from town import ROOT, plan

sys.path.insert(0, str(ROOT / "tools/hd2d/lisbon"))
import landscape
import paving


def check(region, n, rows):
    if n == 0:
        space = Space(np.zeros((96, 96), bool), [], paving.routes)
    elif n in names:
        space = pilot(n)
    else:
        lane, _, _, bounds = landscape.distribute(n, plan(n), region)
        if not np.array_equal(bounds, rows):
            raise ValueError((region, n, "现场与登记的道具范围不符"))
        space = Space(np.zeros((96, 96), bool), [])
        space.quarter |= lane
    for box in rows:
        left, top, right, end = space.rect(box)
        if space.quarter[top:end, left:right].any():
            raise ValueError((region, n, "占用街道或保留地块", box))
    for a, b in combinations(rows, 2):
        if a[0] < b[2] and a[2] > b[0] and a[1] < b[3] and a[3] > b[1]:
            raise ValueError((region, n, "道具外沿相交", a, b))


def run():
    front_file = ROOT / "content/hd2d/city_frontages.json"
    if not front_file.is_file():
        raise FileNotFoundError(
            "缺少配套内容基线文件（需先合入 RC-457 定稿包）：content/hd2d/city_frontages.json"
        )
    regions = json.loads(front_file.read_text())["regions"]
    districts = props = 0
    for region, ports in regions.items():
        for key, spec in ports.items():
            rows = spec["planted_site"]
            check(region, int(key), rows)
            districts += 1
            props += len(rows)
    print(f"已核对 {districts} 套街区与 {props} 处景物。")


if __name__ == "__main__":
    run()
