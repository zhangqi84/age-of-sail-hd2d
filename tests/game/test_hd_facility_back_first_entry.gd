# 验收：无（界面清查二期：首次进交易所“返回”透明，P1）
# 真实流程第一次进交易所根菜单（鼠标走查、HD 皮肤、真实内容）：“返回”可见、不透明、可点、在面板内。
extends UiWalkTest


func test_market_back_on_first_entry() -> void:
	if not ready_to_walk():
		return
	var walker: UiWalker = UiWalker.new(main, get_tree(), &"mouse")
	var port: int = data.id_of(&"original:port:0")
	session.ctx.state.world.current_port_id = port
	var seen: Array[Dictionary] = []
	var policy: Callable = func(w: UiWalker) -> Dictionary:
		if w.menu_id() == &"facility.market" and seen.is_empty():
			var ui: GameUi = main.presentation.ui
			var back: Button = ui._facility_back
			(
				seen
				. append(
					{
						"valid": is_instance_valid(back),
						"visible": is_instance_valid(back) and back.is_visible_in_tree(),
						"alpha": back.modulate.a if is_instance_valid(back) else -1.0,
						"mouse": back.mouse_filter if is_instance_valid(back) else -1,
						"inside":
						(
							is_instance_valid(back)
							and ui._panel.get_global_rect().grow(1.0).encloses(
								back.get_global_rect()
							)
						),
					}
				)
			)
		return {"op": UiWalker.CANCEL}
	var task: Callable = func() -> void: await FacilityMenuFlow.run(session.ctx, &"market", port)
	await walker.run(task, policy)
	assert_eq(seen.size(), 1, "进到交易所根菜单")
	if seen.is_empty():
		return
	var state: Dictionary = seen[0]
	gut.p("首次进交易所的返回：%s" % state)
	var valid: bool = state["valid"]
	var visible: bool = state["visible"]
	var alpha: float = state["alpha"]
	var mouse: int = state["mouse"]
	var inside: bool = state["inside"]
	assert_true(valid, "有返回")
	assert_true(visible, "返回可见")
	assert_eq(alpha, 1.0, "第一次进入时返回不透明")
	assert_ne(mouse, Control.MOUSE_FILTER_IGNORE, "第一次进入时返回点得到")
	assert_true(inside, "返回在面板内")
