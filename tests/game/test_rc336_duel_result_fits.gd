# 需求：单挑终局结果框单独、水平居中、落在下方（定稿 B/17、B/18）、多尺寸自适应   验收：无（RC-336 回归：胜负卡连卷轴底边与火漆整张留在窗口里）
extends GutTest

const SIZES: Array[Vector2i] = [Vector2i(1920, 1080), Vector2i(1280, 720), Vector2i(1152, 648)]

var _window: Vector2i


func before_each() -> void:
	_window = get_tree().root.size


func after_each() -> void:
	get_tree().root.size = _window


func _finished_spec(finished: int) -> DeckDuelSpec:
	var table: DeckDuelFlow.Table = DeckDuelFlow.Table.new()
	table.catalog = DeckDuelCatalog.load_default()
	table.rng = GameRng.create_ext(5)
	var me: DeckDuelSide = DeckDuelSide.make(table.catalog, 60, 20, 0, 0)
	var foe: DeckDuelSide = DeckDuelSide.make(table.catalog, 60, 10, 0, 0)
	table.game = DeckDuelMatch.new(table.catalog, me, foe)
	table.game.deal(table.rng)
	var spec: DeckDuelSpec = DeckDuelFlow.turn_spec(table, &"attack")
	spec.finished = finished
	spec.end_reason = &"rail"
	return spec


func test_result_card_stays_inside_window() -> void:
	for window: Vector2i in SIZES:
		get_tree().root.size = window
		for finished: int in [1, -1]:
			var board: HdDuelDeckBoard = HdDuelDeckBoard.new()
			add_child_autofree(board)
			board.show_spec(_finished_spec(finished))
			for frame: int in 3:
				await get_tree().process_frame
			var card: Rect2 = board._result.get_global_rect()
			var screen: Rect2 = Rect2(Vector2.ZERO, Vector2(window))
			assert_true(board._result.visible, "%s 胜负卡亮着" % window)
			assert_true(screen.encloses(card), "%s 胜负卡 %s 整张在窗口里" % [window, card])
			var middle: float = absf(card.get_center().x - window.x * 0.5)
			assert_lt(middle, 2.0, "%s 胜负卡水平居中" % window)
			# 托盘收起后卷轴落在下方（定稿 B/18），上沿在半屏以下，不压两人身子。
			assert_gt(card.position.y, window.y * 0.5, "%s 胜负卡在下半屏" % window)
			board.free()
