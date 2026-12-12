# 验收：ACC-M09-VM（#264 真实标题循环不能吞掉路线预算耗尽）
extends SceneTree


func _initialize() -> void:
	var input: RouteInteraction = RouteInteraction.new()
	input._control_count = RouteInteraction.MAX_DECISIONS
	var arguments: PackedStringArray = OS.get_cmdline_user_args()
	var mode: String = arguments[0] if not arguments.is_empty() else "title"
	var session: GameSession = GameSession.new(GameData.new(), input, EventBus.new())
	session.ctx = FlowContext.new(
		GameState.new(), session.data, input, session.events, Services.new()
	)
	match mode:
		"title":
			await TitleFlow.run(session)
		"confirm":
			await input.confirm(TextRef.ui("probe"))
		"number":
			await input.input_number(TextRef.ui("probe"), 0, 1)
		"name":
			# 第一回仍可合法取消，第二回必须因共享预算硬失败。
			input._control_count -= 1
			await input.input_name(TextRef.ui("probe"), 8)
			await input.input_name(TextRef.ui("probe"), 8)
		"text":
			await input.show_text(TextRef.ui("probe"))
		"append":
			await input.append_text(TextRef.ui("probe"))
		"continue":
			await input.wait_continue([])
		"map":
			await input.pick_on_map(MapPickSpec.new())
		"city":
			await input.city_input()
		"sea":
			await input.sea_input()
		"battle":
			await input.battle_input(BattleInputSpec.new())
		"duel":
			await input.duel_input(DuelInputSpec.new())
	print("ROUTE_EXHAUSTION_RETURNED")
	quit(2)
