# ART-12 契约 29：对话说话人立绘（UiPort.show_portrait）。核心只说明“画谁、画在哪”，取哪张图由表现层决定。
# 类别按原版头像函数族分（docs/research/portrait-callsites.md 第一节）：7F06/7ED8 人物，7E60 国王，
# 7EAC 居民，7CB9 脸谱号，7DF5/7E15 随机脸，7E35 地区图，9076/909B 参谋。扩展时只在末尾追加。
class_name DialogPortrait
extends RefCounted

## id 的含义：HERO 不用；PERSON、两种参谋为人物 id（参谋由 advisor() 在核心选好）；
## KING 为国家；RESIDENT 为名人 id；FACE、RANDOM 为脸谱号（高两位 C000h 表示随机脸）；REGION 为地区图序号；
## WAITRESS 为酒馆女侍（PubNpc）id，即 7EAC 以女侍记录画脸谱 61h+序号并印她的名字。
enum Kind {
	NONE,
	HERO,
	PERSON,
	KING,
	RESIDENT,
	FACE,
	RANDOM,
	REGION,
	ADVISOR_MATE_FIRST,
	ADVISOR_ACCOUNTANT_FIRST,
	WAITRESS,
}

## 原版两个头像框：7ED8、7DF5 在左上，其余对话头像在右下。两处可同时显示，各自用 NONE 收起。
enum Slot { LOWER_RIGHT, UPPER_LEFT }

## 7E60：国王脸谱取宫廷记录 DS:BDBC = 5C08(国+10)，即名人第 国+10 条。
const KING_NOTABLE_OFFSET: int = 10
const RANDOM_BITS: int = 0xC000
const RANDOM_BOUND: int = 0x3FFF
## 7CB9：无名随机脸的零件组 R(7)；放在随机脸 id 的第 16 位起。
const FACE_SETS: int = 7
const FACE_SET_SHIFT: int = 16
## 909B 副官优先：岗位 3→4→5→2→6。
const MATE_FIRST: Array[int] = [
	Person.Post.FIRST_MATE,
	Person.Post.ACCOUNTANT,
	Person.Post.CHIEF_NAVIGATOR,
	Person.Post.CAPTAIN,
	Person.Post.UNASSIGNED,
]


static func king_notable(nation: int) -> int:
	return nation + KING_NOTABLE_OFFSET


## 9010：按岗位顺序取名册中第一个该岗位者；都没有时取最后检查到的非空槽，名册全空为 -1。
## 会计优先（9076）与 WageRules.speaker 相同。
static func advisor(state: GameState, kind: Kind) -> int:
	if kind == Kind.ADVISOR_ACCOUNTANT_FIRST:
		return WageRules.speaker(state)
	return WageRules.speaker_by(state, MATE_FIRST)


## A2 海上确认卡（定稿帧 13、14、20）：纯问句卡，卡左放参谋（副官优先）的头像；只影响 HD 皮肤的表现。
## risky：不可逆或有损失的操作，默认焦点落在“否”。不抽随机。
static func advisor_card(
	state: GameState, question: TextRef, risky: bool = false
) -> ConfirmCardSpec:
	var card: ConfirmCardSpec = ConfirmCardSpec.question(
		question, &"", state.person(advisor(state, Kind.ADVISOR_MATE_FIRST))
	)
	card.default_no = risky
	return card


## 7DF5/7E15：先抽主随机 R(3FFFh) 并置高两位；再进 7CB9 抽 R(7) 选零件组（0x60C0×组+0x476A2，
## 与 7C95 按人物+31低4位选的是同一张国别表）。两次都是 1000:4DC4（rng.main.roll），所以必须由
## 流程在原版画头像的位置调用。返回值低16位为脸谱号，FACE_SET_SHIFT起为零件组号。
static func random_face(rng: GameRng, tag: StringName) -> int:
	var selector: int = rng.roll(RANDOM_BOUND, tag) | RANDOM_BITS
	var face_set: int = rng.roll(FACE_SETS, StringName(String(tag) + ".set"))
	return selector | (face_set << FACE_SET_SHIFT)


## random_face 返回值里的零件组号（7CB9 的 R(7)）。
static func face_set(face: int) -> int:
	return face >> FACE_SET_SHIFT


## 在右下（或指定位置）画参谋；返回所选人物 id。
static func show_advisor(
	ctx: FlowContext, kind: Kind = Kind.ADVISOR_MATE_FIRST, slot: Slot = Slot.LOWER_RIGHT
) -> int:
	var person_id: int = advisor(ctx.state, kind)
	ctx.ui.show_portrait(kind, person_id, slot)
	return person_id


## 7F06/7ED8：人物号不在原版 0..119（现代查不到此人）时改画随机脸，经 7E15/7DF5 抽一次主随机。
static func show_person(
	ctx: FlowContext,
	person_id: int,
	slot: Slot = Slot.LOWER_RIGHT,
	tag: StringName = &"ui.portrait.random"
) -> void:
	if ctx.state.person(person_id) != null:
		ctx.ui.show_portrait(Kind.PERSON, person_id, slot)
		return
	ctx.ui.show_portrait(Kind.RANDOM, random_face(ctx.rng.main, tag), slot)


## RC-075 / 中文2C62E..2C648、2BCA1、2BD14：女侍的子动作前，以 AEEE 记录调 7EAC 在右下画女侍。
static func show_waitress(ctx: FlowContext, npc: PubNpc) -> void:
	ctx.ui.show_portrait(Kind.WAITRESS, npc.id, Slot.LOWER_RIGHT)


## 原版关窗（796D）：收起该位置的立绘。
static func close(ctx: FlowContext, slot: Slot = Slot.LOWER_RIGHT) -> void:
	ctx.ui.show_portrait(Kind.NONE, -1, slot)
