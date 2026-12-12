"""按源文件收口色表绑定；保留逐资源 ID，不将结构覆盖视为上色完成。"""


def palette_audit(views: list[dict]) -> list[dict]:
    families = {}
    for view in views:
        source = view["source"]
        family = families.setdefault(
            source["file"],
            {
                "file": source["file"],
                "source_sha256": source["sha256"],
                "resource_ids": [],
                "bindings": {},
                "unbound_resource_ids": [],
            },
        )
        if family["source_sha256"] != source["sha256"]:
            raise ValueError("同族源文件SHA冲突")
        family["resource_ids"].append(view["id"])
        palette = view.get("palette_id")
        if palette is None:
            family["unbound_resource_ids"].append(view["id"])
        else:
            family["bindings"].setdefault(palette, []).append(view["id"])
    rows = []
    for name in sorted(families):
        family = families[name]
        bindings = family["bindings"]
        family["bindings"] = [
            {"palette_id": palette, "resource_ids": sorted(ids)}
            for palette, ids in sorted(bindings.items())
        ]
        family["resource_ids"].sort()
        family["unbound_resource_ids"].sort()
        family["status"] = (
            "bound"
            if not family["unbound_resource_ids"]
            else "partially_bound"
            if bindings
            else "palette_required"
        )
        rows.append(family)
    return rows
