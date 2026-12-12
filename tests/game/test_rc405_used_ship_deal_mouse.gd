# 验收：无（RC-405 回归：阿尔金岛造船厂买旧船，议价卡鼠标点“成交”应能成交）
# 读 RCW-0238 的阿尔金岛存档（RC18 若昂，1523/8/18），全程鼠标：买旧船 → 船只详情点“是” → 议价卡点“成交”，
# 应扣款并进命名页；同时记下点击处实际接到鼠标的控件，供定位。
extends UiWalkTest

const SAVE: String = "res://tests/fixtures/saves/rc405_arguin_used_ship.json"


func test_mouse_deal_buys_used_ship_at_arguin() -> void:
	await _deal_at(Vector2i(1920, 1080))


func test_mouse_deal_buys_used_ship_at_arguin_1280() -> void:
	await _deal_at(Vector2i(1280, 720))


func _deal_at(size: Vector2i) -> void:
	if not ready_to_walk():
		return
	get_window().size = size
	for frame: int in 4:
		await get_tree().process_frame
	var document: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
	var saved: Dictionary = document["state"]
	assert_true(session.adopt(GameState.from_dict(saved)), "读入阿尔金岛存档")
	var state: GameState = session.ctx.state
	var port: int = state.world.current_port_id
	# 同真实游戏：先搭好港内城市舞台（城市视图、港内 HUD 在场），再进船厂。
	var city: CityService = session.ctx.services.city
	city._walk = CityWalkRules.enter(data.city_map(port), port)
	CityActorFlow.initialize(session.ctx, city._walk)
	main.switch_stage(GameFlow.Phase.PORT)
	for frame: int in 30:
		await get_tree().process_frame
	var money: int = session.ctx.services.economy.get_money()
	var walker: UiWalker = UiWalker.new(main, get_tree(), &"mouse")
	var seen: Dictionary = {"deal": false, "named": false, "hovered": "", "spent": 0}
	var policy: Callable = func(w: UiWalker) -> Dictionary:
		var ui: GameUi = main.presentation.ui
		if w.kind() == &"name":
			seen["named"] = true
			seen["spent"] = money - session.ctx.services.economy.get_money()
			w.stopped = true
			return {"op": UiWalker.CANCEL}
		if w.menu_id() == &"facility.shipyard" and not seen["deal"]:
			for button: Button in w.options():
				if button.text.contains("旧船"):
					var option: MenuOption = button.get_meta(&"option")
					return {"op": UiWalker.PICK, "value": option.value}
		if w.menu_id() == ShipDetailSpec.MENU:
			return {"op": UiWalker.CALL, "call": _click.bind(ui.ship_detail._yes)}
		if ui.confirm_card.visible and ui.confirm_card.deal_card() and not seen["deal"]:
			seen["deal"] = true
			var yes: Button = ui.confirm_card._yes
			return {"op": UiWalker.CALL, "call": _click_traced.bind(yes, seen)}
		w.stopped = true
		return {"op": UiWalker.CANCEL}
	var task: Callable = func() -> void: await FacilityMenuFlow.run(session.ctx, &"shipyard", port)
	await walker.run(task, policy)
	gut.p("RC-405 %s：%s；走查：%s" % [size, seen, walker.trail])
	var dealt: bool = seen["deal"]
	assert_true(dealt, "走到议价卡")
	var named: bool = seen["named"]
	assert_true(named, "鼠标点“成交”进命名页")
	var spent: int = seen["spent"]
	assert_gt(spent, 0, "已扣款")


func _click(button: Button) -> void:
	await RealInput.click_control(get_tree(), button)


func _click_traced(button: Button, seen: Dictionary) -> void:
	for frame: int in 30:
		await get_tree().process_frame
	var viewport: Viewport = button.get_viewport()
	var at: Vector2 = button.get_global_rect().get_center()
	await RealInput.move(get_tree(), viewport, at)
	var hovered: Control = viewport.gui_get_hovered_control()
	seen["hovered"] = str(hovered.get_path()) if hovered != null else "<null>"
	seen["button"] = str(button.get_path())
	var ui: GameUi = main.presentation.ui
	var scroll: FrameScrollController = ui._frame_scroll
	seen["scroll"] = ({
		"kind": ui._kind,
		"panel": ui._panel.visible,
		"allowed": scroll.allowed() if is_instance_valid(scroll) else null,
		"pointer": scroll._pointer if is_instance_valid(scroll) else null,
		"rect": scroll.scroll.get_global_rect() if is_instance_valid(scroll) else null,
		"at": at,
	})
	await RealInput.click(get_tree(), viewport, at)
	for frame: int in 10:
		await get_tree().process_frame
