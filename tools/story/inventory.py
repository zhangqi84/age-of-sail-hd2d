"""从经 SHA 锁定的 DAT/MES 提取事实；不从研究清单复制节点。"""

import re

from tools.content.evidence import Evidence
from .decode import decode_script, reachable
from .fields import translate_bindings
from .verify import text_ids


TEXT_ROLES = {
    "c8": "format_and_display",
    "c9": "choice_lines",
    "d4": "format_buffer_only",
    "fa": "format_ship_name_and_activate_reserved_ship",
}


def inspect_sources(evidence: Evidence, available_text_ids: set[str]) -> dict:
    scripts, nodes, entries, bindings, errors, unvisited = [], [], [], [], [], []
    owners = {}
    names = sorted(
        name for name in evidence.original_hashes if re.fullmatch(r"SNR\d+\.DAT", name)
    )
    if not names:
        raise ValueError("输入清单中没有 SNR 脚本")
    chapter_count, section_count, reference_count = 0, 0, 0
    for name in names:
        number = int(name[3:-4])
        scope = "public" if number == 0 else "personal"
        script = decode_script(evidence.source(name), name)
        mes_name = name[:-4] + ".MES"
        texts = text_ids(evidence.source(mes_name), mes_name)
        chapter_count += script["chapters"]
        scripts.append(script)
        for section in script["sections"]:
            section_count += 1
            base = section["source_offset"]
            for node in section["nodes"]:
                node["node_id"] = (
                    f"dos-zh:{name}:instruction:{node['source_offset']:08X}"
                )
                node["text_ref"] = None
                if "text_index" in node:
                    index = node["text_index"]
                    reference_count += 1
                    if index >= len(texts) or texts[index] not in available_text_ids:
                        errors.append(
                            {
                                "id": node["node_id"],
                                "reason": "文本引用缺少已有文案条目",
                            }
                        )
                    else:
                        node["text_ref"] = {
                            "script": number,
                            "chapter": section["chapter"],
                            "section": section["section"],
                            "script_offset": node["source_offset"],
                            "raw_hex": node["raw_hex"],
                            "entry_index": index,
                            "role": TEXT_ROLES[node["opcode"]],
                            "text_id": texts[index],
                            "MES_offset": int(texts[index].rsplit(":", 1)[1], 16),
                        }
                raw = bytes.fromhex(node["raw_hex"])
                if node["opcode"] in ("d0", "dc"):
                    bindings.append(
                        {
                            "binding_id": node["node_id"] + ":binding",
                            "bank": scope,
                            "slot": raw[1],
                            "type": raw[2],
                        }
                    )
                nodes.append(node)
            for entry in section["entries"]:
                entry["entry_id"] = f"dos-zh:{name}:event:{entry['source_offset']:08X}"
                entry["scope"] = scope
                entries.append(entry)
                for pc in reachable(section["nodes"], [entry["target"] - base]):
                    identifier = f"dos-zh:{name}:instruction:{base + pc:08X}"
                    owners.setdefault(identifier, []).append(entry["entry_id"])
            for span in section["unvisited_spans"]:
                unvisited.append(
                    {
                        "source": name,
                        "span": span,
                        "reason": "入口静态后继未覆盖的原始字节；不猜为有效指令",
                    }
                )
    translated, failed = translate_bindings(nodes)
    errors.extend(failed)
    return {
        "scripts": scripts,
        "nodes": nodes,
        "entries": entries,
        "bindings": bindings,
        "binding_views": translated,
        "errors": errors,
        "owners": owners,
        "unvisited_spans": unvisited,
        "unreachable_nodes": [
            node["node_id"] for node in nodes if node["node_id"] not in owners
        ],
        "counts": {
            "scripts": len(scripts),
            "chapters": chapter_count,
            "sections": section_count,
            "entries": len(entries),
            "nodes": len(nodes),
            "bindings": len(bindings),
            "text_references": reference_count,
        },
    }
