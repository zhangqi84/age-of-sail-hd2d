# K09 人物年结；内容包扩展人物沿用同一规则（#144 R9）。
class_name PersonAgingRules
extends RefCounted


## 中文 MAIN.EXE SHA5854c3fc…：1B326 年结，1B34D inc byte [di+2Ah]。
## 原版步长32h、78h条且不过滤；现代集合按实际数量遍历，BYTE255回绕为0。
static func yearly(persons: Array[Person]) -> void:
	for person: Person in persons:
		person.age = IntOps.u8(person.age + 1)
