"""#42：只新增内容包的登记、版本与合并规则；不依赖文件系统。"""

from copy import deepcopy
import re

TABLES = ("persons", "goods", "items", "ports", "ship_types", "discoveries")
SINGULAR = dict(
    zip(TABLES, ("person", "goods", "item", "port", "ship_type", "discovery"))
)


def version(value: str) -> tuple[int, int]:
    if not isinstance(value, str) or not re.fullmatch(
        r"(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)", value
    ):
        raise ValueError("版本必须是主.次")
    return tuple(int(part) for part in value.split("."))


def validate_registry(registry: dict) -> None:
    if not isinstance(registry, dict) or "original" not in registry:
        raise ValueError("登记缺少 original")
    occupied = {table: [] for table in TABLES}
    for identifier, ranges in registry.items():
        if not re.fullmatch(r"[a-z][a-z0-9_]*", identifier) or not isinstance(
            ranges, dict
        ):
            raise ValueError("登记包 ID 或区间无效")
        for table, bounds in ranges.items():
            if (
                table not in TABLES
                or not isinstance(bounds, list)
                or len(bounds) != 2
                or any(type(v) is not int for v in bounds)
                or bounds[0] > bounds[1]
                or bounds[1] > 2147483647
            ):
                raise ValueError("登记区间无效")
            if identifier == "original":
                if bounds != [0, 999]:
                    raise ValueError("原版登记区间必须为 0–999")
            elif bounds[0] < 1000:
                raise ValueError("扩展登记区间从 1000 开始")
            for lower, upper in occupied[table]:
                if bounds[0] <= upper and bounds[1] >= lower:
                    raise ValueError("登记区间重叠：" + table)
            occupied[table].append(bounds)


def load_order(packages: dict, registry: dict) -> list[str]:
    validate_registry(registry)
    remaining = set(packages)
    for identifier, package in packages.items():
        if identifier == "original" or package.get("id") != identifier:
            raise ValueError("包身份与登记不一致")
        if (
            identifier not in registry
            or package.get("id_ranges") != registry[identifier]
        ):
            raise ValueError("包区间与登记不一致")
        version(package.get("version"))
        if not isinstance(package.get("requires"), dict):
            raise ValueError("依赖必须是版本映射")
        for dependency, required in package["requires"].items():
            if dependency != "original" and dependency not in packages:
                raise ValueError("缺少依赖：" + dependency)
            installed = (
                "1.0" if dependency == "original" else packages[dependency]["version"]
            )
            wanted = version(required)
            actual = version(installed)
            if actual[0] != wanted[0] or actual < wanted:
                raise ValueError("依赖版本不兼容：" + dependency)
    result = []
    while remaining:
        layer = sorted(
            k for k in remaining if not (set(packages[k]["requires"]) & remaining)
        )
        if not layer:
            raise ValueError("内容包依赖循环")
        result.extend(layer)
        remaining.difference_update(layer)
    return result


def append_records(base: list[dict], additions: list[dict], field: str) -> list[dict]:
    existing = {row[field] for row in base}
    if len(existing) != len(base):
        raise ValueError("基础集合重复 ID")
    additions_ids = [row[field] for row in additions]
    if len(set(additions_ids)) != len(additions_ids):
        raise ValueError("追加集合重复 ID")
    if existing.intersection(additions_ids):
        raise ValueError("禁止覆盖已有 ID")
    return sorted(deepcopy(base + additions), key=lambda row: row[field])
