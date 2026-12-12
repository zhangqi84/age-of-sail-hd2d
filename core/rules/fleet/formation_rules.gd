# #317 中文25563/2571B：港内队形变更的剩余列表与逐位交换计划。
# 槽号为当前槽0..9；交换与压缩由ShipSlotRules执行（255E9/25668）。
class_name FormationRules
extends RefCounted


## 25563：原顺序去掉已选项，保持原顺序。
static func remaining(original: Array[int], picked: Array[int]) -> Array[int]:
	var result: Array[int] = []
	for slot: int in original:
		if not picked.has(slot):
			result.append(slot)
	return result


## 2571B：逐位置i，picked[i]与original[i]不同则交换两槽，再把picked中指向original[i]的项
## 改指picked[i]。返回依次执行的交换对；找不到指向项时原版不改picked。
static func swap_plan(original: Array[int], picked: Array[int]) -> Array[Vector2i]:
	var wanted: Array[int] = picked.duplicate()
	var plan: Array[Vector2i] = []
	for index: int in mini(original.size(), wanted.size()):
		var current: int = original[index]
		var target: int = wanted[index]
		if target == current:
			continue
		plan.append(Vector2i(current, target))
		var pointer: int = wanted.find(current)
		if pointer < 0:
			continue
		wanted[pointer] = target
		wanted[index] = current
	return plan
