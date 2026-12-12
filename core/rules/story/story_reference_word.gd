# #252 中文MAIN 3717F..3718D、3815D..382C1；SHA见codex-r2-story.md。
# 仅投影旧脚本把引用直接当WORD比较的数值身份；绝不以该数值访问内存或实体字段。
class_name StoryReferenceWord
extends RefCounted

# 原版人物基础能力视图：DS12B6h + 32h*原ID + 对应字节。
# 只覆盖本批已核同族字段；其他视图/扩展人物保留既有诊断。
const FIRST_WORDS: Dictionary[String, int] = {
	"Person.leadership": 0x12d2,
	"Person.seamanship": 0x12d3,
	"Person.knowledge": 0x12d4,
	"Person.intuition": 0x12d5,
	"Person.courage": 0x12d6,
	"Person.swordplay": 0x12d7,
	"Person.charm": 0x12d8,
	"Person.luck": 0x12d9,
}


static func value(reference: Dictionary) -> int:
	var entity: Dictionary = reference.get("entity", {})
	var id: int = entity.get("id", -1)
	if entity.get("kind") != "person" or entity.get("identity") != "id" or id < 0 or id >= 120:
		return -1  # 原身份域，不是现代实体数量上限。
	var view: Dictionary = reference.get("view", {})
	var parts: Array = view.get("parts", [])
	if parts.size() != 1:
		return -1
	var part: Dictionary = parts[0]
	var field: String = part.get("field", "")
	if not FIRST_WORDS.has(field):
		return -1
	return IntOps.u16(FIRST_WORDS[field] + 0x32 * id)
