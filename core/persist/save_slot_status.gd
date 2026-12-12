# K14 PS-2：存在性与可读取性分离；损坏数据不伪装成空槽。
class_name SaveSlotStatus
extends RefCounted
var slot: String
var exists: bool = false
var valid: bool = false
var reason: StringName
var info: SaveSlotInfo
