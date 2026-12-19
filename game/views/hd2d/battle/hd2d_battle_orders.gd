# A2 海战子层帧 08（定稿 local/ui-spec/a2-battle/final/08_命令·下令.png，用户 11-11 选 B）：个别下令的画面调度。
# 原版个别下令：地图上选我方一艘船，再是三行开关菜单（策略、战术、对象，每次作答切换一行，对象切到锁定时
# 再在地图上选敌船），取消退出。HD 皮肤下三行菜单改成指令面板原位的“命令·2号舰”面板（HdBattleOrders），
# 该船加亮光圈。DEC-MODERNIZE 交互改动（主导 11-16）：面板里的切换先只记在界面层草稿（一份临时 BattleUnit），
# 按“完成”才按原版逐项作答提交给流程（每次作答切换一行；对象切到锁定时流程照旧要选敌船，由草稿里选好的
# 那艘自动作答）；按“返回”整份草稿丢弃，流程只收到一次取消，规则状态零改动。三行切换都不取随机。
class_name Hd2dBattleOrders
extends RefCounted

## 三行对应的命令位（CommandRules.order_toggle）：策略 02、战术 10、对象 80。
const MASKS: Array[int] = [2, 0x10, 0x80]

## 最近一次选中的我方船（combat.orders.ship 的作答）。
var ship_uid: int = -1
## 草稿：面板上看到的命令位与锁定目标（临时单位，不是规则状态）。
var draft: BattleUnit
var _commits: Array[int] = []
var _committing: bool = false
var _target: int = -1


## 视图选格结束时记下：选的是个别下令的船就记住它。
func note_pick(spec: MapPickSpec, answer: Choice) -> void:
	if spec != null and spec.id == &"combat.orders.ship" and not answer.cancelled:
		ship_uid = answer.value


## 提交途中流程要选敌船（combat.orders.target）：直接答草稿里选好的那艘（不在可选里就取消，流程照旧清目标）。
func auto_target(spec: MapPickSpec) -> Choice:
	if not _committing or spec == null or spec.id != &"combat.orders.target":
		return null
	for option: MenuOption in spec.options:
		if option.enabled and option.value == _target:
			return Choice.answer(_target)
	return Choice.cancel()


## 下令菜单由面板作答；没有 HD 面板或找不到那艘船时返回 null（交通用菜单）。
func choose(view: Hd2dBattleView, menu: MenuSpec) -> Choice:
	var unit: BattleUnit = _unit(view, menu)
	if unit == null:
		return null
	if _committing:
		return _next_commit(view)
	var panel: HdBattleOrders = view.hud.orders
	draft = BattleUnit.new()
	draft.orders = unit.orders
	draft.target_uid = unit.target_uid
	panel.set_done_text(
		view.overlay.label(TextRef.ui("battle.orders.done")),
		view.overlay.label(TextRef.ui("common.back"))
	)
	view.grid.set_cursor(unit.position)
	var heading: String = view.overlay.label(TextRef.ui("battle.orders.title", [unit.ordinal + 1]))
	var battle: BattleState = (view.session.ctx.services.combat as CombatService).get_battle_state()
	var value: int = 0
	while value >= 0:
		panel.show_orders(heading, lines(view, PlayerOrderFlow.order_entries(battle, draft)))
		BattleFraming.apply(view)
		view._push_hud()
		panel.waiting = true
		value = await panel.picked
		panel.waiting = false
		if value >= 0:
			await _toggle(view, unit, battle, value)
	if value == HdBattleOrders.DONE:
		_commits = commits(unit, draft)
		_target = draft.target_uid
		_committing = true
		return _next_commit(view)
	return _close(view)


## 草稿里切一行：策略、战术直接切；对象从委任切到锁定时先在地图上选敌船（选了才切，取消不变）。
func _toggle(view: Hd2dBattleView, unit: BattleUnit, battle: BattleState, row: int) -> void:
	if row != 2 or (draft.orders & MASKS[2]) != 0:
		CommandRules.order_toggle(draft, row)
		return
	var pick: MapPickSpec = MapPickSpec.new()
	pick.id = &"combat.orders.target"
	# 候选与 PlayerOrderFlow._target 相同：视窗内的对方船。
	for enemy: BattleUnit in AiScores.opponents(battle, unit.side):
		if battle.viewport.has_point(enemy.position):
			pick.options.append(
				MenuOption.make(enemy.id(), TextRef.ui("combat.ship", [enemy.ship_uid]))
			)
	var answer: Choice = await view.pick_on_map(pick)
	view.grid.set_cursor(unit.position)
	if not answer.cancelled:
		CommandRules.order_toggle(draft, 2)
		draft.target_uid = answer.value


## 提交要作答的行（按行序）：策略、战术与原先不同就切一次；对象原先锁定而草稿委任或换了目标先切掉，
## 草稿锁定而原先委任或换了目标再切上（流程随即要选敌船，由 auto_target 答草稿的目标）。
static func commits(origin: BattleUnit, wanted: BattleUnit) -> Array[int]:
	var result: Array[int] = []
	for row: int in 2:
		if (origin.orders & MASKS[row]) != (wanted.orders & MASKS[row]):
			result.append(row)
	var was: bool = (origin.orders & MASKS[2]) != 0
	var now: bool = (wanted.orders & MASKS[2]) != 0
	var changed: bool = was and now and origin.target_uid != wanted.target_uid
	if was and (not now or changed):
		result.append(2)
	if now and (not was or changed):
		result.append(2)
	return result


func _next_commit(view: Hd2dBattleView) -> Choice:
	if _commits.is_empty():
		return _close(view)
	var row: int = _commits[0]
	_commits.remove_at(0)
	return Choice.answer(row)


func _unit(view: Hd2dBattleView, menu: MenuSpec) -> BattleUnit:
	if menu.id != &"combat.orders" or view.hud == null or view.session == null:
		return null
	var combat: CombatService = view.session.ctx.services.combat as CombatService
	return combat.get_battle_unit(ship_uid) if combat != null else null


func _close(view: Hd2dBattleView) -> Choice:
	_committing = false
	_commits.clear()
	_target = -1
	draft = null
	view.hud.orders.close()
	BattleFraming.apply(view)
	view.grid.set_cursor(Vector2i(-1, -1))
	view._push_hud()
	return Choice.cancel()


## 三行 [标签, 值]：取“标签：值”两段（PlayerOrderFlow.order_entries），去掉冒号与对齐空格。
static func lines(view: Hd2dBattleView, entries: Array[MenuOption]) -> Array[PackedStringArray]:
	var result: Array[PackedStringArray] = []
	for option: MenuOption in entries:
		var parts: Array = option.label.args if option.label != null else []
		var label: String = ""
		var value: String = view.overlay.label(option.label)
		if parts.size() >= 2 and parts[0] is TextRef and parts[1] is TextRef:
			var head: TextRef = parts[0]
			var tail: TextRef = parts[1]
			label = view.overlay.label(head).strip_edges().trim_suffix("：").trim_suffix(":")
			value = view.overlay.label(tail)
		result.append(PackedStringArray([label, UiSkinHd.tighten(value).strip_edges()]))
	return result
