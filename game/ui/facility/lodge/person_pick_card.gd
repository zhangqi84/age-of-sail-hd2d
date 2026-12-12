# A3 ④ 名单人物卡（定稿帧 05 旅-03；酒馆 ⑦ 名单共用，线 7 复用不另写）：头像方框、全名、国籍／年龄／航海水平
# 三张纸签。数据由规则层放进名单行字段（person、title、tags），这里只排版；动作钮由 HdPickList 统一画。
class_name PersonPickCard
extends RefCounted

const DETAIL: StringName = &"person"


static func install() -> void:
	HdPickList.register(DETAIL, fill)


static func fill(card: HdPickCard, option: MenuOption, ui: GameUi) -> void:
	var row: Dictionary = row_of(ui, option)
	var person: Person = row.get("person")
	var title: Variant = row.get("title", option.label)
	var tags: Array[String] = []
	var refs: Array = row.get("tags", [])
	for ref: Variant in refs:
		if ref is TextRef:
			var text: TextRef = ref
			tags.append(ui.label(text))
	card.heading(_text(ui, title), portrait(card.art, person), &"portrait", tags)


## 方框立像：人物头像（与名单行同一张脸）。
static func portrait(art: ArtResolver, person: Person) -> Texture2D:
	if art == null or person == null:
		return null
	var face: StringName = PortraitIds.person(person, PortraitIds.nation(person, Callable()))
	return DialogMedallion.face_for(art, face)


## 当前名单里这一行的展示字段（按行值找，名单重排也对得上）；各张名单详情卡共用。
static func row_of(ui: GameUi, option: MenuOption) -> Dictionary:
	var spec: PickListSpec = A3Screens.of(ui).pick_list.spec()
	if spec == null:
		return {}
	for index: int in spec.options.size():
		if spec.options[index].value == option.value:
			return spec.row(index)
	return {}


static func _text(ui: GameUi, value: Variant) -> String:
	if value is TextRef:
		var ref: TextRef = value
		return ui.label(ref)
	return str(value)
