# #145 中文 MAIN.EXE SHA5854c3fc…，MZ映像5200h；地址均为原文件偏移。
class_name ItemUseRules
extends RefCounted

## 港内测量的拒绝（MESSAGE 756“经纬度的测定请在船上进行。”，原版 2EAA5）。
const MEASURE_IN_PORT: StringName = &"dos-zh:MESSAGE.DAT:byte:000055C4"
## 辅助类（2E910）有专门结果的效果；其余走拒绝文本。
const AID_EFFECTS: Array[StringName] = [&"watch", &"far_see", &"cat"]
const CATEGORY_TEXT_OFFSETS: Array[int] = [
	0x3d6bf,
	0x3d6c2,
	0x3d6c7,
	0x3d6cc,
	-1,
	-1,
	0x3d6df,
	0x3d6e4,
	0x3d6ed,
	0x3d6f6,
	0x3d6fd,
	0x3d704,
	0x3d709,
	0x3d70e
]
## 类别 4、5 名称在 0x3D6D1“盾牌”、0x3D6D6“防御武器”，文本目录未收，按原字节转录为界面键。
const CATEGORY_TEXT_KEYS: Dictionary[int, String] = {
	4: "item.category_shield",
	5: "item.category_defense_weapon",
}
const GRADE_TEXT_OFFSETS: Array[int] = [0x52b, 0x52e, 0x531, 0x534, 0x537]


## 2EBF5..2EC47：+13h低4位分派；7测量2EAA5、12地图22F76见 ItemUseFlow（#320）。
static func action(category: int) -> StringName:
	match category:
		7:
			return &"measure"
		8:
			return &"aid"
		9:
			return &"emergency"
		12:
			return &"map"
	return &"refuse"


## 2E910六项表及2EA08三ID分派；扩展物品不冒用原版数值ID。
static func effect(key: StringName) -> StringName:
	match key:
		&"original:item:23":
			return &"watch"
		&"original:item:24", &"original:item:26", &"original:item:27", &"original:item:28":
			return &"far_see"
		&"original:item:25":
			return &"cat"
		&"original:item:41":
			return &"rat_poison"
		&"original:item:42":
			return &"balm"
		&"original:item:43":
			return &"lime_juice"
	return &"refuse"


## 中文2E898..2E8D5：每小时3tick，余数×20分；不沿用英文显示错误。
static func watch_time(tick: int) -> Vector2i:
	return Vector2i(IntOps.div_trunc(tick, 3), IntOps.mod_trunc(tick, 3) * 20)


## 2E5FC..2E65F：武器>=35、护甲>40为*，其余有符号截断取等级索引。
static func grade(category: int, rating: int) -> int:
	if category >= 0 and category <= 3:
		return 4 if rating >= 35 else IntOps.div_trunc(rating - 5, 6)
	if category == 6:
		return 4 if rating > 40 else IntOps.div_trunc(rating - 10, 10)
	return -1


## 2E781..2E7F5：0..3、4..5、6三组，其他类别无佩戴组。
static func equipment_group(category: int) -> int:
	if category >= 0 and category <= 3:
		return 0
	if category == 4 or category == 5:
		return 1
	return 2 if category == 6 else -1


## 2E764..2E827：每组留最后遇到的原装备，再以所选物覆盖该组；只生成写入计划。
static func equipment_after_equip(state: GameState, data: GameData, selected: int) -> Array[int]:
	var groups: Array[int] = [-1, -1, -1]
	var cleared: Dictionary[int, bool] = {}
	for id: int in state.party.item_ids:
		var item: ItemState = item_state(state, id)
		if item == null or not item.equipped or cleared.has(id):
			continue
		# 原2E781立即清共享Item记录；同ID后续槽再读时已无bit10。
		cleared[id] = true
		var definition: ItemDef = data.item(id)
		var group: int = equipment_group(definition.category) if definition != null else -1
		if group >= 0:
			groups[group] = id
	var target: ItemDef = data.item(selected)
	if target != null:
		var group: int = equipment_group(target.category)
		if group >= 0:
			groups[group] = selected
	return groups


static func item_state(state: GameState, item_id: int) -> ItemState:
	for item: ItemState in state.items:
		if item.id == item_id:
			return item
	return null


## A2 城市 14（DEC-MODERNIZE）：动作菜单预先置灰与选中后的拒绝同源，都只读这两处。
## “装备”被拒时的文本（原版 2E743 前的 4846E）；能装备返回 null。
static func equip_refusal(category: int) -> TextRef:
	return null if equipment_group(category) >= 0 else main_text(0x4846e)


## “使用”必被拒时的文本：不可用类别照 2E82F 七项拒绝；辅助类认不出效果的同样只出这条拒绝
## （ItemUseFlow._aid_text 的兜底）；测量类在港内照 756；其余返回 null。急救类认不出效果时原版
## 出拒绝文本后照样扣除（ACC-M06-TRADE-C13），不算被拒，不预判；地图类取决于当时状态，也不预判。
static func use_refusal(category: int, key: StringName, in_port: bool) -> TextRef:
	match action(category):
		&"refuse":
			return refusal(category)
		&"aid":
			return null if effect(key) in AID_EFFECTS else refusal(category)
		&"measure":
			return TextRef.of(MEASURE_IN_PORT) if in_port else null
	return null


## 2E82F..2E890：七项拒绝前缀与公共尾；目录缺B14F“盾”/B155“这东西”，按原字节转录为界面键。
static func refusal(category: int) -> TextRef:
	var prefix: TextRef = TextRef.ui("item.prefix_object")
	if category >= 0 and category <= 3:
		prefix = main_text(0x4849a)
	elif category == 4:
		prefix = TextRef.ui("item.prefix_shield")
	elif category == 5:
		prefix = concat(main_text(0x48495), main_text(0x4849a))
	elif category == 6:
		prefix = main_text(0x484a2)
	return TextRef.ui("item.refusal", [prefix, main_text(0x484ac)])


static func category_text(category: int) -> TextRef:
	if CATEGORY_TEXT_KEYS.has(category):
		var key: String = CATEGORY_TEXT_KEYS[category]
		return TextRef.ui(key)
	if category >= 0 and category < CATEGORY_TEXT_OFFSETS.size():
		var offset: int = CATEGORY_TEXT_OFFSETS[category]
		if offset >= 0:
			return main_text(offset)
	return TextRef.ui("item.category_unverified", [category])


static func grade_text(index: int) -> TextRef:
	if index < 0 or index >= GRADE_TEXT_OFFSETS.size():
		return TextRef.ui("item.grade_unverified")
	return TextRef.of(StringName("dos-zh:MENU.DAT:byte:%08X" % GRADE_TEXT_OFFSETS[index]))


static func main_text(offset: int, args: Array = []) -> TextRef:
	return TextRef.of(StringName("dos-zh:MAIN.EXE:byte:%08X" % offset), args)


static func concat(first: TextRef, second: TextRef) -> TextRef:
	return TextRef.ui("item.concat", [first, second])


## #320 中文2EB3F..2EBAA：测量读数。精度r=物品+12h；error为0或R100+1。
## 经度先(X+1981)按IDIV取余、越过1080折半；纬度取|640-Y|；两者先按精度量化再加误差。
static func measure_reading(position: Vector2i, rating: int, error: int) -> Dictionary:
	var longitude: int = IntOps.mod_trunc(position.x + 1981, 2160)
	var lon_message: int = 128
	if longitude > 1080:
		longitude = 2160 - longitude
		lon_message = 129
	var latitude: int = 640 - position.y
	var lat_message: int = 126 if latitude >= 0 else 127
	return {
		"longitude": error + IntOps.div_trunc(longitude, rating * 6) * rating,
		"latitude": error + IntOps.div_trunc(absi(latitude) * 8, rating * 57) * rating,
		"longitude_message": lon_message,
		"latitude_message": lat_message
	}


## #320 中文230A5..230DC：宝图2×2世界图块左上（每块24格，90列回绕）。
static func map_fragment_origin(position: Vector2i) -> Vector2i:
	var column: int = IntOps.div_trunc(position.x, 24)
	if IntOps.mod_trunc(position.x, 24) < 12:
		column += 89
	var row: int = IntOps.div_trunc(position.y, 24)
	if IntOps.mod_trunc(position.y, 24) < 12 and row != 0:
		row -= 1
	return Vector2i(posmod(column, 90), row)
