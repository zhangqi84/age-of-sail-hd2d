# 验收：无（playtest-r1 夹具辅助）：开局走查驱动的城市、海上寻路与点击遮挡判断，只读不改状态。
extends RefCounted

const SEA_STEPS: Array[Vector2i] = [
	Vector2i(0, -1),
	Vector2i(1, -1),
	Vector2i(1, 0),
	Vector2i(1, 1),
	Vector2i(0, 1),
	Vector2i(-1, 1),
	Vector2i(-1, 0),
	Vector2i(-1, -1),
]


## 4 向 BFS 到某设施的门；blocked 是要绕开的格子（人物周围），门格本身不可走也算终点。
static func city_path(
	city: CityService, map: CityMapDef, start: Vector2i, building: int, blocked: Dictionary
) -> Array[Vector2i]:
	var goals: Dictionary = {}
	for door: Dictionary in map.doors:
		var x: int = door["x"]
		var y: int = door["y"]
		if door["building_id"] == building:
			goals[Vector2i(x, y)] = true
	var previous: Dictionary = {start: start}
	var queue: Array[Vector2i] = [start]
	var head: int = 0
	while head < queue.size():
		var cell: Vector2i = queue[head]
		head += 1
		if goals.has(cell):
			var path: Array[Vector2i] = [cell]
			while cell != start:
				cell = previous[cell]
				path.push_front(cell)
			return path
		for delta: Vector2i in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
			var next: Vector2i = cell + delta
			if previous.has(next) or blocked.has(next):
				continue
			if not (city.is_walkable(next) or goals.has(next)):
				continue
			previous[next] = cell
			queue.append(next)
	return []


## 从 cell 看，周边（PORT_NEIGHBORS）有没有能靠的已知港（首港除外）；没有返回 -1。
static func port_near(ctx: FlowContext, cell: Vector2i, home_port: int) -> int:
	var ports: Array[PortDef] = []
	for identifier: int in ctx.data.ids(&"ports"):
		ports.append(ctx.data.port(identifier))
	var known: Array[int] = []
	for location: PortLocation in ctx.state.port_locations:
		if location.known and location.id != home_port:
			known.append(location.id)
	for offset: Vector2i in ArrivalRules.PORT_NEIGHBORS:
		var port: int = ArrivalRules.port_at(cell + offset, ctx.data.world_map(), ports, known)
		if port >= 0:
			return port
	return -1


## 8 向 BFS 找最近一个能靠的已知港（首港除外），半径受限。
## 返回 {"path": Array[Vector2i], "port": int}；找不到时 path 为空。
static func sea_path(ctx: FlowContext, start: Vector2i, home_port: int) -> Dictionary:
	var voyage: VoyageService = ctx.services.voyage
	var previous: Dictionary = {start: start}
	var queue: Array[Vector2i] = [start]
	var head: int = 0
	while head < queue.size() and head < 400000:
		var cell: Vector2i = queue[head]
		head += 1
		var port: int = port_near(ctx, cell, home_port)
		if port >= 0:
			var path: Array[Vector2i] = [cell]
			while cell != start:
				cell = previous[cell]
				path.push_front(cell)
			return {"path": path, "port": port}
		for delta: Vector2i in SEA_STEPS:
			var next: Vector2i = cell + delta
			if previous.has(next) or not voyage.is_passable(next):
				continue
			previous[next] = cell
			queue.append(next)
	return {"path": [] as Array[Vector2i], "port": -1}


## 点处有没有界面控件挡着（底部状态条、侧栏等）；铺满全屏的透明容器不算。
static func covered(top: Node, point: Vector2, screen: Rect2) -> bool:
	var stack: Array[Node] = [top]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is Node3D:
			continue
		var control: Control = node as Control
		if control != null:
			if not control.is_visible_in_tree():
				continue
			var rect: Rect2 = control.get_global_rect()
			if (
				control.mouse_filter == Control.MOUSE_FILTER_STOP
				and rect.has_point(point)
				and rect.size.x * rect.size.y < screen.size.x * screen.size.y * 0.5
			):
				return true
		stack.append_array(node.get_children())
	return false


static func find_slider(node: Node) -> HSlider:
	for child: Node in node.get_children():
		var slider: HSlider = child as HSlider
		if slider == null:
			slider = find_slider(child)
		if slider != null and slider.is_visible_in_tree():
			return slider
	return null


static func first_button(node: Node) -> Button:
	if node == null:
		return null
	for child: Node in node.find_children("*", "Button", true, false):
		var button: Button = child as Button
		if button.is_visible_in_tree() and not button.disabled:
			return button
	return null


## 返回按钮挂的选项；“返回”等按钮没有 option 元数据（get_meta 默认 null 时引擎仍会报 ERROR）。
static func option_of(button: Button) -> MenuOption:
	if not button.has_meta(&"option"):
		return null
	return button.get_meta(&"option")


static func option_labels(ui: GameUi) -> String:
	var labels: Array[String] = []
	for button: Button in ui._buttons:
		labels.append(button.text)
	return "、".join(labels)


static func pub_recruit_enabled(ctx: FlowContext) -> bool:
	return FacilityMenuFlow.command_enabled(
		ctx, &"pub", &"recruit_crew", ctx.state.world.current_port_id
	)


## 第一个挂了选项且可点的菜单按钮；没有返回 null。
static func first_option(ui: GameUi) -> Button:
	for button: Button in ui._buttons:
		if option_of(button) != null and not button.disabled:
			return button
	return null


## 本局诊断：strict 为 true 取严格模式缺图，否则取 error 级诊断。
static func diagnostics(strict: bool) -> Array:
	var result: Array = []
	for entry: Dictionary in Diagnostics.history():
		var missing: bool = entry["code"] == &"art.strict_missing"
		if strict and missing:
			result.append(str(entry["data"]).left(160))
		elif not strict and not missing and str(entry.get("level", "")) in ["error", "ERROR"]:
			result.append({"code": str(entry["code"]), "data": str(entry["data"]).left(200)})
	return result
