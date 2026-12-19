# A2 海战子层帧 09（定稿 local/ui-spec/a2-battle/final/09_道具.png，用户 11-11 选 B）：海战道具的画面调度。
# 原版海战“道具”与陆上同一流程（ItemUseFlow）：先列持有物（每槽一行），选中后“装备／使用”二选一，再按类别
# 结算，不消耗行动。HD 皮肤下持有物列表改成指令面板原位的“道具”面板（HdBattleItems）。主导 11-16 定的
# DEC-MODERNIZE 交互改动：
# - 同种道具合并一行“×N”（同港内随身物），选中答该种的第一个槽，结算口径不变（扣首个同 ID）；
# - 海战里选了也没有任何效果的（动作 refuse 且不能装备）灰显、不可点；
# - 第二步“装备／使用”只有一个动作有效时由界面自动作答、直接进结果；两个都有效才出二选一（通用界面）。
# 作答值、作答顺序与原流程相同，不取随机。
class_name Hd2dBattleItems
extends RefCounted

## 最近一次选中道具的类别（-1 表示没有待自动作答的二选一）。
var _category: int = -1


## 道具菜单由面板作答：item.pick 出面板；item.action 只有一个有效动作时自动作答。其余返回 null。
func choose(view: Hd2dBattleView, menu: MenuSpec) -> Choice:
	if view.hud == null or not menu is ItemMenuSpec:
		return null
	var spec: ItemMenuSpec = menu
	if spec.id == &"item.action":
		var category: int = _category
		_category = -1
		return auto_action(category)
	if spec.id != &"item.pick":
		return null
	var groups: Array[Array] = group_slots(spec)
	var entries: Array[Dictionary] = []
	var any_disabled: bool = false
	for group: Array in groups:
		var first: int = group[0]
		var meta: Dictionary = spec.row_metadata[first] if first < spec.row_metadata.size() else {}
		var enabled: bool = usable(number(meta, "category"))
		any_disabled = any_disabled or not enabled
		(
			entries
			. append(
				{
					"name": view.overlay.label(spec.options[first].label),
					"count": group.size(),
					"icon": picture(view.hud.art, meta),
					"enabled": enabled,
				}
			)
		)
	var panel: HdBattleItems = view.hud.items
	panel.show_items(
		view.overlay.label(TextRef.ui("battle.hud.action.item")),
		entries,
		view.overlay.label(TextRef.ui("battle.items.unusable")) if any_disabled else "",
		view.overlay.label(TextRef.ui("common.back"))
	)
	BattleFraming.apply(view)
	view._push_hud()
	var row: int = await panel.picked
	panel.close()
	BattleFraming.apply(view)
	view._push_hud()
	if row < 0 or row >= groups.size():
		return Choice.cancel()
	var slot: int = groups[row][0]
	var picked: Dictionary = spec.row_metadata[slot] if slot < spec.row_metadata.size() else {}
	_category = number(picked, "category")
	return Choice.answer(spec.options[slot].value)


## 海战里选了有没有效果：能装备，或使用不是拒绝。
static func usable(category: int) -> bool:
	return ItemUseRules.equipment_group(category) >= 0 or ItemUseRules.action(category) != &"refuse"


## “装备／使用”只有一个有效时的作答（装备 0、使用 1）；两个都有效或不明时返回 null（出通用二选一）。
static func auto_action(category: int) -> Choice:
	if category < 0:
		return null
	var equip: bool = ItemUseRules.equipment_group(category) >= 0
	var use: bool = ItemUseRules.action(category) != &"refuse"
	if equip == use:
		return null
	return Choice.answer(0 if equip else 1)


## 同种合并：按 item_id 分组（无 item_id 的行各自一组），组内为选项下标，保持首次出现的顺序。
static func group_slots(spec: ItemMenuSpec) -> Array[Array]:
	var groups: Array[Array] = []
	var seen: Dictionary = {}
	for index: int in spec.options.size():
		var meta: Dictionary = spec.row_metadata[index] if index < spec.row_metadata.size() else {}
		var key: String = (
			"id:%s" % str(meta["item_id"]) if meta.has("item_id") else "row:%d" % index
		)
		if seen.has(key):
			var at: int = seen[key]
			groups[at].append(index)
		else:
			seen[key] = groups.size()
			groups.append([index])
	return groups


## 实物小图：先查道具专属图，再查 image_selector 共用图（同港内随身物）；都没有时为空。
static func picture(art: ArtResolver, meta: Dictionary) -> Texture2D:
	var keys: Array[String] = []
	if meta.has("item_id"):
		keys.append("item.id_%d" % number(meta, "item_id"))
	if meta.has("image_selector"):
		keys.append("item.sel_%d" % number(meta, "image_selector"))
	for key: String in keys:
		var resource: StringName = StringName("ui:hd2d." + key + ":small")
		if FacilityView.indexed(art, resource):
			return art.resolve(resource, &"shared") as Texture2D
	return null


## 行元数据里的整数字段；缺失或类型不对时 -1。
static func number(meta: Dictionary, key: String) -> int:
	var value: Variant = meta.get(key)
	if value is int:
		var result: int = value
		return result
	return -1
