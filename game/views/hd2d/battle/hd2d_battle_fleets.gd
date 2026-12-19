# A2 海战子层帧 17（定稿 local/ui-spec/a2-battle/final/17_敌舰队名单.png）：情报“敌舰队／敌提督”选舰队的画面调度。
# 原版多支舰队时列提督名（友军另列在后、名字前标“友军”），选一支后看该舰队（或提督）的情报面板，看完回到列表；
# 只有一支时直接进面板（流程本来就不问，这里不碰）。HD 皮肤下列表改成底部通栏舰队卡（HdBattleFleetList）：
# 卡上写提督、艘数、敌方／友军签，用户 11-16 定不画总耐久条。光标移上或点一下在地图上用实线亮圈标出该舰队，
# 再点或按确认才作答（值同原版：舰队的 side.index），右键或取消＝取消。只读状态，不取随机。
class_name Hd2dBattleFleets
extends RefCounted

const STRIP: String = "battle.fleets.strip"

var _marked: Array[Vector2i] = []


func choose(view: Hd2dBattleView, menu: MenuSpec) -> Choice:
	if menu.id != &"combat.information.fleets" or view.hud == null or view.session == null:
		return null
	var combat: CombatService = view.session.ctx.services.combat as CombatService
	if combat == null:
		return null
	var sides: Array[BattleSide] = []
	var entries: Array[Dictionary] = []
	for option: MenuOption in menu.options:
		var side: BattleSide = _side(view, option.value)
		if side == null:
			return null
		sides.append(side)
		entries.append(entry(view, combat, side))
	var panel: HdBattleFleetList = view.hud.fleet_list
	var mark: Callable = func(index: int) -> void: _mark(view, combat, sides[index])
	panel.selected.connect(mark)
	view._hud_menu = Hd2dBattleRetreat.held(view._retreat.last_menu)
	view._push_hud()
	view.flush_hud()  # RC-446：推送帧末才交给面板，接着要直接改面板时先交付，保持先推后改的顺序
	view.hud.hold_row(CommandRules.ACTIONS.find(&"information"))
	# 提示写在通栏右上角（不用深底提示条压羊皮纸），按最近的输入设备换说法。
	var strip: HdBattleHintStrip = view.hud.hint_strip
	var say: Callable = func(device: StringName) -> void:
		panel.set_prompt(view.overlay.label(TextRef.ui(STRIP + "." + String(device))))
	say.call(strip.device)
	strip.device_changed.connect(say)
	for row: int in menu.options.size():
		if menu.options[row].value == menu.initial_focus:
			panel.current = row
	panel.show_list(view.overlay.label(TextRef.ui("battle.fleets.title")), entries)
	var index: int = await panel.picked
	strip.device_changed.disconnect(say)
	panel.selected.disconnect(mark)
	panel.close()
	_clear(view)
	view._hud_menu = null
	view._push_hud()
	if index < 0 or index >= sides.size():
		return Choice.cancel()
	return Choice.answer(menu.options[index].value)


## 一张卡：提督名、艘数（场上还在的船）、敌方／友军签、是否友军、像章头像；没有船（全沉／全撤出）时压暗。
static func entry(view: Hd2dBattleView, combat: CombatService, side: BattleSide) -> Dictionary:
	var admiral: Person = view.session.ctx.state.person(side.admiral_id)
	var ally: bool = combat.is_player_camp(side)
	var count: int = ships(combat, side).size()
	return {
		"name": view.overlay.label(InformationText.person_name(admiral)) if admiral else "",
		"count": view.overlay.label(TextRef.ui("battle.fleets.ships", [count])),
		"side": view.overlay.label(TextRef.ui("battle.side.ally" if ally else "battle.side.enemy")),
		"ally": ally,
		"empty": count == 0,
		"face": view.hud.face(side.admiral_id),
	}


## 这支舰队还在场上的船（未沉、未撤出；视窗外的也算）。
static func ships(_combat: CombatService, side: BattleSide) -> Array[BattleUnit]:
	var result: Array[BattleUnit] = []
	for unit: BattleUnit in side.units:
		if unit.durability > 0 and (unit.orders & 0x40) == 0:
			result.append(unit)
	return result


func _mark(view: Hd2dBattleView, combat: CombatService, side: BattleSide) -> void:
	_clear(view)
	for unit: BattleUnit in ships(combat, side):
		_marked.append(unit.position)
	view.grid.set_targets(_marked, 3)


func _clear(view: Hd2dBattleView) -> void:
	if not _marked.is_empty():
		view.grid.set_targets(_marked, 0)
	_marked.clear()


static func _side(view: Hd2dBattleView, index: int) -> BattleSide:
	for side: BattleSide in view._battle.sides:
		if side.index == index:
			return side
	return null
