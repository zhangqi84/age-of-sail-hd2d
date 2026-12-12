# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：RC-057（Codex RCW-0009）：单挑状态条显示“交换 7/20 · 动作 2/1 · 伤害 0”等内部编码，玩家看不出是谁、
# 什么招式。改为攻方以哪一招进攻、守方以哪一招应对，命中写伤害、否则写被挡下；招式名与指令按钮同一份原版文字，
# 去掉按钮对齐用的汉字间空格（线 3 复核意见）。
extends GutTest

var service: TextService = TextService.load_from("res://content/text")


## 测试用招式名：按原版按钮文字的样子带对齐空格，攻招 A0–A2、守招 D0–D2 分别写成“攻  零”等。
func _label(ref: TextRef) -> String:
	for index: int in 3:
		if ref.id == StringName("dos-zh:MAIN.EXE:byte:%08X" % DuelFlow.ATTACK_TEXT[index]):
			return "攻  %s" % ["零", "一", "二"][index]
		if ref.id == StringName("dos-zh:MAIN.EXE:byte:%08X" % DuelFlow.DEFENSE_TEXT[index]):
			return "守  %s" % ["零", "一", "二"][index]
	return service.plain(ref)


func test_start_shows_only_both_names() -> void:
	var text: String = service.plain(DuelViewBase.status_start("若昂", "卡特琳娜"))
	assert_eq(text, "若昂 对 卡特琳娜")


func test_hit_names_attacker_defender_moves_and_damage() -> void:
	var names: Array[String] = ["若昂", "卡特琳娜"]
	# 规则侧 1 进攻（选攻招 0），侧 0 防守（选守招 2）。
	var text: String = service.plain(DuelViewBase.status_round(names, 1, [2, 0], 12, _label))
	assert_eq(text, "卡特琳娜 以“攻零”进攻，若昂 以“守二”应对 · 命中，伤害 12")
	for code: String in ["交换", "动作", "/20", "2/0"]:
		assert_false(code in text, "不显示内部编码 %s：%s" % [code, text])


func test_blocked_exchange_says_so_without_damage() -> void:
	var names: Array[String] = ["若昂", "卡特琳娜"]
	var text: String = service.plain(DuelViewBase.status_round(names, 0, [1, 1], 0, _label))
	assert_eq(text, "若昂 以“攻一”进攻，卡特琳娜 以“守一”应对 · 被挡下")


func test_out_of_range_move_falls_back() -> void:
	var names: Array[String] = ["若昂", "卡特琳娜"]
	var text: String = service.plain(DuelViewBase.status_round(names, 0, [7, 1], 0, _label))
	assert_true(text.begins_with("若昂 以“？”进攻"), text)
