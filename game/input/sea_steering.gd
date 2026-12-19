# #1904：自由转舵只在正常航行拍发命令。摇杆与船头保留连续角度，八向只供风力、避岸与存档使用。
class_name SeaSteering
extends RefCounted

const ARC_LIMIT: float = PI / 4.0
var enabled: bool = false:
	set(value):
		if enabled != value:
			clear()
		enabled = value
## 本步末船头、未完成的目标航向，均在世界 xz 平面。零向量表示无。
var facing: Vector2 = Vector2.ZERO
var aim: Vector2 = Vector2.ZERO
## 本步沿圆弧转过的角度，顺时针为正。
var sweep: float = 0.0


static func sector(direction: Vector2) -> int:
	return posmod(roundi(direction.angle() / ARC_LIMIT) + 2, 8)


func clear() -> void:
	facing = Vector2.ZERO
	aim = Vector2.ZERO
	sweep = 0.0


## 正在转弯时只更新目标，避免按键连发、摇杆微动不断截断补间和推进日历。
func redirect(goal: Vector2) -> bool:
	if aim == Vector2.ZERO and is_zero_approx(sweep):
		return false
	aim = Vector2.ZERO if facing.is_equal_approx(goal) else goal
	return true


func manual(command: SeaCommand, heading: int, goal: Vector2, voyage: VoyageControl) -> void:
	command.action = &"move"
	command.value = sector(goal)
	if not enabled:
		return
	if heading == 8 or (voyage.anchored and not voyage.auto_navigation):
		facing = goal
	elif facing == Vector2.ZERO or sector(facing) != heading:
		facing = Vector2(MoveRules.VECTORS[heading]).normalized()
	var remaining: float = facing.angle_to(goal)
	if is_equal_approx(absf(remaining), PI):
		remaining = PI  # 正好掉头固定右转
	sweep = clampf(remaining, -ARC_LIMIT, ARC_LIMIT)
	var chord: Vector2 = facing.rotated(sweep * 0.5)
	facing = facing.rotated(sweep).normalized()
	aim = goal
	if absf(remaining) <= ARC_LIMIT + 0.00001:
		facing = goal
		aim = Vector2.ZERO
	command.value = sector(facing)
	var scale: float = MoveRules.COURSE_SCALE / maxf(absf(chord.x), absf(chord.y))
	command.course = Vector2i((chord * scale).round())


## 漂航也沿摇杆留下的精细航向。八向直航恢复普通空拍，自动导航完全走原流程。
func drift(command: SeaCommand, heading: int, voyage: VoyageControl) -> void:
	if voyage.anchored or voyage.auto_navigation or heading == 8:
		clear()
	sweep = 0.0
	if aim != Vector2.ZERO:
		manual(command, heading, aim, voyage)
	elif (
		facing != Vector2.ZERO
		and sector(facing) == heading
		and not facing.is_equal_approx(Vector2(MoveRules.VECTORS[heading]).normalized())
	):
		manual(command, heading, facing, voyage)
	else:
		command.cancelled = true
