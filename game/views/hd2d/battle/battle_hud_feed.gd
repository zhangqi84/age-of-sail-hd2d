# 海战面板的舰栏数据与整份推送（从 Hd2dBattleView 拆出，只读 core 状态）。
class_name BattleHudFeed
extends RefCounted


## 舰栏一艘船：船名、船长（取头像）、耐久、水手（上限取本船人员舱 Ship.crew_capacity，与海上舰队栏同口径，
## RC-081）、炮门（上限不明时只写数值）。
static func unit(view: Hd2dBattleView, source: BattleUnit) -> CombatHudUnit:
	if source == null or source.durability <= 0:
		return null
	var state: GameState = view.session.ctx.state
	var result: CombatHudUnit = CombatHudUnit.new()
	result.display_name = view._ship_name(source.ship_uid)
	result.captain_id = source.captain_id
	var captain: Person = state.person(source.captain_id)
	result.captain_name = (
		view.overlay.label(InformationText.person_name(captain)) if captain else ""
	)
	result.durability = source.durability
	result.max_durability = source.max_durability
	result.crew = source.crew
	var ship: Ship = state.ship(source.ship_uid)
	result.max_crew = ship.crew_capacity if ship != null else 0
	result.cannons = source.cannons
	return result


## 整份发给面板：回合、风、双方存活船数、我方（正在下令的船）与敌方舰栏、最近一条战斗记录、指令菜单。
## 演出中按正在播放的快照（frame）数，平时按 core 当前状态。
static func push(view: Hd2dBattleView, frame: BattleFrame = null) -> void:
	apply(view, build(view, frame))


## 按当前（或快照 frame）算出面板内容，不碰面板（RC-446：同一帧多次推送先各自算好，帧末只交最后一份）。
static func build(view: Hd2dBattleView, frame: BattleFrame = null) -> BattleHudState:
	var combat: CombatService = view.session.ctx.services.combat
	var battle: BattleState = (
		frame.battle if frame != null and frame.battle != null else view._battle
	)
	var state: BattleHudState = BattleHudState.new()
	if battle != null:
		state.round = battle.shown_round()
		state.wind_direction = posmod(battle.wind_direction, Hd2dBattleView.DIRECTION_LABELS.size())
		state.wind_strength = battle.wind_strength
	var live: BattleState = combat.get_battle_state()
	if live != null:
		for side: BattleSide in live.sides:
			for unit: BattleUnit in side.units:
				if unit.durability <= 0 or (unit.orders & 0x40) != 0:
					continue
				# RC-270：按阵营计，友军援军算我方并另记。
				if not combat.is_player_camp(side):
					state.enemy_ships += 1
				else:
					state.own_ships += 1
					state.friend_ships += 0 if side.is_player else 1
	state.own = unit(
		view, combat.get_battle_unit(view._selected_uid) if view._selected_uid >= 0 else null
	)
	state.enemy = unit(
		view, combat.get_battle_unit(view._enemy_uid) if view._enemy_uid >= 0 else null
	)
	state.menu = view._hud_menu
	state.spoils = live != null and live.spoils
	# RC-400：战报条只在交战中显示最近一条战斗记录；进了战利品分配就收起，不把胜利长句再浮到顶边。
	state.message = "" if state.spoils else view._last_log
	view._targets.fill(view, state)
	return state


## 把算好的内容交给面板。
static func apply(view: Hd2dBattleView, state: BattleHudState) -> void:
	view.hud.show_state(state)
	if view.wind_vane != null:  # RC-262（主导 11-10）：战利品分配期间收起风向标，原型里没有。
		view.wind_vane.visible = not state.spoils
