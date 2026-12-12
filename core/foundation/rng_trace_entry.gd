# K01 F-2：基础契约 §2；追踪仅记录，不改变随机消费。
class_name RngTraceEntry
extends RefCounted

var source: StringName
var tag: StringName
var bound: int
var before_state: int
var after_state: int
var value: int
