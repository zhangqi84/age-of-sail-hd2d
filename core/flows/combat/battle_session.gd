# #73：所有await后验证原状态/服务所有权，不能向刚读入的状态提交旧回合。
class_name BattleSession
extends RefCounted

var ctx: FlowContext
var battle: BattleState
var state: GameState
var services: Services
var clock: Calendar
var strengths: Vector2i = Vector2i.ZERO
var result: FlowResult = FlowResult.make()
## 通知卡片（11-03）：本场击沉的敌船数与俘获数，combat.ended 带出；不进存档、不影响规则。
var enemy_sunk: int = 0
var captured: int = 0
## 本场俘船的人手与调任说明，结算时显示，不进存档。
var capture_notes: Array[TextRef] = []
var _warned: Dictionary[StringName, bool] = {}


func _init(context: FlowContext, snapshot: BattleState) -> void:
	ctx = context
	battle = snapshot
	state = context.state
	services = context.services
	clock = state.calendar


func owns() -> bool:
	if ctx.state != state or ctx.services != services or state.calendar != clock:
		result = FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
		return false
	return result.kind == FlowResult.Kind.OK


func warn_once(code: StringName) -> void:
	if not _warned.has(code):
		_warned[code] = true
		Diagnostics.warn(code)


func persist(unit: BattleUnit, activity: int = -1) -> bool:
	if not owns():
		return false
	if services.fleet == null:
		warn_once(&"combat.fleet_unwired")
		result = FlowResult.make(FlowResult.Kind.CANCELLED)
		return false
	var values: Dictionary = {
		"crew": unit.crew,
		"durability": unit.durability,
		"max_durability": unit.max_durability,
		"sails": unit.sails,
		"rudder": unit.rudder
	}
	if activity >= 0:
		values["activity"] = activity
	if not services.fleet.commit_battle_ship(
		battle.sides[unit.side].fleet_uid, unit.fleet_ship_uid, unit.ship_uid, values
	):
		result = FlowResult.make(FlowResult.Kind.CANCELLED)
		return false
	return true


## card：HD 皮肤改用的卡片（如海战单挑卡），只影响表现。
func message(ref: TextRef, card: ConfirmCardSpec = null) -> bool:
	await ctx.ui.show_text(ref, card)
	return owns()


func choose(
	id: StringName,
	options: Array[MenuOption],
	title: TextRef = null,
	context: Dictionary = {},
	initial_focus: int = -1
) -> Choice:
	var spec: MenuSpec = MenuSpec.new()
	spec.id = id
	spec.options = options
	spec.title = title
	spec.context = context
	spec.initial_focus = initial_focus
	var value: Choice = await ctx.ui.choose(spec)
	if not owns():
		value.cancelled = true
	return value


func confirm(id: int, args: Array = []) -> bool:
	return await confirm_ref(CombatText.message(id, args))


## RC-262：问句直接给文案（现代改写的问句不经原版消息号）。
func confirm_ref(question: TextRef, card: ConfirmCardSpec = null) -> bool:
	var value: Choice = await ctx.ui.confirm(question, card)
	return owns() and not value.cancelled and value.value != 0


func experience(unit: BattleUnit, amount: int) -> bool:
	if not owns():
		return false
	if not battle.sides[unit.side].is_player:
		return true
	if services.fleet == null:
		warn_once(&"combat.fleet_unwired")
		return true
	var messages: Array[TextRef] = services.fleet.add_experience(unit.captain_id, &"battle", amount)
	for ref: TextRef in messages:
		if not await message(ref):
			return false
	return true


## 被击沉的是对手一方时计数（combat.ended 的 sunk）。
func count_sunk(target: BattleUnit) -> void:
	if battle == null or battle.sides.size() < 2:
		return
	var side: BattleSide = DiplomacyFlow.opponent(self)
	if side.units.has(target):
		enemy_sunk += 1
