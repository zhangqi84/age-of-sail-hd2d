# MOD08:DOS:EXPLORE:RULE:lookout/far-visible：近框绕过雾/视窗/随机；远处首候选失败即停。
class_name LookoutRules
extends RefCounted


## 0=不可见/跳过，1=发现，-1=远候选随机失败（调用方必须停止本轮扫描）。
static func detect(
	origin: Vector2i,
	candidate: Vector2i,
	view: Rect2i,
	radius: int,
	fog: bool,
	intuition: int,
	rng: GameRng
) -> int:
	var delta: Vector2i = (origin - candidate).abs()
	var distance: int = maxi(delta.x, delta.y)
	if distance <= 2:
		return 1
	if distance > maxi(2, radius) or fog or not view.has_point(candidate):
		return 0
	return 1 if rng.roll(200, &"world.lookout") < intuition else -1
