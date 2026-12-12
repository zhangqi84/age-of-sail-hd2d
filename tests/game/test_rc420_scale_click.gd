# 验收：无（RC-420 回归：按下与松开之间来了界面倍率通知，点击不被重排吞掉）
# 机制：各屏收到 UiScale.announce 会重排，重建型的屏换掉按钮实例，按下—松开之间换掉就不发 pressed（#1662 同类）。
# 修后：announce 在指针按着时推迟到松开后那一帧（协调器的整套倍率刷新也一样）。
# 各屏的真实点击用例在各自文件里经 ScaleClick 补一条；这里放推迟机制本身与没有专门文件的屏。
extends HdReleaseTest

var host: GameUi
var art: ArtResolver
var calls: int = 0
var probe: Callable
var focus: Callable
var limit: int


func before_each() -> void:
	screen = Vector2i(1280, 720)
	await super.before_each()
	GameInputActions.register()
	art = HdMenuLayout.art
	HdMenuLayout.art = ArtResolver.new()
	host = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")
	# 全屏锚点的屏要等进树后的下一帧才清“尺寸会被锚点覆盖”的警告开关；当帧打开单挑卡会报引擎警告。
	await get_tree().process_frame
	calls = 0
	probe = UiScale.held_probe
	focus = UiScale.focus_probe
	limit = UiScale.hold_limit_msec


func after_each() -> void:
	UiScale.unlisten(_count)
	UiScale.held_probe = probe
	UiScale.focus_probe = focus
	UiScale.hold_limit_msec = limit
	if host.active:
		host.release_for_quit()
	HdMenuLayout.art = art
	await get_tree().process_frame
	await super.after_each()


func _count() -> void:
	calls += 1


## 按着期间的探针：held[0] 为真即按着；焦点一直在窗口上。
func _hold(held: Array[bool]) -> void:
	UiScale.held_probe = func() -> bool: return held[0]
	UiScale.focus_probe = func() -> bool: return true


func test_announce_waits_for_release_then_fires_once() -> void:
	UiScale.listen(_count)
	var held: Array[bool] = [true]
	_hold(held)
	UiScale.announce()
	UiScale.announce()
	await wait_process_frames(3)
	assert_eq(calls, 0, "按着时不通知")
	held[0] = false
	await wait_process_frames(2)
	assert_eq(calls, 1, "松开后补发一次，按着期间的多次并成一次")


func test_announce_is_immediate_when_not_held() -> void:
	UiScale.listen(_count)
	var held: Array[bool] = [false]
	_hold(held)
	UiScale.announce()
	assert_eq(calls, 1, "没按着当场通知，和改前一样")


## 边界①：设置里按住缩放滑块来回拖，每步都重算倍率并通知；松开后只通知一次，读到的是最后的值。
func test_slider_drag_settles_once_on_the_final_scale() -> void:
	var seen: Array[float] = []
	var record: Callable = func() -> void: seen.append(UiScale.factor)
	UiScale.listen(record)
	var held: Array[bool] = [true]
	_hold(held)
	for percent: int in [90, 125, 150, 125]:
		UiScale.configure(1.0, percent, Vector2(1280, 720))
		UiScale.announce()
		await wait_process_frames(1)
	assert_true(seen.is_empty(), "拖动中不重排")
	held[0] = false
	await wait_process_frames(2)
	UiScale.unlisten(record)
	assert_eq(seen.size(), 1, "松开后只重排一次，不丢最后一次")
	if not seen.is_empty():
		assert_almost_eq(seen[0], 1.25, 0.0001, "按松开时的最终倍率重排")
	UiScale.configure(1.0, 100, Vector2(1280, 720))


class Panel420:
	extends Node
	var hits: int = 0

	func relayout() -> void:
		hits += 1


## 边界②：按着期间面板被释放（关窗、换场景），补发时不打到已释放的对象上，其他屏照常收到。
func test_deferred_announce_skips_freed_screens() -> void:
	var gone: Panel420 = Panel420.new()
	add_child(gone)
	UiScale.listen(gone.relayout)
	UiScale.listen(_count)
	var before: int = UiScale.listener_count()
	var held: Array[bool] = [true]
	_hold(held)
	UiScale.announce()
	await wait_process_frames(1)
	gone.free()
	held[0] = false
	await wait_process_frames(2)
	assert_eq(calls, 1, "在场的屏照常收到补发")
	assert_eq(UiScale.listener_count(), before - 1, "释放掉的屏已从登记表剔除")


## 边界③a：按着时切走窗口（失焦），系统可能吞掉松开；失焦当场补发，不永久挂着。
func test_focus_loss_releases_the_deferred_announce() -> void:
	UiScale.listen(_count)
	var held: Array[bool] = [true]
	var focused: Array[bool] = [true]
	UiScale.held_probe = func() -> bool: return held[0]
	UiScale.focus_probe = func() -> bool: return focused[0]
	UiScale.announce()
	await wait_process_frames(2)
	assert_eq(calls, 0)
	focused[0] = false
	await wait_process_frames(2)
	assert_eq(calls, 1, "失焦就补发，即使按键状态还卡在按下")


## 边界③b：松开事件丢了、按键状态一直卡在按下：超过 hold_limit_msec 也补发。
func test_stuck_press_times_out_and_announces() -> void:
	UiScale.listen(_count)
	var held: Array[bool] = [true]
	_hold(held)
	UiScale.hold_limit_msec = 100
	UiScale.announce()
	await wait_process_frames(2)
	assert_eq(calls, 0, "限时内仍等松开")
	await wait_seconds(0.3)
	assert_eq(calls, 1, "卡住超时补发一次")


func test_wait_release_hands_back_when_not_held() -> void:
	var held: Array[bool] = [false]
	_hold(held)
	assert_false(UiScale.wait_release(_count), "没按着：协调器当场刷新")
	held[0] = true
	assert_true(UiScale.wait_release(_count), "按着：挂到下一帧")
	held[0] = false
	await wait_process_frames(2)
	assert_eq(calls, 1, "松开后协调器的刷新补跑一次")


func test_duel_challenge_yes_survives_scale_announce() -> void:
	var answer: Array = []
	var ui: GameUi = host
	var card: DuelChallengeCard = DuelChallengeCard.offer(Person.new(), Person.new())
	var ask: Callable = func() -> void: answer.append(await ui.choose(card))
	ask.call()
	await wait_process_frames(3)
	var view: HdDuelChallengeView = host.duel_challenge
	assert_true(view.visible, "单挑卡接管")
	await ScaleClick.press_through_announce(self, view._yes, 125)
	await wait_process_frames(2)
	assert_eq(answer.size(), 1, "按着时来的倍率通知不吞点击")
	if not answer.is_empty():
		var choice: Choice = answer[0]
		assert_eq(choice.value, ConfirmCardSpec.YES)
