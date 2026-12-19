# 世界消息与确认已按中文 MESSAGE.DAT 记录号逐条绑定（界面包 ui:world.* 的 variants）。
# 这里只保留确认框的安全门：未登记的确认号不能当作可继续的泛确认，改为禁用“是”。
class_name SeaPresentationRefs
extends RefCounted
# 与 ui:world.confirm 的 variants 一致；439 为“从村落”+440 接续的同一确认框。
const CHINESE_CONFIRMS: Array[int] = [211, 219, 417, 424, 433, 436, 439, 440, 481, 497, 785]


static func resolve(ref: TextRef) -> TextRef:
	# UX-047：沿用原版开战拒绝号与交互次数，只在显示时说明时段和范围。
	if ref.id == SeaAttackFlow.MESSAGES[781]:
		return TextRef.ui("sea.attack.night")
	if ref.id == SeaAttackFlow.MESSAGES[778]:
		return TextRef.ui("sea.attack.none", [SeaAttackRules.RADIUS])
	if ref.id != &"ui:world.confirm":
		return ref
	var message: int = -1
	if not ref.args.is_empty() and ref.args[0] is int:
		message = ref.args[0]
	if message in CHINESE_CONFIRMS:
		return ref
	Diagnostics.error(
		&"view.confirmation_unbound", {"id": ref.id, "args": ref.args.duplicate(true)}
	)
	return TextRef.ui("world.confirm_unbound_blocked")
