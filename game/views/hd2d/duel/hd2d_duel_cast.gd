# hd2d-battle.md §3、§4.3：单挑人物选哪套素材（数据驱动，单挑场景描述的 cast 段）。
# - 主角（cast.heroes 里的人物号 n；原版人物号与运行时人物号相同，同 hero_sprite、头像的取法）：
#   用本人的 original:person:{n}:duel；
# - 其余对手不逐人制作，按原型（DEC-HD2D-DETAILS 第 3 条）：国籍在 cast.pirate_nations 里的用海盗原型，
#   否则按其所属港口的图块组取 cast.rivals_by_tileset（南欧、北欧、伊斯兰、殖民地、中国、日本、印度；
#   殖民地三区同属一个图块组，共用一个原型）；查不到港口时用 cast.fallback_rival。
# 只读状态与静态数据，不抽随机。将来内容包加人物、加港口只改描述文件，不写死人物号与港口号（R9）。
class_name Hd2dDuelCast
extends RefCounted

var heroes: Array[int] = []
var pirate_nations: Array[int] = []
var pirate_rival: String = "pirate"
var rivals_by_tileset: Array[String] = []
var fallback_rival: String = "rival_0"


## 读 cast 段；字段缺失时保持代码默认值（描述文件整份校验不过时视图拿到的是空字典）。
func _init(cast: Dictionary = {}) -> void:
	heroes = _numbers(cast.get("heroes"))
	pirate_nations = _numbers(cast.get("pirate_nations"))
	var pirate: Variant = cast.get("pirate_rival")
	if pirate is String:
		pirate_rival = pirate
	var fallback: Variant = cast.get("fallback_rival")
	if fallback is String:
		fallback_rival = fallback
	var raw: Variant = cast.get("rivals_by_tileset")
	if raw is Array:
		var keys: Array = raw
		for key: Variant in keys:
			if key is String:
				rivals_by_tileset.append(key)


## 这个人的单挑素材前缀（后接 :{动作}）；person_id 无效时返回空串。
func prefix(data: GameData, state: GameState, person_id: int) -> String:
	if person_id < 0:
		return ""
	if person_id in heroes:
		return "original:person:%d:duel" % person_id
	return "hd2d:duel:%s" % rival_key(data, state, person_id)


## 对手原型键：海盗国籍用海盗原型，否则按所属港口的图块组。
func rival_key(data: GameData, state: GameState, person_id: int) -> String:
	var person: Person = state.person(person_id) if state != null else null
	if person == null:
		return fallback_rival
	if person.nation_id in pirate_nations:
		return pirate_rival
	var known: bool = data != null and data.has_id(&"ports", person.port_id)
	var port: PortDef = data.port(person.port_id) if known else null
	if port == null or port.tileset_id < 0 or port.tileset_id >= rivals_by_tileset.size():
		return fallback_rival
	return rivals_by_tileset[port.tileset_id]


static func _numbers(raw: Variant) -> Array[int]:
	var result: Array[int] = []
	if raw is Array:
		var values: Array = raw
		for value: Variant in values:
			if value is int or value is float:
				var number: float = value
				result.append(int(number))
	return result
