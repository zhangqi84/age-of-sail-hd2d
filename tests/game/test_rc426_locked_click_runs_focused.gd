# 验收：无（RC-426 回归：里斯本酒馆当天招过水手，“水手雇用”灰、高亮停在下一行“水手解雇”，鼠标点灰项却开了解雇）
# 根因：设施列表把每行可点区撑到 44×设备倍率（高 DPI 下远高于 1280 档行高），按下处找按钮时只看可用项，
# 灰项上的点落进了下一行可用项的扩张区。真实内容、发布配置、全程真实点击（视口 push_input）：
# 进港内舞台、先从“水手雇用”进出一次让它变灰，焦点放在灰项下一行，点灰项的上、中、下三处；
# 应留在酒馆菜单、响拒绝音，不能执行焦点所在的项。1920 与 1280 两档。
extends UiWalkTest

## 灰项矩形里的取点（纵向比例）：上沿内、正中、下沿内。
const SPOTS: Array[float] = [0.2, 0.5, 0.8]
## 实机设备倍率：Windows 按 DPI/96（RC19 的 RDP 会话缩放大于 100%），macOS Retina 为 2。
## 无头时 detected_device 恒为 1，可点区只撑到 44 像素、够不着邻行正中，所以用例显式设成 2。
const DEVICE: float = 2.0

var _device: float = 1.0


func after_each() -> void:
	UiScale.device_factor = _device
	await super.after_each()


func test_click_locked_recruit_stays_in_pub() -> void:
	await _check(Vector2i(1920, 1080))


func test_click_locked_recruit_stays_in_pub_1280() -> void:
	await _check(Vector2i(1280, 720))


func _check(size: Vector2i) -> void:
	if not ready_to_walk():
		return
	get_window().size = size
	_device = UiScale.device_factor
	for frame: int in 4:
		await get_tree().process_frame
	var state: GameState = session.ctx.state
	var port: int = state.world.current_port_id
	# 同实机（若昂领船后）：港内有一条主角任船长、带水手的船，否则雇用、解雇都灰（command_enabled）。
	var fleet: FleetService = session.ctx.services.fleet
	var type_id: int = data.table(&"ship_types")[0]["id"]
	var uid: int = fleet.acquire_ship_at(type_id, 0)
	ShipRules.inventory(state, uid).captain_id = state.player.hero_id
	fleet.descriptor(uid).crew = 7
	fleet.descriptor(uid).activity = 1
	var city: CityService = session.ctx.services.city
	city._walk = CityWalkRules.enter(data.city_map(port), port)
	CityActorFlow.initialize(session.ctx, city._walk)
	main.switch_stage(GameFlow.Phase.PORT)
	for frame: int in 30:
		await get_tree().process_frame
	var sounds: Array[StringName] = []
	main.ui.ui_sound.connect(func(sound: StringName) -> void: sounds.append(sound))
	var walker: UiWalker = UiWalker.new(main, get_tree(), &"mouse")
	var seen: Dictionary = {"clicks": 0, "left": [], "locked": "", "focus": "", "recruited": false}
	var policy: Callable = func(w: UiWalker) -> Dictionary:
		# 同实机：先真雇 7 名水手、分给旗舰，回到酒馆根菜单时“水手雇用”才变灰（当天招过）。
		if not seen["recruited"]:
			return _recruit_step(w, seen)
		if w.menu_id() != &"facility.pub" or w.kind() != &"menu":
			# 点灰项后离开了酒馆菜单：记下去了哪里，退回来接着点下一处。
			var left: Array = seen["left"]
			left.append("%s/%s" % [w.menu_id(), w.kind()])
			return {"op": UiWalker.CANCEL}
		var clicks: int = seen["clicks"]
		if clicks >= SPOTS.size():
			w.stopped = true
			return {"op": UiWalker.CANCEL}
		var buttons: Array[Button] = w.options()
		for index: int in buttons.size() - 1:
			if buttons[index].disabled and not buttons[index + 1].disabled:
				seen["clicks"] = clicks + 1
				seen["locked"] = buttons[index].text
				seen["focus"] = buttons[index + 1].text
				return {
					"op": UiWalker.CALL,
					"call": _click_locked.bind(buttons[index], buttons[index + 1], SPOTS[clicks])
				}
		w.stopped = true
		return {"op": UiWalker.CANCEL}
	var task: Callable = func() -> void: await FacilityMenuFlow.run(session.ctx, &"pub", port)
	await walker.run(task, policy)
	gut.p("RC-426 %s：%s；拒绝音 %d；走查：%s" % [size, seen, sounds.count(&"reject"), walker.trail])
	var locked: String = seen["locked"]
	var focus: String = seen["focus"]
	assert_eq(locked, "水手雇用", "点的是灰掉的“水手雇用”")
	assert_eq(focus, "水手解雇", "高亮停在下一行“水手解雇”")
	assert_true(session.ctx.state.daily.action_condition_1, "先真雇过一次水手")
	var clicked: int = seen["clicks"]
	assert_eq(clicked, SPOTS.size(), "找到灰项在可用项上方的一对，三处都点了")
	var left: Array = seen["left"]
	assert_eq(left, [], "点灰项不离开酒馆菜单（不执行焦点所在的“%s”）" % focus)
	assert_eq(sounds.count(&"reject"), SPOTS.size(), "每点一次灰项响一次拒绝音")


## 雇用流程的一步：酒馆菜单鼠标点“水手雇用”，问句答是；到输人数时记下“今天已招过”再取消返回，
## 回到酒馆根菜单时“水手雇用”刚由可用变灰（同实机雇完回根菜单；分配屏另有用例，这里不走）。
func _recruit_step(w: UiWalker, seen: Dictionary) -> Dictionary:
	if w.kind() == &"confirm":
		return {"op": UiWalker.YES}
	if w.kind() == &"number":
		session.ctx.services.economy.finish_pub_recruit()
		seen["recruited"] = true
		return {"op": UiWalker.CANCEL}
	if w.menu_id() == &"facility.pub":
		for button: Button in w.options():
			if button.text == "水手雇用" and not button.disabled:
				var option: MenuOption = button.get_meta(&"option")
				return {"op": UiWalker.PICK, "value": option.value}
	w.stopped = true
	return {"op": UiWalker.CANCEL}


func _click_locked(locked: Button, focused: Button, spot: float) -> void:
	for frame: int in 10:
		await get_tree().process_frame
	# 同实机的高 DPI：行的可点区按 44×设备倍率撑大（FrameScrollController.set_hit），重算一遍。
	UiScale.device_factor = DEVICE
	main.ui._frame_scroll.refresh()
	# 同实机：高亮（焦点）停在灰项下一行。
	focused.grab_focus()
	await get_tree().process_frame
	var area: Rect2 = locked.get_global_rect()
	var at: Vector2 = Vector2(area.get_center().x, area.position.y + area.size.y * spot)
	await RealInput.click(get_tree(), locked.get_viewport(), at)
	for frame: int in 10:
		await get_tree().process_frame
