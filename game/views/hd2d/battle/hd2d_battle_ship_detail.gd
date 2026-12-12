# A2 海战子层帧 16（定稿 local/ui-spec/a2-battle/final/16_敌船详情.png）：情报“敌船”的画面调度。
# 原版先在地图上选一艘敌船，再出敌船情报面板（InformationPanelRules.enemy_ship：舰队提督、耐久、舵、帆、水手
# 各“当前／上限”）。HD 皮肤下面板改成羊皮纸详情卡（HdBattleShipCard），全屏压暗、该船聚光，指令菜单停在
# “情报”行。用户 11-16 定方案 A：内容照原版，不加炮门与能力表。数值取流程交来的面板字段，只读不写，不取随机。
class_name Hd2dBattleShipDetail
extends RefCounted

## 最近一次在地图上选中查看的敌船（combat.information.enemy_ship 的作答）。
var unit_id: int = -1
## 帧 17：选舰队的名单。
var fleets: Hd2dBattleFleets = Hd2dBattleFleets.new()


## 视图选格结束时记下：选的是情报“敌船”就记住它。
func note_pick(spec: MapPickSpec, answer: Choice) -> void:
	if spec != null and spec.id == &"combat.information.enemy_ship" and not answer.cancelled:
		unit_id = answer.value


## 敌船情报面板由详情卡作答（看完关闭＝原版的等键），选舰队交名单；别的或没有 HD 面板时返回 null。
func choose(view: Hd2dBattleView, menu: MenuSpec) -> Choice:
	if menu.id == &"combat.information.fleets":
		return await fleets.choose(view, menu)
	if menu.id != &"combat.information.enemy_ship_panel" or not menu is InfoPanelSpec:
		return null
	if view.hud == null or view.session == null:
		return null
	var combat: CombatService = view.session.ctx.services.combat as CombatService
	var unit: BattleUnit = combat.get_battle_unit(unit_id) if combat != null else null
	if unit == null:
		return null
	var spec: InfoPanelSpec = menu
	view._hud_menu = Hd2dBattleRetreat.held(view._retreat.last_menu)
	view._push_hud()
	view.flush_hud()  # RC-446：推送帧末才交给面板，接着要直接改面板时先交付，保持先推后改的顺序
	view.hud.hold_row(CommandRules.ACTIONS.find(&"information"))
	view.hud.hint_strip.show_prompt("battle.ship_card.strip")
	view.hud.ship_card.show_card(
		view.cell_screen_position(unit.position), card_data(view, spec, unit)
	)
	await view.hud.ship_card.closed
	view.hud.hint_strip.show_prompt("")
	view._hud_menu = null
	view._push_hud()
	return Choice.cancel()


## 卡上的字与数：船名、敌方签、船型、提督（头像、名字）、原版四项“当前／上限”、标题。
static func card_data(view: Hd2dBattleView, spec: InfoPanelSpec, unit: BattleUnit) -> Dictionary:
	var state: GameState = view.session.ctx.state
	var data: GameData = view.session.ctx.data
	var ship: Ship = state.ship(unit.ship_uid)
	var kind: ShipTypeDef = data.ship_type(ship.type_id) if ship != null and data != null else null
	var admiral_id: int = view._battle.sides[unit.side].admiral_id
	var admiral: Person = state.person(admiral_id)
	var rows: Array[Dictionary] = []
	for field: Dictionary in spec.fields:
		var key: String = str(field.get("key", ""))
		var value: Variant = field.get("value")
		if not key.begins_with("stat_") or not value is TextRef:
			continue
		var text: TextRef = value
		if text.args.size() < 3 or not text.args[0] is TextRef:
			continue
		var caption: TextRef = text.args[0]
		rows.append(
			{"label": view.overlay.label(caption), "value": text.args[1], "max": text.args[2]}
		)
	return {
		"title": view.overlay.label(TextRef.ui("battle.ship_card.title")),
		"name": view.overlay.label(spec.title) if spec.title != null else "",
		"side": view.overlay.label(TextRef.ui("battle.side.enemy")),
		"type": view.overlay.label(kind.name) if kind != null else "",
		"role": view.overlay.label(TextRef.ui("modern.admiral")),
		"admiral": view.overlay.label(InformationText.person_name(admiral)) if admiral else "",
		"face": view.hud.face(admiral_id),
		"rows": rows,
	}
