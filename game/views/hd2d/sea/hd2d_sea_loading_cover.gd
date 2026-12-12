# HD-2D 海上视图的载入遮罩：旗舰处的区块地形没载好时整屏盖住（纯色），载好后再留 hold_frames 帧（等着色器首次编译）；
# 一直没载好超过 TIMEOUT_MS 就强制揭开（视图另做退路）。盖了 text_delay 秒仍没揭开就在中间显示“正在载入……”
# （RC-078：玩家对着整屏深蓝不知道在等什么）。何时需要盖由 Hd2dSeaView 每帧经 step() 告知；
# 文字由界面层格式化后经 set_text 传进来（视图不直接读文本表）。
class_name Hd2dSeaLoadingCover
extends ColorRect

## step() 的结果：照常、这一帧超时强制揭开、这一帧载好后揭开
enum Step { NONE, TIMED_OUT, REVEALED }

## 一直盖着超过这么久（毫秒）仍没载好就强制揭开并打 NK2 日志，不让玩家卡在纯色画面上。
## 区块载入本身 8 秒未完成会先重新排队（Hd2dSeaTerrain.LOAD_STALL_MS），这里是最后一道兜底
const TIMEOUT_MS: int = 20000

## 载好后再盖几帧
var hold_frames: int = 3
## 强制揭开的时限（毫秒），缺省 TIMEOUT_MS；测试可改短
var timeout_ms: int = TIMEOUT_MS
## 盖了多久（秒）才显示文字：平时换块、进出叠层只盖几帧，不闪字
var text_delay: float = 1.0
var label: Label
var _hold: int = 0
## 这一轮从何时开始盖（毫秒，没盖为 −1）；超时揭开后到载好之前不再盖回
var _since: int = -1
var _gave_up: bool = false
var _shown: float = 0.0


func _init() -> void:
	name = "LoadingCover"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	label = Label.new()
	label.name = "Text"
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 24)
	label.add_theme_color_override("font_color", Color(0.86, 0.9, 0.95))
	label.visible = false
	add_child(label)
	visibility_changed.connect(_restart)


func set_text(text: String) -> void:
	label.text = text


## 马上盖上（叠层离开、区块释放时），载好后照常再留 hold_frames 帧。
func hold() -> void:
	visible = true
	_hold = hold_frames


## 重新计时（叠层进出时）。
func reset_timer() -> void:
	_since = -1
	_gave_up = false


## 每帧：needed 为旗舰处还画不出来，paused 为叠层整屏盖着（不计时、不盖）。
func step(needed: bool, paused: bool) -> Step:
	if needed:
		if _gave_up or paused:
			return Step.NONE
		var now: int = Time.get_ticks_msec()
		if _since < 0:
			_since = now
		elif now - _since > timeout_ms:
			_gave_up = true
			_since = -1
			visible = false
			return Step.TIMED_OUT
		hold()
		return Step.NONE
	reset_timer()
	var revealed: bool = false
	if visible:
		if _hold <= 0:
			visible = false
			revealed = true
		_hold -= 1
	return Step.REVEALED if revealed else Step.NONE


func _process(delta: float) -> void:
	# RC-443：逐帧日志分段 sea_cover（日志关着时不记）
	var started: int = FrameLog.begin()
	_process_body(delta)
	FrameLog.lap(&"sea_cover", started)


func _process_body(delta: float) -> void:
	if not visible:
		return
	_shown += delta
	label.visible = _shown >= text_delay and not label.text.is_empty()


func _restart() -> void:
	_shown = 0.0
	label.visible = false
