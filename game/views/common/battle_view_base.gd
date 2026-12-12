# M4-A仅固定接口；后续批次接入画面。
class_name BattleViewBase
extends Node
var animation_speed: float = 1.0
## RC-369：宿主一口气 configure → 挂面板 → enter 时置 true，视图据此省掉开场重复的整份刷新（HD 视图只留
## attach_hud 那一次）；enter 后复位。单独调 configure 的场合不置，照旧当场刷新。
var hold_refresh: bool = false
var _warned: bool = false


func enter(_state: GameState) -> void:
	pass


func leave() -> void:
	pass


func request_input(_spec: BattleInputSpec) -> BattleCommand:
	if not _warned:
		_warned = true
		Diagnostics.warn(&"view.battle_pending")
	var answer: BattleCommand = BattleCommand.new()
	answer.cancelled = true
	return answer


## HD 皮肤的海战面板（ui-hd2d.md §6.8）：宿主只在 HD 皮肤下创建并挂上；默认不接（classic 不显示面板）。
func attach_hud(_hud: HdBattleHud) -> void:
	pass


func play_step(_from: Vector2i, _to: Vector2i, _direction: int) -> void:
	pass


func pick_cell(_screen_pos: Vector2) -> Vector2i:
	return Vector2i(-1, -1)


func focus_on(_cell: Vector2i) -> void:
	pass


## #133：输入和战斗内菜单显示前等待演出，不触碰随机。
func drain_events() -> void:
	pass


func on_event(_event: GameEvent) -> void:
	pass


func pick_on_map(_spec: MapPickSpec) -> Choice:
	return Choice.cancel()


## 就地作答的菜单（A2 帧 06：HD 海战信号做成底部面板）。不接管时返回 null，界面弹通用菜单。
func choose_here(_menu: MenuSpec) -> Choice:
	return null


## 就地作答的是／否确认（A2 帧 11：HD 海战撤退问句做成指向船的气泡）。不接管时返回 null，界面弹通用确认框。
func confirm_here(_question: TextRef) -> Choice:
	return null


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
