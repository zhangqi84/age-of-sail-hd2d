# C2 第 3 组：海战用例的真实输入助手。不直接发 hud.command 或 view.picked，
# 改为点指令按钮、按真实按键、点地图格子，走玩家同一条输入路径。
class_name BattleInput
extends RefCounted


## 点海战指令面板里动作为 action 的按钮（按面板当前菜单找行）。
static func press_action(test: GutTest, hud: HdBattleHud, action: StringName) -> void:
	await test.get_tree().process_frame
	var options: Array[CombatHudOption] = hud.state.menu.options if hud.state.menu != null else []
	var index: int = -1
	for row: int in options.size():
		if options[row].action == action:
			index = row
			break
	test.assert_gt(index, -1, "指令面板里有“%s”" % action)
	if index < 0 or index >= hud.buttons.size():
		return
	await RealInput.press(test, hud.buttons[index])


## 真实按一下键（按下、松开），等两帧。确认键在选格模式下即“选定光标格”，取消键即“取消”。
static func key(test: GutTest, code: Key) -> void:
	for down: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		Input.parse_input_event(event)
		await test.get_tree().process_frame
	await test.get_tree().process_frame


## 真实左键点地图上的格子。
static func click_cell(test: GutTest, view: Hd2dBattleView, cell: Vector2i) -> void:
	await RealInput.click(test.get_tree(), test.get_viewport(), view.cell_screen_position(cell))
