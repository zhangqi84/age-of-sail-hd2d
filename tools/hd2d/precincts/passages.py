"""街屋的侧巷和横街共用屋基边界。门格占两列，主通道留四格，普通巷道留三格。"""

from itertools import permutations


def alleys(lots):
    for i, j in permutations(range(len(lots)), 2):
        x, z, w, d, _ = lots[i]
        u, v, a, b, _ = lots[j]
        north, south = max(z, v), min(z + d, v + b)
        west, east = max(x, u), min(x + w, u + a)
        if north < south and 0 <= u - x - w <= 6:
            yield i, j, True, x + w, north, u - x - w, south - north
        if west < east and 0 <= v - z - d <= 6:
            yield i, j, False, west, z + d, east - west, v - z - d


def space_out(lots, doors):
    # 逐对退让，只向内缩，避免侵占水线和别处原有的通行空间。
    out = lots.copy()
    for vertical in (True, False):
        for i, j, side, left, top, width, depth in list(alleys(out)):
            if side != vertical:
                continue
            x, z, w, d, k = out[i]
            u, v, a, b, h = out[j]
            if not vertical:
                # 横街北侧是店门时，额外留出进门格，不把它算进通行宽度。
                threshold = int(left - 1 <= doors[k][0] < left + width)
                trim = min(4 + threshold - depth, b - 3)
                if trim > 0:
                    out[j] = (u, v + trim, a, b - trim, h)
                continue
            if width >= 4:
                continue
            center = doors[k][0] + 1
            other = doors[h][0] + 1
            picks = []
            for right in range(5 - width):
                for start in range(5 - width - right):
                    if w - right < 4 or a - start < 4:
                        continue
                    if x + w - right <= center or u + start >= other:
                        continue
                    if (k == 7 and right) or (h == 7 and start):
                        continue
                    # 优先保留门框外的一整格墙，再兼顾门居中与两屋的宽度。
                    offset = abs(2 * center - 2 * x - w + right) + abs(
                        2 * other - 2 * u - a - start
                    )
                    cost = (
                        offset
                        + right**2
                        + start**2
                        + 20 * ((x + w - right - center < 2) + (other - u - start < 2))
                    )
                    picks.append((right + start, -cost, right, start))
            if picks:
                _, _, right, start = max(picks)
                out[i] = (x, z, w - right, d, k)
                out[j] = (u + start, v, a - start, b, h)
    return out


def corridors(lots):
    """两端多留两格接入街面，铺路和树冠、货物禁放区使用同一范围。"""
    for i, j, side, x, z, w, d in alleys(lots):
        if side and w:
            # 错排时把通道延伸至较远的屋角，避免被转角的摊车堵住。
            a, b = lots[i], lots[j]
            north = min(a[1], b[1]) - 2
            south = max(a[1] + a[3], b[1] + b[3]) + 2
            yield x + max(0, (w - 4) // 2), north, min(4, w), south - north
        if not side and d:
            yield x - 2, z, w + 4, d
