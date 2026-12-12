# 验收：无（RC-452 主导 12-05：面板缩放后与底边提示条相交，提示条被盖住半截、露一截出来）
# 设施里盖着的整屏子画面（造船选材、改造舱室、码头补给、队形变更等 UiScreen）缩放、排版都在延后的一帧里定，
# 提示条摆放时还看不到它们的最终范围。这里每帧按宿主给的原位重核一次：与子画面占用的范围相交时，
# 提示条让到面板下方；让不开（下方放不下）就整条收起，不许半遮。没有子画面盖着时不动。
class_name HintGuard
extends Node

## 让到面板下方时与面板的间距（1920 设计值）。
const GAP: float = 8.0

var hints: HdKeyHints
## 返回当前盖着的子画面（Array[Control]）。
var covers: Callable
## 宿主摆好的原位（提示条父节点内坐标）与 1920 基准倍率。
var home: Vector2 = Vector2.ZERO
var k: float = 1.0


func _init(target: HdKeyHints, source: Callable) -> void:
	name = "HintGuard"
	hints = target
	covers = source


func settle(base: Vector2, scale_k: float) -> void:
	home = base
	k = scale_k
	apply()


func _process(_delta: float) -> void:
	apply()


func apply() -> void:
	if not is_instance_valid(hints) or not covers.is_valid():
		return
	var list: Array[Control] = covers.call()
	if list.is_empty():
		hints.blocked = false
		return
	hints.position = home
	var safe: Rect2 = DisplayLayout.safe_rect(hints.get_viewport_rect().size)
	var hidden: bool = false
	for screen: Control in list:
		if not is_instance_valid(screen) or not screen.is_visible_in_tree():
			continue
		if screen is UiScreen and (screen as UiScreen).owns_hints():
			hidden = true
			continue
		var block: Rect2 = PanelFit.occupied(screen)
		var rect: Rect2 = hints.get_global_rect()
		if not block.has_area() or not block.intersects(rect):
			continue
		var below: float = block.end.y + GAP * k
		if below + rect.size.y <= safe.end.y:
			hints.global_position.y = roundf(below)
		else:
			hidden = true
	hints.blocked = hidden
