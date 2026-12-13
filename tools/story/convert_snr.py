"""#16：独立 SNR 转换入口和内容流水线步骤。"""

import argparse
import json
import sys
from pathlib import Path

if not __package__:
    sys.path.insert(0, str(Path(__file__).resolve().parents[2]))

from tools.content.evidence import Evidence, destination, json_bytes
from tools.story.compiler import compile_inventory
from tools.story.inventory import inspect_sources
from tools.story.schema import validate_script
from tools.story.stage_tables import build_stage
from tools.story.verify import verify_research


REPO = Path(__file__).resolve().parents[2]


def colony_names(raw: bytes, texts: dict) -> list[dict]:
    """fixed177-colony-record：格式偏移止于离线，运行期只得到ID→text_id。"""
    if len(raw) % 177:
        raise ValueError("殖民记录长度不是177的整数倍")
    rows = []
    for identifier in range(len(raw) // 177):
        key = f"dos-zh:COLONY.DAT:byte:{identifier * 177:08X}"
        description = f"dos-zh:COLONY.DAT:byte:{identifier * 177 + 16:08X}"
        if key not in texts:
            raise ValueError("缺少殖民名称文本：" + key)
        if description not in texts:
            raise ValueError("缺少殖民说明文本：" + description)
        rows.append(
            {"id": identifier, "text_id": key, "description_text_id": description}
        )
    return rows


def build_story(
    project: Path, original: Path, research: Path | None, verify: bool, repo: Path
) -> dict:
    evidence = Evidence(original, research, repo)
    text_path = project / "data/text/zh_hant_original.json"
    texts = json.loads(text_path.read_text(encoding="utf-8"))["entries"]
    inventory = inspect_sources(evidence, set(texts))
    scripts, audit = compile_inventory(inventory)
    errors = list(audit["errors"])
    if verify and research is not None:
        errors.extend(
            verify_research(
                evidence,
                inventory["nodes"],
                inventory["entries"],
                inventory["bindings"],
            )
        )
    # 使用过的字段/流程语义合同也纳入最终 data_version 来源链（仅研究模式）。
    if research is not None:
        for relative in (
            "story-code-contract/dos-v1/families/dispatch/contracts.json",
            "story-code-contract/dos-v1/families/binding/opcode-native-evidence.json",
            "story-code-contract/dos-v1/families/binding/binding-validity-ledger.json",
            "story-code-contract/dos-v1/families/tasks/shared-mechanisms.json",
            "state-catalog/dos-v5/fields/units.json",
            "story-code-contract/callee-reconciliation/operations.json",
            "people-fleet/dos-v1/families/people/contracts.json",
            "people-fleet/dos-v1/families/ships/contracts.json",
        ):
            evidence.document(relative)
    exceptions = []
    for script in scripts.values():
        validate_script(script)
        for identifier, node in script["nodes"].items():
            if node.get("semantics") == "needs-research":
                exceptions.append({"id": identifier, "reason": node["diagnostic"]})
            if node["op"] == "select_array_element":
                exceptions.append(
                    {
                        "id": identifier,
                        "reason": "跨入口数组输入按整数/实际边界检查；完整历史别名闭包未声称完成",
                    }
                )
    result = {
        "verified": verify and not errors,
        "counts": inventory["counts"],
        "errors": errors,
        "exceptions": exceptions,
        "sources": evidence.used,
        "colony_names": colony_names(evidence.source("COLONY.DAT"), texts),
        "scripts": [
            {"id": name, "path": f"events/{name}.json", "hero_id": int(name[3:]) - 1}
            for name in sorted(scripts)
        ],
        "unreachable_nodes": inventory["unreachable_nodes"],
        "unvisited_spans": inventory["unvisited_spans"],
        "field_audit": audit["counts"],
        "array_selection_nodes": len(audit["array_lowerings"]),
        "read_mask_proofs": audit["read_mask_proofs"],
        "limitations": [
            "静态转换/可达性不是正常游戏流程验收；事件执行器属于后续 ST-2/ST-3",
            "location_bridge_semantic_warning 是一条83字符说明，不是83个节点",
            "原生命令完整领域副作用、历史别名闭包和共享文本生命周期由后续模块复核",
        ],
    }
    # C4：说话人表随剧本一起进数据目录，核心 StageResolver 只读这一份。
    result["stage"] = "events/stage.json"
    if not errors:
        protected = tuple(p for p in (original, research) if p is not None)
        destination(project, "data/events/stage.json", protected).write_bytes(
            json_bytes(build_stage(repo))
        )
        for name, script in scripts.items():
            destination(project, f"data/events/{name}.json", protected).write_bytes(
                json_bytes(script)
            )
        destination(project, "data/events/index.json", protected).write_bytes(
            json_bytes(result)
        )
        destination(project, "build/story-field-audit.json", protected).write_bytes(
            json_bytes(audit)
        )
    return result


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("project", "original", "research"):
        parser.add_argument("--" + name, required=True, type=Path)
    parser.add_argument("--verify", action="store_true")
    args = parser.parse_args()
    report = build_story(args.project, args.original, args.research, args.verify, REPO)
    print(json.dumps(report, ensure_ascii=False, indent=2))
    return int(bool(report["errors"]))


if __name__ == "__main__":
    raise SystemExit(main())
