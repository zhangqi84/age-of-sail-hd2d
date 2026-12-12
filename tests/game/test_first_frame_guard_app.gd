# 验收：无（首帧即终值守门：标题、新游戏、海上选项、港内侧栏、海上菜单在晚驱动时序下面板第 0 帧矩形等于第 12 帧）
# 主导 11-27 定：普查（RC-415／421／422／423）后守门先只收当前已是 0 不相等的段落；其余段落随各自修复 PR 自带断言，全部合入后再扩。
# 继承 P0 走查 test_ui_walk_app 的全部用例（键盘、鼠标），挂 FirstFrameCensus 晚驱动；本文件 1920×1080，_1280 文件覆盖 1280×720。
extends "res://tests/game/test_ui_walk_app.gd"

var census: FirstFrameCensus


func window() -> Vector2i:
	return Vector2i(1920, 1080)


func before_each() -> void:
	census = null
	await super.before_each()
	if main != null:
		census = await FirstFrameCensus.attach(self, main, window(), true)


func after_each() -> void:
	if census != null:
		census.finish()
		assert_eq(census.lines, [] as Array[String], "%s 面板第 0 帧即终值" % census.size_label)
		census = null
	await super.after_each()
