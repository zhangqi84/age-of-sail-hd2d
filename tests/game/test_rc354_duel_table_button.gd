# 需求：REQ-M13-INPUT   验收：无（RC-354／鼠标审计 U2：单挑牌表展开后“牌表”钮仍露在外、可再点收起；画面不变）
# 主导 11-22：U2“牌表展开盖住牌表钮”经核不成立，补回归：展开时钮的矩形与能挡点击的表格（_sheet）不相交，
# 用真实鼠标点击（经视口注入）开、合各一次。
extends GutTest

var _window: Vector2i


func before_each() -> void:
	_window = get_tree().root.size


func after_each() -> void:
	get_tree().root.size = _window


func test_table_button_stays_clickable_1920() -> void:
	await _check(Vector2i(1920, 1080))


func test_table_button_stays_clickable_1280() -> void:
	await _check(Vector2i(1280, 720))


func _check(size: Vector2i) -> void:
	get_tree().root.size = size
	var table: DeckDuelFlow.Table = DeckDuelFlow.Table.new()
	table.catalog = DeckDuelCatalog.load_default()
	table.rng = GameRng.create_ext(5)
	var me: DeckDuelSide = DeckDuelSide.make(table.catalog, 60, 20, 0, 0)
	var foe: DeckDuelSide = DeckDuelSide.make(table.catalog, 60, 10, 0, 0)
	table.game = DeckDuelMatch.new(table.catalog, me, foe)
	table.game.deal(table.rng)
	var board: HdDuelDeckBoard = HdDuelDeckBoard.new()
	add_child_autofree(board)
	board.show_spec(DeckDuelFlow.turn_spec(table, &"attack"))
	await get_tree().process_frame
	await get_tree().process_frame
	var button: Button = board.hand.table_button
	assert_true(button.is_visible_in_tree(), "%s 牌表钮在" % size)
	var sheet_view: HdDuelDeckTable = board.get(&"_table")
	await _click(button.get_global_rect().get_center())
	assert_true(sheet_view.visible, "%s 点钮展开牌表" % size)
	var sheet: Control = sheet_view.get(&"_sheet")
	assert_false(
		sheet.get_global_rect().intersects(button.get_global_rect()), "%s 展开后表格不压牌表钮" % size
	)
	await _click(button.get_global_rect().get_center())
	assert_false(sheet_view.visible, "%s 再点钮收起" % size)


func _click(point: Vector2) -> void:
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	get_viewport().push_input(motion)
	await get_tree().process_frame
	for pressed: bool in [true, false]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		event.position = point
		event.global_position = point
		get_viewport().push_input(event)
		await get_tree().process_frame
