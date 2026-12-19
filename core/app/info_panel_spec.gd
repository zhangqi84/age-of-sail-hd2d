class_name InfoPanelSpec
extends MenuSpec
## 人物、舰船档案的相邻项由流程重建，普通面板不启用。
const PREVIOUS: int = -2
const NEXT: int = -3

var fields: Array[Dictionary] = []
var sections: Array[Dictionary] = []
## #312 契约24：原发现卡只读投影，未绑定图像仍由表现层明确诊断。
var discovery_id: int = -1
var discovery_content: int = -1
## RC-155/156：面板顶部的图（美术 id，如船只图）；空为不画。确认与数量输入的附带面板（PromptPanel）用。
var picture: StringName = &""
## 这张面板讲的人物；不是人物面板时为空。
var person: Person
var can_switch: bool = false


func _init() -> void:
	options = [MenuOption.make(0, TextRef.ui("common.cancel"))]
