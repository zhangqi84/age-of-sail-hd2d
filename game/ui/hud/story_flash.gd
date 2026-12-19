# RC-399（用户 11-26 定 B，DEC-STORY-GOAL）：目标条上的“剧情下一站”不常驻，只在剧情目标变了时闪现约 4 秒后收起。
# 按“目标键”（TaskGoal.story_key）记已经闪过的目标：同一目标不再弹，名声数值变化不算变化；
# 读档或新开一局（GameState 换了实例）后第一次进场景再闪一次。只记在会话里，不进存档。
# 对白、菜单、设施画面开着或在海上（海上没有目标条）时不弹，等回到城里能看见目标条时再补弹。
class_name StoryFlash
extends RefCounted

## 闪现停留毫秒数（与目标条更新演示的停留同长）。
const HOLD_MS: int = 4000

## 此刻能不能弹：宿主每帧按“目标条看得见、没有对白菜单设施”更新。
var free: bool = false
var _state_id: int = 0
var _shown: String = ""
var _until: int = 0
var _waiting: bool = false


## 此刻能不能弹：目标条看得见、不在海上（海上没有目标条，DEC-STORY-GOAL）、没有对白菜单设施开着。
static func can_show(hud_visible: bool, at_sea: bool, busy: bool) -> bool:
	return hud_visible and not at_sea and not busy


## 这次刷新目标条要不要带剧情行；now 为毫秒时钟（Time.get_ticks_msec）。
func show_story(state: GameState, key: String, now: int, pinned: bool = false) -> bool:
	var identifier: int = state.get_instance_id() if state != null else 0
	if identifier != _state_id:
		_state_id = identifier
		_shown = ""
		_until = 0
	# 常驻目标也要清掉前一阶段挂起的刷新，否则 stale 会每帧要求重排。
	if pinned:
		_waiting = false
		_until = 0
		_shown = key
		return true
	if key.is_empty():
		_waiting = false
		_until = 0
		return false
	if key != _shown:
		if not free:
			_waiting = true
			return false
		_shown = key
		_until = now + HOLD_MS
		_waiting = false
	if _until > 0 and now >= _until:
		_until = 0
	return _until > 0


## 到点该收起、或等着补弹而现在能弹了：宿主据此重取一次目标条。
func stale(now: int) -> bool:
	return (_until > 0 and now >= _until) or (_waiting and free)


## 正在闪现剧情行。
func showing(now: int) -> bool:
	return _until > 0 and now < _until
