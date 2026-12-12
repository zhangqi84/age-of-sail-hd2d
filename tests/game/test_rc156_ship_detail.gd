# 验收：无（RC-156：造船厂买船、造船单件画面，docs/art/ui-hd2d.md §6.6.1，用户 2026-10-31 选 C 版加属性区 S1）
# HD 皮肤下 ShipDetailView 接管 ShipDetailSpec：船名、副标题、四行属性、价格、介绍、问句与是/否同屏；
# ←→、LB/RB（PageUp/PageDown）、滚轮翻页只回 PREV / NEXT，只有一页时箭头灰显不隐藏；
# ↑↓ 只在是/否之间切换，默认焦点在“是”；取消照常；船图经 ShipArt 先取 :lineart、再退回 :card（#869 已交付 0–24），
# 索引里没有的船型画空卡；经典皮肤退回通用菜单。
# RC-250、RC-251：造船详情、交易柜台盖住对白框时，设施的像章、名牌和留着的台词让开。
extends HdReleaseTest

var host: GameUi
var view: ShipDetailView
var original_size: Vector2i
var art: ArtResolver


func before_each() -> void:
	await super.before_each()
	GameInputActions.register()
	original_size = get_window().size
	get_window().size = Vector2i(1920, 1080)
	UiScale.configure(1.0, 100, Vector2(1920, 1080))
	art = HdMenuLayout.art
	HdMenuLayout.art = ArtResolver.new()
	host = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")
	view = host.ship_detail


func after_each() -> void:
	if host.active:
		host.release_for_quit()
	get_window().size = original_size
	HdMenuLayout.art = art
	await get_tree().process_frame
	await super.after_each()


func test_new_build_takes_over_with_all_fields() -> void:
	var answer: Array[Choice] = []
	_open(_spec(0, 11, 25), answer)
	await wait_process_frames(2)
	assert_true(view.visible, "HD 皮肤下由单件画面接管")
	assert_false(host._panel.visible, "通用菜单收起")
	assert_eq(view._name.text, host.label(TextRef.ui("shipyard.detail_cargo")))
	assert_eq(view._subtitle.text, host.label(TextRef.ui("shipyard.detail_new")))
	assert_eq(view._page.text, "11 / 25")
	assert_eq(view._stat_values[0].text, "80", "新造只写一个耐久数")
	assert_eq(view._stat_values[1].text, "45–200 人")
	assert_eq(view._stat_values[2].text, "1,800", "载货量加千分位")
	assert_eq(view._stat_values[3].text, "70")
	assert_eq(view._price.text, host.label(DisplayFormat.purse(48000)), "价格拆成金块与金币")
	assert_eq(view._intro.text, host.label(TextRef.ui("common.confirm")))
	assert_eq(view._question.text, host.label(TextRef.ui("common.back")))
	assert_eq(get_viewport().gui_get_focus_owner(), view._yes, "默认焦点在“是”")
	assert_not_null(view._picture.texture, "船图已交付：画西班牙大帆船船卡")
	if view._picture.texture != null:
		assert_eq(view._picture.texture.get_size(), Vector2(768, 432), "船卡母版 768×432")
	assert_false(view._previous.disabled)
	assert_false(view._next.disabled)


func test_missing_card_draws_empty_frame() -> void:
	var answer: Array[Choice] = []
	var spec: ShipDetailSpec = _spec(0, 1, 2)
	spec.ship_type = 999
	_open(spec, answer)
	await wait_process_frames(2)
	assert_true(view.visible, "缺图照常接管")
	assert_null(view._picture.texture, "索引里没有的船型画空卡，不报缺图")
	assert_eq(view._stat_values[0].text, "80", "其余字段照常")


## 船-03（用户 11-16 选 C 墨线稿）：单件画面与选船名单同用 ShipArt 线稿，墨线下垫纸色。
func test_picture_prefers_lineart_on_paper() -> void:
	var lineart: Image = Image.create(16, 9, false, Image.FORMAT_RGBA8)
	ShipArt.overrides[0] = ImageTexture.create_from_image(lineart)
	var answer: Array[Choice] = []
	_open(_spec(0, 1, 2), answer)
	await wait_process_frames(2)
	assert_true(ShipArt.is_lineart(view._picture.texture), "先取线稿")
	assert_eq(view._picture.self_modulate, ShipArt.LINEART_INK)
	var ink: ShaderMaterial = view._picture.material as ShaderMaterial
	assert_not_null(ink, "方案 A：线稿重着色为深褐墨")
	ShipArt.overrides.clear()


func test_used_stock_shows_slot_and_current_durability() -> void:
	var answer: Array[Choice] = []
	var spec: ShipDetailSpec = _spec(4, 2, 2)
	spec.durability = 17
	spec.durability_max = 20
	spec.price = 1400
	_open(spec, answer)
	await wait_process_frames(2)
	assert_eq(view._subtitle.text, host.label(TextRef.ui("shipyard.detail_used", [4])))
	assert_eq(view._stat_values[0].text, "17 / 20", "二手写当前 / 最大")
	assert_eq(view._price.text, host.label(DisplayFormat.purse(1400)))


## RC-219：二手页写“立刻到手”，本港能造再写新造天数；新造页不写。
func test_used_page_tells_build_wait() -> void:
	var answer: Array[Choice] = []
	var spec: ShipDetailSpec = _spec(1, 1, 2)
	spec.build_days = 36
	_open(spec, answer)
	await wait_process_frames(2)
	var plain: String = view._ready_note.text.replace(String.chr(0x2060), "")
	assert_eq(plain.replace(String.chr(0xA0), " "), "立刻到手，新造要等 36 天")
	var note: Rect2 = view._ready_note.get_global_rect()
	assert_almost_eq(note.end.x, ShipDetailView.READY_RIGHT, 1.0, "靠标题栏右端")
	spec.build_days = -1
	view._refresh()
	assert_eq(view._ready_note.text, "立刻到手", "本港造不了不写天数")
	spec.stock_no = 0
	view._refresh()
	assert_eq(view._ready_note.text, "", "新造页不写")


func test_single_page_greys_arrows_and_ignores_paging() -> void:
	var answer: Array[Choice] = []
	_open(_spec(0, 1, 1), answer)
	await wait_process_frames(2)
	assert_true(view._previous.visible and view._next.visible, "只有一页时不隐藏")
	assert_true(view._previous.disabled and view._next.disabled, "只有一页时灰显")
	_press(&"app_right")
	_press(&"app_page_up")
	await wait_process_frames(1)
	assert_true(answer.is_empty(), "只有一页时不翻页")


## 打开时设施台词还在、名牌露出，随后收起：单件画面要补上自己的名牌，不用等翻页。
## 设施视图没配美术，不真显示；打开后把名牌压掉当作当时的状态，再发收起信号。
func test_plate_returns_when_facility_plate_hides() -> void:
	var facility: FacilityView = host.facility_view
	facility.nameplate.text = "工匠"
	var answer: Array[Choice] = []
	_open(_spec(0, 1, 1), answer)
	await wait_process_frames(2)
	view._plate.visible = false
	facility.nameplate.visibility_changed.emit()
	assert_true(view._plate.visible, "设施名牌收起后当场补上")
	assert_eq(view._plate.text, "工匠")


## RC-250、RC-251：造船详情、交易柜台盖住设施对白框时，设施的像章、名牌和留着的上一句台词都收起，
## 免得像章压住正文、上一句从对白底下透出来；子画面走了照旧。
func test_covering_screens_hide_facility_medallion_plate_and_line() -> void:
	var facility: FacilityView = host.facility_view
	facility.nameplate.text = "工匠"
	var answer: Array[Choice] = []
	_open(_spec(0, 1, 1), answer)
	await wait_process_frames(2)
	assert_has(facility.covers, view, "造船详情盖住对白框")
	assert_false(facility.nameplate.visible)
	assert_false(facility.medallion.visible)
	assert_false(facility.line.visible)
	assert_true(view._plate.visible, "造船详情用自己的名牌")
	view.hide()
	assert_does_not_have(facility.covers, view, "收起后不再算盖着")
	assert_true(host.trade_desk.covers_dialogue(), "交易柜台同样盖住对白框")
	host.trade_desk.show()
	assert_has(facility.covers, host.trade_desk)
	host.trade_desk.hide()
	assert_eq(facility.covers.size(), 0)
	assert_false(host.voyage_log.covers_dialogue(), "航海日志不在对白框上")


func test_keys_shoulders_and_wheel_turn_pages() -> void:
	for row: Array in [
		[&"app_left", ShipDetailSpec.PREV],
		[&"app_right", ShipDetailSpec.NEXT],
		[&"app_page_up", ShipDetailSpec.PREV],
		[&"app_page_down", ShipDetailSpec.NEXT],
		[&"app_scroll_up", ShipDetailSpec.PREV],
		[&"app_scroll_down", ShipDetailSpec.NEXT],
	]:
		var answer: Array[Choice] = []
		_open(_spec(0, 3, 5), answer)
		await wait_process_frames(2)
		var action: StringName = row[0]
		var expected: int = row[1]
		_press(action)
		await wait_process_frames(1)
		assert_eq(answer.size(), 1, String(action))
		if answer.size() == 1:
			assert_eq(answer[0].value, expected, String(action))
			assert_false(answer[0].cancelled)


func test_arrow_click_turns_page_and_refresh_keeps_focus() -> void:
	var answer: Array[Choice] = []
	_open(_spec(0, 3, 5), answer)
	await wait_process_frames(2)
	_press(&"app_down")
	assert_eq(get_viewport().gui_get_focus_owner(), view._no, "下键切到“否”")
	_press(&"app_up")
	assert_eq(get_viewport().gui_get_focus_owner(), view._yes, "上键回到“是”")
	_press(&"app_down")
	await RealInput.press(self, view._next)
	await wait_process_frames(1)
	assert_eq(answer[0].value, ShipDetailSpec.NEXT)
	_open(_spec(0, 4, 5), answer)
	await wait_process_frames(2)
	assert_eq(view._page.text, "4 / 5", "原地刷新成新一页")
	assert_eq(get_viewport().gui_get_focus_owner(), view._no, "翻页后焦点留在原来的按钮")


func test_yes_no_and_cancel_answers() -> void:
	var answer: Array[Choice] = []
	_open(_spec(0, 1, 2), answer)
	await wait_process_frames(2)
	_press(&"app_confirm")
	await wait_process_frames(1)
	assert_eq(answer[0].value, ShipDetailSpec.YES, "确认键按下焦点所在的“是”")
	_open(_spec(0, 1, 2), answer)
	await wait_process_frames(2)
	await RealInput.press(self, view._no)
	await wait_process_frames(1)
	assert_eq(answer[1].value, ShipDetailSpec.NO)
	_open(_spec(0, 1, 2), answer)
	await wait_process_frames(2)
	_press(&"app_cancel")
	await wait_process_frames(1)
	assert_true(answer[2].cancelled, "Esc / B / 右键取消")
	assert_false(view.visible, "作答后收起")


func test_layout_matches_design_rects_at_1920() -> void:
	var answer: Array[Choice] = []
	_open(_spec(0, 11, 25), answer)
	await wait_process_frames(2)
	var origin: Vector2 = host.facility_view.design_area().position
	var k: float = host.facility_view.layout_scale() / 1.5
	_assert_rect(view._panel, ShipDetailView.PANEL, origin, k, "船图卡面板")
	_assert_rect(view._picture, ShipDetailView.PICTURE, origin, k, "船图")
	_assert_rect(view._price_box, ShipDetailView.PRICE, origin, k, "价格块")
	_assert_rect(view._dialog, ShipDetailView.DIALOG, origin, k, "短介绍时对话框保持最小矩形")
	_assert_apart(view)
	assert_eq(view._name.get_theme_font_size(&"font_size"), ceili(60 * k), "船名 40（60）")


## 用户 10-31：介绍再长也不能伸到按钮区；问句单独一行在介绍下面；对话框底边不动、往上长。
func test_long_intro_wraps_and_grows_dialog_upward() -> void:
	var answer: Array[Choice] = []
	_open(_spec(0, 1, 2), answer)
	await wait_process_frames(2)
	view._intro.text = "很长的船型介绍".repeat(12)
	view._layout()
	var origin: Vector2 = host.facility_view.design_area().position
	var k: float = host.facility_view.layout_scale() / 1.5
	assert_gt(view._intro.get_line_count(), 1, "长介绍自动换行")
	assert_gt(view._dialog_rect.size.y, ShipDetailView.DIALOG.size.y, "对话框按内容长高")
	assert_almost_eq(
		view._dialog.get_global_rect().end.y,
		origin.y + ShipDetailView.DIALOG.end.y * k,
		1.0,
		"底边不动"
	)
	_assert_apart(view)
	var plate: Rect2 = view._plate.get_global_rect()
	assert_lte(plate.end.y, view._intro.get_global_rect().position.y, "名牌不压正文")


func _assert_apart(detail: ShipDetailView) -> void:
	var intro: Rect2 = detail._intro.get_global_rect()
	var question: Rect2 = detail._question.get_global_rect()
	var yes: Rect2 = detail._yes.get_global_rect()
	var no: Rect2 = detail._no.get_global_rect()
	var dialog: Rect2 = detail._dialog.get_global_rect()
	for text: Rect2 in [intro, question]:
		assert_lt(text.end.x, yes.position.x, "文字区不伸到按钮栏")
		assert_true(dialog.encloses(text), "文字在对话框内")
	assert_lte(intro.end.y, question.position.y, "问句在介绍下面另起一行")
	assert_lte(yes.end.y, no.position.y, "是在上、否在下")
	assert_true(dialog.encloses(yes) and dialog.encloses(no), "按钮在对话框内")


func _assert_rect(control: Control, rect: Rect2, origin: Vector2, k: float, what: String) -> void:
	var expected: Rect2 = Rect2(origin + rect.position * k, rect.size * k)
	assert_almost_eq(control.position, expected.position, Vector2.ONE, what + "位置")
	assert_almost_eq(control.size, expected.size, Vector2.ONE, what + "尺寸")


func _spec(stock: int, page: int, pages: int) -> ShipDetailSpec:
	var spec: ShipDetailSpec = ShipDetailSpec.make_detail(
		TextRef.ui("shipyard.detail_cargo"), page, pages
	)
	spec.ship_type = 10
	spec.stock_no = stock
	spec.durability = 80
	spec.durability_max = 80
	spec.crew_min = 45
	spec.crew_max = 200
	spec.cargo = 1800
	spec.cannons = 70
	spec.price = 48000
	spec.intro = TextRef.ui("common.confirm")
	spec.question = TextRef.ui("common.back")
	return spec


func _open(spec: ShipDetailSpec, sink: Array[Choice]) -> void:
	var task: Callable = func() -> void:
		var choice: Choice = await host.choose(spec)
		sink.append(choice)
	task.call()


func _press(action: StringName) -> void:
	var event: InputEventAction = InputEventAction.new()
	event.action = action
	event.pressed = true
	host._unhandled_input(event)
