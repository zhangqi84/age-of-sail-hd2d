# A2 海战子层帧 11、12（定稿 local/ui-spec/a2-battle/final/11、12，用户 11-11 选 B）：撤退的画面调度。
# 帧 11：玩家点“撤退”后，原版问句（CombatText 776）不弹通用确认框，改在船旁出气泡；船加亮光圈（V4）、
# 金色箭头指向最近的场外方向（V6），指令菜单停在“撤退”行。帧 12：答“是”后船淡出驶离（V7），
# 左上横幅“N号舰 撤出战场／点击跳过”，演出放完（或跳过）才接下一艘船的输入。
# 只是画面：作答值照旧交回流程（是 1、否 0），撤退的规则（CommandRules.leave）不变，不取随机。
class_name Hd2dBattleRetreat
extends RefCounted

## 离场演出时长（动画速度 1）与驶出的格数。
const LEAVE_SECONDS: float = 1.6
const LEAVE_CELLS: int = 3

## 上一道指令是撤退：下一次确认由气泡作答。
var armed: bool = false
## 上一道指令是移动：随后的选敌取消时先问一句（帧 05）。
var moved: bool = false
## 正在离场的船（-1 表示没有）。
var leaving_uid: int = -1
## 最近一次作答的指令菜单（子层打开时留在原处用，见 held）。
var last_menu: CombatHudMenu
var _uid: int = -1
var _tween: Tween


## 视图收到面板指令后记下：是撤退就准备下一次确认用气泡。
func note_command(command: BattleCommand, uid: int, menu: CombatHudMenu) -> void:
	armed = command != null and not command.cancelled and command.action == &"retreat"
	moved = command != null and not command.cancelled and command.action == &"move"
	_uid = uid
	last_menu = menu


## 战场边缘格朝场外的一步（左右缘优先）。
static func exit_step(cell: Vector2i) -> Vector2i:
	if cell.x <= 0:
		return Vector2i(-1, 0)
	if cell.x >= BattleMap.WIDTH - 1:
		return Vector2i(1, 0)
	if cell.y <= 0:
		return Vector2i(0, -1)
	return Vector2i(0, 1)


## 帧 11：气泡作答。不是撤退的确认、没有 HD 面板或船已不在时返回 null，交通用确认框。
func ask(view: Hd2dBattleView, question: TextRef) -> Choice:
	if not armed or view.hud == null or view.session == null:
		armed = false
		return null
	armed = false
	var combat: CombatService = view.session.ctx.services.combat as CombatService
	var unit: BattleUnit = combat.get_battle_unit(_uid) if combat != null else null
	if unit == null or not view.unit_layer.has_unit(_uid):
		return null
	var step: Vector2i = exit_step(unit.position)
	var ship: Vector2 = view.cell_screen_position(unit.position)
	var outward: Vector2 = view.cell_screen_position(unit.position + step * 2) - ship
	view.grid.set_targets([unit.position], 2)
	var yes: bool = await _bubble(view, unit, question, outward, &"retreat")
	view.grid.set_targets([unit.position], 0)
	# 定稿帧 12：离场演出时指令菜单仍在原处（不接键），演出放完才换下一艘船的菜单。
	view._hud_menu = held(last_menu, false) if yes else null
	if yes:
		# 船驶离后原格不再留光标。
		view.grid.set_cursor(Vector2i(-1, -1))
		_leave(view, unit, step)
	view._push_hud()
	return Choice.answer(1 if yes else 0)


## 帧 05（定稿 05_移动后取消攻击）：移动后选敌时取消，原版直接结束这艘船的行动；HD 皮肤下先在船旁问
## “不攻击，结束行动？”（是／否，默认否）。答是照原样把取消交回流程，答否重新选敌。只是画面，不取随机。
## owner 为选格开始时的流程上下文：读档换了会话就取消。
func after_pick(
	view: Hd2dBattleView, spec: MapPickSpec, answer: Choice, owner: FlowContext
) -> Choice:
	if view.session == null or view.session.ctx != owner:
		return Choice.cancel()
	if not moved or spec == null or spec.id != &"combat.attack" or not answer.cancelled:
		return answer
	if view.hud == null or view.session == null:
		return answer
	var combat: CombatService = view.session.ctx.services.combat as CombatService
	var unit: BattleUnit = combat.get_battle_unit(_uid) if combat != null else null
	if unit == null or not view.unit_layer.has_unit(_uid):
		return answer
	var question: TextRef = TextRef.ui("battle.attack.skip_confirm")
	var yes: bool = await _bubble(view, unit, question, Vector2.ZERO, &"move")
	view._hud_menu = null
	view._push_hud()
	if yes:
		moved = false
		return answer
	return await view.pick_on_map(spec)


## 船旁深色气泡问一句（是／否），指令菜单停在 action 那一行（只显示）；返回是否答“是”。
func _bubble(
	view: Hd2dBattleView, unit: BattleUnit, question: TextRef, outward: Vector2, action: StringName
) -> bool:
	var ship: Vector2 = view.cell_screen_position(unit.position)
	view._hud_menu = held(last_menu)
	view._push_hud()
	view.flush_hud()  # RC-446：推送帧末才交给面板，接着要直接改面板时先交付，保持先推后改的顺序
	view.hud.hold_row(CommandRules.ACTIONS.find(action))
	var others: Array[Rect2] = []
	for other: BattleUnit in view.units:
		if other.id() != _uid and view.unit_layer.has_unit(other.id()):
			others.append(ship_box(view, other.id()))
	view.hud.retreat.ask(
		ship,
		ship_box(view, _uid),
		others,
		view.hud.rects() + view.hud.focus_keepouts(),
		outward,
		view.overlay.label(question),
		view.overlay.label(TextRef.ui("common.yes")),
		view.overlay.label(TextRef.ui("common.no"))
	)
	return await view.hud.retreat.answered


## 菜单的只显示副本（不接键）。idle：行不抢焦点（只亮停住的那一行）；离场演出时为 false，焦点落在首行
## （定稿帧 12 停在“移动”）。
static func held(menu: CombatHudMenu, idle: bool = true) -> CombatHudMenu:
	if menu == null:
		return null
	var copy: CombatHudMenu = CombatHudMenu.new()
	copy.id = menu.id
	copy.options = menu.options
	copy.held = true
	copy.rows_idle = idle
	return copy


## 船身（含桅帆与底圈）在屏幕上的包围盒：船长见方的底面四角与桅顶投到画面。
static func ship_box(view: Hd2dBattleView, uid: int) -> Rect2:
	var center: Vector3 = view.unit_layer.unit_point(uid)
	var half: float = view.unit_layer.unit_length(uid) * 0.5
	var top: float = view.unit_layer.unit_height(uid)
	var box: Rect2 = Rect2(_screen(view, center), Vector2.ZERO)
	for corner: Vector3 in [
		Vector3(-half, 0, -half),
		Vector3(half, 0, half),
		Vector3(-half, 0, half),
		Vector3(half, 0, -half),
		Vector3(0, top, 0),
	]:
		box = box.expand(_screen(view, center + corner))
	return box


static func _screen(view: Hd2dBattleView, point: Vector3) -> Vector2:
	return view.board.to_screen(Hd2dPicker.screen_of(view.board.stage.camera(), point))


## 帧 12：船淡出驶离、横幅；放完前 drain 等着它。
func _leave(view: Hd2dBattleView, unit: BattleUnit, step: Vector2i) -> void:
	leaving_uid = unit.id()
	var seconds: float = LEAVE_SECONDS / view.animation_speed if view.animation_speed > 0.0 else 0.0
	_tween = view.unit_layer.leave_field(leaving_uid, step, LEAVE_CELLS, seconds)
	if _tween == null:
		leaving_uid = -1
		view._hud_menu = null
		return
	view.flush_hud()
	view.hud.retreat.show_banner(
		view.overlay.label(TextRef.ui("battle.retreat.left", [unit.ordinal + 1])),
		view.overlay.label(TextRef.ui("battle.retreat.skip"))
	)
	if not view.hud.retreat.skipped.is_connected(skip):
		view.hud.retreat.skipped.connect(skip)


## 点击跳过：离场补间快进到结束。
func skip() -> void:
	if _tween != null and _tween.is_running():
		_tween.custom_step(LEAVE_SECONDS * 10.0)


## 下一次输入前等离场放完，再收横幅。
func drain(view: Hd2dBattleView) -> void:
	if leaving_uid < 0:
		return
	while _tween != null and _tween.is_running():
		await view.get_tree().process_frame
	_tween = null
	leaving_uid = -1
	view._hud_menu = null
	if view.hud != null and is_instance_valid(view.hud):
		view.hud.retreat.hide_banner()
