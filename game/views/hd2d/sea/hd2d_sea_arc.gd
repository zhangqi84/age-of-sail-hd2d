# #1904：自由转舵。规则提交的两点是弧的端点，步内按圆弧插值，不再用固定时长追逐每段直线。
class_name Hd2dSeaArc
extends RefCounted

var _start: Vector3
var _delta: Vector3
var _bow: Vector2
var _angle: float = 0.0
var _chord: Vector2
var _half_sine: float


func _init(start: Vector3, end: Vector3, bow: Vector2, angle: float) -> void:
	_start = start
	_delta = end - start
	_bow = bow
	_angle = angle
	_half_sine = sin(angle * 0.5)
	# 只弯曲沿本步航向的分量。侧向海流和贴岸修正仍按实际位移叠加。
	var axis: Vector2 = bow.rotated(angle * 0.5)
	_chord = axis * maxf(0.0, axis.dot(Vector2(_delta.x, _delta.z)))


static func active(view: Hd2dSeaView) -> bool:
	return (
		view.controls.steering.enabled
		and not view.session.ctx.state.voyage.auto_navigation
		and not view.seam.active()
	)


static func motion(view: Hd2dSeaView, start: Vector3, end: Vector3, heading: int) -> Callable:
	var ship: Hd2dSeaShip = view.player
	if not active(view):
		Hd2dSeaFleetLayer.steer_step(ship, start, end, heading)
		return func(w: float) -> void: view._place_ship(start.lerp(end, view._pace.ease(w)))
	var helm: SeaSteering = view.controls.steering
	var bow: Vector2 = ship.facing()
	var turn: float = 0.0
	if helm.facing != Vector2.ZERO:
		# 从实际船头接入，避免接管自动导航或海流侧移后第一帧先向反方向跳。
		turn = bow.angle_to(helm.facing)
		if is_equal_approx(absf(turn), PI):
			turn = PI
	elif not start.is_equal_approx(end):
		turn = bow.angle_to(Vector2(MoveRules.VECTORS[posmod(heading, 8)]))
	var arc: Hd2dSeaArc = Hd2dSeaArc.new(start, end, bow, turn)
	return func(w: float) -> void:
		ship.turn_to(arc.direction_at(w), true)
		view._place_ship(arc.position_at(w))


func position_at(t: float) -> Vector3:
	var point: Vector3 = _start + _delta * t
	if t <= 0.0 or t >= 1.0 or absf(_half_sine) < 0.0001:
		return point
	# 子弦与整弦之比为两半角正弦之比，不用大半径圆心，避免远洋坐标精度损失。
	var arc: Vector2 = (
		_chord.rotated((t - 1.0) * _angle * 0.5) * (sin(t * _angle * 0.5) / _half_sine)
	)
	var bend: Vector2 = arc - _chord * t
	return point + Vector3(bend.x, 0.0, bend.y)


func direction_at(t: float) -> Vector2:
	return _bow.rotated(t * _angle)
