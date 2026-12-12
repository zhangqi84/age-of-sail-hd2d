# A3 T6 整屏工作台（分镜 §5；定稿帧 11 选材、12 改造舱室）：顶栏下一块羊皮纸大面板，顶边正中压一条卷轴标题。
# 只管面板与标题的摆放（1920 基准矩形乘界面倍率 k），面板里的内容由各视图自己排。
class_name HdWorkbench
extends RefCounted

## 面板四边内边距（1920 像素）。
const PAD: Vector2 = Vector2(48, 56)


## 在 view 上建面板（名 Bench）与卷轴标题（名 HdTitle）；返回面板，内容加进它唯一的子容器即可。
static func build(view: Control, art: ArtResolver, heading: String, k: float) -> PanelContainer:
	for old: Node in view.get_children():
		view.remove_child(old)
		old.queue_free()
	var bench: PanelContainer = PanelContainer.new()
	bench.name = "Bench"
	bench.mouse_filter = Control.MOUSE_FILTER_STOP
	bench.add_theme_stylebox_override(&"panel", HdPaper.panel(art, k, PAD))
	view.add_child(bench)
	if not heading.is_empty():
		var title: PanelContainer = HdWidgets.title(view, art, heading, k, 30)
		title.size_flags_horizontal = Control.SIZE_FILL
	return bench


## 按 1920 基准矩形摆面板，标题压在面板顶边正中。
static func place(view: Control, rect: Rect2, k: float) -> void:
	var bench: PanelContainer = view.get_node_or_null(^"Bench") as PanelContainer
	if bench == null:
		return
	bench.position = rect.position * k
	bench.size = rect.size * k
	PanelFit.reset(bench)
	var title: Control = view.get_node_or_null(^"HdTitle") as Control
	if title != null:
		PanelFit.reset(title)
		title.reset_size()
		var middle: float = (rect.position.x + rect.size.x / 2.0) * k
		title.position = Vector2(
			middle - title.size.x / 2.0, rect.position.y * k - title.size.y / 2.0
		)
	# RC-452（用户 12-05）：面板按 1920 设计矩形乘界面倍率，125% 起超出屏幕（选材右缘约 2366、下缘约 1245）。
	# 放不下就面板连卷轴标题一起等比缩小到放得下；顶边留在原处（顶栏下方），只往下、往左右收。
	var blocks: Array[Control] = [bench]
	var top: float = bench.global_position.y
	if title != null:
		blocks.append(title)
		top = minf(top, title.global_position.y)
	var area: Rect2 = PanelFit.bounds(view.get_viewport_rect().size)
	area = Rect2(area.position.x, top, area.size.x, maxf(1.0, area.end.y - top))
	PanelFit.fit_group(blocks, area, true)
