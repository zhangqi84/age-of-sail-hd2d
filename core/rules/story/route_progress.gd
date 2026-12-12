# ST6临时只读投影，不写入存档。
class_name RouteProgress
extends RefCounted
var hero_id: int = -1
var chapter: int = 0
var section: int = 0
var ending_node: String = ""
var ending_kind: int = -1
var at_ending_node: bool = false
