# 验收：无（RC-273、RC-274，来源 RCW-0154、RCW-0155；A2 海上定稿帧 22：天气、对白、短讯同时在场）
# RC-273：海上对白框被挪到上方时，说话人像章伸出框外，压住顶栏的日期与金币。
# RC-274：靠港升级短讯卡横压在右上对白的两行字上。
# 两条的根子都是对白框避船上移；用户 11-12 定海上（HD 通用版式）对白框永远在下方。这里守住结果：
# 船压在框的默认位置上、说话人挂着像章时，像章整块在顶栏下面；右上的短讯卡不压对白框、也不压顶栏。
extends GutTest

const SIZES: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1440)]

var _hud: GameHud
var _box: GameTextBox
var _size: Vector2i


func before_each() -> void:
	_size = get_tree().root.size
	GameInputActions.ensure()


func after_each() -> void:
	_drop()
	get_tree().root.size = _size
	UiScale.configure(1.0, 100)
	await wait_process_frames(1)


func test_medal_stays_below_top_bar_with_ship_under_box() -> void:
	for view: Vector2i in SIZES:
		var rect: Rect2 = await _sea_dialog(view)
		var bar: Rect2 = _hud.top_bar.get_global_rect()
		var k: float = DialogPortraits.medal_scale(Vector2(view))
		var medal: Rect2 = Rect2(
			rect.position + DialogMedallion.CANVAS.position * k, DialogMedallion.CANVAS.size * k
		)
		assert_gt(rect.position.y, view.y * 0.5, "%s：对白框在下半屏 %s" % [view, rect])
		assert_gt(medal.position.y, bar.end.y, "%s：像章 %s 在顶栏 %s 下面" % [view, medal, bar])
		assert_false(medal.intersects(bar), "%s：像章不压顶栏" % view)


func test_notice_cards_clear_sea_dialog_and_top_bar() -> void:
	for view: Vector2i in SIZES:
		var rect: Rect2 = await _sea_dialog(view)
		var bar: Rect2 = _hud.top_bar.get_global_rect()
		var cards: NoticeCards = NoticeCards.new()
		add_child(cards)
		cards.time_scale = 0.0
		cards.box = func() -> Rect2: return rect
		for title: String in ["航海等级提升到 6", "名声 +5"]:
			var note: Dictionary = NoteCardPainter.make(title, [["说明", false]], "fame")
			note.erase("merge")
			cards.push(note)
		await wait_process_frames(1)
		assert_eq(cards.showing().size(), 2, "%s：两张都在" % view)
		for slot: NoticeCards.Slot in cards.slots:
			var card: Rect2 = slot.card.get_global_rect()
			assert_false(card.intersects(rect), "%s：短讯卡 %s 不压对白框 %s" % [view, card, rect])
			assert_false(card.intersects(bar), "%s：短讯卡 %s 不压顶栏" % [view, card])
		cards.free()


## 海上 HD 通用版式下出一页对白：船压在框的默认位置上，左上挂着说话人像章；返回框的屏幕矩形。
func _sea_dialog(view: Vector2i) -> Rect2:
	_drop()
	UiScale.configure(1.0, 100, Vector2(view))
	get_tree().root.size = view
	_hud = GameHud.new()
	add_child(_hud)
	_hud.set_skin(Theme.new(), ArtResolver.new())
	_hud.set_labels(["情报", "人事", "指令", "航海"] as Array[String], true)
	_hud.set_phase(GameFlow.Phase.SEA)
	await wait_process_frames(2)
	_box = GameTextBox.new()
	_box.reserved_rects = _hud.occupied_rects
	add_child(_box)
	await wait_process_frames(1)
	_box.left_clear = DialogMedallion.CANVAS.end.x * DialogPortraits.medal_scale(Vector2(view))
	var text: FormattedText = FormattedText.new()
	text.text = "船长，支付了20枚金币作为大家的工资。"
	_box._start(text)
	await wait_process_frames(3)
	var free_rect: Rect2 = _box._panel.get_global_rect()
	_box.set_avoid_rect(Rect2(free_rect.get_center() - Vector2(32, 32), Vector2(64, 64)))
	await wait_process_frames(2)
	return _box._panel.get_global_rect()


func _drop() -> void:
	if is_instance_valid(_box):
		_box.free()
	if is_instance_valid(_hud):
		_hud.free()
	_box = null
	_hud = null
