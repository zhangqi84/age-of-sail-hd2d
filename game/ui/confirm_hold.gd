# RC-174（RC-168、RC-172 误触“请客”）：对白一关，流程当帧就回到菜单，焦点停在第一项。连按 Return 翻对白时，
# 多出来的那一下会直接确认菜单（两次都是扣酒钱的“请客”）。对白关闭后的短时间内，菜单与是/否窗不接受
# 键盘、手柄的确认键；鼠标、触屏是指着选的，不拦。
class_name ConfirmHold
extends RefCounted

## 保护期（毫秒）：盖住连按的间隔，又短到正常读完再按察觉不到。
const HOLD_MS: int = 300

## 取当前毫秒的时钟。测试注入手动推进的时钟，保护期不随真实时间与机器负载变化；空时用引擎时钟。
static var clock: Callable = Callable()
static var _until: int = 0
## 保护期属于哪个界面宿主（实例 ID）；别的宿主不受影响。
static var _owner: int = 0


## 对白（文字框一页）被确认关闭时调用。
static func hold(ui: Object) -> void:
	_owner = ui.get_instance_id() if ui != null else 0
	_until = _now() + HOLD_MS


static func release() -> void:
	_until = 0
	_owner = 0


## 这个宿主还在保护期内。
static func active(ui: Object) -> bool:
	return ui != null and ui.get_instance_id() == _owner and _now() < _until


## 这一下是保护期内的确认键：吞掉，不作答。
static func holds(ui: Object, event: InputEvent) -> bool:
	return (
		active(ui)
		and not event is InputEventMouseButton
		and GameInputActions.pressed(event, &"app_confirm", true)
	)


static func _now() -> int:
	if clock.is_valid():
		var value: int = clock.call()
		return value
	return Time.get_ticks_msec()
