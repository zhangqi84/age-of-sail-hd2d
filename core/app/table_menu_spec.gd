class_name TableMenuSpec
extends MenuSpec
var columns: Array[TextRef] = []
var cells: Array[Array] = []
var selectable: bool = true
## 没有任何行时在行区显示的说明（现代新增，如“没有随身物”）；null 时空表不加说明。
var empty_text: TextRef = null
