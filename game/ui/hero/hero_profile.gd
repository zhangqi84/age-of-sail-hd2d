# APP-5：选主角资料窗与主角介绍卡的数据（docs/architecture/new-game-flow.md §2.2，
# docs/art/hero-intro-cards.md §3、§5）：国籍、年龄、出发港、座船、能力从人物、舰队数据读出；
# 身份标签与开场简介取 ui:hero_intro.<键> 文案，两个画面共用。
# 只读不写，不进规则层。座船要在主角确认后的逐步写入里才装进舰队，读不到时这一行留空。
class_name HeroProfile
extends RefCounted

## 国名：与 InformationProjection.person 的“国籍”同一组原版字串（中文 MAIN 3D58D 起）。
const NATION_NAMES: Array[int] = [0x3d58d, 0x3d594, 0x3d59b, 0x3d5a6, 0x3d5ab, 0x3d5b2, 0x3d5b7]
const NATION_KEYS: Array[String] = [
	"portugal", "spain", "turkey", "england", "italy", "holland", "pirate"
]
## 资料窗的三项能力，取方案 A 定稿的统率、剑术、航海；标签与人物情报同源。
const ABILITIES: Array[StringName] = [&"leadership", &"swordplay", &"seamanship"]
const ABILITY_LABELS: Array[StringName] = [
	&"dos-zh:MAIN.EXE:byte:0003D5D9", &"ui:information.swordplay", &"dos-zh:MAIN.EXE:byte:0003D5E0"
]
## 介绍卡表现数据，按人物 id 查：[主角键, 人物在画面左侧, 主线侧重]（hero-intro-cards.md §3.1、§5.2）。
## 键对应 title:hero_<键> 插画与 ui:hero_intro.<键> 文案。扩展包新主角不在表里时没有键：
## 介绍卡用立绘垫底、不高亮侧重，资料窗不放简介。侧重待线 2 按主线剧情核对。
const INTRO: Dictionary[int, Array] = {
	0: ["joao", false, [&"adventure"]],
	1: ["catalina", false, [&"battle"]],
	2: ["otto", true, [&"battle"]],
	3: ["ernst", true, [&"adventure"]],
	4: ["pietro", false, [&"trade"]],
	5: ["ali", false, [&"trade"]],
}
const FOCUS_KINDS: Array[StringName] = [&"adventure", &"trade", &"battle"]

var value: int = 0
var id: int = -1
var short_name: String = ""
var full_name: String = ""
## 出航确认面板的名、姓预填：改过的用改后的，否则用原版姓名文本（与 NewGameFlow._current 同源）。
var first_name: String = ""
var last_name: String = ""
var nation: String = ""
## 国旗切图键（ui:hd2d.flag.<键>），没有对应国旗时为空。
var nation_key: String = ""
var age: int = 0
var port: String = ""
var ship: String = ""
## 每项 [标签, 数值]。
var abilities: Array = []
## 资料窗下部的简介（hero-intro-cards.md §3.2）：一行身份标签加原版开场简介，与介绍卡共用文案；
## 文案入库前为空，空时不占位。
var tag: String = ""
var summary: String = ""
var key: String = ""
var figure_left: bool = false
var focus: Array[StringName] = []


## heroes：GameData.selectable_heroes() 的顺序即菜单选项值；label 把 TextRef 转成显示文字。
static func read_all(session: GameSession, label: Callable) -> Array[HeroProfile]:
	var result: Array[HeroProfile] = []
	if session == null or session.ctx == null or not label.is_valid():
		return result
	var state: GameState = session.ctx.state
	var heroes: Array[Dictionary] = session.data.selectable_heroes()
	for ordinal: int in heroes.size():
		var identifier: int = heroes[ordinal]["id"]
		result.append(read(state, ordinal, identifier, label))
	return result


static func read(state: GameState, ordinal: int, identifier: int, label: Callable) -> HeroProfile:
	var profile: HeroProfile = HeroProfile.new()
	profile.value = ordinal
	profile.id = identifier
	if INTRO.has(identifier):
		var intro: Array = INTRO[identifier]
		profile.key = intro[0]
		profile.figure_left = intro[1]
		var kinds: Array = intro[2]
		profile.focus.assign(kinds)
		profile.tag = _text(label, TextRef.ui("hero_intro.%s.tag" % profile.key))
		profile.summary = _text(label, TextRef.ui("hero_intro.%s.body" % profile.key))
	var person: Person = state.person(identifier) if state != null else null
	if person == null:
		return profile
	profile.short_name = _text(label, InformationText.person_first(person))
	profile.full_name = _text(label, InformationText.person_name(person))
	profile.first_name = _name_part(label, person.custom_first_name, person.first_name_text_id)
	profile.last_name = _name_part(label, person.custom_last_name, person.last_name_text_id)
	if person.nation_id >= 0 and person.nation_id < NATION_NAMES.size():
		profile.nation = _text(label, InformationText.main(NATION_NAMES[person.nation_id]))
		profile.nation_key = NATION_KEYS[person.nation_id]
	profile.age = person.age
	var fleet: Fleet = (
		state.fleet(person.fleet_uid) if person.fleet_link == Person.FleetLink.FLEET else null
	)
	if fleet != null:
		for location: PortLocation in state.port_locations:
			if location.id == fleet.home_port_id:
				profile.port = (
					location.custom_name
					if not location.custom_name.is_empty()
					else _text(label, TextRef.of(StringName(location.name_text_id)))
				)
				break
		if not fleet.ships.is_empty():
			var vessel: Ship = state.ship(fleet.ships[0].uid)
			if vessel != null:
				profile.ship = _text(label, InformationText.ship_name(vessel))
	for index: int in ABILITIES.size():
		var amount: int = person.get(ABILITIES[index])
		profile.abilities.append([_text(label, TextRef.of(ABILITY_LABELS[index])), amount])
	return profile


static func _name_part(label: Callable, custom: String, text_id: String) -> String:
	if not custom.is_empty():
		return custom
	return _text(label, TextRef.of(StringName(text_id))) if not text_id.is_empty() else ""


static func _text(label: Callable, text: Variant) -> String:
	if text is TextRef:
		var shown: String = label.call(text)
		return shown
	return str(text)
