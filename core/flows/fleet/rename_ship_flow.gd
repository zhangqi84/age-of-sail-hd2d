class_name RenameShipFlow
extends RefCounted

## 中文35935返回3：空提交。
const EMPTY_SUBMIT: int = 3


## 船现在的名字，命名框预填用（DEC-SHIP-NAME-DEFAULT）：自定义名优先，否则原版船名，都没有时船型名；
## 都取不到返回 null（不预填，照原版空提交重问）。俘获船（RC-305）沿用敌船原名。
static func current_name(ship: Ship, data: GameData = null) -> TextRef:
	if ship == null:
		return null
	if not ship.custom_name.is_empty():
		return TextRef.ui("name.value", [ship.custom_name])
	if not ship.name_text_id.is_empty():
		return TextRef.of(StringName(ship.name_text_id))
	var definition: ShipTypeDef = data.ship_type(ship.type_id) if data != null else null
	if definition != null and not definition.template_name_text_id.is_empty():
		return TextRef.of(StringName(definition.template_name_text_id))
	return null


## initial：输入框预填；按 DEC-SHIP-NAME-DEFAULT，买船传船型名、改造改名传当前船名。
func run(
	ctx: FlowContext, fleet: FleetService, ship_uid: int, initial: TextRef = null
) -> FlowResult:
	if ctx.state.ship(ship_uid) == null:
		return FlowResult.make(FlowResult.Kind.CANCELLED)
	while true:
		var choice: Choice = await ctx.ui.input_name(
			TextRef.ui("fleet.ship_name"), ShipRules.NAME_CELLS, initial
		)
		if choice.cancelled:
			return FlowResult.make(FlowResult.Kind.CANCELLED)
		# 界面约定：没改预填值即空提交（value 3），表示沿用预填名。custom_name 不写，
		# 显示回退 name_text_id（新船即船型名，改造即当前名）。无预填的命名点照原版重问。
		if initial != null and choice.value == EMPTY_SUBMIT and choice.text.is_empty():
			return FlowResult.make()
		if fleet.rename_ship(ship_uid, choice.text):
			return FlowResult.make()
		Diagnostics.warn(&"fleet.invalid_ship_name", {"ship_uid": ship_uid})
	return FlowResult.make()
