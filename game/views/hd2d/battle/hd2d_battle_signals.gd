# A2 海战子层帧 06（定稿 local/ui-spec/a2-battle/final/06_信号.png，用户 11-11 选 B）：信号的画面调度。
# 原版信号是三行开关菜单（撤离、集结/分散、攻势/守势，每次作答切换一位，退出时传给全舰队）。HD 皮肤下
# 不弹通用菜单，改成底部横排面板三组分段钮（HdBattleSignals），指令菜单停在“信号”行；每切一组在顶栏下
# 出“已下达信号：X”短讯。作答值与原版相同（组号 0～2，取消＝退出），规则（PlayerOrderFlow.signals）不变。
class_name Hd2dBattleSignals
extends RefCounted

## 三组对应的信号位（与 PlayerOrderFlow.signals 同序）：撤离 08、集结 04、攻势 01。
const MASKS: Array[int] = [8, 4, 1]
## 原版选项字（中文 MAIN.EXE）：集结、分散、攻势、守势；撤离组的组名也用原版“撤离”。
const RETREAT_TEXT: int = 0x460a9
const OPTION_TEXTS: Array[int] = [0x460b7, 0x460be, 0x460c5, 0x460cc]


## 信号菜单由面板作答；别的菜单、没有 HD 面板或找不到下令的船时返回 null。
func choose(view: Hd2dBattleView, menu: MenuSpec) -> Choice:
	if menu.id != &"combat.signal" or view.hud == null or view.session == null:
		return null
	var combat: CombatService = view.session.ctx.services.combat as CombatService
	var head: BattleUnit = combat.get_battle_unit(view._selected_uid) if combat != null else null
	if head == null:
		return null
	var current: Array[bool] = []
	for mask: int in MASKS:
		current.append((head.orders & mask) != 0)
	view._hud_menu = Hd2dBattleRetreat.held(view._retreat.last_menu)
	view._push_hud()
	view.flush_hud()  # RC-446：推送帧末才交给面板，接着要直接改面板时先交付，保持先推后改的顺序
	view.hud.hold_row(CommandRules.ACTIONS.find(&"signal"))
	view.hud.signals.show_panel(texts(view), current)
	var group: int = await view.hud.signals.picked
	if group < 0:
		view.hud.signals.close()
		view._hud_menu = null
		view._push_hud()
		return Choice.cancel()
	view.hud.signals.show_toast(issued(view, group, not current[group]))
	return Choice.answer(group)


## 面板文字：[标题, 三组名, 六个钮（每组先置位项）, 说明]。
static func texts(view: Hd2dBattleView) -> Array[String]:
	var result: Array[String] = [
		view.overlay.label(TextRef.ui("battle.hud.action.signal")),
		_main(view, RETREAT_TEXT),
		view.overlay.label(TextRef.ui("battle.signal.formation")),
		view.overlay.label(TextRef.ui("battle.signal.stance")),
		view.overlay.label(TextRef.ui("battle.signal.on")),
		view.overlay.label(TextRef.ui("battle.signal.off")),
	]
	for offset: int in OPTION_TEXTS:
		result.append(_main(view, offset))
	result.append(view.overlay.label(TextRef.ui("battle.signal.note")))
	return result


## 切换后的短讯：“已下达信号：集结”；撤离关掉时写“取消撤离”。
static func issued(view: Hd2dBattleView, group: int, now_on: bool) -> String:
	var value: String
	match group:
		0:
			value = (
				_main(view, RETREAT_TEXT)
				if now_on
				else view.overlay.label(TextRef.ui("battle.signal.retreat_off"))
			)
		_:
			var index: int = (group - 1) * 2 + (0 if now_on else 1)
			value = _main(view, OPTION_TEXTS[index])
	return view.overlay.label(TextRef.ui("battle.signal.issued", [value]))


static func _main(view: Hd2dBattleView, offset: int) -> String:
	return view.overlay.label(InformationText.main(offset)).strip_edges()
