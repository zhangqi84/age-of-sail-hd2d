# RC-259（DEC-ORIGINAL-TEXT-FIX，2026-11-09 用户定）：原版对主角的通用称呼写死“先生”，
# 女主角（人物表 hero_gender = female，如卡特琳娜）改用称“小姐”的变体，与她 SNR2 剧情里的称呼一致。
# 男主角仍用原句。按人物表字段判断，不写死人物 ID（R9：内容包可新增女主角）。
class_name HeroAddress
extends RefCounted

## 原版句子 → 女主角变体（content/text/ui 的 ui:hero_address.female.*）。
const FEMALE: Dictionary[StringName, StringName] = {
	&"dos-zh:MESSAGE.DAT:byte:0000094F": &"ui:hero_address.female.0000094f",
	&"dos-zh:MESSAGE.DAT:byte:00000807": &"ui:hero_address.female.00000807",
	&"dos-zh:MESSAGE.DAT:byte:00003391": &"ui:hero_address.female.00003391",
	&"dos-zh:MESSAGE.DAT:byte:000033BF": &"ui:hero_address.female.000033bf",
	&"dos-zh:MESSAGE.DAT:byte:000035D7": &"ui:hero_address.female.000035d7",
	&"dos-zh:MESSAGE.DAT:byte:0000634C": &"ui:hero_address.female.0000634c",
}
## WorldDialog 按原版消息号取句（ui:world.message 的 variants）：消息号 → 原版句子。
const WORLD_MESSAGES: Dictionary[int, StringName] = {
	478: &"dos-zh:MESSAGE.DAT:byte:00003391",
	480: &"dos-zh:MESSAGE.DAT:byte:000033BF",
	494: &"dos-zh:MESSAGE.DAT:byte:000035D7",
}


static func female(state: GameState, data: GameData) -> bool:
	return state != null and data != null and data.hero_is_female(state.player.hero_id)


## 主角是女性且 id 是称“先生”的原版句子时换成变体，否则原样返回。
static func text_id(state: GameState, data: GameData, id: StringName) -> StringName:
	if FEMALE.has(id) and female(state, data):
		return FEMALE[id]
	return id


## WorldDialog 用：消息号有女主角变体时直接取变体句，否则返回 null（照旧走 ui:world.message）。
static func world_message(state: GameState, data: GameData, message: int, args: Array) -> TextRef:
	if not WORLD_MESSAGES.has(message) or not female(state, data):
		return null
	return TextRef.of(FEMALE[WORLD_MESSAGES[message]], args)
