"""#58 航速表：#60 comment6201057722 中文版静态补证批准。"""

from .evidence import Evidence, destination, json_bytes
from .sources import sha

MAIN_SHA = "5854c3fc79c53e7cdb7c6ed70ed5eb01d251786a886060c6846d468453a499bc"


def navigation(main: bytes) -> dict:
    if sha(main) != MAIN_SHA:
        raise ValueError("航速MAIN版本不符")
    if main[0x1FF2B:0x1FF2E] != bytes.fromhex("05d806"):
        raise ValueError("航速表消费指令不符")
    values = list(main[0x3DA28:0x3DA81])
    if len(values) != 89:
        raise ValueError("航速表截断")
    return {
        "schema": "navigation",
        "schema_version": 1,
        "wind_table": values[:64],
        "panel_wind_read_domain": values,
    }


def build_navigation(project, original, research, repo) -> dict:
    evidence = Evidence(original, research, repo)
    result = navigation(evidence.source("MAIN.EXE"))
    protected = tuple(p for p in (original, research) if p is not None)
    destination(project, "data/tables/navigation.json", protected).write_bytes(
        json_bytes(result)
    )
    return evidence.used
