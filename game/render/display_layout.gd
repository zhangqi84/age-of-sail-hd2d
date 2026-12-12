# PR-1：世界像素缩放与原生分辨率UI分开；没有规则坐标转换。
class_name DisplayLayout
extends RefCounted

## 安全区来源（#209可注入）：返回[显示安全区Rect2i, 屏幕尺寸Vector2i, 是否移动端bool]。
## 未注入时读DisplayServer；测试或平台适配可注入固定刘海屏数据，用完调用reset_safe_area_source。
static var _safe_area_source: Callable = Callable()


## #290：安全区内居中放置1280×720设计画布；背景仍独立裁切铺满。
static func design_rect(viewport: Vector2) -> Rect2:
	var safe: Rect2 = safe_rect(viewport)
	var factor: float = minf(safe.size.x / 1280.0, safe.size.y / 720.0)
	var area: Vector2 = Vector2(1280, 720) * factor
	return Rect2(safe.get_center() - area * 0.5, area)


static func pixel_scale(viewport: Vector2) -> float:
	# #124：世界画布448高，底部112原生像素留给触控；窄屏也不能裁掉操作区。
	var ratio: float = maxf(0.25, minf(viewport.x / 640.0, (viewport.y - 112.0) / 448.0))
	var integer: float = roundf(ratio)
	return integer if integer >= 1.0 and integer <= ratio and ratio - integer < 0.08 else ratio


static func set_safe_area_source(source: Callable) -> void:
	_safe_area_source = source


static func reset_safe_area_source() -> void:
	_safe_area_source = Callable()


static func safe_rect(viewport: Vector2) -> Rect2:
	if _safe_area_source.is_valid():
		var sample: Array = _safe_area_source.call()
		if (
			sample.size() == 3
			and sample[0] is Rect2i
			and sample[1] is Vector2i
			and sample[2] is bool
		):
			var display: Rect2i = sample[0]
			var screen: Vector2i = sample[1]
			var mobile: bool = sample[2]
			return safe_rect_from(viewport, display, screen, mobile)
		Diagnostics.warn(&"render.safe_area_source_invalid", {"size": sample.size()})
	return safe_rect_from(
		viewport,
		DisplayServer.get_display_safe_area(),
		DisplayServer.screen_get_size(),
		OS.has_feature("mobile")
	)


## 纯函数：把屏幕坐标的安全区换算到viewport坐标，并约束在viewport之内。
static func safe_rect_from(
	viewport: Vector2, display: Rect2i, screen: Vector2i, mobile: bool
) -> Rect2:
	var full: Rect2 = Rect2(Vector2.ZERO, viewport)
	# 桌面安全区是屏幕坐标，窗口内采用完整viewport。
	if display.size == Vector2i.ZERO or not mobile:
		return full
	if screen.x <= 0 or screen.y <= 0:
		return full
	var factor: Vector2 = viewport / Vector2(screen)
	var mapped: Rect2 = Rect2(Vector2(display.position) * factor, Vector2(display.size) * factor)
	var clipped: Rect2 = full.intersection(mapped)
	# 异常数据（安全区在屏幕外）时退回完整viewport，避免界面尺寸为零。
	return clipped if clipped.has_area() else full
