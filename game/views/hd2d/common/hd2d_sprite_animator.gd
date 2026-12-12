# hd2d.md §5「按距离驱动移动动画」：匀速移动、等时长帧，帧号只由累计移动距离决定。
# 帧号 = floor(d ÷ (distance_per_cycle_px ÷ 帧数)) mod 帧数；循环相位在格与格之间连续累计，
# 停下时落到最近的双脚着地帧。动画按“状态 × 方向”共享，帧数与时序由各美术套的清单给出。
# 清单给了 frame_weights（每帧占一个周期的份额，整数）时按份额换帧：相位 = (d mod 每循环像素) ÷ 每循环像素 × 份额和，
# 按累计份额找帧号；视频抽帧的姿势间隔不均时，用它让支撑脚钉住地面。没给时等分。
class_name Hd2dSpriteAnimator
extends RefCounted

const IDLE: StringName = &"idle"
const WALK: StringName = &"walk"
const RUN: StringName = &"run"
const DIRECTIONS: Array[StringName] = [&"up", &"right", &"down", &"left"]
## 8 方向（行走重启，用户 2026-11-22 晚批准，开关 Hd2dCharacter.eight_directions，默认关）：自正上起顺时针。
const DIRECTIONS8: Array[StringName] = [
	&"up", &"up_right", &"right", &"down_right", &"down", &"down_left", &"left", &"up_left"
]
var state: StringName = IDLE
var direction: StringName = &"down"
## 当前状态的循环参数：帧数、每个循环移动的像素、双脚着地帧（停步时落到其中最近的一帧）。
var frame_count: int = 1
var distance_per_cycle_px: float = 32.0
var rest_frames: Array[int] = [0]
## 每帧占一个周期的份额；空表示等分。
var frame_weights: Array[int] = []
## 自起步以来累计的移动距离（像素，按 64 像素/米）。
var distance_px: float = 0.0
var frame: int = 0


func configure(
	count: int, per_cycle_px: float, rest: Array[int] = [0], weights: Array[int] = []
) -> void:
	frame_count = maxi(1, count)
	distance_per_cycle_px = maxf(1.0, per_cycle_px)
	rest_frames = rest.duplicate() if not rest.is_empty() else [0]
	# 三元式里的 [] 是无类型数组，赋给 Array[int] 会在运行时报错；分支里清空。
	frame_weights.clear()
	if _valid_weights(weights, frame_count):
		frame_weights.append_array(weights)
	frame = _frame_at(distance_px)


func start(next_state: StringName, next_direction: StringName) -> void:
	if next_state != state:
		distance_px = 0.0
	state = next_state
	direction = next_direction
	frame = _frame_at(distance_px)


## 精灵移动了 delta_px 像素；返回应显示的帧号。
func advance(delta_px: float) -> int:
	distance_px += maxf(0.0, delta_px)
	frame = _frame_at(distance_px)
	return frame


## 一个循环里走到的位置（0～1）：按实际绘制的整数像素算，与取帧同一口径。
func phase() -> float:
	return fposmod(floorf(distance_px + 0.5), distance_per_cycle_px) / distance_per_cycle_px


## 直接走到循环的 at（0～1）处；取整像素时若掉进前一帧或进到后一帧就挪回本帧，免得换动作时多差一帧。
func seek(at: float) -> void:
	var want: float = fposmod(at, 1.0)
	distance_px = want * distance_per_cycle_px
	var target: int = floori(want * frame_count + 0.0001)
	if frame_weights.is_empty() and _frame_at(distance_px) != target:
		distance_px = (
			floorf(distance_px)
			if _frame_at(floorf(distance_px)) == target
			else ceilf(distance_per_cycle_px * target / frame_count)
		)
	frame = _frame_at(distance_px)


## 把一套帧里的相位换成另一套帧里的相位：from、to 是两套各自的并脚相位（升序，一一对应），
## 相邻两个并脚之间按比例对应，着地脚不变；两套并脚数不同时原样返回。
static func map_phase(at: float, from: Array[float], to: Array[float]) -> float:
	if from.is_empty() or from.size() != to.size():
		return at
	var count: int = from.size()
	for index: int in count:
		var last: bool = index + 1 == count
		var span: float = (from[0] + 1.0 if last else from[index + 1]) - from[index]
		var past: float = fposmod(at - from[index], 1.0)
		if past < span or last:
			var goal: float = (to[0] + 1.0 if last else to[index + 1]) - to[index]
			return fposmod(to[index] + past / span * goal, 1.0)
	return at


## 停步：落到离当前相位最近的双脚着地帧。
func settle() -> int:
	var best: int = rest_frames[0]
	var best_gap: int = frame_count
	for candidate: int in rest_frames:
		var gap: int = mini(
			posmod(candidate - frame, frame_count), posmod(frame - candidate, frame_count)
		)
		if gap < best_gap:
			best = candidate
			best_gap = gap
	frame = posmod(best, frame_count)
	return frame


## 规范帧号：floor(d ÷ 每帧前进量) mod 帧数，d 取引擎实际绘制的整数像素 floor(d + 0.5)。
static func frame_for(distance: float, per_cycle_px: float, count: int) -> int:
	var drawn: float = floorf(distance + 0.5)
	var per_frame: float = per_cycle_px / float(maxi(1, count))
	return posmod(floori(drawn / per_frame), maxi(1, count))


## 按份额取帧：floor(d + 0.5) 在一个周期里的相位乘份额和，落在第几帧的累计份额里。
static func weighted_frame_for(distance: float, per_cycle_px: float, weights: Array[int]) -> int:
	var total: int = 0
	for weight: int in weights:
		total += weight
	var drawn: float = floorf(distance + 0.5)
	var phase: float = fposmod(drawn, per_cycle_px) / per_cycle_px * float(total)
	var reached: int = 0
	for index: int in weights.size():
		reached += weights[index]
		if phase < float(reached):
			return index
	return weights.size() - 1


## 份额与帧数一致且都为正时才用。
static func _valid_weights(weights: Array[int], count: int) -> bool:
	if weights.size() != count:
		return false
	for weight: int in weights:
		if weight <= 0:
			return false
	return true


## core 的城市方向编码（0 上、1 右、2 下、3 左）→ 动画方向名。
static func direction_name(core_direction: int) -> StringName:
	return DIRECTIONS[posmod(core_direction, DIRECTIONS.size())]


## 画面速度（x 东、y 南）→ 8 方向名：按 45° 扇区取最近的方向；零向量为 down。
static func direction_from_vector(velocity: Vector2) -> StringName:
	if velocity.length() < 0.0001:
		return &"down"
	var sector: int = roundi(atan2(velocity.x, -velocity.y) / (PI / 4.0))
	return DIRECTIONS8[posmod(sector, DIRECTIONS8.size())]


## 斜向名 → 4 方向（同朝向偏置：左右优先，右上、右下取右，左上、左下取左）；4 方向原样返回。
static func four_of(direction: StringName) -> StringName:
	if direction in DIRECTIONS:
		return direction
	return &"right" if String(direction).ends_with("right") else &"left"


func _frame_at(distance: float) -> int:
	if not frame_weights.is_empty():
		return weighted_frame_for(distance, distance_per_cycle_px, frame_weights)
	return frame_for(distance, distance_per_cycle_px, frame_count)
