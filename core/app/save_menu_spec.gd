# K13/K15：沿用MenuSpec选项值与choose等待协议。
class_name SaveMenuSpec
extends MenuSpec
var slots: Array[SaveSlotStatus] = []
var saving: bool = false
## 标题下的一行说明（A4 结局前保存：“取消保存也会继续进入结局。”）；null 不显示。
var note: TextRef = null
