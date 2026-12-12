# 单挑顶栏名牌的头肩像（定稿 B，主导 11-20）：取哪张、能不能水平翻转。
class_name HdDuelPlateFace
extends RefCounted


## 单挑顶栏名牌用的头肩像（定稿 B，透明底、200×232，美术按 bust_512 统一裁）的键：六位主角
## original:person:<人物号>:plate，其他人按头像号 <立绘键>:plate。:bust 是对话立绘半身像（512），不拿来缩。
## 没有就返回空（调用方照旧画圆框头像），不裁立绘顶替。
static func person_plate_key(art: ArtResolver, state: GameState, person_id: int) -> StringName:
	if art == null or person_id < 0:
		return &""
	var hero: StringName = StringName("original:person:%d:plate" % person_id)
	if not art.asset_path(hero, &"shared").is_empty():
		return hero
	var target: Person = state.person(person_id) if state != null else null
	if target == null:
		return &""
	return plate_key(art, PortraitIds.person(target, target.nation_id))


## 立绘键 → 名牌头肩像键（<立绘键>:plate）；没有就返回空。
static func plate_key(art: ArtResolver, portrait: StringName) -> StringName:
	if art == null or portrait.is_empty():
		return &""
	var key: StringName = StringName(String(portrait) + ":plate")
	return key if not art.asset_path(key, &"shared").is_empty() else &""


static func plate(art: ArtResolver, key: StringName) -> Texture2D:
	if art == null or key.is_empty():
		return null
	return art.resolve(key, &"shared") as Texture2D


## 这张立绘能不能水平翻转：看同目录 manifest.json 的 horizontal_flip_allowed（若昂等人标了 false，
## 衣饰左右不对称）；读不到按不能翻。
static func flip_allowed(art: ArtResolver, key: StringName) -> bool:
	if art == null or key.is_empty():
		return false
	var path: String = art.asset_path(key, &"shared")
	if path.is_empty():
		return false
	var manifest: String = path.get_base_dir().path_join("manifest.json")
	if not PackFiles.exists(manifest):
		return false
	var parsed: Variant = JSON.parse_string(PackFiles.read_bytes(manifest).get_string_from_utf8())
	if parsed is Dictionary:
		var row: Dictionary = parsed
		return row.get("horizontal_flip_allowed", false) == true
	return false
