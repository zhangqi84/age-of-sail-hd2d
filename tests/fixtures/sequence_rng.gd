# 流程随机合同夹具：显式给定结果，记录边界和标签；不使用真实种子耦合期望。
class_name TestSequenceRng
extends GameRng

var values: Array[int] = []
var bounds: Array[int] = []
var tags: Array[StringName] = []


func _init(sequence: Array[int]) -> void:
	values = sequence.duplicate()


func roll(bound: int, tag: StringName) -> int:
	bounds.append(bound)
	tags.append(tag)
	return values.pop_front() if not values.is_empty() else 0
