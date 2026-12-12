# #72 / 中文97E0+side*8：四侧描述符，units保存旗舰重排后的链。
class_name BattleSide
extends RefCounted

var index: int = 0
var fleet_uid: int = -1
var admiral_id: int = -1
var is_player: bool = false
var world_position: Vector2i = Vector2i.ZERO
var heading: int = 0
var units: Array[BattleUnit] = []
