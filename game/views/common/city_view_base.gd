class_name CityViewBase
extends Node
## 允许视图在后台线程搭场景（HD-2D 城市几何）。组合根与场景夹具打开；单元测试保持同步，搭完即可检查节点。
var background_build: bool = false
var _warned: bool = false
var _input_waiting: bool = false


func enter(_port_id: int, _walk: CityWalkState) -> void:
	pass


func play_step(_from: Vector2i, _to: Vector2i, _direction: int) -> void:
	pass


func pick_cell(_screen_pos: Vector2) -> Vector2i:
	return Vector2i(-1, -1)


func focus_on(_cell: Vector2i) -> void:
	pass


func leave() -> void:
	pass


func request_input() -> CityCommand:
	if not _warned:
		_warned = true
		Diagnostics.warn(&"view.city_m4b_pending")
	var answer: CityCommand = CityCommand.new()
	answer.action = &"unavailable"
	answer.cancelled = true
	return answer


## #326：港内侧栏点击入口（info/organization/command/menu），与对应键位提交同一 side_menu。
func request_sidebar(_action: StringName) -> void:
	pass


## 输入协程的生命周期独立于具体画面、演出和偏好暂停。
func set_input_waiting(waiting: bool) -> void:
	_input_waiting = waiting


func is_input_waiting() -> bool:
	return _input_waiting
