# 验收：无（RC-413 / RCW-0240 界面回归；交易所物价页分类菜单开着时切分类，对白框按新行情一次撑到位）
# 出处：RC18 实机：分类菜单开着时从“烟酒”切到“食品”（反向也有），对白框停在只露指数与表头的高度，价格行要滚动；
# 退一层直接点分类才展开。设施快照不含正文，分类菜单开着换页时快照不变，撑高没重做；行情又是逐字打出来的。
# 修法：换页时（page_changed）本帧末尾按整页最终内容重做一次撑高；打字过程中框高不变。
extends GutTest

const SIZES: Array[Vector2i] = [Vector2i(1920, 1080), Vector2i(1280, 720)]

var canvas: SubViewport
var ui: GameUi
var box: GameTextBox
var coordinator: GameUiCoordinator
var session: GameSession


func after_each() -> void:
	if is_instance_valid(canvas):
		ui.release_for_quit()
		box.release_for_quit()
		canvas.queue_free()
	UiScale.configure(1.0, 100)
	await get_tree().process_frame


func _stage(pixels: Vector2i) -> void:
	canvas = SubViewport.new()
	canvas.size = pixels
	add_child(canvas)
	ui = GameUi.new()
	box = GameTextBox.new()
	coordinator = GameUiCoordinator.new()
	canvas.add_child(ui)
	canvas.add_child(box)
	canvas.add_child(coordinator)
	coordinator.set_process(false)
	var directory: String = CityFixture.package()
	var store: AppSettings = AppSettings.new(MemorySaveBackend.new())
	coordinator.configure(ui, box, store, store.load_settings(), directory, ArtResolver.new())
	UiScale.configure(1.0, 100, Vector2(pixels))
	session = GameSession.new(
		GameData.load_from(directory), GameInteraction.new(ui, box), EventBus.new()
	)
	assert_true(session.reset_title())
	coordinator.attach_session(session)
	session.ctx.services.economy.begin_facility(&"market", 0)
	_present()
	var menu: MenuSpec = MenuSpec.make(&"facility.market")
	for index: int in 4:
		menu.options.append(MenuOption.make(index, TextRef.ui("common.confirm")))
	ui.choose(menu)
	_present()
	for frame: int in 3:
		await get_tree().process_frame


func _present() -> void:
	coordinator.present_facility(session.ctx.services.economy.active_facility())


## 行情页：指数一行、表头，再 rows 行价格（制表符分栏，同交易所行情）。
func _quote(rows: int) -> FormattedText:
	var lines: PackedStringArray = ["食品的价钱是96枚金币。", "商品名\t卖价\t买价\t商品名\t卖价\t买价"]
	for index: int in rows:
		lines.append("货物%d\t%d\t%d\t货物%d\t%d\t%d" % [index, 30 + index, 9, index + 9, 40, 19])
	var text: FormattedText = FormattedText.new()
	text.text = "\n".join(lines)
	return text


func _frame() -> Rect2:
	return ui.facility_view.dialogue.get_global_rect()


## 直接点开：整页打完后设施快照变了、重新交区域（改前也是这个高度）。新搭的场景第一次排版时正文宽度
## 还没随容器排定，先等两帧再重交一次区域，参照值取排定后的高度。
func _settled(text: FormattedText) -> Rect2:
	box._start(text)
	box.tick(60.0)
	for frame: int in 2:
		await get_tree().process_frame
	coordinator._facility_snapshot.clear()
	_present()
	await get_tree().process_frame
	return _frame()


func _check_switch(pixels: Vector2i, before: int, after: int) -> void:
	await _stage(pixels)
	var expected: Rect2 = await _settled(_quote(after))
	assert_gt(expected.size.y, 0.0)
	await _settled(_quote(before))
	# 分类菜单开着时换页：菜单、种类、在说都不变，快照不变，只有换页通知。
	box._start(_quote(after))
	await get_tree().process_frame
	var label: String = "%s 从 %d 行切到 %d 行" % [pixels, before, after]
	assert_eq(_frame(), expected, label + "：换页当帧就按整页定好框")
	var typed: int = 0
	while box._cursor < box._text.text.length():
		box.tick(0.5)
		await get_tree().process_frame
		typed += 1
		assert_eq(_frame(), expected, label + "：打字第 %d 帧框高不变" % typed)
	assert_gt(typed, 2, "前提：逐字打了好几帧")
	coordinator._facility_snapshot.clear()
	_present()
	await get_tree().process_frame
	assert_eq(_frame(), expected, label + "：打完后与直接点开同高")


func test_switch_to_longer_quote_grows_at_once_1920() -> void:
	await _check_switch(SIZES[0], 1, 8)


func test_switch_to_longer_quote_grows_at_once_1280() -> void:
	await _check_switch(SIZES[1], 1, 8)


func test_switch_to_shorter_quote_settles_at_once() -> void:
	for pixels: Vector2i in SIZES:
		await _check_switch(pixels, 8, 2)
		ui.release_for_quit()
		box.release_for_quit()
		canvas.queue_free()
		await get_tree().process_frame


func test_plain_line_keeps_base_height() -> void:
	await _stage(SIZES[0])
	var plain: FormattedText = FormattedText.new()
	plain.text = "欢迎光临，请问需要什么？"
	var base: Rect2 = await _settled(plain)
	assert_eq(ui.facility_view._grown, 0.0, "前提：一句话不撑高")
	await _settled(_quote(8))
	box._start(plain)
	await get_tree().process_frame
	assert_eq(_frame(), base, "从行情换回一句话：当帧回到原高")
