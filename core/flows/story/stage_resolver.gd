# C4 剧情演出统一解析（11-10 整体改进规划 C4，主导 11-11 定设计）。
# 把“这一句谁在说、画哪张头像站哪、名牌写什么、底图取哪座建筑、什么时段”集中在这里，表现层只照 StageCue 显示。
# 认人顺序固定：逐句换人表 → 事件说话人表 → 剧本默认表 → 按头像认（主角、女侍、君主）→〔署名〕→ 旁白。
# 不改剧本字节码与窗口栈语义：头像号、窗口仍由 StoryNativeFlow 照原版给出，这里只解释。
class_name StageResolver
extends RefCounted

## 原版 7EAC：酒馆女侍画脸谱 61h + 女侍序号（docs/art/other-portraits.md）。
const WAITRESS_FACE_BASE: int = 0x61
const SIGNATURE_OPEN: String = "〔"
const SIGNATURE_CLOSE: String = "〕"
## 逐句换人表里的无立绘称呼 → 名牌界面文本键（TextRef.ui）。
const TITLES: Dictionary[String, StringName] = {
	"official": &"dialog.port_official",
	"attendant": &"dialog.palace_attendant",
	"guard": &"dialog.palace_guard",
}
## 逐句换人表里的说话人种类 → 设施立绘种类。
const OVERRIDE_KINDS: Dictionary[String, DialogPortrait.Kind] = {
	"hero": DialogPortrait.Kind.HERO,
	"king": DialogPortrait.Kind.KING,
	"advisor_mate_first": DialogPortrait.Kind.ADVISOR_MATE_FIRST,
	"advisor_accountant_first": DialogPortrait.Kind.ADVISOR_ACCOUNTANT_FIRST,
}
## 7E60 宫廷记录：名人第 10～17 条为 8 个君主、总督席位（比国家多一席，头像 127 在第 8 席）。
const COURT_SEATS: int = 8
## 剧情底图：7 号门是府邸（不是可进设施），有府邸底图时用它。
const RESIDENCE_DOOR: int = 7

## 结局（END.EXE）头像图号 → 名牌键。图号与人物的对应见 docs/art/endings.md 说话人表；
## 12 与 17 都是莱昂·法雷尔公爵（若昂之父，SNR 剧情里同一人，名牌同剧情）。
## 0..5 是主角槽（人物 id 同槽号），6..11 是授爵君主（图号 − 6 为国籍），不在表里。
const ENDING_NAMES: Dictionary[int, StringName] = {
	12: &"story:speaker.duke_ferreira",
	13: &"story:speaker.rocco",
	14: &"story:speaker.inspector_gilbert",
	15: &"story:speaker.henry_viii",
	16: &"story:speaker.laura",
	17: &"story:speaker.duke_ferreira",
	18: &"story:speaker.duchess_ferreira",
	19: &"story:speaker.fabrice_ferreira",
	20: &"story:speaker.cameron",
}
## 结局头像图号：0..5 主角槽，6..11 授爵君主（DS1FD4 + 6）。
const ENDING_HEROES: int = 6
const ENDING_MONARCH_BASE: int = 6
const ENDING_MONARCHS: int = 6

## 时段三档（底图与立绘乘色共用）。
const DAYPART_DAY: StringName = &"day"
const DAYPART_DUSK: StringName = &"dusk"
const DAYPART_NIGHT: StringName = &"night"

var tables: StageTables


func _init(stage_tables: StageTables = null) -> void:
	tables = stage_tables if stage_tables != null else StageTables.new()


## 剧情一句（C8）。event_key 为“SNR1:00000032”；window、face 为 StoryNativeFlow 当前窗口与该窗口的头像号
## （没有头像为 -1）；text 为这句正文（只用来看开头有没有〔署名〕，可空）。
## replaying：回想重看时，主角条目按头像认这段剧情的主角，不取当前存档的主角。
func story_line(
	state: GameState,
	data: GameData,
	event_key: String,
	window: int,
	face: int,
	text_key: String,
	text: String = "",
	replaying: bool = false
) -> StageCue:
	var cue: StageCue = StageCue.new()
	cue.window = window
	cue.stand = (
		StageCue.STANDS[window]
		if window >= 0 and window < StageCue.STANDS.size()
		else (StageCue.STAND_NONE)
	)
	var drawn: int = face
	var overridden: bool = false
	var override: Dictionary = tables.override(text_key)
	if override.has("speaker"):
		var speaker: String = str(override["speaker"])
		_apply_override_kind(cue, state, speaker, -1)
		cue.source = StageCue.SOURCE_OVERRIDE
		return cue
	if override.has("face"):
		drawn = StageTables._number(override["face"])
		overridden = true
	cue.face = drawn
	if override.has("name"):
		# 头像照原版画，名牌改挂表里的人（起名前的“搭船者”）或不挂（原版画错头像、又认不出是谁）。
		cue.source = StageCue.SOURCE_OVERRIDE
		if override["name"] is String:
			cue.kind = StageCue.Kind.NAMED
			var override_name: String = override["name"]
			cue.name = TextRef.of(StringName(override_name))
		else:
			cue.kind = StageCue.Kind.SILENT
		return cue
	var signed: bool = has_signature(text)
	if drawn < 0:
		if signed:
			cue.kind = StageCue.Kind.NAMED
			cue.signed = true
			cue.source = StageCue.SOURCE_SIGNATURE
		else:
			cue.kind = StageCue.Kind.NARRATION
			cue.source = StageCue.SOURCE_NARRATION
			cue.stand = StageCue.STAND_NONE
		return cue
	var row: Dictionary = tables.lookup(event_key, drawn, window)
	if not row.is_empty():
		var table: StringName = row["table"]
		cue.source = StageCue.SOURCE_OVERRIDE if overridden else table
		if row.get("hero") == true:
			var hero: int = hero_by_face(state, data, drawn) if replaying else state.player.hero_id
			_set_person(cue, state, hero)
		elif row.get("name") is String:
			cue.kind = StageCue.Kind.NAMED
			var row_name: String = row["name"]
			cue.name = TextRef.of(StringName(row_name))
		else:
			cue.kind = StageCue.Kind.SILENT
		return cue
	if _by_face(cue, state, data, drawn):
		if overridden:
			cue.source = StageCue.SOURCE_OVERRIDE
		return cue
	cue.kind = StageCue.Kind.UNKNOWN
	cue.signed = signed
	cue.source = StageCue.SOURCE_SIGNATURE if signed else StageCue.SOURCE_NONE
	return cue


## 设施与对白框一句：kind、id 为核心契约 29（UiPort.show_portrait）画的人；text_key 为这句文本键，
## variant 为第一个整数参数（“键#变体号”登记用），port_owner 为当前港口所属国（逐句换成国王时用）。
func facility_line(
	state: GameState,
	kind: DialogPortrait.Kind,
	id: int,
	text_key: String,
	variant: int = -1,
	port_owner: int = -1
) -> StageCue:
	var cue: StageCue = StageCue.new()
	var override: Dictionary = tables.override(text_key, variant)
	if override.has("speaker"):
		var recast: String = str(override["speaker"])
		_apply_override_kind(cue, state, recast, port_owner)
		cue.source = StageCue.SOURCE_OVERRIDE
		return cue
	cue.source = StageCue.SOURCE_FACILITY
	_apply_dialog_kind(cue, state, kind, id)
	return cue


## 结局对白一句（A4 结-04）：image 为 END 头像图号（EndingCutscenePlan 已把主角、君主的特殊号换成实际图号），
## -1 为旁白。主角槽取人物首名（玩家改过名用自定义名，同剧情名牌）；授爵君主取该国君主名人的名字；
## 其余按 ENDING_NAMES。认不出的图号照画头像、名牌空着（UNKNOWN）。只读，不改状态。
func ending_line(state: GameState, image: int) -> StageCue:
	var cue: StageCue = StageCue.new()
	cue.face = image
	if image < 0:
		cue.kind = StageCue.Kind.NARRATION
		cue.source = StageCue.SOURCE_NARRATION
		cue.face = -1
		return cue
	if image < ENDING_HEROES:
		_set_person(cue, state, image)
		cue.source = StageCue.SOURCE_HERO_FACE
		cue.face = image
		return cue
	if image < ENDING_MONARCH_BASE + ENDING_MONARCHS:
		var nation: int = image - ENDING_MONARCH_BASE
		cue.source = StageCue.SOURCE_MONARCH_FACE
		cue.kind = StageCue.Kind.NOTABLE
		var entry: Notable = _notable(state, DialogPortrait.king_notable(nation))
		if entry != null:
			cue.id = entry.id
			if not entry.name_text_id.is_empty():
				cue.name = TextRef.of(StringName(entry.name_text_id))
		return cue
	if ENDING_NAMES.has(image):
		cue.kind = StageCue.Kind.NAMED
		cue.source = StageCue.SOURCE_DEFAULT
		cue.name = TextRef.of(ENDING_NAMES[image])
		return cue
	cue.kind = StageCue.Kind.UNKNOWN
	return cue


## 事件条目 id（“dos-zh:SNR1.DAT:event:00000032”）→ 说话人表的事件键（“SNR1:00000032”）；不是原版剧本返回空。
static func event_key(entry_id: String) -> String:
	var pattern: RegEx = RegEx.create_from_string(":(SNR[0-9])\\.DAT:event:([0-9A-F]{8})$")
	var found: RegExMatch = pattern.search(entry_id)
	if found == null:
		return ""
	return found.get_string(1) + ":" + found.get_string(2)


## 回想重看时“主角”条目指哪位主角：按头像号找可选主角；找不到返回 -1。
static func hero_by_face(state: GameState, data: GameData, face: int) -> int:
	if state == null or data == null:
		return -1
	for hero: Dictionary in data.selectable_heroes():
		var identifier: int = hero["id"]
		var person: Person = state.person(identifier)
		if person != null and person.portrait_selector == face:
			return identifier
	return -1


## 正文开头是否带〔署名〕（原版 B/C 级台词的说话人写法）。
static func has_signature(text: String) -> bool:
	return text.begins_with(SIGNATURE_OPEN) and text.find(SIGNATURE_CLOSE) > 0


## ScenePaletteRules 选出的调色（x 为时段：夜、晨、昼、昏、雾）→ 三档时段。
## 晨、雾按白天；与城市、海战各自的预设表共用这一份映射。
static func daypart(palette: Vector2i) -> StringName:
	match palette.x:
		ScenePaletteRules.NIGHT:
			return DAYPART_NIGHT
		ScenePaletteRules.EVENING:
			return DAYPART_DUSK
	return DAYPART_DAY


## 剧情底图取哪座建筑：进行中的设施会话 > 刚走进的门 > 剧情触发的城内活动编号。
## 返回 {"building": 门号或 -1, "facility": 会话设施（有会话时）, "residence": 是否先试府邸底图}。
static func story_building(
	session_facility: StringName, door: int, trigger_building: int
) -> Dictionary:
	if not session_facility.is_empty():
		return {"building": -1, "facility": session_facility, "residence": false}
	var building: int = door if door >= 0 else trigger_building
	return {"building": building, "facility": &"", "residence": building == RESIDENCE_DOOR}


func _by_face(cue: StageCue, state: GameState, data: GameData, face: int) -> bool:
	var hero: int = hero_by_face(state, data, face)
	if hero >= 0:
		cue.source = StageCue.SOURCE_HERO_FACE
		_set_person(cue, state, hero)
		return true
	if face >= WAITRESS_FACE_BASE:
		var npc: PubNpc = PubWaitressRules.find(state, face - WAITRESS_FACE_BASE)
		if npc != null and not npc.name_text_id.is_empty():
			cue.kind = StageCue.Kind.WAITRESS
			cue.id = npc.id
			cue.name = TextRef.of(StringName(npc.name_text_id))
			cue.source = StageCue.SOURCE_WAITRESS_FACE
			return true
	# 只认君主、总督（各自专用头像，原版王室任务从 v50/v51 取）；共用头像的人物不按头像认。
	for nation: int in COURT_SEATS:
		var king: Notable = _notable(state, DialogPortrait.king_notable(nation))
		if king != null and king.portrait_id == face and not king.name_text_id.is_empty():
			cue.kind = StageCue.Kind.NOTABLE
			cue.id = king.id
			cue.name = TextRef.of(StringName(king.name_text_id))
			cue.source = StageCue.SOURCE_MONARCH_FACE
			return true
	return false


func _apply_override_kind(
	cue: StageCue, state: GameState, speaker: String, port_owner: int
) -> void:
	cue.face = -1
	if speaker == "narration":
		# 原版画错头像、又定不了是谁说的（线 3 核定，DEC-MODERNIZE）：按旁白，不画立绘不挂名牌。
		cue.kind = StageCue.Kind.NARRATION
		cue.stand = StageCue.STAND_NONE
		return
	if TITLES.has(speaker):
		cue.kind = StageCue.Kind.TITLE
		cue.name = TextRef.ui(TITLES[speaker])
		return
	var kind: DialogPortrait.Kind = OVERRIDE_KINDS.get(speaker, DialogPortrait.Kind.NONE)
	var id: int = -1
	match kind:
		DialogPortrait.Kind.HERO:
			id = state.player.hero_id
		DialogPortrait.Kind.ADVISOR_MATE_FIRST, DialogPortrait.Kind.ADVISOR_ACCOUNTANT_FIRST:
			id = DialogPortrait.advisor(state, kind)
		DialogPortrait.Kind.KING:
			id = maxi(0, port_owner) & 7
	_apply_dialog_kind(cue, state, kind, id)


func _apply_dialog_kind(
	cue: StageCue, state: GameState, kind: DialogPortrait.Kind, id: int
) -> void:
	cue.dialog_kind = kind
	cue.dialog_id = id
	match kind:
		DialogPortrait.Kind.NONE:
			cue.kind = StageCue.Kind.NARRATION
		DialogPortrait.Kind.HERO:
			_set_person(cue, state, state.player.hero_id)
		DialogPortrait.Kind.PERSON:
			_set_person(cue, state, id)
		DialogPortrait.Kind.ADVISOR_MATE_FIRST, DialogPortrait.Kind.ADVISOR_ACCOUNTANT_FIRST:
			_set_person(cue, state, id)
		DialogPortrait.Kind.KING, DialogPortrait.Kind.RESIDENT:
			_set_notable(
				cue,
				state,
				DialogPortrait.king_notable(id) if kind == DialogPortrait.Kind.KING else id
			)
		# RC-165（DEC-MODERNIZE）：随机脸都是酒馆里的路人酒客，名牌写“酒客”。
		DialogPortrait.Kind.RANDOM:
			cue.kind = StageCue.Kind.TITLE
			cue.name = TextRef.ui(&"dialog.random_patron")
		DialogPortrait.Kind.WAITRESS:
			var npc: PubNpc = PubWaitressRules.find(state, id)
			cue.kind = StageCue.Kind.WAITRESS
			cue.id = id
			if npc != null and not npc.name_text_id.is_empty():
				cue.name = TextRef.of(StringName(npc.name_text_id))
		_:
			# 脸谱号、地区图：画图但没有名字。
			cue.kind = StageCue.Kind.SILENT


## 主角或其他人物：名牌为首名（玩家改过名用自定义名）。
func _set_person(cue: StageCue, state: GameState, person_id: int) -> void:
	var person: Person = state.person(person_id) if person_id >= 0 else null
	cue.kind = (
		StageCue.Kind.HERO
		if person_id >= 0 and person_id == state.player.hero_id
		else StageCue.Kind.PERSON
	)
	cue.id = person_id
	if person != null:
		cue.name = InformationText.person_first(person)
	elif cue.kind == StageCue.Kind.PERSON and person_id < 0:
		cue.kind = StageCue.Kind.UNKNOWN


## 王宫君主（原版 2fd9:acda）：港口当前控制国 → 名人第 国+10 条 → 该条头像号。
## 控制国随归属变化；港口无控制国或名册里没有这一条时返回 null（王宫不显示人物）。
static func palace_monarch(state: GameState, nation: int) -> StageCue:
	if state == null or nation < 0:
		return null
	var notable_id: int = DialogPortrait.king_notable(nation)
	if _notable(state, notable_id) == null:
		return null
	var cue: StageCue = StageCue.new()
	cue.source = StageCue.SOURCE_FACILITY
	cue.dialog_kind = DialogPortrait.Kind.KING
	cue.dialog_id = nation
	_set_notable(cue, state, notable_id)
	return cue


## 名人（国王、居民）：名牌取名人名，立绘取名人记录的头像号。
static func _set_notable(cue: StageCue, state: GameState, notable_id: int) -> void:
	var entry: Notable = _notable(state, notable_id)
	cue.kind = StageCue.Kind.NOTABLE
	cue.id = notable_id
	if entry == null:
		return
	cue.face = entry.portrait_id
	if not entry.name_text_id.is_empty():
		cue.name = TextRef.of(StringName(entry.name_text_id))


static func _notable(state: GameState, identifier: int) -> Notable:
	for entry: Notable in state.notables:
		if entry.id == identifier:
			return entry
	return null
