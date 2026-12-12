# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# P0 界面可达性走查（主导 2026-10-26 派单）：HD 皮肤下用真实内容进 12 种设施，逐个命令各用键盘、鼠标走一遍。
# 每个命令：在设施根菜单选它；子菜单第一层选第一个可用项，再往下一律返回；确认题答“否”；
# 数字输入填 1；名字填“测试”。检查面板能打开、能操作、能退出（鼠标找得到返回），文字没有占位，流程不卡住。
# 需要真实内容：服务器 rgut 设 NEWKOUKAI2_DATA；没有时记待定。
extends UiWalkTest


func test_facilities_by_keyboard() -> void:
	await _walk_all(&"keyboard")


func test_facilities_by_mouse() -> void:
	await _walk_all(&"mouse")


func _walk_all(device: StringName) -> void:
	if not ready_to_walk():
		return
	var walker: UiWalker = UiWalker.new(main, get_tree(), device)
	var visited: Array[String] = []
	for facility: StringName in FacilityMenuFlow.COMMANDS:
		var port: int = _port_for(facility)
		var commands: Array = FacilityMenuFlow.COMMANDS[facility]
		var state: Dictionary = {"next": 0, "picked": false, "depth": 0}
		var guard: int = 0
		while state["next"] < commands.size() and guard < commands.size() + 2:
			guard += 1
			var before: int = state["next"]
			session.ctx.state.world.current_port_id = port
			walker.where = "%s/%s" % [facility, commands[mini(before, commands.size() - 1)]]
			var task: Callable = func() -> void:
				await FacilityMenuFlow.run(session.ctx, facility, port)
			var policy: Callable = func(w: UiWalker) -> Dictionary:
				return _policy(w, facility, commands, state, visited)
			await walker.run(task, policy)
			if state["picked"]:
				# 流程在命令中途离开设施（出港、住宿等）：这条算走完，从下一条重进。
				state["next"] += 1
				state["picked"] = false
			if state["next"] == before:
				break
	for line: String in walker.issues:
		gut.p(line)
	gut.p("%s 走过 %d 个命令：%s" % [device, visited.size(), ", ".join(visited)])
	assert_eq(walker.issues, [] as Array[String], "%s 走查无问题" % device)
	assert_eq(visited.size(), _command_total(), "%s 每个命令都进得去" % device)


func _policy(
	w: UiWalker, facility: StringName, commands: Array, state: Dictionary, visited: Array[String]
) -> Dictionary:
	if w.menu_id() == StringName("facility." + facility):
		return _root_step(w, facility, commands, state, visited)
	var action: Dictionary = {"op": UiWalker.CANCEL}
	match w.kind():
		&"confirm":
			action = {"op": UiWalker.NO}
		&"number":
			action = {"op": UiWalker.NUMBER, "value": 1}
		&"name":
			action = {"op": UiWalker.NAME, "text": NAME_TEXT}
		_:
			var depth: int = state["depth"]
			var values: Array[int] = w.enabled_values()
			if depth < 1 and (w.is_table() or not values.is_empty()):
				state["depth"] = depth + 1
				action = {"op": UiWalker.PICK, "value": 0 if w.is_table() else values[0]}
	return action


## 设施根菜单：上一条走完就换下一条；不可用的记下跳过；全部走完就离开设施。
func _root_step(
	w: UiWalker, facility: StringName, commands: Array, state: Dictionary, visited: Array[String]
) -> Dictionary:
	var next: int = state["next"]
	if state["picked"]:
		state["picked"] = false
		next += 1
	while next < commands.size() and next not in w.enabled_values():
		gut.p("%s/%s 当前不可用，跳过" % [facility, commands[next]])
		visited.append("%s/%s(禁用)" % [facility, commands[next]])
		next += 1
	state["next"] = next
	if next >= commands.size():
		return {"op": UiWalker.CANCEL}
	state["picked"] = true
	state["depth"] = 0
	w.where = "%s/%s" % [facility, commands[next]]
	visited.append(w.where)
	return {"op": UiWalker.PICK, "value": next}


func _port_for(facility: StringName) -> int:
	if facility != &"supply_port":
		return data.id_of(&"original:port:0")
	for location: PortLocation in session.ctx.state.port_locations:
		if NationDomain.ordinal(data, location.id) >= NationDomain.REGULAR_PORTS:
			return location.id
	return data.id_of(&"original:port:0")


func _command_total() -> int:
	var total: int = 0
	for facility: StringName in FacilityMenuFlow.COMMANDS:
		var commands: Array = FacilityMenuFlow.COMMANDS[facility]
		total += commands.size()
	return total
