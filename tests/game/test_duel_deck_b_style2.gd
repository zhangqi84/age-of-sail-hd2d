# 需求：单挑甲板读招照定稿 B 补样式第二批（用户 11-21：牌表只改摆位等八项）   验收：无（定稿帧 B/07、B/16、B/18 的界面回归，未编验收号）
extends GutTest

var _window: Vector2i


func before_each() -> void:
	_window = get_tree().root.size


func after_each() -> void:
	get_tree().root.size = _window


func _board(size: Vector2i, tutorial: bool = false) -> HdDuelDeckBoard:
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
	var spec: DeckDuelSpec = DeckDuelFlow.turn_spec(table, &"attack")
	if tutorial:
		spec.tutorial = {"table_row": "dodge"}
	board.show_spec(spec)
	await get_tree().process_frame
	await get_tree().process_frame
	return board


## 牌表照用户 11-12 选定的版式乙 b_formal（#1248，主导 11-22 裁定）：1.0 倍、左上 (475, 140) 按比例，
## 打开时收起对手头顶提示牌和左下状态条，关上还原；整组不出画面，下沿不过 FIT_BOTTOM。
func _check_table(size: Vector2i, tutorial: bool) -> void:
	var board: HdDuelDeckBoard = await _board(size, tutorial)
	var status: Control = board.get(&"_status")
	var shown_before: bool = status.visible
	board.call(&"_toggle_table")
	await get_tree().process_frame
	var sheet: HdDuelDeckTable = board.get(&"_table")
	assert_true(sheet.visible)
	var k: float = size.x / 1920.0
	var tag: String = "%s%s" % [size, " 引导" if tutorial else ""]
	assert_almost_eq(sheet.scale.x, 1.0, 0.001, tag + " 不整体缩放（b_formal 1.0 倍）")
	assert_almost_eq(sheet.position.x, HdDuelDeckTable.PANEL_AT.x * k, 1.0, tag + " 左缘照 b_formal")
	assert_almost_eq(sheet.position.y, HdDuelDeckTable.PANEL_AT.y * k, 1.0, tag + " 上沿照 b_formal")
	var group: Rect2 = sheet.group_rect()
	var screen: Rect2 = Rect2(Vector2.ZERO, Vector2(size))
	assert_true(screen.encloses(group), tag + " 连克怕卡整组在画面里")
	assert_lte(group.end.y, HdDuelDeckTable.FIT_BOTTOM * k + 1.0, tag + " 下沿不过 b_formal 下沿")
	for name: StringName in [&"_tell", &"_status"]:
		var part: Control = board.get(name)
		assert_false(part.visible, "%s 牌表打开时收起 %s" % [tag, name])
	var fly: Control = sheet.get(&"_fly")
	var momentum: Control = board.get(&"_enemy_momentum")
	assert_false(fly.get_global_rect().intersects(momentum.get_global_rect()), tag + " 克怕卡不压对手气势")
	board.call(&"_toggle_table")
	await get_tree().process_frame
	assert_false(sheet.visible)
	assert_eq(status.visible, shown_before, tag + " 关上后状态条还原")


func test_table_follows_b_formal_1920() -> void:
	await _check_table(Vector2i(1920, 1080), false)


func test_table_follows_b_formal_1280() -> void:
	await _check_table(Vector2i(1280, 720), false)


func test_tutorial_table_follows_b_formal() -> void:
	await _check_table(Vector2i(1920, 1080), true)


## 第二批 6（用户 11-21；主导 11-23 定顺序）：终局牌不与站立者整身矩形相交，倒地者至多被遮到脚。
## 人物矩形是示意值（1920 设计坐标），用来覆盖①②③各分支；实机按动作各帧并集取，见 Hd2dDuelView._fighter_rects。
func _end_spot(lying: Rect2, standing: Rect2) -> Rect2:
	var board: HdDuelDeckBoard = await _board(Vector2i(1920, 1080))
	var plate: HdDuelDeckSettle = board.plate
	var bodies: Array[Rect2] = [lying, standing]
	plate.avoid = func() -> Array[Rect2]: return bodies
	var group: Rect2 = HdDuelDeckEndArt.GROUP
	var moved: Rect2 = Rect2(plate.end_spot(group, Vector2.ZERO, 1.0), group.size)
	assert_false(moved.intersects(standing), "终局牌不与站立者矩形相交")
	var cover: Rect2 = moved.intersection(lying)
	assert_lte(cover.size.x, lying.size.x * HdDuelDeckSettle.FEET, "倒地者至多被遮到脚")
	assert_true(Rect2(0, 0, 1920, 1080).encloses(moved), "不出画面")
	return moved


func test_end_plaque_lose_frame_clears_standing_winner() -> void:
	var moved: Rect2 = await _end_spot(Rect2(230, 640, 375, 95), Rect2(1470, 310, 160, 350))
	assert_gt(moved.position.y, HdDuelDeckEndArt.GROUP.position.y, "空隙放不下、外侧出界：整组下移")


func test_end_plaque_win_frame_clears_standing_hero() -> void:
	await _end_spot(Rect2(1150, 610, 520, 125), Rect2(310, 330, 180, 330))


func test_end_plaque_centers_in_wide_gap() -> void:
	var lying: Rect2 = Rect2(150, 650, 350, 80)
	var standing: Rect2 = Rect2(1530, 300, 160, 360)
	var moved: Rect2 = await _end_spot(lying, standing)
	var middle: float = (lying.end.x + standing.position.x) * 0.5
	assert_almost_eq(moved.get_center().x, middle, 1.0, "空隙放得下就居中放进去")
	assert_eq(moved.position.y, HdDuelDeckEndArt.GROUP.position.y, "放进空隙不下移")


func test_end_plaque_stays_when_clear() -> void:
	var board: HdDuelDeckBoard = await _board(Vector2i(1920, 1080))
	var far: Array[Rect2] = [Rect2(0, 655, 300, 80), Rect2(1600, 300, 160, 340)]
	board.plate.avoid = func() -> Array[Rect2]: return far
	var group: Rect2 = HdDuelDeckEndArt.GROUP
	assert_eq(board.plate.end_spot(group, Vector2.ZERO, 1.0), group.position, "不压人时原位不动")


## 第二批 8（主导选 a）：提示牌为让开已出那行被挪开时，底边尖角跟着对手的头。
func test_tell_tail_follows_enemy_head() -> void:
	var tell: PanelContainer = PanelContainer.new()
	var style: HdDuelDeckNine = HdDuelDeckNine.new()
	tell.add_theme_stylebox_override(&"panel", style)
	add_child_autofree(tell)
	tell.size = Vector2(260, 80)
	var bodies: Array[Rect2] = [Rect2(300, 360, 180, 420), Rect2(1410, 300, 220, 460)]
	HdDuelDeckFrame.aim_tell(tell, bodies, Vector2(1500, 200), Vector2.ZERO, 1.0)
	var row: Rect2 = HdDuelDeckSettle.ROW
	assert_false(tell.get_rect().intersects(row), "提示牌仍让开已出那行")
	var tip: float = tell.position.x + tell.size.x * style.pin_at
	var head: float = bodies[1].get_center().x
	if head <= tell.get_rect().end.x:
		assert_almost_eq(tip, head, 0.5, "尖角对准对手头")
	else:
		assert_almost_eq(style.pin_at, 1.0, 0.001, "头在牌外时尖角贴到靠头那一侧")
	var near: Array[Rect2] = [Rect2(300, 360, 180, 420), Rect2(900, 400, 220, 460)]
	HdDuelDeckFrame.aim_tell(tell, near, Vector2(1000, 200), Vector2.ZERO, 1.0)
	assert_almost_eq(style.pin_at, 0.5, 0.001, "没被挪开时尖角在正中")


## 第二批 1（主导 11-21）：对手大牌背扇形＋右侧“已出”木框；张数多时收紧，不出界、不压气势飘带，两样不叠。
func test_enemy_fan_and_used_frame() -> void:
	for count: int in [1, 4, 10, 16]:
		var board: HdDuelDeckBoard = await _board(Vector2i(1920, 1080))
		board.set(&"_enemy_count", count)
		board.call(&"_lay_backs")
		var backs: Node = board.get(&"_enemy_backs")
		var title: Label = board.get(&"_used_title")
		var momentum: Control = board.get(&"_enemy_momentum")
		var frame: Rect2 = title.get_global_rect()
		assert_eq(frame, HdDuelDeckFoe.USED, "已出木框照定稿 1:1 摆")
		assert_true(title.visible, "出牌时已出框常显")
		for child: Node in backs.get_children():
			var back: Control = child as Control
			var rect: Rect2 = back.get_global_rect()
			var tag: String = "%d 张" % count
			assert_lt(rect.end.x, HdDuelDeckBoard.USED_AT.x, tag + " 牌背（含倾角）不进已出框")
			assert_gte(rect.position.x, HdDuelDeckFoe.AREA.position.x, tag + " 牌背（含倾角）不出右上那块")
			assert_false(rect.intersects(momentum.get_global_rect()), tag + " 不压气势飘带")
			assert_gte(rect.position.y, HdDuelDeckFrame.BAND.end.y, tag + " 在顶栏横带之下")
	for index: int in 2:
		var mini: Rect2 = Rect2(HdDuelDeckFoe.used_spot(index), HdDuelDeckBoard.MINI_SIZE)
		var inner: Rect2 = HdDuelDeckFoe.USED.grow_individual(
			-24, -HdDuelDeckFoe.USED_BAND, -24, -14
		)
		assert_true(inner.encloses(mini), "第 %d 张已出小牌在框内、标题横带之下" % index)


## 第二批 7（主导 11-21）：出牌木牌钮与取消小木牌两钮不叠，合起来收在 ±PLANK_HALF 内（邻牌按它让开）。
func test_plank_buttons_fit_half_width() -> void:
	var play: Rect2 = HdDuelDeckHand.PLAY_AT
	var cancel: Rect2 = HdDuelDeckHand.PLAY_CANCEL_AT
	assert_false(play.intersects(cancel), "出牌与取消不叠")
	for rect: Rect2 in [play, cancel]:
		assert_gte(rect.position.x, -HdDuelDeckHand.PLANK_HALF)
		assert_lte(rect.end.x, HdDuelDeckHand.PLANK_HALF)
	assert_almost_eq(play.size.y / 90.0, HdDuelDeckHand.PLANK, 0.02, "出牌钮按切图比例缩")
	assert_lte((play.position.y + play.size.y) + 1012.0, 1080.0, "不出画面下沿")


## 主导 11-23（线 2 实拍第 1 项）：开局亮牌底部的洗牌提示对齐状态条约 26 字号，奶油色字加深描边，不垫底。
func test_shuffle_hint_size_and_outline() -> void:
	for size: Vector2i in [Vector2i(1920, 1080), Vector2i(1280, 720)]:
		var board: HdDuelDeckBoard = await _board(size)
		var catalog: DeckDuelCatalog = DeckDuelCatalog.load_default()
		var deck: Array = catalog.deck()
		board.pool.show_deck(deck, catalog, "hint")
		await get_tree().process_frame
		var hint: Label = board.pool.hint
		var k: float = size.x / 1920.0
		var points: int = hint.get_theme_font_size(&"font_size")
		assert_gte(points, roundi(HdDuelDeckPool.HINT_PT * k), "%s 提示字号不小于 26·k" % size)
		assert_gte(points, HdDuelDeckBoard.MIN_FONT, "%s 不小于最小字号" % size)
		assert_eq(hint.get_theme_color(&"font_color"), HdDuelDeckBoard.INK, "奶油色字")
		assert_eq(hint.get_theme_color(&"font_outline_color"), HdDuelDeckBoard.DARK_INK, "深色描边")
		assert_true(hint.get_rect().end.y <= float(size.y), "%s 提示不出画面" % size)
