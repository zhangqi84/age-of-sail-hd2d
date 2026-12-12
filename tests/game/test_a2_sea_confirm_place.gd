# 验收：无（A2 海上定稿帧 14、17：海上确认卡用小卡，贴着目标放并避让；主导 2026-11-16）
extends GutTest

const SAFE: Rect2 = Rect2(0, 0, 1920, 1080)
const SIZE: Vector2 = Vector2(620, 250)
const OVERHANG: float = 38.0
const GAP: float = 18.0
const NONE: Vector2 = Vector2(-1, -1)

var host: GameUi
var art: ArtResolver


func before_each() -> void:
	GameInputActions.register()
	UiScale.configure(1.5, 100, Vector2(1920, 1080))
	art = HdMenuLayout.art
	HdMenuLayout.art = ArtResolver.new()
	host = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")


func after_each() -> void:
	if host.active:
		host.release_for_quit()
	HdMenuLayout.art = art
	await get_tree().process_frame


func _box(at: Vector2) -> Rect2:
	return Rect2(at - Vector2(0, OVERHANG), SIZE + Vector2(0, OVERHANG))


## 没位置（居中）记作 NONE。
func _beside(target: Rect2, avoid: Array[Rect2]) -> Vector2:
	var at: Variant = SeaConfirmPlace._beside(target, SIZE, OVERHANG, SAFE, avoid, GAP)
	if at is Vector2:
		var found: Vector2 = at
		return found
	return NONE


func _open(spec: ConfirmCardSpec) -> void:
	var ui: GameUi = host
	var ask: Callable = func() -> void: await ui.choose(spec)
	ask.call()
	await wait_process_frames(3)


## 先试目标右下；蜡封伸出的高度也算进占位。
func test_card_goes_to_the_lower_right_of_its_target() -> void:
	var target: Rect2 = Rect2(900, 400, 60, 60)
	assert_eq(_beside(target, [target]), Vector2(978, 478 + OVERHANG))


## 右下被港名牌占着就换下一个方位；结果不压任何一块。
func test_card_steps_aside_from_what_it_must_not_cover() -> void:
	var target: Rect2 = Rect2(900, 400, 60, 60)
	var plate: Rect2 = Rect2(990, 470, 200, 60)
	var avoid: Array[Rect2] = [target, plate]
	var placed: Vector2 = _beside(target, avoid)
	assert_ne(placed, NONE)
	for other: Rect2 in avoid:
		assert_false(_box(placed).intersects(other))
	assert_true(SAFE.encloses(_box(placed)))


## 目标贴着右下角：右侧和下方都出屏，改放左上；哪儿都放不下返回 null（居中）。
func test_card_stays_on_screen_or_falls_back_to_centre() -> void:
	var corner: Rect2 = Rect2(1800, 1000, 60, 60)
	assert_eq(_beside(corner, [corner]), Vector2(1800 - GAP - SIZE.x, 1000 - GAP - SIZE.y))
	assert_eq(_beside(corner, [SAFE]), NONE)


## 面板上方的卡：旗舰在面板中线上方时，改靠面板右沿，不压船。
func test_card_above_the_panel_moves_off_the_flagship() -> void:
	var panel: Rect2 = Rect2(680, 840, 1030, 220)
	var far: Rect2 = Rect2(100, 100, 60, 60)
	var centred: Vector2 = SeaConfirmPlace._above(panel, 560, SIZE, OVERHANG, SAFE, far)
	assert_eq(centred, Vector2(panel.get_center().x - SIZE.x * 0.5, 560))
	var ship: Rect2 = Rect2(990, 700, 60, 60)
	var moved: Vector2 = SeaConfirmPlace._above(panel, 560, SIZE, OVERHANG, SAFE, ship)
	assert_eq(moved, Vector2(panel.end.x - SIZE.x, 560))
	assert_false(_box(moved).intersects(ship))


## 小卡：宽 620（设施里是 720）；给了位置就放到那里，不居中。
func test_compact_card_is_smaller_and_goes_where_it_is_told() -> void:
	var view: ConfirmCardView = host.confirm_card
	await _open(ConfirmCardSpec.question(TextRef.ui("confirm.ask")))
	var wide: Vector2 = view._panel.size
	host.submit(Choice.answer(0))
	view.compact_for = func(_spec: ConfirmCardSpec) -> bool: return true
	view.place_for = func(_spec: ConfirmCardSpec, _size: Vector2, _over: float) -> Variant:
		return Vector2(1100, 600)
	await _open(ConfirmCardSpec.question(TextRef.ui("confirm.ask")))
	assert_almost_eq(view._panel.size.x / wide.x, 620.0 / 720.0, 0.01, "设施卡 720 宽，小卡 620")
	assert_lt(view._panel.size.y, wide.y, "上下留白也收紧")
	assert_eq(view._panel.position, Vector2(1100, 600))
	host.submit(Choice.answer(0))
