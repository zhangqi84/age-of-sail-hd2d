# 中文16120..1616D：选中顺序提示援军姓名并等待；在14A4D全部初始化随机之前。
class_name BattleSupportFlow
extends RefCounted


static func announce(ctx: FlowContext, notices: Array[Vector2i]) -> FlowResult:
	var session: BattleSession = BattleSession.new(ctx, BattleState.new())
	for notice: Vector2i in notices:
		var fleet: Fleet = session.state.fleet(notice.y)
		var captain: Person = session.state.person(fleet.admiral_id) if fleet != null else null
		if captain == null:
			session.warn_once(&"combat.support_captain_missing")
			return FlowResult.make(FlowResult.Kind.CANCELLED)
		# 中文199AB等键闭包不触主随机：三处间接边54CB/91E0是绘图与功能键跳表，883E是INT桩。
		if not await session.message(
			CombatText.message(
				779 if notice.x == 1 else 780,
				[
					TextRef.of(StringName(captain.first_name_text_id)),
					TextRef.of(StringName(captain.last_name_text_id))
				]
			)
		):
			return session.result
	return FlowResult.make()
