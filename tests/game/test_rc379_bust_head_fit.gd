# 需求：海战单挑卡半身像按头定位（主导 11-26 定 A）   验收：无（RC-379 回归，画面摆位）
# 出处：RC-379 用户嫌半身像太大，定 75%；宽檐帽、头巾的人物站右侧时头被卡片盖住。
# 规则：头的里侧离卡边至少 HEAD_GAP，不够就往外推；右边头外沿不越过指令栏文字，左边脸不出屏；越限时停在限上。
extends GutTest

const KAO53: String = "res://content/art/shared/portraits/portrait_53/bust_512.png"


## 100×100：头占 x 30–50、y 0–30，身体占 x 10–90、y 30–100。
func _figure() -> ImageTexture:
	var image: Image = Image.create_empty(100, 100, false, Image.FORMAT_RGBA8)
	image.fill_rect(Rect2i(30, 0, 21, 30), Color.WHITE)
	image.fill_rect(Rect2i(10, 30, 81, 70), Color.WHITE)
	return ImageTexture.create_from_image(image)


func _view() -> HdDuelChallengeView:
	var view: HdDuelChallengeView = HdDuelChallengeView.new()
	add_child_autofree(view)
	view._panel.position = Vector2(450, 400)
	view._panel.size = Vector2(1020, 200)
	return view


func test_head_span_ignores_body() -> void:
	var span: Vector2 = HdDuelChallengeView.head(_figure())
	assert_almost_eq(span.x, 0.30, 0.001, "头的左沿")
	assert_almost_eq(span.y, 0.51, 0.001, "头的右沿，不算下面更宽的身体")


func test_right_head_pushed_clear_of_card() -> void:
	var view: HdDuelChallengeView = _view()
	var left: float = view._clear_card(1225.0, 700.0, Vector2(0.3, 0.51), false, 1920.0, 1.0)
	assert_almost_eq(left + 0.3 * 700.0, 1470.0 + HdDuelChallengeView.HEAD_GAP, 0.01, "头离卡边一个间距")


func test_right_push_stops_before_command_text() -> void:
	var view: HdDuelChallengeView = _view()
	var left: float = view._clear_card(1225.0, 700.0, Vector2(0.1, 0.7), false, 1920.0, 1.0)
	assert_almost_eq(
		left + 0.7 * 700.0, 1920.0 - HdDuelChallengeView.HEAD_RIGHT_LIMIT, 0.01, "宽帽子停在指令栏文字前"
	)


func test_far_heads_stay_put() -> void:
	var view: HdDuelChallengeView = _view()
	assert_eq(
		view._clear_card(-160.0, 700.0, Vector2(0.3, 0.75), true, 1920.0, 1.0), -160.0, "左边离卡够远不动"
	)
	assert_eq(
		view._clear_card(1400.0, 700.0, Vector2(0.3, 0.6), false, 1920.0, 1.0), 1400.0, "只外移不内收"
	)


func test_left_head_pushed_out_but_face_stays_on_screen() -> void:
	var view: HdDuelChallengeView = _view()
	var near: float = view._clear_card(0.0, 700.0, Vector2(0.3, 0.7), true, 1920.0, 1.0)
	assert_almost_eq(near + 0.7 * 700.0, 450.0 - HdDuelChallengeView.HEAD_GAP, 0.01)
	var wide: float = view._clear_card(0.0, 700.0, Vector2(0.05, 0.7), true, 1920.0, 1.0)
	assert_almost_eq(wide + 0.05 * 700.0, HdDuelChallengeView.HEAD_LEFT_LIMIT, 0.01, "脸不出屏")


func test_real_bust_read_is_fast_and_cached() -> void:
	var art: Texture2D = load(KAO53) as Texture2D
	assert_not_null(art, "KAO53 半身像在库")
	var start: int = Time.get_ticks_usec()
	var span: Vector2 = HdDuelChallengeView.head(art)
	var first: int = Time.get_ticks_usec() - start
	start = Time.get_ticks_usec()
	HdDuelChallengeView.head(art)
	var again: int = Time.get_ticks_usec() - start
	gut.p("RC-379 读头部外框：首次 %d 微秒，缓存 %d 微秒，外框 %s" % [first, again, span])
	assert_lt(span.x, span.y, "读出了头")
	assert_lt(first, 50000, "首次读一张 512 图不到 50 毫秒")
	assert_lt(again, 1000, "第二次走缓存")


func test_tall_canvas_reads_head_from_square_top() -> void:
	# 100×180：上面 100×100 与 _figure 相同，下面补长的身体更宽，量头时不该算进来。
	var image: Image = Image.create_empty(100, 180, false, Image.FORMAT_RGBA8)
	image.fill_rect(Rect2i(30, 0, 21, 30), Color.WHITE)
	image.fill_rect(Rect2i(10, 30, 81, 70), Color.WHITE)
	image.fill_rect(Rect2i(0, 100, 100, 80), Color.WHITE)
	var span: Vector2 = HdDuelChallengeView.head(ImageTexture.create_from_image(image))
	assert_almost_eq(span.x, 0.30, 0.001, "头的左沿")
	assert_almost_eq(span.y, 0.51, 0.001, "头的右沿，按方图上部量")


## 主导 11-26：有 :bust_tall 一律归一；没有时到大腿类（图底本就出屏）归一，腰像、胸像回落原样摆。
func test_normalizes_with_tall_art() -> void:
	assert_true(HdDuelChallengeView.normalizes(Vector3(96, 134, 671), true), "卡特琳娜补长图归一")


func test_waist_without_tall_falls_back() -> void:
	assert_false(HdDuelChallengeView.normalizes(Vector3(96, 134, 507), false), "卡特琳娜原 :bust 是腰像，回落")
	assert_false(HdDuelChallengeView.normalizes(Vector3(110, 157, 507), false), "KAO53 胸像回落")
	assert_false(
		HdDuelChallengeView.normalizes(Vector3(55, 89, 507), false), "generic_5_02 差 13 像素也回落"
	)


func test_thigh_length_normalizes_now() -> void:
	assert_true(HdDuelChallengeView.normalizes(Vector3(63, 95, 507), false), "若昂到大腿，图底本就出屏")
	assert_false(HdDuelChallengeView.normalizes(Vector3.ZERO, false), "表里没有的不归一")


## 美术的 :bust_tall 先入库、bust_metrics 还没有那一行时，眼、嘴行借原 :bust，内容底取图的最后一行。
func test_tall_row_borrows_base_eyes() -> void:
	var base: Vector3 = Vector3(96, 134, 507)
	assert_eq(HdDuelChallengeView.tall_row(Vector3.ZERO, base, 672), Vector3(96, 134, 671), "借值")
	var own: Vector3 = Vector3(96, 134, 660)
	assert_eq(HdDuelChallengeView.tall_row(own, base, 672), own, "表里有就用表里的")
	assert_eq(HdDuelChallengeView.tall_row(Vector3.ZERO, Vector3.ZERO, 672), Vector3.ZERO, "都没有不归一")
	assert_true(
		HdDuelChallengeView.normalizes(HdDuelChallengeView.tall_row(Vector3.ZERO, base, 672), true)
	)
