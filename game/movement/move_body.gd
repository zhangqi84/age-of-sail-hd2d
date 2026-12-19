# DEC-MOVE-CONTINUOUS（RC-095，用户 2026-10-28：“按一下方向键要立刻走动，松开要立刻停止，不能有延迟”）：
# 人物在画面上的连续移动。城市与海上共用；纯数学，不依赖场景树，可无头测。
# 坐标以格为单位，格 (x, y) 的格心是 (x+0.5, y+0.5)。与 core 交换位置时用原版的 1/60 格分数
# （MoveRules：0–59，满 60 进一格；城市 CityWalkState.fraction 用同一单位）。
# 规则仍按格结算：step() 报告本帧依次越过的格界（每条一项，四方向单位位移），调用方据此每条向流程提交一步。
class_name MoveBody
extends RefCounted

## 一格的分数单位（原版海上 MoveRules 的 60）。
const FRACTION: int = 60
## 每帧位移拆成不超过半径一半的小段，快速移动时不穿墙、不漏报格界。
const SUBSTEP_RATIO: float = 0.5

## 圆心（格）。
var position: Vector2 = Vector2(0.5, 0.5)
## 速度（格/秒）。
var velocity: Vector2 = Vector2.ZERO
## 脚底圆的半径（格）。
var radius: float = 0.3
## 满速（格/秒）：每格 0.3 秒（用户定）。
var max_speed: float = 1.0 / 0.3
## 从静止加到满速、从满速减到零的秒数。
var accel_time: float = 0.05
var decel_time: float = 0.05
## 转角修正最多把人往侧向推多少格（CornerAssist）。
var corner_assist: float = 0.35


## 摆到格 cell，格内位置为 fraction（1/60 格，缺省格心）；速度清零。读档、进城时用。
func place(cell: Vector2i, fraction: Vector2i = Vector2i(FRACTION / 2, FRACTION / 2)) -> void:
	position = Vector2(cell) + Vector2(fraction) / float(FRACTION)
	velocity = Vector2.ZERO


## 圆心所在的格（规则按这一格结算）。
func cell() -> Vector2i:
	return Vector2i(floori(position.x), floori(position.y))


## 圆心的格内位置（1/60 格，0–59）。
func fraction() -> Vector2i:
	var inside: Vector2 = (position - Vector2(cell())) * FRACTION
	return Vector2i(
		clampi(floori(inside.x), 0, FRACTION - 1), clampi(floori(inside.y), 0, FRACTION - 1)
	)


## 立刻停下（提交的一步触发了对话、菜单或进门）。
func stop() -> void:
	velocity = Vector2.ZERO


## 是否在动。
func moving() -> bool:
	return velocity != Vector2.ZERO


## 按输入 wish（长度 0–1：键盘八方向为单位向量，摇杆按推杆幅度）推进 delta 秒；solid(cell) -> bool 给出墙格。
## 返回本帧依次越过的格界：每条一项，值为上下左右的单位位移，与 CityWalkRules.DIRECTIONS 一致。
func step(delta: float, wish: Vector2, solid: Callable) -> Array[Vector2i]:
	var crossings: Array[Vector2i] = []
	if delta <= 0.0:
		return crossings
	wish = wish.limit_length(1.0)
	if wish != Vector2.ZERO:
		wish = CornerAssist.adjust(position, wish, radius, corner_assist, solid)
		wish = _wall_slide(position, wish, radius, max_speed * delta, solid)
	var target: Vector2 = wish * max_speed
	if wish != Vector2.ZERO:
		# 转向、斜向当帧生效：方向直接换成输入方向，只对快慢做加减速。
		velocity = wish.normalized() * velocity.length()
	var speeding: bool = target.length() > velocity.length() + 0.0001
	var seconds: float = accel_time if speeding else decel_time
	var rate: float = max_speed / seconds if seconds > 0.0 else INF
	velocity = velocity.move_toward(target, rate * delta)
	if velocity == Vector2.ZERO:
		return crossings
	var motion: Vector2 = velocity * delta
	var pieces: int = maxi(1, ceili(motion.length() / (radius * SUBSTEP_RATIO)))
	var pushed: Vector2 = Vector2.ZERO
	for piece: int in pieces:
		var before: Vector2i = cell()
		var resolved: Array = MoveCollider.resolve(position + motion / pieces, radius, solid)
		position = resolved[0]
		var push: Vector2 = resolved[1]
		pushed += push
		_record(before, cell(), solid, crossings)
	if pushed != Vector2.ZERO:
		# 顶着墙的那个分量不再累计（贴墙滑动只留切向速度），松手、转向时不会先“卸掉”顶墙的速度。
		var normal: Vector2 = pushed.normalized()
		var into: float = velocity.dot(normal)
		if into < 0.0:
			velocity -= normal * into
	return crossings


## 贴墙斜走顺滑滑行：前探一步内撞墙且输入沿墙切向分量明显（≥35%）时，把方向投影到墙面切向并保持原输入幅值，
## 消除八向贴墙行走时的法向投影掉速；正顶墙或顶死墙角时不改方向，保留原版撞墙／撞人触发。
static func _wall_slide(
	center: Vector2, wish: Vector2, body_radius: float, step_dist: float, solid: Callable
) -> Vector2:
	var length: float = wish.length()
	if length <= 0.0001:
		return wish
	var probe: float = clampf(step_dist + 0.01, 0.02, body_radius * 0.35)
	var resolved: Array = MoveCollider.resolve(center + (wish / length) * probe, body_radius, solid)
	var push: Vector2 = resolved[1]
	if push == Vector2.ZERO:
		return wish
	var normal: Vector2 = push.normalized()
	if wish.dot(normal) >= 0.0:
		return wish
	var tangent: Vector2 = wish - normal * wish.dot(normal)
	if tangent.length() < length * 0.35:
		return wish
	return tangent.normalized() * length


## 记下从格 before 到格 after 越过的格界：两轴都变了时先报中间那格可走的一轴（不报穿墙角的路径）。
static func _record(
	before: Vector2i, after: Vector2i, solid: Callable, crossings: Array[Vector2i]
) -> void:
	var change: Vector2i = after - before
	if change == Vector2i.ZERO:
		return
	var horizontal: Vector2i = Vector2i(signi(change.x), 0)
	var vertical: Vector2i = Vector2i(0, signi(change.y))
	if change.x != 0 and change.y != 0:
		if solid.call(before + horizontal):
			crossings.append(vertical)
			crossings.append(horizontal)
		else:
			crossings.append(horizontal)
			crossings.append(vertical)
		return
	crossings.append(horizontal if change.x != 0 else vertical)
