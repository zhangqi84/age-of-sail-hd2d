# 验收：无（规划 C3 统一版式规则：单挑牌桌改走 TextFit；现代化界面）
# 目标（主导 12-07）：100% 下画面不变，小窗、窄窗下不溢出不截断。牌桌按窗口等比缩放（不跟界面倍率），
# 所以按窗口尺寸核。改前盘点（服务器无头探针）：1152×648 下“牌表”钮字号到 16 像素下限后最小高超过设计高，
# 往下撑出窗口约 5 像素；讲解条按文字自然宽度单行撑开，长句会伸出牌桌右缘。
extends GutTest

const SIZES: Array[Vector2i] = [
	Vector2i(1920, 1080),
	Vector2i(1280, 720),
	Vector2i(1152, 648),
	Vector2i(1024, 600),
	Vector2i(1440, 1080),
]
const LONG: String = "对手出了“踹”，你出“格挡”只能挡住一半，还要退一步；下回合先看对手的读招再决定。"
const SHORT: String = "架住了，还把他推了回去。\n架能挡刺，也能挡劈。"

var _window: Vector2i


func before_each() -> void:
	_window = get_tree().root.size


func after_each() -> void:
	get_tree().root.size = _window


func _turn() -> DeckDuelSpec:
	var table: DeckDuelFlow.Table = DeckDuelFlow.Table.new()
	table.catalog = DeckDuelCatalog.load_default()
	table.rng = GameRng.create_ext(5)
	var me: DeckDuelSide = DeckDuelSide.make(table.catalog, 60, 20, 0, 0)
	var foe: DeckDuelSide = DeckDuelSide.make(table.catalog, 60, 10, 0, 0)
	table.game = DeckDuelMatch.new(table.catalog, me, foe)
	table.game.deal(table.rng)
	return DeckDuelFlow.turn_spec(table, &"attack")


func _explain(text: String) -> DeckDuelSpec:
	var table: DeckDuelFlow.Table = DeckDuelTutorial.arranged_table(DeckDuelTutorial.load_script())
	var spec: DeckDuelSpec = DeckDuelFlow.turn_spec(table, &"")
	var none: Array[String] = []
	spec.tutorial = DeckDuelTutorial.step_info(3, 11, "", DeckDuelTutorial.EXPLAIN, text, none)
	return spec


func _board(window: Vector2i, spec: DeckDuelSpec) -> HdDuelDeckBoard:
	get_tree().root.size = window
	var board: HdDuelDeckBoard = HdDuelDeckBoard.new()
	add_child_autofree(board)
	board.show_spec(spec)
	for frame: int in 5:
		await get_tree().process_frame
	return board


func test_table_button_stays_in_window() -> void:
	for window: Vector2i in SIZES:
		var board: HdDuelDeckBoard = await _board(window, _turn())
		var button: Button = board.hand.table_button
		var screen: Rect2 = Rect2(Vector2.ZERO, Vector2(window)).grow(0.5)
		assert_true(button.is_visible_in_tree(), "%s 牌表钮显示着" % window)
		assert_true(
			screen.encloses(button.get_global_rect()),
			"%s 牌表钮 %s 整个在窗口里" % [window, button.get_global_rect()]
		)
		if window == Vector2i(1920, 1080):
			assert_eq(button.position, HdDuelDeckHand.TABLE_SPOT.position, "1080p 位置不变")


func test_explain_bar_wraps_only_when_it_would_spill() -> void:
	for window: Vector2i in SIZES:
		var board: HdDuelDeckBoard = await _board(window, _explain(SHORT))
		var tutorial: HdDuelDeckTutorial = board.tutorial
		var bar: Control = tutorial.get(&"_explain")
		var text: Label = tutorial.get(&"_explain_text")
		assert_eq(text.autowrap_mode, TextServer.AUTOWRAP_OFF, "%s 正式文案放得下：照旧单行按行宽" % window)
		var right: float = (
			board.size.x - (board.size.x - HdDuelDeckBoard.DESIGN.x * board._k()) * 0.5
		)
		assert_lte(bar.get_global_rect().end.x, right + 0.5, "%s 正式文案在牌桌里" % window)
		board.show_spec(_explain(LONG))
		for frame: int in 3:
			await get_tree().process_frame
		assert_eq(text.text, LONG, "%s 文字不改" % window)
		assert_lte(bar.get_global_rect().end.x, right + 0.5, "%s 长句折行，不伸出牌桌右缘" % window)
		assert_true(
			Rect2(Vector2.ZERO, Vector2(window)).encloses(bar.get_global_rect()),
			"%s 讲解条整个在窗口里" % window
		)
