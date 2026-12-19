# 浪涌：几列方向相近的正弦浪叠加。海面着色器（hd2d_sea_water.gdshader 的 swell()）与本类用同一公式，
# 船按本类算出的浪高与坡度起伏、摇摆，与海面同步。时间 time 由 Hd2dSeaSurface 每帧推进并同时交给着色器。
class_name Hd2dSeaSwell
extends RefCounted

## 每列：波长（格）、振幅（格）、相对风向的角度（弧度）
const CALM: Array = [[7.5, 0.035, 0.0], [4.6, 0.02, 0.55], [3.1, 0.012, -0.6], [2.0, 0.007, 1.1]]
const STORM: Array = [
	[9.4, 0.245, 0.0], [4.9, 0.126, 0.35], [2.8, 0.055, -0.4], [1.8, 0.032, 0.8], [1.2, 0.018, -0.9]
]
## 无风（core voyage.anomaly 2）：浪更小
const BECALMED: Array = [[8.0, 0.012, 0.0], [5.0, 0.006, 0.7]]

var waves: Array[Vector4] = []  # (kx, kz, 振幅, 角频率)
var amp_sum: float = 1.0
var time: float = 0.0
var version: int = 0


## spec 为上面的某一组；wind 为风去的方向（单位向量）；strength 0–1 放大振幅（风速）
func configure(spec: Array, wind: Vector2, strength: float = 1.0, speed: float = 0.35) -> void:
	waves.clear()
	amp_sum = 0.0
	var base: float = atan2(wind.y, wind.x)
	for w: Array in spec:
		var length: float = w[0]
		var height: float = w[1]
		var angle: float = w[2]
		var k: float = TAU / length
		var a: float = base + angle
		var amp: float = height * strength
		waves.append(Vector4(cos(a) * k, sin(a) * k, amp, sqrt(9.8 * k) * speed))
		amp_sum += amp
	amp_sum = maxf(amp_sum, 1e-4)
	version += 1


## 世界格坐标处：x、y 为 dh/dx、dh/dz，z 为浪高（格）
func at(p: Vector2) -> Vector3:
	var r: Vector3 = Vector3.ZERO
	for i: int in waves.size():
		var w: Vector4 = waves[i]
		var ph: float = w.x * p.x + w.y * p.y - w.w * time + i * 1.7
		r.z += w.z * sin(ph)
		r.x += w.z * cos(ph) * w.x
		r.y += w.z * cos(ph) * w.y
	return r


## 着色器 waves 参数（补足 6 列）
func uniform_array() -> Array[Vector4]:
	var arr: Array[Vector4] = waves.duplicate()
	while arr.size() < 6:
		arr.append(Vector4.ZERO)
	return arr


## 船随浪：船头、船尾两处浪高定船身高低与纵摇，横向浪坡定横摇。返回（浮起高度，纵摇，横摇），角度为弧度
func ship_pose(p: Vector2, fwd: Vector2, length: float) -> Vector3:
	var right: Vector2 = Vector2(-fwd.y, fwd.x)
	var sw: Vector3 = at(p)
	var hb: float = at(p + fwd * length * 0.4).z
	var hs: float = at(p - fwd * length * 0.4).z
	return Vector3(
		(hb + hs) * 0.5 * 0.9,
		atan((hb - hs) / maxf(length * 0.8, 0.1)) * 0.9,
		-atan(Vector2(sw.x, sw.y).dot(right)) * 0.8
	)
