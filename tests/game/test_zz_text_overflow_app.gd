# 验收：无（C3 文字溢出探针，主导 12-07 派单；平时记待定，不跑走查）
# 继承 P0 走查 test_ui_walk_app.gd 的键盘用例，挂 TextOverflowCensus：每个停顿点量可见文字控件放不放得下。
# 要跑时在树里放未入库的 tests/support/text_overflow.cfg（一行“宽x高@倍率”，取第一行），
# 服务器 rgut --only test_zz_text_overflow_app；结果是 GUT 输出里 TOF| 开头的行。鼠标用例与键盘走的界面相同，这里不跑。
extends "res://tests/game/test_ui_walk_app.gd"

var census: TextOverflowCensus


func before_each() -> void:
	census = null
	var configs: Array[Array] = TextOverflowCensus.configs()
	if configs.is_empty():
		return
	await super.before_each()
	if main != null:
		var window: Vector2i = configs[0][0]
		var percent: int = configs[0][1]
		census = await TextOverflowCensus.attach(self, main, window, percent)


func after_each() -> void:
	if census != null:
		census.finish()
		census = null
	await super.after_each()


func test_title_by_keyboard() -> void:
	if census == null:
		pending("探针未开（没有 text_overflow.cfg）")
		return
	await super.test_title_by_keyboard()


func test_title_by_mouse() -> void:
	pending("探针只走键盘")


func test_new_game_by_keyboard() -> void:
	if census == null:
		pending("探针未开（没有 text_overflow.cfg）")
		return
	await super.test_new_game_by_keyboard()


func test_new_game_by_mouse() -> void:
	pending("探针只走键盘")


func test_sea_options_by_keyboard() -> void:
	if census == null:
		pending("探针未开（没有 text_overflow.cfg）")
		return
	await super.test_sea_options_by_keyboard()


func test_sea_options_by_mouse() -> void:
	pending("探针只走键盘")


func test_city_sidebar_by_keyboard() -> void:
	if census == null:
		pending("探针未开（没有 text_overflow.cfg）")
		return
	await super.test_city_sidebar_by_keyboard()


func test_city_sidebar_by_mouse() -> void:
	pending("探针只走键盘")


func test_sea_menu_by_keyboard() -> void:
	if census == null:
		pending("探针未开（没有 text_overflow.cfg）")
		return
	await super.test_sea_menu_by_keyboard()


func test_sea_menu_by_mouse() -> void:
	pending("探针只走键盘")
