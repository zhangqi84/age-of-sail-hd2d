class_name MenuOption
extends RefCounted
var value: int = 0
var label: TextRef
var enabled: bool = true
## 灰掉时给玩家看的说明 [原因, 下一步]（表现层用，不影响回答）；空表示没有说明。
var hint: Array[TextRef] = []
## 名字后的附注（DEC-MODERNIZE，例如 RC-068“（已在船队）”）：界面用次要色另画，不并进 label；null 表示没有。
var note: TextRef
## 名字后的分列数据（RC-271，例如换炮的射程、威力与增减）：HD 设施列表按列对齐右排，其余皮肤接在名字后；
## 只给玩家看，不影响回答。
var cells: Array[TextRef] = []


static func make(selected: int, caption: TextRef, selectable: bool = true) -> MenuOption:
	var option: MenuOption = MenuOption.new()
	option.value = selected
	option.label = caption
	option.enabled = selectable
	return option
