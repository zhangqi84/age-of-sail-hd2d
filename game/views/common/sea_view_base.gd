class_name SeaViewBase
extends Node

## 默认动画速度下一 tick 的现实时长（秒）。用户 2026-11-06 由 0.8 改 0.15，11-08 拉长到 0.2（一天约 14.4 秒）；
## 只改现实节奏，规则不变（DEC-MOVE-CONTINUOUS 附则 2）。
const STEP_SECONDS: float = 0.2
## 动画速度 2×、4× 叠加后的下限（秒）：60 帧下 3 帧，一 tick 的规则结算放得下。
const STEP_MIN_SECONDS: float = 0.05
var _warned: bool = false
var _input_waiting: bool = false


## 一 tick 的现实时长；动画速度 0（关动画）时为 0，不走补间。
static func step_seconds(animation_speed: float) -> float:
	if animation_speed <= 0.0:
		return 0.0
	return maxf(STEP_SECONDS / animation_speed, STEP_MIN_SECONDS)


func enter(_state: GameState) -> void:
	pass


func play_step(_from: Vector2i, _to: Vector2i, _heading: int) -> void:
	pass


func pick_cell(_screen_pos: Vector2) -> Vector2i:
	return Vector2i(-1, -1)


func focus_on(_cell: Vector2i) -> void:
	pass


func leave() -> void:
	pass


func request_input() -> SeaCommand:
	if not _warned:
		_warned = true
		Diagnostics.warn(&"view.sea_m4b_pending")
	var answer: SeaCommand = SeaCommand.new()
	answer.cancelled = true
	return answer


## 输入协程的生命周期独立于具体画面、演出和偏好暂停。
func set_input_waiting(waiting: bool) -> void:
	_input_waiting = waiting


func is_input_waiting() -> bool:
	return _input_waiting


## 请求海上情报；具体视图复用自己的输入等待门，不由协调层访问内部控件。
func request_info() -> void:
	request_sidebar(&"info")


## 视图里要显示的文本（如 HD 海上港名牌）由界面层格式化：labeler 为 func(TextRef) -> String。
func set_label_resolver(_labeler: Callable) -> void:
	pass


## #326：侧栏点击入口（info/organization/command/menu），与对应键位提交同一旅行动作。
func request_sidebar(_action: StringName) -> void:
	pass
