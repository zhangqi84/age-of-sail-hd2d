# DEC-MOVE-CONTINUOUS 海上（用户 2026-10-29 选 A）：按键、点海面、下锚当帧生效，规则仍由原版按船速逐 tick 推进。
# 原来 VoyageFlow 每 tick 只在 request_input 取一次输入，而 request_input 要等上一 tick 的补间（当时 0.8 秒）走完，
# 中途的输入平均要等约 0.4 秒。现在中途收到会改变航行的输入时，视图截断补间（cut）：船停在当前显示位置，
# request_input 当帧交出命令，规则当帧走下一 tick；下一段补间从显示位置走到新目标。
# 游戏时间：截断让下一 tick 提前了“这一段补间剩下的时长”，每次截断只多走 1 个 tick；追赶段按距离折算时长、
# 不短于一个 tick 的时长，画面船速不变。
# 画面偏移：截断时规则已走完这一 tick，船停在后面（下锚时就停在那里）。偏差记为 offset（画面减规则位置），
# 规则不动的 tick 船留在原处；规则再动时每 tick 消掉一半，反向起航也不会先倒着走回规则位置。
# 补走（RC-180）：补间走完后要等规则结算下一 tick（主线程几毫秒到几十毫秒，慢机器更久），下一段补间才开始，
# 这段时间船停着，连续航行看上去一顿一顿。接得上的下一段（起点就是上一段终点）开头把这段停顿补走（carry），
# 画面船速连续，只多掉帧、不停船。超过 CARRY_MAX 秒的停顿（菜单、对话、读档）不补。
# 匀速航行（DEC-AUTOPILOT-PACE，2026-11-14 用户定）：原来无输入步（自动航行、按航向漂航）先原地等“海上速度”的
# idle 秒再用 step 秒走一格，画面走 0.2 秒停 0.5 秒。现在无输入步当帧交出：点了目的地的自动航行与按住方向键同速
# （tick = step）；松手漂航补间匀速走完整个周期（tick = step + idle），“海上速度”照旧调漂航快慢。这一 tick 没有补间
# （规则没发移动事件）时由 idle_wait 补足剩下的等待，tick 间隔照旧。节奏切换时船速不跳：段首速度接上段末速度（Hermite）。
class_name Hd2dSeaStepPace
extends RefCounted

## 追赶段最长为几个 tick 的时长（连按时剩余距离叠加，超过就略快一点追上）
const MAX_CATCH_UP: float = 2.0
## 航迹速度比从 0 到 1 的时长（秒）；要长过 tick 之间的停顿
const WAKE_EASE_SECONDS: float = 0.25
## 规则每走一 tick 画面偏移保留的比例
const OFFSET_KEEP: float = 0.5
## 算作结算停顿的上限（秒）；更长的停顿是菜单、对话等，下一段从头走。这是区分“结算”和“菜单”的绝对时长，
## 不随 tick 时长缩放（慢机器一 tick 结算可能上百毫秒）；实际补走的量另受这一段时长一半的限制。
const CARRY_MAX: float = 0.2
## 画面终点取最近几 tick 规则位置的平均（见 goal_for）
const TRAIL_TICKS: int = 4

## 本 tick 的画面周期（秒，0 为还没交过命令；_tick_usec 为交出命令的时刻，微秒）
var tick: float = 0.0
## 航迹与船首浪的速度比（0–1）
var wake: float = 0.0
## 画面位置减规则位置（米）；截断时记下，规则移动后逐 tick 衰减到零。
var offset: Vector3 = Vector3.ZERO
## 下一段补间是截断后的追赶段
var catch_up: bool = false
## 本次视图会话截断的次数（用例核对每次输入最多提前 1 个 tick）
var cuts: int = 0
## 上一次给出终点时的规则位置
var _rule: Vector3 = Vector3.INF
## 正常一 tick 的画面船速（米/秒），追赶段按它折算时长
var _speed: float = 0.0
## 上一段补间走完的时刻（微秒，-1 为没有）与终点
var _ended_usec: int = -1
var _ended_at: Vector3 = Vector3.INF
var _tick_usec: int = -1
## 上一次 idle_wait 补足的等待（秒）：是有意的停顿，carry 不补
var _waited: float = 0.0
## 本 tick 交出后播过补间没有（播过就不再补足等待，不拿墙钟比游戏时间）
var _tweened: bool = false
## 最近几 tick 的规则位置（画面终点取它们的平均，见 goal_for）
var _trail: Array[Vector3] = []
## 本段起始斜率（相对匀速，1 为匀速）、本段船速与上一段走完时的船速（米/秒，-1 为没有）
var _m0: float = 1.0
var _segment_speed: float = 0.0
var _end_speed: float = -1.0


## 截断：船停在 shown，当时这段补间的终点是 goal（规则位置加上原来的偏移）。
func cut(shown: Vector3, goal: Vector3) -> void:
	offset += shown - goal
	catch_up = true
	cuts += 1


## 这一 tick 的补间终点：最近 TRAIL_TICKS 个 tick 规则位置的平均，加画面偏移；规则动了偏移衰减一半，没动（下锚、
## 受阻、菜单）就留在原处。取平均（用户 2026-11-14：“船头的浪花一闪一闪”）：自动航行、海流横漂时 core 按 8 方向
## 与单轴进位走，每 tick 位移在横、竖、斜之间换；船头跟实际位移（RC-098）就逐 tick 左右摆 20°–45°，船首浪跟着闪。
## 平均后的折线把阶梯拉直，船头稳定；直航不受影响，只落后规则位置约 1.5 tick 的位移，停下后几 tick 内追上。
## 相距超过 snap 米（出港、读档）时清空重来。
func goal_for(flagship: Vector3, snap: float = INF, direct: bool = false) -> Vector3:
	# 手动圆弧已有连续航向，再做四拍位置平均会把船拖在弯外，停船后仍在滑行。
	if direct:
		catch_up = false  # 截断时只收敛偏移，不再延长第一段转弯。
		if _rule == Vector3.INF or _rule.distance_to(flagship) > snap:
			offset = Vector3.ZERO
		else:
			offset = shown_for(_rule) - _rule
			offset = offset.move_toward(Vector3.ZERO, _rule.distance_to(flagship) * 0.2)
		_trail.clear()
		_trail.append(flagship)
		_rule = flagship
		return flagship + offset
	if not flagship.is_equal_approx(_rule):
		offset = offset * OFFSET_KEEP if _rule != Vector3.INF else Vector3.ZERO
		if offset.length() < 1e-3:
			offset = Vector3.ZERO
		if _rule == Vector3.INF or _rule.distance_to(flagship) > snap:
			_trail.clear()
	_trail.append(flagship)
	while _trail.size() > TRAIL_TICKS:
		_trail.pop_front()
	_rule = flagship
	return shown_for(flagship)


## 不在补间时的显示位置（refresh 摆船用）：同 goal_for 的平均加偏移；规则位置刚变、还没进平均时按规则位置。
func shown_for(flagship: Vector3) -> Vector3:
	if _trail.is_empty() or not flagship.is_equal_approx(_rule):
		return flagship + offset
	var sum: Vector3 = Vector3.ZERO
	for point: Vector3 in _trail:
		sum += point
	return sum / _trail.size() + offset


## 这段补间的时长：正常一 tick 为 base 并记下船速；追赶段按距离与船速折算，不短于 base、不长于 MAX_CATCH_UP × base。
func duration(distance: float, base: float) -> float:
	var catching: bool = catch_up
	catch_up = false
	if not catching or _speed <= 0.0:
		if base > 0.0 and distance > 1e-4:
			_speed = distance / base
		return base
	return clampf(distance / _speed, base, base * MAX_CATCH_UP)


## 一段补间走完：记下时刻、终点与船速，下一段据此补走、接上速度。
func finished(at: Vector3, now_usec: int) -> void:
	_ended_at = at
	_ended_usec = now_usec
	_end_speed = _segment_speed


## 从漂航中切入转弯，保持现有步频。持续按住时由下一拍切换到手动步频。
func begin_input(seconds: float, now_usec: int, free: bool) -> void:
	begin_tick(period(seconds) if free and catch_up else seconds, now_usec)


## 交出一 tick 的命令：记下这一 tick 的画面周期 seconds（无输入步为 step + idle，其余为 step）。
func begin_tick(seconds: float, now_usec: int) -> void:
	tick = seconds
	_tick_usec = now_usec
	_tweened = false


## 补间、其它舰队、镜头与昼夜按这一 tick 的周期走；还没交过命令时用 base。
func period(base: float) -> float:
	return tick if tick > 0.0 else base


## 无输入步交出前还要等的秒数：上一 tick 播过补间（走完了整个周期）为 0；没有补间（规则没发移动事件）时
## 补足这个周期剩下的时间。
func idle_wait(now_usec: int) -> float:
	_waited = 0.0
	if _tick_usec >= 0 and not _tweened:
		_waited = maxf(0.0, tick - (now_usec - _tick_usec) / 1e6)
	return _waited


## 本段的起始斜率：起点接得上上一段终点、中间没有长停顿时，按上一段末船速折算（限 0–3，保持单调），否则匀速。
## 要在 carry 之前调（carry 会清掉上一段的记录）。
func shape(start: Vector3, distance: float, seconds: float, now_usec: int) -> void:
	_m0 = 1.0
	_tweened = true
	_segment_speed = distance / seconds if seconds > 0.0 else 0.0
	var joined: bool = _ended_usec >= 0 and start.is_equal_approx(_ended_at)
	if not joined or _end_speed < 0.0 or distance <= 1e-4 or seconds <= 0.0:
		return
	if (now_usec - _ended_usec) / 1e6 > CARRY_MAX:
		return
	_m0 = clampf(_end_speed * seconds / distance, 0.0, 3.0)


## 补间进度 weight（0–1）→ 位置比例：三次 Hermite，起点斜率 _m0、终点斜率 1（段末为本段匀速）。
func ease(weight: float) -> float:
	var s: float = clampf(weight, 0.0, 1.0)
	var s2: float = s * s
	var s3: float = s2 * s
	return (s3 - 2.0 * s2 + s) * _m0 + (-2.0 * s3 + 3.0 * s2) + (s3 - s2)


## 下一段补间开头要补走的秒数：起点接得上上一段终点时，为上一段走完到现在的停顿减去有意的无输入等待 idle，
## 不超过 CARRY_MAX 与这一段时长的一半；接不上或停顿太长为 0。每段只补一次。
func carry(start: Vector3, seconds: float, idle: float, now_usec: int) -> float:
	var ended: int = _ended_usec
	var waited: float = _waited
	_ended_usec = -1
	_waited = 0.0
	if ended < 0 or not start.is_equal_approx(_ended_at):
		return 0.0
	var gap: float = (now_usec - ended) / 1e6 - idle - waited
	if gap <= 0.0 or gap > CARRY_MAX:
		return 0.0
	return minf(gap, seconds * 0.5)


## 航迹速度比靠向“在走、停着”：tick 之间的一两帧不算停，否则浪每 tick 闪一下。返回值变了没有。
func ease_wake(delta: float, moving: bool) -> bool:
	var eased: float = move_toward(wake, 1.0 if moving else 0.0, delta / WAKE_EASE_SECONDS)
	var changed: bool = eased != wake
	wake = eased
	return changed


## 菜单或阻断暂停计时：清掉上一段结束与本拍起点，收起后重新计时、不追补停顿。
func pause_gap() -> void:
	_ended_usec = -1
	_tick_usec = -1
	_waited = 0.0


func reset() -> void:
	wake = 0.0
	offset = Vector3.ZERO
	catch_up = false
	_rule = Vector3.INF
	_ended_usec = -1
	_end_speed = -1.0
	_m0 = 1.0
	_trail.clear()
	tick = 0.0
	_tick_usec = -1
