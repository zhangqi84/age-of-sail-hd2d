# A3 ④ 会-03 委托书卡（定稿帧 06）：火漆种类图标与种类名同行，下面一句说明、一行淡墨小字。
# 数据由规则层放进名单行字段（icon、desc、foot），这里只排版；“听听看／再看看”由 HdPickList 统一画。
class_name CommissionPickCard
extends RefCounted


static func install() -> void:
	HdPickList.register(TaskOfferMenuSpec.DETAIL, fill)


static func fill(card: HdPickCard, option: MenuOption, ui: GameUi) -> void:
	var row: Dictionary = PersonPickCard.row_of(ui, option)
	var icon: String = str(row.get("icon", ""))
	var seal: Texture2D = null
	if card.art != null and not icon.is_empty():
		seal = UiSkinHd.texture(card.art, icon)
	card.heading(ui.label(option.label), seal, &"icon")
	var desc: Variant = row.get("desc")
	if desc is TextRef:
		var text: TextRef = desc
		card.lines([ui.label(text)])
	var foot: Variant = row.get("foot")
	if foot is TextRef:
		var note: TextRef = foot
		card.lines([ui.label(note)], true)
