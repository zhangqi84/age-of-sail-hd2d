# M4-A仅固定接口；后续批次接入画面。
class_name DuelViewBase
extends Node
var animation_speed: float = 1.0
var _warned: bool = false


func enter(_state: GameState) -> void:
	pass


func leave() -> void:
	pass


func request_input(_spec: DuelInputSpec) -> DuelCommand:
	if not _warned:
		_warned = true
		Diagnostics.warn(&"view.duel_pending")
	var answer: DuelCommand = DuelCommand.new()
	answer.cancelled = true
	return answer


func play_step(_from: Vector2i, _to: Vector2i, _direction: int) -> void:
	pass


func pick_cell(_screen_pos: Vector2) -> Vector2i:
	return Vector2i(-1, -1)


func focus_on(_cell: Vector2i) -> void:
	pass


## HD 皮肤的单挑面板（ui-hd2d.md §6.9）：宿主只在 HD 皮肤下创建并挂上；默认不接（classic 不显示面板）。
func attach_hud(_hud: HdDuelHud) -> void:
	pass


## #133：输入和战斗内菜单显示前等待演出，不触碰随机。
func drain_events() -> void:
	pass


func on_event(_event: GameEvent) -> void:
	pass


## #133：场景宿主仅依赖视图基类，HD-2D可实现同一表现接口。
func configure(_owner: GameSession, _art: ArtResolver, speed: float = 1.0) -> void:
	animation_speed = maxf(0.0, speed)


func configure_presentation(_labeler: Callable, _theme: Theme, _layer: int) -> void:
	pass


## #207：覆盖层是否在等菜单/格子输入；手柄方向连发与返回键判断用。
func is_menu_waiting() -> bool:
	return false


func set_input_paused(_value: bool) -> void:
	pass


func refresh_layout() -> void:
	pass


func hide_view() -> void:
	pass


## 常驻偏好入口需避让的本视图控件屏幕区域；默认无，宿主只经此基类接口查询（R8）。
func protected_ui_rects() -> Array[Rect2]:
	return []


## 状态条开场：双方姓名（RC-057：不再显示交换次数、动作编号等内部编码）。
static func status_start(player_name: String, opponent_name: String) -> TextRef:
	return TextRef.ui("duel.status", [player_name, opponent_name])


## 一次交锋的状态条：攻方以哪一招进攻、守方以哪一招应对，命中时写伤害，否则写被挡下。
## names 按规则侧序（0、1）给姓名；招式名取与指令按钮同一份原版文字（DuelFlow.ATTACK_TEXT、DEFENSE_TEXT），
## 经 label（TextRef → 显示文字）取出后去掉按钮对齐用的汉字间空格（“劈  刺”→“劈刺”）。
static func status_round(
	names: Array[String], actor: int, moves: Array, damage: int, label: Callable
) -> TextRef:
	var attack: int = moves[actor]
	var defense: int = moves[1 - actor]
	var attack_name: String = label.call(_move_label(DuelFlow.ATTACK_TEXT, attack))
	var defense_name: String = label.call(_move_label(DuelFlow.DEFENSE_TEXT, defense))
	var args: Array = [
		names[actor],
		UiSkinHd.tighten(attack_name),
		names[1 - actor],
		UiSkinHd.tighten(defense_name),
	]
	if damage > 0:
		args.append(damage)
		return TextRef.ui("duel.round_hit", args)
	return TextRef.ui("duel.round_blocked", args)


static func _move_label(offsets: Array[int], move: int) -> TextRef:
	if move < 0 or move >= offsets.size():
		return TextRef.ui("duel.move_unknown")
	return TextRef.of(StringName("dos-zh:MAIN.EXE:byte:%08X" % offsets[move]))
