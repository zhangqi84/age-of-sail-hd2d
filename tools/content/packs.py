"""#42：验证官方只新增包，编译 key 引用；输入只读，失败不写半个包。"""

import copy
import json
import re
from pathlib import Path
from string import Formatter

from jsonschema import Draft202012Validator

from tools.schema.generate import schemas, EXTENSIBLE_COLLECTIONS
from tools.schema.generate import object_schema
from tools.schema.model_contract import COLLECTIONS, MODELS, ORIGINAL_NONE_BYTE
from tools.schema.pack_schema import PACK_SPEC
from tools.story.compiler import compile_human
from .pack_policy import TABLES, SINGULAR, append_records, load_order
from .sources import sha
from .state_tables import encode


def read_json(path: Path):
    def unique(pairs):
        result = {}
        for key, value in pairs:
            if key in result:
                raise ValueError("JSON 键重复：" + key)
            result[key] = value
        return result

    return json.loads(path.read_text(encoding="utf-8"), object_pairs_hook=unique)


def owned(identifier: int, table: str, package: dict) -> bool:
    bounds = package["id_ranges"].get(table, [])
    return (
        type(identifier) is int
        and len(bounds) == 2
        and bounds[0] <= identifier <= bounds[1]
    )


def merge_tables(base: dict, documents: dict, package: dict) -> dict:
    result = copy.deepcopy(base)
    specs = schemas()
    for table, document in documents.items():
        if table not in TABLES and table != "trade_regions":
            raise ValueError("不可扩展的表：" + table)
        if (
            set(document) != {"schema", "schema_version", "entries"}
            or document["schema"] != table
            or document["schema_version"] != 1
        ):
            raise ValueError("扩展表头不匹配")
        rows = result[table]
        by_id = {row["id"]: row for row in rows}
        seen = set()
        for row in document["entries"]:
            identifier = row["id"]
            if identifier in seen:
                raise ValueError("扩展表重复 ID")
            seen.add(identifier)
            if identifier in by_id:
                # 当前唯一已有 ID 集合是区域售价，九个出售槽是业务容量而非商品总数。
                if table != "trade_regions" or set(row) != {"id", "sell_prices"}:
                    raise ValueError("禁止覆盖已有实体字段")
                if any(
                    not owned(p["goods_id"], "goods", package)
                    for p in row["sell_prices"]
                ):
                    raise ValueError("只能追加本包商品的售价")
                by_id[identifier]["sell_prices"] = append_records(
                    by_id[identifier]["sell_prices"], row["sell_prices"], "goods_id"
                )
            else:
                if table not in TABLES or not owned(identifier, table, package):
                    raise ValueError("新增 ID 不在包登记范围")
                if not re.fullmatch(
                    re.escape(package["id"] + ":" + SINGULAR[table] + ":")
                    + r"[a-z0-9_]+",
                    row.get("key", ""),
                ):
                    raise ValueError("实体 key 身份不符")
                rows.append(copy.deepcopy(row))
        rows.sort(key=lambda row: row["id"])
        Draft202012Validator(specs[table]).validate(
            {"schema": table, "schema_version": 1, "entries": rows}
        )
    keys = [row["key"] for table in TABLES for row in result[table]]
    if len(keys) != len(set(keys)):
        raise ValueError("实体 key 重复")
    return result


def merge_initial(base: dict, fragment: dict, package: dict) -> dict:
    result = copy.deepcopy(base)
    for collection, rows in fragment.items():
        if collection not in EXTENSIBLE_COLLECTIONS:
            raise ValueError("不允许的初态片段：" + collection)
        table = "ports" if collection == "port_locations" else collection
        if any(not owned(row["id"], table, package) for row in rows):
            raise ValueError("初态 ID 不在本包登记范围")
        result[collection] = append_records(result[collection], rows, "id")
    Draft202012Validator(schemas()["initial_state"]).validate(result)
    return result


def validate_references(tables: dict, state: dict) -> None:
    targets = {table: {row["id"] for row in rows} for table, rows in tables.items()}
    for collection, model in COLLECTIONS.items():
        for row in state[collection]:
            for field, description in MODELS[model]["fields"].items():
                target = description.get("reference")
                if target not in targets:
                    continue
                values = row[field] if "count" in description else [row[field]]
                empty = {-1}
                empty.update(description.get("sentinel_values", []))
                if description.get("none_byte"):
                    empty.add(ORIGINAL_NONE_BYTE)
                if any(
                    value not in empty and value not in targets[target]
                    for value in values
                ):
                    raise ValueError(f"悬空实体引用：{collection}.{field}")
    for table in ("persons", "items", "discoveries"):
        if {r["id"] for r in state[table]} != targets[table]:
            raise ValueError("定义与初态实体不齐：" + table)
    if {r["id"] for r in state["port_locations"]} != targets["ports"]:
        raise ValueError("港口定义与位置不齐")
    if not {r["id"] for r in state["ports"]} <= targets["ports"]:
        raise ValueError("经济港缺少定义或位置")
    for region in tables["trade_regions"]:
        prices = [row["goods_id"] for row in region["sell_prices"]]
        if len(prices) != len(set(prices)) or any(
            n not in targets["goods"] for n in prices
        ):
            raise ValueError("区域售价引用重复或悬空")
        if any(n != -1 and n not in targets["goods"] for n in region["goods_ids"]):
            raise ValueError("区域出售商品悬空")


def text_catalog(documents: dict, identifier: str) -> dict:
    catalogs = [
        documents.get("text/" + lang + ".json") for lang in ("zh_hans", "zh_hant")
    ]
    if any(not isinstance(c, dict) for c in catalogs) or set(catalogs[0]) != set(
        catalogs[1]
    ):
        raise ValueError("两种语言不齐")
    for key in catalogs[0]:
        if not key.startswith(identifier + ":"):
            raise ValueError("文案 ID 必须以包 ID 为前缀")
        fields = []
        for catalog in catalogs:
            if not isinstance(catalog[key], str):
                raise ValueError("文案必须是文本")
            fields.append(
                sorted(
                    (field, format_spec, conversion or "")
                    for _, field, format_spec, conversion in Formatter().parse(
                        catalog[key]
                    )
                    if field is not None
                )
            )
        if fields[0] != fields[1]:
            raise ValueError("文案占位符不一致")
    return catalogs[0]


def validate_text_references(value, texts: dict) -> None:
    """只检查扩展新增文案引用，不把原版待查控制符重新解释。"""
    if isinstance(value, dict):
        for key, child in value.items():
            if key.endswith("text_id") and child not in texts:
                raise ValueError("未知 text_id：" + str(child))
            if key != "metadata":
                validate_text_references(child, texts)
    elif isinstance(value, list):
        for child in value:
            validate_text_references(child, texts)


def validate_event(script: dict, texts: dict, identifiers: dict) -> None:
    # 人工包现阶段只使用已经有严谨参数契约的操作；不放行任意服务名。
    reachable = set()
    pending = [entry["start"] for entry in script["entries"]]
    while pending:
        node = pending.pop()
        if node in reachable:
            continue
        reachable.add(node)
        pending.extend(script["nodes"][node]["successors"])
    if reachable != set(script["nodes"]):
        raise ValueError("人工事件存在不可达节点")

    def visit(value):
        if isinstance(value, dict):
            if "text_id" in value and value["text_id"] not in texts:
                raise ValueError("未知 text_id：" + value["text_id"])
            if "_id" in value and value.get("kind") in SINGULAR.values():
                table = next(t for t, kind in SINGULAR.items() if kind == value["kind"])
                if value["_id"] not in identifiers[table]:
                    raise ValueError("剧情引用悬空实体")
            for key, child in value.items():
                if key != "metadata":
                    visit(child)
        elif isinstance(value, list):
            for child in value:
                visit(child)

    visit(script)
    for node in script["nodes"].values():
        if node["op"] == "call_service":
            # 已有人工事件示例明确的命令；未知服务不靠反射/猜测放行。
            if (node["service"], node["method"]) != ("EconomyService", "add_money"):
                raise ValueError(
                    "未登记脚本服务：" + node["service"] + "." + node["method"]
                )
            Draft202012Validator(
                object_schema(
                    {
                        "delta": {"type": "integer"},
                        "source": {"type": "string", "minLength": 1},
                    }
                )
            ).validate(node["args"])

    def fields(value):
        if isinstance(value, dict):
            for key, child in value.items():
                if key in ("field", "array") or (
                    key == "name" and value.get("kind") == "state"
                ):
                    match = re.fullmatch(
                        r"([A-Za-z]+)\.([a-z_]+)(?:\[(?:[0-9]+|length)\])?", child
                    )
                    if (
                        not match
                        or match[1] not in MODELS
                        or match[2] not in MODELS[match[1]]["fields"]
                    ):
                        raise ValueError("未登记领域字段：" + str(child))
                if key != "metadata":
                    fields(child)
        elif isinstance(value, list):
            for child in value:
                fields(child)

    fields(script)


def build_packs(
    project: Path,
    original: Path,
    research: Path,
    verify: bool,
    repo: Path,
    packs: Path | None = None,
) -> dict:
    source = (packs or repo / "content/packs").resolve()
    registry_file = source / "registry.json"
    registry = (
        read_json(registry_file)
        if registry_file.exists()
        else {"original": {t: [0, 999] for t in TABLES}}
    )
    headers, contents, sources = {}, {}, {"packs/registry.json": sha(encode(registry))}
    for directory in sorted(source.iterdir()) if source.exists() else []:
        if not directory.is_dir():
            continue
        if directory.is_symlink():
            raise ValueError("包源不允许链接")
        package = read_json(directory / "pack.json")
        Draft202012Validator(PACK_SPEC).validate(package)
        if package["id"] != directory.name:
            raise ValueError("包 ID 与目录不符")
        headers[directory.name] = package
        payloads = {}
        for item in package["files"]:
            name = item["path"]
            path = directory / name
            if (
                name in payloads
                or path.resolve() != path
                or sha(path.read_bytes()) != item["sha256"]
            ):
                raise ValueError("包文件重复、链接或 SHA 不符：" + name)
            payloads[name] = read_json(path)
            sources[f"packs/{directory.name}/{name}"] = sha(encode(payloads[name]))
        actual = {
            p.relative_to(directory).as_posix()
            for p in directory.rglob("*")
            if p.is_file()
        }
        if actual != set(payloads) | {"pack.json"}:
            raise ValueError("包文件清单不完整")
        sources[f"packs/{directory.name}/pack.json"] = sha(encode(package))
        contents[directory.name] = payloads
    order = load_order(headers, registry)
    data_dir = project.resolve() / "data"
    tables = {
        name: read_json(data_dir / "tables" / (name + ".json"))["entries"]
        for name in (*TABLES, "trade_regions")
    }
    state = read_json(data_dir / "initial_state.json")
    outputs = {"packs/registry.json": registry}
    original_text_path = data_dir / "text/zh_hans.json"
    texts = (
        read_json(original_text_path).get("entries", {})
        if original_text_path.exists()
        else {}
    )
    original_tables, original_state, original_texts = tables, state, texts
    for identifier in order:
        package, payloads = headers[identifier], contents[identifier]
        # 每个包单独构建可见上下文，不让同级包的排序偶然提供未声明引用。
        visible = {identifier}
        pending = [identifier]
        while pending:
            for dependency in headers[pending.pop()]["requires"]:
                if dependency != "original" and dependency not in visible:
                    visible.add(dependency)
                    pending.append(dependency)
        tables, state = original_tables, original_state
        texts = dict(original_texts)
        for dependency in (p for p in order if p in visible):
            incoming = contents[dependency]
            tables = merge_tables(
                tables,
                {
                    Path(name).stem: doc
                    for name, doc in incoming.items()
                    if name.startswith("tables/")
                },
                headers[dependency],
            )
            state = merge_initial(
                state, incoming.get("initial_state.json", {}), headers[dependency]
            )
            texts.update(text_catalog(incoming, dependency))
        patches = {
            Path(name).stem: doc
            for name, doc in payloads.items()
            if name.startswith("tables/")
        }
        fragment = payloads.get("initial_state.json", {})
        validate_text_references(patches, texts)
        validate_text_references(fragment, texts)
        validate_references(tables, state)
        # 船厂按港口追加，面板借用原版风表列，不能把扩展 ID 当作矩阵偏移。
        ports = {row["id"] for row in state["ports"]}
        original_models = {row["id"] for row in original_tables["ship_types"]}
        new_models = {
            row["id"] for row in patches.get("ship_types", {}).get("entries", [])
        }
        offered = set()
        panel_models = {}
        for offer in package.get("shipyards", []):
            ship, port, panel = (
                offer[k] for k in ("ship_type_id", "port_id", "panel_model_id")
            )
            if (
                ship not in new_models
                or port not in ports
                or panel not in original_models
                or (ship, port) in offered
                or panel_models.setdefault(ship, panel) != panel
            ):
                raise ValueError("船厂追加项无效或重复")
            offered.add((ship, port))
        keys = {row["key"]: row["id"] for table in TABLES for row in tables[table]}
        for name, doc in list(payloads.items()):
            if name.startswith("events/"):
                script = compile_human(doc, keys)
                if not script["script"].startswith(identifier + ":") or any(
                    not e["id"].startswith(identifier + ":") for e in script["entries"]
                ):
                    raise ValueError("剧情 ID 必须属于本包")
                validate_event(
                    script, texts, {t: {r["id"] for r in tables[t]} for t in TABLES}
                )
                payloads[name] = script
        package = copy.deepcopy(package)
        package["files"] = [
            {"path": name, "sha256": sha(encode(doc))}
            for name, doc in sorted(payloads.items())
        ]
        outputs.update(
            {f"packs/{identifier}/{name}": doc for name, doc in payloads.items()}
        )
        outputs[f"packs/{identifier}/pack.json"] = package
    # 全部成功后写出；拒绝覆盖、链接和来源目录重叠。
    for name in outputs:
        target = data_dir / name
        if (
            target.exists()
            or target.resolve() != target
            or any(
                target.is_relative_to(p.resolve())
                for p in (source, original, research)
                if p is not None
            )
        ):
            raise ValueError("包输出覆盖或与来源重叠")
    for name, doc in outputs.items():
        target = data_dir / name
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(encode(doc))
    return {
        "verified": verify,
        "errors": [],
        "exceptions": [],
        "sources": sources,
        "counts": {"packs": len(order), "files": len(outputs)},
    }
