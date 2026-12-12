# RC-446（RC21 实机：海战待机结算一帧里连推 3～4 次 HUD，单帧推送合计 23～47 ms）：同一帧的推送合并。
# 每次推送当场按此刻（或演出快照）算好内容（BattleHudFeed.build），帧末才交给面板（BattleHudFeed.apply）；
# 同一帧再推只换成新算的这份，面板一帧最多更新一次，交上去的就是本帧最后一份，画面与逐次推送相同。
# 面板处理任何输入前先 flush（HdBattleHud.flush_pending），玩家点到的一定是最新菜单；这种情况多交一次。
class_name BattleHudPush
extends RefCounted

## 关掉时每次推送当场交给面板（改前的逐次推送，测试对照用）。
var coalesce: bool = true
var _view: Hd2dBattleView
var _pending: BattleHudState = null


func _init(view: Hd2dBattleView) -> void:
	_view = view


## 算好内容、留到帧末交付；本帧第一次时排上帧末交付。
func push(frame: BattleFrame) -> void:
	if not coalesce:
		_pending = BattleHudFeed.build(_view, frame)
		flush()
		return
	if _pending == null:
		flush.call_deferred()
	_pending = BattleHudFeed.build(_view, frame)


func has_pending() -> bool:
	return _pending != null


## 有待交的就立即交给面板（帧末、输入前与测试同帧回读时调）；没有就什么也不做。
func flush() -> void:
	var next: BattleHudState = _pending
	_pending = null
	if next == null or not is_instance_valid(_view):
		return
	var hud: HdBattleHud = _view.hud
	if hud == null or not is_instance_valid(hud):
		return
	var started: int = FrameLog.begin()
	_view.hud_applies += 1
	BattleHudFeed.apply(_view, next)
	# 方位箭头让开面板（arrow_keepouts）：面板刚换了内容，按新面板重排，同逐次推送时推完再排。
	_view._show_bearings()
	FrameLog.lap(&"battle_push_hud", started)
