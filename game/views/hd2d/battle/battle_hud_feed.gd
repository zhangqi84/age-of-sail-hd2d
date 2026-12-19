# 海战面板的舰栏数据与整份推送（从 Hd2dBattleView 拆出，只读 core 状态）。
class_name BattleHudFeed
extends RefCounted


## 与 CombatService.list_visible_units 的在场条件一致。水手归零的船仍可留在战场。
static func _in_play(source: BattleUnit) -> bool:
	return source != null and source.durability > 0 and (source.orders & 0x40) == 0


## RCW-0286：舰栏按全战场身份判阵营，只有敌舰栏受逻辑视窗限制。
static func _valid_enemy(combat: CombatService, battle: BattleState, uid: int) -> BattleUnit:
	var source: BattleUnit = combat.get_battle_unit(uid) if uid >= 0 else null
	if not _in_play(source) or combat.is_player_camp_unit(source):
		return null
	if battle != null and not battle.viewport.has_point(source.position):
		return null
	return source


## 写入或恢复目标时也走同一守卫。
static func enemy_uid(combat: CombatService, uid: int) -> int:
	return uid if _valid_enemy(combat, combat.get_battle_state(), uid) != null else -1


## 舰栏一艘船：船名、船长（取头像）、耐久、水手（上限取本船人员舱 Ship.crew_capacity，与海上舰队栏同口径，
## RC-081）、炮门（上限不明时只写数值）。
static func unit(view: Hd2dBattleView, source: BattleUnit) -> CombatHudUnit:
	if not _in_play(source):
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
				if not _in_play(unit):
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
	var enemy: BattleUnit = _valid_enemy(combat, live, view._enemy_uid)
	# 演出时还要受快照视窗限制，不用旧帧清掉当前目标。
	if enemy != null and battle != null and not battle.viewport.has_point(enemy.position):
		enemy = null
	state.enemy = unit(view, enemy)
	if enemy == null and frame == null and not view._draining:
		view._enemy_uid = -1
	state.menu = view._hud_menu
	state.spoils = live != null and live.spoils
	# RC-400：战报条只在交战中显示最近一条战斗记录；进了战利品分配就收起，不把胜利长句再浮到顶边。
	state.message = "" if state.spoils else view._last_log
	view._targets.fill(view, state)
	return state


## 把算好的内容交给面板。
static func apply(view: Hd2dBattleView, state: BattleHudState) -> void:
	view.hud.show_state(state)
	# 仅进入选格和方向键切格按固定面板对焦。鼠标悬停只移卡片，原地按下仍命中原格。
	if view._pick != null and view._reframe_pick:
		view._reframe_pick = false
		BattleFraming.apply(view)
		if view.hud.hook_badge.visible:
			var point: Vector2 = view._targets.hook_point(view)
			view.hud.hook_badge.position += point - state.pick_hook
			state.pick_hook = point
	if view.hud.target_card.visible:
		var ships: Array[Rect2] = []
		for uid: int in [view._selected_uid, view._enemy_uid]:
			if view.unit_layer.has_unit(uid):
				ships.append(Hd2dBattleRetreat.ship_box(view, uid))
		view.hud.place_target(ships)
	if view.wind_vane != null:  # RC-262（主导 11-10）：战利品分配期间收起风向标，原型里没有。
		view.wind_vane.visible = not state.spoils
