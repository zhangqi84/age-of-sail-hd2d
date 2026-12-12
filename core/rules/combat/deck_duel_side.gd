# 甲板读招单挑的一方：属性、主角与名器配置、手牌与局内状态（气势、先手、技能次数）。
# card() 给出本方实际用的牌：基础牌叠上特技与名器的改牌（docs/design/duel-deck.md §5、§6）。
class_name DeckDuelSide
extends RefCounted

## 不占手牌的行动与专属牌、绝招的键。
const FORWARD: StringName = &"forward"
const BACK: StringName = &"back"
const ULTIMATE: StringName = &"ultimate"
const EXCLUSIVE: StringName = &"exclusive"

var catalog: DeckDuelCatalog
var swordplay: int = 0
var battle_level: int = 0
var weapon: int = 0
var armor: int = 0
## 主角（或 BOSS 借用的主角）人物键；空为普通人物。
var hero_key: StringName = &""
var gear_keys: Array[StringName] = []
var persona: StringName = &"balanced"
var hand: Array[StringName] = []
var used: Array[StringName] = []
## 发牌后额外拿到的牌（专属牌、名器、等级），对手看得见。
var extras: Array[StringName] = []
var momentum: int = 0
var advantage: bool = false
var skill_uses: int = 0
var secret_used: bool = false
## 沙暴：本次交锋不能出架。
var no_parry: bool = false
## 主角条目按这个等级解锁；-1 时用战斗等级（BOSS 借主角招式时另给）。
var unlock_level: int = -1
var _cards: Dictionary = {}


static func make(
	table: DeckDuelCatalog, sword: int, level: int, weapon_value: int, armor_value: int
) -> DeckDuelSide:
	var side: DeckDuelSide = DeckDuelSide.new()
	side.catalog = table
	side.swordplay = sword
	side.battle_level = level
	side.weapon = weapon_value
	side.armor = armor_value
	return side


## 装上名器：武器、护具各一件，同槽替换；数值取原版与当前较大者。
func equip(item_key: StringName) -> bool:
	var row: Dictionary = catalog.gear_row(item_key)
	if row.is_empty():
		return false
	var slot: String = str(row.get("slot", "weapon"))
	for key: StringName in gear_keys.duplicate():
		if str(catalog.gear_row(key).get("slot", "")) == slot:
			gear_keys.erase(key)
	gear_keys.append(item_key)
	_cards.clear()
	var value: int = DeckDuelCatalog.number(row, "value", 0)
	if slot == "armor":
		armor = maxi(armor, value)
	else:
		weapon = maxi(weapon, value)
	return true


func set_hero(person_key: StringName) -> void:
	hero_key = person_key
	_cards.clear()
	var skill: Dictionary = unlocked(&"skill")
	skill_uses = DeckDuelCatalog.number(skill, "uses", 0)


## 已解锁的主角条目（skill 特技、exclusive 专属牌、secret 奥义）；未解锁或不是主角为空。
func unlocked(part: StringName) -> Dictionary:
	if hero_key == &"":
		return {}
	var row: Variant = catalog.hero(hero_key).get(String(part))
	if not row is Dictionary:
		return {}
	var entry: Dictionary = row
	var level: int = battle_level if unlock_level < 0 else unlock_level
	return entry if level >= DeckDuelCatalog.number(entry, "level", 0) else {}


## 本方实际用的牌。键为基础牌、EXCLUSIVE 或 ULTIMATE（30 级起换成奥义）。配置开局后不变，按键缓存。
func card(key: StringName) -> Dictionary:
	if not _cards.has(key):
		_cards[key] = _build(key)
	var cached: Dictionary = _cards[key]
	return cached


## 奥义用掉后绝招换回通用版，清掉牌缓存。
func forget_cards() -> void:
	_cards.clear()


func _build(key: StringName) -> Dictionary:
	var result: Dictionary = {}
	if key == EXCLUSIVE:
		result = unlocked(&"exclusive").duplicate()
	elif key == ULTIMATE and _secret_ready():
		result = unlocked(&"secret").duplicate()
	else:
		result = catalog.card(key).duplicate()
	if result.is_empty():
		return result
	result["key"] = String(key)
	var sources: Array[Dictionary] = [unlocked(&"skill")]
	for item: StringName in gear_keys:
		sources.append(catalog.gear_row(item))
	# 特技与名器都可改牌：card_speed、card_reach、card_push 按牌键覆盖速度、射程、推动。
	for row: Dictionary in sources:
		var source: String = str(row.get("name", ""))
		_override(result, key, row.get("card_speed"), "speed", source)
		_override(result, key, row.get("card_reach"), "reach", source)
		_override(result, key, row.get("card_push"), "push", source)
	for item: StringName in gear_keys:
		var row: Dictionary = catalog.gear_row(item)
		if DeckDuelCatalog.number(row, "stab_break") > 0 and flag(result, "stab"):
			result["break"] = 1
			_mark(result, str(row.get("name", "")))
	return result


## 名器效果的整数值（多件取最大）；百分比类没有时为 fallback。
func gear_value(key: String, fallback: int = 0) -> int:
	var best: int = fallback
	var found: bool = false
	for item: StringName in gear_keys:
		var row: Dictionary = catalog.gear_row(item)
		if row.has(key):
			var value: int = DeckDuelCatalog.number(row, key, fallback)
			best = value if not found else maxi(best, value)
			found = true
	return best


## 生效的名器名（给紫色标签用）；没有则为空。
func gear_source(key: String) -> String:
	for item: StringName in gear_keys:
		var row: Dictionary = catalog.gear_row(item)
		if row.has(key):
			return str(row.get("name", String(item)))
	return ""


func skill_value(key: String) -> int:
	return DeckDuelCatalog.number(unlocked(&"skill"), key, 0)


func skill_name() -> String:
	return str(unlocked(&"skill").get("name", ""))


func ultimate_need() -> int:
	return gear_value("ultimate_need", catalog.param("ultimate_need", 3))


## 奥义每局限 1 次；secret_falls_back 为 1 时用过奥义后退回通用绝招，否则不能再放。
func can_ultimate() -> bool:
	if momentum < ultimate_need():
		return false
	if not secret_used or unlocked(&"secret").is_empty():
		return true
	return catalog.param("secret_falls_back", 1) == 1


func _secret_ready() -> bool:
	return not unlocked(&"secret").is_empty() and not secret_used


## 自己一侧余额（越大越接近赢）：玩家为 balance，对手为 200 − balance。
func own_balance(balance: int, is_player: bool) -> int:
	return balance if is_player else catalog.param("max_balance", 200) - balance


## 评级：原版单挑伤害式的攻击底数加防御项（与 B 方案相同）。
func rating() -> int:
	return swordplay / 2 + swordplay * battle_level / 50 + weapon + armor + mini(battle_level, 20)


static func flag(card_row: Dictionary, key: String) -> bool:
	return DeckDuelCatalog.number(card_row, key, 0) != 0


static func _override(
	result: Dictionary, key: StringName, table: Variant, field: String, source: String
) -> void:
	if not table is Dictionary:
		return
	var row: Dictionary = table
	if row.has(String(key)):
		result[field] = DeckDuelCatalog.number(row, String(key), 0)
		result["boosted"] = 1
		_mark(result, source)


## 记下改这张牌的特技或名器名（界面详情卡写“圣骑士剑：速度 慢→中”用）。
static func _mark(result: Dictionary, source: String) -> void:
	var by: Array = result.get("boosted_by", [])
	if not source.is_empty() and not source in by:
		by.append(source)
	result["boosted_by"] = by


## 特殊 BOSS：性格、名器，以及借用某位主角的特技、专属牌与奥义（按 BOSS 条目给的等级解锁）。
func apply_boss(boss_key: StringName) -> bool:
	var row: Dictionary = catalog.boss(boss_key)
	if row.is_empty():
		return false
	persona = StringName(str(row.get("persona", "balanced")))
	var items: Variant = row.get("gear")
	if items is Array:
		var keys: Array = items
		for item: Variant in keys:
			equip(StringName(str(item)))
	if row.has("hero_like"):
		unlock_level = DeckDuelCatalog.number(row, "level", battle_level)
		set_hero(StringName(str(row["hero_like"])))
	return true
