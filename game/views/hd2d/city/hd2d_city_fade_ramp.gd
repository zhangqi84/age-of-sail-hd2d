# RCW-0041（RC2 用户：人物在城市行走时画面偶发闪烁）：挡住主角的房子、树（Hd2dCityOccluders）原来一帧之内
# 整片变成 50% 棋盘格、离开后一帧变回实心，走动时整栋建筑亮灭跳变。改为每个包围盒带一个权重，
# 被挡时按 FADE_IN_SECONDS 渐升到 1，不再挡时按 FADE_OUT_SECONDS 渐降到 0 再撤掉；着色器按权重丢像素。
class_name Hd2dCityFadeRamp
extends RefCounted

const FADE_IN_SECONDS: float = 0.2
const FADE_OUT_SECONDS: float = 0.3

## 包围盒 → 当前权重（0–1）。
var _weights: Dictionary[AABB, float] = {}
## 这一帧挡住主角的包围盒。
var _wanted: Dictionary[AABB, bool] = {}
## 包围盒 → 掀顶高度（世界 y，以上整片隐去；Hd2dCityOccluders.cut_boxes），没给的不掀顶。
var _cuts: Dictionary[AABB, float] = {}


## 换成这一帧挡住主角的包围盒；新盒子从 0 开始，由 advance 渐升。cuts 给各盒的掀顶高度。
func want(boxes: Array[AABB], cuts: Dictionary[AABB, float] = {}) -> void:
	_wanted.clear()
	for box: AABB in boxes:
		_wanted[box] = true
		if not _weights.has(box):
			_weights[box] = 0.0
		if cuts.has(box):
			_cuts[box] = cuts[box]


## 按经过的秒数推进各权重，降到 0 且不再挡的撤掉；有权重变了时返回真。
func advance(delta: float) -> bool:
	var changed: bool = false
	for box: AABB in _weights.keys():
		var weight: float = _weights[box]
		var next: float = (
			minf(1.0, weight + delta / FADE_IN_SECONDS)
			if _wanted.has(box)
			else maxf(0.0, weight - delta / FADE_OUT_SECONDS)
		)
		if next != weight:
			changed = true
		if next <= 0.0 and not _wanted.has(box):
			_weights.erase(box)
			_cuts.erase(box)
		else:
			_weights[box] = next
	return changed


## 直接跳到终态（截图夹具、换港）。
func settle() -> void:
	advance(maxf(FADE_IN_SECONDS, FADE_OUT_SECONDS))


## 还有权重没到终态。
func busy() -> bool:
	for box: AABB in _weights:
		if _weights[box] != (1.0 if _wanted.has(box) else 0.0):
			return true
	return false


## 交给着色器的包围盒：正挡着的在前，其余按权重由大到小，至多 Hd2dCityOccluders.MAX_BOXES 个。
func boxes() -> Array[AABB]:
	var order: Array[AABB] = []
	order.assign(_weights.keys())
	order.sort_custom(
		func(a: AABB, b: AABB) -> bool:
			if _wanted.has(a) != _wanted.has(b):
				return _wanted.has(a)
			return _weights[a] > _weights[b]
	)
	return order.slice(0, Hd2dCityOccluders.MAX_BOXES)


## boxes() 各盒的权重。
func weights(order: Array[AABB]) -> PackedFloat32Array:
	var result: PackedFloat32Array = PackedFloat32Array()
	for box: AABB in order:
		var weight: float = _weights.get(box, 0.0)
		result.append(weight)
	return result


## boxes() 各盒的掀顶高度；不掀顶的为 Hd2dCityOccluders.NO_CUT。
func cuts(order: Array[AABB]) -> PackedFloat32Array:
	var result: PackedFloat32Array = PackedFloat32Array()
	for box: AABB in order:
		var cut: float = _cuts.get(box, Hd2dCityOccluders.NO_CUT)
		result.append(cut)
	return result
