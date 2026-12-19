# DEC-MOVE-CONTINUOUS 第 2 期（RC-095，用户 2026-10-28：“按一下方向键要立刻走动，松开要立刻停止，不能有延迟；
# 鼠标点一下要立刻往目标方向走，不能卡顿”）：城市主角在画面上连续移动（MoveBody），规则仍按格结算。
# - 每越过一条格界记一步，视图在城市流程等输入时逐条交给规则（CityWalkFlow 照常走 CityWalkRules.step、
#   路人更新、门判定）；规则走到的格与画面不一致（撞人侧滑、碰壁旁路）时把画面拉过去，偏差在一步的时间里渐消。
# - 顶着墙或人推不动时，每 BUMP_SECONDS 交一次那个方向的一步：原版碰壁旁路与撞人提示（每 10 次一句台词）照旧。
# - 鼠标点选：按格寻路后经 PathSmoother 拉直，PathFollower 每帧给方向；中途按方向键就放弃路径。
class_name Hd2dCityWalker
extends RefCounted

## 推不动时交一步的间隔（秒）：与连续走一格的时间相同。
const BUMP_SECONDS: float = 0.3
## 速度低于满速的这个比例、又有输入时算推不动。
const STUCK_RATIO: float = 0.2
## 城内跑步速度（格/秒，用户 2026-12-15 反馈第 2 批 1-A：原版 1/0.3 的 1.8 倍＝6.0 格/秒）。
const RUN_SPEED: float = 6.0
## 城内慢走相对跑步的比例：慢走 2.4 格/秒（低于动画跑步门槛 3.0 m/s，走跑动作与速度层次分明）。
const WALK_PACE: float = 0.4
## 城内转角顺滑修正最大侧推（格）：高速跑图擦墙角不卡停，仍小于半格不误吸远处门洞。
const CITY_CORNER_ASSIST: float = 0.42
## 朝向滞回（行走专项 B1）：斜走时另一轴的速度超过当前朝向轴的这么多倍才换朝向，正斜向不来回翻面；
## 0 时按速度主轴（改前）。缺省 1.5（用户 2026-11-10 选定方案丙）。
static var facing_hysteresis: float = 1.5
## 重做帧角色的朝向规则（行走专项，用户 2026-11-10 认可 v8）：不小于 0 时按归一化速度“前后 > 左右 + 偏置”
## 才用正面、背面帧，否则用左右帧（斜走用侧面帧），无状态、不用滞回；小于 0 时按滞回（旧帧）。
## 城市视图按主角帧序列的 gait.facing_side_bias 设定。
var facing_side_bias: float = -1.0

## 本帧跑还是走（DEC-CITY-RUN-18X：默认跑，按住 Shift／RT 慢走；左键走、右键跑），视图每帧写：方向键、摇杆按输入层的档位，
## 点选按那一次点击的档位 path_run。只影响快慢与步态，规则仍按格结算。
var run: bool = true
var path_run: bool = false
var body: MoveBody = _city_body()
var follower: PathFollower = PathFollower.new()
## 等规则结算的步：[方向（CityWalkRules.DIRECTIONS 下标）, 画面走到的格]。
var _steps: Array[Array] = []
## 规则交还、还没对上的步（已交给规则、等 play_step 回报的格）。
var _expected: Array[Vector2i] = []
var _bump_wait: float = 0.0
## 画面与规则对不上时的显示偏差（格），一步的时间内渐消。
var _offset: Vector2 = Vector2.ZERO
## 上一次的朝向轴（单位向量）；静止时为零。
var _facing_axis: Vector2i = Vector2i.ZERO


## 城市主角的移动体：松手当帧速度归零（主导 2026-10-29：“松手当帧速度为 0”），起步仍有 0.05 秒加速。
static func _city_body() -> MoveBody:
	var made: MoveBody = MoveBody.new()
	made.max_speed = RUN_SPEED
	made.decel_time = 0.0
	made.corner_assist = CITY_CORNER_ASSIST
	return made


## 摆到格 cell（进城、换港、读档、传送）；清掉未结算的步与路径。
func place(cell: Vector2i, fraction: Vector2i = Vector2i(30, 30)) -> void:
	body.place(cell, fraction)
	_steps.clear()
	_expected.clear()
	follower.clear()
	_offset = Vector2.ZERO
	_bump_wait = 0.0
	_facing_axis = Vector2i.ZERO


## 显示位置（格，含偏差）：格心为 x + 0.5。
func shown() -> Vector2:
	return body.position + _offset


## 本档的最高速度（格/秒）。
func top_speed() -> float:
	return body.max_speed if run else body.max_speed * WALK_PACE


## 有没有等规则结算的步。
func pending() -> bool:
	return not _steps.is_empty()


## 规则走到格 cell 时画面对不上，该不该交给 settled：下一步本来就到这格（穿过格角，圆心已在
## 前面），或点选路径中规则走岔（侧滑、撞人），走回去比瞬移好看。键盘、手柄走岔仍由视图当场摆正。
func settling(cell: Vector2i) -> bool:
	if _expected.is_empty():
		return not _steps.is_empty()
	return _expected[0] == cell or follower.active()


## 取下一步交给规则（方向下标）；没有时为 -1。
func next() -> int:
	if _steps.is_empty():
		return -1
	var step: Array = _steps.pop_front()
	var cell: Vector2i = step[1]
	_expected.append(cell)
	return step[0]


## 推进 delta 秒。wish 为方向输入（键盘、手柄；路径跟随中没有输入时用路径方向），solid 给出挡路的格；
## can_move 为假（城市流程不在等输入：对话、菜单、进门）时原地停下。
func update(delta: float, wish: Vector2, solid: Callable, can_move: bool) -> void:
	_offset = _offset.move_toward(Vector2.ZERO, delta / BUMP_SECONDS)
	if not can_move:
		body.stop()
		_bump_wait = 0.0
		return
	if wish != Vector2.ZERO:
		follower.clear()
	elif follower.active():
		wish = follower.wish(body.position, top_speed() * delta)
	# 一帧越过两条格界（穿过格角）时，第一步到的是中间那格，不是圆心现在的格。
	var reached: Vector2i = body.cell()
	for crossing: Vector2i in body.step(delta, wish * (top_speed() / body.max_speed), solid):
		reached += crossing
		_steps.append([CityWalkRules.DIRECTIONS.find(crossing), reached])
		_bump_wait = 0.0
	if wish == Vector2.ZERO or body.velocity.length() > top_speed() * STUCK_RATIO:
		_bump_wait = 0.0
		return
	_bump_wait += delta
	if _bump_wait >= BUMP_SECONDS and _steps.is_empty():
		_bump_wait = 0.0
		var axis: Vector2i = (
			Vector2i(int(signf(wish.x)), 0)
			if absf(wish.x) >= absf(wish.y)
			else Vector2i(0, int(signf(wish.y)))
		)
		_steps.append([CityWalkRules.DIRECTIONS.find(axis), body.cell() + axis])


## 规则结算了一步，主角到了格 cell：与画面对不上（侧滑、旁路、没走成）时把画面拉过去，未结算的步作废。
func settled(cell: Vector2i) -> void:
	var expected: Vector2i = _expected.pop_front() if not _expected.is_empty() else body.cell()
	if cell == expected and (cell == body.cell() or not _steps.is_empty()):
		return
	if cell == body.cell():
		_expected.clear()
		_steps.clear()
		return
	var before: Vector2 = shown()
	var keep: Vector2i = body.fraction()
	body.place(cell, keep)
	_offset = before - body.position
	_steps.clear()
	_expected.clear()
	follower.clear()


## 画面速度（格/秒，x 东、y 南）：与 facing() 取同一向量（静止但画面还在往规则的格上收时为收的方向），8 方向取帧用。
func heading() -> Vector2:
	var velocity: Vector2 = body.velocity
	if velocity.length() < 0.01:
		velocity = -_offset
	return velocity if velocity.length() >= 0.01 else Vector2.ZERO


## 主角朝向（CityWalkRules.DIRECTIONS 下标）：按速度的主轴；画面还在往规则的格上收时按收的方向
## （走过去，不站着平移）；静止时为 -1。设了 facing_hysteresis 时，原朝向轴仍在前进、另一轴没大出这么多倍就不换。
func facing() -> int:
	var velocity: Vector2 = body.velocity
	if velocity.length() < 0.01:
		velocity = -_offset
	if velocity.length() < 0.01:
		_facing_axis = Vector2i.ZERO
		return -1
	if facing_side_bias >= 0.0:
		var unit: Vector2 = velocity.normalized()
		var side: Vector2i = (
			Vector2i(0, int(signf(unit.y)))
			if absf(unit.y) > absf(unit.x) + facing_side_bias
			else Vector2i(int(signf(unit.x)), 0)
		)
		_facing_axis = side
		return CityWalkRules.DIRECTIONS.find(side)
	var axis: Vector2i = (
		Vector2i(int(signf(velocity.x)), 0)
		if absf(velocity.x) >= absf(velocity.y)
		else Vector2i(0, int(signf(velocity.y)))
	)
	if facing_hysteresis > 0.0 and _facing_axis != Vector2i.ZERO and axis != _facing_axis:
		var along: float = velocity.dot(Vector2(_facing_axis))
		var across: float = absf(velocity.dot(Vector2(axis)))
		if along > 0.01 and across < along * facing_hysteresis:
			axis = _facing_axis
	_facing_axis = axis
	return CityWalkRules.DIRECTIONS.find(axis)
