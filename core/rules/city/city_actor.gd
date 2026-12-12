# CT-3临时人物，不进入GameState。槽顺序是原B469更新顺序。
class_name CityActor
extends RefCounted
var slot: int = -1
var type: int = -1
var direction: int = 2
var position: Vector2i
var frame: int = 0


func selector() -> int:
	return 7 if slot >= 4 and type == 2 else slot + 1
