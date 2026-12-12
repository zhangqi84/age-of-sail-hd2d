# #82 中文17690双方7字节装备及1666D人物属性；只读战斗快照。
class_name DuelFighter
extends RefCounted
var person_id: int = -1
var swordplay: int = 0
var battle_level: int = 0
var family: int = 0
var weapon: int = 0
var armor: int = 0
## DEC-DUEL-CARDS §5：参与单挑的装备物品键（玩家为已装备的全部物品，名器表据此生效）。
var item_keys: Array[StringName] = []
