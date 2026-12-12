# K10 建筑7教学（#319）：制图学者菜单25第1项32B3A、居民类别2测量32FB6、类别3炮术330F5。
# 出处：docs/research/scholar-teaching.md。无随机；确认取消视为“否”；
# 每次await后验证所有权，学费与技能在原版提交点之后才写。
class_name SkillTeachingFlow
extends RefCounted

## 中文MENU 43第0..2项（32B42载入）：制图学者门槛提示502的属性名。
const CARTOGRAPHY_LABELS: Array[StringName] = [
	&"dos-zh:MENU.DAT:byte:00000627",
	&"dos-zh:MENU.DAT:byte:0000062E",
	&"dos-zh:MENU.DAT:byte:00000633"
]
const CARTOGRAPHY_ABILITIES: Array[StringName] = [&"seamanship", &"knowledge", &"intuition"]
## 32B7B：三项都须≥75。
const CARTOGRAPHY_MINIMUMS: Array[int] = [75, 75, 75]

## 居民类别2/3：门槛表来自32FBD/330FC局部字节与DS:B4DC/B4E0属性下标；
## 消息依次为询问、已会、不足、钱不够、确认、告别。
const RESIDENTS: Dictionary = {
	2:
	{
		"skill": "survey",
		"abilities": [1, 2, 3],
		"minimums": [70, 80, 70],
		"messages": [750, 751, 752, 504, 505, 753],
	},
	3:
	{
		"skill": "gunnery",
		"abilities": [0, 2, 4],
		"minimums": [75, 65, 80],
		"messages": [743, 744, 745, 747, 748, 749],
	},
}
const PRICE_MESSAGE: int = 503
const MESSAGES: Dictionary = {
	501: "dos-zh:MESSAGE.DAT:byte:000036FB",
	502: "dos-zh:MESSAGE.DAT:byte:0000370A",
	503: "dos-zh:MESSAGE.DAT:byte:0000373B",
	504: "dos-zh:MESSAGE.DAT:byte:00003756",
	505: "dos-zh:MESSAGE.DAT:byte:00003767",
	743: "dos-zh:MESSAGE.DAT:byte:00005472",
	744: "dos-zh:MESSAGE.DAT:byte:0000548A",
	745: "dos-zh:MESSAGE.DAT:byte:00005497",
	747: "dos-zh:MESSAGE.DAT:byte:000054E5",
	748: "dos-zh:MESSAGE.DAT:byte:000054FA",
	749: "dos-zh:MESSAGE.DAT:byte:00005501",
	750: "dos-zh:MESSAGE.DAT:byte:0000550E",
	751: "dos-zh:MESSAGE.DAT:byte:00005534",
	752: "dos-zh:MESSAGE.DAT:byte:00005547",
	753: "dos-zh:MESSAGE.DAT:byte:0000556B",
}


static func is_resident_category(category: int) -> bool:
	return RESIDENTS.has(category)


## 中文32B3A..32C29：501→三项≥75→503学费→现金不足504→确认505→扣费并授制图。
## 返回后回到菜单25循环。
static func cartography(dialog: WorldDialog) -> void:
	var hero: Person = _hero(dialog)
	if hero == null:
		return
	if not await _say(dialog, 501):
		return
	var short: int = TeachingRules.first_shortfall(
		hero, CARTOGRAPHY_ABILITIES, CARTOGRAPHY_MINIMUMS
	)
	if short >= 0:
		await _say(dialog, 502, [TextRef.of(CARTOGRAPHY_LABELS[short])])
		return
	var fee: int = TeachingRules.price(hero.charm)
	if not await _say(dialog, PRICE_MESSAGE, [fee]):
		return
	if not dialog.services.economy.can_pay(fee):
		await _say(dialog, 504)
		return
	if not await _ask(dialog, 505, fee):
		return
	_commit(dialog, hero, fee, "cartography")


## 中文32FB6..330F4与330F5..33233：询问→已会→三项门槛→学费→现金→确认，
## 除“已会/不足/钱不够”提前结束外都以告别语收尾；同意时告别语之后才扣费授技。
static func resident(dialog: WorldDialog, category: int) -> void:
	var hero: Person = _hero(dialog)
	if hero == null:
		return
	var spec: Dictionary = RESIDENTS[category]
	var raw_messages: Array = spec["messages"]
	var messages: Array[int] = []
	messages.assign(raw_messages)
	var skill: String = spec["skill"]
	if not await _ask(dialog, messages[0]):
		if dialog.valid():
			await _say(dialog, messages[5])
		return
	if hero.skills.has(skill):
		if await _say(dialog, messages[1]):
			await _say(dialog, messages[5])
		return
	var abilities: Array[StringName] = []
	var labels: Array[StringName] = []
	var raw_abilities: Array = spec["abilities"]
	for index: int in raw_abilities:
		abilities.append(InformationProjection.ABILITIES[index])
		labels.append(InformationProjection.ABILITY_LABELS[index])
	var raw_minimums: Array = spec["minimums"]
	var minimums: Array[int] = []
	minimums.assign(raw_minimums)
	var short: int = TeachingRules.first_shortfall(hero, abilities, minimums)
	if short >= 0:
		if await _say(dialog, messages[2], [TextRef.of(labels[short]), minimums[short]]):
			await _say(dialog, messages[5])
		return
	var fee: int = TeachingRules.price(hero.charm)
	if not await _say(dialog, PRICE_MESSAGE, [fee]):
		return
	if not dialog.services.economy.can_pay(fee):
		if await _say(dialog, messages[3]):
			await _say(dialog, messages[5])
		return
	var accepted: bool = await _ask(dialog, messages[4], fee)
	if not dialog.valid():
		return
	if not await _say(dialog, messages[5]) or not accepted:
		return
	_commit(dialog, hero, fee, skill)


static func message(code: int, args: Array = []) -> TextRef:
	var identifier: String = MESSAGES[code]
	return TextRef.of(StringName(identifier), args)


## 直接用原消息稳定ID（同HostileEntryFlow），不经 world.message 间接码。
static func _say(dialog: WorldDialog, code: int, args: Array = []) -> bool:
	await dialog.ctx.ui.show_text(message(code, args))
	return dialog.valid()


## fee 大于 0 时是报学费的问句，用账册确认卡。
static func _ask(dialog: WorldDialog, code: int, fee: int = 0) -> bool:
	var card: ConfirmCardSpec = null
	if fee > 0:
		card = ConfirmCardSpec.quote(dialog.services.economy, "teaching", fee)
	var choice: Choice = await dialog.ctx.ui.confirm(message(code), card)
	return dialog.valid() and not choice.cancelled and choice.value == 1


static func _hero(dialog: WorldDialog) -> Person:
	var hero: Person = dialog.services.economy.hero()
	if hero == null or dialog.services.fleet == null:
		dialog.world.warn_once(&"world.teaching_hero_missing")
		return null
	return hero


static func _commit(dialog: WorldDialog, hero: Person, fee: int, skill: String) -> void:
	dialog.services.economy.add_money(-fee, &"world.teaching")
	dialog.services.fleet.commit_world_person(
		hero.id, {"skills": TeachingRules.with_skill(hero.skills, skill)}
	)
