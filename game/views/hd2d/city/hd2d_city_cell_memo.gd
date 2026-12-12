# Hd2dCityGeometry.build 期间的逐格结果缓存。几段贴花、道具、烟囱会对同一格反复问是否盒体、高度、
# 是否站位、是否植被，每次都要重算植被键、贴图、图块道具与门位，整城一次要几百毫秒（进港长帧，
# docs/release/perf.md）。只在 build 内开启，之后清空，外面改了 prop_rules 等不会读到旧值。
class_name Hd2dCityCellMemo
extends RefCounted

const SOLID: int = 0
const STANDS: int = 1
const FLORA: int = 2
const FLAG_COUNT: int = 3
var _width: int = 0
var _height: int = 0
## 每格每项一个字节：0 未算、1 否、2 是。
var _flags: PackedByteArray = PackedByteArray()
## 每格高度；NAN 表示未算。
var _heights: PackedFloat32Array = PackedFloat32Array()


func begin(width: int, height: int) -> void:
	_width = width
	_height = height
	_flags.resize(width * height * FLAG_COUNT)
	_flags.fill(0)
	_heights.resize(width * height)
	_heights.fill(NAN)


func end() -> void:
	_flags.clear()
	_heights.clear()


## 0 未算、1 否、2 是；未开启或格在图外时为 0。
func flag(slot: int, cell: Vector2i) -> int:
	var at: int = _index(cell)
	return _flags[at * FLAG_COUNT + slot] if at >= 0 else 0


func remember_flag(slot: int, cell: Vector2i, value: bool) -> bool:
	var at: int = _index(cell)
	if at >= 0:
		_flags[at * FLAG_COUNT + slot] = 2 if value else 1
	return value


## 未算、未开启或格在图外时为 NAN。
func height(cell: Vector2i) -> float:
	var at: int = _index(cell)
	return _heights[at] if at >= 0 else NAN


func remember_height(cell: Vector2i, value: float) -> float:
	var at: int = _index(cell)
	if at >= 0:
		_heights[at] = value
	return value


func _index(cell: Vector2i) -> int:
	if _heights.is_empty() or cell.x < 0 or cell.y < 0 or cell.x >= _width or cell.y >= _height:
		return -1
	return cell.y * _width + cell.x
