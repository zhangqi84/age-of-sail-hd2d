# RC-452：整屏面板在当前界面倍率下放不下时，整块等比缩小到放得下（用户 12-05：“150% 那个还要改，现在读档
# 还是展示不全，应该适配缩小，展示效果接近 125% 的状态”）。效果等同把这块面板的倍率降到能放下的最大值；
# 放得下时不缩、位置不动。缩放挂在节点的 scale 上（输入坐标、焦点由引擎按变换换算），面板自己的排版代码不变。
class_name PanelFit
extends RefCounted

## 放不下时与安全区四边至少留的空白（1920 设计值，按窗口缩放）。
const MARGIN: float = 16.0
## 记下节点未缩放时的位置（整屏子画面的根节点平时不由排版代码重设位置）。
const HOME: StringName = &"panel_fit_home"


## 撤销上次的缩放与位移；排版前调用，排版代码按原倍率重排。
static func reset(node: Control) -> void:
	if not is_instance_valid(node):
		return
	if node.has_meta(HOME):
		node.position = node.get_meta(HOME)
		node.remove_meta(HOME)
	node.scale = Vector2.ONE


## 让 node 里 content（node 本地坐标、未缩放）整块落在 bounds（全局坐标）内：放不下时以 node 左上角为
## 原点等比缩小，并把缩小后的内容移进 bounds，尽量保持原中心；放得下时不缩。返回所用缩放（≤1）。
## 调用方在本次排版前先 reset（排版代码按原倍率重摆位置），排完再调本函数。
static func fit(node: Control, content: Rect2, bounds: Rect2, keep_top: bool = false) -> float:
	if not is_instance_valid(node) or not content.has_area() or not bounds.has_area():
		return 1.0
	node.scale = Vector2.ONE
	var origin: Vector2 = node.global_position
	var shown: Rect2 = Rect2(origin + content.position, content.size)
	if bounds.encloses(shown):
		return 1.0
	var scale: float = minf(
		1.0, minf(bounds.size.x / content.size.x, bounds.size.y / content.size.y)
	)
	var size: Vector2 = content.size * scale
	var top_left: Vector2 = shown.get_center() - size * 0.5
	if keep_top:
		top_left.y = shown.position.y
	top_left.x = clampf(
		top_left.x, bounds.position.x, maxf(bounds.position.x, bounds.end.x - size.x)
	)
	top_left.y = clampf(
		top_left.y, bounds.position.y, maxf(bounds.position.y, bounds.end.y - size.y)
	)
	if not node.has_meta(HOME):
		node.set_meta(HOME, node.position)
	node.scale = Vector2.ONE * scale
	node.global_position = top_left - content.position * scale
	return scale


## 安全区内缩 MARGIN 后的可用区（全局坐标）。
static func bounds(viewport: Vector2) -> Rect2:
	var safe: Rect2 = DisplayLayout.safe_rect(viewport)
	var gap: float = MARGIN * minf(viewport.x / 1920.0, viewport.y / 1080.0)
	return safe.grow(-gap)


## 几块并排的面板（如设施命令列快照、名单、详情卡）一起等比缩小：以它们（未缩放）外接矩形为整体，放不下时
## 各块按同一比例缩小、相对位置不变，整体移进 bounds（keep_top 时顶边不动）；放得下不动。调用前各块已
## reset 并按原倍率摆好。
static func fit_group(nodes: Array[Control], bounds: Rect2, keep_top: bool = false) -> float:
	var live: Array[Control] = []
	var union: Rect2 = Rect2()
	for node: Control in nodes:
		if not is_instance_valid(node) or not node.visible:
			continue
		node.scale = Vector2.ONE
		var rect: Rect2 = Rect2(
			node.global_position, node.size.max(node.get_combined_minimum_size())
		)
		union = rect if live.is_empty() else union.merge(rect)
		live.append(node)
	if live.is_empty() or not union.has_area() or bounds.encloses(union):
		return 1.0
	var scale: float = minf(1.0, minf(bounds.size.x / union.size.x, bounds.size.y / union.size.y))
	var size: Vector2 = union.size * scale
	var top_left: Vector2 = union.get_center() - size * 0.5
	if keep_top:
		top_left.y = union.position.y
	top_left.x = clampf(
		top_left.x, bounds.position.x, maxf(bounds.position.x, bounds.end.x - size.x)
	)
	top_left.y = clampf(
		top_left.y, bounds.position.y, maxf(bounds.position.y, bounds.end.y - size.y)
	)
	for node: Control in live:
		var offset: Vector2 = node.global_position - union.position
		if not node.has_meta(HOME):
			node.set_meta(HOME, node.position)
		node.scale = Vector2.ONE * scale
		node.global_position = top_left + offset * scale
	return scale


## 整屏子画面（UiScreen）用：view 的可见子块（铺满全屏的底图、压暗层不算）外接矩形放不下时，整个 view 以
## 左上角为原点等比缩小并移进可用区，顶边尽量不动（不往上压顶栏）。view 的 _rebuild 开头先 reset(view)，
## 结尾调本函数（或 call_deferred，各出口都能赶上）。
static func fit_screen(view: Control) -> float:
	if not is_instance_valid(view) or not view.is_inside_tree():
		return 1.0
	var viewport: Vector2 = view.get_viewport_rect().size
	var content: Rect2 = _blocks(view, Vector2.ZERO, viewport, 2)
	reset(view)
	if not content.has_area():
		return 1.0
	var area: Rect2 = bounds(viewport)
	var top: float = view.global_position.y + content.position.y
	if top > area.position.y:
		area = Rect2(area.position.x, top, area.size.x, maxf(1.0, area.end.y - top))
	return fit(view, content, area, true)


## parent 下可见子块（parent 本地坐标）的外接矩形。铺满全屏或零尺寸的子节点不算一块：它是底图、压暗层或外壳，
## 往下一层取它里面的子块（depth 层为止）。
static func _blocks(parent: Control, offset: Vector2, viewport: Vector2, depth: int) -> Rect2:
	var result: Rect2 = Rect2()
	for child: Node in parent.get_children():
		var item: Control = child as Control
		if item == null or not item.visible or item.top_level:
			continue
		var rect: Rect2 = Rect2(
			offset + item.position, item.size.max(item.get_combined_minimum_size()) * item.scale
		)
		# 零尺寸的外壳（如 FleetPanelShell）本身不占地方，面板在它下面一层：同铺满全屏的一样往里取。
		var shell: bool = not rect.has_area()
		if shell or _backdrop(rect, viewport):
			if depth <= 0:
				continue
			rect = _blocks(item, offset + item.position, viewport, depth - 1)
		if not rect.has_area():
			continue
		result = rect if not result.has_area() else result.merge(rect)
	return result


## 铺满全屏的底图、压暗层：贴着原点、与屏幕同大（±2%）。比屏幕还大、又不在原点的是放不下的面板，不是底图
## （RC-452 实拍 150%：舰队人事面板 2160×1218 被当成底图跳过，没缩）。
static func _backdrop(rect: Rect2, viewport: Vector2) -> bool:
	var near: Vector2 = viewport * 0.02
	return (
		absf(rect.position.x) <= near.x
		and absf(rect.position.y) <= near.y
		and absf(rect.size.x - viewport.x) <= near.x
		and absf(rect.size.y - viewport.y) <= near.y
	)


## view 里各块实际占用的外接矩形（全局坐标，含各级缩放）；没有可见块时为空。提示条让位用（HintGuard）。
static func occupied(view: Control) -> Rect2:
	if not is_instance_valid(view) or not view.is_inside_tree():
		return Rect2()
	var local: Rect2 = _blocks(view, Vector2.ZERO, view.get_viewport_rect().size, 2)
	if not local.has_area():
		return Rect2()
	return view.get_global_transform() * local
