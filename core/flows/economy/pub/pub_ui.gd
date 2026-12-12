# MOD06 pub：原号经UI装配，设施耗时由父层一次承担。
class_name PubUi
extends RefCounted


static func message(ctx: FlowContext, code: int, args: Array = []) -> void:
	await ctx.ui.show_text(TextRef.ui("pub.message", [code] + args))


static func confirm(
	ctx: FlowContext, code: int, args: Array = [], card: ConfirmCardSpec = null
) -> bool:
	var result: Choice = await ctx.ui.confirm(TextRef.ui("pub.confirm", [code] + args), card)
	return not result.cancelled and result.value == 1
