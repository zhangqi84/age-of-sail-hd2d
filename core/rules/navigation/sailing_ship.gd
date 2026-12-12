# K07规则输入投影；只保存本次计算需要的值，不复制或持久化实体。
class_name SailingShip
extends RefCounted
var ship_uid: int = -1
var crew: int = 0
var navigation_percent: int = 0
var minimum_crew: int = 0
var load: int = 0
var capacity: int = 0
var power: int = 0
var tacking: int = 0
var nav_level: int = 0
var seamanship: int = 0
var wind_floor_disabled: bool = false
var coefficient: int = -1


func valid() -> bool:
	return minimum_crew > 0 and capacity > 0 and coefficient >= 0
