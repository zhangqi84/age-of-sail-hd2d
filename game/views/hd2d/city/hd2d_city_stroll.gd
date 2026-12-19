# 城市路人定速走（RC-162，DEC-MODERNIZE 表现层改动；hd2d-city.md 9.24）。
# core 的 CityActorRules 每帧（空闲帧 250 毫秒，原版 132 毫秒，或主角走一步）让路人以 1/3 概率走一格，走格间隔长短不一。
# 原做法每走一格补间一次、时长取上一次走格的间隔：前一格久站则这一格慢吞吞，下一格紧接着来就打断补间冲过去，
# 画面上一窜一窜。现在（用户 2026-11-01 两次复看：保留走走停停，走的时候一律匀速、散步速度）：
# - core 给的格排进队列，画面按 CELL_S 秒一格的散步速度沿队列走；队列走空就停下，等 core 给下一格；
# - 行走专项 B1（用户 2026-11-10 选定方案丙，smooth 缺省为真）：起步、走到队尾各有 EASE_S 秒缓动；
#   core 连着几帧都走格时画面落后：队列不超过 CATCHUP_AFTER 格照常匀速（到站不停接着走），超过才加速追
#   （最多 CATCHUP_MAX 倍），不再瞬移；
# - smooth 为假时按改前：定速，落后超过 BACKLOG 格时直接对齐到只落后 BACKLOG 格（瞬移一格，见 hd2d-city.md 9.24）；
# - 队列走空后在 walk 留宽限期（与原来相同），期间来了下一格接着累计相位，过了才停步回 idle。
# 只改画面：core 的位置、随机序列与碰撞不变。
class_name Hd2dCityStroll
extends RefCounted

## 走一格的秒数（约 1.67 米/秒，与主角走路同速；用户 2026-11-26 看 2.22 对 1.67 的并排实机后定。
## 此前 0.45 秒、约 2.2 米/秒是 2026-11-01 定的“比主角每格 0.3 秒慢”，那时主角还没有走路一档）。
const CELL_S: float = 0.6
## 画面最多落后 core 的格数（含正在走的这一格）；超过时直接对齐（smooth 为假时）。
const BACKLOG: int = 4
## 起步加到散步速度、走到队尾减到零的秒数（smooth）。
const EASE_S: float = 0.2
## 队列（含正在走的这一格）不超过这么多格时一律按散步速度匀速走，靠到站不停、接着走下一格来消化；
## 超过才追赶，追赶时最快为散步速度的 CATCHUP_MAX 倍（smooth）。用户 2026-11-26 定路人 1.67 米/秒后实测：
## 原来落后一格就加速（最多 2 倍），里斯本站着 60 秒里在走的帧有三成在追赶、最快 3.05 米/秒。
const CATCHUP_AFTER: int = 4
const CATCHUP_MAX: float = 1.25
## 队列走空后在 walk 保持步态的最大宽限期（秒，对齐 1 拍空闲帧 0.25s）：
## 既不断开连步相位，也不在停步后长时间定格在迈步帧。
const MAX_GRACE_S: float = 0.25
## 行走专项 B1（用户 2026-11-10）：起停加缓动、落后时加速追上，不再瞬移；为假时按改前的定速与对齐。
static var smooth: bool = true

var sprite: Hd2dCharacter
## 画面位置（未取整；精灵位置按镜头设置取整）。
var position: Vector3
## 还没走到的格（脚下点）与走向它时的朝向。
var points: Array[Vector3] = []
var facings: Array[StringName] = []
## 队列走空后在 walk 留的剩余秒数。
var grace: float = 0.0
## 落后太多直接对齐的次数（测试与录像统计用）。
var aligned: int = 0
## 当前速度（米/秒，smooth）。
var speed: float = 0.0


func _init(node: Hd2dCharacter) -> void:
	sprite = node
	position = node.position


## 是否应排进平滑漫步队列：1–2 格步移且开启连续走或步长大于 0；≥3 格跳格仍直接落位。
static func accepts_step(offset: Vector2i, step_s: float, continuous: bool) -> bool:
	var span: int = maxi(absi(offset.x), absi(offset.y))
	return span > 0 and span <= 2 and (continuous or step_s > 0.0)


## 宽限期时长：有步长时不超过 MAX_GRACE_S；连续行走模式下即使动画速度设为“立即”（step_s=0）仍保留平滑步态。
static func grace_seconds(step_s: float, continuous: bool) -> float:
	if step_s > 0.0:
		return minf(step_s, MAX_GRACE_S)
	return MAX_GRACE_S if continuous else 0.0


static func advance_all(
	strolls: Dictionary,
	delta: float,
	cell_m: float,
	step_s: float,
	continuous: bool,
	snap: Callable
) -> void:
	var hold: float = grace_seconds(step_s, continuous)
	for stroll: Hd2dCityStroll in strolls.values():
		stroll.advance(delta, cell_m, hold, snap)


## 离城或换会话复用同图时清掉残留漫步队列与旧格记录，回城后直接按规则落位。
static func reset_all(strolls: Dictionary) -> void:
	for stroll: Hd2dCityStroll in strolls.values():
		if is_instance_valid(stroll.sprite):
			stroll.sprite.remove_meta(&"cell")
		stroll.place(stroll.position)
	strolls.clear()


## 优先按本步实际位移推断朝向，避免路人迈步时朝向与位移不一致。
static func step_facing(offset: Vector2i, fallback: StringName) -> StringName:
	if offset == Vector2i.ZERO:
		return fallback
	if absi(offset.x) >= absi(offset.y):
		return &"right" if offset.x > 0 else &"left"
	return &"down" if offset.y > 0 else &"up"


## core 让路人走了一格：排进队列；落后超过 BACKLOG 格时丢掉最早的格，画面直接对齐。
func push(target: Vector3, facing: StringName) -> void:
	grace = 0.0
	if points.is_empty():
		sprite.play(Hd2dSpriteAnimator.WALK, facing)
	points.append(target)
	facings.append(facing)
	while not smooth and points.size() > BACKLOG:
		position = points.pop_front()
		facings.pop_front()
		aligned += 1
		sprite.play(Hd2dSpriteAnimator.WALK, facings[0])


## 在走或宽限期内（刷新时不打断）。
func walking() -> bool:
	return not points.is_empty() or grace > 0.0


## 推进 delta 秒：按 CELL_S 秒一格沿队列走，cell_m 为一格米数；longest 为宽限期；
## snap 把画面位置换成精灵位置（镜头取整）。
func advance(delta: float, cell_m: float, longest: float, snap: Callable) -> void:
	if points.is_empty():
		if grace > 0.0:
			grace -= delta
			if grace <= 0.0:
				sprite.settle()
		return
	var left: float = delta / CELL_S * cell_m
	if smooth:
		left = _eased(delta, cell_m)
	var previous: Vector3 = sprite.position
	while left > 0.0 and not points.is_empty():
		var gap: float = position.distance_to(points[0])
		if gap > left:
			position = position.move_toward(points[0], left)
			break
		left -= gap
		position = points.pop_front()
		facings.pop_front()
		if not facings.is_empty():
			sprite.play(Hd2dSpriteAnimator.WALK, facings[0])
	if points.is_empty():
		grace = longest
		speed = 0.0
	sprite.position = snap.call(position)
	sprite.advance(
		previous.distance_to(sprite.position) * Hd2dBillboard.MODERN_PIXELS_PER_METER, delta
	)


## smooth 时本帧走多远（米）：目标速度为散步速度，队列超过 CATCHUP_AFTER 格才加快到 CATCHUP_MAX 倍；起步按 EASE_S 加速，
## 临近队尾按同样的减速度刹住，正好停在最后一格。
func _eased(delta: float, cell_m: float) -> float:
	var walk: float = cell_m / CELL_S
	var rate: float = walk / EASE_S
	var remaining: float = position.distance_to(points[0])
	for index: int in range(1, points.size()):
		remaining += points[index - 1].distance_to(points[index])
	var target: float = walk * (CATCHUP_MAX if points.size() > CATCHUP_AFTER else 1.0)
	target = minf(target, sqrt(2.0 * rate * remaining))
	speed = move_toward(speed, target, rate * delta)
	# 刹到最后几厘米时速度太小会拖很久：至少按起步一帧的速度走完。
	return minf(maxf(speed, rate * delta) * delta, remaining)


## 直接落位（新出现、跳格、关动画）：清队列，停步。
func place(target: Vector3) -> void:
	points.clear()
	facings.clear()
	grace = 0.0
	speed = 0.0
	position = target
