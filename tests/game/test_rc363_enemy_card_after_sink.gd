# 需求：HD-2D 海战面板敌舰栏（ui-hd2d.md §6.8）   验收：无（RC-363 回归，RCW-0218）
# 出处：RC15 官方构造海战 6 号档，我方一炮击沉最近的着火敌舰，升级对白期间右下敌舰栏显示“敌舰 海卢梅思二”和若昂像章：
# 炮击后敌舰栏在显示中的船里找被打的船，沉船已不在其中，就退回成开炮的我舰。改为按开炮方判断。
extends GutTest


func _unit(uid: int) -> BattleUnit:
	var unit: BattleUnit = BattleUnit.new()
	unit.ship_uid = uid
	return unit


## 我方的船号小于 100（测试约定）。
func _is_ally(unit: BattleUnit) -> bool:
	return unit.ship_uid < 100


func test_own_shot_that_sinks_target_never_shows_own_ship() -> void:
	var shown: Array[BattleUnit] = [_unit(1), _unit(102)]  # 被击沉的 101 已不在显示中
	var uid: int = Hd2dBattleTargetPick.enemy_side_uid(1, 101, shown, _is_ally)
	assert_eq(uid, 101, "我方开炮击沉敌船：敌舰栏仍指向被打的那条（已移除则收起），不换成我舰")
	assert_ne(uid, 1)


func test_own_shot_shows_target() -> void:
	var shown: Array[BattleUnit] = [_unit(1), _unit(101), _unit(102)]
	assert_eq(Hd2dBattleTargetPick.enemy_side_uid(1, 102, shown, _is_ally), 102)


func test_enemy_shot_shows_attacker() -> void:
	var shown: Array[BattleUnit] = [_unit(1), _unit(101)]
	assert_eq(Hd2dBattleTargetPick.enemy_side_uid(101, 1, shown, _is_ally), 101, "我方挨打时显示开炮的敌船")
