# 需求：REQ-M13-PRESENT   验收：无（RC-270 回归补强：原用例只手设面板数字，这里走真海战视图的计数来源）
# RC-270：玩家主动开战后攻方援军（BattleInitializer 放在第 2 边，与玩家同为偶数边）加入，顶栏仍写“我方 1 / 敌方 N”，
# 援军被算进敌方。修复后 BattleHudFeed.build 按阵营（CombatService.is_player_camp）计数，友军另记。
# 这里核：真海战视图（CombatViewHost 挂 Hd2dBattleView）在战场上有攻方援军两艘时，顶栏写“我方 3（友军 2）/ 敌方 1”；
# 玩家是防守方、援军在第 3 边时同样算我方；援军被打沉后不再计入。
extends GutTest

const FIELDS: Array[String] = [
	"side",
	"captain_id",
	"crew",
	"durability",
	"max_durability",
	"sails",
	"rudder",
	"cannons",
	"cannon_range",
	"ammunition",
	"combat_share",
	"firepower",
	"boarding_factor",
	"orders"
]
const ALLY_SPOTS: Array[Vector2i] = [Vector2i(24, 22), Vector2i(24, 26)]


## 玩家是攻方（第 0 边），攻方援军在第 2 边。
func test_attacker_support_counts_as_own_in_real_view() -> void:
	var battle: BattleSession = CombatFixture.session([], fail_test)
	_add_allies(battle, 2)
	var host: CombatViewHost = _host_for(battle)
	var hud: HdBattleHud = await _hud(host)
	assert_not_null(hud)
	if hud == null:
		return
	var state: BattleHudState = hud.state
	assert_eq([state.own_ships, state.friend_ships, state.enemy_ships], [3, 2, 1], "我方含友军 2 艘")
	assert_eq(hud.top_bar.right_labels[1].text, "我方 3（友军 2）/ 敌方 1")
	# 援军一艘被打沉：不再计入我方与友军。
	battle.battle.sides[2].units[0].durability = 0
	BattleHudFeed.push(host.battle as Hd2dBattleView)
	await wait_process_frames(2)
	assert_eq(hud.top_bar.right_labels[1].text, "我方 2（友军 1）/ 敌方 1")
	host.clear()


## 玩家是防守方（第 1 边），防守援军在第 3 边：同为奇数边，算我方。
func test_defender_support_counts_as_own_when_player_defends() -> void:
	var battle: BattleSession = CombatFixture.session([], fail_test)
	var sides: Array[BattleSide] = battle.battle.sides
	# 交换第 0、1 边的玩家标记与单位：玩家改在第 1 边。
	var own: Array[BattleUnit] = sides[0].units.duplicate()
	var foe: Array[BattleUnit] = sides[1].units.duplicate()
	var own_fleet: int = sides[0].fleet_uid
	var own_admiral: int = sides[0].admiral_id
	sides[0].units.assign(foe)
	sides[0].fleet_uid = sides[1].fleet_uid
	sides[0].admiral_id = sides[1].admiral_id
	sides[0].is_player = false
	sides[1].units.assign(own)
	sides[1].fleet_uid = own_fleet
	sides[1].admiral_id = own_admiral
	sides[1].is_player = true
	for index: int in 2:
		for unit: BattleUnit in sides[index].units:
			unit.side = index
	_add_allies(battle, 3)
	var combat: CombatService = battle.services.combat as CombatService
	combat._battle = battle.battle
	assert_true(combat.is_player_camp(sides[3]), "第 3 边与玩家（第 1 边）同阵营")
	assert_false(combat.is_player_camp(sides[0]), "第 0 边是敌方")
	var host: CombatViewHost = _host_for(battle)
	var hud: HdBattleHud = await _hud(host)
	assert_not_null(hud)
	if hud == null:
		return
	assert_eq(hud.top_bar.right_labels[1].text, "我方 3（友军 2）/ 敌方 1")
	host.clear()


## 照玩家旗舰复制两艘船进第 side_index 边（各配船与编队记录），作为援军舰队。
func _add_allies(battle: BattleSession, side_index: int) -> void:
	var state: GameState = battle.state
	var player_side: BattleSide = null
	for side: BattleSide in battle.battle.sides:
		if side.is_player:
			player_side = side
	var template: BattleUnit = player_side.units[0]
	var source: Fleet = state.fleet(player_side.fleet_uid)
	var fleet: Fleet = Fleet.from_dict(source.to_dict())
	fleet.uid = state.alloc_uid()
	fleet.ships.clear()
	state.fleets.append(fleet)
	var ally: BattleSide = battle.battle.sides[side_index]
	ally.index = side_index
	ally.is_player = false
	ally.fleet_uid = fleet.uid
	ally.admiral_id = player_side.admiral_id
	for spot: Vector2i in ALLY_SPOTS:
		var unit: BattleUnit = BattleUnit.new()
		for key: String in FIELDS:
			unit.set(key, template.get(key))
		unit.side = side_index
		var ship: Ship = Ship.from_dict(state.ship(template.ship_uid).to_dict())
		ship.uid = state.alloc_uid()
		state.ships.append(ship)
		var desc: FleetShip = FleetShip.from_dict(source.ships[0].to_dict())
		desc.uid = state.alloc_uid()
		desc.ship_uid = ship.uid
		fleet.ships.append(desc)
		unit.ship_uid = ship.uid
		unit.fleet_ship_uid = desc.uid
		unit.position = spot
		ally.units.append(unit)
		battle.battle.map.tiles[AiScores.index(spot)] |= 0x20 << 1


func _host_for(battle: BattleSession) -> CombatViewHost:
	(battle.services.combat as CombatService)._battle = battle.battle
	var session: GameSession = GameSession.new(
		battle.ctx.data, ScriptedInteraction.new([], fail_test), battle.ctx.events
	)
	session.ctx = battle.ctx
	var ui: GameUi = GameUi.new()
	add_child_autofree(ui)
	ui.text_service = TextService.load_from("res://content/text")
	var text: GameTextBox = GameTextBox.new()
	add_child_autofree(text)
	var host: CombatViewHost = CombatViewHost.new()
	host.views = ViewSet.new(false)
	add_child_autofree(host)
	host.configure(session, GameInteraction.new(ui, text), ui, null)
	host.speed = 1.0
	return host


## 开战、等视图放完开场事件，返回海战面板（视图没挂上为 null）。
func _hud(host: CombatViewHost) -> HdBattleHud:
	var message: GameEvent = GameEvent.new()
	message.type = &"combat.started"
	message.data = {}
	host.on_event(message)
	var view: Hd2dBattleView = host.battle as Hd2dBattleView
	if view == null:
		return null
	await view.drain_events()
	BattleHudFeed.push(view)
	await wait_process_frames(2)
	return host.battle_hud as HdBattleHud
