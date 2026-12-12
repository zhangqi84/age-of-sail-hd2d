# 需求：单挑洗牌演出（local/duel-shuffle-storyboard/README.md，主导 11-23 裁定）   验收：无（演出时序与摆位的回归）
# 出处：分镜 2.1 的 d 洗牌原来两半只错开 ±78、每张落牌隔 0.006 秒，实拍只看到一摞牌（线 2 差异表第 03 项）。
# 改为：收牌后牌摞上方淡入“洗牌中”纸签（交互分镜表第 3 步，造型取 B/03），发牌开始时淡出；
# 交错洗牌拉开、一张张落，约 1.6 秒；点击或确认键整段加速跳到发牌。
extends GutTest

const DECK: Array = [
	"thrust",
	"thrust",
	"thrust",
	"thrust",
	"slash",
	"slash",
	"slash",
	"slash",
	"cleave",
	"cleave",
	"kick",
	"kick",
	"kick",
	"parry",
	"parry",
	"parry",
	"dodge",
	"dodge",
	"dodge",
	"back",
]


func _pool() -> HdDuelDeckPool:
	var pool: HdDuelDeckPool = HdDuelDeckPool.new()
	add_child_autofree(pool)
	pool.set_frame(Vector2.ZERO, 1.0)
	pool.show_deck(DECK, DeckDuelCatalog.load_default(), "", "洗牌中")
	return pool


func _laid(pool: HdDuelDeckPool) -> void:
	var deadline: int = Time.get_ticks_msec() + 5000
	while not pool.waiting and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame


func test_badge_shows_during_shuffle_and_fades_on_deal() -> void:
	var pool: HdDuelDeckPool = _pool()
	await _laid(pool)
	assert_false(pool.badge.visible, "摊牌时不显示纸签")
	pool.skip()
	await pool.shuffle()
	assert_true(pool.badge.visible, "洗完牌摞上方是“洗牌中”纸签")
	assert_eq(pool.badge.text, "洗牌中")
	assert_almost_eq(pool.badge.modulate.a, 1.0, 0.01)
	var spot: Callable = func(serial: int) -> Vector2: return Vector2(200 + serial * 40, 800)
	var sizes: Array[Vector2] = [Vector2(80, 120), Vector2(120, 180)]
	var landed: Array[bool] = []
	var on_card: Callable = func(_to_player: bool) -> void: landed.append(pool.badge.visible)
	await pool.deal(DECK.size(), spot, spot, sizes, on_card)
	assert_false(pool.badge.visible, "发牌后纸签收起")
	assert_false(landed.is_empty())
	assert_false(true in landed, "纸签先淡完再发牌：每张牌落下时纸签都已收起")


func test_beats_in_storyboard_order() -> void:
	var pool: HdDuelDeckPool = _pool()
	await _laid(pool)
	var seen: Array[StringName] = []
	pool.beat.connect(func(name: StringName) -> void: seen.append(name))
	pool.skip()
	await pool.shuffle()
	assert_eq(
		seen,
		[&"gathered", &"split", &"falling", &"arched", &"cut"] as Array[StringName],
		"分镜 S3～S7 的关键帧各一次、按顺序"
	)


## 洗牌 d 约 1.6 秒：两次交错加一次切牌按常量算，在 1.4～1.9 秒之间。
func test_riffle_length_about_one_point_six_seconds() -> void:
	var count: int = DECK.size()
	var riffle: float = (
		0.12 + (count - 1) * HdDuelDeckPool.FALL_EACH + HdDuelDeckPool.FALL_TIME + 0.1
	)
	var total: float = riffle * 2.0 + 0.14 * 2.0
	assert_between(total, 1.4, 1.9, "d 洗牌约 1.6 秒")


## 洗牌途中点击（跳过）：整段很快放完，直接到发牌。
func test_skip_mid_shuffle_finishes_fast() -> void:
	var pool: HdDuelDeckPool = _pool()
	await _laid(pool)
	var done: Array[bool] = [false]
	var started: int = Time.get_ticks_msec()
	var run: Callable = func() -> void:
		await pool.shuffle()
		done[0] = true
	run.call()
	await get_tree().create_timer(0.3).timeout
	pool.skip()
	var deadline: int = Time.get_ticks_msec() + 3000
	while not done[0] and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	assert_true(done[0], "跳过后洗牌放完")
	assert_lt(Time.get_ticks_msec() - started, 1600, "跳过后远短于完整的约 2.2 秒（含扣牌收牌）")
	assert_false(pool.busy)


## 跳过的实际耗时：点击后到洗牌放完（发牌开始）、到第一张牌落位各多少毫秒。
func test_skip_latency_measured() -> void:
	for wait: float in [0.1, 0.6, 1.2]:
		var pool: HdDuelDeckPool = _pool()
		pool.skip_pressed.connect(pool.skip)
		await _laid(pool)
		var done_at: Array[int] = [0]
		var run: Callable = func() -> void:
			await pool.shuffle()
			done_at[0] = Time.get_ticks_msec()
		run.call()
		await get_tree().create_timer(wait).timeout
		var click: InputEventMouseButton = InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = true
		var clicked: int = Time.get_ticks_msec()
		pool._gui_input(click)
		while done_at[0] == 0 and Time.get_ticks_msec() - clicked < 3000:
			await get_tree().process_frame
		var shuffled: int = done_at[0] - clicked
		var spot: Callable = func(serial: int) -> Vector2: return Vector2(200 + serial * 40, 800)
		var sizes: Array[Vector2] = [Vector2(80, 120), Vector2(120, 180)]
		var first: Array[int] = [0]
		var on_card: Callable = func(_to_player: bool) -> void:
			if first[0] == 0:
				first[0] = Time.get_ticks_msec()
		await pool.deal(DECK.size(), spot, spot, sizes, on_card)
		gut.p("跳过实测 %.1f 秒处点击：洗完 %d ms，首张牌落位 %d ms" % [wait, shuffled, first[0] - clicked])
		assert_between(shuffled, 0, 600, "点击后很快到发牌")


## 纸签居中在牌摞上方，底边离牌摞顶至少 BADGE_GAP，也不压到两人脚下（约 730）以下。
func test_badge_sits_above_pile() -> void:
	for k: float in [1.0, 2.0 / 3.0]:
		var pool: HdDuelDeckPool = _pool()
		pool.set_frame(Vector2.ZERO, k)
		var rect: Rect2 = Rect2(pool.badge.position, pool.badge.size)
		var pile_top: float = (HdDuelDeckPool.PILE_CENTER.y - HdDuelDeckPool.CARD.y * 0.5) * k
		assert_almost_eq(rect.get_center().x, HdDuelDeckPool.CENTER_X * k, 1.0, "水平居中")
		assert_lte(rect.end.y, pile_top - HdDuelDeckPool.BADGE_GAP * k + 0.5, "底边在牌摞顶上方")
		assert_lte(rect.end.y, 730.0 * k, "不低于两人脚底线")
