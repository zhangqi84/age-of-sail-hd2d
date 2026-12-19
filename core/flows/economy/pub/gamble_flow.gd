# 返回映射：原外菜单FF→CANCELLED；下注不可取消，Blackjack FF为HIT，Dice FF结束保留选择，不退注。
# MOD06 pub.gamble：外菜单取消结束；叶引擎下注后不能退款退出。
class_name PubGambleFlow
extends RefCounted


static func run(ctx: FlowContext, _port_id: int) -> FlowResult:
	if ctx.services.economy.get_money() == 0:
		# 契约 29（portrait-callsites.md 2C6B9）：右下画随机脸（抽一次主随机），印 3F2h“没钱怎么赌。”，2C6CD 关窗。
		ctx.ui.show_portrait(
			DialogPortrait.Kind.RANDOM,
			DialogPortrait.random_face(ctx.rng.main, &"pub.gamble.portrait")
		)
		await PubUi.message(ctx, 1010)
		DialogPortrait.close(ctx)
		return FlowResult.make(FlowResult.Kind.CANCELLED)
	var options: Array[MenuOption] = [
		MenuOption.make(0, TextRef.ui("pub.blackjack")), MenuOption.make(1, TextRef.ui("pub.dice"))
	]
	var cursor: MenuSpec.Cursor = MenuSpec.Cursor.new()
	while true:
		var choice: Choice = await cursor.choose(ctx, MenuSpec.make(&"pub.gamble", options))
		if choice.cancelled:
			return FlowResult.make(FlowResult.Kind.CANCELLED)
		if choice.value == 0:
			await BlackjackFlow.run(ctx)
		elif choice.value == 1:
			await DiceFlow.run(ctx)
	return FlowResult.make()


static func bet(ctx: FlowContext, maximum: int) -> int:
	while true:
		var choice: Choice = await ctx.ui.input_number(TextRef.ui("pub.bet"), 10, maximum)
		# 42CF00不提供取消下注；边界适配层重问非法返回，不解释成退款。
		if not choice.cancelled and choice.value >= 10 and choice.value <= maximum:
			return choice.value
	return 10


## A3 酒-14：赌桌上的是／否改用羊皮纸问句卡（作答仍只有是 1／否 0；默认焦点照旧落在“否”）。
static func ask(ctx: FlowContext, question: TextRef) -> Choice:
	var card: ConfirmCardSpec = ConfirmCardSpec.question(question)
	card.default_no = true
	return await ctx.ui.confirm(question, card)


## 离桌时净输赢超过 500（且身上还有钱）出短讯（A3 酒-14，现代化：原为对白一句“本次现金变动”）。
static func exit_message(ctx: FlowContext, before: int) -> void:
	var money: int = IntOps.s32(ctx.services.economy.get_money())
	if money != 0 and absi(money - before) > 500:
		ctx.events.emit(&"economy.gamble_settled", {"net": money - before})
