# ART-12：按人物求立绘 ID（docs/art/other-portraits.md 第 3 节，主导 2026-10-22 采用）。
# 立绘一律按 KAO 号存：original:portrait:<KAO>；实体 key 只作别名。
# - person：portrait_selector 就是 KAO 号；高两位（& 0xC000）非零是随机头像，走通用池
#   modern:portrait:generic:<国籍>:<n>，n = (selector & 0x3FFF) % 池大小。
# - notable：portrait_id 是 KAO 号。
# - 港口 NPC（酒馆女侍）：KAO = 97 + id（原版代码按序号计算，已查实）；查不到再退回文化区女侍。
# person 的 id 是会复用的槽位（补员换人换脸），所以每次按当前 selector 现算，不按 id 缓存。
class_name PortraitIds
extends RefCounted

## 随机头像通用池：每国 6 张（第 9 节第 2 条）。
const GENERIC_POOL: int = 6
const RANDOM_BITS: int = 0xC000
const PUB_NPC_KAO: int = 97
## 酒客头像每个文化区最多登记几张（美术 11-19 每区 6 张）；只为探索引设上限。
const PATRON_LIMIT: int = 32
## 城市美术分区（culture_regions.json 的值）→ 酒客头像组（美术 11-19 约定：南北欧合用 europe，
## 其余 islamic、africa、americas、southeast_asia、india、china、japan 各一组，组名与分区同名）。
const PATRON_GROUPS: Dictionary = {
	"south_europe": "europe",
	"north_europe": "europe",
}


static func kao(number: int) -> StringName:
	return StringName("original:portrait:%d" % number)


## nation：人物所属国籍（0–6，与 CombatText.nation 同序）；未知时传 -1，按 0 号池取。
static func person(target: Person, nation: int) -> StringName:
	if target == null:
		return &""
	var selector: int = target.portrait_selector
	if selector & RANDOM_BITS:
		return StringName(
			"modern:portrait:generic:%d:%d" % [maxi(0, nation), (selector & 0x3FFF) % GENERIC_POOL]
		)
	return kao(selector)


## 随机头像挑池用的国籍（用户 2026-10-29 定，依据线 2 #767 与 docs/research/random-faces.md）：
## 有名人物一律取自己的 Person.nation_id，与原版一致，不论在不在舰队；没有国籍的路人取所在港口的
## 归属国（port_owner：港口 id → 国，查不到返回负数），这一点是产品差异；都查不到用池 0。
static func nation(target: Person, port_owner: Callable) -> int:
	if target == null:
		return 0
	if target.nation_id >= 0:
		return target.nation_id
	if port_owner.is_valid() and target.port_id >= 0:
		var owner: int = port_owner.call(target.port_id)
		if owner >= 0:
			return owner
	return 0


static func notable(target: Notable) -> StringName:
	return kao(target.portrait_id) if target != null else &""


## 契约 29：UiPort.show_portrait 的身份 → 立绘 ID。随机脸按所在港口归属国挑通用池；
## 地区图取 original:region:<序号>。查不到返回空，不显示立绘。
static func dialog(
	state: GameState, kind: DialogPortrait.Kind, id: int, port_owner: Callable
) -> StringName:
	match kind:
		DialogPortrait.Kind.HERO:
			return _person_id(state, state.player.hero_id, port_owner)
		DialogPortrait.Kind.PERSON:
			return _person_id(state, id, port_owner)
		DialogPortrait.Kind.ADVISOR_MATE_FIRST, DialogPortrait.Kind.ADVISOR_ACCOUNTANT_FIRST:
			return _person_id(state, id, port_owner)
		DialogPortrait.Kind.KING:
			return _notable_id(state, DialogPortrait.king_notable(id))
		DialogPortrait.Kind.RESIDENT:
			return _notable_id(state, id)
		DialogPortrait.Kind.FACE, DialogPortrait.Kind.RANDOM:
			if id < 0:
				return &""
			var face: Person = Person.new()
			face.portrait_selector = id
			var nation_id: int = 0
			if port_owner.is_valid() and state.world.current_port_id >= 0:
				var owner: int = port_owner.call(state.world.current_port_id)
				nation_id = maxi(0, owner)
			return person(face, nation_id)
		DialogPortrait.Kind.REGION:
			return StringName("original:region:%d" % id) if id >= 0 else &""
		DialogPortrait.Kind.WAITRESS:
			return pub_npc(id)
	return &""


static func _person_id(state: GameState, identifier: int, port_owner: Callable) -> StringName:
	var target: Person = state.person(identifier)
	return person(target, nation(target, port_owner))


static func _notable_id(state: GameState, identifier: int) -> StringName:
	for entry: Notable in state.notables:
		if entry.id == identifier:
			return notable(entry)
	return &""


static func pub_npc(identifier: int) -> StringName:
	return kao(PUB_NPC_KAO + identifier) if identifier >= 0 else &""


## 酒馆女侍：先取这位女侍自己的立绘，没登记再退回文化区通用女侍（modern:clerk:barmaid:*）。
static func barmaid(
	art: ArtResolver, npc: PubNpc, tileset: int, port_key: StringName
) -> StringName:
	if npc != null:
		var own: StringName = pub_npc(npc.id)
		if FacilityView.indexed(art, own):
			return own
	var fallback: StringName = FacilityView.clerk_key(art, "barmaid", tileset, port_key)
	return fallback if FacilityView.indexed(art, fallback) else &""


## RC-048：学者住宅里居民刚说完话时名牌也写本名（墨卡托），不退回“店员”；取人同 NotableFacilityFlow。
static func resident_caption(state: GameState, port_id: int, fallback: TextRef) -> TextRef:
	for candidate: Notable in state.notables:
		if candidate.port_id == port_id:
			if candidate.name_text_id.is_empty():
				return fallback
			return TextRef.of(StringName(candidate.name_text_id))
	return fallback


## RC-346：这一港居民的立绘键（同 resident_caption 的取人）；没有居民为空。
static func resident_portrait(state: GameState, port_id: int) -> StringName:
	for candidate: Notable in state.notables:
		if candidate.port_id == port_id:
			return notable(candidate)
	return &""


## RC-235：女侍没在说话时名牌也写本名，和她开口时一致；这一港没有女侍或她没有名字才用通用称呼。
static func barmaid_caption(npc: PubNpc) -> TextRef:
	if npc != null and not npc.name_text_id.is_empty():
		return TextRef.of(StringName(npc.name_text_id))
	return TextRef.ui("facility.barmaid")


## ART-15：酒馆里按这一港的女侍本人取立绘（KAO 97 + id），没有再退回文化区女侍；其他设施为空。
static func pub_barmaid(
	art: ArtResolver, ctx: FlowContext, current: FacilitySession, tileset: int
) -> StringName:
	if current.facility != &"pub":
		return &""
	var npc: PubNpc = PubWaitressRules.first(ctx.state, current.port_id)
	return barmaid(art, npc, tileset, ctx.data.key_of(&"ports", current.port_id))


## A3 ⑦（用户 11-19 定）：酒馆里无名酒客的随机脸换成美术画的酒客头像。按港口城市美术分区（culture_regions.json
## 的值）映射到头像组（PATRON_GROUPS），找 modern:portrait:patron:<组>:<n>（带 :face，n 从 0 连续）；
## 这组还没入库返回空，调用方照旧走通用池（主导 11-19）。挑哪张由随机脸号决定（规则层已抽过），不再取随机。
static func pub_patron(art: ArtResolver, culture: StringName, face_id: int) -> StringName:
	if String(culture).is_empty():
		return &""
	var group: String = PATRON_GROUPS.get(String(culture), String(culture))
	var keys: Array[StringName] = []
	for n: int in PATRON_LIMIT:
		var key: StringName = StringName("modern:portrait:patron:%s:%d" % [group, n])
		if not FacilityView.indexed(art, StringName(String(key) + ":face")):
			break
		keys.append(key)
	if keys.is_empty():
		return &""
	return keys[(face_id & 0x3FFF) % keys.size()]
