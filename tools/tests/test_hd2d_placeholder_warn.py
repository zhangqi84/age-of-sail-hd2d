"""验收：无（HD-2D 占位警告只在真的用了占位时记；线 6 10-23 发现视图进入时无条件记 view.hd2d_placeholder）"""

import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
VIEWS = ROOT / "game/views/hd2d"
# 视图级的固定键：进入视图时无条件记的那种，不对应具体缺图。
STAGE_KEYS = re.compile(r'Hd2dPlaceholder\.warn\(&"(city|sea|duel|battle)"')


def test_views_do_not_warn_placeholder_unconditionally():
    hits = [
        f"{path.relative_to(ROOT).as_posix()}:{number}"
        for path in sorted(VIEWS.rglob("*.gd"))
        for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1)
        if STAGE_KEYS.search(line)
    ]
    assert hits == []
