# K13 AP-1：后续领域模块补充约束；当前仅提供强类型交互边界。
class_name BattleInputSpec
extends RefCounted
var id: StringName
var options: Array[MenuOption] = []

# #133批准6225286566：仅输入上下文，不改变options或规则。-1表示未绑定。
var unit_uid: int = -1
