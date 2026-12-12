# DEC-DUEL-CARDS 重做稿：交锋中一方的状态（玩家与对手同一套）。只活于本次单挑，不进存档。
class_name DuelClashSide
extends RefCounted

## 交锋中的位置：0 玩家方、1 对手方（结算明细的 actor / target 用）。
var index: int = 0
var person_key: StringName = &""
var swordplay: int = 0
var level: int = 0
var family: int = 0
var weapon: int = 0
var armor: int = 0
var personality: StringName = DuelClashCatalog.BALANCED
## 名器、主角被动、BOSS 被动合并后的效果。
var fx: Dictionary = {}
var hp: int = 0
## 回合格挡（护具自带、骑士之盾等，整回合有效）与交锋格挡（守招给的，只在本次交锋有效）。
var block: int = 0
var clash_block: int = 0
var strength: int = 0
var strength_temp: int = 0
var weak: int = 0
var vulnerable: int = 0
var energy: int = 0
var deck: Array[StringName] = []
var draw: Array[StringName] = []
var hand: Array[StringName] = []
var discard: Array[StringName] = []
## 奥义打出后移出本局。
var exhausted: Array[StringName] = []
var priority: bool = false
var riposte: int = 0
var evade: bool = false
var keep_block: bool = false
var thorns_round: int = 0
var double_pending: bool = false
var double_active: bool = false
var reveal: bool = false
## 推演：已猜、猜的类别（攻、守、技或 PASS 不出）；本回合猜中过；被猜中（本次交锋伤害与格挡减半）。
var predict: bool = false
var predict_kind: StringName = DuelClashCatalog.ATTACK
var predicted_hit: bool = false
var blunted: bool = false
var negate_round: bool = false
var lucky_used: bool = false
var desperate_done: bool = false
## 对手 AI 的“不重复”：上回合与本回合各次交锋出的牌。
var last_round: Array[StringName] = []
var this_round: Array[StringName] = []


func int_fx(key: String) -> int:
	var value: int = fx.get(key, 0)
	return value


func bool_fx(key: String) -> bool:
	var value: bool = fx.get(key, false)
	return value


func merge_fx(source: Dictionary) -> void:
	for field: String in source:
		fx[field] = source[field]
