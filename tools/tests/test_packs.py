"""需求：REQ-M01-IDENTITY   验收：ACC-M01-IDENTITY、ACC-X-CONTENT
#42：纯合成包完整构建、源文件保护和失败边界。
"""

import json
from pathlib import Path

import pytest
import shutil
from jsonschema import ValidationError
from tools.content.sources import sha

from tools.content.packs import (
    build_packs,
    merge_tables,
    text_catalog,
    validate_event,
    validate_references,
)
from tools.content.pack_policy import TABLES, SINGULAR
from tools.content.state_tables import encode
from tools.schema.generate import schemas

ROOT = Path(__file__).resolve().parents[2]
FIXTURE = ROOT / "tests/fixtures/packs"


def sample(spec, defs):
    if "$ref" in spec:
        return sample(defs[spec["$ref"].split("/")[-1]], defs)
    if "const" in spec:
        return spec["const"]
    if "enum" in spec:
        return spec["enum"][0]
    kind = spec.get("type")
    if kind == "object":
        return {
            k: sample(spec["properties"][k], defs) for k in spec.get("required", [])
        }
    if kind == "array":
        return [sample(spec["items"], defs) for _ in range(spec.get("minItems", 0))]
    return {
        "integer": spec.get("minimum", 0),
        "boolean": False,
        "string": "synthetic",
    }.get(kind)


def base_package(project):
    specs = schemas()
    state = sample(specs["initial_state"], specs["initial_state"]["$defs"])
    counts = {
        "persons": 120,
        "ports": 100,
        "port_locations": 130,
        "items": 100,
        "discoveries": 100,
    }
    for collection, count in counts.items():
        field = specs["initial_state"]["properties"][collection]["items"]
        state[collection] = [
            dict(sample(field, specs["initial_state"]["$defs"]), id=i)
            for i in range(count)
        ]
    # 所有集合身份唯一；固定国家等也不使用重复默认 ID。
    for value in state.values():
        if isinstance(value, list):
            for i, row in enumerate(value):
                if isinstance(row, dict) and "id" in row:
                    row["id"] = i
    documents = {"initial_state.json": state}
    counts = dict(counts, ports=130, goods=46, ship_types=25, trade_regions=13)
    for table in (*TABLES, "trade_regions"):
        spec = specs[table]
        rows = []
        for i in range(counts[table]):
            row = sample(spec["properties"]["entries"]["items"], spec["$defs"])
            row["id"] = i
            if table in TABLES:
                row["key"] = f"original:{SINGULAR[table]}:{i}"
            if table == "trade_regions":
                row["sell_prices"] = [{"goods_id": g, "price": 100} for g in range(46)]
            rows.append(row)
        documents["tables/" + table + ".json"] = {
            "schema": table,
            "schema_version": 1,
            "entries": rows,
        }
    for name, doc in documents.items():
        target = project / "data" / name
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(encode(doc))
    return documents


def test_fixture_build_compiles_keys_and_preserves_original(tmp_path):
    docs = base_package(tmp_path)
    before = {name: (tmp_path / "data" / name).read_bytes() for name in docs}
    report = build_packs(
        tmp_path, tmp_path / "original", tmp_path / "research", True, ROOT, FIXTURE
    )
    assert report["counts"]["packs"] == 1
    event = json.loads(
        (tmp_path / "data/packs/ext_demo/events/arrival.json").read_text()
    )
    assert event["entries"][0]["trigger"]["params"]["person"] == {
        "kind": "person",
        "_id": 1000,
    }
    assert all(
        (tmp_path / "data" / name).read_bytes() == data for name, data in before.items()
    )
    with pytest.raises(ValueError, match="覆盖"):
        build_packs(
            tmp_path, tmp_path / "original", tmp_path / "research", True, ROOT, FIXTURE
        )


def test_empty_pack_directory_valid(tmp_path):
    base_package(tmp_path)
    report = build_packs(
        tmp_path,
        tmp_path / "original",
        tmp_path / "research",
        True,
        ROOT,
        tmp_path / "empty",
    )
    assert report["counts"]["packs"] == 0


def test_language_format_and_conversion_must_match():
    for other in ("{0:s}", "{0!r:d}"):
        with pytest.raises(ValueError, match="占位符"):
            text_catalog(
                {
                    "text/zh_hans.json": {"demo:t": "{0:d}"},
                    "text/zh_hant.json": {"demo:t": other},
                },
                "demo",
            )


def test_economic_port_requires_definition_and_location(tmp_path):
    from tools.content.packs import validate_references

    docs = base_package(tmp_path)
    tables = {
        Path(k).stem: v["entries"] for k, v in docs.items() if k.startswith("tables/")
    }
    state = docs["initial_state.json"]
    state["ports"].append(dict(state["ports"][0], id=1000))
    with pytest.raises(ValueError, match="经济港"):
        validate_references(tables, state)


@pytest.mark.parametrize("declared", [False, True])
@pytest.mark.parametrize("reference", ["entity", "text", "initial"])
def test_cross_pack_references_need_declared_dependency(tmp_path, declared, reference):
    project = tmp_path / "project"
    docs = base_package(project)
    source = tmp_path / "packs"
    shutil.copytree(FIXTURE, source)
    registry = json.loads((source / "registry.json").read_text())
    registry["ext_z"] = {"persons": [2000, 2099]}
    (source / "registry.json").write_bytes(encode(registry))
    event = json.loads((FIXTURE / "ext_demo/events/arrival.json").read_text())
    event["script"] = "ext_z:arrival"
    event["entries"][0]["id"] = "ext_z:entry"
    event["entries"][0]["trigger"]["params"]["person"]["key"] = "original:person:0"
    event["nodes"]["say"]["text_id"] = "ext_z:hello"
    if reference == "entity":
        event["entries"][0]["trigger"]["params"]["person"]["key"] = (
            "ext_demo:person:sample"
        )
    if reference == "text":
        event["nodes"]["say"]["text_id"] = "ext_demo:greeting"
    payloads = {
        "events/arrival.json": event,
        "text/zh_hans.json": {"ext_z:hello": "你好"},
        "text/zh_hant.json": {"ext_z:hello": "你好"},
    }
    if reference == "initial":
        person = dict(
            docs["initial_state.json"]["persons"][0],
            id=2000,
            first_name_text_id="ext_demo:person_name",
            last_name_text_id="ext_z:hello",
        )
        definition = dict(
            docs["tables/persons.json"]["entries"][0],
            id=2000,
            key="ext_z:person:sample",
        )
        payloads["tables/persons.json"] = {
            "schema": "persons",
            "schema_version": 1,
            "entries": [definition],
        }
        payloads["initial_state.json"] = {"persons": [person]}
    header = {
        "id": "ext_z",
        "version": "1.0",
        "requires": {"original": "1.0"},
        "id_ranges": registry["ext_z"],
        "files": [],
    }
    if declared:
        header["requires"]["ext_demo"] = "1.0"
    directory = source / "ext_z"
    for name, doc in payloads.items():
        path = directory / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(encode(doc))
        header["files"].append({"path": name, "sha256": sha(path.read_bytes())})
    (directory / "pack.json").write_bytes(encode(header))
    if declared:
        assert (
            build_packs(
                project,
                tmp_path / "original",
                tmp_path / "research",
                True,
                ROOT,
                source,
            )["counts"]["packs"]
            == 2
        )
    else:
        with pytest.raises(ValueError):
            build_packs(
                project,
                tmp_path / "original",
                tmp_path / "research",
                True,
                ROOT,
                source,
            )


def test_existing_rows_and_other_packs_ids_cannot_be_replaced(tmp_path):
    docs = base_package(tmp_path)
    tables = {
        Path(k).stem: v["entries"] for k, v in docs.items() if k.startswith("tables/")
    }
    package = json.loads((FIXTURE / "ext_demo/pack.json").read_text())
    with pytest.raises(ValueError, match="覆盖"):
        merge_tables(
            tables,
            {
                "goods": {
                    "schema": "goods",
                    "schema_version": 1,
                    "entries": [tables["goods"][0]],
                }
            },
            package,
        )
    patch = {
        "trade_regions": {
            "schema": "trade_regions",
            "schema_version": 1,
            "entries": [{"id": 0, "sell_prices": [{"goods_id": 1, "price": 5}]}],
        }
    }
    with pytest.raises(ValueError, match="本包"):
        merge_tables(tables, patch, package)


def test_texts_and_unreachable_event_rejected():
    with pytest.raises(ValueError, match="语言"):
        text_catalog({}, "ext_demo")
    with pytest.raises(ValueError, match="占位符"):
        text_catalog(
            {
                "text/zh_hans.json": {"ext_demo:a": "{name}"},
                "text/zh_hant.json": {"ext_demo:a": "{other}"},
            },
            "ext_demo",
        )
    event = json.loads(
        (FIXTURE / "ext_demo/events/arrival.json").read_text(encoding="utf-8")
    )
    event["nodes"]["dead"] = {"op": "end", "successors": []}
    with pytest.raises(ValueError, match="不可达"):
        validate_event(event, {}, {})


@pytest.mark.parametrize(
    "fault",
    [
        "sha",
        "unknown_key",
        "unknown_text",
        "missing_language",
        "initial_collision",
        "extra_file",
        "traversal",
        "foreign_price",
    ],
)
def test_bad_package_is_rejected_before_any_output(tmp_path, fault):
    project = tmp_path / "project"
    base_package(project)
    source = tmp_path / "source"
    shutil.copytree(FIXTURE, source)
    package = source / "ext_demo"
    header = json.loads((package / "pack.json").read_text(encoding="utf-8"))
    if fault in ("unknown_key", "unknown_text"):
        path = package / "events/arrival.json"
        doc = json.loads(path.read_text(encoding="utf-8"))
        if fault == "unknown_key":
            doc["entries"][0]["trigger"]["params"]["person"]["key"] = (
                "ext_demo:person:missing"
            )
        else:
            doc["nodes"]["say"]["text_id"] = "ext_demo:missing"
        path.write_bytes(encode(doc))
    elif fault == "initial_collision":
        path = package / "initial_state.json"
        doc = json.loads(path.read_text(encoding="utf-8"))
        doc["persons"][0]["id"] = 0
        path.write_bytes(encode(doc))
    elif fault == "foreign_price":
        path = package / "tables/trade_regions.json"
        doc = json.loads(path.read_text(encoding="utf-8"))
        doc["entries"][0]["sell_prices"][0]["goods_id"] = 0
        path.write_bytes(encode(doc))
    elif fault == "missing_language":
        (package / "text/zh_hant.json").unlink()
        header["files"] = [
            r for r in header["files"] if r["path"] != "text/zh_hant.json"
        ]
    elif fault == "extra_file":
        (package / "extra.json").write_bytes(b"{}")
    elif fault == "traversal":
        header["files"][0]["path"] = "../outside.json"
    for row in header["files"]:
        if fault == "sha":
            row["sha256"] = "0" * 64
        elif fault != "traversal":
            row["sha256"] = sha((package / row["path"]).read_bytes())
    (package / "pack.json").write_bytes(encode(header))
    with pytest.raises((ValueError, ValidationError)):
        build_packs(
            project, tmp_path / "original", tmp_path / "research", True, ROOT, source
        )
    assert not (project / "data/packs").exists()


@pytest.mark.parametrize(
    "collection,field", [("fleets", "admiral_id"), ("ships", "type_id")]
)
def test_original_none_byte_only_on_proven_reference_fields(
    tmp_path, collection, field
):
    docs = base_package(tmp_path)
    tables = {
        name.split("/")[1].removesuffix(".json"): doc["entries"]
        for name, doc in docs.items()
        if name.startswith("tables/")
    }
    state = docs["initial_state.json"]
    spec = schemas()["initial_state"]
    state[collection] = [sample(spec["properties"][collection]["items"], spec["$defs"])]
    state[collection][0][field] = 255
    validate_references(tables, state)
    state[collection][0][field] = 254
    with pytest.raises(ValueError, match=field):
        validate_references(tables, state)


@pytest.mark.parametrize(
    "change",
    [
        None,
        {"port_id": 100},
        {"ship_type_id": 16},
        {"panel_model_id": 1000},
        "duplicate",
    ],
)
def test_ming_shipyard_validates_offers_before_writing(tmp_path, change):
    project = tmp_path / "project"
    base_package(project)
    source = tmp_path / "packs"
    shutil.copytree(ROOT / "content/packs", source)
    header = source / "ext_ming/pack.json"
    package = json.loads(header.read_bytes())
    offers = package["shipyards"]
    assert offers == [{"port_id": 94, "ship_type_id": 1000, "panel_model_id": 16}]
    if change is None:
        build_packs(
            project, tmp_path / "original", tmp_path / "research", True, ROOT, source
        )
        built = json.loads((project / "data/packs/ext_ming/pack.json").read_bytes())
        assert built["shipyards"] == offers
        return
    if change == "duplicate":
        offers.append(offers[0])
    else:
        offers[0].update(change)
    header.write_bytes(encode(package))
    with pytest.raises(ValueError, match="船厂追加项"):
        build_packs(
            project, tmp_path / "original", tmp_path / "research", True, ROOT, source
        )
    assert not (project / "data/packs").exists()
