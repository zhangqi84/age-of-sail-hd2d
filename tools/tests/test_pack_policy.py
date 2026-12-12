"""需求：REQ-M01-IDENTITY   验收：ACC-M01-IDENTITY、ACC-X-CONTENT
#42：登记、依赖与只新增边界，不使用原版素材。
"""

import copy

import pytest

from tools.content.pack_policy import append_records, load_order


def registration():
    return {
        "original": {"persons": [0, 999], "goods": [0, 999]},
        "ext_demo": {"persons": [1000, 1099], "goods": [1000, 1099]},
        "ext_next": {"persons": [1100, 1199]},
    }


def package(identifier, requires=None):
    return {
        "id": identifier,
        "version": "1.0",
        "requires": requires or {"original": "1.0"},
        "id_ranges": registration()[identifier],
    }


def test_dependency_order_is_deterministic_and_checks_minimum_version():
    packs = {
        "ext_next": package("ext_next", {"original": "1.0", "ext_demo": "1.0"}),
        "ext_demo": package("ext_demo"),
    }
    assert load_order(packs, registration()) == ["ext_demo", "ext_next"]
    packs["ext_next"]["requires"]["ext_demo"] = "1.1"
    with pytest.raises(ValueError, match="版本"):
        load_order(packs, registration())


def test_dependency_missing_cycle_overlap_and_registry_mismatch_fail():
    packs = {"ext_demo": package("ext_demo")}
    packs["ext_demo"]["requires"]["missing"] = "1.0"
    with pytest.raises(ValueError, match="依赖"):
        load_order(packs, registration())
    packs = {k: package(k) for k in ("ext_demo", "ext_next")}
    packs["ext_demo"]["requires"]["ext_next"] = "1.0"
    packs["ext_next"]["requires"]["ext_demo"] = "1.0"
    with pytest.raises(ValueError, match="循环"):
        load_order(packs, registration())
    registry = registration()
    registry["ext_next"]["persons"] = [1099, 1199]
    with pytest.raises(ValueError, match="重叠"):
        load_order({}, registry)
    packs = {"ext_demo": package("ext_demo")}
    packs["ext_demo"]["id_ranges"]["goods"] = [1001, 1099]
    with pytest.raises(ValueError, match="登记"):
        load_order(packs, registration())


def test_append_is_sorted_rejects_even_equal_overwrite_and_does_not_mutate():
    base = [{"goods_id": 1, "price": 20}, {"goods_id": 0, "price": 10}]
    snapshot = copy.deepcopy(base)
    assert append_records(base, [{"goods_id": 1000, "price": 7}], "goods_id") == [
        {"goods_id": 0, "price": 10},
        {"goods_id": 1, "price": 20},
        {"goods_id": 1000, "price": 7},
    ]
    assert base == snapshot
    with pytest.raises(ValueError, match="已有"):
        append_records(base, [{"goods_id": 0, "price": 10}], "goods_id")
    with pytest.raises(ValueError, match="重复"):
        append_records(base, [{"goods_id": 1000}, {"goods_id": 1000}], "goods_id")
