# 验收：无（交付门槛·帧率：frame_bench 与 scene_frame_bench 共用的帧时间统计与环境记录，非业务验收）
# 口径（主导 11-22）：平均 FPS、1% 低帧（最慢 1% 帧的平均 FPS）、p50/p95/p99、最差帧时间、掉帧率全部保留；
# 垂直同步、帧率上限、刷新率写进报告，避免 60 封顶把平均压在 59.x 上误判。
class_name PerfFrameStats
extends RefCounted

const BUDGET_USEC: int = 16667


## samples：逐帧间隔（微秒），可乱序；period_usec：一个刷新周期（掉帧＝间隔超过 1.5 个周期）。
static func summarize(samples: PackedInt64Array, period_usec: int) -> Dictionary:
	var sorted: PackedInt64Array = samples.duplicate()
	sorted.sort()
	var count: int = sorted.size()
	if count == 0:
		return {"frames": 0}
	var total: int = 0
	var over: int = 0
	var dropped: int = 0
	for value: int in sorted:
		total += value
		over += 1 if value > BUDGET_USEC else 0
		dropped += 1 if value * 2 > period_usec * 3 else 0
	# 1% 低帧：最慢的 1%（至少 1 帧）帧的平均 FPS。
	var slow: int = maxi(1, ceili(count * 0.01))
	var slow_total: int = 0
	for index: int in range(count - slow, count):
		slow_total += sorted[index]
	return {
		"frames": count,
		"mean_fps": count / (total / 1000000.0),
		"low_1pct_fps": slow / (slow_total / 1000000.0),
		"p50_ms": percentile(sorted, 0.50),
		"p95_ms": percentile(sorted, 0.95),
		"p99_ms": percentile(sorted, 0.99),
		"max_ms": sorted[count - 1] / 1000.0,
		"worst_ms": sorted[count - 1] / 1000.0,
		"over_budget_pct": 100.0 * over / count,
		"dropped_pct": 100.0 * dropped / count,
	}


static func percentile(sorted: PackedInt64Array, fraction: float) -> float:
	var position: int = clampi(ceili(fraction * sorted.size()) - 1, 0, sorted.size() - 1)
	return sorted[position] / 1000.0


## 测量环境：垂直同步模式名、帧率上限（0＝不限）、刷新率、显卡与系统。
static func environment() -> Dictionary:
	var vsync: int = DisplayServer.window_get_vsync_mode()
	var names: Dictionary = {
		DisplayServer.VSYNC_DISABLED: "disabled",
		DisplayServer.VSYNC_ENABLED: "enabled",
		DisplayServer.VSYNC_ADAPTIVE: "adaptive",
		DisplayServer.VSYNC_MAILBOX: "mailbox",
	}
	return {
		"renderer": RenderingServer.get_current_rendering_method(),
		"driver": RenderingServer.get_current_rendering_driver_name(),
		"adapter": RenderingServer.get_video_adapter_name(),
		"engine": Engine.get_version_info().get("string", ""),
		"os": OS.get_name() + " " + OS.get_version(),
		"cpu": OS.get_processor_name(),
		"vsync": vsync,
		"vsync_mode": names.get(vsync, str(vsync)),
		"max_fps": Engine.max_fps,
		"refresh_hz": DisplayServer.screen_get_refresh_rate(),
		"screen_scale": DisplayServer.screen_get_scale(),
		# Windows 上 screen_get_scale 恒为 1；缩放比例看 DPI（96＝100%，192＝200%）。窗口尺寸、
		# 根视口都按物理像素（工程 allow_hidpi），所以报告的 pixels 就是实际渲染像素。
		"screen_dpi": DisplayServer.screen_get_dpi(),
		"screen_size": [DisplayServer.screen_get_size().x, DisplayServer.screen_get_size().y],
	}


## 单行摘要（日志 grep 用）：前缀、舞台、像素与各统计。
static func line(prefix: String, row: Dictionary) -> String:
	return (
		"%s %s %dx%d fps=%.1f low1=%.1f p50=%.2fms p95=%.2fms p99=%.2fms worst=%.2fms dropped=%.2f%%"
		% [
			prefix,
			row.get("stage", ""),
			row["pixels"][0],
			row["pixels"][1],
			row["mean_fps"],
			row["low_1pct_fps"],
			row["p50_ms"],
			row["p95_ms"],
			row["p99_ms"],
			row["worst_ms"],
			row["dropped_pct"],
		]
	)
