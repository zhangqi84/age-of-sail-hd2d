# RC-412：海战视图的事件播放队列（drain）：逐个按序消费 BattleFrame；连续的无动画事件（如每轮 40 个 combat.round）
# 整串只在末尾刷新一次画面与 HUD，遇到带动画的事件前先把这一串刷掉。最终画面与逐个播放时逐字相同。
class_name Hd2dBattleDrain
extends RefCounted

## 带动画或要等待的事件（见 Hd2dBattleView._play_event）；其余事件按串合并刷新。
const ANIMATED: Array[StringName] = [
	&"combat.ship_sunk", &"combat.moved", &"combat.move_preview", &"combat.shot", &"combat.boarded"
]


static func run(view: Hd2dBattleView) -> void:
	var quiet: BattleFrame = null
	var quiet_units: BattleFrame = null
	while not view._queue.is_empty() and view._active:
		var frame: BattleFrame = view._queue.pop_front()
		if view._sfx.hold_if_sound(frame.event):
			continue
		if view.coalesce_quiet and is_quiet(frame.event):
			view._sfx.before(frame.event)
			_absorb(view, frame.event)
			quiet = frame
			if frame.battle != null:
				quiet_units = frame
			continue
		_flush(view, quiet, quiet_units)
		quiet = null
		quiet_units = null
		await view._play_event(frame)
		view._push_hud(frame)
	var started: int = FrameLog.begin()
	_flush(view, quiet, quiet_units)
	FrameLog.lap(&"battle_drain_tail", started)


static func is_quiet(event: GameEvent) -> bool:
	return event.type not in ANIMATED


## 无动画事件自身的状态改动（不含刷新）：照逐个播放时的顺序立即生效。
static func _absorb(view: Hd2dBattleView, event: GameEvent) -> void:
	if event.type == &"combat.log" and event.data.get("text") is TextRef:
		var ref: TextRef = event.data["text"]
		view._last_log = view.overlay.label(ref)
		view.panels.push_log(view._last_log)


## 一串无动画事件的收尾：等同于逐个播放时最后一个事件留下的画面与 HUD。
static func _flush(view: Hd2dBattleView, last: BattleFrame, last_units: BattleFrame) -> void:
	if last == null:
		return
	view.quiet_flushes += 1
	view.refresh()
	if last_units != null:
		view._show_units(last_units.units, last_units.battle, last_units.offscreen_enemies)
		view._show_bearings()
	view._push_hud(last)
